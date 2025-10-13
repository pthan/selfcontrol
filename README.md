# selfcontrol

A new Flutter project.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Lab: Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Cookbook: Useful Flutter samples](https://docs.flutter.dev/cookbook)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.

## Android release signing (APK)

To install a release APK on your phone, the APK must be signed. This project is configured to:

- Use `android/key.properties` if present to sign the `release` build.
- Fall back to debug signing if `key.properties` is missing (useful for local runs, but some devices may reject such APKs or conflict with previously installed builds).

Setup steps:

1. Generate a keystore (one-time):
   - `keytool -genkeypair -v -keystore your-release-key.jks -keyalg RSA -keysize 2048 -validity 10000 -alias your-key-alias`
2. Copy `android/key.properties.example` to `android/key.properties` and fill in:
   - `storeFile` = path to `your-release-key.jks`
   - `storePassword`, `keyAlias`, `keyPassword` = your values from step 1
3. Build a signed APK:
   - `flutter build apk --release`
   - Output: `build/app/outputs/flutter-apk/app-release.apk`
4. If install fails with “App not installed”, try:
   - Uninstall any existing app with the same `applicationId` (`com.example.selfcontrol`) from the device first (signature mismatch causes conflicts).
   - Ensure “Install unknown apps” is allowed for your file manager/browser.
   - If you previously installed a debug-signed build from another machine, uninstall it before installing the new release-signed APK.

Security notes:

- Never commit `android/key.properties` or `.jks` files. They’re gitignored by default.
- Back up your keystore and passwords; you cannot recover a lost release key.
