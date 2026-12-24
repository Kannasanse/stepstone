# stepstone

## Talli

A Flutter Android app for recording income and expenses, with custom
categories and emoji icons, attachments, transaction date/time, and interactive
category/subcategory doughnut charts.

Loans use a reducing-balance EMI estimate. The app prepares a draft for each
installment month when opened, backfills missed months, and waits for
confirmation before adding EMI drafts to the ledger. Loans can be named,
optionally described, and edited; changing loan terms refreshes pending drafts
while preserving already-confirmed EMI transactions. Drafts are reviewed from
the Transactions tab.

The dashboard can show overall, monthly, weekly, or today's totals. Available
months and Monday-to-Sunday weeks are drawn from transaction history, with the
current month and week always available. Its overview, upcoming payments,
recent activity, and chart widgets can be reordered with their drag handles;
the chosen layout is saved on the device. Category chart filters only show
categories with activity in the selected time range, and each category keeps
its own chart color.

Existing loans support multiple dated preclosures. Each preclosure previews
interest savings and either a shorter tenure at the current EMI or a lower EMI
through the existing end date. Loan summaries show the current principal
balance, preclosures, and a principal/interest breakdown for every installment.

Scheduled payments support one-time and daily, monthly, or yearly recurrence.
Upcoming payments appear on the dashboard, while due payments stay as drafts
until reviewed and confirmed as transactions. Transaction titles are required
when saving.

Spend analyser is an optional Google Gemini feature. Add and validate your own
API key in Settings; it is stored in Android secure storage and can be removed
there. Analysis requires an internet connection and is sent only after you tap
Analyze. The request contains monthly expense totals and anonymous groups for
built-in everyday categories, excluding income, loans, investments, custom
categories, descriptions, names, transaction IDs, exact dates, and attachments.
Anonymous category labels are restored on-device for the displayed insights.
Google's API terms and any associated usage charges apply.

The Spend analyser's **Ask more** chat can answer only from anonymized Talli
expense and income totals, loan summaries, and upcoming scheduled-payment
summaries. It excludes investments, custom categories, names, descriptions,
record IDs, exact dates, and attachments; questions outside that app data are
declined. Avoid including personal details in chat questions.

Financial goals can track a target, goal-specific options, a time horizon, and
manual savings contributions. Gemini can draft a savings plan from the goal
details; common identifiers are masked, and transaction and investment data
are not sent. Automated recurring goal contributions are not included.

## Run

Install the Flutter stable SDK and Android Studio with an Android SDK, then run:

```sh
flutter pub get
flutter run
```

Transactions, custom categories, loans, and attachment copies stay on the
device. Account backup can create JSON or CSV files through Android's save
picker. The CSV account backup includes categories, transactions, loans,
scheduled payments, and pending drafts; importing it merges records by ID and
retains local-only records. Financial goals and their contribution history are
included. Attachment files are omitted from CSV backups,
while local attachments remain intact when matching records are merged.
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
