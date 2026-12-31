# SisterSOS — Safety Command & Response Platform

SisterSOS is a personal-safety command center for Android, built with Flutter.
A Sister sends an SOS with one swipe. Her trusted Circle sees her real phone location,
coordinates a response, and talks in a temporary emergency chat until she is safe.
Guardians can also run monitored journeys with check-ins and auto-SOS escalation.

The app has two modes:

- **Live account** — email sign up and sign in against the SisterSOS API server,
  which stores everything in **Neon Postgres**. Circles, alerts, journeys and
  chats sync across devices in realtime over a WebSocket.
- **Local preview** — the original device-only demo (no account or server
  needed) for trying every flow offline with simulated members.

---

## Run it

Requirements: Flutter 3.7+ (Dart 2.19), Node.js 20–24 (Node 24 tested), and the Android SDK.

```bash
flutter pub get
flutter run                 # on a connected Android device or emulator
flutter test                # engine, live API (mocked) and welcome screen tests
flutter build apk --release # builds build/app/outputs/flutter-apk/app-release.apk
```

The release build uses the debug signing key from the Flutter template. Replace it
with your own keystore before publishing to Google Play.

iOS: generate the platform folder on a Mac with `flutter create --platforms ios .`,
open `ios/Runner.xcworkspace`, and set a signing team. No iOS build has been tested.

### 1. Start the API server on Neon Postgres

The server lives in `server/`. It uses the `pg` driver and talks to Neon over TLS.

```bash
cd server
npm install
cp .env.example .env      # then paste your Neon connection string as DATABASE_URL
npm run migrate           # creates the tables (safe to run again)
npm start                 # http://127.0.0.1:8787 — check GET /health
```

- **Neon:** copy the connection string from the Neon Console (Connect button).
  Pooled (`...-pooler...`) or direct both work; keep `sslmode=require`.
- **Local database without Neon:** `npm run dev:db` starts an embedded PostgreSQL
  17 on port 54329 and prints the `DATABASE_URL` to use in `server/.env`.
- **Tests:** `cd server && npm test` runs 22 API tests against embedded PostgreSQL
  (auth, circles, roles, contacts matching, invites, SOS fan-out, chat, privacy,
  journeys, auto-SOS, real locations and favourite places).
- **Deploy (public HTTPS URL):** the repo includes a Render Blueprint
  (`render.yaml`) for the API server. See **Deploy the API on Render** below.
  On other hosts, use `server` as the root directory, build with
  `npm ci --omit=dev`, start with `npm start`, and set `DATABASE_URL`,
  `NODE_ENV=production` and `HOST=0.0.0.0`. Do not set `PORT`; the host gives
  you one. The host gives you an HTTPS URL such as
  `https://sistersos-api.onrender.com`. That URL is your API URL in the app.

Why a small API server instead of Neon Auth / Data API / Realtime? Neon's hosted
auth, Data API and Realtime (beta) have no Dart SDK, and calling Postgres directly
from a phone would expose the database. The server keeps the database credential on
the server, hashes passwords and session tokens, runs the safety loop (missed
check-ins, auto-SOS), and pushes a `{"type":"sync"}` signal to connected devices so
they re-fetch `/api/sync`. See `server/src/server.js` for the route list.

#### Deploy the API on Render (free)

`render.yaml` in the repo root describes one free Render web service,
`sistersos-api`, that runs the code in `server/`.

1. Create an empty GitHub repository (private is fine) without a README or
   `.gitignore`. Connect this project and push `main`:

   ```bash
   git remote add origin https://github.com/<your-username>/sistersos.git
   git push -u origin main
   ```

   `server/.env` and `server/node_modules` are ignored by Git, so your Neon
   password is not pushed.
2. In the [Render Dashboard](https://dashboard.render.com), click **New → Blueprint**,
   connect GitHub, and select the repository.
3. Keep the branch (`main`) and the Blueprint path (`render.yaml`).
4. Render lists one service, `sistersos-api`. When it asks for `DATABASE_URL`,
   paste your full Neon connection string from `server/.env` (the value after
   `DATABASE_URL=`, including `?sslmode=require` and any other parameters).
5. Click **Apply**. Render runs `npm ci --omit=dev` in `server/` and starts the
   server with `NODE_ENV=production`, `HOST=0.0.0.0` and Node 24.
6. When the deploy is live, open `https://sistersos-api.onrender.com/health`.
   You should see `{"ok":true,...}`. That HTTPS address is the API URL; it is
   already set in the app code (`lib/services/api_client.dart`).

Notes:

- The Blueprint uses the Frankfurt region (close to the Neon server in London),
  the free plan, and the `/health` health check.
- Render sets `PORT` for the service. Do not add `PORT` yourself.
- The tables already exist on Neon. For a new database, run `npm run migrate`
  once from `server/` with that `DATABASE_URL`.
- On the free plan the service sleeps after 15 minutes without traffic, and the
  first request after that takes about one minute. Each push to the branch
  redeploys the service.
- If Render reports that the name `sistersos-api` is taken, change `name:` in
  `render.yaml`, commit, and push again. Use the `onrender.com` address shown in
  the Render Dashboard.

### 2. Server address (set in the app code)

The app has no server field on screen. It talks to the live server in code:
`ApiClient.defaultBaseUrl` in `lib/services/api_client.dart` is
`https://sistersos-api.onrender.com`.

- **Local development only:** override the address at build time. For the Android
  emulator, run `npm start` in `server/` and
  `flutter run --dart-define=SISTERSOS_API_URL=http://10.0.2.2:8787`.
- **Real phone on the same Wi-Fi (local development):** run the server with
  `HOST=0.0.0.0` and use your computer's LAN address, for example
  `flutter run --dart-define=SISTERSOS_API_URL=http://192.168.1.20:8787`.
- **Changed the Render service name?** Change `defaultBaseUrl` in
  `lib/services/api_client.dart` to the new `https://…onrender.com` address, then
  rebuild the app.

Android cleartext HTTP is allowed in `android/app/src/main/res/xml/network_security_config.xml`
so local development works. Use HTTPS for real devices outside your network.

### 3. Create an account and connect

1. On the welcome screen tap **Set up my safety network**, choose **Create account**,
   enter your name, email, password (8+ characters) and an optional phone number.
   Pick a role, then create a Circle or join one with an invite code. Tap
   **Create my account**.
2. Sign in later with **Sign in** (email + password). The session is saved and
   restored on launch, and the app reconnects its realtime socket automatically.
3. Second person: install the app (or use another emulator/device), create an
   account, and either:
   - **Find contacts** on the Circles tab → allow contacts access → matched
     SisterSOS users appear → tap **Invite** → the other person accepts or declines
     the request under **Circle invites** on their Circles tab; or
   - join with your Circle invite code or QR (**Circles → Join Circle**), which
     adds them straight away as before.

Sign out from **Profile → Sign out**. Your account stays on the server.

---

## Contacts sync and privacy

- The app reads phone contacts only when you tap **Find contacts**, and only after
  Android grants the `READ_CONTACTS` permission.
- Each address-book number is reduced to its last 9 digits and hashed on the device
  with SHA-256 (`sistersos:phone:<last9>`). Your address book itself never leaves
  the phone; only the hashes are sent to `/api/contacts/match`. Matches are limited
  to your own Circle, and each account can call match 40 times per 5 minutes.
- Your own phone number (optional, from sign up or **Profile → Edit profile**) is
  sent to the server and stored in `users.phone` for your account, plus its hash in
  `users.phone_key`. Circle members can see and call the number on your profile.
  Update it in **Profile → Edit profile** to refresh your contact hash.
- The hash is a deterministic lookup by design: anyone who already has your number
  in their address book and shares a Circle with you can find your name and send
  you an invite. They cannot see your account details until you accept.
- Tapping **Invite** creates a pending Circle invite. The other person sees
  **"<Name> invited you"** with Accept and Decline. Nothing is shared until they
  accept. Removing a member or leaving a Circle cancels that member's pending
  invites.
- The Free plan includes one Circle. If the other person already belongs to a
  Circle, accepting needs Premium or leaving their current Circle first; the app
  shows the server's message.
- Sign in and sign up are rate limited per IP and per email; contact matching is
  rate limited per account.

---

## Try the local demo

1. On the welcome screen tap **Explore live demo**.
2. You enter as Amara (role **Both**, **Premium**), with a Family Circle and a
   Friends Circle, a live incoming SOS from Maya, an active journey, an archived
   SOS, join requests, and notifications.
3. To try the offline flow without an account, use the local preview setup or the
   demo; sample invite codes are `RIVERSIDE-4M8T` and `WORK-8T3K` (local preview
   only).

QR codes and invite share text carry the payload `sistersos://join?code=CODE`.
Paste the code or the link, or scan the QR, in **Circles → Join**. In live mode the
server validates the code; in local preview the sample codes above work.

---

## What is in the app

- **Swipe SOS** from the Home tab (Protect mode). Slide the SOS control to start
  an alert for the selected Circle. In live mode, on-watch Guardians get the alert
  in realtime.
- **SOS Command Center** — live OpenStreetMap map (standard OSM tiles, filtered
  to a dark theme), the real phone positions of the person needing help and the
  responders, distance and ETA, responder statuses (`On my way`, `Arrived`,
  `Checking in`, `Unable to respond`), quick actions (call 999, call a guardian,
  share location, nudge responders) and a temporary chat that archives when the
  SOS closes. A resolved SOS stays readable as an archive.
- **Incoming SOS (Respond mode)** — see who needs help, set your responder status,
  chat, and close the alert if you are a Circle admin. Guardians only receive
  alerts while on watch.
- **Trusted Circles** — create Circles, invite by code or QR, find contacts to
  invite, accept or decline Circle invites and join requests, promote or remove
  admins, set member roles, reset invite codes, leave a Circle, and choose emergency
  routing (all Guardians, or Admins first).
- **Roles** — Sister, Guardian, or Both. Both can switch between Protect and
  Respond modes. Guardians can go on or off watch.
- **Journeys** — search real addresses (OpenStreetMap) or pick a favourite place,
  then choose a Circle, check-in interval (1–30 min) and route sharing. Tap the
  star on a search result to save it to favourites for one-tap reuse.
  In live mode the map shows the traveler's real phone position on the route,
  progress, last check-in and guardians on
  watch. Late check-ins mark the journey overdue and alert the Circle, optionally
  starting an auto-SOS. In live mode the server checks for missed check-ins every
  two seconds, even if the app is closed.
- **Silent SOS** — alert sounds and vibration are muted and incoming chat stays
  quiet. Guardians still get the critical alert.
- **Smart notifications** — in-app inbox filtered by read state with deep links
  to alerts, journeys and Circles. In live mode the server stores notifications and
  the app shows them as device notifications while it is open.
- **Privacy controls** — location sharing with Circles, check-in visibility,
  silent SOS default, sound, vibration, message previews, and alert categories.
  All are stored per account in live mode.
- **Free vs Premium** — Free gives one Circle, standard SOS, journeys and
  check-ins. Premium adds unlimited Circles, Silent SOS, auto-SOS escalation,
  priority routing (admins first) and command-center insights. Plan changes are
  previews: no charge is made.

---

## Current limits

Live account features that are **not included yet**:

- **Email verification and password reset:** signing up checks that the email
  looks valid but does not send a confirmation email.
- **Background push (FCM):** device notifications are shown while the app is open.
  When it is closed, alerts are stored on the server and appear as soon as you
  open the app.
- **Payments (Stripe):** the paywall and plan changes are previews. No Stripe keys
  or checkout are present; upgrading just switches the plan on your account.
- **Background location tracking:** while the app is open in live mode, it sends
  the phone's real GPS or network position about every 15 seconds, plus a fresh
  fix for SOS, check-ins and journey starts. It does not collect location while the
  app is closed, so the last known position stays on the map until you open the
  app again. Local preview still simulates travel from Soho.
- **Address search service:** journey search and address labels use OpenStreetMap
  Nominatim, which needs internet and allows about one request per second. If the
  service is unreachable, the app shows the coordinates instead of an address.
- **Public website / PWA:** not started.

The **local preview** keeps its simulated engine: sample members, simulated
travel from central London and local notifications only. Background FCM push, real
phone location and payments are not part of the preview either.

---

## Project layout

```
lib/
  main.dart, app.dart          App entry, root gate (loading → welcome → shell)
  core/                        Theme, shared widgets, helpers, actions (call, copy)
  models/models.dart           Data models + JSON serialization
  data/demo_data.dart          Demo snapshot, sample members, directory Circles
  state/app_state.dart         Live API state + local persistence and safety engine
  services/api_client.dart     REST + WebSocket client for the SisterSOS API
  services/location_service.dart  Real phone location (permission + native channel)
  services/places_service.dart    Address search + reverse geocoding (OSM Nominatim)
  services/contacts_service.dart  Contacts permission, phone hashing, native channel
  services/notification_service.dart  Local device notifications
  widgets/                     SisterMap (flutter_map/OSM), swipe SOS, journey cards
  screens/                     Onboarding (email sign up / sign in), shell, home,
                               Command Center, Circles, Contacts, Join (code + QR),
                               Journeys, Journey detail, Profile, Plans,
                               Notifications, Live map
server/
  src/server.js                Express app, auth middleware, routes, WebSocket hub
  src/logic.js                 Accounts, circles, contacts, SOS, journeys, safety loop
  src/db.js                    pg pool (TLS for Neon)
  sql/schema.sql               Tables and indexes (safe to re-run)
  scripts/migrate.js           Applies schema.sql to DATABASE_URL
  scripts/dev-db.mjs           Embedded PostgreSQL for local development
  test/                        API tests against embedded PostgreSQL
render.yaml                    Render Blueprint for the API (free web service)
test/widget_test.dart          Engine, onboarding, live API (mocked) and Welcome tests
android/                       Android config, manifest, icons, splash
```

Dependencies: app — `http`, `crypto`, `flutter_map` + `latlong2` (OpenStreetMap
tiles, darkened with a color filter), `qr_flutter`, `mobile_scanner`,
`shared_preferences`, `flutter_local_notifications`, `permission_handler`,
`url_launcher`, `share_plus`, `intl`. Server — `express`, `pg`, `ws`, `dotenv`.
Font: Plus Jakarta Sans (bundled in `assets/fonts`).

---

## Android notes

- Package: `com.sistersos.sistersos`; min SDK 23, target/compile SDK 33.
- Permissions: internet, network state, camera (QR scan), notifications, vibrate,
  location (fine and coarse), and contacts (requested only when you tap **Find contacts**).
  Location permission is requested once after sign-in. If it is denied, tap the
  location pill on Home to retry or open phone settings.
- Map locations use the phone's real position in live mode. The local preview keeps
  the simulated Soho start point.
- Invite payload format (for QR codes and shared text):
  `sistersos://join?code=CODE`. It is read by the in-app QR scanner or pasted
  into Circles → Join; the app does not register an OS deep link handler yet.
- Map tiles load from `tile.openstreetmap.org` over HTTPS and need internet
  access. The public OSM tile service is fine for a preview; for a production
  launch use a paid tile provider or your own tile server and follow the
  [OSM tile usage policy](https://operations.osmfoundation.org/policies/tiles/).
- Icons and splash art are generated from the in-app coral "S" mark.
- The API server listens on `127.0.0.1:8787` by default. Set `HOST=0.0.0.0` when
  a phone on your LAN must reach it. When `NODE_ENV=production` and `HOST` is not
  set, it listens on `0.0.0.0` so hosting platforms can reach it. Put the server
  behind HTTPS for production.
