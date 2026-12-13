import MediaPlayer
import SwiftUI

struct ContentView: View {
    let controller: ChimeController
    @State private var isPickingTarget = false

    var body: some View {
        VStack(spacing: 0) {
            Spacer()
            TimelineView(.periodic(from: .now, by: 1)) { context in
                VStack(spacing: 28) {
                    ClockFace(date: context.date)
                    VStack(spacing: 12) {
                        let elapsed = controller.isRunning
                            ? controller.settings.minutesElapsed(at: context.date, calendar: controller.calendar)
                            : 0
                        IntervalBar(total: controller.settings.announceEvery, elapsed: elapsed,
                                    isRunning: controller.isRunning)
                            // Animates the single progress value, so a jump (Start, reopening
                            // the app) sweeps left to right. Snaps when a new interval starts.
                            .animation(elapsed < 1.0 / 60 ? nil : .linear(duration: 1), value: elapsed)
                            // A different interval is a different bar: swap it instantly
                            // rather than morphing 5 dashes into 10 or 15.
                            .id(controller.settings.announceEvery)
                            .transition(.identity)
                        nextCheckLine(at: context.date)
                    }
                    soundToggles
                    targetChip
                }
            }
            Spacer()

            if let problem = controller.problem {
                problemBanner(problem)
                    .padding(.bottom, 16)
            }

            startStopButton
            volumeRow
                .padding(.top, 24)
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(M3Color.surface.color)
        .tint(M3Color.primary.color)
        .animation(.smooth(duration: 0.3), value: controller.isRunning)
        .animation(.smooth(duration: 0.3), value: controller.target)
        .sheet(isPresented: $isPickingTarget) {
            TargetSheet(current: controller.target) { picked in
                controller.setTarget(picked)
                isPickingTarget = false
            }
            .presentationDetents([.height(350)])
            .presentationCornerRadius(M3Shape.extraLarge)
            .presentationBackground(M3Color.surfaceContainer.color)
        }
    }

    /// M3 assist chip: "Set target time" when empty, the target itself when set.
    private var targetChip: some View {
        Button { isPickingTarget = true } label: {
            Group {
                if let target = controller.target {
                    Label("Target \(target, format: .dateTime.hour().minute())", systemImage: "flag.checkered")
                        .foregroundStyle(M3Color.onSecondaryContainer.color)
                } else {
                    Label("Set target time", systemImage: "plus")
                        .foregroundStyle(M3Color.onSurfaceVariant.color)
                }
            }
            .font(M3Type.labelLarge)
            .padding(.horizontal, 16)
            .frame(minHeight: 44)
            .background {
                let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
                if controller.target != nil {
                    shape.fill(M3Color.secondaryContainer.color)
                } else {
                    shape.strokeBorder(M3Color.outlineVariant.color, lineWidth: 1)
                }
            }
        }
        .buttonStyle(.plain)
    }

    /// Shown only while running; keeps its height when stopped so nothing jumps.
    private func nextCheckLine(at date: Date) -> some View {
        let next = controller.settings.nextAnnouncement(after: date, calendar: controller.calendar)
        return Text("Next time check at \(next, format: .dateTime.hour().minute())")
        .font(M3Type.bodyMedium)
        .foregroundStyle(M3Color.onSurfaceVariant.color)
        .opacity(controller.isRunning ? 1 : 0)
    }

    /// Tap Beep to turn it on/off; tap Time to cycle 5 -> 10 -> 15 minutes.
    private var soundToggles: some View {
        HStack(spacing: 28) {
            SoundToggle(
                symbol: controller.settings.beeps ? "bell.fill" : "bell.slash.fill",
                title: "Beep",
                detail: controller.settings.beeps ? Text("every minute") : Text("Off"),
                isOn: controller.settings.beeps
            ) { controller.settings.beeps.toggle() }
            .sensoryFeedback(.selection, trigger: controller.settings.beeps)

            SoundToggle(
                symbol: "speaker.wave.2.bubble.fill",
                title: "Time",
                detail: Text("every \(controller.settings.announceEvery) min"),
                isOn: true
            ) { controller.settings.cycleInterval() }
            .sensoryFeedback(.selection, trigger: controller.settings.announceEvery)
        }
    }

    private func problemBanner(_ problem: String) -> some View {
        Label(problem, systemImage: "exclamationmark.triangle.fill")
            .font(M3Type.bodyLarge)
            .foregroundStyle(M3Color.onErrorContainer.color)
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(M3Color.errorContainer.color,
                        in: RoundedRectangle(cornerRadius: M3Shape.large, style: .continuous))
    }

    private var startStopButton: some View {
        let running = controller.isRunning
        return Button {
            running ? controller.stop() : controller.start()
        } label: {
            Label(running ? "Stop" : "Start", systemImage: running ? "stop.fill" : "play.fill")
                .font(M3Type.headlineMedium)
                .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(M3ExpressiveButtonStyle(
            container: running ? .errorContainer : .primary,
            content: running ? .onErrorContainer : .onPrimary
        ))
        .sensoryFeedback(.impact(weight: .heavy), trigger: running)
    }

    private var volumeRow: some View {
        HStack(spacing: 12) {
            Image(systemName: "speaker.fill")
            SystemVolumeSlider()
                .frame(height: 34)
            Image(systemName: "speaker.wave.3.fill")
        }
        .font(.system(size: 15))
        .foregroundStyle(M3Color.onSurfaceVariant.color)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Volume")
    }
}

/// A sound setting shown as an icon in a tonal circle plus a two-line label.
/// Filled circle when on, outlined when off.
private struct SoundToggle: View {
    let symbol: String
    let title: LocalizedStringKey
    let detail: Text
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: symbol)
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(isOn ? M3Color.onSecondaryContainer.color : M3Color.onSurfaceVariant.color)
                    .frame(width: 44, height: 44)
                    .background {
                        if isOn {
                            Circle().fill(M3Color.secondaryContainer.color)
                        } else {
                            Circle().strokeBorder(M3Color.outlineVariant.color, lineWidth: 1.5)
                        }
                    }
                    .contentTransition(.symbolEffect(.replace))
                VStack(alignment: .leading, spacing: 0) {
                    Text(title)
                        .font(M3Type.titleMedium)
                        .foregroundStyle(isOn ? M3Color.onSurface.color : M3Color.onSurfaceVariant.color)
                    detail
                        .font(M3Type.bodyMedium)
                        .foregroundStyle(M3Color.onSurfaceVariant.color)
                        .contentTransition(.numericText())
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(.smooth(duration: 0.2), value: isOn)
    }
}

/// Big numerals with a smaller AM/PM marker sitting on the same baseline.
private struct ClockFace: View {
    let date: Date
    @Environment(\.locale) private var locale

    var body: some View {
        // An invisible copy of AM/PM on the opposite side balances the real one,
        // so the numerals themselves sit dead center. Some languages (Korean, Tamil,
        // Traditional Chinese) put the marker before the time.
        let marker = DayPeriod(date: date, locale: locale)
        HStack(alignment: .lastTextBaseline, spacing: 8) {
            if let marker { markerText(marker.text).opacity(marker.comesFirst ? 1 : 0) }
            Text(date, format: .dateTime.hour(.defaultDigits(amPM: .omitted)).minute())
                .font(M3Type.clock)
                .foregroundStyle(M3Color.onSurface.color)
                .contentTransition(.numericText())
            if let marker { markerText(marker.text).opacity(marker.comesFirst ? 0 : 1) }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.5)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(date, format: .dateTime.hour().minute()))
    }

    private func markerText(_ marker: String) -> some View {
        Text(marker)
            .font(M3Type.titleLarge)
            .foregroundStyle(M3Color.onSurfaceVariant.color)
    }

}

/// The AM/PM (or other day-period) marker for 12-hour locales; nil for 24-hour locales.
struct DayPeriod: Equatable {
    let text: String
    /// True when the locale writes the marker before the hour (e.g. Korean "오전 10:15").
    let comesFirst: Bool

    init?(date: Date, locale: Locale) {
        let pattern = DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: locale) ?? ""
        guard let markerIndex = pattern.firstIndex(where: { "abB".contains($0) }),
              let hourIndex = pattern.firstIndex(where: { "hK".contains($0) }) else { return nil }
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.dateFormat = String(pattern[markerIndex])
        text = formatter.string(from: date)
        comesFirst = markerIndex < hourIndex
    }
}

/// One segment per minute toward the next spoken time check. Finished minutes are
/// full and the current minute's segment fills gradually, so the passing time is
/// visible, not just audible.
/// Draws only what it is given; all the timing math lives in ChimeSettings.
///
/// The bar animates one number, `elapsed`, and redraws every segment from it on each
/// frame. Going from 0 to 3.5 therefore fills segment 1, then 2, then 3, then half of
/// 4, in order, instead of all segments growing at once.
private struct IntervalBar: View, Animatable {
    let total: Int
    /// Minutes since the last time check, with fraction (e.g. 3.5).
    var elapsed: Double
    let isRunning: Bool

    nonisolated var animatableData: Double {
        get { elapsed }
        set { elapsed = newValue }
    }

    var body: some View {
        HStack(spacing: total > 5 ? 4 : 6) {
            ForEach(0..<total, id: \.self) { index in
                let fill = min(max(elapsed - Double(index), 0), 1)
                Capsule()
                    .fill(M3Color.surfaceContainerHighest.color)
                    .overlay(alignment: .leading) {
                        GeometryReader { geo in
                            Capsule()
                                .fill(M3Color.primary.color)
                                .frame(width: geo.size.width * fill)
                        }
                    }
                    .clipShape(Capsule())
            }
        }
        .frame(width: total > 5 ? 280 : 240, height: 8)
        .opacity(isRunning ? 1 : 0.6)
        .accessibilityHidden(true)
    }
}

/// The real system volume slider (same as the side buttons and Control Center),
/// tinted with the M3 primary role.
private struct SystemVolumeSlider: UIViewRepresentable {
    func makeUIView(context: Context) -> MPVolumeView {
        let slider = UISlider.appearance(whenContainedInInstancesOf: [MPVolumeView.self])
        slider.minimumTrackTintColor = M3Color.primary.uiColor
        slider.maximumTrackTintColor = M3Color.surfaceContainerHighest.uiColor
        slider.thumbTintColor = M3Color.primary.uiColor
        return MPVolumeView(frame: .zero)
    }

    func updateUIView(_ uiView: MPVolumeView, context: Context) {}
}
