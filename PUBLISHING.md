# Publishing Nextute on Google Play and the App Store

The phone apps use the same code as https://nextute-app.vercel.app, wrapped with **Capacitor**. The Android and iPhone apps are built in the cloud by **Codemagic**, so you don't need Android Studio or a Mac.

- App name: **Nextute**
- Package / bundle ID: **com.nextute.app** (it can never be changed after the first upload)
- Version: comes from `package.json` (`1.0.0`). The build number goes up automatically with every Codemagic build.

---

## Step 0. One-time setup (about 30 minutes)

1. **Put the code on GitHub.** Create a free GitHub account and a new *private* repository called `nextute-app`. Upload everything in the `Nextute App` folder, either by dragging the files onto GitHub's "uploading an existing file" page or with GitHub Desktop.
2. **Connect Vercel to the repo** (optional but recommended). In Vercel, open project `nextute-app` → Settings → Git → Connect `nextute-app`. From then on, every change you push updates the website automatically.
3. **Sign up at https://codemagic.io** with GitHub, then add the `nextute-app` repository. Codemagic picks up `codemagic.yaml` on its own.
4. **Supabase:** go to Authentication → URL Configuration → Redirect URLs and add both of these:
   - `https://nextute-app.vercel.app`
   - `com.nextute.app://auth-callback` (this lets Google sign-in return to the phone app)

---

## Android – Google Play

### A. Create the upload key (once; keep it safe forever)
In Codemagic, go to **Team settings → Code signing identities → Android keystores** and either upload a keystore or generate one. Name the reference **`nextute_upload_key`**, which is the name `codemagic.yaml` expects.
Download a backup of the keystore and its passwords, and store them somewhere safe such as a password manager. Google Play App Signing keeps the real signing key, so if this upload key is ever lost, Google can reset it.

### B. Build
In Codemagic, run the workflow **"Nextute – Android (Google Play)"**. After about 10–15 minutes you'll get **`app-release.aab`**, both by email (admin@nextute.com) and on the build page.

### C. Play Console
1. Create a developer account at https://play.google.com/console ($25 one-time). For a company account, choose **Organization** and register it as Nextute Edtech Private Limited. This needs a free D-U-N-S number. Organization accounts skip the rule below.
2. **Personal accounts only:** before you can publish publicly, you must run a *closed test* with at least **12 testers for 14 days**. Add 12+ Gmail addresses (team, friends, campus ambassadors) under Testing → Closed testing.
3. Go to Create app → Name "Nextute", category **Education**, Free.
4. Upload `app-release.aab` under Testing (internal or closed) first, then Production.
5. Fill in the store listing using the text below, plus:
   - Privacy policy URL: **https://nextute-app.vercel.app/privacy.html**
   - App access: give reviewers a **test student login and a test institute login** (create them in the app; their passwords must not be personal ones)
   - Data safety: see the answers below
   - Content rating questionnaire: Education, no violence, no gambling. The app has user-generated content (reviews), which is moderated by Nextute.
   - Target audience: 13–17 and 18+. Because 13–17 is included, Google applies its Families rules. The app has no ads, which keeps this simple.
6. Send it for review. Review usually takes 1–7 days.

**Later updates:** run the Android workflow again and upload the new `.aab`. If you want, you can also enable automatic uploads in `codemagic.yaml` with a Google Play service account.

---

## iPhone – App Store (no Mac needed)

1. **Apple Developer Program:** enrol at https://developer.apple.com/programs ($99/year). As a company you'll need the D-U-N-S number here too. Apple's review of the account itself can take a few days.
2. **App Store Connect API key:** go to App Store Connect → Users and Access → Integrations → **App Store Connect API** → generate a key with **App Manager** access. Download the `.p8` file (you can only download it once) and note the Issuer ID and Key ID.
3. **Codemagic:** go to Team settings → Integrations → **Developer Portal** → Connect. Name the key **`Nextute App Store Connect`** (`codemagic.yaml` uses this name) and upload the `.p8`, Issuer ID and Key ID.
4. **App Store Connect:** go to Apps → **+ New App** → iOS, name "Nextute", bundle ID `com.nextute.app` (register it under Certificates, Identifiers & Profiles if it isn't listed), SKU `nextute-app`, primary language English (India).
5. **Build:** in Codemagic, run **"Nextute – iOS (App Store)"**. Codemagic creates the signing certificate, builds on a cloud Mac and uploads the build to **TestFlight**.
6. In App Store Connect, add screenshots (6.7" and 6.5" iPhone), the description below, privacy policy URL, support URL (https://nextute.com), App Privacy answers (same data as the Data safety list below) and a **demo login** for reviewers. Then select the TestFlight build → **Submit for Review**.

**Notes on Apple's rules (already handled in the code):**
- **Account deletion is in the app** (Profile → Delete my account), which Apple and Google both require.
- **Google sign-in is hidden in the iPhone app.** If an app offers Google login, Apple requires Sign in with Apple as well. iPhone users sign in with email instead. Sign in with Apple can be added later if you want it.
- **Apple can reject apps that only show a website.** This one has real app features: classroom, timed tests, planner and deep links. Expect reviewers to use the demo accounts heavily, so put some sample content in them (a test, a lecture, a planner entry).

---

## Store listing text (copy and paste)

**App name:** Nextute
**Short description (80 chars):** Find local coaching institutes, learn with your institute and take tests.

**Full description:**
Nextute helps students find the right coaching institute and keep learning in one app.

FOR STUDENTS
• Discover and compare local coaching institutes near you: exams, fees, timings, facilities and reviews
• Enquire or join your institute in a tap
• Your classroom in your pocket: lecture planner, video lectures and class notes from your teachers
• Timed MCQ tests with instant results, solutions and your rank
• Explore Nextute courses and 1:1 mentorship from IIT and AIIMS mentors for JEE and NEET

FOR INSTITUTES
• Free listing on Nextute so local students can find you
• Approve students and organise them into batches
• Plan lectures, upload lectures and notes, and run auto-graded tests
• See test results and manage student enquiries in one dashboard

Nextute is made by Nextute Edtech Private Limited, Bihar, India.

**Category:** Education
**Contact email:** admin@nextute.com · **Phone:** 7870730626 · **Website:** https://nextute.com

## Data safety / App Privacy answers
| Data | Collected | Why | Shared |
|---|---|---|---|
| Name, email, phone | Yes | Account, institute enquiries, support | With the institute the user contacts or joins |
| City, class | Yes | Personalise institutes and courses | No |
| App activity (tests, reviews, enquiries) | Yes | App functionality | Test scores are shared with the user's institute |
| Files the user uploads (institutes) | Yes | App functionality | Shown to that institute's students |
| Location, contacts, photos, ads ID | No | – | – |

Data is encrypted in transit (HTTPS). Users can request deletion in the app. No ads and no data sale.

---

## Testing on your own phone before the stores
- **Android:** each Codemagic build also lets you install the app on your phone through Play Console internal testing, which is the quickest route.
- **iPhone:** install the **TestFlight** app and accept the invite sent by App Store Connect.
