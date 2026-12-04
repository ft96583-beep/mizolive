# MizoLive security review — source-level findings

## Addressed in this pass

- API success is now gated by HTTP 2xx as well as the documented `{ok:true}` envelope.
- Authentication entry now requires a non-empty session token from the relevant auth response.
- Password-login backend error payload is preserved so unverified-account routing can use the server-provided target.
- Multipart file content is streamed rather than loaded entirely into a byte array.
- Multipart 401 responses now trigger the session-expiration callback.
- Local client-only coin minting/spending paths used by shop, Fans Club, ID Transfer, task/check-in compatibility helpers and referral registration were disabled/removed.
- Release build signing fails closed rather than falling back to debug signing.

## Outstanding

- Certificate pin TOFU bootstrap is not a secure authenticated pin bootstrap. The first `/config` response is fetched under ordinary platform TLS and can teach the app a new pin. Establish trust out-of-band or use a separately authenticated rotation mechanism.
- `ApiConfig.pinnedCertificatePem` is empty in the submitted source; before a pin is learned, money endpoints are blocked by the current policy, but this also means the app's first connection/bootstrap trust story must be addressed before production claims.
- Account-specific state is persisted in SharedPreferences and reset is incomplete. Separate device preferences from per-account state and namespace server caches by authenticated account ID.
- Review every deep link and external URL path against a strict allowlist; no full external navigation audit is certified in this pass.
- Confirm Firebase configuration contains only public client identifiers and no service-account/private credential material. Server credentials must remain server-side.
- Validate KYC object storage is private, time-limited, authenticated and never served from public media paths.
- Add rate limits and abuse controls server-side for OTP, transfers, payments, rewards, gifts, chat and media uploads.

No claim of a complete penetration test or production security certification is made.
