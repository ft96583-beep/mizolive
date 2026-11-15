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
