<div align="center">

# 💸 IOU Tracker

**Keep track of who owes who - without the awkward conversations.**

A clean, modern app for tracking debts and splitting expenses with friends,<br>
built with Flutter. Your ledger stays on your device, with optional private Google Drive backups.

![Flutter](https://img.shields.io/badge/Flutter-02569B?style=for-the-badge&logo=flutter&logoColor=white)
![Dart](https://img.shields.io/badge/Dart-0175C2?style=for-the-badge&logo=dart&logoColor=white)
![Material 3](https://img.shields.io/badge/Material_3-6C5CE7?style=for-the-badge&logo=materialdesign&logoColor=white)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow?style=for-the-badge)](LICENSE)

[![Download APK](https://img.shields.io/badge/Download-Android_APK-3DDC84?style=for-the-badge&logo=android&logoColor=white)](https://github.com/arbxd/iou_tracker/releases/latest)

[Features](#-features) •
[Screenshots](#-screenshots) •
[Download](#-download) •
[Tech stack](#-tech-stack) •
[Getting started](#-getting-started) •
[Project structure](#-project-structure)

</div>

---

## ✨ Features

| | Feature | What it does |
|:-:|---|---|
| 💰 | **Debt tracking** | Record money you lent or borrowed, with a note, an optional date & time, and an optional due date |
| 🍕 | **Expense splitting** | Split a bill between friends equally or with custom amounts, accurate to the paisa |
| 📊 | **Dashboard** | Your net balance, who owes you and who you owe, overdue loans, and one-tap Add debt, Split, Repayment and Person |
| 👥 | **People** | Every contact gets an auto-calculated balance and a balance-history chart; search and filter by who owes whom |
| ✅ | **Repayments** | Record a payment against a person's running balance, or settle up in full |
| ↩️ | **Undo** | Deleted a transaction or a person by mistake? Tap Undo straight after |
| 🔔 | **Payment reminders** | Write a friendly reminder with the amount and anything overdue, edit it, then copy it into WhatsApp, SMS or email. The app never sends anything itself |
| ⏰ | **Due-date reminders (Android)** | Optional: a notification at 9 am on the day money you lent is due. Off until you turn it on in Settings |
| 📄 | **CSV statements** | Save every transaction, or one person's, as a spreadsheet with running balances |
| ✏️ | **Transaction history** | Search every transaction by name, note or amount, and filter by type, person or date range. Tap one for details, or hold it to edit or delete |
| 📱 | **No account needed** | The app opens straight to your ledger, saved on your device |
| ☁️ | **Google Drive backup (Android & web)** | One tap in Settings signs in and backs up automatically to your own private Drive app folder. On a new device, restore from the empty Dashboard |
| 📤 | **Backup files** | No Google needed: export everything to a `.txt` file, optionally protected with a password (AES-256), and import it on any device. Also imports *Who Owes Me* backups; unprotected files use the same structure |
| 🔒 | **Privacy on Android** | The ledger is encrypted on the phone with a key kept in Android's Keystore. Optional app lock (fingerprint, face or phone screen lock), and an option to hide the app in recent apps |
| 🌗 | **Light & dark mode** | Follows your phone, or pick Light or Dark in Settings |

## 📸 Screenshots

<table>
  <tr>
    <th>Dashboard</th>
    <th>People</th>
    <th>Person details</th>
    <th>Split a bill</th>
  </tr>
  <tr>
    <td><img src="docs/screenshots/dashboard-light.png" width="200" alt="Dashboard showing net balance and recent activity"></td>
    <td><img src="docs/screenshots/people-light.png" width="200" alt="People list with each person's balance"></td>
    <td><img src="docs/screenshots/person-light.png" width="200" alt="Person details with balance history chart"></td>
    <td><img src="docs/screenshots/split-light.png" width="200" alt="Splitting a bill equally between three people"></td>
  </tr>
  <tr>
    <th>Dark mode</th>
    <th>Person details</th>
    <th>Add a debt</th>
    <th>Split a bill</th>
  </tr>
  <tr>
    <td><img src="docs/screenshots/dashboard-dark.png" width="200" alt="Dashboard in dark mode"></td>
    <td><img src="docs/screenshots/person-dark.png" width="200" alt="Person details in dark mode"></td>
    <td><img src="docs/screenshots/add-debt-dark.png" width="200" alt="Add debt form in dark mode"></td>
    <td><img src="docs/screenshots/split-dark.png" width="200" alt="Split expense in dark mode"></td>
  </tr>
</table>

<sub>All names and amounts are demo data.</sub>

## 🎨 Design

Clean Material 3 with the [Inter](https://fonts.google.com/specimen/Inter) typeface and a small, meaningful palette:

| Colour | Hex | Used for |
|:-:|:-:|---|
| ![](https://img.shields.io/badge/-%20%20%20%20%20-5845D6?style=flat-square) | `#5845D6` | Primary / accents |
| ![](https://img.shields.io/badge/-%20%20%20%20%20-007A60?style=flat-square) | `#007A60` | Money owed **to you** |
| ![](https://img.shields.io/badge/-%20%20%20%20%20-C93645?style=flat-square) | `#C93645` | Money **you owe** |

These are the light-theme colours; dark mode uses lighter versions. Every text colour meets WCAG AA contrast, and amounts always carry a sign or a word as well, so colour is never the only cue. Layouts adapt from small phones to desktop (a side rail from 720 px wide) and to large system text.

## 📲 Download

Grab the latest Android build from the **[Releases page](https://github.com/arbxd/iou_tracker/releases/latest)**:

| File | Size | For |
|---|:-:|---|
| `iou_tracker-vX.Y.Z-arm64-v8a.apk` | ~19 MiB | **Most phones**: pick this one |
| `iou_tracker-vX.Y.Z-armeabi-v7a.apk` | ~17 MiB | Older 32-bit phones |
| `iou_tracker-vX.Y.Z.apk` | ~54 MiB | Universal (ARM and x86-64) |

Open the APK on your phone, allow **Install unknown apps** when Android asks, then open it. If you're updating, choose the same APK variant you installed previously.

Everyone can use the app on their device without an account. Google Drive backup is optional.

## 🛠 Tech stack

| Layer | Choice |
|---|---|
| **Frontend** | Flutter (Dart) |
| **Storage** | Local Sembast database, encrypted on Android with a Keystore-held key (IndexedDB on web); optional backups in Google Drive `appDataFolder` |
| **State** | A shared `LedgerController` notifies the dashboard, list and editor screens of changes |
| **Navigation** | Plain `Navigator` push/pop |
| **Charts & fonts** | Custom balance chart · bundled Inter variable font (SIL Open Font License) |

## 🚀 Getting started

### 1️⃣ Prerequisites

- [Flutter SDK](https://docs.flutter.dev/get-started/install) (tested with Flutter 3.50.2)

### 2️⃣ Configure Google Drive backup (optional)

Without a Google client ID the app still builds and runs; it just offers on-device storage only.

**Google (Android and web):** In one Google Cloud project, enable the **Google Drive API**, configure the OAuth consent screen for `https://www.googleapis.com/auth/drive.appdata`, and create a **Web application** OAuth client. Add the exact web origins you serve (for development, `http://localhost:5173`). Also create an **Android** OAuth client in that project for `com.example.iou_tracker` and the SHA-1 of the certificate that signs the APK; register each debug/release signer you use. Add test users while the OAuth app is in testing. Both platforms use the **web client ID** in the build commands below.

The ledger is always saved on the device first. **Settings → Back up to Google Drive** signs in and grants Drive access in one flow, then backs up after every edit. On the web, Google's access token lasts about an hour and is not kept across reloads, so the app asks for one tap to resume backups. **Find backups → Restore** opens an existing copy. Concurrent edits on different devices are detected before making a new current backup; the previous versions remain restorable. This is backup/restore, not live device-to-device sync. Disconnecting Google keeps the data on the device.

### 3️⃣ Run it

For local builds, put the public **web client ID** in `oauth.local.json` at the project root (gitignored). Flutter does not need the client secret.

```json
{"GOOGLE_WEB_CLIENT_ID": "YOUR_ID.apps.googleusercontent.com"}
```

```bash
flutter pub get
flutter run -d chrome --web-port 5173 --dart-define-from-file=oauth.local.json
flutter build apk --release --dart-define-from-file=oauth.local.json
```

Use the same file with `flutter build web --release`. In CI you can pass `--dart-define=GOOGLE_WEB_CLIENT_ID=...` instead. For a device-only build, omit the define.

> [!TIP]
> Building for Windows desktop needs **Developer Mode** turned on
> (`start ms-settings:developers`), because Flutter plugins use symlinks.

### Android release signing

Debug builds use the standard development key. A release requires an explicitly configured signer. Copy `android/key.properties.example` to the ignored `android/key.properties` and supply your keystore path, alias and passwords. Use an absolute path with forward slashes on Windows. CI can supply `IOU_STORE_FILE`, `IOU_STORE_PASSWORD`, `IOU_KEY_ALIAS` and `IOU_KEY_PASSWORD`. Keep the keystore outside the repository and back it up securely.

Existing sideloaded APKs through 1.0.7 used the original development certificate. Compare the installed or published APK with `apksigner verify --print-certs old.apk` before choosing the release signer. Keeping the package ID and signing certificate permits an in-place update with a higher version code. A different key generally requires reinstalling, which erases the device ledger. Export a backup, verify a restore on a separate installation and retain the backup before uninstalling. Register the actual signer’s SHA-1 for the existing Android OAuth client package in the same Google Cloud project as the web client.

Only for a deliberately new signing identity, generate a key outside the repository with the following command and enter passwords at the prompts.

```sh
keytool -genkeypair -v -keystore release-keystore.jks -alias iou-release -keyalg RSA -keysize 3072 -validity 10000
```

[Android app signing and upgrades](https://developer.android.com/studio/publish/app-signing)

### 📦 Preparing a release

1. Make sure CI is green on `master`.
2. Raise `version` in `pubspec.yaml` (the build number must go up) and `appVersion` in `lib/config/app_info.dart`, and move the "Unreleased" notes in [CHANGELOG.md](CHANGELOG.md) under the new version.
3. Build with the release signer and the OAuth defines: `flutter build apk --release --split-per-abi --dart-define-from-file=oauth.local.json` (and a universal APK without `--split-per-abi`). Without the defines, Google backup is missing from Settings.
4. Check the signer with `apksigner verify --print-certs` against the previous release, install over the previous version on a test phone, and confirm the ledger is still there.
5. Tag `vX.Y.Z`, create the GitHub release with the APKs, and check the uploaded files' SHA-256 against the local ones.

### 🧪 Tests

```bash
flutter test
dart test --platform chrome test/ledger_web_test.dart  # IndexedDB persistence
```

```bash
dart format --output=none --set-exit-if-changed lib test tool benchmark
flutter analyze
flutter test benchmark/ledger_benchmark_test.dart --reporter expanded  # timings, see benchmark/README.md
```

GitHub Actions ([`.github/workflows/ci.yml`](.github/workflows/ci.yml)) runs the formatting check, analysis, all tests, the Chrome storage test, a web release build and an Android debug build on every push and pull request. It needs no secrets or repository settings: builds run without Google sign-in, the APK is signed with Flutter's debug key, and nothing is published. Release builds stay manual (see above).

## 📁 Project structure

<details>
<summary><b>Click to expand</b></summary>

```text
lib/
├── main.dart · app.dart
├── config/
│   ├── theme.dart                    # Colours, spacing and light/dark themes
│   └── app_info.dart                 # Version and links shown in Settings
├── models/
│   ├── person.dart                   # A contact
│   ├── ledger.dart                   # Transactions, balances and history (cached)
│   └── expense_split.dart            # Split maths, done in paise
├── utils/
│   └── money_format.dart             # Parsing, checking and formatting amounts
├── services/
│   ├── accounts.dart                 # The device ledger and optional Google account
│   ├── ledger_controller.dart        # Shared ledger: edits, undo, backups
│   ├── ledger_store.dart · local_ledger_store.dart   # On-device storage (Sembast / IndexedDB)
│   ├── local_db_io.dart · local_db_web.dart          # Opens the database for each platform
│   ├── ledger_encryption.dart · encrypted_database.dart   # Encrypted ledger on Android and the safe move to it
│   ├── ledger_file.dart              # Backup files (Who Owes Me structure)
│   ├── backup_crypto.dart            # Optional password protection for backup files
│   ├── drive_backup.dart             # Private, versioned Google Drive backups
│   ├── statement.dart                # CSV statements and reminder messages
│   ├── due_reminders.dart            # Optional due-date notifications
│   ├── app_lock.dart · privacy_controller.dart   # App lock and "Hide in recent apps"
│   └── theme_controller.dart         # Light, dark or system theme
├── widgets/
│   ├── ui_kit.dart                   # Page layout, rows, empty states, undo snack bar
│   ├── app_lock_gate.dart            # Lock screen shown over the app
│   ├── balance_card.dart · balance_chart.dart · debt_tile.dart
│   └── person_avatar.dart · person_picker.dart
└── screens/
    ├── dashboard/   home_shell.dart · dashboard_screen.dart
    ├── people/      people_list_screen.dart · person_detail_screen.dart · add_person_sheet.dart · statement_actions.dart
    ├── debts/       add_debt_screen.dart · debt_detail_screen.dart · split_expense_screen.dart
    ├── history/     transaction_history_screen.dart
    └── settings/    settings_screen.dart · backup_actions.dart · import_preview_dialog.dart · drive_settings_screen.dart

test/                                 # Unit, widget and storage tests
benchmark/                            # Performance benchmark and results
tool/                                 # Demo build and screenshot scripts
```

</details>

## 💱 Currency

The app uses **Indian Rupees (₹)** by default.

<details>
<summary>Want a different currency?</summary>

Amounts are shown by `formatMoney` in `lib/utils/money_format.dart` (Indian digit grouping, e.g. ₹1,23,456). Change its default `symbol` and grouping there, and the `₹` prefix on the amount fields in `lib/screens/debts/add_debt_screen.dart` and `lib/screens/debts/split_expense_screen.dart`.

</details>

## 📄 License

Released under the [MIT License](LICENSE).

<div align="center">
<br>
<sub>Made with 💜 and Flutter</sub>
</div>
