# Simple AI-Powered Real-Time NIDS

UNSW-NB15 multiclass model · FastAPI · Elasticsearch · WebSockets · GeoLite2 · Flutter (3 screens) · Firebase Auth + Firestore.

```
 CSV replay ─┐                                   ┌─ REST  /api/v1/*  ─┐
             ├─> features ─> sklearn pipeline ──>│                    ├─> Flutter (Login · Dashboard · Investigation)
 NFStream ───┘   (mapping)   (.joblib)    │      └─ WS /api/v1/ws/alerts ┘
 (live)                                   └─> alerts ─> Elasticsearch (nids-alerts) + GeoLite2 enrichment
```

## Status: read this first

| Component | State |
|---|---|
| Training / evaluation script | Written; smoke-tested **only on throwaway synthetic data**. It has **never run on your real UNSW-NB15 files** — no metric exists until you run it. |
| Detection engine, replay, alert building, live feature mapper | Logic exercised with stubs (no Elasticsearch/FastAPI available when this was written). |
| FastAPI routes, Elasticsearch queries, WebSocket | Written, **not executed against a running stack**. Expect to fix small bugs on first run. |
| Firebase auth / Firestore profiles | Written, **never run against a real Firebase project** (no SDK/compiler was available). Expect small fixes on first run. |
| Flutter app | Written, **never compiled**. Expect to fix small compile/API errors on first `flutter run`. |
| Live capture | Optional, needs NFStream + Npcap and a model trained with the `compat` profile. Untested. |
| Zeek | **Not implemented** (NFStream is used instead: pip-installable, works on Windows). |

## Requirements
Python 3.10–3.12 · Docker Desktop · Flutter SDK (3.19+) with Chrome · a Firebase project (free Spark plan is enough) + Node/Firebase CLI for `flutterfire configure` · (optional) Npcap + NFStream for live mode.

## Firebase setup (one time)
1. [console.firebase.google.com](https://console.firebase.google.com) → create a project.
2. **Build → Authentication → Sign-in method → Email/Password → Enable.**
3. **Build → Firestore Database → Create database** (production mode). Then publish the rules in `firestore.rules`
   (`firebase deploy --only firestore:rules`, or paste the file into the console's Rules tab).
4. **Project settings → Service accounts → Generate new private key** → save as `secrets\firebase-service-account.json`.
5. In `frontend\`: `dart pub global activate flutterfire_cli` then `flutterfire configure --platforms=web,windows`
   — this overwrites `lib\firebase_options.dart` with your project's values.
6. For Flutter web on localhost no extra step is needed; for a deployed web origin add it under Authentication → Settings → Authorized domains.

## Install & run (Windows)
1. `scripts\setup.bat` — creates `.env`, Python venv, installs dependencies, generates Flutter platform folders.
2. Edit `.env`: set **FIREBASE_PROJECT_ID** (and `FIREBASE_CREDENTIALS` if you saved the key elsewhere).
3. Create your first admin: `scripts\manage-users.bat create you@example.com "Your Name" --role admin`
4. Copy your `unsw_train.csv` and `unsw_test.csv` into `data\`.
5. `scripts\start-elasticsearch.bat`
6. `scripts\train-model.bat` — prints dataset inspection, trains, evaluates on the test file, writes `models\nids_model.joblib` and `models\metrics.json`.
7. `scripts\start-backend.bat` (http://127.0.0.1:8000/docs)
8. `scripts\start-frontend.bat` — sign in, press **Start replay**.

`scripts\start-all.bat` does 5–8. Android emulator: build with `--dart-define=API_BASE=http://10.0.2.2:8000`.
Linux/macOS: run the same commands manually (see the .bat files; they are one-liners).

## Machine learning
- Target `attack_cat` (labels normalized, e.g. `Backdoors`→`Backdoor`, empty/`-`→`Normal`). `id`, `label` (binary target) and `attack_cat` are never features.
- Imputer/encoder are fitted on **train only**; metrics are computed on the **test file only**. The script also reports how many test rows are identical to a train row.
- One model: RandomForest (class-balanced) in a scikit-learn `Pipeline`, saved with joblib.
- Output: accuracy, macro/weighted precision/recall/F1, attack-vs-normal metrics, per-class report, confusion matrix, latency — all in `models\metrics.json`, which is what the dashboard displays.
- **Profiles** (`--profile`): `compat` (default, 13 features computable from flows → serves replay *and* live) or `full` (all UNSW-NB15 features, typically more accurate, **replay only**; live mode refuses to start).

## Live mode and the feature-mapping rule
UNSW-NB15 features come from Argus/Bro plus custom sliding-window counters. Flow exporters do not produce the same schema, so `backend/app/live_mapper.py` lists exactly which model features NFStream can supply (`exact`/`approx` status per feature). Anything else (`sttl`, `swin`, `tcprtt`, `ct_*`, …) is **never fabricated**. "approx" features (byte counts, loads, inter-packet times) were not validated against Argus definitions — treat live accuracy as unverified until you compare distributions on your own captured traffic. Zero-duration flows leave `rate/sload/dload` empty (imputed with the training median by the pipeline).

Start live from the dashboard (**Start live**) with the Npcap device name (Windows: `\Device\NPF_{GUID}`; the GUID appears in `getmac /v`). The backend must run as Administrator. Stopping live takes effect fully when the capture thread next exports a flow.

## Geolocation / map
Download **GeoLite2-City.mmdb** (free MaxMind account) into `data\`. Only **public** IPs that resolve to real coordinates are plotted; private/reserved IPs and flows without IPs are never placed on the map. Without the database everything else still works.

**Important:** the standard UNSW-NB15 *train/test partition* CSVs contain **no IP addresses or ports**. Replaying them produces alerts without IPs and therefore an empty map. To see markers, replay the raw files (`UNSW-NB15_1..4.csv`, which have `srcip/sport/dstip/dsport`): add the header row from `NUSW-NB15_features.csv` and set `REPLAY_CSV` in `.env`. Those are 2015 lab-testbed addresses, so locations reflect that testbed, not real-world attackers.

## API (`/api/v1`, Firebase ID token as `Authorization: Bearer …`, except health)
`GET /health` · `POST /predict` · `GET /alerts` (q, attack_cat, severity, protocol, sort_by, order, page, size) · `GET /stats` · `GET /map-markers` · `GET /ml-metrics` · `GET /status` · `POST /control/replay/{start,stop}` · `POST /control/live/{start,stop}` · `WS /ws/alerts?token=…`

`POST /predict` body: `{"features": {<every model feature>}, "metadata": {"src_ip": "...", "dst_ip": "...", "src_port": 1, "dst_port": 2}, "store": true}`. Missing features → HTTP 422 listing them.

## Definitions worth knowing
- **Detection rate** = recall on flows whose ground-truth label is known (replay). Shows `N/A` for live traffic.
- **Severity** is a heuristic policy in `model_service.py` (Worms/Backdoor/Shellcode = critical; Exploits/DoS = high; others = medium; confidence < 0.5 lowers one level). Edit to taste.
- Alerts get the time they were *processed* (the dataset partitions have no timestamps).
- Normal flows are counted (per 5 s bucket in `nids-flow-buckets`), not stored individually.

## Authentication and personal data (Firebase)
- **Sign-in:** Firebase Auth (email + password). Sessions, token refresh, password reset and credential storage are handled by Firebase; the app and the backend no longer hold any password or JWT secret.
- **Personal data:** each user has a Firestore document `users/{uid}` with `displayName`, `email`, `organization`, `role`, `createdAt`, `updatedAt`. Nothing personal is stored in Elasticsearch (it holds alerts/flow counts only).
- **Access control:** a new sign-up gets `role = pending` and sees an "Awaiting approval" screen. An admin approves it with `manage-users.bat set-role user@example.com analyst` (or edits the `role` field in the Firestore console). Allowed roles are `ALLOWED_ROLES` in `.env` (default `analyst,admin`).
- **Backend check:** every REST call and the WebSocket verify the Firebase ID token with the Admin SDK, then read `users/{uid}.role` from Firestore (cached 60 s). Pending users get HTTP 403.
- **Firestore rules** (`firestore.rules`): users can read and edit only their own profile and can never change their role or email; self-created profiles must be `pending`.
- **Admin CLI:** `backend/manage_users.py` (`create`, `list`, `set-role`, `delete`).
- **Secret admin console (UI):** the same user management in the app. Open `http://localhost:<port>/#/nids-admin-console` (web) or tap the shield logo on the login screen 7 times (desktop). Sign in with `ADMIN_USERNAME` / `ADMIN_PASSWORD` from `.env` (default **admin / admin** - change them!). You can add users, approve pending sign-ups, change roles, reset passwords, disable/enable and delete accounts. It is separate from Firebase login: backend endpoints under `/api/v1/admin/*` require an admin session token (8 h, in memory only), failed logins are rate-limited (5 per 5 min per IP).
- Limits: a disabled/deleted Firebase user's already-issued ID token stays valid for up to ~1 h (role cache adds up to 60 s); sign-ups are open (no email verification step) but harmless until approved. Existing sessions from the old JWT login are invalid.

## Security notes
Elasticsearch runs with security disabled, bound to 127.0.0.1 — local development only. Set explicit `CORS_ORIGINS` outside local dev. Never commit `.env` or `secrets\` (both git-ignored). The Flutter app contains only Firebase's public client config (not secrets); real protection comes from the Firestore rules and the backend token check. Reset all alert data: `docker compose down -v`.

## Open-source components and licenses
scikit-learn (BSD-3), pandas/numpy (BSD-3), FastAPI (MIT), Uvicorn (BSD-3), elasticsearch-py (Apache-2.0), geoip2 (Apache-2.0) + MaxMind GeoLite2 data (separate EULA/attribution), firebase-admin (Apache-2.0), NFStream (LGPL-3.0, optional, used as a library), Flutter (BSD-3), flutter_riverpod, dio, fl_chart (MIT), flutter_map (BSD-3), web_socket_channel, firebase_core / firebase_auth / cloud_firestore (BSD-3), OpenStreetMap tiles (ODbL; mind the tile usage policy — fine for development). No code was copied from the other GitHub projects you listed (they could not be inspected when this was written); the design uses the libraries above instead.

## Known limitations
Not run end to end (see Status). No Zeek. Live mapping is approximate and unvalidated. Email/password sign-in only. Replay of partition CSVs has no IPs → empty map. RandomForest on UNSW-NB15's official test split commonly scores far below training accuracy because of distribution shift — report whatever `metrics.json` says.
