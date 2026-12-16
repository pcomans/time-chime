import AVFoundation
import Observation
import os

private let log = Logger(subsystem: "com.philippcomans.timechime", category: "chime")

/// Owns the audio session, the audio engine, and the once-a-second tick.
///
/// Background strategy: the app declares the `audio` background mode and keeps an
/// AVAudioEngine playing a looping silent buffer while running. iOS keeps an app
/// alive in the background while it is actively playing audio, so the timer keeps
/// firing with the screen locked or another app in front. Beeps and speech play on
/// top of that silent stream.
///
/// Recovery has one path: the tick. System events (interruptions, route changes,
/// media-services resets) only mark audio as needing a restart; the tick does it,
/// retrying every few seconds until it works.
@MainActor
@Observable
final class ChimeController {
    private(set) var isRunning = false
    /// Optional time the user is working toward; spoken with every time check.
    private(set) var target: Date?
    /// The target that "reached" has been spoken for, so it is said exactly once.
    @ObservationIgnored private var announcedReached: Date?

    /// The only copy of the user's sound settings. The tick reads it every second and
    /// the UI renders from it, so what you see is what plays.
    var settings: ChimeSettings {
        didSet {
            UserDefaults.standard.set(settings.beeps, forKey: Self.beepKey)
            UserDefaults.standard.set(settings.announceEvery, forKey: Self.intervalKey)
        }
    }

    /// Follows the phone's time zone as it changes (travel, daylight saving), and is the
    /// one calendar used for both the chimes and the screen.
    let calendar = Calendar.autoupdatingCurrent

    private static let beepKey = "beepEnabled"
    private static let intervalKey = "announceEveryMinutes"
    /// Set when audio is down and could not be restarted. Shown in the UI.
    private(set) var problem: String?

    @ObservationIgnored private var schedule = ChimeSchedule()
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var audio: AudioGraph?
    @ObservationIgnored private var needsRestart = false
    @ObservationIgnored private var nextRestartAttempt = Date.distantPast
    @ObservationIgnored private let synthesizer = AVSpeechSynthesizer()
    @ObservationIgnored private var observers: [NSObjectProtocol] = []

    private static let restartBackoff: TimeInterval = 5

    init() {
        let defaults = UserDefaults.standard
        let beeps = defaults.object(forKey: Self.beepKey) as? Bool ?? true
        let fallback = ChimeSettings.intervals[0]
        var every = defaults.object(forKey: Self.intervalKey) as? Int ?? fallback
        if !ChimeSettings.intervals.contains(every) {
            log.error("stored interval \(every) is not one of \(ChimeSettings.intervals); using \(fallback)")
            every = fallback
        }
        settings = ChimeSettings(beeps: beeps, announceEvery: every)
        observeSystemEvents()
    }

    // MARK: - Public controls

    func start() {
        guard !isRunning else { return }
        do {
            audio = try AudioGraph.start()
        } catch {
            log.error("start failed: \(error.localizedDescription)")
            problem = String(localized: "Couldn't start audio: \(error.localizedDescription)")
            deactivateSession()
            return
        }
        problem = nil
        needsRestart = false
        isRunning = true
        let now = Date()
        schedule.reset(now: now)
        // Speak once right away: confirms it's working and lets you set the volume.
        speakTime(now)
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        timer.tolerance = 0.2
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() {
        guard isRunning else { return }
        isRunning = false
        timer?.invalidate()
        timer = nil
        problem = nil
        synthesizer.stopSpeaking(at: .immediate)
        audio?.stop()
        audio = nil
        deactivateSession()
        log.info("stopped")
    }

    /// Sets the target to the next occurrence of the picked hour and minute, or clears it.
    func setTarget(_ picked: Date?) {
        target = picked.map { TargetTime.nextOccurrence(of: $0, after: Date()) }
        announcedReached = nil
    }

    // MARK: - Tick

    private func tick() {
        let now = Date()
        repairAudioIfNeeded(now: now)
        guard let action = schedule.tick(now: now, settings: settings, calendar: calendar, target: target)
        else { return }
        log.info("tick action: \(String(describing: action))")
        switch action {
        case .beep: audio?.beep()
        case .speakTime: speakTime(now)
        }
    }

    private func repairAudioIfNeeded(now: Date) {
        let healthy = audio?.isRunning == true && !needsRestart
        guard !healthy, now >= nextRestartAttempt else { return }
        log.info("restarting audio")
        // Only the engine is rebuilt; speech in progress is left alone.
        audio?.stop()
        audio = nil
        do {
            audio = try AudioGraph.start()
            needsRestart = false
            problem = nil
            log.info("audio restarted")
        } catch {
            // Expected during a phone call: the session can't activate until it ends.
            nextRestartAttempt = now.addingTimeInterval(Self.restartBackoff)
            log.error("restart failed: \(error.localizedDescription)")
            problem = String(localized: "Audio paused (\(error.localizedDescription)). Retrying…")
        }
    }

    private func speakTime(_ date: Date) {
        let locale = AppLocale.current
        guard let voice = SpeechVoice.voice(for: locale) else {
            // Every bundled language was checked to have a voice; if this phone lacks
            // one anyway, say so instead of reading the text with a wrong-language voice.
            log.error("no voice for \(locale.identifier)")
            problem = String(localized: "No speech voice for this language on this iPhone.")
            return
        }
        let style = Date.FormatStyle(date: .omitted, time: .shortened, locale: locale)
        let time = date.formatted(style)
        let status = TargetStatus.forAnnouncement(target: target, now: date, alreadyReached: announcedReached)
        if case .reached(let t) = status { announcedReached = t }
        let text = switch status {
        case .none:
            String(localized: "It's \(time).")
        case .upcoming(let target):
            String(localized: "It's \(time). Target: \(target.formatted(style)).")
        case .reached(let target):
            String(localized: "It's \(time). Target \(target.formatted(style)) reached.")
        case .exceeded(let target):
            String(localized: "It's \(time). Target \(target.formatted(style)) exceeded.")
        }
        log.info("speaking [\(voice.language, privacy: .public)]: \(text, privacy: .public)")
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = voice
        utterance.volume = 1.0
        synthesizer.stopSpeaking(at: .immediate)
        synthesizer.speak(utterance)
    }

    private func deactivateSession() {
        do {
            try AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        } catch {
            // Fails if audio I/O is still running somewhere; harmless, but log it.
            log.error("session deactivate failed: \(error.localizedDescription)")
        }
    }

    // MARK: - System events

    private func observeSystemEvents() {
        let names: [Notification.Name] = [
            AVAudioSession.interruptionNotification,      // phone call, Siri, alarm
            .AVAudioEngineConfigurationChange,            // AirPods / headphones on or off
            AVAudioSession.mediaServicesWereResetNotification,
        ]
        for name in names {
            observers.append(NotificationCenter.default.addObserver(
                forName: name, object: nil, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, self.isRunning else { return }
                    log.info("system audio event: \(name.rawValue)")
                    // An interruption's "ended" event is not guaranteed (e.g. after Siri),
                    // so we don't wait for it: the tick keeps retrying until audio is back.
                    self.needsRestart = true
                    self.nextRestartAttempt = .distantPast
                }
            })
        }
    }
}

/// One engine + nodes, built fresh on every start and discarded on stop.
@MainActor
private final class AudioGraph {
    private let engine = AVAudioEngine()
    private let keepAliveNode = AVAudioPlayerNode()
    private let beepNode = AVAudioPlayerNode()

    private static let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!
    private static let silentBuffer = makeSilence(seconds: 1)
    private static let beepBuffer = makeBeep()

    var isRunning: Bool { engine.isRunning }

    static func start() throws -> AudioGraph {
        let session = AVAudioSession.sharedInstance()
        // .playback: audible with the ring/silent switch on silent, and allowed in the background.
        // .mixWithOthers: your music or podcast keeps playing underneath.
        try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
        try session.setActive(true)

        let graph = AudioGraph()
        let engine = graph.engine
        for node in [graph.keepAliveNode, graph.beepNode] {
            engine.attach(node)
            engine.connect(node, to: engine.mainMixerNode, format: format)
        }
        engine.prepare()
        try engine.start()
        graph.keepAliveNode.scheduleBuffer(silentBuffer, at: nil, options: .loops)
        graph.keepAliveNode.play()
        graph.beepNode.play()
        log.info("audio started")
        return graph
    }

    func beep() {
        // Playing a node on a stopped engine throws an Objective-C exception (crash).
        guard engine.isRunning else {
            log.error("beep skipped: engine not running")
            return
        }
        beepNode.scheduleBuffer(Self.beepBuffer, at: nil, options: .interrupts)
        if !beepNode.isPlaying { beepNode.play() }
    }

    func stop() {
        engine.stop()
    }

    private static func makeSilence(seconds: Double) -> AVAudioPCMBuffer {
        let frames = AVAudioFrameCount(format.sampleRate * seconds)
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames)!
        buffer.frameLength = frames // zero-filled on allocation
        return buffer
    }

    /// A short 880 Hz tone with a fade in and out so it doesn't click.
    private static func makeBeep() -> AVAudioPCMBuffer {
        let duration = 0.18
        let frequency = 880.0
        let amplitude: Float = 0.7
        let fade = 0.01
        let sampleRate = format.sampleRate
        let frames = AVAudioFrameCount(sampleRate * duration)
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames)!
        buffer.frameLength = frames
        let samples = buffer.floatChannelData![0]
        for i in 0..<Int(frames) {
            let t = Double(i) / sampleRate
            let envelope = min(1, t / fade, (duration - t) / fade)
            samples[i] = amplitude * Float(envelope) * Float(sin(2 * .pi * frequency * t))
        }
        return buffer
    }
}
