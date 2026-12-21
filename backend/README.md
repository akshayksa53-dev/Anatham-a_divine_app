# Anantham Booking API

This API replaces the private AI Studio preview URL with a public, authenticated booking service. It verifies Supabase access tokens and uses a PostgreSQL connection held only by the server.

## Configure and run

1. Apply `../supabase_schema.sql` to the Supabase project if its tables are not already installed.
2. Apply `migrations/001_booking_api.sql` and `migrations/002_pandit_code_login.sql` in the Supabase SQL editor.
3. Copy `.env.example` to `.env` and set `DATABASE_URL`, `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `PANDIT_ACCESS_CODE_PEPPER`, and `PANDIT_SESSION_SECRET`. Copy `DATABASE_URL` from Supabase Dashboard → **Connect → Session pooler**; the direct `db.<project-ref>.supabase.co` host may not resolve on IPv4-only networks. Generate the two secrets independently and keep them only in backend secret storage. Never put them or the workbooks in the Flutter app or source control.
4. Validate and import Pandit codes from the supplied workbook on a trusted machine: `npm run import-pandit-codes -- "<path-to-Pandit_List_with_Login_Codes.xlsx>" --dry-run`, then repeat without `--dry-run` when database/profile matching is ready. The importer hashes codes, replaces existing code mappings transactionally, matches the workbook's exact Pandit names to `public.users.name`, and aborts the transaction if any name is missing or ambiguous. It never prints or stores plaintext codes.
5. Import pooja materials with `npm run import-pooja-samagri -- --normalized "<path-to-Pooja_Database_Schema.xlsx>" --dry-run`, then repeat without `--dry-run` only after the workbook's `Pooja_Master`, `Item_Master`, and `Pooja_Items` sheets contain reviewed records. This maps those relationships into the existing `public.poojas` columns; it does not create the workbook's vendor, purchase, or event-booking tables. The current schema workbook contains only headers/sample rows, so the importer intentionally refuses it. The legacy Vaidhika import remains available with `npm run import-pooja-samagri -- "<path-to-Vaidhika_Sambhara_Workbook.xlsx>" "<path-to-Pooja_Name_and_Samagri.xlsx>" --dry-run`; the OCR-only notes from the latter are skipped.
6. Install and start: `npm install`, then `npm start`.
7. Deploy this folder as a Node 20 service (for example, Cloud Run). Set all required environment variables in the deployment and expose the service over HTTPS.
8. In the app's Profile tab, set the Backend Sync Server URL to the deployed HTTPS origin. For an Android emulator with the API running on the development machine, `http://10.0.2.2:3000` can be used.

## Pandit access-code login

Pandits enter the six-digit access code issued by the administrator. The app sends it to `POST /api/pandit/login`; the backend checks a keyed digest in `public.pandit_login_codes` and returns a Pandit-only backend session that expires after 12 hours. Login attempts are limited to five per IP per 15 minutes. Pandit session tokens are held in memory on the device, so the Pandit must enter the code again after restarting the app. A successful code login does not create a Supabase Auth session; Pandit booking, chat, and availability operations use the authenticated backend API.

Pandit access codes are not bundled in the client or server source. Admins issue or revoke codes from the protected dashboard; initial codes can be imported from the workbook using the command above. The importer links by exact name and requires each name to identify exactly one `public.users` Pandit profile.

Clients and Pandits must use database-backed `public.poojas` and `public.pandits` records. The API returns a validation error rather than saving a booking against the app's local demo IDs. Admin accounts must also be Supabase Auth users with a matching `public.users` row set to `role = 'admin'`; admins sign in from the Client tab and are routed to the Admin dashboard.

## Routes

- `GET /api/health`
- `GET /api/pandits` (public profile fields only)
- `GET /api/pandit/me` (authenticated Pandit profile)
- `GET /api/sync` (authenticated, scoped to the signed-in client/Pandit/admin)
- `POST /api/bookings`, `PATCH /api/bookings/:id`, `POST /api/bookings/:id/status`
- `GET|POST /api/bookings/:id/chat`
- `POST /api/purohith/date-sheet/toggle`
- `POST /api/reviews`, `POST /api/notifications/read-all`
