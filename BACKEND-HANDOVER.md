# Mizo Live — Frontend Handover for Backend Developer
Build: 2026-11-14 (VIP redesign). Flutter app (see pubspec.yaml for packages).

## Connect the backend — ONE place
`lib/services/api_service.dart` → `ApiConfig.baseUrl` mein backend ka address
(masalan 'https://api.mizolive.app/v1'). Optional `ApiConfig.apiKey` (X-Api-Key header).
Is ke ilawa app mein koi tabdeeli nahi — tamam screens isi ek layer se baat karti hain.

## Wire format
- Success: `{ "ok": true, "data": ... }`
- Failure: `{ "ok": false, "error": "message" }`
- Auth: `verify-otp`, `/auth/login` aur `/auth/register` — teeno ke data mein `token` aye to app use `Authorization: Bearer <token>` bhejti hai.

## Endpoints the app calls
- POST /auth/request-otp {target} · POST /auth/verify-otp {target, code} → data.token
- POST /auth/login {identifier, password} → data.token — identifier EK hi field hai: user jo type kare (username YA phone number YA email); backend teeno se account dhoonde.
- POST /auth/register {name, username, phone|email, password} → data.token
- GET /users/me
- GET /rooms/live?category= · GET /rooms/:id · POST /rooms/:id/join · POST /rooms/:id/leave · POST /rooms {title, category, audio}
- GET /gifts · POST /gifts/send {roomId, giftId, qty} → data mein naya `coins` balance lazmi (app server ke number hi dikhati hai)
- GET /wallet · GET /wallet/transactions · POST /wallet/payout-request {diamonds, method}
- POST /payments/orders {kind, refId, amountRs, gateway} → gateway payment page URL wapas kare; GET /payments/orders/:id → data.status
- POST /rewards/checkin · POST /rewards/tasks/:id/claim
- POST|DELETE /users/:id/follow · GET /chats · POST /chats/:id/messages {text} · GET /notifications · GET /search?q=

## Rules baked into the app (do not expect local shortcuts)
- Jab tak baseUrl khali hai: paisay walay flows "unavailable" dete hain — jhoota success kahin nahi.
  Gifts, rewards, VIP, recharge — sab sirf server confirmation par apply hote hain.
- OTP: baseUrl khali ho to review mode (koi bhi mukammal 4-digit code qabool) — sirf client testing ke liye.
  Backend connect hote hi verification hamesha server se hoti hai. Sakhti pehle chahiye to
  `ApiConfig.allowReviewAuth = false` kar dein.
- Payment gateway (JazzCash/EasyPaisa) ki merchant keys SERVER par rakhein — backend order banata hai,
  app sirf gateway page par handoff karti hai aur status poll karti hai. Dekho `lib/services/payment_service.dart` (PaymentConfig).

## Data models
`lib/data/catalog.dart` mein tamam models ke fromJson maujood hain — backend ke JSON ki shakl wahi rakhein.

---

# Batch 2 — new contracts (2026-11-15)

App version 1.2.0+3, demo/config mode. The app calls the
endpoints below; while `ApiConfig.baseUrl` is empty it keeps
local demo state (see each endpoint) and never fakes a grant,
a payment or a payout.

## GET /config — new keys
```json
{
  "logo_url": "https://cdn.mizolive.app/logo.png",
  "supported_locales": ["en","ur","hi","ar","bn","zh","es","fr","de","tr","id","pt","ru","fa"],
  "default_locale": "en",
  "verification_plans": [
    {"id": "weekly", "label": "Weekly", "price_rs": 499, "duration_days": 7},
    {"id": "monthly", "label": "Monthly", "price_rs": 1499, "duration_days": 30},
    {"id": "lifetime", "label": "Lifetime", "price_rs": 9999, "duration_days": -1}
  ]
}
```
- `logo_url`: the admin-selected app logo. The app shows it on
  splash, login, home header and profile (AppLogo widget); empty
  or unreachable = bundled `assets/logo.png`.
- `supported_locales` / `default_locale`: languages offered in
  Settings → Language. The admin can narrow (or later widen)
  the list without an app update; the app only offers codes it
  knows. The user's own choice is saved on-device
  (SharedPreferences) and is NOT synced to the server yet.
- `verification_plans`: blue-tick plans. `duration_days: -1` =
  Lifetime (never expires). Prices are admin-owned; the app
  never hard-codes a price.

## 1. Remote logo (admin)
- Admin upload: `POST /admin/settings/logo` (multipart `logo`
  file) → stores the file, sets `logo_url` in config.
- The app polls nothing: it reads `logo_url` once at startup
  from GET /config.

## 2. Live approval — first time only
- `POST /live/request-approval` → data `{ status: "pending", eta_text: null, eta_at: null }`
- `GET /live/approval-status` → data `{ status, eta_text, eta_at, reason }`
  - `status`: `not_requested | pending | approved | rejected`
  - `eta_text`: admin-set human text, e.g. "Aapki live kal shaam 6 bajay tak on ho jayegi"
  - `eta_at`: ISO-8601 timestamp of the same ETA (nullable)
  - `reason`: admin's reason when `rejected` (nullable)
- Admin: approve / reject + set ETA (admin panel). Once
  `approved`, the host goes live directly (until revoked).
- Demo mode: the request is recorded on-device as `pending`
  with no ETA (no admin exists yet).

## 3. KYC — required for withdrawal
- `POST /kyc/submit` (multipart: `cnic_number` (13 digits),
  `cnic_front` file, `cnic_back` file, `selfie` file) → success
  means SUBMITTED, not verified. Response data: `{ status: "pending" }`.
- `GET /kyc/status` → data `{ status, reason }`
  - `status`: `none | pending | approved | rejected`
- Admin verifies manually, then approves/rejects (+ reason).
- Wallet rule (enforced app-side AND server-side):
  `POST /wallet/payout-request` without KYC `approved` must
  fail — the app blocks it with "KYC verification required"
  and never shows a fake payout success.
- Privacy: the full CNIC number is sent to the server only;
  the app keeps just the last 4 digits on-device.

## 4. Posts — videos/pics, likes, comments, share, save, follow
- `POST /posts` (multipart: `media` file, `caption`, `type`:
  `photo | video`) → data = the created post JSON (below).
- `GET /posts` (feed, newest first) → data = list of post JSON.
- `POST /posts/:id/like` `{ like: bool }` → data `{ likes_count }`
- `POST /posts/:id/comments` `{ text }` → data `{ comment, comments_count }`
- `POST /posts/:id/save` `{ save: bool }` → data `{ ok: true }`
- `POST /posts/:id/share` → data `{ shares_count }`
- Follow the author reuses `POST|DELETE /users/:id/follow`.

Post JSON:
```json
{
  "id": "p_01J...",
  "user_id": "ML-10000",
  "author_name": "Ayesha Khan",
  "author_handle": "@ayesha",
  "type": "photo",
  "media_url": "https://cdn.mizolive.app/uploads/users/ML-10000/posts/p_01J....jpg",
  "caption": "Evening vibes!",
  "likes_count": 128, "comments_count": 12, "shares_count": 9,
  "liked": false, "saved": false, "following_author": false,
  "comments": [{"id": "c_1", "author": "Bilal", "text": "Nice!", "created_at": "2026-11-15T14:00:00Z"}],
  "created_at": "2026-11-15T13:00:00Z"
}
```

Storage layout (server/hosting):
- Files: `/uploads/users/<user_id>/posts/<post_id>.<ext>` — one
  folder per user, generated on first upload. Serve via CDN or
  the same host; never expose another user's folder for write.
- SQL:
```sql
CREATE TABLE posts (
  id VARCHAR(32) PRIMARY KEY,
  user_id VARCHAR(32) NOT NULL,
  type ENUM('photo','video') NOT NULL,
  media_url VARCHAR(512) NOT NULL,
  caption VARCHAR(280) DEFAULT '',
  likes_count INT NOT NULL DEFAULT 0,
  comments_count INT NOT NULL DEFAULT 0,
  shares_count INT NOT NULL DEFAULT 0,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  INDEX (user_id, created_at)
);
CREATE TABLE post_likes (
  post_id VARCHAR(32) NOT NULL, user_id VARCHAR(32) NOT NULL,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (post_id, user_id)
);
CREATE TABLE post_comments (
  id VARCHAR(32) PRIMARY KEY,
  post_id VARCHAR(32) NOT NULL, user_id VARCHAR(32) NOT NULL,
  author_name VARCHAR(128) NOT NULL, text VARCHAR(500) NOT NULL,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  INDEX (post_id, created_at)
);
CREATE TABLE post_saves (
  post_id VARCHAR(32) NOT NULL, user_id VARCHAR(32) NOT NULL,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (post_id, user_id)
);
```
- Counters (`likes_count` etc.) are maintained server-side
  (increment on insert, decrement on delete) — the app only
  ever displays the server's numbers.

## 5. Blue-tick verification — buy or admin grant
- `GET /verification/plans` → data = list of plan JSON (same
  shape as `verification_plans` in /config).
- `POST /verification/buy` `{ plan: "weekly" | "monthly" | "lifetime" }`
  → creates a payment order (same gateway flow as recharge:
  JazzCash/EasyPaisa, keys server-side) and, after the server
  confirms payment, returns data:
  `{ plan, expires_at, granted_by_admin: false }`
  (`expires_at: null` for lifetime).
- `POST /verification/request` → asks the admin for a grant;
  data `{ requested: true }`.
- Admin: grant (plan + optional expiry) / revoke. An
  admin-granted tick can be taken back by the admin.
- App rule: Weekly/Monthly ticks disappear the day they expire
  (the app clears them at startup and shows a renew prompt);
  Lifetime never expires.

## 6. Language (config only)
- No per-user language endpoint yet — the choice is local.
  GET /config `supported_locales` / `default_locale` (above)
  is the whole contract. A future `POST /users/me/locale`
  can sync the choice; the app does not call it today.

## Batch 3E (2026-11-17) — new /config keys (frontend complete)
- `currency` (string, default 'Rs'): label shown before every price
  (Premium plans, wallet recharge, manual payment, checkout sheet).
- `referral_reward_coins` (int, default 0): coins a new user gets
  for entering a referral code at registration. 0 = no reward.
- `agencies` (list of {id, name, owner, whatsapp, code}): the
  agency list on the Agency screen. Empty list = no agencies shown.
- Blue tick is ADMIN-GRANT ONLY now (video): no buy endpoint is
  called from the app anymore. `buyVerification` / `verification_plans`
  stay in the contract for reference (grant durations) but the app
  never buys. Grants come through the admin; requests via
  POST /verification/request (existing `requestVerificationGrant`).

## Batch 3F (2026-11-17) — VidLive /config keys
- `id_transfer_enabled` (bool, default true): admin ON/OFF switch
  for ID transfer. When false the app shows an off-state and no
  transfer runs. (Boss: "id transfer admin say on off ho".)
- `shop_items` (list of {id, name, kind, price_coins, duration_days,
  icon, colors, is_vip, description, voice_line}): the VidLive shop
  catalogue. Non-empty list replaces the built-ins; kind is one of
  frame | banner | bubble | pet; duration_days -1 = Permanent /
  Lifetime. The blue tick has NO buy endpoint anymore (admin-grant
  only); the market and ID transfer are demo-local until the backend
  confirms real trades/transfers.

## Batch 4 (2026-11-18, video fixes)

- **Unique account IDs:** the app now assigns a device-local unique
  ID at registration (`ML-10001`, `ML-10002`, ... from a persisted
  counter; the pre-registration default ML-10000 is never assigned).
  The referral code derives from the ID, so it is unique too. Once
  the backend exists it MUST own canonical IDs — the device counter
  cannot guarantee uniqueness across devices. On first login the
  server should return its own ID via `applyServerProfile(id: ...)`
  and the app will persist it.
- **Profile identity persists** on device now (name/handle/ID in
  SharedPreferences). The server remains the source of truth once
  connected (`GET /users/me` → `applyServerProfile`).
- **Groups (new, device-local):** `POST /groups` (create: name +
  member usernames) and `GET /groups`, `POST /groups/:id/messages`
  are the future contract. Until then groups + messages live in
  `pl_groups` on the device. Members are plain usernames typed in
  by the creator.
- **Push notifications (NOT built):** Boss asked for Firebase push.
  The app has no FCM wiring yet — it needs a Firebase project,
  `google-services.json` in `android/app/`, the `firebase_messaging`
  dependency, and a backend that stores FCM tokens per user and
  sends to topics (live started, gift received, group message).
  Do NOT add the plugin before the Firebase project exists — the
  build breaks without the config file.
- **Referral:** detail sheet explains the reward; the amount comes
  from `/config` `referral_reward_coins` (0 = not set yet). No
  invite URL is generated client-side — the server should define
  the invite-link format when it owns referrals.

## Batch 4B (2026-11-18, Boss's corrections)

- **Market — sellers only:** users never post offers. The admin
  adds Official sellers via GET /config -> `market_sellers`
  (list of MarketListing: sellerName, sellerHandle, coins,
  priceRs, paymentMethod, badge; a non-empty list replaces the
  DEMO seeds; an empty list clears them back to seeds). Badges:
  Official / New / Old.
- **Seller applications:** `POST /market/seller-applications`
  (future). The app sends an application only from Level 10 and
  stores it as pending locally until the admin approves; the
  server owns approval and must tell the app the outcome.
- **Trades:** no real trading yet. `POST /market/trades` is the
  future contract (buyer + seller + coins + price + payment
  proof); the app records completed trades in `tradeHistory`
  once the server confirms them. Seller chat also waits for the
  backend.
- **Photo recovery:** if Android kills the app during the
  gallery/cropper step, the app recovers the picked photo on
  the next launch (picker lost-data API + pending file). No
  server change needed.
- **Referral detail (Batch 5 correction — referral RESTORED,
  raffle REMOVED):** the referral system stays as it was. The
  register payload sends `referral_code`, and /config
  `referral_reward_coins` is read for the reward. The website
  link Boss will give is a REFERRAL link (code auto-appended,
  count on successful account creation); until then a demo URL.
  The RAFFLE system is deleted: no `raffle_code` payload, no
  `raffle_landing_url`, no `mizolive.app/r/*` deep link.


---

## Batch 5 (2026-11-18) — Boss's video review of the Fix 2 build

- **Raffle — REMOVED ENTIRELY (Boss's correction 2026-11-18
  ~18:23 PKT: referral was NOT to be removed — raffle was).**
  No raffle field, screen, menu row, `raffle_code` payload,
  `raffleLandingUrl`, or `mizolive.app/r/*` deep link anywhere.
  The REFERRAL system is restored exactly as it was before
  Batch 5 (register sends `referral_code`; profile card + sheet
  + admin-set reward from /config `referral_reward_coins`).
  The website link Boss will give is a REFERRAL link (code
  auto-appended, count on successful account creation).
- **New onboarding page after email verification** (before
  categories): optional photo (in-app crop, see below), date of
  birth via dropdowns (day adapts to month/year incl. leap
  years), 15+ age gate (under 15 is blocked), gender
  Male/Female/Other. New server field: `users.dob` (ISO date).
- **In-app crop:** the profile photo and KYC photos are now
  cropped INSIDE the app (crop_your_image). The old external
  cropper launched another activity and Android killed the app
  mid-pick — that was the DP crash. No server change.
- **Market reports:** `POST /market/reports` with
  `{listing_id, reason}` — reason is one of
  `Scam or fraud | Fewer coins than promised | Abusive language
  | Fake listing | Payment problem | Other: <free text>`.
  The app stores the reason locally and shows it when the
  listing is already reported. Until the endpoint exists the
  app stores the report on-device only (demo) — never fakes a
  server receipt.
- **Chat message requests:** `POST /chats/requests` with
  `{peer_id, message}` creates a request; the recipient
  accepts or rejects it; the sender may send only ONE message
  until accepted. Accept/reject contract is the server's to
  define (the app's local state is the stopgap). A request is
  NOT a friendship until accepted; friends message normally.
- **Blue tick — paid plans + KYC mandatory:** /config
  `blue_tick_plans` — list of `{kind, label, price_rs,
  duration_days}`; kinds `weekly | monthly | yearly |
  lifetime` (lifetime = null duration). Demo defaults:
  Weekly Rs 99 / Monthly Rs 299 / Yearly Rs 2,499 /
  Lifetime Rs 4,999. Buy goes through the manual-payment
  flow and stays PENDING until the admin confirms — never
  instant. Buying AND requesting both require
  `kyc_status == approved`. Admin gift/request path unchanged.
  Top-up records now carry `purpose` (`recharge | vip |
  blue-tick`) and `item_title` so the wallet labels a blue-tick
  payment correctly.
- **Visitors — paid plan feature:** /config `plan_features` —
  map of plan id → feature keys, e.g.
  `{"vip-silver": ["visitors"], "vip-gold": ["visitors"],
  "vip-diamond": ["visitors"]}`. Free plans get no features.
  The app hides the visitor count for locked users and shows
  a Premium upsell instead.
- **ID Transfer admin gate:** /config `id_transfer_enabled`
  (default true). When false the app hides the ID Transfer
  menu row entirely.
- **Splash/startup logo:** the old giant pink logo was the
  ANDROID NATIVE launch image (`launch_image.png`), not the
  Flutter splash. It is now the new green logo, downscaled
  to 192x192. The Flutter splash logo is 40dp.
- **Discover:** the "Live for you" live-rooms section is
  removed from Discover (live rooms live on Home). No server
  change — the app simply stops calling `GET /rooms/live`
  from Discover.
- **Home popup notifications:** no new endpoint — the app
  pops the latest unread notification once per session on
  Home; the full list stays in the bell. Uses the existing
  notification feed.
- **Fix 4 (2026-11-18, runtime-test defects):** accepted chat
  requests now appear in the Chats list as real conversations
  (device-local merge of accepted requests + local messages;
  the server's GET /chats should list accepted friends the
  same way once it owns chats). Notifications are now
  persisted on-device (SharedPreferences, newest 50) so the
  bell badge and the list survive a reload. No new endpoints.
- **Fix 5 (2026-11-18, passes 11–15 defects):** Blue Tick plans
  are now ALWAYS visible (Weekly/Monthly/Yearly/Lifetime with
  admin-set prices) — the KYC gate moved from hiding the list
  to blocking the ACTIONS: Buy and Request both refuse until
  KYC is approved (client-side; the server must enforce the
  same rule on POST /verification/buy and /verification/request).
  Accepting a chat request now seeds the request's opening
  message as the first message of the thread (device-local;
  the server should do the same when it owns chats). No new
  endpoints.

## Fix 6 (2026-11-18, passes 16-20 defects)
- Pressable is now HitTestBehavior.opaque: every tappable row/card
  reports hits over its whole bounds (chat rows previously had a
  dead Spacer gap). No API change.
- Splash timer starts after the first painted frame (was initState),
  so a slow first load cannot skip the splash. No API change.
- AppConfig.money() groups thousands: Rs 2,499 / Rs 4,999
  (was Rs 2499 / Rs 4999). Applies everywhere money() renders
  (plans, wallet packs, VIP prices). No API change.

## Batch 6 (2026-11-21, Boss's 4-video review — V1–V4)

### 1. Links — ONE admin-changeable base (the links system)
- New /config key `share_base_url` (also accepted as
  `links_base_url`), default `https://mizolive.store`. The app
  builds every share link from this base; the admin changes it
  in /config and the whole app follows automatically.
- Patterns (all under the base):
  - referral: `/r/<referralCode>` — e.g. `mizolive.store/r/ML10001`
  - video/post: `/p/<postId>`
  - profile: `/u/<userId>`
- Referral counting (server rule, Boss-confirmed): a referral
  counts ONLY when the new user creates an account AND verifies
  it (email OTP verify). A download alone NEVER counts.
- `/r/<code>` must serve a browser page offering the APK
  download. `/p/<postId>` must serve a browser page that PLAYS
  the video online (no app install needed to watch).
- The app never hard-codes a domain any more. Old links on
  `paklive.app` / `mizolive.app` must redirect to the new base.

### 2. Home banners (admin-set, replaces Premium Club card)
- New /config key `home_banners`: list of
  `{image_url, title, target}` where target is one of
  `premium | notifications | posts | discover | shop | market`.
  Tapping a banner opens that target. Default (no backend):
  one DEMO banner "Welcome to Mizo Live" → notifications.
- The "Join Mizo Live Premium Club" card is REMOVED from Home.
  "Explore Categories" / "Browse Categories" / "Want to go
  live" are REMOVED; the empty state shows only an
  "Explore Posts" button opening the posts feed.

### 3. Audio-room seats
- New /config key `audio_seat_options`, default
  `[2, 4, 6, 8, 16, 32]`. Seats by host level: >=40 → 32,
  >=30 → 16, >=20 → 8, >=10 → 4, else 2.

### 4. Payment methods — holder name + limits
- PaymentMethod JSON gains `account_holder` (string),
  `min_rs` and `max_rs` (ints, default 100 / 100000). The app
  shows holder + limits on the method row and on the pay view.
- The app echoes the selected amount on the pay view and tells
  the user to send EXACTLY that amount — a different amount is
  not accepted. The admin checks payments, usually within
  1–4 hours; the app shows request history + status.
- Screenshot proof stays OPTIONAL in the app (Boss confirmation
  pending — do not make it mandatory server-side without it).

### 5. Agency / seller gating (ID Transfer + coin transfer)
- GET /users/me gains `is_agency_holder` (bool). The app
  already knows `isApprovedCoinSeller` from the seller
  application status. ID Transfer is shown ONLY when
  `id_transfer_enabled` AND (agency holder OR approved coin
  seller). Coin transfer is shown to approved sellers only.

### 6. Fans Club (10 coins)
- Joining a host's Fans Club costs exactly 10 coins (app-side
  wallet charge; server should expose POST /fans-club/join
  {host_id} charging 10 coins, idempotent — a second join is a
  no-op, never a second charge).

### 7. Comments + posts
- POST /posts/:id/comments gains optional `image_path`
  (comment with an attached image; image-only comments allowed).
- POST /posts gains `allow_comments` (bool, default true) and
  `is_private` (bool, default false). When allow_comments is
  false the server must reject new comments on that post.
- Share counting (server rule): count a share ONLY when the app
  calls POST /posts/:id/share — i.e. after a REAL share action
  from the share sheet. Opening the sheet, copying the link, or
  opening a shared link counts NOTHING.

### 8. Home popup (server note)
- The home notification popup is now once per app session
  (client-side). No API change — but the server must not re-send
  the same popup notification on every poll; one unread
  notification is enough.

## Batch 7 (2026-11-22, Hamza review video #5 — 15 issues + 30 features)

### 1. New /config keys (admin-set, app reads them via applyFromJson)
- `cashout_rate_pkr` (number, default 1.0): PKR per diamond. The
  Cash-out page shows the rate and the computed PKR amount — the
  server MUST enforce the same rate on POST /wallet/payout.
- `support_email` (string, default ''): used by Settings → Report
  a Problem (mailto) and shown honestly as "not set" when empty.
- `default_call_price_per_min` (int coins, default 0): default
  per-minute price for paid voice/video calls. 0 = the host sets
  their own price (the app stores the host's own rate in
  `my_call_price_per_min` — see §4).
- `payout_methods` (array of {id, name, kind 'wallet'|'bank',
  account_label, brand_color, logo_asset}): cash-out methods.
  Defaults: JazzCash, Easypaisa, SadaPay (Boss approved SadaPay
  as a payout method 2026-11-22), Meezan Bank, UBL, HBL, Other
  bank. The app renders the logo_asset when present.
- `shop_items` gains kinds 'car', 'card', 'background' (in
  addition to frame/banner/bubble/pet). New default items: Cars
  (car-sport-7d 1200 coins/7d, car-luxury-30d 4000/30d), Special
  cards (card-vip-7d 900/7d, card-royal-30d 3000/30d), Backgrounds
  (bg-neon-7d 700/7d, bg-galaxy-30d 2500/30d).
- `home_banners` default target changed 'notifications' → 'posts'.

### 2. Blue Tick — Buy system REMOVED (reverses Batch 5)
- The Blue Tick page shows NO plans and NO Buy button. Pricing is
  decided later by the admin. `blue_tick_plans` stays in /config
  as the admin's reference only. The app sends ONLY the request
  flow: POST /verification/request (KYC-gated) + admin grant.
  Do NOT build a buy endpoint for the tick.

### 3. Cash-out (dedicated page)
- The Wallet's inline cash-out section is gone; CashoutScreen
  sends POST /wallet/payout {diamonds, method, name, number,
  account_number}. The server MUST: clamp diamonds to the user's
  balance, apply `cashout_rate_pkr`, require KYC approved
  (same gate as before), and record the payout request for admin
  review. Nothing is paid until the admin confirms it.

### 4. Paid voice/video calls (app-side only until Agora)
- Calls are Premium-gated (client checks isPremium) and priced
  per minute. The host's own rate is set by the host in the call
  sheet and should be stored server-side:
  POST /users/me {call_price_per_min} and returned in
  GET /users/:id as `call_price_per_min`. The app falls back to
  `default_call_price_per_min`, then a 10-coin DEMO price. The app
  NEVER places a real call without the backend — starting a call
  shows an honest "calls start when the backend connects (Agora)"
  state. No coins are charged in demo.

### 5. Voice messages in chat
- Voice messages are LocalChatMessage {is_voice, voice_path,
  voice_duration_sec} (AAC .m4a, max 120s). The server contract
  for sending: POST /chat/messages gains `is_voice` (bool),
  `voice_duration_sec` (int) and a voice file upload (same
  multipart pattern as comment images). Voice messages persist
  like text messages; the file must be downloadable by the peer.

### 6. Profile — WhatsApp + social links
- POST /users/me gains `whatsapp_number` (REQUIRED — the app
  blocks saving without it), `facebook_url`, `instagram_url`,
  `youtube_url` (optional). GET /users/me returns them; the
  profile shows tappable social icons when set.

### 7. PK split screen (app-side only)
- The live room shows a split view while PK is active (opponent
  panel + host video) with a 2-minute countdown per round. The
  opponent's video is a labelled panel until Agora connects — the
  server must eventually stream the opponent's video into the
  PK session. No API change for the demo PK.

### 8. Shop — send to a friend + entry preview
- Sending a shop item to a friend charges the SENDER's coins
  (app-side spendCoins). The server needs POST /shop/send
  {item_id, friend_id} charging the sender and granting the item
  to the friend (idempotent, never double-charge). Entry preview
  is client-side only.

### 9. Gifts (anti-bypass — already enforced, restated)
- Gift animation plays ONLY after the server confirms the
  transaction (coins deducted + host earning). The app preloads
  all gift assets when the sheet opens. Gift catalogue + files
  (SVG/PNG) are admin-set via /config `gifts` — the app never
  invents gifts.

### 10. Groups
- Group creation now picks members from username search +
  suggestion chips (seed users + accepted chat peers). The
  server contract for groups is unchanged (createGroup(name,
  members[])) — members are usernames.

### 11. Manual payments — Binance + TID digits-only + screenshot required (Boss, 2026-11-22)
- `payment_methods` gains a 6th method: Binance (USDT, Binance
  Pay ID). The admin sets the real Binance Pay ID via /config —
  the app ships a DEMO placeholder only.
- Transaction ID rule (server MUST enforce too): the TID field
  accepts NUMBERS ONLY — no letters. Reject any TID containing
  a letter, and keep the duplicate-TID block (one TID = one
  request, never submitted twice).
- The payment screenshot is REQUIRED on POST /topup-request
  (has_screenshot must be true — the app blocks submit without
  it). Nothing is credited until the admin verifies the payment
  + screenshot. This settles the V4 video question: screenshot
  is mandatory, not optional.
- **2026-11-29 CHANGE (security-audit fix P14, backend only — app code
  change baad mein):** POST /topup-request ab screenshot **FILE**
  lazmi mangta hai — `has_screenshot` flag par bharosa khatam. Request
  **multipart/form-data** honi chahiye, field naam `screenshot`
  (image file: JPG/PNG/WebP, real MIME check + size cap server par).
  File na ho to server **400** reject karta hai. Baqi fields
  (method_id, amount_rs, coins, transaction_id) waisi hi hain.
  App ko top-up flow mein screenshot file attach karni hogi — sirf
  `has_screenshot: true` bhejna ab kaafi nahi hai.

## Support Tickets (2026-11-29 — app-facing contract, backend only)

User APK se support contact kare → ticket admin panel queue mein aaye.
App-side screen is being built by ANOTHER agent — the endpoints below
are its contract and must work exactly as specified here.

### 1. Endpoints (api/support_tickets.php — NEW; index.php glob-loads api/*.php, no wiring)

Base: `/v1` prefix is stripped by index.php, so the app calls
`{baseUrl}/support/tickets…`. All responses are the standard
`{ok, data}` / `{ok:false, error}` envelope (`Resp::ok` / `Resp::err`).

| Method | Path | Auth | Purpose |
|---|---|---|---|
| POST | `/support/tickets` | user (`Auth::requireUser`) | Open a ticket |
| GET | `/support/tickets/mine` | user | My tickets, newest first |
| GET | `/support/tickets/mine/:id` | user | My ticket + thread |
| GET | `/support/tickets` | admin, perm `support.tickets` | Queue (`?status=&category=&q=&assigned_to=&limit=&offset=`) |
| GET | `/support/tickets/:id` | admin, perm `support.tickets` | Ticket + thread |
| POST | `/support/tickets/:id/reply` | admin, perm `support.tickets`, write roles | Reply in the thread |
| PATCH | `/support/tickets/:id` | admin, perm `support.tickets`, write roles | Status and/or assignment |

Admin permission: `Auth::requireAdminPerm('support.tickets', …)` —
read roles `super_admin, finance_manager, user_manager, host_manager,
moderator, support`; write roles (reply + PATCH) `super_admin,
user_manager`. These are the SAME permission and role fallbacks as
the x4 ticket routes (api/admin_ops4.php) — no `support.tickets` row
exists in the `admin_role_permissions` seed, so the code fallbacks
decide. Written out literally in support_tickets.php so the file
never depends on another file's load order.

### 2. Request / response shapes

POST /support/tickets — body `{category, subject, message}`:
```json
{"category": "payment", "subject": "Top-up not credited", "message": "I paid Rs 500 but no coins arrived."}
```
→ `201 {"ticket_id": 3, "status": "open"}`.
Validation (all 400): `category` must be one of `general, payment,
account, live, gift, vip, technical, other`; `subject` 1–200 chars;
`message` 1–2000 chars (strict `Val::str` + lengths, never silently
truncated). No token → 401; banned/suspended user → 403
(`Auth::requireUser`).

GET /support/tickets/mine → `200 {"items": […], "limit": 20,
"offset": 0, "total": 1}` (own tickets only, newest first).
GET /support/tickets/mine/:id → `200 {"ticket": {…}, "messages": [{id,
ticket_id, sender_type, sender_id, sender_username, body,
created_at}, …]}` chronological.

GET /support/tickets → `200 {"items": [{id, user_id, subject,
category, priority, status, assigned_to, created_at, updated_at,
user_public_id, username, name, assigned_username, messages_count,
last_message_at}, …], "limit", "offset", "total"}`.
Filters: `?status=` (see §3), `?category=` (same 8 values, invalid →
400), `?q=` (subject substring, or numeric id — `?q=3` matches id 3
or subjects containing "3"; max 200 chars), `?assigned_to=0`
(unassigned only) or an admin id. Pagination `Val::page()` (limit
max 50, default 20).

GET /support/tickets/:id → `200 {"ticket": {…}, "messages": […]}`.
Missing ticket → 404.

POST /support/tickets/:id/reply — body `{message}` (1–2000 chars;
field `body` also accepted) → `201 {"replied": true, "message_id":
12}`. Missing ticket → 404; empty message → 400; replying to a
resolved ticket → 400 (re-open it with PATCH first). A reply to an
open ticket moves it to `in-progress` (same as x4 §874) and always
bumps `updated_at`.

PATCH /support/tickets/:id — body `{status?, assigned_to?}` (at
least one field, else 400):
```json
{"status": "resolved", "assigned_to": 1}
```
→ `200 {"updated": true, "id": 3, "status": "resolved",
"assigned_to": 1}`. `status` must be `open | in-progress |
resolved` (legacy `in_progress` / `closed` also accepted, see §3);
anything else → 400. `assigned_to`: `0` = unassigned, otherwise an
existing ACTIVE admin id — nonexistent/inactive → 400. Missing
ticket → 404.

### 3. Status enum — wire vs DB (jaan-boojh kar)

Wire (app + admin UI + this contract): `open | in-progress |
resolved`. DB column `support_tickets.status` keeps the older
admin-expansion spellings `open | in_progress | closed` that
`/admin/x4/tickets` already uses. support_tickets.php translates
both ways at the boundary (`mizo_ticket_to_wire` /
`mizo_ticket_to_db`, `mizo_ticket_norm_status`) and NEVER stores the
hyphenated spelling — otherwise the x4 list filter (`status =
'in_progress'`) and the x4 unassigned queue (`status <> 'closed'`)
would miss these tickets. Input accepts either spelling; output is
always the wire spelling.

### 4. First-message seeding rule

Creating a ticket inserts BOTH rows in one transaction
(`Database::begin/commit/rollback`): the `support_tickets` row
(`status 'open'`, `priority 'normal'`, `assigned_to 0`) AND the first
`support_ticket_messages` row (`sender_type 'user'`, `sender_id` =
the authed user's INTERNAL integer id, `body` = message). A ticket
without its opening message can never exist (same seeding pattern as
chat threads). Admin replies insert `sender_type 'admin'`,
`sender_id` = admin id.

### 5. Rate limits

POST /support/tickets: 5 tickets/hour/user, FAIL-CLOSED —
`RateLimit::checkOrFailStrict('user-write:support-ticket:<userId>',
5, 3600)`. 6th ticket in the hour → 429; a broken limiter → 503,
never silently unlimited. The limit is checked AFTER auth and
BEFORE validation, so failed-validation attempts also count.

### 6. User isolation rule

`/mine` routes scope every query by `user_id = <authed user>`. A
user asking for another user's ticket gets 404 — NEVER 403 — so
existence is not leaked. The admin list is the only place that sees
all users' tickets, and it requires the admin permission above.

### 7. support_email

Default is now `support@mizolive.store` in BOTH places:
`api/config_api.php` `$defaults['support_email']` and the
`schema.sql` seed row (was `""` in both). The seed change affects
fresh installs only — a live DB that already has a `support_email`
row keeps its stored value; the admin can change it in Settings →
Content. GET /v1/config returns it; the admin UI Support Tickets →
Contact tab reads it from there. `tests/test_api.sh` does not assert
on the old empty default (only test_admin_ops.sh sets the key via
/admin/config, unaffected).

### 8. Admin UI (admin-ui/views-support.js — NEW)

NAV group `Support` + entry id `support-tickets`, label `Support
Tickets`. (ID NOTE: `support` / `Support Queue` are already taken by
app.js `VIEWS.support` — KYC queue + market reports — and
`support-deep` by views-x4.js; reusing either id would overwrite
that view. Do NOT rename this entry to `support`.)
Tabs: Queue (columns id, subject, category, status, priority,
assigned, msgs, opened; filters status + category + search box),
Unassigned (status=open + assigned_to=0 presets), Contact (support
email from GET /v1/config). Row detail (modal): ticket fields + full
message thread + reply box + status buttons (Open / In progress /
Resolved) + assign dropdown (GET /admin/admins, best-effort —
user_manager gets 403 there, so a numeric-ID field is the fallback)
+ row actions Reply / Set status / Assign (write roles only).
Parent integration step (index.html is NOT edited in this slice):
add `<script src="views-support.js"></script>` after the
views-x9.js line.

### 9. Relationship to the existing x4 ticket surface (NOT replaced)

`api/admin_ops4.php` §60 (pages 863–877) + `admin-ui/views-x4.js`
`support-deep` already existed: GET /admin/x4/tickets (+ /stats,
/unassigned, /by-user/:userId, :id, :id/messages, :id/summary) and
POST create/reply/assign/close/reopen. They are untouched. What was
missing — and what this slice adds — is the USER-facing half
(create + my-tickets reads) and the PATCH update route. The two
surfaces share the `support_tickets` + `support_ticket_messages`
tables (already in schema.sql, NOT created here) and the same
permission. Differences to know: x4 reply/assign also move open →
in_progress; this slice's PATCH does NOT auto-move status on assign
(only what the body says); x4 close/reopen are separate POSTs,
here they are PATCH status values.

### 10. PATCH plumbing note

`lib/Router.php` has no `patch()` helper, so the route is
registered with `Router::add('PATCH', '/support/tickets/:id', …)`
(dispatch matches the method string, and `AdminWriteLimits`
already lists PATCH as a write method). Two things NOT changed in
this slice (out of scope): index.php's CORS `Access-Control-Allow-
Methods` list has no PATCH, and its JSON-only guard lists
POST/PUT/DELETE but not PATCH. Both are harmless here — the admin
panel is same-origin and the Flutter app is not a browser — but if
a browser client ever calls PATCH cross-origin, add PATCH to both
lists in index.php.

### 11. Tests

`tests/test_tickets.sh` — 47/47 pass (own port 8094, own DB file
/tmp/mizolive-tickets-test.sqlite, shadow docroot copy under
/tmp/mizolive-tickets-backend; the real config/config.php checksum
is verified unchanged after the run, and the shadow copy + DB are
removed by the trap). Covers: create → 201 + row + seeded first
message + audit; bad category / empty message / empty subject /
over-long message → 400; no token → 401; 5 tickets/hour ok, 6th →
429 (fresh user); user B `mine/:id` of A's ticket → 404 and B's
`mine` list excludes it; admin list + status/category/search/
assigned_to filters; admin detail; reply → 201 + message appended
+ `updated_at` bumped + open→in_progress + audit; PATCH invalid
status / nonexistent admin / empty body → 400; PATCH missing → 404;
PATCH valid → 200 + audit with old→new values; reply to resolved
→ 400; legacy alias `closed` accepted; GET /v1/config
support_email = support@mizolive.store. `php -l`
api/support_tickets.php clean; `node --check`
admin-ui/views-support.js clean. Shared suites were NOT run (this
slice only runs its own script).

---

# Backend slice — Agency flow + withdrawal queue + audit fixes (2026-11-29)

Owner audit G1/G3/G5/G6/G8/G9/G10 + app audit §2(a)(b). App-side files
(`repo/lib`, `repo/test`) untouched — this is the backend contract the
app worker builds against. No raffle anywhere (still 0).

## 1. Agency requests (NEW — was entirely missing, audit G3)

User endpoints (auth required, fail-closed):

- `POST /agencies/request` `{name 1-100, description 0-500, logo_url? http(s)}`
  → `201 {id (request id), agency_id, status:'pending'}`. Rate limit
  5/hour/user → 429. A second pending create-request by the same user
  → 409. The agency row is created `status='pending', is_active=0` and
  is INVISIBLE in `GET /agencies` until approved.
- `POST /agencies/:id/join` → `201 {id, agency_id, agency_name,
  status:'pending'}`. Already an active member → 409; already a pending
  join request → 409; agency missing/rejected → 404; agency not yet
  approved → 400. **Behaviour change:** the old endpoint joined
  instantly (201 + membership); it now only files a request.
  `POST /agencies/join {agency_id}` is the same thing (legacy alias).
- `GET /agencies` now returns only `is_active=1 AND status='active'`
  agencies (shape unchanged + `status` field).

Admin endpoints (roles `super_admin` + `user_manager`, audit-logged
with old→new status):

- `GET /admin/agency-requests?type=create|join&status=pending|approved|rejected`
  → `{items, limit, offset, total}`; item: `{id, type, agency_id,
  agency_name, user_id (public id), username, user_name, name,
  description, logo_url, status, review_reason, reviewed_by,
  reviewed_at, created_at, updated_at}`.
- `GET /admin/agency-requests/:id` → one request + `agency_status`,
  `agency_code`.
- `POST /admin/agency-requests/:id/approve` → 200 `{id, status:
  'approved', type, agency_id}`. Create → agency `active` +
  `is_active=1`. Join → `agency_members` row `active` + user
  `is_agency_holder=1`. Already decided → 409 (conditional update,
  double-approve safe).
- `POST /admin/agency-requests/:id/reject {reason? ≤500}` → 200
  `{id, status:'rejected', reason}`. Create → agency `rejected`.

Admin UI: sidebar **Agency Requests** (`VIEWS['agency-requests']`,
`admin-ui/app.js`) + catalogue §104, pages **1509–1513** (list,
pending, detail, approve, reject); §15 page 244 (Agency Join
Requests) now points at `GET /admin/agency-requests?type=join`.
Registry is 1,513 pages (was 1,508) — `admin-ui/gen-pages.py`
re-run, `tests/test_ui_nav_static.mjs` updated to 1513.

## 2. Withdrawal queue (verified live, then fixed)

Verified before changing: `POST /wallet/payout-request` already
created a request visible in the admin `Payout Requests` queue, and
checker-approve → batch-pay → paid + reject-refund already worked.
What was missing is fixed here:

- `POST /wallet/payout-request` (and alias `POST /wallet/payout`)
  now REQUIRES account details: `{diamonds, method, holder_name,
  phone, account_number, bank_name?}`. Legacy aliases `name` /
  `number` / `account_name` are still accepted, but a body with only
  `{diamonds, method}` → **400 "Account details required:
  holder_name, phone and account_number."** Validation (server-side):
  phone 7–15 digits (optional leading `+`, spaces/dashes stripped);
  account_number = PK IBAN (`PK` + 2 digits + 20 alphanumerics,
  24 chars) or 10–24 plain digits, else 400. Stored in
  `payout_requests.holder_name/phone/bank_name` (`account_name`
  mirrors `holder_name` for the legacy admin list).
- `GET /wallet/payouts[?status=]` (auth user) → own requests:
  `{id, diamonds, pkr_amount, method, account_name, account_number,
  holder_name, phone, bank_name, status, created_at}`. Statuses:
  `pending / checker_approved / paid / rejected`.
- KYC gate (server-side, never the app flag): payout without an
  approved KYC → 403 (unchanged, re-verified).
- 2-admin rule UNCHANGED (by design, not weakened): first approve →
  `checker_approved`; the same admin approving again → **403 "A
  second admin must confirm this payout"**; a different admin (or a
  batch-pay) moves it to `paid`. Reject refunds the diamonds.
- Admin queue stays visible: sidebar **Payout Requests** (already
  there) now also shows holder/phone/bank; new detail route
  `GET /admin/payout-requests/:id` (see §4).

## 3. Audit fixes

- **G1 (CRITICAL):** `GET /admin/seller-applications/:id` was always
  500 — `api/admin_ops.php` selected `u.coins`, a column that does
  not exist on `users`. Now joins `wallet_balances`
  (`COALESCE(wb.coins,0) AS coins, COALESCE(wb.diamonds,0) AS
  diamonds`). Detail returns 200.
- **G5:** approving a top-up with `purpose=vip` now creates (or
  extends by 30 days) a `vip_subscriptions` row. Tier is resolved
  server-side: exact `amount_rs` match against admin-set `vip_tiers`
  first, then `item_title` ("Gold Premium"), else the cheapest tier.
  Response + audit now carry `vip_tier`.
- **G6:** approving a `blue-tick` top-up now records the plan actually
  bought (matched from `item_title` against `verification_plans`
  ids, then `blue_tick_plans` kinds — `weekly/monthly/yearly/
  lifetime`), instead of always writing `'weekly'`. Unknown title
  still falls back to `'weekly'`. Response + audit carry
  `verification_plan`.
- **G8 (payout/topup/kyc only):** new detail GETs
  `GET /admin/payout-requests/:id`, `GET /admin/topup-requests/:id`,
  `GET /admin/kyc/:id` (each 404 when missing). The other six
  missing detail GETs from the audit (`/admin/gifts/:id`,
  `/admin/admins/:id`, `/admin/posts/:id`,
  `/admin/market/listings/:id`, `/admin/market/trades/:id`,
  `/admin/pk/:id`) are NOT built in this slice — no queue UI calls
  them; listed here so they are not forgotten.
- **G9:** fresh installs now seed `user_levels` (Bronze 0, Silver 100,
  Gold 300, Platinum 700, Diamond 1500 XP) and `app_strings`
  (`en` + `ur`: `app_name`, `welcome_message`, `support_greeting`,
  `payout_pending_note`). Levels/Localization pages are no longer
  empty on a fresh DB.
- **G10:** new plain hosts lists `GET /admin/hosts` and
  `GET /admin/x4/hosts` (`?q=&sort=rooms|followers`, paginated;
  a host = a user with ≥1 room). Verified first: the Hosts UI only
  called `top/rising/new/inactive` — those still work; the plain
  list now exists for the Hosts list page.

## 4. Stretch (done in this slice)

- `GET /referrals/mine` (auth user) → `{referral_code, total,
  pending, counted, rejected, reward_coins_each (admin-set
  `referral_reward_coins`), reward_total (= counted × reward),
  items[]}` — app §A22 had no referral stats at all.
- `GET /gifts/received` (auth user) → gifts received as host:
  `{items[] (gift, qty, total_coins, sender), total_coins, limit,
  offset}` — app §1 had no gift-receive list.

## 5. Schema changes + LIVE-DB migration (fresh installs get this from schema.sql)

New table `agency_requests`; `agencies` gains `status`
(`pending/active/rejected`, default `active`), `requested_by`,
`reviewed_by`, `reviewed_at`; `agency_members` gains `status`
(default `active`); `payout_requests` gains `holder_name`, `phone`,
`bank_name`. Run on the LIVE MySQL DB (do NOT re-import schema.sql
over live data):

```sql
ALTER TABLE agencies
  ADD COLUMN status VARCHAR(16) NOT NULL DEFAULT 'active',
  ADD COLUMN requested_by INT NULL,
  ADD COLUMN reviewed_by INT NULL,
  ADD COLUMN reviewed_at DATETIME NULL;
CREATE TABLE IF NOT EXISTS agency_requests (
  id VARCHAR(32) NOT NULL PRIMARY KEY, type VARCHAR(16) NOT NULL,
  agency_id VARCHAR(32) NULL, user_id INT NOT NULL,
  name VARCHAR(128) NOT NULL DEFAULT '',
  description VARCHAR(500) NOT NULL DEFAULT '',
  logo_url VARCHAR(512) NOT NULL DEFAULT '',
  status VARCHAR(16) NOT NULL DEFAULT 'pending',
  review_reason VARCHAR(500) NULL, reviewed_by INT NULL,
  reviewed_at DATETIME NULL, created_at DATETIME NOT NULL,
  updated_at DATETIME NOT NULL,
  FOREIGN KEY (agency_id) REFERENCES agencies (id) ON DELETE CASCADE,
  FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE);
CREATE INDEX idx_agencyreq_status ON agency_requests (status, created_at);
CREATE INDEX idx_agencyreq_user ON agency_requests (user_id, status);
ALTER TABLE agency_members ADD COLUMN status VARCHAR(16) NOT NULL DEFAULT 'active';
ALTER TABLE payout_requests
  ADD COLUMN holder_name VARCHAR(128) NOT NULL DEFAULT '',
  ADD COLUMN phone VARCHAR(32) NOT NULL DEFAULT '',
  ADD COLUMN bank_name VARCHAR(128) NOT NULL DEFAULT '';
```

## 6. Tests

`tests/test_agency_payout.php` — own shadow docroot copy under
`/tmp/mizolive-agency-payout-backend`, own SQLite DB, own port
18091; the real `config/config.php` checksum is verified unchanged
after the run. Covers: agency request → 201 + duplicate 409 +
rate-limit 429 (6th request) + admin list/detail/approve → agency
active + visible in `GET /agencies` + join request → approve →
member active; reject path + re-decide 409; payout 2-field body →
400, bad phone/IBAN → 400, full body → 201, `GET /wallet/payouts`
shows pending, KYC gate 403 for a fresh user, checker-approve →
same-admin 403 → second admin paid, batch-pay path → paid,
reject-refund; G1/G5/G6 regressions; G8 detail GETs; G10 hosts
list; `/referrals/mine` + `/gifts/received` 200.
`tests/test_api.sh` T39/T39h payout calls were updated to send the
now-required account details (the old 2-field calls are covered by
the new script's 400 check instead).

## 7. Coordinator additions (2026-11-29, audit follow-up)

- `GET /agencies/mine` (auth user) → `{agency, status}` or `null`.
  Member first, then an agency I own (approved create request),
  then my pending create/join request. The app's My Agency section
  reads this; 404 never happens (route exists), null = no agency.
  Create-approve also sets `users.is_agency_holder = 1` for the
  creator (join-approve already did it for joiners).
  Tests: `test_agency_payout.php` A58–A60 (active / null / pending).
- `support_categories` config key (default `["Account","Payment",
  "Live/PK","Gifts","Other"]`) — the Support screen's categories
  are admin-managed now; the app parses the key when present.
  `/v1/config` is now **57 keys** (test_api.sh T02h updated).
  Live DB one-liner (fresh installs get it from schema.sql):
  `INSERT INTO config (`key`, `value`) VALUES ('support_categories', '["Account","Payment","Live/PK","Gifts","Other"]');`
- App-side (same day, repo/): referral stats in the Profile
  referral sheet (`GET /referrals/mine`) and gifts-received
  section in Host Center (`GET /gifts/received`).

## 8. Live Goal Bar (2026-11-29, Boss-approved)

Host sets an optional diamond goal for a live room; the room
shows a progress bar (target, earned, remaining, %) to host +
viewers, updating in real time. Progress counts ONLY from
verified gift transactions — the server's `gift_sends` rows are
the source of truth; the app never sums gifts on-device and the
server never trusts a client-sent progress number.

### Endpoints (all in `api/live.php`)

- `POST /live/goal` `{roomId, target_diamonds}` — host only.
  Target validated with `Val::intStrict` (400 on `"abc"` /
  missing / float) and must be 1..`live_goal_max_diamonds`
  (400 above the cap). Feature gated by `live_goal_enabled`
  (403 when off). Room must exist (404), caller must be the
  host (403), room must be `live` (400). Setting a goal
  cancels any previous active goal in the room, then inserts
  the new one — one active goal per room. Rate limit 10/hour
  per host. -> `201 {goal}`.
- `GET /live/goal?roomId=` — any authed user (host or viewer).
  Returns the latest goal in the room with server-computed
  progress, or `{goal: null}` when no goal was ever set.
  When the computed `earned_diamonds >= target_diamonds` the
  active goal flips to `completed` (with `completed_at`) on
  this read — idempotent, so the next poll shows the same
  `completed_at`. The app polls this (~10s) and shows the
  celebration when it first sees `status: 'completed'`.
  Rate limit 60/min per user. Room missing -> 404.
- `POST /live/goal/cancel` `{roomId}` — host only. Cancels
  the active goal -> `200 {goal}` (status `'cancelled'`).
  No active goal -> 404. Viewer -> 403.

Goal JSON: `{id, room_id, target_diamonds, earned_diamonds,
remaining_diamonds, percent, status, started_at,
completed_at, cancelled_at}` where `status` is
`active` / `completed` / `cancelled`, `percent` is
`min(100, floor(earned * 100 / target))`, `remaining` is
`max(0, target - earned)`.

### Progress rule (anti-mod, exact)

`earned_diamonds` = sum over `gift_sends` rows in the room
with `id > goal.since_gift_id` of
`floor(total_coins * gift_host_diamond_rate)` — the SAME
per-send floor `POST /gifts/send` credits the host (flooring
the sum once would give a different number, e.g. two 1-coin
sends at rate 0.5 earn 0 diamonds, not 1).
`since_gift_id` = `MAX(gift_sends.id)` read inside the same
transaction that inserts the goal. The cutoff is the
AUTO_INCREMENT id, NOT `created_at`: timestamps are
second-precision, so a gift sent in the same second as the
goal was created would otherwise be wrongly counted as goal
progress. A gift that lands concurrently with goal creation
is excluded, never wrongly counted.

### Config keys (admin-managed, `GET /v1/config`)

- `live_goal_enabled` — `true` (feature on/off; admin toggles
  via `POST /admin/config`).
- `live_goal_max_diamonds` — `10000` (host target cap).
- `live_goal_default_targets` — `[100, 500, 1000]` (preset
  chips the Go Live screen offers; app clamps custom input
  to the max).
`/v1/config` is now **60 keys** (test_api.sh T02h updated).
`POST /admin/config` validates the new keys:
`live_goal_enabled` must be true/false,
`live_goal_max_diamonds` an integer 1..100000,
`live_goal_default_targets` a JSON array. (Unknown-key
check: the keys must exist as `config` rows — fresh installs
get them from schema.sql, the live DB gets them from the
migration below.)

### DB (live_goals)

Fresh installs get it from schema.sql. Live DB migration:

```sql
CREATE TABLE IF NOT EXISTS live_goals (
    id INTEGER PRIMARY KEY AUTO_INCREMENT,
    room_id VARCHAR(32) NOT NULL,
    host_user_id INTEGER NOT NULL,
    target_diamonds INTEGER NOT NULL,
    status VARCHAR(16) NOT NULL DEFAULT 'active',
    started_at DATETIME NOT NULL,
    completed_at DATETIME NULL,
    cancelled_at DATETIME NULL,
    since_gift_id INTEGER NOT NULL DEFAULT 0,
    FOREIGN KEY (room_id) REFERENCES rooms (id) ON DELETE CASCADE,
    FOREIGN KEY (host_user_id) REFERENCES users (id) ON DELETE CASCADE
);
CREATE INDEX idx_livegoals_room ON live_goals (room_id, status, started_at);
INSERT INTO config (`key`, `value`) VALUES
('live_goal_enabled', 'true'),
('live_goal_max_diamonds', '10000'),
('live_goal_default_targets', '[100,500,1000]')
ON DUPLICATE KEY UPDATE `value` = VALUES(`value`);
```

### Tests

`tests/test_live_goal.php` — 42 checks, all passing
(shadow docroot + SQLite, port 18092): auth 401s, room 404,
non-host 403, target validation (0 / 10001 / `"abc"` /
missing -> 400), set/replace (old goal cancelled in DB),
progress from verified gifts only (1x Sports Car = 5
diamonds -> earned 5 / remaining 95 / percent 5), the
same-second race (gift sent before the goal, same second,
does NOT count — id cutoff), completion flip at
earned >= target (idempotent `completed_at`), cancel flow
(200 then 404), admin disable -> 403 / re-enable -> 201,
the three keys in `GET /v1/config`, goal on ended room
-> 400. Real `config/config.php` untouched (checksum
verified after the run).

## 9. Xena-style landing rebuild + CMS + 1800 pages + FULL HIGH SEO (2026-11-29, Boss orders 17:04–17:15)

Context: Boss compared our landing to Xena (xenalive.com — NOT zina.com, which is a Florida graphic designer's site; zinalive.com is dead). Ordered: rebuild landing Xena-style but better, everything admin-manageable, admin pages 1513 → 1800, FULL HIGH SEO, phone mockup 100% app-match, sidebar scroll bug fix, users audit log. Code only in `~/workspace/paklive22/backend/`; NO push, NO deploy yet — next deploy ships this. Coordinator: 385545e3 (landing worker 9c979c3b + admin/CMS worker a12bb6de).

### 9.1 Landing rebuild (live variant = Boss, lib/LandingBoss.php)

- Sections (Xena 13-point checklist, verified against xenalive.com crawled 12:04 UTC): hero + phone mockup, Voice Chat Rooms, Interactive Online Parties, Meet Real People, Talented Hosts & Entertainment (PK battles; NO Ludo — see §9.9), Download (APK only, `$hasApk` logic unchanged), 3 steps (Download → Join a Voice Room → Talk, Play & Connect), stats strip (real config only, hidden when none), testimonials (config-only, hidden when none), safety (24/7 AI + Human Moderation, One-Tap Block & Report, Clear Community Guidelines), blog teaser (3 published posts, hidden when none), FAQ (7 real configured FAQs), dark premium footer (Product/Company/Legal, social icons, © 2026, equalizer bars).
- Phone mockup matches `repo/lib/screens/live_room_screen.dart` (read-only): NO heart button (removed in app #14), chat EMPTY ("Be the first to say something"), PK bar 0–0 + PK BATTLE badge + 2:00 timer, top bar with Sara Malik @sara Lv 15 verified + 2.1K watching + Follow gradient button + LIVE + close X, full-screen PK video split (Sara vs Ayesha Khan @ayesha Lv 12), viewer composer (input + Send + share + gift; mic/camera are host-only). Preview: `~/workspace/paklive22/phone-mockup-preview.html` + screenshots (`phone-mockup-screenshot.png`, `landing-desktop-screenshot.png`, `landing-mobile-screenshot.png`).
- Footer socials: `social_links` table wins (`is_active=1`, `ORDER BY sort_order`); fallback to `landing_footer.socials` config; defensive try/catch (coordinator integration fix — verified by local render: 2 active rows → TikTok + YouTube icons, inactive excluded, 0 fatals; no table → section hidden, page 200).
- APK auto-switch UNCHANGED: `$hasApk` from `apk_url`; admin APK upload flips landing to Download instantly, no deploy.
- No "Xena" string anywhere in landing files (grep 0); no fake numbers; no fake ranking claims; Ludo never claimed (0 in rendered HTML — 1 hit is a PHP comment stating it is not claimed).

### 9.2 SEO (FULL HIGH)

- `backend/robots.txt` (Allow `/`, Disallow `/admin /management/ /api/ /config/ /tools/ /lib/`, `Sitemap: https://mizolive.store/sitemap.xml`) → ships to `public_html/robots.txt`.
- `backend/sitemap.php` + `.htaccess` `RewriteRule ^sitemap\.xml$ sitemap.php [L]` — dynamic: `/` + `/blog` + published `blog_posts` + `/terms /privacy /conduct`; defensive (missing tables → valid XML, never 500); lastmod real `updated_at`.
- JSON-LD in `LandingBoss.php` `<head>`: WebSite (no SearchAction), SoftwareApplication (SocialNetworkingApplication, Android, offers 0 PKR, `downloadUrl` only when `apk_url` set), FAQPage (real FAQs), BreadcrumbList (Home). Valid JSON, verified from render.
- Full meta on every public page: title, description, keywords, canonical, OG (1200×630), Twitter card. `landing_seo` config (title/description/keywords/canonical/og_image) is the single source of truth — BUG FIXED: old x5 SEO endpoints wrote `landing_sections` `seo-*` rows no page ever read; x5 now reads/writes `landing_seo`.
- Semantic: 1× H1, H2/H3 order, alt on all images (logo `alt="Mizo Live"`). Performance: `landing.css` 29,338 → 24,907 B minified, `landing.js` 3,242 → 2,217 B (readable sources saved as `.readable`); logo WebP; lazy loading below-fold.
- Keywords (natural, no stuffing): "Mizo Live, Mizo Live app, group voice chat, live streaming app Pakistan".

### 9.3 CMS — new tables + endpoints + admin views

- Tables (`schema.sql` + `backend/migrations/2026-11-29-cms.sql`): `social_links`, `blog_posts` (incl. `seo_title`/`seo_description`/`keywords`), `user_activity_log` (append-only, no UPDATE/DELETE path). Migration seeds `legal_pages` (terms, privacy, conduct, refund — own words) only when empty; seeds `landing_seo` incl. keywords via INSERT IGNORE.
- `api/admin_ops10.php` (new): blog (12 routes), social (13), landing groups (7, whitelisted hero/features/stats/hosts/faq/footer), overview/history (2), users-audit (3). `api/admin_ops5.php`: `/admin/x5/landing/seo` rewritten to `landing_seo`. `api/admin_ops9.php`: + GET `/admin/x9/legal-pages/conduct`. `api/links.php`: public `/blog`, `/blog/<slug>`, `/terms`, `/privacy`, `/conduct` (full meta each; 404 for draft/missing). NOTE: no public `/refund` route exists (earlier claim was wrong) — refund/withdrawal/delivery stay admin reference pages.
- Admin views (`admin-ui/views-cms.js`, new, 631 lines): cms-blog, cms-social, cms-landing, cms-overview, users-audit; NAV group "Expansion 2 — CMS" (groups 15→16, VIEWS 111→116). `VIEWS.usermod` + Activity Log tab (index 13). `VIEWS['x9-legal']` + Conduct tab + Public pages tab + per-slug Edit buttons. `views-x5.js` SEO tab + canonical/og_image fields.
- Public URLs: `/blog`, `/blog/<slug>`, `/terms`, `/privacy`, `/conduct`.

### 9.4 Admin pages 1,513 → 1,800 (exact)

- `ADMIN-PAGES.md` §105–115 (287 pages, 1514–1800): §105 Blog Manager 28, §106 Social Links 30, §107 Legal Pages Manager CMS 30, §108 Landing Content Manager 33, §109 Blog Library & SEO 25, §110 Social Platforms Deep-Dive 30, §111 Legal Public Pages 30, §112 Landing SEO & Metadata 21, §113 CMS Overview & Stats 20, §114 CMS Audit Trail 20, §115 Users Audit Log 20. 1787 pages with real endpoints; 13 no-endpoint policy/docs pages unchanged (honest note).
- Proof: `grep -c '"page":' admin-ui/pages.js` = 1800, pages 1..1800 exactly once; `gen-pages.py` exits 0 (expected count updated 1513→1800); `node tests/test_ui_nav_static.mjs` 41/41; `bash tests/test_ui_nav.sh` 17/17 (static 41/41 + headless DOM 22/22 + generator reproducibility + count 1800/1800). Support sees 954, super_admin all 1800.

### 9.5 Sidebar scroll bug — FIXED

- Root cause: `hashchange` → `render()` → `renderShell()` rebuilt whole shell via `app.innerHTML`, destroying `.nav` (scrollTop → 0).
- Fix (`admin-ui/app.js`): `renderShell` now takes the incremental path when `.shell` exists and shell identity matches — `updateSidebarActive` (only `.active` classes + expand active group + `scrollIntoView({block:'nearest'})` only when outside viewport), `updateShellForRoute`, `renderShellContent`; sidebar DOM untouched so scrollTop preserved; on full rebuild, scrollTop saved before `innerHTML` and restored after. Mobile: route change closes drawer via `closeMobileSidebar()`. `node --check` clean; headless suite 22/22. Live-browser literal check still needed at deploy time.

### 9.6 Users Audit Log

- Table `user_activity_log` (user_id, action, details JSON, ip, created_at; indexes user_id+created_at, action+created_at; append-only). Helper `lib/UserActivity.php` (`::log`, 18-action vocabulary; try/catch — logging never fails the main action; required from `index.php`).
- Wired at 22 call sites (server-side only): auth (login/register), gifts (sent/received), topup, wallet (payout_requested), rooms, pk, users (follow/unfollow/profile change), kyc, admin_ops/admin_ops5/admin (reports, blocks, topup_approved, payout_paid). No user-side block endpoint — 'block' covered by `reported` + `blocked_by_admin` entries.
- Views: per-user Activity Log tab (usermod tab 13) + global users-audit view (12 tabs: All/Logins/Gifts sent/received/Top-ups/Payouts/Rooms/PK/Follows/Profile/KYC/Reports & blocks; filters user/action/date + search). Roles: super_admin + user_manager + moderator only (support excluded — log holds login IPs + money actions).

### 9.7 Next deploy — migration list (MUST include ALL of these)

- `backend/migrations/2026-11-29-cms.sql` (`social_links`, `blog_posts`, `user_activity_log` + `legal_pages` seed + `landing_seo` seed).
- Goal-bar migration (§8): `live_goals` table + 3 config rows (`live_goal_enabled`, `live_goal_max_diamonds`, `live_goal_default_targets`) — `/v1/config` 57 → 60 keys.
- New files that must ship: `backend/robots.txt` → `public_html/robots.txt`; `backend/sitemap.php` → docroot; `.htaccess` sitemap rule (already in `backend/.htaccess`). NOTE: `deploy/staging/*` + `dual-landing-deploy/` copies are stale until `rebuild-zips.sh` runs again — build zips from `backend/` only.
- `php8.3 -l` clean on all changed/added PHP files (16 CMS + LandingBoss + sitemap.php); `node --check` clean on app.js, views-cms.js, views-x9.js, views-x5.js.

### 9.8 Boss steps (after deploy)

- GSC: submit `https://mizolive.store/sitemap.xml` (Search Console → Sitemaps) + Request Indexing on homepage. Ranking takes days; GSC data lags 2–3 days.
- Admin → Social Links: add REAL TikTok/YouTube/Instagram/Snapchat/WhatsApp URLs (footer icons are hidden until then — no invented handles).
- Admin → Blog Manager: add posts daily (title/slug/excerpt/cover/body + SEO fields); publish to appear on landing + `/blog`.
- Admin → APK & Landing: upload the APK — landing flips from "APK coming soon" to Download instantly.
- Live checks after deploy: homepage (mockup vs app), `/robots.txt`, `/sitemap.xml`, `/blog`, `/terms`, `/privacy`, `/conduct`, admin login + sidebar scroll (scroll menu down, open another page, menu stays), users audit log.

### 9.9 Flags for Boss's decision

- LUDO IS NOT IN THE APP: `repo/` + `backend/` contain "ludo" 0 times; competitor benchmark calls it a GAP (proposal F3, not built). Landing does NOT claim Ludo. If Boss wants Ludo, it is a feature build first, not a landing change.
- Social handles pending (see §9.8).
- Testimonials/stats/blog sections are HIDDEN on the live landing until real data is configured (no fake content invented).

### 10. Admin alert recipients (2026-11-29, Boss order 19:56)

- **What it is:** the owner adds Gmail addresses in the admin panel (Settings → Alert Recipients; 1, 2, 3, 4… up to **50**, the cap is enforced and shown in the UI). Whenever an alert-type event happens, the server IMMEDIATELY emails ALL of them FROM the admin-alerts mailbox (`alert_sender_email`, default `admin-alerts@mizolive.store`), one mail per recipient — never BCC — with subject prefix `[Mizo Live Alert]` and a deep link into the admin panel.
- **Files:** `backend/lib/AlertMailer.php` (new, ~8.4 KB) — `sendAlert($type, $subject, $bodyHtml, $adminPath, $force)`; reads recipients from config; empty list = no-op; SMTP off = skip + error_log, result says `smtp_configured:false`; same-subject dedupe 15 min (stops a login-hammering attacker flooding the inbox; test endpoint bypasses it with `$force`); NEVER throws — a mail failure can never break the request that triggered the alert. Test-only seam `AlertMailer::$sendCallback` (CLI tests only, never set in production). `backend/lib/Mail.php` — `sendHtml`/`sendSmtp` take optional `$fromEmail`/`$fromName` (invalid override falls back to the configured from address; SMTP AUTH still uses the configured SMTP user). `backend/api/alert_recipients.php` (new, ~5.9 KB). `backend/admin-ui/views-alerts.js` (new, ~6.9 KB, async-view pattern like `VIEWS.smtp`: `api()` + `esc()` + `toast()` + string-built HTML, no React) + NAV entry in `admin-ui/app.js` right after `{ id: 'smtp', ... }` + script tag in `admin-ui/index.html`.
- **Endpoints** (`api/alert_recipients.php`): `GET /admin/alert-recipients` (super_admin + moderator; returns list + count + max_recipients + sender_email + smtp_configured); `POST /admin/alert-recipients` `{email}` (super_admin only; 400 invalid, 409 duplicate or list full, 201 on add — email trimmed + lowercased + deduped, max 200 chars); `DELETE /admin/alert-recipients` `{email}` (super_admin only; 404 if absent); `POST /admin/alert-recipients/test` (super_admin only, 3/hour; 400 list empty, 503 "SMTP not configured", otherwise honest `sent`/`failed` per recipient — never a fake success). Every add/remove/test is audit-logged (`alert_recipient_added` / `alert_recipient_removed` / `alert_test_sent`).
- **Config keys:** `admin_alert_recipients` (JSON array, default `[]`) + `alert_sender_email` (default `admin-alerts@mizolive.store`). Validated in `mizo_config_validate` (`api/admin.php`) and seeded in `schema.sql` (fresh installs only). **PRIVACY DEVIATION (deliberate): `admin_alert_recipients` is NOT in `api/config_api.php` public defaults — GET /v1/config is public by design and would leak the owner's Gmails; the default `[]` lives in `AlertMailer::recipients()` + the schema seed only. Verified by test A18 (public /v1/config has no `admin_alert_recipients`).** No live-DB migration needed: the keys self-create on first add via `Config::dbSet`; `AlertMailer::recipients()` defaults to `[]` when the key is absent.
- **Wired events** (each call site passes a short human subject + one-paragraph body + admin deep link, after the DB commit + audit, before `Resp::ok`): admin sign-in from a new IP (`api/admin.php` login) + admin sign-in lockout (same file, deduped 15 min); payout request created (`api/wallet.php`) / checker-approved / paid / rejected (`api/admin.php`) / batch paid (`api/admin_ops.php` + `api/admin_ops8.php` x8); top-up request received (`api/topup.php`) / approved / rejected (`api/admin.php`); KYC submitted (`api/kyc.php`) / approved / rejected (`api/admin.php`); agency request received — new agency AND join (`api/agency.php`) / approved / rejected (same file). NOT wired: hot paths — no per-message / per-gift alerts.
- **Admin UI** (`VIEWS['alert-recipients']`, Settings group): list + remove buttons, count `n / 50`, add-email form (super_admin only; moderators see the list read-only), "Send test alert" button with honest result display, SMTP-not-configured note ("Alerts will send once SMTP is saved"), and a "What triggers an alert" list.
- **Tests:** `backend/tests/test_alert_recipients.php` (CLI unit, 24 checks: validation/dedupe/cap, sender fallback, stubbed send asserting one-mail-per-recipient + from + subject prefix + admin link, per-recipient failure reporting, no-recipients / SMTP-off no-ops, 15-min dedupe, never-throws) + `backend/tests/test_alert_recipients.sh` (HTTP, 24 checks: RBAC 401/403, add/remove validation + dedupe + case-insensitivity, test-alert 503 with SMTP off, unreachable-SMTP fail-LOUD `sent:0`, 3/hour rate limit → 429, privacy check on public /v1/config, KYC submit + approve + payout-create still succeeding with alerts wired, audit-log entries). Full suite: `bash tests/test_api.sh` (regression run — see result in the task report).
- **NOT done / Boss step to unblock live alerts:** SMTP is still BLOCKED on the live server until Boss sets a new admin password (My Profile & 2FA — `must_change_password=1`), then saves the SMTP settings (already filled in the panel), then presses "Send test alert" in Alert Recipients. Until then the code is honest: alerts are saved but nothing is sent, and the panel + test endpoint say so.

### 11. FCM push notifications (2026-11-29, Boss order 20:23 — Firebase setup + integration)

- **Firebase project:** "Mizo Live", Project ID `mizo-live`, Spark (free) plan, Analytics OFF, no billing. Cloud Messaging API (V1) Enabled. Android app added: package `com.mizolive.app`, nickname "Mizo Live Android". `google-services.json` (664 B) + service-account key JSON (2,367 B) downloaded + verified on disk (`~/workspace/browser_downloads/sess-57096134/` — paths only, values NEVER in code/docs). **NOTE: the service-account key was generated twice in the console — two keys exist; the downloaded file is the second one. The first (never downloaded, unusable) should be revoked in the Google Cloud console (IAM & Admin → Service Accounts → firebase-adminsdk → Keys → delete the older key).**
- **Files:** `backend/lib/Fcm.php` (new, ~23.7 KB) — FCM HTTP v1 sender: service-account OAuth2 (RS256 JWT → access token, 1h cache), `sendToTokens()` in 500-token batches, `UNREGISTERED`/`INVALID_ARGUMENT` dead-token cleanup from `push_tokens`, kill switch `fcm_enabled` (fail-safe OFF when the key is absent), fail-LOUD (throws on missing/invalid credential — never a fake send). `backend/api/fcm_admin.php` (new, ~10.3 KB, auto-loaded by `index.php` glob): `GET /admin/fcm/settings` (super_admin; credential shown only as configured yes/no), `POST /admin/fcm/settings` (save SA JSON encrypted via `Crypto.php` AES-256-GCM + password-reconfirm like SMTP), `DELETE /admin/fcm/settings` (re-confirm; also flips kill switch off), `POST /admin/fcm/test` (3/hour per admin, 503 when unconfigured, returns real sent/failed/invalid_removed), `POST|DELETE /v1/push/token` (user-isolated register/upsert/move/delete, 10/hour/user). `backend/admin-ui/views-fcm.js` (new, ~6.9 KB, `VIEWS['firebase-push']`) + NAV entry in `admin-ui/app.js` after Alert Recipients + script tag in `admin-ui/index.html`. `index.php` requires `lib/Fcm.php`.
- **Real delivery wired (the old composer was FAKE — it only counted tokens, wrote push_history and marked the campaign sent; no device ever received anything):** `POST /admin/push-campaigns/:id/send` (`api/admin_ops2.php` §587) now calls `Fcm::sendToCampaign($c)` and records the REAL sent/failed/invalid_removed counts; 503 "FCM not configured" when unconfigured (campaign NOT marked sent). Scheduled campaigns fire through the same send handler.
- **Auto live-gone push:** `POST /rooms` (`api/rooms.php`) calls `Fcm::notifyFollowersLive()` after room creation — inserts a `notifications` row (kind `live`) per follower AND sends the push (data kind=live, roomId); best-effort, never breaks go-live.
- **Config keys:** `fcm_service_account_encrypted` (encrypted SA JSON, default `""`) + `fcm_enabled` (default `false`), seeded in `schema.sql` (fresh installs only). **PRIVACY: FCM keys are NOT in `api/config_api.php` public defaults — `/v1/config` never exposes them (test F18).** No live-DB migration needed for the code to work (settings default fail-safe OFF when keys are absent); the two seed rows can be inserted on the next deploy for completeness.
- **Tests:** `backend/tests/test_fcm.php` (CLI, 42 checks: RBAC, save validation, encrypted storage, kill switch, token register/upsert/steal/delete, real stubbed send end-to-end via a stub Google server, dead-token cleanup, 3/hour test limit, credential delete → 503) + regression `bash tests/test_api.sh` 92/92. Both green after the §11 patches (send handler + rooms wiring + NAV).
- **NOT done / Boss + app steps:** (1) Deploy the next FULL zip (contains Fcm.php, fcm_admin.php, views-fcm.js + the patches) from Boss's device browser. (2) Boss/admin step after deploy: admin → "Firebase / Push" → paste the service-account file contents → enable → Send test push to a real device token (save needs the CURRENT admin password for reconfirm). (3) Flutter app patch NOT applied yet (test-fix agent was editing `repo/`): `pubspec.yaml` add `firebase_core ^5.2.0` + `firebase_messaging ^17.1.0`; copy `google-services.json` to `android/app/`; `android/app/build.gradle.kts` + `android/settings.gradle.kts` add `com.google.gms.google-services` (4.4.2); `lib/main.dart` `Firebase.initializeApp()` after `NotificationService.instance.load()`; new `lib/services/push_service.dart` (getToken → `POST /v1/push/token`, onTokenRefresh re-POST, onMessage → local notification, onMessageOpenedApp route by data.kind, onBackgroundMessage handler). No real push has been delivered to a device yet — that needs the app patch + a real device token + the deploy.

### 12. App-backend wiring (2026-11-30, Boss order 2026-11-29 20:12 — testing data must save in the backend)

- **No backend endpoint was missing, so NO backend code was added in this slice.** Every wired flow uses an endpoint that already existed (verified against this doc + `backend/api/`): `POST /posts` (multipart), `DELETE /posts/:id`, `POST /notifications/read`, `GET /chats/requests`, `POST /chats/requests/:id/accept|reject`, `POST /chats/requests` (send), `GET /rooms/live` (PK opponents). All app-side changes are in `repo/`.
- **Posts — now server-backed (was local-only for create/delete):** `PostService.addPost` returns `Future<bool>` — when configured it calls `ApiService.createPost` and inserts the SERVER post (id from the response; false on server error or missing id, nothing saved locally); when not configured it keeps the local insert. `ApiService.createPost` now also sends `allow_comments` + `is_private` (backend `POST /posts` already accepted them). `PostService.removePost` returns `Future<bool>` — when configured it calls new `ApiService.deletePost` (DELETE /posts/:id, owner-only on the server) first and drops the local copy only on success. Wired in all three composers: feed `_pickPost`, Discover `_pickPost`, New Reel `_post` — all three used to call `PostService.addPost` directly (local even when configured) and all now show an error snack on false. Feed/Discover delete confirmations await `removePost` and snack on failure.
- **Notifications — "Mark all read" now hits the server:** new `ApiService.markNotificationsRead()` (POST /notifications/read `{all:true}`); the screen calls it when configured, then marks locally. The list itself (`GET /notifications`) was already server-backed.
- **PK sheet — demo seeds replaced by live hosts:** `_showPkSheet` is now `Future<void>` — when configured it fetches `ApiService.getLiveRooms('')` and builds opponents from live hosts (own id + this room's host excluded, deduped); on fetch error it snacks and returns. Empty live list → honest "No hosts live right now — try again later." (no seed hosts). When not configured the 3 hardcoded seed hosts remain (offline demo only, labelled DEMO).
- **Chat requests — now server-backed (was local-only except the send call):** `AppState` never imports `ApiService` (ApiService → AppState direction; a reverse import would be circular) — so the server calls live in the screens. New `AppState.replaceChatRequests(List)` (server list replaces the local queue, newest first, persisted; the DEMO seed `cr_demo_ayesha` disappears) + `isServerChatRequest(id)` (server ids tracked in a set — local-only ids never go through the server endpoints). `messages_screen._load()` fetches `GET /chats/requests` when configured. Accept/reject buttons in `messages_screen` + `chat_screen` call `POST /chats/requests/:id/accept|reject` first when configured AND the id is server-backed, then update local state; on server failure the local state is NOT changed and the error is shown. `chat_screen` send flow now calls `ApiService.sendMessageRequest` FIRST and only stores the local record on success (was: store locally, then best-effort server call that could silently fail).
- **Files changed (app only):** `lib/services/api_service.dart` (createPost now sends allowComments/isPrivate; new deletePost, markNotificationsRead, getChatRequests, acceptChatRequest, rejectChatRequest), `lib/services/post_service.dart` (addPost/removePost bool + server insert), `lib/screens/posts_feed_screen.dart` (pick/delete, unused ApiService import removed), `lib/screens/discover_screen.dart` (pick/delete), `lib/screens/new_reel_screen.dart` (_post), `lib/screens/notifications_screen.dart` (mark-all-read), `lib/screens/live_room_screen.dart` (PK sheet live hosts), `lib/state/app_state.dart` (replaceChatRequests + isServerChatRequest), `lib/screens/messages_screen.dart` (_load + accept/reject), `lib/screens/chat_screen.dart` (send-first + accept/reject), `test/api_fake.dart` (MULTIPART /posts returns a created server post; DELETE /posts/:id; POST /notifications/read; GET /chats/requests returns EMPTY by default — a canned request there changed the Chats tab pixels and broke the tour goldens + overflow test, so the wiring test injects its own canned request via its own transport; accept/reject), `test/app_backend_wiring_test.dart` (new, 6 tests).
- **Still local (by design or needs new backend work — NOT wired in this slice):** Groups (backend `api/groups.php` exists, app has zero ApiService group methods); Market listings feed (backend `GET /market/listings` exists, app never calls it — listings are AppState seeds + config `market_sellers`); Visitors (no backend endpoint); Rankings (no backend endpoint — demo leaderboard); Voice messages (backend supports voice upload, app `sendChatMessage` sends text only); Language choice (local by design, §6).
- **Verification:** `flutter analyze` on all touched files — 0 errors, 0 warnings (16 info-level pre-existing, e.g. deprecated material import); `flutter test` full suite — **148/148 green** (baseline 142 + 6 new wiring tests; `test/app_backend_wiring_test.dart` alone 6/6, `overflow_test` 3/3, `zz_tour_test` 6/6 parts). NOTE: the first full run after the wiring (143 pass / 5 fail) caught a real regression from this slice — the fake's canned chat request changed the Chats tab pixels (tour goldens C–F) and height (overflow 360x640); fixed by making the shared fake answer empty requests and letting the wiring test inject its own canned request. The final run above is clean. **NOT verified:** no device, no live backend writes tested — the fake transport stands in for the server; the first real write must be checked on a device against the live backend after the deploy.

## Batch 2 (2026-12-02) - new endpoints the app now calls
- DELETE /users/me - account deletion (Google Play requirement). Backend must erase/anonymise the account, revoke tokens, answer {ok:true}.
- POST /users/:id/report {reason} - report a user (shown on host profile).
- POST /users/:id/block - block a user.
- 401 on any signed-in call (outside /auth/*) = "session expired": the app signs out and shows login. Return 401 only for invalid/expired tokens.
