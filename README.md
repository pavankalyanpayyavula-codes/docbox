# DocBox – PDF All in One

A simple Android PDF app built with Flutter. Your files are processed on the phone and never uploaded.

| Tool | What it does |
|---|---|
| Scan document | Google's on-device scanner: finds edges, crops, straightens, B&W filter |
| Photos to PDF | Gallery or camera photos: reorder, rotate, delete, page numbers |
| Edit photo | Crop, rotate, filters, brightness, contrast |
| Sign PDF | Draw a signature once, then place and resize it on any page |
| Merge / Split | Join PDFs, or keep only some pages (`1-3, 5`) |
| Compress | Light / Medium / Strong |
| Lock / Unlock | Add a password (AES-256), or remove one you know |
| Watermark | Diagonal text and "1 / 10" page numbers |
| My files | Everything saved in Documents/DocBox: open, share, print, rename, delete |

Free, with AdMob ads (a banner, plus a full-screen ad at most once a minute).
App ID: `com.pavankalyan.docbox`.

## Scripts

Run these from the project folder in PowerShell:

| Command | What it does |
|---|---|
| `.\scripts\test.ps1` | Checks the code and runs all tests (add `-Phone` for the on-phone test) |
| `.\scripts\commit.ps1 "What changed"` | Runs the tests, commits everything and pushes to GitHub. Refuses to commit signing secrets |
| `.\scripts\phone.ps1` | Builds the app and installs it on your phone (USB debugging) or copies the APK to its Download folder |
| `.\scripts\release.ps1` | Raises the version, runs the tests, builds the signed `.aab` for Google Play and checks its signature |
| `.\scripts\install-hooks.ps1` | Run once after cloning: tests then run automatically before every commit |

`release.ps1` options: `-Bump patch` (default, bug fixes), `-Bump minor` (new features), `-Bump none` (rebuild without changing the version).

## Project layout

- `lib/`: the app (`main.dart` home screen, `tool_screens.dart` Merge/Split/Lock/Unlock/Compress/Watermark, `pdf_tools.dart` PDF engine, `ads.dart` AdMob, `storage.dart` + `my_files.dart` saving and My files)
- `android/`: Android project (launch screen, icons, Documents/DocBox saving in `MainActivity.kt`)
- `test/`: unit and widget tests · `integration_test/`: on-phone test · `TESTING.md`: manual checklist
- `store/`: Play Store launch guide (`LAUNCH.md`), listing text and form answers, privacy policy
- `.githooks/pre-commit`: blocks commits with failing tests or signing secrets

## Set up on a new computer

1. Install Flutter and Android Studio, then run `flutter doctor` until the Android toolchain shows ✓.
2. `git clone https://github.com/pavankalyanpayyavula-codes/docbox.git`, then in the folder run `flutter pub get` and `.\scripts\install-hooks.ps1`.
3. To build releases, copy your `docbox-upload.jks` and create `android/key.properties` (see `store/LAUNCH.md`). Both are ignored by Git. Never commit them.

After changing the launch screen or icon settings in `pubspec.yaml`, regenerate them:

```
dart run flutter_native_splash:create
dart run flutter_launcher_icons
```

## Privacy policy

https://pavankalyan24.vercel.app/docbox/privacy.html
