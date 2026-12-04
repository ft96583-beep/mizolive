# MizoLive backend integration gaps

The delivered ZIP has no backend source. `BACKEND-HANDOVER.md` is documentation, not proof that deployed endpoints exist or behave as described.

| Feature | Frontend surface | Contract evidence in handover | Current status |
|---|---|---|---|
| Authentication | `/auth/request-otp`, `/auth/verify-otp`, `/auth/login`, `/auth/register` | Explicit request paths and token expectations | Frontend token/error validation improved; deployed backend unverified |
| Wallet | `/wallet`, `/wallet/transactions` | Listed in base endpoint section | Server runtime unverified |
| Payments | `/payments/orders`, `/payments/orders/:id` | Listed with server status confirmation | Gateway and callback behavior unverified |
| Cashout | `/wallet/payout-request` | Listed | Backend KYC/eligibility/atomicity unverified |
| Fans Club | `POST /fans-club/join {host_id}` | Described as an endpoint server *should expose* | Not verified; local debit disabled |
| ID Transfer | None specified | Explicitly described as demo-local until backend confirms | No endpoint contract; local debit disabled |
| Shop | `/shop/buy`, `/shop/send` | Described in later handover sections | Backend behavior unverified; local purchase fallback disabled |
| Rewards | `/rewards/checkin`, `/rewards/tasks/:id/claim` | Listed | Server grant response and idempotency unverified |
| Agora | `/agora/token` | Described in service comments/handover | Credentials, token scope and multi-device runtime unverified |
| KYC | `/kyc/...` | KYC section and API paths in handover | Private storage/access policy and runtime unverified |
| Notifications | `/push/token` | FCM section | Firebase project/provider credentials and delivery unverified |
| Posts/media | `/posts`, multipart media endpoints | Listed in handover | Storage policy, size limits, MIME validation and runtime unverified |
| Audio rooms / seats | Room/seat endpoints | Partial seat contract descriptions | End-to-end multi-device audio and authorization unverified |

## Required before enabling money movement

1. Supply backend source or an authoritative OpenAPI/contract document.
2. Confirm authenticated user identity is derived from the bearer token, never client-supplied sender IDs.
3. Enforce atomic balance updates, idempotency keys, duplicate protection and immutable transaction ledger entries server-side.
4. Return authoritative post-transaction balances and transaction IDs.
5. Verify all failure, pending, duplicate, race and replay cases against a staging backend.
6. Only then wire the Flutter UI to the verified endpoint. Never restore local coin mutation as a substitute.
