import XCTest
@testable import TimeChime

final class ChimeScheduleTests: XCTestCase {
    private func calendar(_ tz: String) -> Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: tz)!
        return c
    }

    private func date(_ c: Calendar, _ h: Int, _ m: Int, _ s: Int) -> Date {
        c.date(from: DateComponents(year: 2026, month: 12, day: 13, hour: h, minute: m, second: s))!
    }

    /// Simulate ticking once a second from start; record (minute, action) pairs.
    private func run(_ c: Calendar, _ settings: ChimeSettings = ChimeSettings(),
                     from start: Date, seconds: Int) -> [(Int, ChimeAction)] {
        var schedule = ChimeSchedule()
        schedule.reset(now: start)
        var out: [(Int, ChimeAction)] = []
        for i in 1...seconds {
            let now = start.addingTimeInterval(TimeInterval(i))
            if let action = schedule.tick(now: now, settings: settings, calendar: c) {
                out.append((c.component(.minute, from: now), action))
            }
        }
        return out
    }


    func testBeepsEveryMinuteAndSpeaksOnFives() {
        let c = calendar("America/Los_Angeles")
        let events = run(c, from: date(c, 10, 2, 30), seconds: 10 * 60) // 10:02:30 -> 10:12:30
        XCTAssertEqual(events.map(\.0), [3, 4, 5, 6, 7, 8, 9, 10, 11, 12])
        XCTAssertEqual(events.map(\.1), [.beep, .beep, .speakTime, .beep, .beep, .beep, .beep, .speakTime, .beep, .beep])
    }

    func testNoImmediateFireOnStart() {
        let c = calendar("America/Los_Angeles")
        XCTAssertTrue(run(c, from: date(c, 10, 0, 0), seconds: 59).isEmpty)
    }

    func testFiresExactlyOncePerMinuteWithSubSecondTicks() {
        let c = calendar("America/Los_Angeles")
        var schedule = ChimeSchedule()
        let start = date(c, 10, 4, 59)
        schedule.reset(now: start)
        var actions: [ChimeAction] = []
        for i in 1...40 { // ticks every 0.25s across the 10:05 boundary
            let now = start.addingTimeInterval(Double(i) * 0.25)
            if let a = schedule.tick(now: now, settings: ChimeSettings(), calendar: c) { actions.append(a) }
        }
        XCTAssertEqual(actions, [.speakTime])
    }

    func testMissedTicksFireOnceNoBacklog() {
        let c = calendar("America/Los_Angeles")
        let s = ChimeSettings()
        var schedule = ChimeSchedule()
        schedule.reset(now: date(c, 10, 0, 10))
        XCTAssertEqual(schedule.tick(now: date(c, 10, 7, 3), settings: s, calendar: c), .beep) // jumped 7 minutes
        XCTAssertNil(schedule.tick(now: date(c, 10, 7, 30), settings: s, calendar: c))
        XCTAssertEqual(schedule.tick(now: date(c, 10, 8, 0), settings: s, calendar: c), .beep)
    }

    func testClockGoingBackwardsDoesNotFire() {
        let c = calendar("America/Los_Angeles")
        let s = ChimeSettings()
        var schedule = ChimeSchedule()
        schedule.reset(now: date(c, 10, 10, 10))
        XCTAssertNil(schedule.tick(now: date(c, 9, 55, 0), settings: s, calendar: c))
        XCTAssertEqual(schedule.tick(now: date(c, 9, 56, 0), settings: s, calendar: c), .beep)
    }

    func testOddOffsetTimeZoneUsesWallClockMinute() {
        // Nepal is UTC+5:45, so wall-clock :05 is not an epoch-minute multiple of 5.
        let c = calendar("Asia/Kathmandu")
        let s = ChimeSettings()
        var schedule = ChimeSchedule()
        schedule.reset(now: date(c, 10, 4, 30))
        XCTAssertEqual(schedule.tick(now: date(c, 10, 5, 0), settings: s, calendar: c), .speakTime)
        XCTAssertEqual(schedule.tick(now: date(c, 10, 6, 0), settings: s, calendar: c), .beep)
        XCTAssertEqual(s.minutesDone(at: date(c, 10, 6, 0), calendar: c), 1)
    }

    func testNextAnnouncement() {
        let c = calendar("America/Los_Angeles")
        let s = ChimeSettings()
        XCTAssertEqual(s.nextAnnouncement(after: date(c, 10, 2, 30), calendar: c), date(c, 10, 5, 0))
        XCTAssertEqual(s.nextAnnouncement(after: date(c, 10, 5, 0), calendar: c), date(c, 10, 10, 0))
        XCTAssertEqual(s.nextAnnouncement(after: date(c, 23, 58, 0), calendar: c), date(c, 0, 0, 0).addingTimeInterval(86_400))
    }

    func testTenAndFifteenMinuteIntervals() {
        let c = calendar("America/Los_Angeles")
        for (every, spoken) in [(10, [10, 20]), (15, [15])] {
            let s = ChimeSettings(announceEvery: every)
            let events = run(c, s, from: date(c, 10, 2, 30), seconds: 20 * 60) // -> 10:22:30
            XCTAssertEqual(events.filter { $0.1 == .speakTime }.map(\.0), spoken, "every \(every)")
            XCTAssertEqual(s.nextAnnouncement(after: date(c, 10, 22, 30), calendar: c), date(c, 10, 30, 0))
        }
    }

    func testBeepsOffStillSpeaks() {
        let c = calendar("America/Los_Angeles")
        let events = run(c, ChimeSettings(beeps: false), from: date(c, 10, 3, 30), seconds: 3 * 60)
        XCTAssertEqual(events.map(\.0), [5])
        XCTAssertEqual(events.map(\.1), [.speakTime])
    }

    func testCycleInterval() {
        var s = ChimeSettings()
        XCTAssertEqual(s.announceEvery, 5)
        s.cycleInterval(); XCTAssertEqual(s.announceEvery, 10)
        s.cycleInterval(); XCTAssertEqual(s.announceEvery, 15)
        s.cycleInterval(); XCTAssertEqual(s.announceEvery, 5)
    }

    /// The screen and the sound must never disagree. For every interval, beep setting,
    /// and second over two hours (including a mid-run settings change):
    /// - the bar shows 0 filled exactly on the minutes the time is spoken,
    /// - the bar never shows more segments than it has,
    /// - filled segments + whole minutes until "next time check" == the interval,
    /// - a beep happens on every other minute iff beeps are on.
    func testBarNextCheckAndChimesAlwaysAgree() {
        for zone in ["America/Los_Angeles", "Asia/Kathmandu"] {
            let c = calendar(zone)
            for beeps in [true, false] {
                for startEvery in ChimeSettings.intervals {
                    var settings = ChimeSettings(beeps: beeps, announceEvery: startEvery)
                    var schedule = ChimeSchedule()
                    let start = date(c, 9, 58, 30)
                    schedule.reset(now: start)
                    for i in 1...(2 * 3600) {
                        if i == 3600 { settings.cycleInterval() } // user taps Time while running
                        let now = start.addingTimeInterval(TimeInterval(i))
                        let action = schedule.tick(now: now, settings: settings, calendar: c)
                        let done = settings.minutesDone(at: now, calendar: c)
                        let next = settings.nextAnnouncement(after: now, calendar: c)
                        let minuteStart = c.dateInterval(of: .minute, for: now)!.start
                        let minutesToNext = Int(next.timeIntervalSince(minuteStart) / 60)
                        let ctx = "\(zone) beeps=\(beeps) every=\(settings.announceEvery) i=\(i)"

                        XCTAssert((0..<settings.announceEvery).contains(done), ctx)
                        let elapsed = settings.minutesElapsed(at: now, calendar: c)
                        XCTAssertEqual(Int(elapsed.rounded(.down)), done, ctx)
                        XCTAssertLessThan(elapsed, Double(settings.announceEvery), ctx)
                        XCTAssertEqual(done + minutesToNext, settings.announceEvery, ctx)
                        if c.component(.second, from: now) == 0 {
                            XCTAssertEqual(action, done == 0 ? .speakTime : (beeps ? .beep : nil), ctx)
                        } else {
                            XCTAssertNil(action, ctx)
                        }
                    }
                }
            }
        }
    }

    /// A 10:07 target with 5-minute checks: spoken at 10:05, 10:07 and 10:10,
    /// and 10:07 is not a beep.
    func testTargetMinuteIsAlwaysSpoken() {
        let c = calendar("America/Los_Angeles")
        var schedule = ChimeSchedule()
        let target = date(c, 10, 7, 0)
        let start = date(c, 10, 3, 30)
        schedule.reset(now: start)
        var events: [(Int, ChimeAction)] = []
        for i in 1...(8 * 60) {
            let now = start.addingTimeInterval(TimeInterval(i))
            if let a = schedule.tick(now: now, settings: ChimeSettings(), calendar: c, target: target) {
                events.append((c.component(.minute, from: now), a))
            }
        }
        XCTAssertEqual(events.map(\.0), [4, 5, 6, 7, 8, 9, 10, 11])
        XCTAssertEqual(events.map(\.1), [.beep, .speakTime, .beep, .speakTime, .beep, .beep, .speakTime, .beep])
    }

    /// If the app was paused across the target minute, the next tick speaks.
    func testMissedTargetMinuteSpeaksOnNextTick() {
        let c = calendar("America/Los_Angeles")
        var schedule = ChimeSchedule()
        schedule.reset(now: date(c, 10, 6, 10))
        XCTAssertEqual(schedule.tick(now: date(c, 10, 8, 2), settings: ChimeSettings(), calendar: c,
                                     target: date(c, 10, 7, 0)), .speakTime)
        XCTAssertEqual(schedule.tick(now: date(c, 10, 9, 0), settings: ChimeSettings(), calendar: c,
                                     target: date(c, 10, 7, 0)), .beep)
    }
}
