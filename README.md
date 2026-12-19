# stepstone

## Talli

A Flutter Android app for recording income and expenses, with custom
categories and emoji icons, attachments, transaction date/time, and interactive
category/subcategory doughnut charts.

Loans use a reducing-balance EMI estimate. The app prepares a draft for each
installment month when opened, backfills missed months, and waits for
confirmation before adding EMI drafts to the ledger.

## Run

Install the Flutter stable SDK and Android Studio with an Android SDK, then run:

```sh
flutter pub get
flutter run
```

Transactions, custom categories, loans, and attachment copies stay on the
device. Account backup can create JSON or CSV files through Android's save
picker. The CSV account backup includes categories, transactions, loans, and
pending drafts; importing it merges records by ID and retains local-only
records. Attachment files are omitted from CSV backups, while local
attachments remain intact when matching records are merged.
Transaction CSV imports remain available separately. Talli does not retain
Google credentials or perform automatic sync; move the backup file between
devices to import it there.

CSV files should include `Date`, `Type`, `Amount`, `Category`, and
`Subcategory` columns. `Description` and `Time` are optional. Dates may be
ISO (`YYYY-MM-DD`) or day-first (`DD/MM/YYYY`); quoted fields and commas in
descriptions are supported.

## Test

```sh
flutter test
```
