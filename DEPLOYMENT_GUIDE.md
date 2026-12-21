# Anantham – Smart Digital Assistant for Pooja Services

## Prerequisites

- Flutter SDK and Android SDK configured for your machine.
- Node.js 20+ for the Express sync API.
- A Supabase project with Auth and the database schema installed.
- A verified Brevo sender and Brevo SMTP credentials for transactional email.
- A Google Maps Android API key restricted to this app's application ID and signing certificate.

## Configure Supabase and email OTP

1. `lib/core/config/app_config.dart` contains the Supabase project URL and publishable key. These client values are intended to be included in the app; never put a database password, service-role key, SMTP password, or Gemini secret in Flutter.
2. Apply `supabase_schema.sql` to the Supabase project, then apply `backend/migrations/001_booking_api.sql` and `backend/migrations/002_pandit_code_login.sql`.
3. Enable the Supabase Email Auth provider. In **Authentication → Emails → SMTP Settings**, enable custom SMTP and enter Brevo's SMTP host (`smtp-relay.brevo.com`), port (`587`), Brevo SMTP login, SMTP key, and a sender address verified by Brevo.
4. Configure the **Magic Link or OTP** and **Confirm signup** templates to include `{{ .Token }}` when the app should ask for a six-digit code. Supabase Auth generates and verifies the code; Supabase Auth sends the email through the configured Brevo SMTP server. SMTP credentials stay in Supabase settings, not the app or Express API.

## Configure and run the Express sync API

Set backend-only variables in `backend/.env` or the deployment platform's secret manager:

```text
DATABASE_URL=YOUR_SUPABASE_SESSION_POOLER_URI
SUPABASE_URL=https://YOUR_PROJECT_REF.supabase.co
SUPABASE_ANON_KEY=YOUR_PUBLISHABLE_OR_ANON_KEY
PANDIT_ACCESS_CODE_PEPPER=PRIVATE_RANDOM_SECRET
PANDIT_SESSION_SECRET=DIFFERENT_PRIVATE_RANDOM_SECRET
PORT=3000
DATABASE_SSL=true
```

Copy `DATABASE_URL` from **Supabase Dashboard → Connect → Session pooler**; the direct `db.<project-ref>.supabase.co` host may not resolve on IPv4-only networks. Keep `DATABASE_URL` and both Pandit secrets private and server-side. Never include the login-code workbook in the Flutter app or source control. Validate and import the workbook from a trusted machine after setting the backend `.env`:

```text
cd backend
npm run import-pandit-codes -- "<path-to-Pandit_List_with_Login_Codes.xlsx>" --dry-run
npm run import-pandit-codes -- "<path-to-Pandit_List_with_Login_Codes.xlsx>"
```

The importer stores keyed digests, matches workbook names to exactly one `public.users` Pandit profile, and aborts the transaction if matching fails. It never prints plaintext codes. The Pooja database template is a mapping guide, not new schema: after its `Pooja_Master`, `Item_Master`, and `Pooja_Items` sheets are populated and reviewed, validate with `npm run import-pooja-samagri -- --normalized "<path-to-Pooja_Database_Schema.xlsx>" --dry-run`. It maps those relationships to existing `public.poojas` fields only; vendor, purchase, and event-booking sheets are not used. The currently supplied template has no actual records, so the importer will refuse it. The original Vaidhika import remains available, but `Pooja_Name_and_Samagri.xlsx` has no structured `Clean Pooja Entries`; its OCR notes are skipped.

Start locally with `cd backend`, `npm install`, and `npm start`. The Android emulator reaches the host computer through `http://10.0.2.2:3000`. Release builds require the deployed HTTPS API origin, supplied using `--dart-define=ANANTHAM_API_URL=https://<your-api-origin>` or **Profile → Backend Sync Server URL**; the emulator default is debug-only. The API URL is not the Supabase database URL. Pandit code sessions are backend-only, expire after 12 hours, and require entering the code again after restarting the app.

## Android location and Google Maps

The app requests foreground coarse/fine location permission when the user chooses **Use my current location** in the booking map. The map can also be used to select a point manually. Enable Maps SDK for Android and billing in Google Cloud, and restrict the Android key by package name and signing certificate.

Put the key in `android/local.properties` (do not commit it):

```properties
MY_GOOGLE_MAPS_API_KEY=YOUR_RESTRICTED_ANDROID_MAPS_KEY
```

`VITE_GOOGLE_MAPS_API_KEY` is a web key name and is not read by the Android build.

## Install, analyze, test, and build

```text
flutter pub get
flutter analyze
flutter test
flutter build apk --release
```

The APK is written to `build/app/outputs/flutter-apk/app-release.apk`. The current Android Gradle release configuration uses the debug signing key for local testing. Before Play Store distribution, configure a private release keystore and never commit its passwords or keystore file.

## Project contents

- `lib/`: Flutter Material 3 app, Provider state, English/Kannada UI, Supabase services, and screens.
- `backend/`: authenticated Express API for database-backed booking and chat synchronization.
- `supabase_schema.sql`: baseline Supabase tables, policies, and rating trigger.
