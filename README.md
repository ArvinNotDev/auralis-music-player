# Auralis

Auralis is a local-first music player for personal music collections. Core
playback and library data are intended to remain on the user's device, with no
account or streaming service required.

## Status

The project is under active development. This initial scaffold targets Android
and Windows; library import, playback, and packaged builds are not yet ready for
end users.

## Development

Requirements: Flutter stable with Dart 3.14 or newer. Android builds require an
Android SDK. Windows builds require Visual Studio with the **Desktop
development with C++** workload.

```sh
flutter pub get
flutter run -d windows
flutter run -d <android-device-id>
```

## Project layout

- `lib/` — Flutter application source
- `android/` — Android host application
- `windows/` — Windows host application
- `docs/architecture.md` — intended application boundaries

## License

MIT. See [LICENSE](LICENSE).
