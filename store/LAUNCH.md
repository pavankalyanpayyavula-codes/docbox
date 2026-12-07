# Launching DocBox on Google Play

Already done in the project:
- App ID set to **com.pavankalyan.docbox** (permanent once uploaded)
- Release signing reads `android/key.properties` (step 2 creates it)
- Privacy policy draft: `store/privacy-policy.md`
- Store listing text and Play form answers: `store/store-listing.md`
- "Privacy settings" menu for EU/UK ad consent (an AdMob requirement)

Do the steps in order. Things only you can do (payments, accounts, passwords) are marked 👤.

---

## 1. 👤 Create accounts
1. **Play Console:** https://play.google.com/console/signup → choose **Personal** → pay the one-time US$25 → verify your identity (government ID) and your Android phone. Verification can take a few days, so start now.
2. **AdMob:** https://admob.google.com → sign up with the same Google account. You can do this while waiting for Play verification.

## 2. 👤 Create your upload key (once, and keep it safe forever)
Run this in PowerShell. It asks you to choose a password and for your name. Pick a strong password and save it in a password manager.

```powershell
& "C:\Program Files\Android\Android Studio\jbr\bin\keytool.exe" -genkey -v -keystore "$HOME\docbox-upload.jks" -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

Then create `D:\pdf_maker\android\key.properties` with this content, using your password:
```
storePassword=YOUR_PASSWORD
keyPassword=YOUR_PASSWORD
keyAlias=upload
storeFile=C:/Users/pavan/docbox-upload.jks
```
- Back up `docbox-upload.jks` and the password somewhere other than this PC, such as an encrypted USB drive or a password manager.
- Never share `key.properties` or the `.jks` file, and never upload them to GitHub (`.gitignore` already excludes them).
- When you upload, keep **Play App Signing** turned on (the default). Then if you lose the upload key, Google can reset it.

## 3. Privacy policy ✅
Live at https://pavankalyan24.vercel.app/docbox/privacy.html
It comes from your website repo (`public/docbox/privacy.html`). If you edit `store/privacy-policy.md`, update that page too.

## 4. Build the file you upload
After step 2:
```powershell
cd D:\pdf_maker; D:\flutter\bin\flutter.bat build appbundle --release
```
Upload this file: `build\app\outputs\bundle\release\app-release.aab`

Before each new upload, raise `version:` in `pubspec.yaml`, for example `1.0.0+1` → `1.0.1+2`. The number after `+` must always go up.

## 5. 👤 Create the app in Play Console
**Create app** → name `DocBox: PDF All in One` → App → Free → accept the declarations.

Then complete everything under **Dashboard → Set up your app**, using `store/store-listing.md`:
- Privacy policy URL
- App access: "All functionality is available without special access"
- Ads: Yes
- Content rating questionnaire
- Target audience: 18+
- Data safety
- Advertising ID: Yes
- Store listing: text, icon, feature graphic, screenshots

## 6. Closed test (required for new personal accounts)
1. **Testing → Closed testing → Create track** → upload `app-release.aab`.
2. Add at least **12 testers** by Gmail address. Friends and family are fine.
3. Send them the opt-in link. They must **install the app and keep it installed for 14 days in a row**.
4. Use these 14 days to work through `TESTING.md` with them and fix any problems.

The closed test can run on Google's **test** ad IDs. Clicks on test ads are safe.

## 7. 👤 Switch to real ads (before production)
1. In AdMob: **Apps → Add app → Android**, then search for DocBox once it's listed, or add it manually.
2. Create two ad units: **Banner** and **Interstitial**.
3. Send me the three IDs. I'll put them in `lib/ads.dart` and `AndroidManifest.xml`. They are the App ID with `~` and two unit IDs with `/`.
4. In AdMob, set up **Privacy & messaging → GDPR message**. The app's consent form and Privacy settings menu use it.
5. Never tap your own live ads. AdMob bans accounts for that.

## 8. Before applying for production
- [ ] Real screenshots from your phone. The ones in `assets/store/` are mock-ups and don't show Unlock PDF.
- [ ] Real AdMob IDs, with the build number raised and a new `.aab` uploaded
- [ ] `flutter run --release` on your phone: tools work, real ads show (don't tap them)
- [ ] No crashes in **Play Console → Quality → Android vitals** and in the pre-launch report

## 9. Apply for production
After 14 days with 12+ testers: **Dashboard → Apply for production**. Google asks a few questions about the test. Review usually takes from a few days up to a week or more. Then publish.

---

### Good to know
- **Syncfusion PDF library:** free under its Community License for individuals and companies under US$1M revenue. You may need to register for a free key: https://www.syncfusion.com/products/communitylicense
- **Play policy for unlocking:** the Unlock tool only works with the password, which is allowed. Don't describe it as "remove any PDF password" or "crack" in the listing.
- **Target API level:** Google requires a recent Android target each year. Run `flutter upgrade` and rebuild before each yearly update.
