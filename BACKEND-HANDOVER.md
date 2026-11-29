# Mizo Live — Frontend Handover for Backend Developer
Build: 2026-11-14 (VIP redesign). Flutter app, zero third-party packages.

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
- OTP: baseUrl khali ho to review mode (koi bhi mukammal 6-digit code qabool) — sirf client testing ke liye.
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
