# Testing DocBox

There are three layers of testing. Do all three before every Play Store release.

## 1. Automatic tests (on your computer, ~1 minute)

One-time setup, inside the project folder:
```
flutter pub add --dev path_provider_platform_interface plugin_platform_interface
flutter pub add --dev 'integration_test:{"sdk":"flutter"}'
```
Copy this folder's `test/` and `integration_test/` folders into the project.

Run:
```
flutter analyze      # finds code mistakes and typos
flutter test         # runs all unit and widget tests
```
Everything should say **All tests passed!** If something fails, copy the
output and send it to Claude.

| File | What it checks |
|---|---|
| `test/utils_test.dart` | Page ranges like `1-3, 5`, file name cleaning, sizes like "2.5 MB" |
| `test/pdf_tools_test.dart` | Merge, Split, Lock (password really needed), Watermark, page numbers, Sign, broken files |
| `test/edit_image_test.dart` | Rotate, shrink, every filter, brightness, contrast |
| `test/my_files_test.dart` | Saving to Documents/DocBox (with a fake Android side) and inside the app: never overwriting, newest first, rename, delete, errors |
| `test/widgets_test.dart` | Home tiles, screens open, Photos to PDF buttons, the Name dialog, small phones, large text |

## 2. On-phone automatic test (~2 minutes)

Plug in your phone (USB debugging on) or start an emulator, then:
```
flutter test integration_test
```
This opens the real app, visits every tool, and checks that test ads load.

## 3. Manual checklist (by hand, ~30 minutes)

Some things need a person: the camera, file pickers, the scanner, the share
sheet and ads. Test on **two phones if you can**: one cheap or old phone
(Android 8–10, 2–3 GB RAM) and one newer phone. Tick each box.

### Scan document
- [ ] Scan 1 page: edges are found, page is cropped and straight
- [ ] Scan 5 pages in one go; all 5 appear in order
- [ ] Use a filter (B&W) in the scanner; it shows in the PDF
- [ ] Import from gallery inside the scanner
- [ ] Press back in the scanner: no error message, nothing breaks

### Photos to PDF
- [ ] Choose 10 photos from the gallery
- [ ] Take a photo with the camera (allow camera when asked)
- [ ] Drag pages to reorder; PDF has the new order
- [ ] Rotate a page; it's rotated **the same way** in the PDF
- [ ] Delete a page
- [ ] Options: A4 vs Letter, margin on/off, page numbers on/off: all show in the PDF
- [ ] 30+ photos: no crash, no freezing for more than a few seconds

### Edit photo
- [ ] Crop: drag corners, confirm; the crop shows in the list and the PDF
- [ ] Cancel crop: photo is unchanged
- [ ] Each filter: Original, Magic colour, Grayscale, Black & white
- [ ] Brightness and contrast sliders change the preview
- [ ] Reset brings back the original
- [ ] Back without Done: photo is unchanged

### Sign PDF
- [ ] Draw a signature, use it; drag and resize it on the page
- [ ] Close and reopen the app: signature is remembered
- [ ] Redraw replaces it
- [ ] Multi-page PDF: opens on the last page; arrows change pages
- [ ] Signature lands **exactly** where it was placed in the saved PDF

### Merge / Split
- [ ] Merge 3 PDFs; drag to reorder; result has all pages in that order
- [ ] Split with `1-3, 5`, `5-1` and `2`: correct pages in the right order
- [ ] Invalid input (`0`, `99`, `abc`): a clear error, no crash

### Compress
- [ ] Compress a 5–10 MB scanned PDF with each level: sizes go down, still readable
- [ ] An already tiny PDF shows the "already small" message

### Lock
- [ ] Lock with a password; open the result in another app (Drive, Adobe): it asks for the password, and the password works
- [ ] Passwords that don't match / are too short: clear error

### Unlock
- [ ] Unlock a PDF you locked with DocBox: right password makes a copy that opens in Drive/Adobe with no password
- [ ] Wrong password: "Wrong password" under the box, no crash, can try again
- [ ] A PDF without a password: message says it already opens without one
- [ ] A bank statement or other real locked PDF opens after unlocking

### Watermark
- [ ] COPY watermark: light and diagonal on every page
- [ ] Page numbers "1 / N" at the bottom of every page

### Problem files (try these in Merge, Split, Lock, Sign, Watermark)
- [ ] Error message for a locked PDF suggests Unlock PDF
- [ ] A PDF that is **already password-locked**: friendly message, no crash
- [ ] A broken or renamed non-PDF file: friendly message
- [ ] A very large PDF (100+ pages, 50 MB): works or fails politely

### Save, share and My files
- [ ] After saving: message says **"Saved to Documents/DocBox"**
- [ ] Open the phone's **Files app** > Documents > DocBox: the PDF is there and opens
- [ ] Rename and delete in My files also change it in the Files app
- [ ] Uninstall the app: the PDFs are **still** in Documents/DocBox
- [ ] Android 8 or 9 phone/emulator: storage permission is asked once; if you
      tap Deny, saving still works (message says "inside the app")
- [ ] Name dialog appears; Cancel saves nothing
- [ ] Saved files appear in My files, newest first
- [ ] Same name twice → "Name (2).pdf"
- [ ] Share to WhatsApp, Gmail, and "Save to Files/Drive" all work
- [ ] Open a file in My files: preview, Share and Print work
- [ ] Rename (including to a name that's taken), Delete (with confirm)

### Ads (test IDs only!)
- [ ] "Test Ad" banner on every screen, never covering buttons
- [ ] Full-screen ad after making a PDF, then the share screen opens
- [ ] Make 2 PDFs within a minute: only **one** full-screen ad
- [ ] Airplane mode: app still works fully, just no ads
- [ ] Consent form: test as an EU user, see below

To test the EU consent form, temporarily add this in `ads.dart` and
remove it before release:
```dart
ConsentRequestParameters(
  consentDebugSettings: ConsentDebugSettings(
    debugGeography: DebugGeography.debugGeographyEea,
    testIdentifiers: ['YOUR-DEVICE-ID'], // printed in the logs on first run
  ),
)
```

### Phone settings
- [ ] Dark mode: everything readable
- [ ] Largest font size (Settings > Display): nothing cut off
- [ ] Rotate the phone to landscape: nothing breaks
- [ ] Switch apps mid-task and come back: work not lost or crashed
- [ ] Hindi phone language: app still works (file names in Hindi save fine)

## 4. Before every release
- [ ] Run `flutter run --release` and repeat a few checks. Release builds
      sometimes behave differently.
- [ ] Ad IDs in `ads.dart` and `AndroidManifest.xml` changed to **your real IDs**
- [ ] Version number increased in `pubspec.yaml` (e.g. `1.0.1+2`)
- [ ] Upload to **Closed testing** first. Play Console runs a free
      **pre-launch report** on real devices. Fix any crashes it finds.
- [ ] Ask your 12 testers to try the checklist sections above
- [ ] Check Play Console > **Android vitals** for crashes after launch
