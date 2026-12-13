import Foundation

/// What should happen at a given moment.
enum ChimeAction: Equatable {
    case beep
    case speakTime
}

/// Where we stand relative to the user's target time.
enum TargetStatus: Equatable {
    case none
    case upcoming(Date)
    case reached(Date)

    init(target: Date?, now: Date) {
        guard let target else { self = .none; return }
        self = now < target ? .upcoming(target) : .reached(target)
    }
}

enum TargetTime {
    /// The next moment at the picked hour and minute: later today, or tomorrow if that
    /// time has already passed today.
    static func nextOccurrence(of picked: Date, after now: Date, calendar: Calendar = .current) -> Date {
        let hm = calendar.dateComponents([.hour, .minute], from: picked)
        return calendar.nextDate(after: now, matching: hm, matchingPolicy: .nextTime)!
    }
}

/// Everything the user can set about the sounds. There is exactly one copy, owned by
/// ChimeController. The chimes, the progress bar, the "next time check" line and the
/// toggles all read it through the functions below, so they cannot disagree.
struct ChimeSettings: Equatable {
    /// The spoken-time intervals the user can cycle through, in minutes. Each divides 60,
    /// so checks land on the same wall-clock minutes every hour.
    static let intervals = [5, 10, 15]

    var beeps = true
    private(set) var announceEvery = intervals[0]

    init(beeps: Bool = true, announceEvery: Int = intervals[0]) {
        precondition(Self.intervals.contains(announceEvery), "unsupported interval \(announceEvery)")
        self.beeps = beeps
        self.announceEvery = announceEvery
    }

    /// 5 -> 10 -> 15 -> 5 minutes.
    mutating func cycleInterval() {
        let index = Self.intervals.firstIndex(of: announceEvery)!
        announceEvery = Self.intervals[(index + 1) % Self.intervals.count]
    }

    /// True on the wall-clock minutes the time is spoken (:00, :05, ... at 5).
    /// Uses the local calendar minute (not epoch minutes) so zones like UTC+5:45
    /// still announce at :00, :05, :10.
    func isAnnouncementMinute(_ date: Date, calendar: Calendar) -> Bool {
        calendar.component(.minute, from: date) % announceEvery == 0
    }

    /// Whole minutes since the last spoken time check: 0 right after one,
    /// announceEvery - 1 in the last minute before the next.
    func minutesDone(at date: Date, calendar: Calendar) -> Int {
        calendar.component(.minute, from: date) % announceEvery
    }

    /// Minutes since the last spoken time check, including the fraction of the current
    /// minute (4.5 = halfway through the 5th minute). Its whole part is minutesDone.
    func minutesElapsed(at date: Date, calendar: Calendar) -> Double {
        let minuteStart = calendar.dateInterval(of: .minute, for: date)!.start
        return Double(minutesDone(at: date, calendar: calendar)) + date.timeIntervalSince(minuteStart) / 60
    }

    /// The next moment the time will be spoken, strictly after `date`.
    func nextAnnouncement(after date: Date, calendar: Calendar) -> Date {
        var minute = calendar.dateInterval(of: .minute, for: date)!.start
        repeat {
            minute = calendar.date(byAdding: .minute, value: 1, to: minute)!
        } while !isAnnouncementMinute(minute, calendar: calendar)
        return minute
    }
}

/// Decides what to play each minute. Holds no settings of its own: it is handed the
/// current ChimeSettings on every tick.
///
/// Fires once per wall-clock minute boundary: on announcement minutes it speaks the
/// time; on other minutes it beeps, if beeps are on. If ticks were missed (e.g. the
/// app was suspended), it fires once for the current minute only; it never replays a
/// backlog.
struct ChimeSchedule {
    private var lastMinute: Int?

    /// Call when starting. Marks the current minute as already handled so the
    /// first chime comes at the next minute boundary.
    mutating func reset(now: Date) {
        lastMinute = Self.minuteIndex(now)
    }

    /// Call frequently (about once a second). Returns an action at most once per minute.
    mutating func tick(now: Date, settings: ChimeSettings, calendar: Calendar) -> ChimeAction? {
        let minute = Self.minuteIndex(now)
        guard let last = lastMinute else {
            lastMinute = minute
            return nil
        }
        if minute < last {
            // Clock moved backwards (manual change, time zone). Re-anchor without firing.
            lastMinute = minute
            return nil
        }
        guard minute > last else { return nil }
        lastMinute = minute
        if settings.isAnnouncementMinute(now, calendar: calendar) { return .speakTime }
        return settings.beeps ? .beep : nil
    }

    private static func minuteIndex(_ date: Date) -> Int {
        Int((date.timeIntervalSince1970 / 60).rounded(.down))
    }
}
