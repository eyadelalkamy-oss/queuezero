# QueueZero
Join virtual queues, see live waiting times and compare nearby places.

Flutter, Provider, Supabase (Auth, Postgres, Realtime, Storage), OpenStreetMap Overpass API.

## Features
- Email sign-up and sign-in
- Nearby places from a live API, with type and distance filters, sorted by waiting + walking time
- Join or leave a queue and watch your position change in real time
- Business owners set the minutes per customer, serve the next customer and upload a photo
- A phone notification when your turn is near, while the app is running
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
| `test` | Unit tests for the places API |

## Setup with your own Supabase project
1. Create a free project and run `supabase/schema.sql` once in the SQL Editor.
2. Put the Project URL and the publishable key in `lib/config.dart`. Both are public. Never use a secret key in the app.

## Try it
- Android: download the APK from [Releases](https://github.com/eyadelalkamy-oss/queuezero/releases)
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
- No notifications are delivered while the app is closed, or in the web version.
- A free Supabase project pauses after a week without use. Resume it from the dashboard.
