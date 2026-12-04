# MizoLive source audit and root-cause changes

Audit input: `app-source.zip` supplied inside the uploaded archive. The nested source archive contains 141 filesystem entries, including 88 Dart source files and a single existing test file. The outer archive also contains the GitHub Actions workflow. No backend source tree or release signing credentials were included.

## Confirmed findings and changes made

| Area | Confirmed root cause | Change | Verification status |
|---|---|---|---|
| API HTTP handling | `_request` and `_multipart` accepted `{ok:true}` as success without requiring a 2xx HTTP status. A proxy/error response could therefore be treated as a successful operation. | Both transports now require a 2xx status before accepting `ok:true`; non-2xx payloads/status codes are retained in `ApiResult.errorWithData`. | Source reviewed; runtime tests not run (Flutter SDK unavailable). |
| Login error routing | `_request` discarded error response data, while `loginWithPassword` attempted to read `needs_verification` and `target` from `r.data`. The unverified-account OTP path could never receive the backend fields. | Error results now preserve the decoded backend payload, and password login forwards it. | Regression test added for preserved error payload. Not executed. |
| Authenticated entry | OTP and password login returned success even when the backend response did not include a usable session token. | OTP and password login now reject responses without a non-empty token. Google sign-in also validates its returned session token. | Source reviewed; auth integration tests not run. |
| Multipart uploads | Files were fully read into memory before upload, and multipart handling lacked the same 401 session-expiration callback as normal requests. | File bodies now stream from `File.openRead()`; multipart requests apply 401 handling and HTTP status validation. | Source reviewed; upload tests not run. |
| Local coin mutation | `AppState` exposed local coin spending/credit helpers. Shop had an offline local purchase fallback; Fans Club and ID Transfer directly debited local balances; referral registration could locally credit a configured reward. | Removed unused local wallet mutation helpers and local shop purchase method; disabled local Fans Club/ID Transfer success; shop unavailable state now clearly says no coins were deducted; referral attribution no longer mints coins locally; legacy local task/check-in methods cannot mint rewards. | Call-site search confirms removed methods have no remaining callers. Runtime tests not run. |
| Release signing | CI explicitly continued without keystore secrets and produced a debug-signed release APK; Gradle also silently fell back to debug signing. | CI now fails if any signing secret is missing or the keystore/alias cannot be validated. Gradle release configuration fails closed without a complete keystore. | YAML parsed successfully; Gradle/Android build not run. |
| CI verification | Workflow did not run `flutter test` and did not generate APK checksums. | Added `flutter test --reporter expanded` and SHA-256 checksum generation for each release APK; checksum files are attached to the GitHub release. | Workflow YAML parsed successfully; workflow not executed. |

## Backend integration blockers

The supplied archive contains only the Flutter frontend and `BACKEND-HANDOVER.md`; it does not contain backend implementation or a live API contract test environment.

- Fans Club: handover describes `POST /fans-club/join {host_id}` as an endpoint the server *should expose*. It is not an implemented/verified contract in this Flutter bundle.
- ID Transfer: handover explicitly says transfers are demo-local until backend confirmation; no verified transfer endpoint/request/response contract is supplied.
- Payment, wallet, payout, KYC, chat, posts, notifications, Agora token issuance, room seats and other backend operations cannot be proven end-to-end without backend source/deployment access and test accounts.
- Do not re-enable local currency mutation as a workaround. Add the client integration only after the backend contract is confirmed and server-side atomic/idempotent transaction handling exists.

## Known unresolved risks requiring follow-up

1. **Account isolation remains incomplete.** `AppState.resetSession()` currently clears premium/new-account flags but does not comprehensively clear all account-owned profile, chat, group, wallet, notification, visitor, KYC, seller, membership and cached-media state. `clearSignedIn()` only clears the signed-in flag. A full account-scoped persistence redesign is required; it was not safe to guess which preferences are device-global versus account-owned.
2. **Certificate pin bootstrap uses TOFU.** `CertificatePinner` accepts a pin delivered by the initial unpinned `/config` response and then persists it. Normal platform TLS validates that initial connection, but this is not an authenticated out-of-band pin bootstrap. A trusted-CA interception during first bootstrap could supply an attacker-controlled pin. Replace this with an out-of-band trusted pin set or authenticated pin-rotation protocol before claiming strong certificate pinning.
3. **Secure-storage failures are swallowed.** `SecureTokenStore` and `SecureLocalStore` fall back or return null on storage failures without a surfaced diagnostic. The in-memory session may work until process exit, but persistence failure can surprise users. Add privacy-safe diagnostics and explicit session-persistence state.
4. **Several production features are backend-dependent.** No backend source was supplied, so endpoint correctness, authorization enforcement, transaction atomicity, push delivery, live room synchronization, actual multi-device chat/audio, and KYC document privacy cannot be certified.
5. **Test coverage is far below the requested acceptance suite.** The source archive initially contained one small `ApiResult` unit test. Only a focused regression test was added in this pass. Auth, account isolation, wallet, payment, Agora, chat, media and widget/integration suites remain to be written and executed.
6. **Full device/runtime validation is outstanding.** No Flutter/Dart SDK, Android SDK build environment, emulator, physical device, backend credentials or signing secrets are available in this execution environment.

## Scope and honest status

All source paths were inventoried and the highest-risk API, authentication, wallet-mutation and release-signing paths were traced and modified. This is not a certification that every one of the 88 Dart files has passed a line-by-line human review or that all acceptance criteria are complete. Flutter formatting, analyzer, unit/widget/integration tests, APK build, signing verification, and device tests remain unverified.

## Update (Batch 4) - account isolation
- ROOT CAUSE: resetSession() only cleared premium flags; KYC, seller, live approval, groups, transfers, fans club, profile, posts and notifications of account A stayed in memory AND in SharedPreferences, so account B saw them. Late responses from account A could also repopulate state after logout.
- FIX: resetSession() is now the single logout wipe (memory + all account-owned preference keys + secure top-up store + notifications + cached posts). ApiService has a session generation counter; any response that arrives after the session changed (logout or new token) is discarded in both _request and _multipart.
- TEST: test/session_reset_test.dart (written, NOT run - no Flutter SDK here).
- LIMITATION: device-wide settings (language, alert toggles) are intentionally kept. Direct-message history and server notification state still need server-side scoping (see BACKEND-GAPS.md).
