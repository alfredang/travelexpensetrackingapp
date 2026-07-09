---
name: app-store-submission
description: End-to-end submission of an iOS/iPadOS app to the App Store, driven almost entirely by the App Store Connect API + Xcode CLI (no manual portal clicking where avoidable). Use when archiving, uploading a build, setting metadata/screenshots/pricing, and submitting for review. Covers the hard-won gotchas (iPhone-screenshot quirk for iPad-only apps, App Privacy being UI-only, CloudKit Production schema deploy, required fields that block submission). Also includes a Google Play Console companion section for shipping the Android twin (Play Console browser workflow + gotchas: the contact-details second-confirm dialog, closed-testing release "add bundle from library", and the "Send for review" quick-checks gate).
license: MIT
metadata:
  author: Tertiary Infotech Academy
  version: "1.0.0"
---

# App Store Submission (API-first)

Submit a native iOS/iPadOS app to the App Store with the **App Store Connect (ASC) API**
and the **Xcode command line**, doing as much as possible programmatically. This skill
captures a complete, repeatable workflow plus the non-obvious blockers that waste hours.

Use the bundled scripts in [scripts/](scripts/). Per-project values and the metadata copy
go in the project's `.env` and the template at the end of this doc.

## What the API CAN and CANNOT do

**API can:** create/read the app record, set category & pricing, set version metadata
(description, keywords, subtitle, promo text, support/marketing URLs, copyright,
**privacyPolicyUrl**), create the **App Review contact**, upload builds (via `altool`),
attach a build, upload screenshots, create a review submission, and **submit for review**.

**API CANNOT (must be done once in the web UI):**
- **App Privacy "nutrition label"** (`appDataUsages`). There is **no public API** — the
  app resource exposes no `appDataUsages` relationship; every path 404s. Set it in the UI:
  *App Privacy → Get Started → "No, we do not collect data" (if true) → Publish*.
- **Deleting an empty draft review submission** returns 403 — harmless, leave or delete in UI.

**Age rating IS settable via API** (field-tested 2026-07; earlier versions of this doc said
UI-only). The declaration hangs off **appInfos**, not appStoreVersions:
`GET /v1/apps/{id}/appInfos` → pick the PREPARE_FOR_SUBMISSION record →
`GET /v1/appInfos/{id}/ageRatingDeclaration` → `PATCH /v1/ageRatingDeclarations/{id}` with
`ageRatingOverrideV2` (`NONE` | `THIRTEEN_PLUS` | `SIXTEEN_PLUS` | `EIGHTEEN_PLUS` — the new
4/9/13/16/18 tier system). Don't also send legacy `ageRatingOverride` — that 409s
(`AGE_RATING_OVERRIDE_V1_AND_V2_NOT_ALLOWED`); setting only V2 auto-syncs V1.
`ageAssurance: false` = no ID/age-verification prompt (the 18+ override is what triggers it).
App Review notes (`appStoreReviewDetails`) remain PATCHable even after submitting for review.

Plan for one short UI visit per app for the App Privacy publish. Everything else is scriptable.

## Prerequisites (one-time per Apple account)

1. **Paid Apple Developer Program** membership (accept the latest PLA in the portal).
2. **Generate the App Store Connect API key — the ONE unavoidable portal step.**
   An ASC API key **cannot be created via API** (chicken-and-egg); the account holder must
   generate it once in the web UI. After that, this skill drives everything else without
   touching the portal. Hand the user these exact clicks:

   > 1. Sign in at <https://appstoreconnect.apple.com> as the **Account Holder / Admin**.
   > 2. **Users and Access** → top tab **Integrations** → **App Store Connect API** →
   >    **Team Keys**.
   > 3. Click **+** (Generate API Key). Name it (e.g. "automation"), set **Access = Admin**
   >    (or at least **App Manager**), **Generate**.
   > 4. **Download** the **`AuthKey_<KEYID>.p8`** — this is offered **only once**. Save it to
   >    `~/.appstoreconnect/private_keys/AuthKey_<KEYID>.p8` then `chmod 600` it.
   > 5. Copy the **Key ID** (the 10-char id in the row) and the **Issuer ID** (UUID shown
   >    above the keys list).

   These three values are all the skill needs. If a key is ever lost/leaked, **Revoke** it
   in the same screen and generate a new one.
3. Put the **Key ID** and **Issuer ID** in a local **`.env`** (gitignored) and point
   `ASC_PRIVATE_KEY_PATH` at the `.p8`. See [.env.example](.env.example). The `.p8` lives
   outside the repo and is **never** committed (`.gitignore` excludes `.env` and `*.p8`).

```bash
# .env  (gitignored)
ASC_KEY_ID=YOURKEYID
ASC_ISSUER_ID=xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx
ASC_PRIVATE_KEY_PATH=~/.appstoreconnect/private_keys/AuthKey_YOURKEYID.p8
```

Load it before running scripts: `set -a; source .env; set +a`

## The workflow

### 0. Pre-flight code checklist (in the repo)
- App icon **1024×1024, no alpha** in the asset catalog.
- `CFBundleShortVersionString` (marketing, e.g. `1.0`) and `CFBundleVersion` (build, integer,
  **bump on every upload**).
- `ITSAppUsesNonExemptEncryption = false` in Info.plist (skips the export-compliance prompt)
  — only if you use no non-exempt crypto.
- Usage-description strings for every permission (`NSMicrophoneUsageDescription`, etc.).
- `UIRequiredDeviceCapabilities = arm64` (never the legacy `armv7`).
- **`PrivacyInfo.xcprivacy`** privacy manifest (tracking false, collected types, required-reason APIs).
- For **iPad-only**: `TARGETED_DEVICE_FAMILY = 2`. For iPhone-only: `1`. Universal: `1,2`.
- **Per-config entitlements** if using CloudKit/push: Debug → `aps-environment=development`,
  Release → `production`.

### 1. Archive + upload the build (Xcode CLI)
```bash
xcodebuild -project App.xcodeproj -scheme App -configuration Release \
  -archivePath /tmp/App.xcarchive archive
xcodebuild -exportArchive -archivePath /tmp/App.xcarchive \
  -exportPath /tmp/export -exportOptionsPlist ExportOptions.plist   # method: app-store
xcrun altool --validate-app -f /tmp/export/App.ipa -t ios \
  --apiKey "$ASC_KEY_ID" --apiIssuer "$ASC_ISSUER_ID"
xcrun altool --upload-app   -f /tmp/export/App.ipa -t ios \
  --apiKey "$ASC_KEY_ID" --apiIssuer "$ASC_ISSUER_ID"
```
`altool` reads the `.p8` from `~/.appstoreconnect/private_keys/` automatically.
Build processing takes ~5–30 min; poll until state is `VALID`.

### 2. Everything else (ASC API)
Use [scripts/asc_submit.py](scripts/asc_submit.py) — it loads `.env`, mints a JWT via
[scripts/asc_jwt.swift](scripts/asc_jwt.swift), and exposes subcommands:

```bash
python3 scripts/asc_submit.py status                 # app id, version, build, blockers
python3 scripts/asc_submit.py set-metadata           # copyright, privacyPolicyUrl, URLs
python3 scripts/asc_submit.py review-contact         # App Review contact (required)
python3 scripts/asc_submit.py attach-build  --build 2
python3 scripts/asc_submit.py screenshots   --type APP_IPAD_PRO_3GEN_129 a.png b.png
python3 scripts/asc_submit.py submit                 # create review submission + submit
```

### 3. Submit for review
`submit` creates a `reviewSubmission`, adds the version as a `reviewSubmissionItem`, then
PATCHes `submitted=true`. On success the version state becomes `WAITING_FOR_REVIEW`. The
command prints any blocker codes returned in `associatedErrors`.

### 4. CloudKit Production schema deploy (if the app uses CloudKit/SwiftData+CloudKit)
**Not a review blocker, but ships broken sync if skipped.** App Store builds use the
**Production** CloudKit environment; the schema you developed against is in **Development**.
In **CloudKit Console → your container → Schema → Record Types → Deploy Schema Changes…**,
review the Development→Production diff and **Deploy**.
- A record type only exists in the schema **after a record of that type was created** in the
  Development environment. Production **cannot auto-create** new record types. So if a model
  was never exercised in dev (e.g. a rarely-used `CD_AudioNote`), its type is **absent** and
  that data won't sync until you create one record in a Debug build and **re-deploy**.

## Submission blockers cheat-sheet (the 409 `associatedErrors`)

| Blocker code / message | Fix |
|---|---|
| `appInfoLocalizations … privacyPolicyUrl` required | PATCH `appInfoLocalizations/{id}` `privacyPolicyUrl` |
| `appStoreVersions … copyright` required | PATCH `appStoreVersions/{id}` `copyright` (e.g. `2026 Acme Pte Ltd`) |
| `appStoreReviewDetail … was not found` | POST `appStoreReviewDetails` with contact name/phone/email, `demoAccountRequired` |
| `APP_DATA_USAGES_REQUIRED` | **UI-only**: App Privacy → publish "Data Not Collected" (or fill labels) |
| `SCREENSHOT_REQUIRED.APP_IPHONE_65` | See the iPhone-screenshot quirk below |

## Gotchas (the time-savers)

- **`exportArchive` fails with "Cloud signing permission error" + "No profiles found"** on a
  headless export, even with `-allowProvisioningUpdates` and API-key auth (the key may not use
  the cloud-managed distribution cert). Fix entirely via API: look up the bundle-id resource
  (`GET /v1/bundleIds?filter[identifier]=…`); match the local **Apple Distribution** cert to
  its ASC record by serial (`security find-certificate -c "Apple Distribution" -p | openssl
  x509 -noout -serial` vs `GET /v1/certificates?filter[certificateType]=DISTRIBUTION`);
  `POST /v1/profiles` with `profileType: IOS_APP_STORE`; base64-decode `profileContent` into
  `~/Library/MobileDevice/Provisioning Profiles/`; then export with a **manual** ExportOptions
  (`signingStyle: manual`, `signingCertificate: Apple Distribution`,
  `provisioningProfiles: {bundleId: profileName}`). The **archive** step works fine with
  `-allowProvisioningUpdates -authenticationKeyPath/-KeyID/-KeyIssuerID`.
- **iPhone 6.5" screenshot demanded for an iPad-only app.** The API submission validator
  spuriously requires an `APP_IPHONE_65` screenshot even when the binary is `UIDeviceFamily=2`.
  The **web UI** usually won't ask, but the **API** will. Fastest unblock: generate valid
  1242×2688 (or 1284×2778) images and upload them to an `APP_IPHONE_65` set —
  [scripts/make_iphone_screenshot.swift](scripts/make_iphone_screenshot.swift) frames an
  existing iPad capture on a branded gradient so it looks intentional, not letterboxed.
  Harmless for an iPad-only listing (the binary still determines device compatibility).
- **A stale earlier build keeps the app "universal."** If build 1 was uploaded universal
  (before you set `TARGETED_DEVICE_FAMILY=2`) and is still `VALID`, expire it
  (`PATCH /v1/builds/{id}` `expired=true`) so it stops influencing device support.
- **Screenshot upload is a 3-step dance**, not a single PUT: (1) `POST /v1/appScreenshots`
  reserve with `fileSize`+`fileName` → returns `uploadOperations`; (2) PUT the bytes to each
  operation's `url` with its `requestHeaders`; (3) `PATCH /v1/appScreenshots/{id}`
  `uploaded=true` + `sourceFileChecksum` = **MD5 hex** of the file. Then poll
  `assetDeliveryState.state == COMPLETE`.
- **Bundle ID already taken** → pick a namespaced reverse-DNS id you control
  (`com.yourorg.appname`); update `project.yml`/Info.plist and the iCloud container to match.
- **Device not registered / iCloud container mismatch** when test-installing on hardware →
  register the device UDID in the portal and ensure the iCloud container is created and
  assigned to the App ID.
- **JWT lifetime** ≤ 20 min (`exp = iat + 1200`), `aud = "appstoreconnect-v1"`, ES256.
  Regenerate per script run; don't cache.
- **Empty draft review submissions** created during testing can't be deleted via API (403).
  Ignore them or remove in the UI.
- **An approved app showing "Removed from App Store"** usually has NO `appAvailabilities`
  record, not a bad version state. Check `GET /v2/appAvailabilities/{appId}` — a 404 there
  while the version is `READY_FOR_SALE` means zero territories, so nothing is on sale. There
  is nothing left to "submit"; create the availability record (below) and it goes live.

## Territory availability (all countries) — the v2 inline-create shape

`POST /v2/appAvailabilities`. The payload is fussy in two ways that each return a 409:
`territoryAvailabilities` must be **inline-created** in an `included` array (referencing bare
territory codes gives `ENTITY_ERROR.RELATIONSHIP.INVALID`), and each included id must be a
**local id** `"${AFG}"`, not `"AFG"` (else `ENTITY_ERROR.INCLUDED.INVALID_ID`).

```python
terrs = [t["id"] for t in jget("GET", "/v1/territories?limit=200")[1]["data"]]  # 175 today
lid = lambda t: "${%s}" % t
body = {
  "data": {"type": "appAvailabilities",
    "attributes": {"availableInNewTerritories": True},   # auto-include future territories
    "relationships": {
      "app": {"data": {"type": "apps", "id": aid}},
      "territoryAvailabilities": {"data": [{"type": "territoryAvailabilities", "id": lid(t)} for t in terrs]}}},
  "included": [{"type": "territoryAvailabilities", "id": lid(t),
                "attributes": {"available": True},
                "relationships": {"territory": {"data": {"type": "territories", "id": t}}}} for t in terrs]}
call("POST", "/v2/appAvailabilities", body)   # 201
```

- The app needs an **`appPriceSchedule`** (even for free apps) or it can't be available;
  check `GET /v1/apps/{id}/appPriceSchedule`.
- The 201 response echoes `territoryAvailabilities: []` — that's a response-shaping quirk, not
  a failure. Verify with `GET /v2/appAvailabilities/{appId}/territoryAvailabilities?limit=200`.
- Setting availability on an already-approved (`READY_FOR_SALE`) version needs **no new review
  submission**. Store propagation is ~24h.

## Screenshot display types (common)

| Device | `screenshotDisplayType` | Required size (px) |
|---|---|---|
| iPad 13" / 12.9" | `APP_IPAD_PRO_3GEN_129` | 2064×2752 or 2048×2732 (portrait) |
| iPhone 6.9" | `APP_IPHONE_67` | 1290×2796 |
| iPhone 6.5" (legacy, the quirk) | `APP_IPHONE_65` | 1242×2688 or 1284×2778 |

Only the **first 3** screenshots per set appear on the install sheet.

## Google Play Console submission (Android twin) — companion

The Tertiary Infotech apps ship on **both** stores. The Android version goes through the
**Google Play Console** (web UI — there's no clean public API for the listing/review flow, so
this is browser automation, e.g. Playwright). This section captures the exact path and the
gotchas that cost hours. Dev account id used here: `4722227264647952214`.

### The end-to-end path (Draft → in review → live to testers)

A new app starts as **Draft**. To get it reviewed "like an existing closed-test app", you
**don't** just click one button — you complete app setup, then create+roll-out a **Closed
testing** release, then send everything for review together:

1. **Finish "Provide game information and create your store listing"** on the app **Dashboard**
   (must be N-of-N complete or "Send for review" stays **locked**). Items: privacy policy URL,
   sign-in details, ads, **content rating** questionnaire, **target audience** (e.g. 18+),
   **data safety**, government/financial/health declarations, store listing, **and** app
   category + contact details (see gotcha below — this is the one that silently sticks at
   "10 of 11").
2. **Closed testing track** (`Test and release → Testing → Closed testing → Manage track`):
   - **Countries / regions** tab → *Add* → **Select all rows** → **Save** (mirrors the
     all-177-countries setup of sibling apps).
   - **Testers** tab → Email lists → tick the shared lists (the Tertiary apps use **"Tester"**
     and **"tester 01"**) → **Save**. Email lists are **developer-account-level / shared across
     apps**, so the same lists appear for every app.
   - **Release**: the track may show "Create a new release" as ✓ done but have **no bundle** —
     see gotcha. Add the AAB, **Preview and confirm**, then **Save**.
3. **Publishing overview → "Send N changes for review"** → confirm. This bundles the store
   listing + app content + the closed-testing release into one review submission.
4. After **automated quick checks** (up to ~14 min) the changes go to Google; review is
   "typically within 7 days" but often far quicker. With **managed publishing OFF**, on
   approval it **auto-publishes**: the release flips to **"Available to testers on Google
   Play"** and the app's **App status** column becomes **Closed testing**. The **"In review"**
   badge in the app-list *Update status* column is **transient** — it clears once review
   completes, so its absence ≠ failure; verify via Releases overview / Publishing overview.

### Gotchas (the time-savers)

- **Store-listing contact details silently revert without the second confirm.** *Store settings
  → Store listing contact details → Edit →* fill **email** (required) + website → **Save and
  publish** opens a SECOND modal **"Publish change on Google Play?"** with its own **Save and
  publish**. If you skip that confirmation (navigate away/reload), the value shows inline for a
  moment then **reverts to empty on reload — no error, no pending-change row**. This is what
  keeps the dashboard task *"Select an app category and provide contact details"* stuck and
  *"Send for review"* locked. Always click the confirmation. (Category, by contrast, saves as a
  normal pending change with one "Save".) Tertiary values: email
  `angch@tertiaryinfotech.com`, website `www.tertiaryinfotech.com`.
- **App category is required and lives in Store settings**, not the listing. *Store settings →
  App category → Edit* → App or game + **Category** (e.g. a Sudoku game = **Puzzle**) → Save.
- **"Send app/N changes for review" is disabled for two different reasons**, shown in the same
  spot: (a) a **lock** "complete the required steps in the app dashboard" (finish app setup),
  and (b) **"Running quick checks … up to N minutes remaining"** (just wait — the button enables
  after, or queues and sends when checks pass).
- **A closed-testing release can exist with "Create a new release" ✓ but NO app bundle.**
  *Preview and confirm* then errors with **2 errors**: *"This release does not add or remove any
  app bundles"* + *"doesn't allow any existing users to upgrade…"*. Fix: go **Back** to the
  Create-release step → **Add from library** (reuse an already-uploaded AAB rather than
  re-uploading) → pick the **highest version code** → **Add to release** → Next → Save.
- **A success snackbar overlay intercepts clicks** after saving on track pages (countries/
  testers). Don't fight it — **navigate directly to the tab URL** instead, e.g.
  `…/tracks/<trackId>?tab=testers` or `?tab=countryAvailability`.
- **Benign warning:** *"This App Bundle contains native code, and you've not uploaded debug
  symbols"* is a recommendation, **not** a blocker — proceed.
- **Internal vs Closed testing are separate tracks.** An app can be live on Internal testing
  yet have an empty Closed testing track; the App-status column reflects the most-advanced
  track once published.

### Quick reference (Tertiary Infotech Play account)

```
Dev account id:   4722227264647952214
Closed testing:   Closed testing - Alpha, all 177 countries
Tester lists:     "Tester" (~26) + "tester 01" (~13)   # shared across all apps
Contact:          angch@tertiaryinfotech.com / www.tertiaryinfotech.com
Sudoku (Android): com.tertiaryinfotech.sudokuapp — Puzzle game, 18+ target audience
```

## Per-project template

Fill these per app — keep them in the project's `.env` (credentials/URLs/contact) and a short
note in the repo (identity + the marketing copy). **Values below are filled in for Sudoku.**

```
App name:        Sudoku
App ID (ASC):                             # numeric; resolved from bundle id if blank
Bundle ID:       com.tertiaryinfotech.sudokuapp
iCloud container: (none — no CloudKit; scores stored locally in UserDefaults)
Team ID:         GU9WTSTX9M               # Tertiary Infotech (paid) — same team as RunTrack GPS
Platform:        iOS 16+ (iPhone only, TARGETED_DEVICE_FAMILY=1)
Category:        Games (primary subcategory: Puzzle; secondary: Board)
Price:           Free
Age rating:      13+ (ageRatingOverrideV2=THIRTEEN_PLUS; in-app gate says 14+) — see below
Version / Build: 1.1 / 3                   # bump CFBundleVersion on every upload
```

> Project-specific notes for Sudoku:
> - **iPhone-only** (`TARGETED_DEVICE_FAMILY = 1`) — set in `project.yml`. The iPhone-screenshot
>   sets you need are `APP_IPHONE_67` (1290×2796) and/or `APP_IPHONE_65` (1242×2688).
> - **No permissions** — the app requests no location/camera/mic, so there are no usage strings
>   to add. App Privacy → **Data Not Collected** (scores/history stay on-device in UserDefaults).
> - **No CloudKit** — skip the "CloudKit Production schema deploy" step entirely.
> - **Age rating 13+ via API (since v1.1).** All content descriptors are NONE; the rating is
>   pinned with `ageRatingOverrideV2 = THIRTEEN_PLUS` on the appInfo's ageRatingDeclaration
>   (see the API note near the top). v1.0 shipped with the 18+ override
>   (`EIGHTEEN_PLUS`), which is what triggered Apple's age/ID-verification behaviour — removed
>   in v1.1. The app shows a one-time in-app **14+ age gate** on first launch (`AgeGateView`,
>   single tap, no ID); mention it in the App Review notes so the 13+ rating reads as
>   intentional.
> - Pre-flight already done in-repo: 1024 icon (no alpha), `ITSAppUsesNonExemptEncryption=false`,
>   `UIRequiredDeviceCapabilities=arm64`, `PrivacyInfo.xcprivacy`, `ExportOptions.plist`.

Marketing copy to paste into the version localization (subtitle ≤30 chars, keywords ≤100
chars CSV, promo text ≤170 chars, description ≤4000 chars):

```
Subtitle:    Classic number puzzles
Keywords:    sudoku,puzzle,number,logic,brain,board game,grid,classic,offline,hints
Promo text:  Unlimited Sudoku puzzles with four difficulty levels, smart hints, mistake
             tracking, pencil notes, and local high scores — all offline.
Description: Sudoku is a clean, offline number-puzzle game for grown-ups. Every puzzle is
             generated on your device with a guaranteed unique solution, so you never run
             out and never see the same grid twice. Choose from four difficulty levels —
             Easy, Medium, Hard, and Expert — and solve at your own pace.

             • Four difficulty levels, from gentle warm-ups to ruthless Expert grids
             • Smart hints whenever you ask — reveal the right number for any cell
             • Pencil notes (candidates) with optional auto-cleanup
             • Conflict and same-number highlighting you can toggle on or off
             • Optional 3-strike challenge mode for mistake-free runs
             • A timer, scoring, and full game history kept entirely on your iPhone
             • 100% offline and private — nothing ever leaves your device

             Track your best times and scores per difficulty, resume any game you leave,
             and train your brain one grid at a time.
```
