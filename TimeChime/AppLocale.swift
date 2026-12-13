import AVFoundation
import Foundation

/// One locale for everything the user sees and hears: the language the app's UI is
/// actually shown in (one of the bundled translations, honoring the per-app language
/// setting) combined with the user's region, calendar and 12/24-hour preferences.
enum AppLocale {
    static var current: Locale {
        let language = Bundle.main.preferredLocalizations.first ?? "en"
        var components = Locale.Components(locale: .current)
        components.languageComponents = Locale.Language.Components(identifier: language)
        return Locale(components: components)
    }
}

/// Picks the speech voice that matches a locale's language and, where possible, region.
enum SpeechVoice {
    static func voice(for locale: Locale,
                      among voices: [AVSpeechSynthesisVoice] = AVSpeechSynthesisVoice.speechVoices()) -> AVSpeechSynthesisVoice? {
        guard let language = locale.language.languageCode?.identifier else { return nil }
        let region = locale.region?.identifier
        var wanted = Locale.Language(identifier: language)
        if language == "zh" {
            // Hong Kong and Macau speak Cantonese; iOS ships it as a separate "yue" voice.
            if let region, ["HK", "MO"].contains(region) {
                wanted = Locale.Language(identifier: "yue")
            } else if let script = locale.language.script?.identifier {
                wanted = Locale.Language(identifier: "zh-\(script)")
            }
        }
        let wantedMax = wanted.maximalIdentifier
        let wantedLanguage = Locale.Language(identifier: wantedMax)
        // The language's most likely region, e.g. fr -> FR, nl -> NL, zh-Hant -> TW.
        let likelyRegion = wantedLanguage.region?.identifier

        let candidates = voices.filter { voice in
            let v = Locale.Language(identifier: Locale.Language(identifier: voice.language).maximalIdentifier)
            return v.languageCode == wantedLanguage.languageCode && v.script == wantedLanguage.script
        }
        func rank(_ voice: AVSpeechSynthesisVoice) -> (Int, Int) {
            let voiceRegion = Locale.Language(identifier: Locale.Language(identifier: voice.language).maximalIdentifier).region?.identifier
            let regionScore = voiceRegion == region ? 2 : (voiceRegion == likelyRegion ? 1 : 0)
            return (regionScore, voice.quality.rawValue)
        }
        return candidates.max { rank($0) < rank($1) }
    }
}
