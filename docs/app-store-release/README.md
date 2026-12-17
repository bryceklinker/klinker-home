# Releasing Family Sync to the App Store (unlisted)

Family Sync ships as an **Unlisted App Store app**: a normal, Apple-reviewed
App Store app that doesn't show up in search or browse. People install it
from a direct link. That fits a family-only app with an allowlist.

This README lists only the steps **you, the account owner,** must take by
hand. The work in the repo is tracked elsewhere:
- project changes (icon, privacy manifest, export compliance, build numbers): issue #4
- requirements that arrive with sign-in and sync: issue #5
- CI that builds, tests, archives and captures App Store screenshots: `.github/workflows/frontend-ci.yaml`

TestFlight is not used.

## 1. Developer account (once)
1. Confirm team `8WPTB2Y46J` is a paid **Apple Developer Program**
   membership ($99/year). A free personal team can't upload to App Store Connect.
2. Sign Xcode into the account in **Xcode → Settings → Accounts**. Local
   device builds and archives fail with "No Accounts" until you do.
3. In [developer.apple.com](https://developer.apple.com/account) →
   Certificates, IDs & Profiles → Identifiers, check that the App ID
   `com.klinker.familysync` exists. Xcode's automatic signing creates it on
   the first device build or archive.

## 2. App Store Connect app record (once)
1. In [App Store Connect](https://appstoreconnect.apple.com) → Apps → **+** →
   New App, set:
   - platform: iOS
   - name: e.g. "Family Sync". Names must be unique on the App Store, so have a fallback ready.
   - primary language
   - bundle ID: `com.klinker.familysync`
   - SKU: any unique string, e.g. `family-sync`
   - user access: full access
2. Fill in **App Information**: category, content rights, and age rating
   (answer the questionnaire; this app has no objectionable content).
3. **Pricing and Availability**: free, in the countries where your family lives.

## 3. Privacy (before the first submission)
1. Publish a **privacy policy** at a public URL and enter it in App
   Information. It's required even though increment 1 collects nothing.
   Give the policy page a short "contact us" line, and use the same page as
   the **support URL**.
2. Answer the **App Privacy** questionnaire:
   - **Increment 1 (local-only):** "Data Not Collected".
   - **Once sign-in and sync ship:** update it per issue #5.

## 4. Listing content (per version)
1. **Screenshots:** download the `app-store-screenshots` artifact from the
   latest green `frontend-ci` run on `main` and upload the images for the
   iPhone size App Store Connect asks for. The app is iPhone-only, so it
   needs no iPad screenshots.
2. Write the description, keywords and promotional text, plus "What's New"
   for updates.
3. Set the version number to match `MARKETING_VERSION` in
   `source/frontend/project.yml`.

## 5. Upload a build
CI archives the app but doesn't upload it. Until there's an upload job:
1. Check out the commit to release; it must have a green `frontend-ci` run.
2. Raise `CURRENT_PROJECT_VERSION` above the last uploaded build (issue #4
   tracks automating this).
3. Run `cd source/frontend && xcodegen generate`. Then, in Xcode, go to
   **Product → Archive** with the "Any iOS Device" destination, and in
   **Organizer → Distribute App → App Store Connect → Upload**.
4. Wait for the "processing complete" email, then fix any issue it reports
   (missing icon, privacy manifest and so on).

## 6. Submit for review as unlisted
1. On the version page, select the processed build, then fill in the
   **review notes** and contact details.
   - Once sign-in exists, give App Review a way in: add a review Apple ID
     to the allowlist (issue #5).
2. Request **unlisted distribution** with Apple's
   [unlisted app request form](https://developer.apple.com/support/unlisted-app-distribution/).
   Describe the audience as "a single family, access restricted by allowlist".
   Apple has to approve this. Do it before or alongside the first submission.
3. **Submit for Review.** After approval, release it manually or
   automatically. The unlisted app's App Store link is on the app's page in
   App Store Connect. Share it with the family.

## 7. Every later release
1. Merge to `main` with a green `frontend-ci` run.
2. Bump `MARKETING_VERSION` for user-visible changes. The build number must
   always increase.
3. Repeat steps 4–6. The unlisted status carries over to new versions.
