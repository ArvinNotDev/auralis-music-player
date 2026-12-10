import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:audio_service/audio_service.dart';

import '../app/auralis_theme.dart';
import '../app/strings.dart';
import '../music/app_controller.dart';
import '../music/library_store.dart';
import '../music/picked_file.dart';
import 'audio_effects.dart';
import 'lyrics.dart';
import 'components.dart';
import 'import_music.dart';
import 'player.dart';

Future<void> openSettings(BuildContext context, AppController app) =>
    present<void>(context, SettingsPage(app: app));

class SettingsPage extends StatelessWidget {
  const SettingsPage({required this.app, super.key});
  final AppController app;

  Future<void> _language(BuildContext context) async {
    final selection = await options(context, context.t('Language'), [
      (
        value: 0,
        label: context.t('Device language'),
        icon: Icons.smartphone_rounded,
        selected: app.preferPersian == null,
      ),
      (
        value: 1,
        label: 'English',
        icon: Icons.language_rounded,
        selected: app.preferPersian == false,
      ),
      (
        value: 2,
        label: 'فارسی',
        icon: Icons.language_rounded,
        selected: app.preferPersian == true,
      ),
    ]);
    if (context.mounted && selection != null) {
      await attempt(
        context,
        () => app.setLanguage(selection == 0 ? null : selection == 2),
      );
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: app,
    builder: (context, _) => DetailPage(
      title: context.t('Settings'),
      child: ListView(
        padding: pageInsets,
        children: [
          SectionTitle(context.t('Appearance')),
          _group([
            _setting(
              context,
              Icons.palette_outlined,
              'Theme',
              context.t(app.themePreset.label),
              () => present<void>(context, _ThemeGallery(app: app)),
            ),
            SwitchListTile(
              secondary: const Icon(Icons.blur_on_rounded),
              title: Text(context.t('Glass blur')),
              subtitle: Text(
                context.t('Turn off backdrop blur for a lighter interface.'),
              ),
              value: app.glassEffects,
              onChanged: (enabled) =>
                  attempt(context, () => app.setGlassEffects(enabled)),
            ),
            _setting(
              context,
              Icons.language_rounded,
              'Language',
              context.t(switch (app.preferPersian) {
                null => 'Device language',
                true => 'Persian',
                false => 'English',
              }),
              () => _language(context),
            ),
          ]),
          const SizedBox(height: 10),
          SectionTitle(context.t('Playback')),
          _group([
            StreamBuilder<double>(
              stream: app.playback.player.speedStream,
              initialData: app.playback.player.speed,
              builder: (context, speed) => _setting(
                context,
                Icons.speed_rounded,
                'Playback speed',
                speedLabel(context, speed.data ?? 1),
                () => openSpeed(context, app),
              ),
            ),
          ]),
          const SizedBox(height: 10),
          SectionTitle(context.t('Library')),
          _group([
            _setting(
              context,
              Icons.library_add_outlined,
              'Import music',
              '${context.t('Choose files')} · ${context.t('Choose a folder')}',
              () => openImport(context, app),
            ),
            _setting(
              context,
              Icons.backup_outlined,
              'Backup & restore',
              context.t('Playlists, favorites, play counts and lyrics'),
              () => present<void>(context, _BackupRestorePage(app: app)),
            ),
          ]),
          const SizedBox(height: 10),
          SectionTitle(context.t('Audio')),
          _group([
            _setting(
              context,
              Icons.equalizer_rounded,
              'Audio effects',
              context.t('Android equalizer and sound presets'),
              () => openAudioEffects(context, app),
            ),
            StreamBuilder<MediaItem?>(
              stream: app.playback.mediaItem,
              initialData: app.playback.mediaItem.value,
              builder: (context, snapshot) => _setting(
                context,
                Icons.lyrics_outlined,
                'Lyrics',
                context.t(
                  snapshot.data == null
                      ? 'Start playback to find or edit lyrics.'
                      : 'Online and synced LRC lyrics',
                ),
                snapshot.data == null
                    ? null
                    : () => openLyrics(context, app, snapshot.data!),
              ),
            ),
          ]),
          const SizedBox(height: 10),
          SectionTitle(context.t('About Auralis')),
          _group([
            _setting(
              context,
              Icons.graphic_eq_rounded,
              'Auralis',
              context.t('An offline player for your local music collection.'),
            ),
            _setting(
              context,
              Icons.article_outlined,
              'Open-source licenses',
              null,
              () => present<void>(context, const _Licenses()),
            ),
          ]),
        ],
      ),
    ),
  );

  Widget _group(List<Widget> items) => Glass(
    radius: 23,
    blur: false,
    elevation: false,
    child: Column(
      children: [
        for (final (index, item) in items.indexed) ...[
          if (index != 0) const Divider(indent: 18, endIndent: 18),
          item,
        ],
      ],
    ),
  );

  Widget _setting(
    BuildContext context,
    IconData icon,
    String title,
    String? detail, [
    VoidCallback? action,
  ]) => ListTile(
    leading: Icon(
      icon,
      color: action == null
          ? context.colors.onSurfaceVariant
          : context.colors.primary,
    ),
    title: Text(context.t(title)),
    subtitle: detail == null ? null : Text(detail, style: context.muted),
    trailing: action == null
        ? null
        : Icon(
            context.persian
                ? Icons.chevron_left_rounded
                : Icons.chevron_right_rounded,
          ),
    onTap: action,
  );
}

class _BackupRestorePage extends StatefulWidget {
  const _BackupRestorePage({required this.app});
  final AppController app;

  @override
  State<_BackupRestorePage> createState() => _BackupRestorePageState();
}

class _BackupRestorePageState extends State<_BackupRestorePage> {
  bool _busy = false;

  Future<void> _export() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final bytes = await widget.app.library.exportBackup();
      if (!mounted) return;
      final path = await FilePicker.saveFile(
        dialogTitle: context.t('Export library backup'),
        fileName: 'auralis-backup.json',
        type: FileType.custom,
        allowedExtensions: const ['json'],
        bytes: bytes,
      );
      if (mounted && path != null) {
        feedback(context, context.t('Backup exported'));
      }
    } on Exception {
      if (mounted) {
        feedback(context, context.t('Backup could not be exported'));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restore() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final selection = await FilePicker.pickFiles(
        dialogTitle: context.t('Choose an Auralis backup'),
        type: FileType.custom,
        allowedExtensions: const ['json'],
        allowMultiple: false,
        withData: false,
        withReadStream: true,
      );
      if (!mounted || selection == null) return;
      final bytes = await readPickedFile(
        selection.files.single,
        maxBytes: LibraryStore.maxBackupBytes,
      );
      if (!mounted) return;
      final confirmed = await confirm(
        context,
        context.t('Restore this backup?'),
        context.t(
          'Restored playlists replace playlists with the same ID. Music files are not copied; missing songs will reconnect when they are found in your library.',
        ),
        context.t('Restore'),
      );
      if (!mounted || !confirmed) return;
      final count = await widget.app.library.importBackup(bytes);
      await widget.app.load();
      if (mounted) {
        feedback(
          context,
          '${context.t('Backup restored')} · ${context.count(count, 'playlists')}',
        );
      }
    } on PickedFileTooLarge {
      if (mounted)
        feedback(context, context.t('The backup file is too large.'));
    } on FormatException {
      if (mounted)
        feedback(
          context,
          context.t('This file is not a valid Auralis backup.'),
        );
    } on Exception {
      if (mounted) feedback(context, context.t('Backup could not be restored'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => DetailPage(
    title: context.t('Backup & restore'),
    child: ListView(
      padding: pageInsets,
      children: [
        BlankState(
          icon: Icons.backup_rounded,
          title: context.t('Take your library with you'),
          detail: context.t(
            'Backups include playlists, favorites, listening counts and saved lyrics. Your audio files stay on the device.',
          ),
        ),
        const SizedBox(height: 14),
        Glass(
          blur: false,
          elevation: false,
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.file_upload_outlined),
                title: Text(context.t('Export backup')),
                subtitle: Text(context.t('Save a portable Auralis JSON file')),
                trailing: const Icon(Icons.chevron_right_rounded),
                enabled: !_busy,
                onTap: _busy ? null : _export,
              ),
              const Divider(indent: 18, endIndent: 18),
              ListTile(
                leading: const Icon(Icons.file_download_outlined),
                title: Text(context.t('Restore backup')),
                subtitle: Text(context.t('Import an Auralis backup file')),
                trailing: const Icon(Icons.chevron_right_rounded),
                enabled: !_busy,
                onTap: _busy ? null : _restore,
              ),
            ],
          ),
        ),
        if (_busy) ...[
          const SizedBox(height: 18),
          const Center(child: CircularProgressIndicator()),
        ],
      ],
    ),
  );
}

class _ThemeGallery extends StatelessWidget {
  const _ThemeGallery({required this.app});
  final AppController app;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: app,
    builder: (context, _) => DetailPage(
      title: context.t('Theme'),
      child: ListView(
        padding: pageInsets,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 15),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.t('Make it yours'),
                  style: context.type.headlineLarge,
                ),
                const SizedBox(height: 6),
                Text(
                  context.t('Choose a color world for your music.'),
                  style: context.muted,
                ),
              ],
            ),
          ),
          for (final preset in ThemePreset.values)
            Padding(
              padding: const EdgeInsets.only(bottom: 11),
              child: _Preview(
                preset: preset,
                selected: preset == app.themePreset,
                onSelect: () => attempt(context, () => app.setTheme(preset)),
              ),
            ),
        ],
      ),
    ),
  );
}

class _Preview extends StatelessWidget {
  const _Preview({
    required this.preset,
    required this.selected,
    required this.onSelect,
  });
  final ThemePreset preset;
  final bool selected;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    child: Material(
      color: preset.background,
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onSelect,
        child: AnimatedContainer(
          duration: gentle,
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [preset.surface, preset.background],
            ),
            border: Border.all(
              color: selected
                  ? preset.accent
                  : preset.mutedForeground.withValues(alpha: .27),
              width: selected ? 2 : 1,
            ),
          ),
          child: Row(
            children: [
              SizedBox(width: 87, child: _MiniPreview(preset: preset)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.t(preset.label),
                      style: context.type.titleLarge?.copyWith(
                        color: preset.foreground,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      context.t(preset.description),
                      style: context.type.bodySmall?.copyWith(
                        color: preset.mutedForeground,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        for (final color in [
                          preset.accent,
                          preset.secondaryAccent,
                          preset.raisedSurface,
                        ])
                          Padding(
                            padding: const EdgeInsetsDirectional.only(end: 5),
                            child: Container(
                              width: 12,
                              height: 12,
                              decoration: BoxDecoration(
                                color: color,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: preset.mutedForeground.withValues(
                                    alpha: .4,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 5),
              AnimatedSwitcher(
                duration: gentle,
                child: Icon(
                  selected
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked_rounded,
                  key: ValueKey(selected),
                  size: 21,
                  color: selected ? preset.accent : preset.mutedForeground,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _MiniPreview extends StatelessWidget {
  const _MiniPreview({required this.preset});
  final ThemePreset preset;
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      padding: const EdgeInsets.all(7),
      decoration: BoxDecoration(
        color: preset.background,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(
          color: preset.mutedForeground.withValues(alpha: .22),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            context.t('Auralis'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: preset.foreground,
              fontSize: 10,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 5),
          Container(
            height: 38,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(7),
              gradient: LinearGradient(
                colors: [
                  preset.raisedSurface,
                  preset.accent.withValues(alpha: .35),
                ],
              ),
            ),
            child: Icon(Icons.album_rounded, size: 23, color: preset.accent),
          ),
          const SizedBox(height: 5),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
            decoration: BoxDecoration(
              color: preset.raisedSurface,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Container(
                      width: 25,
                      height: 3,
                      decoration: BoxDecoration(
                        color: preset.foreground.withValues(alpha: .67),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                ),
                Icon(
                  Icons.play_circle_fill_rounded,
                  size: 14,
                  color: preset.accent,
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _Licenses extends StatefulWidget {
  const _Licenses();
  @override
  State<_Licenses> createState() => _LicensesState();
}

class _LicensesState extends State<_Licenses> {
  late final Future<Map<String, List<LicenseEntry>>> _entries = _read();
  Future<Map<String, List<LicenseEntry>>> _read() async {
    final result = <String, List<LicenseEntry>>{};
    await for (final entry in LicenseRegistry.licenses) {
      for (final package in entry.packages) {
        (result[package] ??= []).add(entry);
      }
    }
    return result;
  }

  @override
  Widget build(BuildContext context) => DetailPage(
    title: context.t('Open-source licenses'),
    child: FutureBuilder<Map<String, List<LicenseEntry>>>(
      future: _entries,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: Text(context.t('Something went wrong. Please try again.')),
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final entries = snapshot.data!;
        final packages = entries.keys.toList()..sort();
        return ListView.builder(
          padding: pageInsets,
          itemCount: packages.length,
          itemBuilder: (context, index) {
            final package = packages[index];
            return ListTile(
              title: Text(package),
              onTap: () => present<void>(
                context,
                DetailPage(
                  title: package,
                  child: ListView(
                    padding: pageInsets,
                    children: [
                      for (final entry in entries[package]!)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 18),
                          child: SelectableText(
                            entry.paragraphs
                                .map((paragraph) => paragraph.text)
                                .join('\n\n'),
                            textDirection: TextDirection.ltr,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    ),
  );
}
