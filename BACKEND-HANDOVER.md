# Pak Live — Frontend Handover for Backend Developer
Build: 2026-11-14 (VIP redesign). Flutter app, zero third-party packages.

## Connect the backend — ONE place
`lib/services/api_service.dart` → `ApiConfig.baseUrl` mein backend ka address
(masalan 'https://api.paklive.app/v1'). Optional `ApiConfig.apiKey` (X-Api-Key header).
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
  "logo_url": "https://cdn.paklive.app/logo.png",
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
  "user_id": "PL-10000",
  "author_name": "Ayesha Khan",
  "author_handle": "@ayesha",
  "type": "photo",
  "media_url": "https://cdn.paklive.app/uploads/users/PL-10000/posts/p_01J....jpg",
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
  ID at registration (`PL-10001`, `PL-10002`, ... from a persisted
  counter; the pre-registration default PL-10000 is never assigned).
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
- **Referral detail:** the app shows the admin-set reward from
  /config `referral_reward_coins`; the invite-link format is
  still the server's to define.
Batch-4B pushed 2026-11-18.

- Fix 1 (2026-11-18): messages_screen.dart const Center error fixed (non-const theme color).

- Fix 2 (2026-11-18): Go Live seats default clamped to level max + locked-seat lock icon and message; live-approval pending screen fully English (tr keys); FAQ sign-in/recharge/forgot-password answers corrected; splash 2.2s; Settings rows fully tappable (Expanded label).
- Fix 3 (2026-11-18): every registration draws a fresh unique user ID from the persisted counter (the Batch-4 guard only fired once per device — the 5-pass user test proved three accounts all got PL-10001).
