# Build and test report

## Environment

- Flutter SDK: unavailable
- Dart SDK: unavailable
- Java: present
- Android SDK / emulator: not confirmed available
- Backend credentials / staging API: not supplied
- Release keystore / signing secrets: not supplied

## Checks performed

- Outer ZIP extracted successfully.
- Nested `app-source.zip` extracted successfully.
- Source inventory: 141 filesystem entries; 88 Dart files.
- GitHub Actions workflow YAML parsed successfully with PyYAML.
- Grep/call-site review performed for local wallet mutation helpers after changes; no remaining UI call sites for removed `spendCoins`, `addCoins`, or local `buyShopItem` were found.

## Not run

- `flutter pub get`
- `dart format`
- `flutter analyze`
- `flutter test`
- `flutter build apk --release`
- APK signature verification
- SHA-256 generation for a real APK
- Emulator / physical-device testing
- Two-device audio, video, messaging and push tests

The CI workflow has been updated to run analyzer and tests, require valid release signing secrets, build split release APKs, and publish SHA-256 sidecar files. It has not been executed here.
