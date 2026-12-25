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

Expense and savings budgets repeat by day, week, month, or year from their
configured start date. Budgets can include or exclude categories, summarize
matching transactions on the dashboard, and open a list of the transactions
counted in a budget. Transactions can also be linked to a goal or manually
assigned to a budget, and may include an optional note.

Enable **Mask amounts** in Settings to replace financial amounts with their
percentage share in transaction, budget, goal, analysis, loan, scheduled
payment, and UPI-log views. Amount fields are obscured while masking is on.

## UPI Scan & Pay (Android feasibility test)

Scan & Pay accepts `upi://pay` QR codes, displays the vendor details and raw
QR data, and pre-fills the transaction form. Add an amount if the QR has none
and choose a category; Talli remembers the category for the vendor's UPI ID.
When the QR has no `am` parameter, the entered amount is added to the payment
URI and prefilled in the selected UPI app. If the QR already has an amount, its
original URI and amount are retained.

When **Pay with UPI** is tapped, Talli stores a pending attempt locally before
opening Android's UPI app chooser. The app never reads SMS or notifications,
does not use an account aggregator, and never handles a UPI PIN. A response
explicitly reporting `Status=SUCCESS` is added to transaction totals; an
explicit failure is not. Empty, unclear, submitted, or cancelled results stay
pending and ask whether the payment went through. Unresolved attempts are
prompted again the next time Talli opens. A UPI app's response is not a bank
statement or independent proof of settlement.

Review attempts and export their CSV from **Settings → Payments → UPI test
log**. The log includes QR and response data, status source, whether the amount
was appended, and tester-entered app/note. UPI attempt logs and vendor-category
memory stay in the on-device SQLite database; they are not part of account
backup or Google Drive sync.

Test on a physical Android phone with real vendor QR codes and multiple UPI
apps. Some UPI apps may reject payments launched by another app, and a build
or parser test cannot establish that a real payment will be accepted. Manual
transaction entry continues to work independently.

## Run

Install the Flutter stable SDK and Android Studio with an Android SDK, then run:

```sh
flutter pub get
flutter run
```

Transactions, custom categories, loans, and attachment copies stay on the
device by default. Account backup can create JSON or CSV files through
Android's save picker. The CSV account backup includes categories, transactions, loans, scheduled
payments, pending drafts, financial goals, and budgets;
importing it merges records by ID and retains local-only records. Attachment
files are omitted from CSV backups, while local attachments remain intact when
matching records are merged. Transaction CSV imports remain available
separately.

Google Drive backup is optional and can be enabled from Settings by signing in
with Google. Talli stores one CSV snapshot in the account's private Drive
`appDataFolder`, which is hidden from the normal Drive file list and accessible
only to Talli. Signing in on another device automatically merges the cloud
snapshot with local records by ID; matching records use the cloud version and
local-only records remain. Attachment files are not uploaded. Manual sync is
available in Settings, and Android schedules a network-constrained daily
backup; Android may defer that work based on battery and background limits.
Settings shows the last successful sync time.

To configure Google sign-in, enable the Google Drive API in a Google Cloud
project, configure its OAuth consent screen, and create an Android OAuth client
for package `app.pocketledger.finance_tracker` using the app signing
certificate's SHA-1 fingerprint. Also create a Web application OAuth client
and pass its client ID as `GOOGLE_SERVER_CLIENT_ID` at build time:

```sh
flutter run --dart-define=GOOGLE_SERVER_CLIENT_ID=WEB_CLIENT_ID.apps.googleusercontent.com
flutter build apk --release --dart-define=GOOGLE_SERVER_CLIENT_ID=WEB_CLIENT_ID.apps.googleusercontent.com
```

Replace `WEB_CLIENT_ID.apps.googleusercontent.com` with the Web application
client ID. Google credentials are managed by the Google Sign-In SDK and are
not included in Talli's finance backup.

Transaction CSV files should include `Date`, `Type`, `Amount`, `Category`, and
`Subcategory` columns. `Description`, `Transaction notes`, and `Time` are
optional. Dates may be ISO (`YYYY-MM-DD`) or day-first (`DD/MM/YYYY`); quoted
fields and commas in descriptions are supported. Category CSV import accepts
exactly two columns: `Category` and `Subcategory`.

## Test

```sh
flutter test
```
