# Mizo Live — Flutter Frontend (v2, 2026-11-14)

Premium live-streaming app frontend built with **Flutter** (Dart), using **zero
third-party packages** — every animation and visual effect is hand-rolled with
the Flutter framework (AnimationController, CustomPainter, Tween).

## App flow

**Splash → Login → Register (link on the Login page) → Onboarding → Home**

- Login: phone/email tabs, Google & Facebook buttons, "Create an account" link.
- OTP screen: 6-digit boxes with auto-advance and a resend timer. In this
  frontend phase the OTP is in **testing mode — any complete code is accepted**
  (real SMS/email verification connects in the backend phase).
- Register collects name, username and contact, then OTP, then a 3-step
  onboarding (interests, follow hosts, welcome bonus of 100 coins — credited
  for real in app state).

## What's inside

- **Home** — promo/events carousel (auto-sliding banners), category pills with
  real filtering, live room grid with animated covers, verified (blue tick)
  hosts, skeleton loading, pull-to-refresh, **Top Hosts ranking with
  Daily/Weekly tabs**, **PK Arena quick-entry card**.
- **Discover / Search** — Top Hosts (Daily/Weekly), PK Zone banner, live grid;
  search with **trending searches (ranked, with up/down arrows)**, hot tags,
  and results split into "Top Hosts" / "Live now" sections.
- **Live Room** — animated stage, live chat + own messages, floating hearts,
  gift sheet (12 gifts, 3 tiers) with full-screen gift animations (rays +
  confetti), **gift COMBO counter** (same gift sent repeatedly builds an
  animated x2, x3… counter), **Fans leaderboard sheet** (top gifters),
  **viewers list sheet**, **VIP entry flair banner** ("entered the room"),
  **pinned host comment**, PK battle mode with animated score bar, follow
  toggle, host mode with an End Live summary that credits earned diamonds,
  host **Charm Level** badge next to the host name.
- **Audio Room** — seat grid with speaking pulse rings, mic toggle, chat, gifts.
- **Go Live** — title/category/mode setup, **cover gradient presets**,
  **beauty filter chips** (visible tint on the cover preview), and a
  **full-screen Preview & Go Live** screen before the stream starts.
- **Levels** — every user has a **Wealth Level** (grows by spending coins /
  recharging) and hosts carry a **Charm Level** (grows with diamonds
  received); the profile shows both with animated progress bars and
  XP-to-next.
- **Daily Rewards** — 7-day check-in calendar (10→300 coins, streak tracking,
  claim animation) plus daily tasks with progress bars (watch rooms, send a
  gift, follow hosts, go live), reachable from Profile and Wallet.
- **Wallet** — coin packages that really credit the balance (JazzCash /
  Easypaisa / Card selection), diamond earnings, payout request, history.
- **VIP** — plans that really activate (badge + privileges state), level
  progress.
- **Profile / Host profiles** — blue tick where verified, follow/unfollow,
  fans ranking, past lives, Edit Profile (saves), Settings, Logout.
- **Messages & Notifications** — thread list with unread badges, chat screen
  with stickers/voice pill/gift sending, notification centre.

All money flows (recharge, gifts, VIP) run against local app state in this
phase and behave exactly like the real thing — no placeholder buttons.

## Tests

`flutter test` — **28/28 passing**:

- `test/state_test.dart` (15 unit tests): level thresholds & XP math, coin
  spend/earn rules, insufficient-funds safety, follow toggle + counter,
  VIP activation, check-in streak rules (same-day, next-day, skipped day,
  day-7 reward), one-time task rewards, activity counters.
- `test/app_flow_test.dart` (10 widget tests): boot → login, login + OTP →
  home, register → onboarding → home, all bottom-nav tabs, live room chat,
  gift purchase & coin deduction, gift combo counter, insufficient-coins
  refusal, follow toggle, fans sheet, VIP subscribe, daily check-in claim.
- `test/overflow_test.dart` (3 device sizes — 360×640, 390×844, 430×932):
  every main screen and both live-room modes must render with **zero
  RenderFlex overflow exceptions**.

`flutter analyze` — **0 errors, 0 warnings**.

## Build & run

Requirements: Flutter (stable), Android SDK 35+, JDK 17.

```bash
flutter pub get
flutter run                 # on a connected device/emulator
flutter build apk --release # installable release APK
```

> Note: `android/app/build.gradle.kts` pins `compileSdk/targetSdk = 35` for
> the machine this frontend was authored on. On a machine with Android SDK 36
> installed you may remove those two overrides to use Flutter's defaults.
> Release signing currently falls back to the debug key (demo phase, per the
> project config) — replace with the client's keystore before a store release.

### This delivery's APK (Pak-Live.apk)

The authoring sandbox blocks the Gradle daemon's loopback sockets, so the
shipped APK was assembled with the official Flutter release pipeline by
hand — the same artifacts Gradle itself would produce:

1. `flutter assemble … release_android_application` per ABI → AOT `libapp.so`
   + `flutter_assets` (release mode via gen_snapshot).
2. Engine `libflutter.so` extracted from the official engine `flutter.jar`
   and symbol-stripped (170 MB → 11.3 MB arm64 / 8.5 MB armv7).
3. `MainActivity` + `GeneratedPluginRegistrant` compiled with `javac`
   against the official embedding jar; AndroidX dependencies resolved from
   Google Maven; dexed with D8 (minSdk 24).
4. Resources compiled/linked with `aapt2` (real launcher icon set incl.
   adaptive icons), packaged, zipaligned, and signed (v2 + v3 schemes).

| | |
|---|---|
| File | `Pak-Live.apk` — 34.4 MB |
| Package | `com.mizolive.app` |
| Label | `Mizo Live` |
| Version | versionName `1.0.0`, versionCode `1` |
| ABIs | `arm64-v8a` + `armeabi-v7a` (universal) |
| Min / Target SDK | 24 (Android 7) / 35 |
| Signature | APK Signature Schemes v2 + v3 verified |

Not yet done: running this APK on a physical device/emulator — the build
sandbox has neither. First install on a phone is the remaining check.

## Backend phase — how it connects

- `lib/services/api_service.dart` — every call already returns the API
  contract shape `{ok: true, data: ...}` with the real endpoint written as a
  TODO comment next to it.
- **One config point:** `ApiConfig.baseUrl` (`https://api.mizolive.app/v1`,
  HTTPS) — change it there and the whole app follows.
- **Auth token:** `AuthTokenStore` is an abstraction with an in-memory
  implementation for this phase; swap in secure storage
  (e.g. flutter_secure_storage / Keystore) in the backend phase — no call
  sites change. No secrets or API keys are hardcoded anywhere in the code.
- Streaming (RTC), payments (JazzCash/Easypaisa/cards) and real OTP plug into
  the Live Room, Wallet and OTP screens respectively; the UI and state flows
  are already shaped for them.

## Project layout

```
lib/
  main.dart               app entry + stage flow (splash/login/home)
  theme/app_theme.dart    design tokens (dark premium + Pakistan green + gold)
  data/mock_data.dart     hosts, rooms, gifts, packages, threads
  data/levels.dart        Wealth / Charm level curves and progress
  state/app_state.dart    single source of truth (coins, VIP, follows, levels, streaks)
  services/api_service.dart  API layer, base URL config, token store
  widgets/                shared UI (avatars, badges, blue tick, chips, hearts, gifts)
  screens/                all screens (incl. rewards_screen.dart)
test/
  state_test.dart         wallet / levels / rewards unit tests
  app_flow_test.dart      end-to-end widget flows
  overflow_test.dart      zero-overflow gate at 3 phone sizes
```
