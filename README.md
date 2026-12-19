# stepstone

## Talli

A Flutter Android app for recording income and expenses, with custom
categories and emoji icons, attachments, and transaction date/time.

## Run

Install the Flutter stable SDK and Android Studio with an Android SDK, then run:

```sh
flutter pub get
flutter run
```

Transactions, custom categories, and attachment copies stay on the device.
CSV imports are added to the local ledger. Account backup creates a JSON file
through Android's save picker; choose Google Drive as its destination to save
it there. Talli does not retain Google credentials or perform automatic sync.

CSV files should include `Date`, `Type`, `Amount`, `Category`, and
`Subcategory` columns. `Description` and `Time` are optional. Dates may be
ISO (`YYYY-MM-DD`) or day-first (`DD/MM/YYYY`); quoted fields and commas in
descriptions are supported.

## Test

```sh
flutter test
```
