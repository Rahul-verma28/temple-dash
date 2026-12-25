# Temple Dash: launch checklist

Everything the code side can do is done. These steps need your accounts, your password or your hands.

## 1. Play the phone build (15 minutes)
The phone has version 1.0.0 (test-signed). Play 4–5 full runs and note:
- [ ] Any stutter or lag. Say where: start of the run, a new world, a set piece, a power-up.
- [ ] Anything confusing, unfair or broken.
- [ ] Whether the phone gets hot.

The first run starts with shadows off. If the phone holds 57+ fps, the next run turns them on.

## 2. Check the Tripo licence
The Raven runner and the beast chaser were made with Tripo.
- [ ] Check that your Tripo plan allows commercial use and private ownership of the models you generated.
- If it doesn't, tell me and I'll swap in free (CC0) models.

## 3. Website, privacy policy and terms (done)
The game's website is live on GitHub Pages, built from the `website/` folder:
- Home: https://rahul-verma28.github.io/temple-dash/
- Privacy Policy: https://rahul-verma28.github.io/temple-dash/privacy.html (paste this into the Play Console)
- Terms of Service: https://rahul-verma28.github.io/temple-dash/terms.html

Contact on both pages goes to the repo's GitHub Issues, so no email is shown publicly. If you'd rather show an email, ask me to add it.

## 4. Build the signed upload file
In PowerShell, in the project folder:

```powershell
powershell -ExecutionPolicy Bypass -File tools\make_release.ps1
```

- The first time, it creates your upload key at `D:\Rahul\keys\templedash-upload.jks` and asks you to choose a password.
- **Back up that file and the password.** Lose them and you can't update the game.
- It produces `build/release/TempleDash.aab`, which is the file you upload to Play.

## 5. Play Console
- [ ] Create a developer account. It's a one-time USD 25 fee plus identity verification.
- [ ] Create the app "Temple Dash: Endless Run" (Game, Free).
- [ ] Store listing: copy the text from `docs/store/listing.md`, then upload:
  - the icon `docs/store/icon_512.png`;
  - the feature graphic `docs/store/feature_graphic.png`;
  - the screenshots `docs/store/screenshots/*.png`.
- [ ] Content rating, data safety, target audience and ads ("No ads"): the answers are in `docs/store/listing.md`.
- [ ] Privacy policy URL: https://rahul-verma28.github.io/temple-dash/privacy.html

## 6. Closed test, then production
- [ ] New personal developer accounts must run a **closed test with at least 12 testers for 14 days in a row** before they can apply for production access.
- [ ] Upload the AAB to the closed testing track and add testers by email (friends and family on Android).
- [ ] Ask them to play a few times during those 14 days. Fix anything they report.
- [ ] Apply for production access in the Play Console, then roll out.

## Build facts
- Package `com.templedash.game`, version 1.0.0 (code 2).
- Min SDK 29 (Android 10), target SDK 36.
- Only permission: vibration. No internet, ads or analytics.
- The release APK is about 134 MB. The Play download is smaller, because the AAB is split per device.
- For every update, raise `version/code` in both release presets of `export_presets.cfg` before building.
