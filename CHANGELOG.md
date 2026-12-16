# Changelog

## 1.1.0 (16 December 2026)

### Security
- Web: the ledger is now encrypted with a passphrase you choose. You are asked
  to set it on the next visit, and your existing ledger is moved across. The
  passphrase cannot be recovered, so keep a backup.
- Web: the app locks after five minutes without activity (Settings → Privacy)
  and has a strict Content-Security-Policy.
- macOS, Linux and Windows: the ledger is now encrypted, with the key in the
  system's secret store.
- The connected Google account is kept in secure storage, out of Android's
  device backups.
- Android: app lock asks again after 10 seconds away instead of 30.

### Fixed
- Failed Google Drive backups are retried automatically, less and less often.
- Two copies of the app starting together can no longer both move the ledger.
- Equal splits no longer give the leftover paise to the same people each time.
- Backup files whose dates have no time can be imported.
- Cleaning up old Drive backups is faster.
- New names can have up to 100 characters and new notes up to 500.

## 1.0.9 (13 December 2026)

### Fixed
- Due-date reminders and the overdue list now count each loan separately:
  repayments pay off the oldest loans first, a reminder shows what is still
  unpaid of that loan, and a loan that has been paid off is no longer
  reminded about or shown as overdue.
- CSV statement file names keep names written in any script (आशा stays
  आशा).

### Privacy
- Android 13 and later: while app lock is on, the app's preview in the app
  switcher is left blank.
- The privacy policy says that Google Drive backups are not encrypted by the
  app itself, and how to make a password-protected copy instead.

## 1.0.8 (13 December 2026)

### New
- Redesigned app: a clearer dashboard with quick actions and overdue loans,
  searchable People with filters, a full transaction history with search and
  filters, a balance chart per person, and new add debt, repayment, split and
  transaction screens.
- Amounts use Indian digit grouping (₹1,25,000).
- Undo after deleting a transaction or a person.
- Payment reminders: an editable message you copy and send yourself.
- CSV statements for everyone or one person.
- Android: optional app lock using your fingerprint, face or phone screen
  lock. It can't lock you out: it is turned on only after one successful
  check and turns itself off if the phone no longer has a screen lock.
- Android: optional due-date reminders, a notification at 9 am on the day
  money you lent is due. Permission is asked for only when you turn it on.
- Android: optional "Hide in recent apps".
- Layouts for tablets and desktop (side navigation from 720 px wide) and for
  large system text.

### Fixed
- Quick-action labels no longer break mid-word with large system text.
- The Google Drive screen explains that backups are automatic, and asks
  for a tap only when Google needs access confirmed again.

### Privacy
- Android: the ledger is now encrypted on the phone (ChaCha20-Poly1305, key
  in the Android Keystore). Existing data moves across automatically on first
  launch; if that fails, nothing is lost and it is tried again next launch.
- Because the key cannot leave the phone, the ledger is no longer included
  in Android's own device backup. Use Google Drive backup or a backup file to
  move to a new phone.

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
