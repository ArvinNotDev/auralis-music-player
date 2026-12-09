# Architecture

Auralis is an Android-only, local-first Flutter application. Android playback
and storage integrations are isolated in the music services, while the app
controller connects them to the presentation layer.

Planned boundaries:

- **Presentation**: Android navigation, library screens, player, and appearance.
- **Themes**: four centralized palettes that create complete Material themes;
  `SharedPreferences` persists the selected preset across launches.
- **Library**: track metadata, playlists, favorites, and artwork indexed in
  SQLite.
- **Playback**: `just_audio` supplies audio playback and `audio_service` exposes
  queue and transport state through Android's media session.
- **Storage**: SQLite library data, user preferences, and cached artwork.

The project supports Android as its only release platform. Keep new platform
integrations behind the existing playback and library service boundaries.
