# Travel Expense — App Store listing

```
App name:        Tertiary Travel Expense
Bundle ID:       com.tertiaryinfotech.travelexpense
SKU:             travelexpense
Team ID:         GU9WTSTX9M
Platform:        iOS 17+ (iPhone + iPad, TARGETED_DEVICE_FAMILY=1,2)
Category:        Finance (primary), Travel (secondary)
Price:           Free
Age rating:      NONE override (4+); no sensitive content
Version / Build: 1.0 / <timestamp from upload script>
Profile:         "TravelExpense App Store" (manual signing, Apple Distribution)
Entitlements:    AppStore.entitlements (aps production + iCloud key-value store)
```

Subtitle (≤30):    Chat & voice trip spending
Keywords (≤100):   travel,expense,tracker,currency,converter,trip,budget,voice,itinerary,spending,holiday
Promo text (≤170): Just say "Ramen lunch 1200 yen" — the assistant logs it, converts it to
                   your home currency, and pins where you bought it. Trip planning included.

Description:
Travel Expense is the fastest way to track spending on a trip: just tell the assistant
what you spent, by typing or speaking — "Ramen lunch 1200 yen at Ichiran Shibuya" — and
it's logged, worded nicely, and converted to your home currency in one step.

• Chat-style entry — type or dictate an expense in one sentence
• On-device intelligence words each item cleanly (Apple Intelligence on supported
  devices; everything stays private and on your iPhone)
• Live conversion — foreign price and your home-currency price side by side, using
  European Central Bank reference rates (Frankfurter), with 30+ currencies
• Trip total at a glance, grouped by day
• Purchase locations — attach the shop or place; one tap opens it in Apple Maps
• Itinerary planner — plan stops day by day on an Apple Maps view, search real places,
  and get one-tap directions
• iCloud — your expenses and itinerary are stored in your personal iCloud and restore
  automatically on a new device
• No account, no ads, no tracking

Perfect for holidays, business trips, and exchange-student life: capture every coffee,
train ticket, and souvenir the moment you pay for it — in any currency — and always know
what the trip really costs in your own money.

App Review notes: see ASC_REVIEW_NOTES in .env

## Submission state (2026-07-03) — SUBMITTED ✅

- [x] Bundle ID registered via ASC API: `com.tertiaryinfotech.travelexpense` (4F77LUM8PH)
- [x] Capabilities: PUSH_NOTIFICATIONS, ICLOUD (XCODE_6) — container assignment pending portal UI (v1.1)
- [x] "TravelExpense App Store" + "TravelExpense AdHoc" profiles created via API
- [x] App record created (web UI): **6786986762**, SKU travelexpense
- [x] Build **2607030556** uploaded via altool, processed VALID, attached to 1.0
- [x] Metadata, description, subtitle, keywords, promo, URLs, copyright, review contact
- [x] Age rating 4+ (all descriptors NONE; interactive-feature booleans false)
- [x] Categories Finance/Travel; pricing Free (USA base, `${newprice}` inline-create)
- [x] contentRightsDeclaration = DOES_NOT_USE_THIRD_PARTY_CONTENT (submission blocker)
- [x] Screenshots: iPhone 6.9" (1320×2868 ×3) + iPad 13" (2064×2752 ×3)
- [x] App Privacy label published: Data Not Collected
- [x] **Submitted — WAITING_FOR_REVIEW**
- [x] Ad Hoc build installed on Alfred's iPhone 16 (device 3GPU2323CQ)

## v1.1 (after CloudKit container provisioning)

One-time step in the Apple Developer portal or Xcode (needs a signed-in session):
create iCloud container `iCloud.com.tertiaryinfotech.travelexpense`, assign it to the
App ID, re-run `scripts/asc_provision.py`, switch `CODE_SIGN_ENTITLEMENTS` back to
`TravelExpense/TravelExpense.entitlements`, bump to 1.1. SwiftData+CloudKit sync then
activates automatically (code already shipped).
