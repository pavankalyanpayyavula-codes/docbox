# DocBox – PDF All in One (Android app with AdMob ads)

An all-in-one PDF app with a simple home screen of 8 big tiles, plus **My files**:

| Tool | What it does |
|---|---|
| Scan document | Google's free on-device scanner: finds paper edges, auto-crops, straightens, B&W filter |
| Photos to PDF | Gallery or camera photos; drag to reorder, rotate, delete, optional page numbers |
| Edit photo | Tap any page: **crop**, rotate, filters (Magic colour, Grayscale, Black & white), brightness, contrast |
| Sign PDF | Draw your signature once (remembered), drag and resize it onto any page |
| Merge PDFs | Join 2+ PDFs into one, in the order you choose |
| Split PDF | Keep only some pages (e.g. `1-3, 5`) as a new PDF |
| Compress PDF | Light / Medium / Strong; shows "2.4 MB → 600 KB" |
| Lock PDF | Add a password (AES-256) |
| Watermark | Diagonal text like COPY or CONFIDENTIAL, and "1 / 10" page numbers |
| My files | Every PDF is saved on the phone in **Documents/DocBox** (visible in the Files app, kept after uninstall): open, share, print, rename, delete |

Every tool ends the same way: **preview the finished PDF → name your file → saved to Documents/DocBox → share**. In the preview, Back returns to the tool to change things.

**Ads:** a banner at the bottom of every screen, plus a full-screen ad after a
PDF is made (at most once a minute, so users don't get annoyed), right before
the share screen opens (save to Files or Drive, send on WhatsApp, and so on).

**Files in `lib/`:**
- `main.dart`: home screen and scanner
- `ads.dart`: all AdMob code, **your ad IDs go here**
- `images_to_pdf.dart`: Photos/Scan to PDF screen
- `edit_image.dart`: photo editor (crop, filters, brightness, contrast)
- `sign.dart`: signature pad and Sign PDF
- `my_files.dart`: My files list and PDF viewer
- `storage.dart`: saving to Documents/DocBox (falls back to inside the app)
- `android/MainActivity.kt`: the Android side of saving to Documents/DocBox
- `tool_screens.dart`: Merge, Split, Compress, Lock, Watermark screens
- `pdf_tools.dart`: the PDF engine
- `common.dart`: shared buttons and helpers

**Tests:** `test/` (unit and widget tests), `integration_test/` (on-phone test), `TESTING.md` (how to run them, plus the manual checklist)

## 1. Install the tools (one time, on a computer)
1. Install **Flutter**: https://docs.flutter.dev/get-started/install (choose Android).
2. Install **Android Studio** and run `flutter doctor` until everything shows ✓.

## 2. Create the project
```
flutter create --org com.yourname pdf_maker
cd pdf_maker
flutter pub add google_mobile_ads image_picker pdf printing syncfusion_flutter_pdf file_picker google_mlkit_document_scanner image image_cropper path_provider permission_handler
```
Then delete the project's `lib/main.dart` and copy in **all 10 files** from this
folder's `lib/`.

> This code was written without being compiled. If `flutter run` shows an
> error (packages sometimes rename things between versions), copy the error
> message and send it to Claude to fix.

## 3. Android settings
Open `android/app/src/main/AndroidManifest.xml`.

Above the `<application` line, add:
```xml
<uses-permission android:name="android.permission.INTERNET"/>
<!-- Only for Android 8–9, to save into Documents/DocBox. Newer phones need no permission. -->
<uses-permission android:name="android.permission.WRITE_EXTERNAL_STORAGE" android:maxSdkVersion="28"/>
<uses-permission android:name="android.permission.READ_EXTERNAL_STORAGE" android:maxSdkVersion="28"/>
```
Inside `<application ...>`, add the following (this is Google's TEST app ID; replace it with your own AdMob App ID before publishing):
```xml
<meta-data
    android:name="com.google.android.gms.ads.APPLICATION_ID"
    android:value="ca-app-pub-3940256099942544~3347511713"/>
```
Also inside `<application ...>`, add the crop screen (needed by the Crop button):
```xml
<activity
    android:name="com.yalantis.ucrop.UCropActivity"
    android:screenOrientation="portrait"
    android:theme="@style/Theme.AppCompat.Light.NoActionBar"/>
```
Change the app name shown on the phone to `android:label="DocBox"`.

The project folder and code package stay `pdf_maker` (users never see these), so the commands and `import` lines above don't change.

**Saving to Documents/DocBox:** open
`android/app/src/main/kotlin/com/yourname/pdf_maker/MainActivity.kt` (the folders
follow your `--org` name). Replace everything **below its first `package` line**
with this folder's `android/MainActivity.kt` (from `import` onwards).

Open `android/app/build.gradle.kts` (or `build.gradle`) and set
`minSdk = 23` if it is lower.

## 3b. App icon (DocBox)
The icon files are in `assets/icon/`. Copy that folder into the project, then:
```
flutter pub add --dev flutter_launcher_icons
```
Add this at the bottom of `pubspec.yaml` (no spaces before `flutter_launcher_icons:`):
```yaml
flutter_launcher_icons:
  android: true
  ios: false
  image_path: "assets/icon/icon.png"
  adaptive_icon_background: "#137A50"
  adaptive_icon_foreground: "assets/icon/foreground.png"
  adaptive_icon_monochrome: "assets/icon/monochrome.png"
  min_sdk_android: 23
```
Then run:
```
dart run flutter_launcher_icons
```
This makes every icon size Android needs, including round icons and the
Android 13+ themed (one-colour) icon.

**For the Play Store listing** (upload these in Play Console > Store listing):
- `play_store_512.png`: the 512×512 app icon
- `feature_graphic_1024x500.png`: the banner shown at the top of your listing

`icon_preview.png` shows how the icon looks on different phones.

**Store screenshots** are in `assets/store/` (1080×1920, upload in this order):
01 Home · 02 Photos to PDF · 03 Edit photo · 04 Sign · 05 Compress · 06 My files · 07 Lock.
They show the app's design. Ad banners are left out, which is normal for store screenshots.
If the real app ends up looking different, replace them with real screenshots.

**Short description** (max 80 characters):
`Scan, sign, merge & compress PDFs. Works offline. Saved on your phone.`

## 4. Run it on your phone
Turn on USB debugging on your phone, plug it in, then run:
```
flutter run
```
You should see Google's **"Test Ad"** banners. That means ads are working.

## 5. Set up real ads (AdMob)
1. Sign up at https://admob.google.com.
2. Add an app (Android), then create two ad units: **Banner** and **Interstitial**.
3. Put your real IDs in:
   - `main.dart`: `bannerAdUnitId` and `interstitialAdUnitId`
   - `AndroidManifest.xml`: the `APPLICATION_ID` value (the one with `~`)
4. Never tap your own real ads. AdMob bans accounts for invalid clicks.
5. AdMob pays monthly once you reach the payment threshold. You'll need to add
   your bank and tax details in AdMob.

## 5b. Test everything
See **TESTING.md**: automatic tests (`flutter test`), an on-phone test, and a
manual checklist. Do it before every release.

## 6. Publish on Google Play
Store title: **DocBox: PDF All in One** (fits the 30-character limit).

1. Build the release file: `flutter build appbundle`
   (you first need to set up app signing: https://docs.flutter.dev/deployment/android)
2. Create a Play Console account (one-time fee) and create the app.
3. Fill in: store listing, screenshots, **privacy policy link** (required
   because of ads), Data safety form (say the app uses the AdMob SDK), and
   "Contains ads: Yes".
4. New personal accounts must run a **closed test with 12 testers for 14 days**
   before going live.
5. Link the app to AdMob in AdMob > App settings after it is live.

## Good to know
- **Scanner** needs Google Play services on the phone (almost all Android phones have it).
- **Compress** redraws each page as an image. Text in the smaller file can't be
  copied or searched. It works best on scans and photo PDFs.
- **Where PDFs go:** Documents/DocBox on the phone. On Android 8–9 the app
  asks for storage access once; if refused, PDFs are kept inside the app.
  After uninstalling and reinstalling, older PDFs are still in the Files app,
  but newer Android versions won't show them in My files (Android only lets
  an app see the files *it* created since it was installed).
- **Watermark text** uses a built-in font: English letters and numbers only.
- **Syncfusion PDF library** (used for Merge, Split, Lock, Sign and Watermark) is free under its
  Community License for individuals and small companies (under US $1M revenue).
  Read the terms at https://www.syncfusion.com/products/communitylicense.
- **Store listing tip:** use keywords people search for, like "PDF scanner",
  "image to PDF", "merge PDF" and "compress PDF", in your title and description.
