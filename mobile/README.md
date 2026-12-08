# Zee Links Warehouse — Flutter Android

A native Flutter client for **https://zeelinks-warehouse.up.railway.app**. It reproduces the React dashboard’s Zee Links logo, DM Sans font, blue/white/gray palette, summary cards, asset grid/list, filters, form dialogs, record details, and deletion confirmation. Android’s status bar, keyboard, camera/gallery picker, and system back navigation remain native.

## Features

- Sign in with the same operator account used on the website; there are no separate mobile credentials.
- Compact branded header with an account menu, an Add asset floating action button, and summary/filter layouts that adapt to phone width and enlarged system text.
- Restore a valid session after restarting the app, and sign out through the backend.
- Search by Asset ID with the same 250 ms debounce, category filtering, newest/oldest sorting, and 12-record pagination.
- Grid/list views, server-generated UTC creation timestamps displayed in the device’s local time, and record details.
- Create or edit records, including custom categories and optional photograph replacement.
- Select a JPG/PNG/WebP photograph from the gallery or use the Android camera. The backend validates and normalizes photographs; uploads are limited to 8 MB.
- View authenticated photographs and open a full-screen zoomable viewer.
- Confirm deletion of the identified asset; Cancel and system back do not delete. Failed deletion remains open for an explicit retry.
- Structured API errors with field feedback and request references; network retries and expired-session return to login.
- Pull to refresh, loading/empty/error states, keyboard scrolling, and a responsive layout for phones/tablets.

The application talks directly to the existing REST API. It does not embed the React website or require changes to the backend. The official logo and font are bundled so branding does not depend on a separate website request.

## Run

Install Flutter **3.50 or newer** (Dart 3.14 or newer), **JDK 21**, and an Android SDK, then connect an Android device with USB debugging enabled or start an emulator. Set `JAVA_HOME` to JDK 21 (the Android lint tooling requires Java 21), or configure Flutter with `flutter config --jdk-dir=/path/to/jdk-21`:

```bash
cd mobile
flutter pub get
flutter run
```

The default backend is already the Railway URL. To use another server when building:

```bash
flutter run --dart-define=API_BASE_URL=https://your-server.example
```

Local HTTP development requires a debug build, which permits cleartext traffic; release builds use HTTPS. For an Android emulator, use `http://10.0.2.2:3001` to reach a backend running on the host computer.

## Build an APK

Requires Android 7.0 (API 24) or newer on the phone. For a prebuilt APK, open the latest successful [Android build](https://github.com/shammadahmed/zeelinks-warehouse/actions/workflows/android.yml), download the `zeelinks-warehouse-android` artifact, and extract `build/app/outputs/flutter-apk/app-release.apk`. Transfer that APK to your phone to install it.

```bash
cd mobile
flutter pub get
flutter build apk --release
```

The APK is generated at `build/app/outputs/flutter-apk/app-release.apk`. To install on a connected device:

```bash
flutter install --release
```

This prototype uses the development signing key for its installable APK. Configure a private release signing key before publishing to an app store. Android application ID: `com.zeelinks.warehouse`.

Android updates require the same signing key. CI caches its development key for subsequent builds; local builds use the local Android debug key. Switching between local and CI APKs, or installing over an older CI build made before key caching, requires uninstalling the existing app first and signing in again. Asset records are stored on the backend.

## Authentication and photographs

`POST /api/auth/login` sends the same JSON credentials and `X-Warehouse-Request: true` header as React. The app extracts the `warehouse_session` cookie and saves it with its expiry in Android encrypted secure storage. Passwords and CSRF tokens are not persisted. On startup, `GET /api/auth/me` validates the cookie and reacquires the CSRF token.

All asset requests include the session cookie, and mutations include `X-CSRF-Token`. Photograph downloads use that same authenticated API client, restrict URLs to the backend’s `/uploads/` path, and disable redirects. They are cached in memory only, with a bounded cache cleared on logout or expiry. Opening a photograph uses an in-app viewer so authenticated images do not depend on a browser’s separate cookies.

Logout calls the backend before clearing local credentials. A network failure keeps the session available for retry. A server 401 clears the saved session, closes asset dialogs, and returns to login. The server controls session expiry and account permissions. Creating/resetting accounts is documented in the repository’s main README.

## Error handling

The API client preserves `code`, `message`, `fields`, `requestId`, status, and `Retry-After` from the backend’s structured error envelope. Forms retain their entered values after failures and show field messages. Error notices expose the request reference for server-log lookup. Network errors and non-JSON responses have readable fallbacks. No mutation is automatically retried.

The UI avoids applying stale search responses, preserves the original timestamp when editing, and refreshes the dashboard after changes. Flutter rendering failures show a reload fallback. Camera/gallery cancellation does not discard the form, and Android image-picker recovery is attempted when reopening a form after system activity recreation.

## Verification

```bash
cd mobile
flutter analyze
flutter test
flutter build apk --release
```

API tests cover session persistence/revocation, authentication headers, multipart creation/editing, search/pagination parameters, field errors, network/JSON failures, authenticated photograph fetching, and 204 responses. Widget tests exercise login, dashboard states, small screens, details, and deletion confirmation.

To exercise the complete native API client against a temporary instance of the repository's FastAPI backend (without changing Railway data), install the root Python requirements and run from the repository root:

```bash
python scripts/check_mobile_backend.py
```

This verifies login, multipart creation, authenticated photographs, searching, duplicate-ID errors, editing with and without a replacement photograph, deletion, and logout. GitHub Actions runs these checks and publishes an APK artifact. A connected device or emulator is still needed to verify Android camera/gallery and secure-storage behavior on a device.

## Screen previews

These Flutter widget renders use fixture records and demonstrate the native phone layout.

<img src="screenshots/login.png" alt="Android login" width="260" /> <img src="screenshots/dashboard.png" alt="Android warehouse dashboard" width="260" />

<img src="screenshots/asset-detail.png" alt="Android asset details" width="260" /> <img src="screenshots/asset-form.png" alt="Android edit asset form" width="260" />

## Layout

```text
lib/
  main.dart               App, session restoration, expired-session navigation
  data/api.dart           REST client, secure sessions, structured errors
  data/models.dart        Asset/page/category models
  ui/common.dart          Shared theme, logo, errors, photographs, dialog frame
  ui/login.dart           Operator login
  ui/dashboard.dart       Search, filters, grid/list, pagination, summary
  ui/asset_dialogs.dart    Create/edit, detail/zoom viewer, confirmed deletion
assets/                   Official logo, DM Sans and Lucide fonts, licenses
android/                  Android packaging and permissions
```
