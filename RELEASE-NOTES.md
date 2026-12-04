# MizoLive source update — 2026-12-02

- API transports no longer accept a success envelope on non-2xx HTTP responses.
- Backend error payloads are retained for authentication error routing.
- OTP, password and Google login require a valid server-issued session token.
- Multipart file upload streams file bytes and handles session expiration.
- Client-only coin mutation paths have been removed/disabled where they could imply real purchases, rewards, Fans Club membership or ID transfers without server confirmation.
- CI now runs Flutter tests, refuses debug-signed release APKs, and generates SHA-256 checksum sidecars.
- Remaining backend, account-isolation, certificate-bootstrap and runtime-testing blockers are documented in `AUDIT-REPORT.md`, `BACKEND-GAPS.md` and `SECURITY-AUDIT.md`.

# MizoLive source update — 2026-12-03 (frontend hardening pass)

- All external URL opens (force-update, optional update, support/report email) now go through the central `SafeLinks` allowlist instead of raw `launchUrl`.
- Removed unused `url_launcher` imports from screens that no longer call it directly.
- `SecureLocalStore` and `SecureTokenStore` now emit privacy-safe debug logs (kDebugMode only) when falling back to in-memory storage, so persistence failures are visible during development without leaking data.
- Cleaned leftover Flutter template TODO comment in `android/app/build.gradle.kts`.
- No new local money-mutation paths; session-isolation and fail-closed money endpoints remain in place.

# 2026-12-04 repair pass (Claude)
- RESTORED lib/services/post_service.dart (was missing from the zip while 10 files import it: build would have failed).
- RESTORED .gitignore (keystores / key.properties must never be committed).
- Workflow: removed the stale "unzip app-source.zip" step (this project is flat, there is no app-source.zip).
- Static checks run (no Flutter SDK here): every import resolves, all packages declared in pubspec, brackets balanced in all lib files, service calls match definitions. NOT a compile - the GitHub build is the real test.
