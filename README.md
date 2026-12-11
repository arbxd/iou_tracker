<div align="center">

# 💸 IOU Tracker

**Keep track of who owes who - without the awkward conversations.**

A clean, modern app for tracking debts and splitting expenses with friends,<br>
built with Flutter, with private Google Drive backups or Supabase email accounts.

![Flutter](https://img.shields.io/badge/Flutter-02569B?style=for-the-badge&logo=flutter&logoColor=white)
![Dart](https://img.shields.io/badge/Dart-0175C2?style=for-the-badge&logo=dart&logoColor=white)
![Supabase](https://img.shields.io/badge/Supabase-3ECF8E?style=for-the-badge&logo=supabase&logoColor=white)
![Material 3](https://img.shields.io/badge/Material_3-6C5CE7?style=for-the-badge&logo=materialdesign&logoColor=white)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow?style=for-the-badge)](LICENSE)

[![Download APK](https://img.shields.io/badge/Download-Android_APK-3DDC84?style=for-the-badge&logo=android&logoColor=white)](https://github.com/arbxd/iou_tracker/releases/latest)

[Features](#-features) •
[Screenshots](#-screenshots) •
[Download](#-download) •
[Tech stack](#-tech-stack) •
[Getting started](#-getting-started) •
[Project structure](#-project-structure) •
[Database](#-database)

</div>

---

## ✨ Features

| | Feature | What it does |
|:-:|---|---|
| 💰 | **Debt tracking** | Record money you lent or borrowed, with a note, an optional date & time, and an optional due date |
| 🍕 | **Expense splitting** | Split a bill between friends equally or with custom amounts, accurate to the paisa |
| 📊 | **Dashboard** | Your net balance, who owes you, and who you owe, at a glance |
| 👥 | **People** | Every contact gets an auto-calculated balance and a balance-history chart |
| ✅ | **Repayments** | Record a payment against a person's running balance, or settle up in full |
| ✏️ | **Transaction history** | Hold a transaction in Recent Activity or a person's history to edit or delete it; tapping opens details |
| ☁️ | **Google accounts (Android & web)** | Save on-device and back up to your own private Google Drive app folder. Restore on another device in Settings |
| 🔐 | **Email accounts** | Keep using the Supabase-backed ledger, or preview and copy it into a Google account in Settings |
| 🌗 | **Light & dark mode** | Follows your phone, or pick Light or Dark in Settings |
| 📥 | **Import** | Bring your people and debts over from a *Who Owes Me* backup file |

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
| ![](https://img.shields.io/badge/-%20%20%20%20%20-6C5CE7?style=flat-square) | `#6C5CE7` | Primary / accents |
| ![](https://img.shields.io/badge/-%20%20%20%20%20-00B894?style=flat-square) | `#00B894` | Money owed **to you** |
| ![](https://img.shields.io/badge/-%20%20%20%20%20-FF6B6B?style=flat-square) | `#FF6B6B` | Money **you owe** |

## 📲 Download

Grab the latest Android build from the **[Releases page](https://github.com/arbxd/iou_tracker/releases/latest)**:

| File | Size | For |
|---|:-:|---|
| `iou_tracker-vX.Y.Z-arm64-v8a.apk` | ~19 MiB | **Most phones**: pick this one |
| `iou_tracker-vX.Y.Z-armeabi-v7a.apk` | ~17 MiB | Older 32-bit phones |
| `iou_tracker-vX.Y.Z.apk` | ~54 MiB | Universal (ARM and x86-64) |

Open the APK on your phone, allow **Install unknown apps** when Android asks, then sign in. If you're updating, choose the same APK variant you installed previously.

**v1.0.2 account availability:** Google OAuth is in testing; Drive backup requires a registered test account. If you use email sign-in, wait until your Supabase project administrator has applied the [person-ledger migration](supabase/migrations/002_person_ledger.sql) before updating.

## 🛠 Tech stack

| Layer | Choice |
|---|---|
| **Frontend** | Flutter (Dart) |
| **Storage** | Google: local Sembast database (IndexedDB on web) and Drive `appDataFolder`; email: Supabase Auth and PostgreSQL with RLS |
| **State** | A shared `LedgerController` notifies the dashboard, list and editor screens of account changes |
| **Navigation** | Plain `Navigator` push/pop |
| **Charts & fonts** | Custom balance chart · Inter via `google_fonts` |

## 🚀 Getting started

### 1️⃣ Prerequisites

- [Flutter SDK](https://docs.flutter.dev/get-started/install) (tested with Flutter 3.50.2)

### 2️⃣ Configure sign-in

**Google (Android and web):** In one Google Cloud project, enable the **Google Drive API**, configure the OAuth consent screen for `https://www.googleapis.com/auth/drive.appdata`, and create a **Web application** OAuth client. Add the exact web origins you serve (for development, `http://localhost:5173`). Also create an **Android** OAuth client in that project for `com.example.iou_tracker` and the SHA-1 of the certificate that signs the APK; register each debug/release signer you use. Add test users while the OAuth app is in testing. Both platforms use the **web client ID** in the build commands below.

Google sign-in does not create a Supabase user. Allow Drive access from **Settings → Google Drive**. Edits save locally first; while authorized, the app backs them up after editing. **Find backups → Restore** opens an existing copy. Concurrent edits on different devices are detected before making a new current backup; the previous versions remain restorable. This is backup/restore, not live device-to-device sync.

**Supabase (optional, for email accounts):**

1. Open your existing project at [supabase.com](https://supabase.com), or create one for email sign-in.
2. Open **SQL Editor** in the sidebar.
3. Paste in [`supabase/migrations/001_initial.sql`](supabase/migrations/001_initial.sql) and run it.
   On an existing v1 project, skip this initial migration.
4. Run [`supabase/migrations/002_person_ledger.sql`](supabase/migrations/002_person_ledger.sql). Email accounts keep their existing sign-in. The first edit from the new app switches that account to the new ledger; older app versions can no longer write to it. The original rows are kept.

To move an email ledger to Google, sign in with Google and open **Settings → Copy existing email account**. Sign in to the source account, review the balances, and confirm the one-time copy. This also works when the source is an unmodified v1 project.

### 3️⃣ Add your credentials

Copy the example config. For a Google-only build leave the placeholders as-is; no Supabase project is needed. For email accounts fill in the **Project URL** and **anon / public** key from **Settings → API**:

```bash
cp lib/config/supabase_config.example.dart lib/config/supabase_config.dart
```

```dart
class SupabaseConfig {
  static const String url = 'https://YOUR_PROJECT_ID.supabase.co';
  static const String anonKey = 'YOUR_ANON_KEY';
}
```

> [!NOTE]
> `supabase_config.dart` is git-ignored, so your keys never get committed.

### 4️⃣ Run it

For local builds, put the public **web client ID** in `oauth.local.json` at the project root (gitignored). Flutter does not need the client secret.

```json
{"GOOGLE_WEB_CLIENT_ID": "YOUR_ID.apps.googleusercontent.com"}
```

```bash
flutter pub get
flutter run -d chrome --web-port 5173 --dart-define-from-file=oauth.local.json
flutter build apk --release --dart-define-from-file=oauth.local.json
```

Use the same file with `flutter build web --release`. In CI you can pass `--dart-define=GOOGLE_WEB_CLIENT_ID=...` instead. For an email-only build, omit the define.

> [!TIP]
> Building for Windows desktop needs **Developer Mode** turned on
> (`start ms-settings:developers`), because Flutter plugins use symlinks.

### 🧪 Tests

```bash
flutter test
dart test --platform chrome test/ledger_web_test.dart  # IndexedDB persistence and account isolation
```

## 📁 Project structure

<details>
<summary><b>Click to expand</b></summary>

```text
lib/
├── main.dart
├── app.dart
├── config/
│   ├── theme.dart                    # Colours, text styles, light/dark themes
│   ├── supabase_config.dart          # Your credentials (git-ignored)
│   └── supabase_config.example.dart  # Template for the above
├── models/
│   ├── person.dart                   # A contact
│   ├── ledger.dart                   # Loans, borrowings, split shares and person-level repayments
│   ├── debt.dart                     # Original v1 debt rows
│   ├── payment.dart                  # Original v1 payment rows
│   └── expense_split.dart            # Split maths, done in paise
├── services/
│   ├── ledger_controller.dart        # Shared account ledger, edits and balances
│   ├── drive_backup.dart             # Private, versioned Google Drive backups
│   └── supabase_service.dart         # Email account storage and verified copy
├── widgets/
│   ├── person_avatar.dart
│   ├── balance_card.dart
│   └── debt_tile.dart
└── screens/
    ├── auth/        login_screen.dart
    ├── dashboard/   home_shell.dart · dashboard_screen.dart
    ├── people/      people_list_screen.dart · person_detail_screen.dart
    ├── debts/       add_debt_screen.dart · debt_detail_screen.dart · split_expense_screen.dart
    └── settings/    settings_screen.dart

supabase/migrations/                  # Initial v1 schema and person-ledger upgrade
test/                                 # Unit tests
```

</details>

## 🗄 Database

| Table | Holds |
|---|---|
| `people` | Original v1 contacts: name, phone, avatar colour |
| `debts` | Original v1 debts: amount, type, status, due date, split group |
| `payments` | Original v1 repayments recorded against debts |
| `account_ledgers` | Versioned per-person ledger for upgraded email accounts; compare-and-swap writes prevent lost edits |

🔒 Every table uses **Row Level Security**, so each user can only ever see their own data.

## 💱 Currency

The app uses **Indian Rupees (₹)** by default.

<details>
<summary>Want a different currency?</summary>

Update the symbol in:

- `lib/screens/debts/add_debt_screen.dart`: amount field prefix
- `lib/screens/debts/split_expense_screen.dart` and `lib/models/expense_split.dart`: split amounts
- `lib/widgets/balance_card.dart`: balance display
- `lib/widgets/debt_tile.dart`: list amounts
- `lib/screens/debts/debt_detail_screen.dart`: detail amounts

</details>

## 📄 License

Released under the [MIT License](LICENSE).

<div align="center">
<br>
<sub>Made with 💜 and Flutter</sub>
</div>
