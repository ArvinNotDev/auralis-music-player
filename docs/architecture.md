# Architecture

Auralis is a local-first Flutter application. Platform APIs belong behind
services so the library and presentation layers do not depend on a specific
audio or storage plugin.

Planned boundaries:

- **Presentation**: adaptive desktop and mobile screens, navigation, themes,
  and accessibility.
- **Library**: track, album, artist, playlist, and scan models plus use cases.
- **Playback**: a platform adapter that exposes queue and transport state to the
  rest of the application.
- **Storage**: local database, preferences, artwork cache, and migration logic.
- **Platform**: Android media session and Windows media controls.

The current repository is an initial scaffold. These boundaries will be filled
as their implementations are added; this document does not claim those
capabilities are already available.
