# Zee Links — Warehouse Asset Register

A small on-premises asset registration prototype built with **React, FastAPI, and SQLite**. An operator enters an Asset ID and category, uploads a photograph, and finds saved records in a responsive dashboard. The Python server generates every creation timestamp and stores records in SQLite.

## Features

- Operator login and logout with password hashing, revocable server-side sessions, and authenticated access to records and photographs.
- Structured API errors, field-level validation feedback, request references, retry controls, and a fallback screen for rendering failures.

- Register an Asset ID, category (including custom categories), and photograph.
- Server-generated UTC creation date and time; device-local display in the dashboard.
- Case-insensitive, unique Asset IDs; duplicate records return a clear error.
- Search by all or part of an Asset ID; filter by category, sort, and paginate.
- Grid and list views, individual record details, and full photograph viewing.
- Edit an asset’s ID and category, with an optional replacement photograph. The original creation timestamp and source are preserved.
- Delete assets from the detail view after confirming the selected record. The record and stored photograph are removed.
- Responsive mobile layout, keyboard-accessible dialogs, loading, empty, and error states.
- JPG, PNG, and WebP validation by decoding actual image bytes. Limit: 8 MB and 25 megapixels; animated images are rejected.
- Images are oriented, resized to fit 1600 × 1600, converted to JPEG, and stripped of metadata. Originals are not retained.
- FastAPI's interactive API documentation at `/docs`.
- The same REST endpoint supports manual and automated sources.

## Screenshots

### Desktop dashboard

![Warehouse dashboard with asset records, search, and category filters](screenshots/dashboard-desktop.png)

### Register an asset

![Asset registration form with identification, category, and photograph upload](screenshots/register-form.png)

### Asset details

![Individual asset record with its photograph and registration details](screenshots/asset-detail.png)

### Mobile dashboard

<img src="screenshots/dashboard-mobile.png" alt="Responsive warehouse dashboard on a mobile phone" width="320" />

## Requirements

- Python **3.12 or newer** (tested with 3.14).
- Node.js **22.12 or newer** and npm, used to build/develop the React frontend.
- No separate database server or cloud account.

The backend runs entirely in Python. Once the frontend is built, the warehouse server only needs Python and the `dist/` directory to serve the application.

## Quick start

Run these commands from the project root.

### 1. Install dependencies

```bash
python3 -m venv .venv
source .venv/bin/activate
python -m pip install -r requirements.txt
npm ci
```

On Windows, use `python` instead of `python3`, and activate with `.venv\Scripts\Activate.ps1` in PowerShell or `.venv\Scripts\activate.bat` in Command Prompt.

### 2. Create an operator account

```bash
python -m server.manage operator
```

Enter and confirm a password of at least 12 characters when prompted. There is no default account or password. Run this command again to reset an account’s password and revoke its sessions, or use a different username to create another operator. All operators can view, create, edit, and delete warehouse assets. Use the same `DATA_DIR` for account creation and the server.

### 3. Build and start

```bash
npm run build
python -m uvicorn server.app:app --host 0.0.0.0 --port 3001
```

Open **http://localhost:3001**. The database and upload directory are created automatically. Sign in with the account you created. The register starts empty; add your own records or load the optional demo below. Restart the server after building a frontend for the first time, because FastAPI mounts `dist/` at startup.

### 4. Optional demo records

With the server running, open a second terminal:

```bash
source .venv/bin/activate
python scripts/seed.py
```

The script prompts for your warehouse username and password. This adds six records with `DEMO-` IDs and bundled original illustrations. It skips existing demo IDs and works offline. These are demonstration records; they are not real inventory or real asset photographs. Their timestamps reflect when the seed API calls run. Run the demo against a separate `DATA_DIR` if you want to keep real inventory empty.

## Flutter Android app

The native Android client is in [`mobile/`](mobile/README.md). It uses **https://zeelinks-warehouse.up.railway.app** by default and signs in with the same operator accounts as the website. Its screens reproduce the React dashboard’s branding, summary, grid/list views, search/filter controls, asset forms, details, photographs, and confirmed deletion. Camera/gallery selection and system navigation use native Android controls.

```bash
cd mobile
flutter pub get
flutter run
# Installable prototype APK:
flutter build apk --release
```

Use Flutter 3.50 or newer. The APK is generated at `mobile/build/app/outputs/flutter-apk/app-release.apk`. The [mobile README](mobile/README.md) explains Android tooling, API configuration, secure sessions, photographs, testing, and signing.

## Deploy to Railway

The repository includes `Dockerfile` and `railway.json`. Railway should use the **Dockerfile** builder from the repository root. The build stage runs `npm ci` and `npm run build`; the Python runtime image contains the resulting `dist/` directory and starts FastAPI on `0.0.0.0:$PORT`. Node.js is used only during the frontend build.

1. Connect the GitHub repository to a Railway service and use the repository root as the service root directory.
2. Select the Dockerfile builder if an existing service still uses a different builder. Remove old build/start command overrides so the Dockerfile’s build and startup commands are used. Do not start `npm run dev` or `npm run preview` as the production server.
3. Attach a persistent volume mounted at **`/data`** and set **`DATA_DIR=/data`**. This stores SQLite, operator accounts, sessions, and uploaded photographs across redeployments. Use one replica with this SQLite deployment.
4. Set **`AUTH_COOKIE_SECURE=true`** for Railway’s HTTPS domain.
5. For initial account setup, set **`AUTH_BOOTSTRAP_USERNAME=operator`** and **`AUTH_BOOTSTRAP_PASSWORD`** to a password you choose (12–256 characters). Both variables must be set together. The account is created at startup only if that username does not already exist; redeploying does not reset its password or revoke its sessions.
6. Deploy and generate a public domain. Railway’s health check uses `/api/health`. Open the public domain’s root URL and sign in with the bootstrap username and chosen password.
7. After confirming login, remove **both** bootstrap variables and redeploy. The account remains in the persistent volume. To reset its password later, use a shell connected to the running deployment and run `python -m server.manage operator` against the same `DATA_DIR`.

Bootstrap variables are optional for local usage; the interactive account command remains available. Keep passwords in Railway’s service variables rather than source code. A volume is necessary for durable inventory: without it, a deployment replacement can discard records, accounts, and images.

### Troubleshooting a deployed 404

A structured `NOT_FOUND` response at `/` means the request reached FastAPI, but that path has no matching handler. With this application, a common cause is deploying only Python without building and packaging React: FastAPI mounts the dashboard only when `dist/index.html` exists at startup. The Dockerfile builds and copies this file into the runtime image. Startup logs warn when the frontend build is missing.

Confirm the deployment uses the latest GitHub commit and the Dockerfile builder, that its root directory is the repository root, and that the build logs include `npm run build`. Clear an older custom start command, then redeploy. Test `/api/health` separately to confirm the API is reachable; a successful health check alone does not prove the frontend was packaged. If an API or upload path returns 404, check the requested endpoint or record instead.

### Run the same image locally

```bash
docker build -t zeelinks-warehouse .
docker run --rm -p 3001:3001 -v warehouse-data:/data zeelinks-warehouse
```

While the container is running, use `docker ps` to find its ID and run `docker exec -it <container-id> python -m server.manage operator` to create an account. Open `http://localhost:3001`. The default port is 3001; setting `PORT` uses a different container port. Local HTTP keeps the default `AUTH_COOKIE_SECURE=false`.

## Development

Use two terminals:

```bash
# Terminal 1: Python backend
source .venv/bin/activate
python -m uvicorn server.app:app --host 0.0.0.0 --port 3001 --reload
```

```bash
# Terminal 2: React frontend
npm run dev
```

Open **http://localhost:5173**. Vite proxies `/api` and `/uploads` to FastAPI on port 3001. The frontend uses relative URLs, so it also works from another device. No permissive CORS policy is needed.

## Access from other warehouse devices

1. Run the production build and FastAPI command on the warehouse computer.
2. Connect phones/tablets/computers to the same reachable LAN or Wi-Fi network.
3. Find the warehouse computer's IPv4 address (`hostname -I` on Linux, `ipconfig` on Windows).
4. Open `http://<warehouse-ip>:3001` on another device, for example `http://192.168.1.50:3001`.
5. If needed, allow inbound TCP port 3001 on the warehouse computer's firewall **for the trusted local network**. Wi-Fi client isolation can also prevent access.

`0.0.0.0` is a bind address, not a URL to type into a phone. `localhost` on a phone refers to the phone itself. A reserved LAN address for the server makes the link predictable. For development access use port 5173; for the built application only port 3001 is needed.

The frontend, fonts, SQLite database, and uploaded photographs are local. The header uses the official Zee Links logo at `https://zeelinks.com.pk/assets/logo/logo.png`, which requires internet access. Dependency installation requires internet or a prepopulated package cache. FastAPI's optional Swagger documentation UI loads its UI assets from a CDN.

## Architecture and workflow

```text
Warehouse phone / computer
        │  HTTP, same LAN
        ▼
FastAPI / Uvicorn on warehouse computer
        ├── /              → built React dashboard (dist/)
        ├── /api/assets    → validated asset records
        ├── /uploads/      → normalized JPEG photographs
        └── SQLite         → data/assets.sqlite
```

1. React builds a `multipart/form-data` request from the form.
2. FastAPI validates the fields and rejects duplicate IDs.
3. Pillow decodes and normalizes the photograph. A UUID filename prevents user-controlled filesystem paths.
4. FastAPI generates a UTC timestamp and inserts the row using parameterized SQL.
5. The API returns the saved record. React refreshes the dashboard and shows a confirmation.
6. Search and filters run on the server; the frontend requests one page at a time.

SQLite is appropriate for a single on-premises prototype: zero database service setup, durable storage, and straightforward backups. WAL mode and a five-second lock timeout support modest concurrent use. The database enforces ID uniqueness, including simultaneous submissions. Each request owns its database connection. If insertion fails after saving an image, the new image is removed.

### Data model

| Column | Purpose |
| --- | --- |
| `id` | Internal integer primary key; used to retrieve an individual record |
| `asset_id` | Operator identification number; unique with case-insensitive ASCII comparison |
| `category` | Trimmed category, 1–60 characters |
| `photo_filename` | Unique generated JPEG filename; the file is stored outside the database |
| `created_at` | Server-generated ISO 8601 UTC timestamp |
| `source` | `manual` or `automated` |

Asset IDs are 1–80 characters and start with a letter or number. Letters, numbers, spaces, dots, underscores, dashes, and slashes are allowed. Search treats `%`, `_`, and backslashes literally, rather than as SQL wildcard characters. “Added today” counts UTC dates; individual dates/times use the device's time zone.

## Authentication

### Accounts and permissions

There are **no default credentials** and no public registration endpoint. Hosted deployments can provision an initial account using the optional bootstrap variables described in the Railway setup. From an activated Python environment, run `python -m server.manage operator`, enter and confirm your own password, and sign in with username `operator`. Usernames are case-insensitive, 1–50 characters, and accept letters, numbers, dots, dashes, and underscores. Passwords are 12–256 characters and are entered through a hidden prompt. Use a different username in the command to add another operator. Every operator has the same permission to view, create, edit, and delete assets.

To reset a forgotten password, run the same account command again. It replaces the password hash and invalidates that operator’s sessions. Passwords cannot be recovered from the database. Account commands must use the same `DATA_DIR` as FastAPI; an account created in another directory will not be available to that server.

### Session workflow

1. The login form sends JSON `username` and `password` to `POST /api/auth/login`, with `X-Warehouse-Request: true`.
2. FastAPI verifies the password and sets the `warehouse_session` cookie. The response contains `username` and `csrfToken`.
3. React holds the CSRF token in memory and sends it as `X-CSRF-Token` with write requests. Session tokens and passwords are not stored in localStorage.
4. On page load, `GET /api/auth/me` restores the username and CSRF token from a valid cookie.
5. **Sign out** sends `POST /api/auth/logout`; the server revokes the session and clears the cookie. Missing or expired sessions return the operator to login when they make an API request.

Passwords are salted and hashed with scrypt. Sessions are stored in SQLite; only a SHA-256 hash of the opaque session cookie is stored. The cookie is HttpOnly, SameSite=Strict, and expires after 12 hours. Reloading restores a valid session. Logout revokes the session on the server; resetting a password revokes all sessions for that operator. The frontend returns to login when an asset request reports an expired session.

Asset API routes and `/uploads/` require a session. Write requests also require the session’s `X-CSRF-Token`. Login requires `X-Warehouse-Request: true`; cross-origin CORS is disabled. Five failed login attempts per client IP within 15 minutes temporarily block further attempts. `/api/health`, the frontend login page, and API documentation remain public.

### Configuration and storage

SQLite stores accounts in `users`, session hashes/CSRF tokens/expiry in `sessions`, and recent login attempts in `login_attempts`. Existing asset databases gain these tables automatically; inventory is retained.

For deployment, serve the app over HTTPS through a reverse proxy and set `AUTH_COOKIE_SECURE=true` so browsers only send the session cookie over HTTPS. Local HTTP development and LAN testing use the default `false`. Set `DATA_DIR` consistently when managing accounts. Backups contain password hashes and sessions as well as inventory, so protect them accordingly.

## REST API

| Method | Endpoint | Purpose |
| --- | --- | --- |
| POST | `/api/auth/login` | Sign in using JSON `username` and `password`; returns a cookie and CSRF token |
| GET | `/api/auth/me` | Restore the current operator session and CSRF token |
| POST | `/api/auth/logout` | Revoke the current session (requires CSRF token) |
| GET | `/api/health` | Verify the API and database are reachable |
| GET | `/api/assets` | List/search/filter records and get summary statistics |
| POST | `/api/assets` | Create a record with a required photograph |
| GET | `/api/assets/{id}` | Retrieve one record by its internal numeric ID |
| PUT | `/api/assets/{id}` | Update the ID/category and optionally replace the photograph |
| DELETE | `/api/assets/{id}` | Delete the record and its stored photograph |
| GET | `/uploads/{filename}` | Retrieve a saved photograph |
| GET | `/docs` | Interactive OpenAPI documentation |

### Authenticate an API client

Sign in before running the asset examples below. This Bash example reads the password without echoing it and uses a temporary cookie file. Python constructs the JSON so special characters in passwords are handled correctly.

```bash
read -r -p 'Username: ' WAREHOUSE_USERNAME
read -r -s -p 'Password: ' WAREHOUSE_PASSWORD
printf '\n'
export WAREHOUSE_USERNAME WAREHOUSE_PASSWORD
COOKIE_FILE=$(mktemp)
CSRF_TOKEN=$(python -c 'import json, os; print(json.dumps({"username": os.environ["WAREHOUSE_USERNAME"], "password": os.environ["WAREHOUSE_PASSWORD"]}))' | \
  curl --fail --silent --show-error -c "$COOKIE_FILE" \
    -H 'Content-Type: application/json' -H 'X-Warehouse-Request: true' \
    --data-binary @- http://localhost:3001/api/auth/login | \
  python -c 'import json, sys; print(json.load(sys.stdin)["csrfToken"])')
unset WAREHOUSE_PASSWORD
```

Include `-b "$COOKIE_FILE"` on reads and writes, and `-H "X-CSRF-Token: $CSRF_TOKEN"` on writes. After finishing, log out with `curl -b "$COOKIE_FILE" -H "X-CSRF-Token: $CSRF_TOKEN" -X POST http://localhost:3001/api/auth/logout`, then remove the cookie file with `rm "$COOKIE_FILE"`.

### Create a record

```bash
curl -b "$COOKIE_FILE" -H "X-CSRF-Token: $CSRF_TOKEN" -X POST http://localhost:3001/api/assets \
  -F 'assetId=WH-0042' \
  -F 'category=Equipment' \
  -F 'photo=@/path/to/photo.jpg' \
  -F 'source=manual'
```

Successful response: **201 Created**, with a `Location` header:

```json
{
  "id": 1,
  "assetId": "WH-0042",
  "category": "Equipment",
  "photoUrl": "/uploads/6a010661-e0b3-4e5d-a15b-d705c40aec92.jpg",
  "createdAt": "2026-11-23T12:30:00.000Z",
  "source": "manual"
}
```

Errors use the structured `error` envelope described below: **401** for missing/expired sessions, **403** for invalid request tokens, **429** for rate-limited login attempts, **400** for invalid images/field content, **409** for duplicate IDs, **422** for missing or incorrectly typed fields, and **404** for missing records. The frontend displays readable messages.

### Edit a record

Open an asset in the dashboard and select **Edit**. Update the Asset ID or category; the current photograph is retained unless you upload a replacement. Select **Save changes** to save, or **Cancel** to leave the record unchanged.

```bash
curl -b "$COOKIE_FILE" -H "X-CSRF-Token: $CSRF_TOKEN" -X PUT http://localhost:3001/api/assets/1 \
  -F 'assetId=WH-0042' \
  -F 'category=Electronics'
```

Add `-F 'photo=@/path/to/replacement.jpg'` to replace the photograph. The API returns **200 OK** with the updated record. Its numeric ID, original creation timestamp, and entry source remain unchanged. A duplicate Asset ID returns **409 Conflict**. Replaced photographs are removed from storage.

### Delete a record

Open an asset and select **Delete**. The confirmation identifies the Asset ID and explains that the record and photograph will be permanently removed. **Cancel**, Escape, or closing the dialog leaves the asset unchanged. Only **Delete asset** submits the deletion.

```bash
curl -b "$COOKIE_FILE" -H "X-CSRF-Token: $CSRF_TOKEN" -X DELETE http://localhost:3001/api/assets/1
```

Successful deletion returns **204 No Content**. A missing record returns **404 Not Found**. API clients must obtain any needed confirmation before issuing a DELETE request; the interactive confirmation is provided by the dashboard.

### Search, category, pagination, and sort

```text
GET /api/assets?q=WH-&category=Equipment&page=1&limit=12&sort=newest
```

`q` is a case-insensitive partial Asset ID search. `category` is an exact category match. `limit` is 1–100, `page` starts at 1, and `sort` is `newest` or `oldest`. The response includes `items`, matching `total`, `page`, `limit`, `totalPages`, global `stats`, and category counts. No matches returns an empty list.

## Structured error handling

Every application-generated HTTP error uses the same JSON format, including authentication failures, multipart/JSON validation, missing routes and photographs, and unexpected server failures. Successful response bodies and HTTP statuses are unchanged.

```json
{
  "error": {
    "code": "ASSET_ID_EXISTS",
    "message": "An asset with this ID already exists.",
    "fields": {
      "assetId": "Choose a unique Asset ID."
    },
    "requestId": "3d0e99a4e4754bbf975b529d280226d4b"
  }
}
```

`code` is a stable machine-readable identifier. `message` is safe to display. `fields` maps request field names to correction messages and is empty for errors unrelated to inputs. `requestId` is generated by the server for that request; it also appears in the `X-Request-ID` response header. Successful requests include this header too. Error responses use `Cache-Control: no-store`.

| HTTP status | Error codes | Meaning |
| --- | --- | --- |
| 400 | `INVALID_ASSET_ID`, `INVALID_CATEGORY`, `INVALID_PHOTO`, `PHOTO_TOO_LARGE` | Fix the identified input or photograph |
| 401 | `AUTH_REQUIRED`, `SESSION_EXPIRED`, `CREDENTIALS_CHANGED` | Sign in again |
| 401 | `INVALID_CREDENTIALS` | Login username/password did not match; login form remains open |
| 403 | `INVALID_CSRF_TOKEN`, `INVALID_LOGIN_REQUEST` | Refresh the session or send the required request header |
| 404 | `ASSET_NOT_FOUND`, `ENDPOINT_NOT_FOUND`, `NOT_FOUND` | Record, endpoint, or photograph is missing |
| 405 | `METHOD_NOT_ALLOWED` | The route does not support that HTTP method |
| 409 | `ASSET_ID_EXISTS` | Another record uses this Asset ID |
| 422 | `VALIDATION_ERROR`, `INVALID_JSON` | Required fields/types/limits or JSON syntax are invalid |
| 429 | `LOGIN_RATE_LIMITED` | Wait before retrying login; `Retry-After` gives seconds |
| 500 | `ASSET_SAVE_FAILED`, `ASSET_UPDATE_FAILED`, `INTERNAL_ERROR` | Saving failed or an unexpected server error occurred |

FastAPI exception handlers in `server/errors.py` normalize domain errors, HTTP errors, and request validation errors. Authentication checks in middleware use the same formatter. Domain errors use `AppError(status, code, message, fields=...)`; new endpoints should use this class for expected failures. Unexpected exceptions return `INTERNAL_ERROR` with a generic message. Validation errors never echo submitted values or Pydantic exception context. The OpenAPI documentation describes the error envelope.

### Frontend behavior

The shared `api()` helper throws `ApiError`, which carries `status`, `code`, `message`, `fields`, `requestId`, and `retryAfter`. Network failures become `NETWORK_ERROR`; responses that cannot be parsed as JSON become `INVALID_RESPONSE`. These are client errors and may have no server request reference. Cancelled requests retain `AbortError` and are ignored by fetch effects.

Forms keep entered values after a failed save. Asset ID, category, photograph, and login field errors appear beside their inputs, with `aria-invalid` and `aria-describedby` for accessible feedback. The asset form focuses the first invalid control; changing a field clears its field error. A shared error notice shows the main message and request reference. Operators can correct inputs and resubmit. Delete failures keep the confirmation open so deletion can be retried explicitly; no write is retried automatically.

Dashboard and detail reads offer **Try again** after failures. Missing/expired session errors return to login and hide the dashboard; invalid login credentials stay on the login form. A failed logout leaves the operator informed so they can retry. A React error boundary catches component rendering failures and shows a **Reload page** fallback. Rendering diagnostics go to the browser console and have no API request ID; asynchronous API failures are handled separately by the helper and components.

### Diagnosing a failure

Ask the operator for the displayed **Request reference**, then search the FastAPI process logs for `request_id=<that reference>`. Expected errors log the request ID, method, path, status, and code. Server failures additionally log the exception traceback. The logger does not attach request bodies, cookies, passwords, or query strings as log fields. HTTP responses never expose unexpected exception messages or tracebacks.

Uvicorn writes these diagnostics to its process output. For local troubleshooting, you can capture them with:

```bash
python -m uvicorn server.app:app --host 0.0.0.0 --port 3001 > warehouse.log 2>&1
```

Protect server logs as operational data. A request rejected by a reverse proxy before reaching FastAPI may have a different response format; React handles non-JSON responses with `INVALID_RESPONSE`.

## Future automated data collection

Automation does not need to interact with React. A camera, scanner service, or another warehouse system can send the same multipart request with `source=automated`. The database and dashboard already retain and display this source. Clients supply the Asset ID, category, and photograph; the server remains responsible for creation timestamps.

A runnable standard-library Python example is included:

```bash
python scripts/submit_asset.py \
  --url http://192.168.1.50:3001 \
  --id AUTO-0042 \
  --category Equipment \
  --photo /path/to/captured.jpg
```

The Python scripts prompt for credentials and handle the session cookie and CSRF token. Unattended clients can read credentials from `WAREHOUSE_USERNAME` and `WAREHOUSE_PASSWORD` environment variables; provision a separate account and protect those values.

Treat a duplicate response as a conflict to inspect; this prototype records each Asset ID once. A larger automated system could add authenticated device identities, an external event ID for retry deduplication, a separate capture timestamp, and a job queue without replacing the dashboard. PostgreSQL and shared image storage would be the next steps if deployment grows beyond a single warehouse server.

## Storage and backups

Default persistent files:

```text
data/
  assets.sqlite
  assets.sqlite-wal   # may exist while running
  assets.sqlite-shm   # may exist while running
  uploads/
    <uuid>.jpg
```

Set `DATA_DIR` to an absolute storage path to relocate them:

```bash
DATA_DIR=/path/to/warehouse-data python -m uvicorn server.app:app --host 0.0.0.0 --port 3001
```

On PowerShell: `$env:DATA_DIR = 'C:\warehouse-data'` before starting Uvicorn. `.env.example` documents the variable; the application does not automatically load `.env` files.

For a simple consistent backup, **stop the server, copy the entire data directory, then restart it**. Preserve both the database and uploads. Restore by stopping the server and placing the backed-up directory at `DATA_DIR`. Do not copy only the main SQLite file while WAL writes are active.

## Verification

```bash
source .venv/bin/activate
python -m pip install -r requirements-dev.txt
python -m pytest -q
npm run test:client
npm run build
npm run format:check
```

The 56 API tests cover creation, automatic timestamps, photograph retrieval and resizing, unsupported/corrupt/oversized images, validation, duplicate and concurrent IDs, search literal handling, category filters, pagination, sorting, automated sources, persistence across app restart, API documentation, missing records, login failures and throttling, session expiration/rotation/revocation, password resets, hosted account bootstrap and restart persistence, CSRF rejection, protected photographs, editing without changing creation timestamps, photograph replacement and cleanup, deletion, concurrent edit/delete requests, structured error contracts, safe validation messages, request IDs, correlated tracebacks, and OpenAPI error schemas. Client checks cover network/JSON failures, error metadata, CSRF headers, expired-session events, aborted requests, and empty success responses. Browser checks exercise field feedback, retained form data, retries, authentication, rendering fallback recovery, and mobile layout. GitHub Actions also builds the deployment image and checks frontend/bundle serving, the assigned port, health, and authentication using an isolated container.

## Project layout

```text
client/src/
  main.jsx                 Dashboard, search, filters, grid/list views
  components/              Asset/login forms, details, dialogs, error notices/boundary
  lib.js                   ApiError, session/CSRF handling, timestamp formatting
  styles.css               Responsive dashboard styling
server/
  app.py                   FastAPI routes, image validation, static serving
  database.py              SQLite schema, connections, serialization
  auth.py                  Password hashing, sessions, login/logout
  manage.py                Operator account creation and password reset
  errors.py                Error contract, exception handlers, request logs
scripts/
  seed.py                  Optional demonstration records via the API
  submit_asset.py          Example automated Python client
  generate_demo_images.py  Reproducible offline demo illustrations
  browser-check.mjs        Browser workflow checks
  client-errors-check.mjs  API helper verification
  container-check.py       Deployment image smoke check
tests/                    API, persistence, and authentication tests
docs/demo/                Bundled demo illustrations
screenshots/              Dashboard, form, detail, and mobile images
```
