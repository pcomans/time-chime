# Time Chime

An iPhone app for time blindness. Press Start and it beeps every minute and speaks the time every 5, 10 or 15 minutes, in the foreground or background, until you press Stop.

- Beep on/off and the spoken interval are toggles on the main screen.
- Optional target time, spoken with every time check ("It's 10:33 AM. Target: 11:05 AM.").
- A bar with one segment per minute shows how far you are to the next time check.
- Translated into the 39 iPhone languages that have a built-in speech voice; time formats follow the phone's region.
- Material 3 design (colors generated with Google's material-color-utilities).

## Build

Requires Xcode and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
xcodegen generate
open TimeChime.xcodeproj
```

To run on your own iPhone, set `DEVELOPMENT_TEAM` in `project.yml` to your Apple team ID.

## Layout

- `TimeChime/ChimeSchedule.swift`: the timing rules. The chimes, the progress bar and the "next time check" line all use these same functions.
- `TimeChime/ChimeController.swift`: audio session, background keep-alive, beeps and speech.
- `TimeChime/Localizable.xcstrings`: all translations.
- `tools/m3-colors`: regenerates the Material 3 color scheme from a seed color.
- `tools/icon/icon.swift`: draws the app icon.

## Tests

```bash
xcodebuild test -project TimeChime.xcodeproj -scheme TimeChime -destination 'platform=iOS Simulator,name=iPhone 17'
```

## License

MIT. See [LICENSE](LICENSE).
