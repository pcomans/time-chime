import AVFoundation
import XCTest
@testable import TimeChime

/// Fails loudly if a language is missing, a translation is missing, or a bundled
/// language has no matching speech voice.
final class LocalizationTests: XCTestCase {
    /// Every user-facing key. Keep in sync with Localizable.xcstrings.
    private let keys = [
        "Start", "Stop", "Beep", "every minute", "Time", "every %lld min", "Next time check at %@", "Volume",
        "It's %@.", "It's %@. Target: %@.", "It's %@. Target %@ reached.", "It's %@. Target %@ exceeded.",
        "Couldn't start audio: %@", "Audio paused (%@). Retrying…", "No speech voice for this language on this iPhone.",
        "Set target time", "Target %@", "Target time", "Spoken with every time check.", "Set target", "Remove",
        "Off",
    ]

    /// iPhone languages (iOS 27.2) that have a speech voice. The 8 iPhone languages
    /// without one (gu, kk, lt, ml, mr, or, pa, ur) are deliberately not bundled.
    private let expectedLanguages: Set<String> = [
        "ar", "bg", "bn", "ca", "cs", "da", "de", "el", "en", "es", "fi", "fr", "he", "hi", "hr", "hu",
        "id", "it", "ja", "kn", "ko", "ms", "nb", "nl", "pl", "pt-BR", "pt-PT", "ro", "ru", "sk", "sl",
        "sv", "ta", "te", "th", "tr", "uk", "vi", "zh-Hans", "zh-Hant",
    ]

    private var appBundle: Bundle { Bundle(for: ChimeController.self) }

    func testBundleShipsExactlyTheExpectedLanguages() {
        let shipped = Set(appBundle.localizations).subtracting(["Base"])
        XCTAssertEqual(shipped, expectedLanguages)
    }

    func testEveryLanguageTranslatesEveryKey() throws {
        let missingMarker = "\u{0}MISSING"
        for language in expectedLanguages.subtracting(["en"]) {
            let path = try XCTUnwrap(appBundle.path(forResource: language, ofType: "lproj"), "no lproj for \(language)")
            let bundle = try XCTUnwrap(Bundle(path: path))
            for key in keys {
                let value = bundle.localizedString(forKey: key, value: missingMarker, table: "Localizable")
                XCTAssertNotEqual(value, missingMarker, "\(language) is missing \(key)")
                XCTAssertFalse(value.isEmpty, "\(language) has empty \(key)")
            }
        }
    }

    /// Arabic: 3-10 minutes take the plural noun, 11+ the singular.
    func testArabicIntervalPlurals() throws {
        let path = try XCTUnwrap(appBundle.path(forResource: "ar", ofType: "lproj"))
        let bundle = try XCTUnwrap(Bundle(path: path))
        let format = bundle.localizedString(forKey: "every %lld min", value: nil, table: "Localizable")
        let arabic = Locale(identifier: "ar")
        XCTAssertEqual(String(format: format, locale: arabic, 5), "كل ٥ دقائق".replacingOccurrences(of: "٥", with: String(format: "%lld", locale: arabic, 5)))
        XCTAssertEqual(String(format: format, locale: arabic, 10), "كل \(String(format: "%lld", locale: arabic, 10)) دقائق")
        XCTAssertEqual(String(format: format, locale: arabic, 15), "كل \(String(format: "%lld", locale: arabic, 15)) دقيقة")
    }

    func testEveryLanguageHasAMatchingVoice() throws {
        for language in expectedLanguages {
            let locale = Locale(identifier: language)
            let voice = try XCTUnwrap(SpeechVoice.voice(for: locale), "no voice for \(language)")
            let voiceLanguage = Locale(identifier: voice.language).language.languageCode?.identifier
            XCTAssertEqual(voiceLanguage, locale.language.languageCode?.identifier, "wrong voice for \(language): \(voice.language)")
        }
    }

    func testVoicePrefersTheUsersRegion() throws {
        let cases: [(locale: String, voice: String)] = [
            ("fr_FR", "fr-FR"), ("fr_CA", "fr-CA"), ("fr", "fr-FR"),
            ("nl_NL", "nl-NL"), ("nl", "nl-NL"), ("nl_BE", "nl-BE"),
            ("en_GB", "en-GB"), ("en_US", "en-US"),
            ("es_MX", "es-MX"), ("es_ES", "es-ES"),
            ("pt_BR", "pt-BR"), ("pt_PT", "pt-PT"),
            ("zh-Hans_CN", "zh-CN"), ("zh-Hant_TW", "zh-TW"), ("zh-Hant_HK", "yue-HK"),
            ("de_CH", "de-DE"),
        ]
        for (locale, expected) in cases {
            let voice = try XCTUnwrap(SpeechVoice.voice(for: Locale(identifier: locale)), "no voice for \(locale)")
            XCTAssertEqual(voice.language, expected, "voice for \(locale)")
        }
    }
}

final class DayPeriodTests: XCTestCase {
    private func morning(_ locale: Locale) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar.date(from: DateComponents(year: 2026, month: 12, day: 13, hour: 10, minute: 15))!
    }

    func testTwelveHourMarkerAfterTime() throws {
        let locale = Locale(identifier: "en_US")
        let period = try XCTUnwrap(DayPeriod(date: morning(locale), locale: locale))
        XCTAssertEqual(period.text, "AM")
        XCTAssertFalse(period.comesFirst)
    }

    func testKoreanMarkerBeforeTime() throws {
        let locale = Locale(identifier: "ko_KR")
        let period = try XCTUnwrap(DayPeriod(date: morning(locale), locale: locale))
        XCTAssertEqual(period.text, "오전")
        XCTAssertTrue(period.comesFirst)
    }

    func testTwentyFourHourLocalesHaveNoMarker() {
        XCTAssertNil(DayPeriod(date: morning(Locale(identifier: "de_DE")), locale: Locale(identifier: "de_DE")))
        // A US user who switched on 24-hour time.
        let us24 = Locale(identifier: "en_US@hours=h23")
        XCTAssertNil(DayPeriod(date: morning(us24), locale: us24))
    }
}

final class TargetTimeTests: XCTestCase {
    private let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        return c
    }()

    private func date(_ day: Int, _ h: Int, _ m: Int, _ s: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: h, minute: m, second: s))!
    }

    func testLaterTodayStaysToday() {
        XCTAssertEqual(TargetTime.nextOccurrence(of: date(1, 11, 0), after: date(13, 10, 23), calendar: calendar),
                       date(13, 11, 0))
    }

    func testEarlierTimeMeansTomorrow() {
        XCTAssertEqual(TargetTime.nextOccurrence(of: date(1, 9, 0), after: date(13, 22, 0), calendar: calendar),
                       date(14, 9, 0))
    }

    func testStatus() {
        let target = date(13, 11, 0)
        XCTAssertEqual(TargetStatus(target: nil, now: date(13, 10, 0)), TargetStatus.none)
        XCTAssertEqual(TargetStatus(target: target, now: date(13, 10, 55)), .upcoming(target))
        XCTAssertEqual(TargetStatus(target: target, now: date(13, 11, 0)), .reached(target))
        XCTAssertEqual(TargetStatus(target: target, now: date(13, 11, 0, 59)), .reached(target))
        XCTAssertEqual(TargetStatus(target: target, now: date(13, 11, 1)), .exceeded(target))
        XCTAssertEqual(TargetStatus(target: target, now: date(13, 11, 5)), .exceeded(target))
        // "Reached" is said once even when the target minute was missed, then "exceeded".
        XCTAssertEqual(TargetStatus.forAnnouncement(target: target, now: date(13, 11, 5), alreadyReached: nil),
                       .reached(target))
        XCTAssertEqual(TargetStatus.forAnnouncement(target: target, now: date(13, 11, 5), alreadyReached: target),
                       .exceeded(target))
    }
}
