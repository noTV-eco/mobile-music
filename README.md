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
