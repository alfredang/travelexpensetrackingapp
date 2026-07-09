# Tertiary Travel Expense — Chat & Voice Trip Spending for iOS

A native iOS app that makes travel expense tracking effortless: **tell the assistant what
you spent — by text or voice** — like *"Ramen lunch 1200 yen at Ichiran Shibuya"*, and it's
parsed on-device, worded nicely, converted to your home currency with live rates, pinned to
the place you bought it, and stored in your personal iCloud. A built-in **itinerary planner**
puts your trip stops on an Apple Maps view with one-tap directions.

## Download

<a href="https://apps.apple.com/us/app/tertiary-travel-expense/id6786986762">
  <img src="https://developer.apple.com/assets/elements/badges/download-on-the-app-store.svg" alt="Download Tertiary Travel Expense on the App Store" height="60">
</a>

[![App Store](https://img.shields.io/badge/App%20Store-Available-0D96F6?logo=apple&logoColor=white)](https://apps.apple.com/us/app/tertiary-travel-expense/id6786986762)
[![Version](https://img.shields.io/badge/version-1.0-blue)](https://apps.apple.com/us/app/tertiary-travel-expense/id6786986762)

> **Tertiary Travel Expense** 1.0 is **live on the App Store** in all 175 territories, as a
> universal iPhone + iPad app. Free, no account, no ads, no tracking.

![Travel Expense — assistant chat](appstore-screenshots/1-assistant.png)

## Features

- 💬 **Assistant chat** — the app's front door: describe an expense *or a plan* in one
  sentence, by text or with the mic. "Ramen lunch 1200 yen at Ichiran" logs an expense;
  "Visit Tokyo Tower tomorrow 10am" lands on the itinerary.
- 🍎 **Apple Intelligence on-device** — on iOS 26+ devices with the system model available,
  the assistant uses Apple's FoundationModels framework (guided generation) to classify
  expense vs. itinerary, word the item, and extract the amount, currency, and place;
  everywhere else a deterministic parser takes over. Both paths are fully local; amounts
  are anchored to the deterministic number and dates come only from `NSDataDetector`, so
  money and clocks never hallucinate.
- ⚙️ **Settings** — set the local (spending) currency used when you don't say one, and the
  home currency everything converts to; changing it re-converts the whole list.
- ✏️ **Editing** — tap any expense or itinerary row to fix typos, amounts, dates, or places.
- 🎙️ **Voice capture** — native `SFSpeechRecognizer` speech-to-text, preferring the
  on-device engine; the microphone is only touched when you tap the mic.
- 💱 **Live currency conversion** — foreign price and home-currency price side by side via
  the free, key-less [Frankfurter](https://frankfurter.dev) API (European Central Bank
  reference rates, 30+ currencies). The API base URL ships in `Info.plist`
  (`CurrencyAPIBaseURL`). Pull to refresh; switch preferred currency any time and the whole
  list re-converts.
- 🧾 **Expense list** — item name, date, foreign price, converted price, grouped by day
  with a sky-blue trip-total card.
- 📍 **Purchase locations → Apple Maps** — attach the shop/place (MapKit autocomplete);
  tapping it opens Apple Maps.
- 🗺️ **Itinerary planner** — plan stops day by day, search real places, see them as
  markers on a MapKit map, get one-tap Apple Maps directions.
- ☁️ **iCloud storage** — v1.0 mirrors all data to iCloud Key-Value storage so a fresh
  install on a new device restores your trip automatically; full SwiftData + CloudKit
  private-database sync is already implemented and activates in v1.1 once the CloudKit
  container is provisioned.
- 💬 **Feedback & About** — house-style tabs (WhatsApp feedback, developer info, data
  source attribution, version).

## Tech Stack

![Swift](https://img.shields.io/badge/Swift-5-FA7343?logo=swift&logoColor=white)
![SwiftUI](https://img.shields.io/badge/SwiftUI-iOS%2017+-0071E3?logo=apple&logoColor=white)
![SwiftData](https://img.shields.io/badge/SwiftData-iCloud-1B72E8?logo=icloud&logoColor=white)
![MapKit](https://img.shields.io/badge/MapKit-Apple%20Maps-34C759?logo=apple&logoColor=white)
![Speech](https://img.shields.io/badge/Speech-on--device-5856D6?logo=apple&logoColor=white)
![XcodeGen](https://img.shields.io/badge/XcodeGen-project.yml-2C2C2C)

## Architecture

```
TravelExpense/
├── App/       TravelExpenseApp.swift    — @main, SwiftData container (CloudKit-ready)
├── Models/    Expense.swift             — CloudKit-safe expense model
│              ItineraryItem.swift       — CloudKit-safe itinerary stop
│              ChatMessage.swift         — in-memory chat bubbles
├── Services/  ExpenseAssistant.swift    — Apple Intelligence parsing + deterministic fallback
│              CurrencyService.swift     — Frankfurter rates (URL from Info.plist)
│              SpeechRecognizer.swift    — native speech-to-text
│              CloudBackup.swift         — iCloud key-value mirror (v1.0 sync)
│              AppleMaps.swift           — open places in Apple Maps
├── Theme/     Theme.swift               — sky-blue tokens (auto dark mode)
└── Views/     MainTabView, AssistantChatView, ExpenseListView, ExpenseDetailView,
               ItineraryView, AddItineraryItemView, ItineraryEditView, SettingsView,
               LocationSearchModel, FeedbackView, AboutView
```

## Getting Started

```bash
# Requirements: Xcode 26+, XcodeGen (brew install xcodegen)
xcodegen generate
open TravelExpense.xcodeproj
```

Build & run on the **iPhone 17** simulator, or select your device.

## Permissions

- **Microphone / Speech Recognition** — requested only when you first tap the mic.
- **Location (when in use)** — only to show your position on the itinerary map.

No account, no ads, no tracking. `PrivacyInfo.xcprivacy` declares **no data collection**.

## Release

Shipping on the App Store as **1.0**, available in all 175 territories.

- `scripts/asc_provision.py` — registers the bundle ID, capabilities, and mints the
  "TravelExpense App Store" provisioning profile via the App Store Connect API.
- `.claude/skills/ios-auto-release/scripts/upload_binary.sh` — archive → export → upload
  (manual signing, ASC API key). See `STORE_LISTING.md` for the listing copy and the
  submission checklist.
- `.claude/skills/app-store-submission/SKILL.md` — the API-first submission workflow,
  including the `POST /v2/appAvailabilities` payload used to open the app to every territory.

## Acknowledgements

- Exchange rates: [Frankfurter](https://frankfurter.dev) — European Central Bank reference rates.
- Developed by **Tertiary Infotech Academy Pte Ltd** — [tertiaryinfotech.com](https://www.tertiaryinfotech.com)

---

🤖 Built with [Claude Code](https://claude.com/claude-code)
