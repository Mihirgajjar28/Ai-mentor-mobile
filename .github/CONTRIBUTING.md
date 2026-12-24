# Contributing to AI Mentor Mobile

Thank you for contributing to the **AI Mentor** Flutter mobile app (Android & iOS)!

## Local Development Setup

Install the tools for the platform you plan to run:

- **Flutter SDK** on the stable channel with Dart `^3.14.0` (the constraint in `pubspec.yaml`); check the installation with `flutter doctor -v`.
- **Android builds:** Android Studio with the Android SDK and **JDK 21**. CI uses JDK 21; the app's Java/Kotlin bytecode target remains 17.
- **iOS builds:** macOS with Xcode and CocoaPods.

### 1. Backend & Website (`Ai_Mentor`)
Clone and run the companion backend API from [`Ridhesh927/Ai_Mentor`](https://github.com/Ridhesh927/Ai_Mentor):
```bash
git clone https://github.com/Ridhesh927/Ai_Mentor.git
cd Ai_Mentor/backend
npm install
npm start
```

### 2. Mobile App (`Ai-mentor-mobile`)
Clone [`Ridhesh927/Ai-mentor-mobile`](https://github.com/Ridhesh927/Ai-mentor-mobile) and install dependencies:
```bash
git clone https://github.com/Ridhesh927/Ai-mentor-mobile.git
cd Ai-mentor-mobile
flutter pub get
flutter test --no-pub
```

Run on an Android Emulator against a local backend on port `5050`:
```bash
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:5050
```

Run on an iOS Simulator (macOS, after `cd ios && pod install && cd ..`):
```bash
flutter run --dart-define=API_BASE_URL=http://127.0.0.1:5050
```

Run on a USB-connected Android device:
```bash
adb reverse tcp:5050 tcp:5050
flutter run --dart-define=API_BASE_URL=http://127.0.0.1:5050
```

### 3. GitHub Actions Secrets & Variables (Installer Builds)
To produce signed Android (`.apk` / `.aab`) and iOS (`.ipa`) installer artifacts in `.github/workflows/build.yml`, add these secrets/variables under **Settings → Secrets and variables → Actions**:

| Name | Type | Purpose |
| --- | --- | --- |
| `API_BASE_URL` | Secret or Variable | Hosted HTTPS backend URL (`--dart-define=API_BASE_URL`) |
| `RAZORPAY_KEY_ID` | Secret | Razorpay public key ID (`--dart-define=RAZORPAY_KEY_ID`) |
| `FIREBASE_API_KEY` | Secret | Optional explicit Firebase API key (`--dart-define`) |
| `FIREBASE_APP_ID` | Secret | Optional explicit Firebase App ID (`--dart-define`) |
| `FIREBASE_MESSAGING_SENDER_ID` | Secret | Optional Firebase Messaging Sender ID (`--dart-define`) |
| `FIREBASE_PROJECT_ID` | Secret | Optional Firebase Project ID (`--dart-define`) |
| `GOOGLE_SERVICES_JSON_BASE64` | Secret | Base64-encoded `android/app/google-services.json` |
| `SIGNING_KEY` | Secret | Base64-encoded Android release keystore (`.jks`) |
| `ALIAS` | Secret | Android keystore `keyAlias` |
| `KEY_STORE_PASSWORD` | Secret | Android keystore `storePassword` |
| `KEY_PASSWORD` | Secret | Android keystore key password |
| `GOOGLE_SERVICE_INFO_PLIST_BASE64` | Secret | Base64-encoded `ios/Runner/GoogleService-Info.plist` |
| `IOS_CERTIFICATE_BASE64` | Secret | Base64-encoded Apple Distribution `.p12` certificate |
| `IOS_CERTIFICATE_PASSWORD` | Secret | Password for the Apple `.p12` certificate |
| `IOS_PROVISION_PROFILE_BASE64` | Secret | Base64-encoded `.mobileprovision` profile |
| `IOS_EXPORT_OPTIONS_PLIST_BASE64` | Secret | Base64-encoded `ExportOptions.plist` for IPA export |

> **Never commit** `.env`, `google-services.json`, `GoogleService-Info.plist`, `key.properties`, or `*.jks` files—they are excluded by `.gitignore`.

## Pull Requests

* Follow standard [Effective Dart](https://dart.dev/effective-dart) style and Riverpod/GoRouter conventions used in `lib/`.
* Keep bottom sheets safe-area aware (`showAppBottomSheet` / `showMaterial3PickerBottomSheet` / `ScreenInsets`) and test Light, Dark, AMOLED Black themes, and Color Presets.
* Run `flutter test --no-pub` and attach screenshots/recordings for UI updates.
