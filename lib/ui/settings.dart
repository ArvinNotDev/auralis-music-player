import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'theme_customizer.dart';
import '../app/strings.dart';
import '../music/app_controller.dart';
import '../music/library_store.dart';
import '../music/picked_file.dart';
import 'audio_effects.dart';
import 'components.dart';
import 'import_music.dart';
import 'player.dart';

const MethodChannel _externalLinksChannel = MethodChannel(
  'dev.auralis.auralis/external_links',
);

Future<void> openSettings(BuildContext context, AppController app) =>
    present<void>(context, SettingsPage(app: app));

class SettingsPage extends StatelessWidget {
  const SettingsPage({required this.app, super.key});
  final AppController app;

  Future<void> _openDeveloperProfile(BuildContext context) async {
    try {
      await _externalLinksChannel.invokeMethod<void>('openDeveloperProfile');
    } on Exception {
      if (context.mounted) {
        feedback(context, context.t('Could not open the GitHub profile.'));
      }
    }
  }

  Future<void> _background(BuildContext context) async {
    final hasBackground = app.backgroundImagePath != null;
    final choice = await options(context, context.t('App background'), [
      (
        value: 'choose',
        label: context.t(
          hasBackground ? 'Change background image' : 'Choose background image',
        ),
        icon: Icons.wallpaper_rounded,
        selected: false,
      ),
      if (hasBackground)
        (
          value: 'remove',
          label: context.t('Remove background image'),
          icon: Icons.delete_outline_rounded,
          selected: false,
        ),
    ]);
    if (!context.mounted || choice == null) return;
    if (choice == 'remove') {
      await attempt(context, app.clearCustomBackground);
      return;
    }
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['jpg', 'jpeg', 'png', 'webp'],
      allowMultiple: false,
    );
    if (!context.mounted || files.isEmpty) return;
    final path = files.first.path;
    if (path == null) {
      feedback(context, context.t('The selected image could not be opened.'));
      return;
    }
    await attempt(
      context,
      () => app.setCustomBackground(path),
      error: 'Could not set the background image.',
    );
  }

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
              context.t(app.currentTheme.name),
              () => present<void>(context, ThemeGalleryPage(app: app)),
            ),
            SwitchListTile(
              secondary: const Icon(Icons.blur_on_rounded),
              title: Text(context.t('Glass blur')),
              subtitle: Text(
                context.t('Turn off backdrop blur for a lighter interface.'),
              ),
              value: app.glassBlurEnabled,
              onChanged: (enabled) =>
                  attempt(context, () => app.setGlassBlurEnabled(enabled)),
            ),
            _setting(
              context,
              Icons.wallpaper_rounded,
              'App background',
              context.t(
                app.backgroundImagePath == null
                    ? 'Set a photo for the app background'
                    : 'Custom image active',
              ),
              () => _background(context),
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
          const SizedBox(height: 10),
          SectionTitle(context.t('Developer')),
          _group([
            ListTile(
              leading: Icon(Icons.code_rounded, color: context.colors.primary),
              title: const Text('ArvinNotDev on GitHub'),
              subtitle: Text(
                context.t(
                  'Explore more projects and updates from the developer.',
                ),
                style: context.muted,
              ),
              trailing: const Icon(Icons.open_in_new_rounded),
              onTap: () => _openDeveloperProfile(context),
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
          if (index != 0) const Divider(height: 1, indent: 18, endIndent: 18),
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
    leading: CircleAvatar(
      radius: 19,
      backgroundColor: context.colors.primary.withValues(alpha: .09),
      foregroundColor: action == null
          ? context.colors.onSurfaceVariant
          : context.colors.primary,
      child: Icon(icon, size: 21),
    ),
    title: Text(
      context.t(title),
      style: context.type.titleMedium?.copyWith(fontWeight: FontWeight.w600),
    ),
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

  bool _exporting = false;
  Future<void> _export() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _exporting = true;
    });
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
    setState(() {
      _busy = true;
      _exporting = false;
    });
    try {
      final selection = await FilePicker.pickFile(
        dialogTitle: context.t('Choose an Auralis backup'),
        type: FileType.custom,
        allowedExtensions: const ['json'],
      );
      if (!mounted || selection == null) return;
      final bytes = await readPickedFile(
        selection,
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
                trailing: _busy && _exporting
                    ? const SizedBox.square(
                        dimension: 22,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.arrow_forward_rounded),
                enabled: !_busy,
                onTap: _busy ? null : _export,
              ),
              const Divider(indent: 18, endIndent: 18),
              ListTile(
                leading: const Icon(Icons.file_download_outlined),
                title: Text(context.t('Restore backup')),
                subtitle: Text(context.t('Import an Auralis backup file')),
                trailing: _busy && !_exporting
                    ? const SizedBox.square(
                        dimension: 22,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.arrow_forward_rounded),
                enabled: !_busy,
                onTap: _busy ? null : _restore,
              ),
            ],
          ),
        ),
      ],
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
