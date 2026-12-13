# Ledger benchmark

`ledger_benchmark_test.dart` times the ledger operations that grow with the
number of transactions. It is outside `test/`, so the normal test run skips it.

```sh
flutter test benchmark/ledger_benchmark_test.dart --reporter expanded
```

## Method

- Synthetic ledgers of 1,000, 10,000 and 50,000 transactions spread over 200
  people, from a fixed random seed: all four kinds, two thirds with notes,
  every tenth with a due date, every seventh in a split.
- Saved to and loaded from an on-disk Sembast database through
  `LocalLedgerStore`, as on Android and desktop. Saves go through
  `LedgerController.change`, so they include copying and validation.
- Each operation runs once to warm up and is then timed five times; the
  median is reported. These are Dart VM timings on a desktop PC; expect a
  mid-range phone to be about 3–5× slower.

## Results (2026-12-13, Windows desktop, Flutter 3.50.2)

Milliseconds, median of five runs. "Before" is commit `cfa28fa`. "After"
caches balances and sorted history per ledger version (`Ledger` notices
every change to its maps), and the search works out everything that depends
only on the query once per query instead of once per transaction.

| Operation | 1k before | 1k after | 10k before | 10k after | 50k before | 50k after |
|---|---:|---:|---:|---:|---:|---:|
| Load (read + parse) | 9.6 | 9.7 | 45.6 | 45.9 | 208 | 213 |
| Add one transaction (save) | 13.4 | 12.6 | 55.2 | 61.4 | 235 | 247 |
| Balances, all people | 0.09 | 0.01* | 0.48 | 0.01* | 2.6 | 0.01* |
| Sorted history, everyone | 0.39 | 0.01* | 2.8 | 0.01* | 20.6 | 0.01* |
| Dashboard data per rebuild | 0.56 | 0.07 | 5.1 | 0.38 | 26.1 | 0.77 |
| Search by text | 2.3 | 0.5 | 6.0 | 1.2 | 27.3 | 8.3 |
| Search by amount | 3.8 | 0.7 | 16.3 | 2.6 | 82.9 | 14.5 |
| Balance chart series, one person | 0.03 | 0.03 | 0.03 | 0.03 | 0.06 | 0.07 |
| Export backup file | 5.9 | 4.0 | 73.3 | 33.3 | 436 | 191 |
| Import: parse + preview | 14.5 | 15.5 | 79.2 | 79.3 | 388 | 390 |

\* Cached: the first call after a change costs about the "before" figure.

Database file after the seven timed saves: 0.2 MB, 1.6 MB and 8.2 MB.

## Encrypted storage (Android)

On Android the database is encrypted with a Sembast codec. Sembast calls the
codec synchronously, so the cipher has to run in Dart rather than on the
platform. A 1.6 MB record took about 230 ms to encrypt with the `cryptography`
package's Dart AES-256-GCM and about 75 ms with its ChaCha20-Poly1305, an
equally strong 256-bit authenticated cipher, so the database uses
ChaCha20-Poly1305. (Password-protected backup files keep AES-256-GCM.)

A separate run (timings vary by about 20% between runs on this machine),
ChaCha20-Poly1305, milliseconds:

| Operation | 1k plain | 1k encrypted | 10k plain | 10k encrypted | 50k plain | 50k encrypted |
|---|---:|---:|---:|---:|---:|---:|
| Open database (start-up) | 4.6 | 15.3 | 32.1 | 147 | 145 | 659 |
| Load (read + parse) | 13.3 | 9.6 | 73.9 | 58.4 | 338 | 308 |
| Add one transaction (save) | 15.3 | 19.4 | 81.9 | 195 | 338 | 826 |
| One-time move to encrypted | | 127 | | 542 | | 2,698 |

Once the database is open, reads come from memory, so loading costs the same
either way. The one-time move happens once, at the first launch after
updating, before the ledger appears. At 1,000 transactions encryption adds
about 5 ms to a save; at 10,000 a save takes about 0.2 s on desktop, which
is acceptable for a ledger that size. Moving to one record per transaction
(see below) would make saves independent of ledger size, encrypted or not.

## Conclusions

- Screens now read balances and history without recomputing them, so a
  rebuild costs well under a frame even at 50,000 transactions.
- Every save still writes the whole ledger as one record: about 13 ms at
  1,000 transactions and 60 ms at 10,000 on desktop. That is fine for
  realistic ledgers (the largest real one seen has under 200 transactions)
  but would be noticeable on a phone at 50,000. Moving to one record per
  transaction would fix it, at the cost of a storage migration; profiling
  does not justify that yet. Revisit if real ledgers approach 10,000.
- Loading, export and import are one-off actions behind a progress
  indicator and stay under half a second on desktop at 50,000.
- The balance chart draws a single path with `CustomPainter`, not a widget
  per transaction, and person lists are built lazily.
