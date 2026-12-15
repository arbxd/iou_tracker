<div align="center">
  <img src="docs/icon.png" width="88" alt="IOU Tracker app icon">

# IOU Tracker

**Track shared expenses, debts, and repayments.**

See who owes what at a glance. Your ledger lives on your device, with optional private Google Drive backups.

[![Download for Android](https://img.shields.io/badge/Download_for_Android-5845D6?style=for-the-badge&logo=android&logoColor=white)](https://github.com/arbxd/iou_tracker/releases/latest)

[Project site](https://arbxd.github.io/iou_tracker/) · [Changelog](CHANGELOG.md) · [Privacy policy](https://arbxd.github.io/iou_tracker/privacy.html) · [MIT License](LICENSE)

</div>

## Screenshots

<div align="center">
  <img src="docs/screenshots/dashboard-light.png" width="29%" alt="Light dashboard with net balance and recent activity">
  <img src="docs/screenshots/person-dark.png" width="29%" alt="Dark person details with balance history and repayments">
  <img src="docs/screenshots/split-light.png" width="29%" alt="Light expense split form with each person's share">
  <br>
  <sub>Dashboard · Balance history · Split a bill</sub>
</div>

<details>
<summary>More screenshots</summary>

<div align="center">
  <img src="docs/screenshots/people-light.png" width="29%" alt="People list showing each person's balance">
  <img src="docs/screenshots/dashboard-dark.png" width="29%" alt="Dashboard in dark mode">
  <img src="docs/screenshots/add-debt-dark.png" width="29%" alt="Add debt form in dark mode">
</div>

</details>

## Features

- **Track debts and repayments.** Record money lent or borrowed, set due dates, see overdue balances, and settle up with each person.
- **Split expenses to the paisa.** Divide a bill equally or assign custom shares. Amounts use Indian rupee formatting, such as ₹1,25,000.50.
- **Find and correct transactions.** Search by name, note, or amount, then filter by type, person, or date. Undo a transaction or contact deletion and export CSV statements.
- **Keep your ledger on your device.** Start offline without an account. Export a backup file with optional password protection, import a *Who Owes Me* file, or enable versioned Google Drive backups on Android and web.
- **Keep it private.** The local ledger is encrypted on every supported platform: with a key in the system's secret store on Android and desktop, and with a passphrase you choose on the web, which also locks the app after five idle minutes.
- **Use Android privacy and reminder controls.** Optional app lock, recents privacy, and due-date notifications are available in Settings. You can also edit and copy a payment reminder to send yourself.

## Download

Grab the latest Android build from the **[Releases page](https://github.com/arbxd/iou_tracker/releases/latest)**:

| File | Size | For |
|---|:-:|---|
| `iou_tracker-vX.Y.Z-arm64-v8a.apk` | ~19 MiB | **Most phones**: pick this one |
| `iou_tracker-vX.Y.Z-armeabi-v7a.apk` | ~17 MiB | Older 32-bit phones |
| `iou_tracker-vX.Y.Z.apk` | ~54 MiB | Universal (ARM and x86-64) |

Open the APK on your phone, allow **Install unknown apps** when Android asks, then open it. If you're updating, choose the same APK variant you installed previously.

> [!IMPORTANT]
> Upgrading from v1.0.7 or earlier? Export and verify a backup before uninstalling the old app. Install the new APK, then restore your ledger. The signing key changed in v1.0.8.

## Built with Flutter

| Layer | Choice |
|---|---|
| **Frontend** | Flutter (Dart) |
| **Storage** | Local Sembast database, encrypted with a key held in Keystore (Android), Keychain, libsecret or Credential Manager (desktop), or derived from a passphrase (IndexedDB on web); optional backups in Google Drive `appDataFolder` |
| **State** | A shared `LedgerController` notifies the dashboard, list and editor screens of changes |
| **Navigation** | Plain `Navigator` push/pop |
| **Charts & fonts** | Custom balance chart · bundled Inter variable font (SIL Open Font License) |

## Getting started

### Prerequisites

- [Flutter SDK](https://docs.flutter.dev/get-started/install) (tested with Flutter 3.50.2)

### Configure Google Drive backup (optional)

Without a Google client ID the app still builds and runs; it just offers on-device storage only.

**Google (Android and web):** In one Google Cloud project, enable the **Google Drive API**, configure the OAuth consent screen for `https://www.googleapis.com/auth/drive.appdata`, and create a **Web application** OAuth client. Add the exact web origins you serve (for development, `http://localhost:5173`). Also create an **Android** OAuth client in that project for `com.example.iou_tracker` and the SHA-1 of the certificate that signs the APK; register each debug/release signer you use. Add test users while the OAuth app is in testing. Both platforms use the **web client ID** in the build commands below.

The ledger is always saved on the device first. **Settings → Back up to Google Drive** signs in and grants Drive access in one flow, then backs up after every edit. On the web, Google's access token lasts about an hour and is not kept across reloads, so the app asks for one tap to resume backups. **Find backups → Restore** opens an existing copy. Concurrent edits on different devices are detected before making a new current backup; the previous versions remain restorable. This is backup/restore, not live device-to-device sync. Disconnecting Google keeps the data on the device.

### Run it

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
> Building for Linux desktop needs `libsecret-1-dev`.
>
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

### Preparing a release

1. Make sure CI is green on `master`.
2. Raise `version` in `pubspec.yaml` (the build number must go up) and `appVersion` in `lib/config/app_info.dart`, and move the "Unreleased" notes in [CHANGELOG.md](CHANGELOG.md) under the new version.
3. Build with the release signer and the OAuth defines: `flutter build apk --release --split-per-abi --dart-define-from-file=oauth.local.json` (and a universal APK without `--split-per-abi`). Without the defines, Google backup is missing from Settings.
4. Check the signer with `apksigner verify --print-certs` against the previous release, install over the previous version on a test phone, and confirm the ledger is still there.
5. Tag `vX.Y.Z`, create the GitHub release with the APKs, and check the uploaded files' SHA-256 against the local ones.

### Tests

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

## Project structure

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
│   ├── ledger_encryption.dart · encrypted_database.dart   # Encrypted ledger on Android and desktop, and the safe move to it
│   ├── ledger_codec.dart · ledger_vault.dart   # Record encryption and the web passphrase
│   ├── secure_storage.dart · device_owner.dart · google_account_store.dart   # What is kept in the secret store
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

## Currency

The app uses **Indian Rupees (₹)** by default.

<details>
<summary>Want a different currency?</summary>

Amounts are shown by `formatMoney` in `lib/utils/money_format.dart` (Indian digit grouping, e.g. ₹1,23,456). Change its default `symbol` and grouping there, and the `₹` prefix on the amount fields in `lib/screens/debts/add_debt_screen.dart` and `lib/screens/debts/split_expense_screen.dart`.

</details>

## License

Released under the [MIT License](LICENSE).
