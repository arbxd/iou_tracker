# IOU Tracker

A modern debt tracking and expense splitting app built with Flutter and Supabase.

## Features

- **Debt Tracking** — Record money you've lent or borrowed with descriptions and due dates
- **Expense Splitting** — Split bills among multiple people with equal or custom amounts
- **Cloud Sync** — All data synced to the cloud via Supabase (access from any device)
- **Dashboard** — See your net balance, who owes you, and what you owe at a glance
- **People Management** — Manage contacts with auto-calculated net balances
- **Payment Recording** — Track partial and full payments against debts
- **Authentication** — Email/password sign-up and sign-in

## Screenshots

The app uses a clean Material 3 design with:
- Purple (#6C5CE7) primary color
- Green (#00B894) for money owed to you
- Red (#FF6B6B) for money you owe
- Light and dark theme support

## Tech Stack

- **Frontend**: Flutter (Dart)
- **Backend**: Supabase (PostgreSQL + Auth + Realtime)
- **State**: StatefulWidget with setState (simple, no external state management)
- **Routing**: Basic Navigator (push/pop)
- **Font**: Inter via Google Fonts

## Setup Instructions

### 1. Prerequisites

- Flutter SDK (3.x or later): https://docs.flutter.dev/get-started/install
- A Supabase account (free tier works): https://supabase.com

### 2. Create Supabase Project

1. Go to https://supabase.com and create a new project
2. Once created, go to **SQL Editor** in the sidebar
3. Copy the contents of `supabase/migrations/001_initial.sql` and run it — this creates all tables, indexes, RLS policies, and enables realtime

### 3. Configure the App

1. In your Supabase dashboard, go to **Settings → API**
2. Copy the **Project URL** and **anon/public** key
3. Open `lib/config/supabase_config.dart` and replace the placeholder values:

```dart
class SupabaseConfig {
  static const String url = 'https://YOUR_PROJECT.supabase.co';
  static const String anonKey = 'YOUR_ANON_KEY';
}
```

### 4. Install Dependencies & Run

```bash
cd iou_tracker
flutter pub get
flutter run
```

## Project Structure

```
lib/
├── config/
│   ├── theme.dart              # App theme (colors, text styles)
│   └── supabase_config.dart    # Supabase credentials
├── models/
│   ├── person.dart             # Person model
│   ├── debt.dart               # Debt model (lent/borrowed)
│   └── payment.dart            # Payment model
├── services/
│   └── supabase_service.dart   # All Supabase API calls
├── widgets/
│   ├── person_avatar.dart      # Reusable avatar widget
│   ├── balance_card.dart       # Dashboard balance summary
│   └── debt_tile.dart          # Debt list item
├── screens/
│   ├── auth/
│   │   └── login_screen.dart   # Sign in / Sign up
│   ├── dashboard/
│   │   ├── home_shell.dart     # Bottom navigation shell
│   │   └── dashboard_screen.dart
│   ├── people/
│   │   ├── people_list_screen.dart
│   │   └── person_detail_screen.dart
│   ├── debts/
│   │   ├── add_debt_screen.dart
│   │   ├── debt_detail_screen.dart
│   │   └── split_expense_screen.dart
│   └── settings/
│       └── settings_screen.dart
├── main.dart
└── app.dart

supabase/
└── migrations/
    └── 001_initial.sql         # Database schema
```

## Database Schema

- **people** — Contacts (name, phone, avatar color)
- **debts** — Individual debts (amount, type, status, due date, split group)
- **payments** — Payment records against debts

All tables use Row Level Security (RLS) so each user can only access their own data.

## Currency

The app defaults to INR (₹). To change, update the currency symbol in:
- `add_debt_screen.dart` (amount field prefix)
- `split_expense_screen.dart` (amount display)
- `balance_card.dart` (balance display)
- `debt_tile.dart` (amount display)
- `debt_detail_screen.dart` (amount display)

## License

MIT
