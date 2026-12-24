<div align="center">
  <img src="./assets/images/upto.png" alt="UptoSkills" width="220" />

  <h1>AI Mentor Mobile</h1>

  <p><strong>Learn smarter · Anywhere on Android &amp; iOS · Powered by AI</strong></p>

  <p>
    The official Flutter mobile application for <strong>UptoSkills AI Mentor</strong> — delivering
    AI-assisted courses, generated video lessons, interactive study tools, learning analytics,
    community discussions, system notifications, and course payments on Android and iOS.
  </p>

  <p>
    <a href="#app-showcase"><strong>App Showcase</strong></a> ·
    <a href="#quick-start"><strong>Quick Start</strong></a> ·
    <a href="#architecture"><strong>Architecture</strong></a> ·
    <a href="#documentation"><strong>Documentation</strong></a> ·
    <a href="#contributing"><strong>Contributing</strong></a>
  </p>

  <p>
    <a href="./.github/workflows/build.yml"><img src="https://img.shields.io/badge/CI-Android_%26_iOS-2088FF?style=for-the-badge&logo=githubactions&logoColor=white" alt="GitHub Actions CI" /></a>
    <img src="https://img.shields.io/badge/Flutter-Material_3-02569B?style=for-the-badge&logo=flutter&logoColor=white" alt="Flutter Material 3" />
    <img src="https://img.shields.io/badge/Dart-%5E3.14.0-0175C2?style=for-the-badge&logo=dart&logoColor=white" alt="Dart ^3.14.0" />
    <img src="https://img.shields.io/badge/Riverpod-2.6-00A8E8?style=for-the-badge&logo=flutter&logoColor=white" alt="Flutter Riverpod 2.6" />
    <img src="https://img.shields.io/badge/GoRouter-14.8-1565C0?style=for-the-badge" alt="GoRouter 14.8" />
    <img src="https://img.shields.io/badge/Dio-5.8-4B5563?style=for-the-badge" alt="Dio 5.8" />
    <img src="https://img.shields.io/badge/Firebase-Auth-FFCA28?style=for-the-badge&logo=firebase&logoColor=111" alt="Firebase Auth" />
    <img src="https://img.shields.io/badge/Razorpay-%26_Stripe-0C2451?style=for-the-badge&logo=razorpay&logoColor=white" alt="Razorpay and Stripe" />
    <img src="https://img.shields.io/badge/Android-API_21%2B-3DDC84?style=for-the-badge&logo=android&logoColor=111" alt="Android API 21+" />
    <img src="https://img.shields.io/badge/iOS-Supported-000000?style=for-the-badge&logo=apple&logoColor=white" alt="iOS Supported" />
    <img src="https://img.shields.io/badge/Version-v0.1.2-0D9488?style=for-the-badge" alt="Version v0.1.2" />
  </p>
</div>

## App showcase

<table align="center">
  <tr>
    <td align="center" width="33%">
      <strong>Home Dashboard</strong><br/><br/>
      <img src="./assets/screenshots/home_screen.png" alt="AI Mentor Home Dashboard" width="220" /><br/><br/>
      <sub>Learning streak hero card, resume banner, KPI metrics, weekly activity chart, and today's study plan.</sub>
    </td>
    <td align="center" width="33%">
      <strong>Course Catalog</strong><br/><br/>
      <img src="./assets/screenshots/courses_screen.png" alt="AI Mentor Course Catalog" width="220" /><br/><br/>
      <sub>Searchable course library with Enrolled/All filters and category &amp; difficulty level bottom sheets.</sub>
    </td>
    <td align="center" width="33%">
      <strong>Course Overview</strong><br/><br/>
      <img src="./assets/screenshots/course_overview.png" alt="AI Mentor Course Overview" width="220" /><br/><br/>
      <sub>Interactive syllabus preview, learner reviews, free enrollment, and Razorpay &amp; Stripe checkout.</sub>
    </td>
  </tr>
  <tr>
    <td align="center" width="33%">
      <strong>AI Mentor Chat</strong><br/><br/>
      <img src="./assets/screenshots/ai_chat_screen.png" alt="AI Mentor Assistant Chat" width="220" /><br/><br/>
      <sub>Conversational AI study companion with contextual prompts and in-app navigation deep-link actions.</sub>
    </td>
    <td align="center" width="33%">
      <strong>Progress &amp; Planner</strong><br/><br/>
      <img src="./assets/screenshots/progress_screen.png" alt="Progress and Study Planner" width="220" /><br/><br/>
      <sub>Study analytics overview, session logging, calendar study tasks, and certificate verification.</sub>
    </td>
    <td align="center" width="33%">
      <strong>Community Discussions</strong><br/><br/>
      <img src="./assets/screenshots/community_screen.png" alt="Community Discussions" width="220" /><br/><br/>
      <sub>Global learning categories and course-specific discussion rooms with threads, replies, and reporting.</sub>
    </td>
  </tr>
</table>

## Table of contents

- [App showcase](#app-showcase)
- [Platform overview](#platform-overview)
- [Key capabilities](#key-capabilities)
- [Architecture](#architecture)
- [Backend targets and ports](#backend-targets-and-ports)
- [Technology stack](#technology-stack)
- [Repository structure](#repository-structure)
- [Prerequisites](#prerequisites)
- [Quick start](#quick-start)
- [Environment configuration](#environment-configuration)
- [Development commands](#development-commands)
- [Quality and validation](#quality-and-validation)
- [Continuous integration](#continuous-integration)
- [Security](#security)
- [Documentation](#documentation)
- [Contributing](#contributing)
- [Project context](#project-context)

## Platform overview

**AI Mentor Mobile** connects learners on Android and iOS directly to the UptoSkills **AI Mentor** platform backend (`com.uptoskills.ai_mentor`):

1. The **Flutter mobile app** handles authentication, onboarding, course discovery, video & AI lesson playback, study tools (flashcards, quizzes, code explainer), analytics, study planning, community threads, notifications, and payments.
2. The **User API** (`Node.js / Express / PostgreSQL`) manages learner accounts, enrollments, course progress, payment orders/webhooks, community posts, notifications, and AI job orchestration.
3. The **Python AI service** (`FastAPI`) powers AI Mentor chat responses, code explanations, celebrity voiceover lesson videos, transcripts, and syllabus/quiz/flashcard generation.

## Key capabilities

### Authentication & onboarding

- Email/password sign-in, sign-up with live line-by-line password validation, and password recovery (`/forgot-password`, `/reset-password`)
- Firebase Google Sign-In bridged to `/api/auth/google-login`
- Profile completion flow (photo upload from Photos/Camera, bio, and optional account password setup)
- Encrypted JWT storage (`Keychain` on iOS / `EncryptedSharedPreferences` on Android)

### Learning & AI tools

- Personalized Home dashboard with streak tracking, resume-learning banner, weekly activity chart, and today's study plan
- Searchable Course Catalog with category/level filter sheet, previews, reviews, free enrollment, and paid checkout (**Razorpay** native SDK + **Stripe** checkout session polling)
- Learning Workspace with module/lesson syllabus, video player (`chewie` / `video_player`) with resume position sync, synced transcripts, and AI voiceover video generation
- Interactive **3D-flip Flashcards**, **Lesson Quizzes**, **AI Code Explainer**, and **AI Mentor Chat** (dedicated tab + in-context assistant bottom sheet with route deep-links)

### Progress, community & personalization

- Analytics dashboard, study session logging, watched-video history, calendar study tasks, and downloadable/shareable PDF **Certificates**
- Global and per-course **Community Discussions** with sorting, replies, editing, and content reporting
- Real-time notifications screen synced to native **Android / iOS system tray notifications**
- Light, Dark, AMOLED Black, and System themes paired with 7 Material 3 Color Presets (`Default`, `Ocean Indigo`, `Emerald Mint`, `Sunset Coral`, `Royal Violet`, `Crimson Rose`, and `Amber Gold`)
- Multi-language support defaulting to **System Default** (following Android/iOS OS locales and device-supported languages with automatic English fallback), gesture-navigation adaptive safe-area insets, Edit Profile with photo upload/removal, Change Password, Learning Preferences, Contact Support, Documentation, and Report an Issue

## Architecture

```text
Flutter Mobile App (Android / iOS)
  ├── GoRouter + Auth/Profile Completion Guards
  ├── Riverpod State Providers + LocalCacheService (offline cache fallback)
  └── Dio HTTP Client (AuthInterceptor + RetryInterceptor)
         │
         ▼
  User API (:5000 / :5050 on local macOS / HTTPS in production)
         ├── PostgreSQL (users, courses, lessons, payments, community, notifications)
         └── Python AI Service (:8000 · FastAPI / Gemini / Groq / TTS / FFmpeg)
```

## Backend targets and ports

| Target Environment                 | Recommended `API_BASE_URL`   | Notes                                                                        |
| ---------------------------------- | ---------------------------- | ---------------------------------------------------------------------------- |
| Production / Hosted API            | `https://api.yourdomain.com` | Standard HTTPS for release APK, AAB, and IPA builds                          |
| Android Emulator (`emulator-5554`) | `http://10.0.2.2:5050`       | `10.0.2.2` maps to host loopback; port `5050` avoids macOS AirPlay on `5000` |
| Physical Android (USB)             | `http://127.0.0.1:5050`      | Run `adb reverse tcp:5050 tcp:5050` first                                    |
| iOS Simulator                      | `http://127.0.0.1:5050`      | Local networking enabled in `ios/Runner/Info.plist`                          |

## Technology stack

| Area                    | Technologies                                                                                                                                        |
| ----------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------- |
| Framework & Language    | Flutter (Material 3), Dart `^3.14.0`                                                                                                                |
| State & Navigation      | `flutter_riverpod`, `go_router`                                                                                                                     |
| Networking & Storage    | `dio`, `flutter_secure_storage`, `shared_preferences`, `connectivity_plus`                                                                          |
| Media & UI              | `chewie`, `video_player`, `fl_chart`, `cached_network_image`, `google_fonts`, `lucide_icons_flutter`, `image_picker`, `share_plus`, `path_provider` |
| Auth, Payments & System | `firebase_core`, `firebase_auth`, `google_sign_in`, `razorpay_flutter`, `url_launcher`, `flutter_local_notifications`, `intl` |
| CI / Automation         | GitHub Actions (`.github/workflows/build.yml`) for Flutter tests, Android APK/AAB, and iOS IPA                                                      |

## Repository structure

```text
Ai-mentor-mobile/
├── .github/
│   ├── ISSUE_TEMPLATE/        Bug report and feature request templates
│   ├── workflows/build.yml    Test, Android APK/AAB, iOS IPA, and Draft Release CI
│   ├── CODE_OF_CONDUCT.md     Community standards
│   ├── CONTRIBUTING.md        Setup, GitHub Secrets reference, and PR guide
│   └── PULL_REQUEST_TEMPLATE.md
├── android/                   Android Gradle project (com.uptoskills.ai_mentor)
├── assets/
│   ├── icons/                 Brand launcher artwork
│   ├── images/                UptoSkills wordmark and in-app illustrations
│   └── screenshots/           App showcase screenshots
├── ios/                       iOS Xcode project, Runner assets, and Podfile
├── lib/
│   ├── core/                  EnvConfig, Dio client, Router, Storage, Theme, Safe-area & UI widgets
│   └── features/
│       ├── auth/              Login, SignUp, Google Sign-In, Password Reset, Complete Profile
│       ├── community/         Global & course discussion threads and moderation
│       ├── courses/           Catalog, filters, detail view, Stripe/Razorpay checkout
│       ├── dashboard/         Home dashboard KPIs, weekly activity chart, today's plan
│       ├── learning/          Video playback, syllabus, transcripts, AI video generator
│       ├── mentor/            AI Mentor chat tab & bottom sheet assistant
│       ├── notifications/     In-app notification feed + OS tray notification sync
│       ├── progress/          Analytics, study planner tasks, certificates, watched videos
│       └── settings/          Profile editor, preferences, legal sheets, docs, support, reports
├── test/                      Unit and widget tests across core & feature modules
├── pubspec.yaml               App dependencies and bundled assets
└── README.md                  Repository overview
```

## Prerequisites

Install the following before building locally:

- **Flutter SDK** on the `stable` channel with Dart `^3.14.0` (the constraint in `pubspec.yaml`) — verify with `flutter doctor -v`
- **Android Studio and Android SDK** for Android builds. Use **JDK 21**, matching `.github/workflows/build.yml`; the app targets Java/Kotlin bytecode 17 and supports Android API 21+
- **Xcode & CocoaPods** (macOS only) for iOS Simulator and `.ipa` builds
- Running instance of the [UptoSkills AI Mentor Web & Backend](https://github.com/Ridhesh927/Ai_Mentor) (PostgreSQL, Node.js User API, and optional Python AI service)

## Project repositories

The mobile app is hosted at [`Ridhesh927/Ai-mentor-mobile`](https://github.com/Ridhesh927/Ai-mentor-mobile). Its companion website and backend are hosted separately:

| Project | Repository | Role |
| --- | --- | --- |
| **Website & Backend** | [`Ridhesh927/Ai_Mentor`](https://github.com/Ridhesh927/Ai_Mentor) | React web platform, Node.js/Express API (`backend/`), PostgreSQL schema, and Python FastAPI AI service |
| **Mobile App (This Repo)** | [`Ridhesh927/Ai-mentor-mobile`](https://github.com/Ridhesh927/Ai-mentor-mobile) | Official Flutter mobile application for Android & iOS |

## Quick start

### 1. Set up the Backend & Website (`Ai_Mentor`)

Clone the companion web & backend repository, configure PostgreSQL + environment variables, and start the backend API:

```bash
git clone https://github.com/Ridhesh927/Ai_Mentor.git
cd Ai_Mentor/backend
npm install
# Configure .env (DATABASE_URL / PG*, JWT_SECRET, PORT=5050, optional Stripe/Razorpay/Firebase keys)
npm start
```

_(On macOS, running the User API on port `5050` avoids conflict with AirPlay Receiver on port `5000`. Optionally start the Python FastAPI AI service in `Ai_Mentor` on port `8000` for AI lesson generation and chat.)_

### 2. Clone and set up the Flutter Mobile App (`Ai-mentor-mobile`)

```bash
git clone https://github.com/Ridhesh927/Ai-mentor-mobile.git
cd Ai-mentor-mobile
flutter pub get
```

_(For iOS builds on macOS, also install CocoaPods dependencies: `cd ios && pod install && cd ..`.)_

### 3. Run on Android Emulator, Physical Device, or iOS Simulator

With the backend running on port `5050`, launch the Flutter client pointing to your local API host:

```bash
# Android Emulator (10.0.2.2 maps to host loopback)
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:5050

# Physical Android device over USB
adb reverse tcp:5050 tcp:5050
flutter run --dart-define=API_BASE_URL=http://127.0.0.1:5050

# iOS Simulator
flutter run --dart-define=API_BASE_URL=http://127.0.0.1:5050
```

## Environment configuration

Compile-time configuration is injected through `--dart-define` in `lib/core/config/env_config.dart` so no secrets live in source control:

| Variable                       | Required | Description                                                                                                  |
| ------------------------------ | -------- | ------------------------------------------------------------------------------------------------------------ |
| `API_BASE_URL`                 | Yes      | Base URL of the AI Mentor User API (`https://...` in production; `10.0.2.2:5050` / `127.0.0.1:5050` locally) |
| `RAZORPAY_KEY_ID`              | Optional | Razorpay key ID for native Razorpay course checkout                                                          |
| `FIREBASE_API_KEY`             | Optional | Explicit Firebase API key (alternative to `google-services.json` / `GoogleService-Info.plist`)               |
| `FIREBASE_APP_ID`              | Optional | Explicit Firebase App ID                                                                                     |
| `FIREBASE_MESSAGING_SENDER_ID` | Optional | Explicit Firebase Messaging Sender ID                                                                        |
| `FIREBASE_PROJECT_ID`          | Optional | Explicit Firebase Project ID                                                                                 |

For Google Sign-In on native builds, place your Firebase `google-services.json` in `android/app/` (and `GoogleService-Info.plist` in `ios/Runner/`), or supply Base64 secrets in GitHub Actions.

## Development commands

```bash
# Install Dart packages
flutter pub get

# Run all unit & widget tests headlessly (no emulator or Gradle required)
NO_PROXY=127.0.0.1,localhost no_proxy=127.0.0.1,localhost flutter test --no-pub

# Build release Android APK & App Bundle
flutter build apk --release --dart-define=API_BASE_URL=https://api.yourdomain.com
flutter build appbundle --release --dart-define=API_BASE_URL=https://api.yourdomain.com

# Build iOS simulator or release IPA (macOS)
flutter build ios --simulator --no-pub --dart-define=API_BASE_URL=http://127.0.0.1:5050
flutter build ipa --release --export-options-plist=ios/ExportOptions.plist --dart-define=API_BASE_URL=https://api.yourdomain.com
```

## Quality and validation

Before opening a pull request:

1. Run `flutter test --no-pub` and verify all unit & widget tests pass cleanly.
2. Verify layout across light and dark modes, keyboard insets, and Android gesture vs. 3-button navigation bars.
3. Confirm no `.env`, `google-services.json`, `GoogleService-Info.plist`, `key.properties`, `*.jks`, `.p12`, or temporary staging files are staged.

## Continuous integration

GitHub Actions (`.github/workflows/build.yml`) triggers on pushes and pull requests to `main` / `master` as well as manual `workflow_dispatch`:

- **Tests:** Runs `flutter pub get` and `flutter test --no-pub` on `ubuntu-latest`.
- **Android Installers:** Injects optional `GOOGLE_SERVICES_JSON_BASE64` and release keystore (`SIGNING_KEY`, `ALIAS`, `KEY_STORE_PASSWORD`, `KEY_PASSWORD`) to build signed universal APK, split-per-ABI APKs, and App Bundle (`.aab`).
- **iOS Installer:** Installs CocoaPods on `macos-latest`, injects optional `GOOGLE_SERVICE_INFO_PLIST_BASE64` and Apple Distribution certificates/profiles, and outputs `.ipa` (or unsigned `.ipa` fallback on PRs).
- **Draft Release:** Tags `v<version>` from `pubspec.yaml` and attaches all built Android & iOS installers to a Draft GitHub Release.

See [`.github/CONTRIBUTING.md`](./.github/CONTRIBUTING.md) for the complete GitHub Actions Secrets and Variables reference.

## Security

- Never commit `.env*`, API keys, keystores (`*.jks`, `*.keystore`), `android/key.properties`, `google-services.json`, `GoogleService-Info.plist`, `.p12` certificates, or provisioning profiles.
- JWTs are stored exclusively in encrypted platform storage (`flutter_secure_storage`).
- Plaintext HTTP in `android/app/src/main/res/xml/network_security_config.xml` and `ios/Runner/Info.plist` (`NSAllowsLocalNetworking`) is scoped strictly to local development hosts (`10.0.2.2`, `127.0.0.1`, `localhost`). Release builds should always use HTTPS.

## Documentation

- [`.github/CONTRIBUTING.md`](./.github/CONTRIBUTING.md): local setup, GitHub Actions Secrets table, and PR checklist
- [`.github/workflows/build.yml`](./.github/workflows/build.yml): automated Android & iOS test/release workflow
- [`.github/PULL_REQUEST_TEMPLATE.md`](./.github/PULL_REQUEST_TEMPLATE.md): pull request checklist
- [`.github/ISSUE_TEMPLATE/bug_report.md`](./.github/ISSUE_TEMPLATE/bug_report.md): mobile bug report template
- [`.github/ISSUE_TEMPLATE/feature_request.md`](./.github/ISSUE_TEMPLATE/feature_request.md): mobile feature request template
- [`.github/CODE_OF_CONDUCT.md`](./.github/CODE_OF_CONDUCT.md): community standards
- [AI Mentor Mobile Repository](https://github.com/Ridhesh927/Ai-mentor-mobile): official Flutter client repository for Android & iOS
- [AI Mentor Web & Backend Platform](https://github.com/Ridhesh927/Ai_Mentor): companion React web apps, Node.js APIs, and Python AI service

## Contributing

Contributions should use a focused branch and pull request against `main` or `master`. Run `flutter test --no-pub`, verify changes across Android/iOS where applicable, and follow [`.github/CONTRIBUTING.md`](./.github/CONTRIBUTING.md).

## Project context

**AI Mentor** is a product of **UptoSkills** (`com.uptoskills.ai_mentor`). This mobile client ([`Ai-mentor-mobile`](https://github.com/Ridhesh927/Ai-mentor-mobile)) accompanies the [UptoSkills AI Mentor web and backend platform](https://github.com/Ridhesh927/Ai_Mentor).
