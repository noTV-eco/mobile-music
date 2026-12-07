# noemt Music Mobile (`dev.noemt.noemt_music`)

Dedicated Flutter mobile app (Android & iOS, adaptive phone & tablet layouts) for **noTV Music** with Apple Music catalog search/library, live audio streaming, background playback, synced karaoke lyrics, and local notifications.

- **Package ID**: `dev.noemt.noemt_music`
- **Runtime**: Flutter (`material_ui`)
- **Requires**: `sso`, `music`, `design`

## Features

- **Adaptive Phone & Tablet UI**: Compact mini-player on phones; split library/now-playing & live lyric view on tablets.
- **Background Audio & Notifications**: Plays `music` (`media.noemt.dev`) audio streams continuously with lock-screen media controls and `flutter_local_notifications`.
- **Synced Lyrics & Mixes**: Fetches word/line-synced lyrics and Apple catalog mixes via `music`.

## Hooking & Auth

- **SSO Login**: Authenticates against `https://account.noemt.dev` (`noemt_sso`) and consumes `https://media.noemt.dev/app/api/*`.

## Build & Verify

```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --debug
flutter build ios --no-codesign
```

The app follows the signed-in account language (English/German) and falls back to
its device language at login. Browse and library collections open a track list;
long-press a catalog item for queue and library actions. The player has separate
phone tabs so controls, lyrics and queue remain usable on short displays.

Live state reconnects automatically, with polling while disconnected. Local audio
uses native authenticated HTTPS headers and opens a fresh stream after playback
jumps. Household handoff uses the receiving device's acknowledgement; guest party
controls use the existing Aux API. These flows require a valid account and running
music backend.

Verification: `flutter analyze`, `flutter test`, and
`ANDROID_HOME=/opt/android-sdk flutter build apk --release`. The release build
currently uses this scaffold's debug signing configuration. Lock-screen controls,
background survival, audible lyric timing and iOS builds still require real-device
verification; an APK build alone does not establish those behaviors.
