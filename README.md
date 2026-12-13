# QueueZero
Join virtual queues, see live waiting times and compare nearby places.

Flutter, Provider, Supabase (Auth, Postgres, Realtime, Storage, Edge Functions), Firebase Cloud Messaging, OpenStreetMap Overpass API.

## Features
- Email sign-up and sign-in
- Nearby places from a live API, with type and distance filters, sorted by waiting + walking time
- Join or leave a queue and watch your position change in real time
- Business owners set the minutes per customer, serve the next customer and upload a photo
- Push notifications when your turn is near, also while the app is closed (Android)
- A live notification with your position while you wait, which keeps working without Google services
- In-app updates (Android)
- Clear messages with Retry for offline, slow and busy-server cases

## Structure
| Path | Contents |
|---|---|
| `lib/models` | Typed data (`Place.fromJson`) |
| `lib/services` | Places API, Supabase database and storage, notifications |
| `lib/providers` | App state |
| `lib/screens` | Login, Home, Place, Business |
| `lib/widgets` | Shared UI |
| `supabase/schema.sql` | Tables, Row Level Security, live updates, photo bucket |
| `supabase/push.sql` | Phone tokens and the trigger that starts a push |
| `supabase/functions/queuezero` | Server code that sends the push through FCM |
| `test` | Unit tests for the places API |

## Setup with your own Supabase project
1. Create a free project and run `supabase/schema.sql` once in the SQL Editor.
2. Put the Project URL and the publishable key in `lib/config.dart`. Both are public. Never use a secret key in the app.

### Push notifications
1. Create a free Firebase project, add an Android app with the package name `com.example.queue_zero_app`, and put its `google-services.json` in `android/app/`. This file is not secret.
2. Put your Project URL in `supabase/push.sql` and run it once.
3. Deploy `supabase/functions/queuezero` with "Verify JWT" turned off.
4. In Firebase, generate a service account key and save the whole JSON as the Edge Function secret `FIREBASE_SERVICE_ACCOUNT`. Never commit this key.

## Try it
- Android: [download the APK](https://raw.githubusercontent.com/eyadelalkamy-oss/queuezero/apk/QueueZero.apk). Later versions install from the Update button in the app.
- iPhone and computers: https://eyadelalkamy-oss.github.io/queuezero/

## Run
```
flutter pub get
flutter test
flutter run
flutter build apk --release --target-platform android-arm,android-arm64
```
The APK is written to `build/app/outputs/flutter-apk/app-release.apk`.

## Limitations
- Any user can claim an unclaimed business; there is no verification.
- The web version has no notifications, and Android blocks them for a force-stopped app.
- A free Supabase project pauses after a week without use. Resume it from the dashboard.
