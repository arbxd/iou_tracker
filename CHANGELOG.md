# Changelog

## Unreleased

### New
- Redesigned app: a clearer dashboard with quick actions and overdue loans,
  searchable People with filters, a full transaction history with search and
  filters, a balance chart per person, and new add debt, repayment, split and
  transaction screens.
- Amounts use Indian digit grouping (₹1,25,000).
- Undo after deleting a transaction or a person.
- Payment reminders: an editable message you copy and send yourself.
- CSV statements for everyone or one person.
- Layouts for tablets and desktop (side navigation from 720 px wide) and for
  large system text.

### Improved
- Screens no longer recompute balances and history on every rebuild, and
  search stays fast with tens of thousands of transactions
  (see `benchmark/README.md`).
- Colours meet WCAG AA contrast in light and dark themes.
- Privacy policy describes Android device backup and what the web version
  loads.

### Development
- GitHub Actions CI: formatting, analysis, tests, a browser storage test, and
  web and Android debug builds.
- All Dart code formatted with `dart format`.

## 1.0.7
- Google Drive backups on launch no longer show the account picker on
  phones with several Google accounts.
- Include yourself in a split.
- People are sorted by amount, largest first, settled people last.

## 1.0.6
- New app icon.

## 1.0.5
- Fixed People cards keeping the old colours after switching light/dark.

## 1.0.4
- Opens straight to your ledger, saved on the device; no account needed.
- One-tap Google Drive backup and restore.
- Export and import backup files, optionally password-protected
  (AES-256-GCM), including Who Owes Me backups.
