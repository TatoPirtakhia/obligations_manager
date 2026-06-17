# Obligations Manager

Offline-first Flutter application for managing Georgian bank obligations, loan schedules, installments, mortgages, and payment reminders.

## Features

- Local SQLite storage for banks, obligations, generated payment schedules, Georgian holidays, and notification preferences.
- Modern Material 3 interface with iOS-style glass panels and a generated app icon.
- Bank visual identities on the home screen, schedule cards, and daily payment drawer.
- Daily total drawer: tap "დღეს გადასახდელია" to open a right-side drawer with the bank, obligation type, title, and amount breakdown.
- Obligation types: loan, installment, mortgage, credit card, and custom/other.
- Automatic payment schedule generation with weekend and Georgian holiday adjustment.
- Per-obligation notifications: enable/disable reminders, choose lead days, time of day, and cadence.
- AI-assisted obligation draft flow from contract text.

## AI Contract Drafting

The add-obligation sheet includes a contract text area and an `AI-ით შევსება` action.

By default, the app uses an offline fallback parser so the flow works during development without a backend. For production AI extraction, provide a backend endpoint at build time:

```bash
flutter run --dart-define=CONTRACT_AI_ENDPOINT=https://your-api.example.com/contract-draft
```

The endpoint receives:

```json
{
  "task": "extract_obligation_fields",
  "language": "ka",
  "contractText": "...",
  "schema": {
    "bankName": "string",
    "title": "string",
    "type": "სესხი | განვადება | იპოთეკა | საკრედიტო ბარათი | სხვა",
    "monthlyPaymentAmount": "number",
    "currency": "GEL | USD | EUR",
    "paymentDay": "1-31",
    "firstPaymentDate": "YYYY-MM-DD",
    "numberOfMonths": "integer",
    "note": "string"
  }
}
```

It should return a JSON object with the same field names. Keep provider API keys on the backend; do not embed them directly in the mobile app.

## Notifications

Notifications are scheduled locally with `flutter_local_notifications` and `timezone`.

Each obligation can define:

- Whether reminders are enabled.
- Lead time: same day, 1 day, 3 days, or 7 days before payment.
- Reminder time.
- Cadence: once, daily until due date, or weekly until due date.

The app reschedules pending reminders after data reloads and ignores already-paid schedules.

## Data Model

Core tables:

- `banks`
- `obligations`
- `payment_schedules`
- `holidays`
- `notification_settings`

Database migrations are handled in `AppDatabase` and currently target schema version `2`.

## Development

Install dependencies:

```bash
flutter pub get
```

Run the app:

```bash
flutter run
```

Run tests:

```bash
flutter test
```

Analyze code:

```bash
flutter analyze
```

## Project Structure

```text
lib/
  app_database.dart        SQLite schema, migrations, schedule generation
  main.dart                UI, forms, drawer, AI draft flow
  notification_service.dart Local notification scheduling
test/
  payment_schedule_test.dart
assets/
  app_icon_source.png
```

## Platform Notes

- iOS app icons are stored in `ios/Runner/Assets.xcassets/AppIcon.appiconset`.
- Android launcher icons are stored in `android/app/src/main/res/mipmap-*`.
- Timezone defaults to `Asia/Tbilisi`.
- Existing installed databases migrate automatically from version `1` to `2`.
