import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app/graphic_mode.dart';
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
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['jpg', 'jpeg', 'png', 'webp'],
    );
    if (!context.mounted || file == null) return;
    final path = file.path;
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

  Widget _graphicModePicker(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.t('Graphics mode'),
          style: context.type.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        for (final mode in GraphicMode.values)
          _graphicModeOption(context, mode),
      ],
    ),
  );

  Widget _graphicModeOption(BuildContext context, GraphicMode mode) {
    final selected = app.graphicMode == mode;
    final (title, description) = switch (mode) {
      GraphicMode.lite => (
        'Lite',
        'A crisp, lightweight look with smooth interactions.',
      ),
      GraphicMode.medium => (
        'Medium',
        'Gentle blur on the Dock and MiniPlayer only.',
      ),
      GraphicMode.liquidGlass => (
        'Liquid Glass',
        'Translucent glass, soft reflections, and depth throughout.',
      ),
    };
    final colors = context.colors;
    final radius = BorderRadius.circular(17);
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : gentle;

    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: radius,
          onTap: selected
              ? null
              : () => attempt(context, () => app.setGraphicMode(mode)),
          child: AnimatedContainer(
            duration: duration,
            curve: Curves.easeInOutCubic,
            padding: const EdgeInsetsDirectional.fromSTEB(12, 11, 12, 11),
            decoration: BoxDecoration(
              color: selected
                  ? colors.primary.withValues(alpha: .10)
                  : colors.surface.withValues(alpha: .32),
              borderRadius: radius,
              border: Border.all(
                color: selected
                    ? colors.primary.withValues(alpha: .72)
                    : colors.outlineVariant.withValues(alpha: .70),
                width: selected ? 1.25 : 1,
              ),
            ),
            child: Row(
              children: [
                AnimatedScale(
                  duration: duration,
                  curve: Curves.easeOutCubic,
                  scale: selected ? 1 : .96,
                  child: CustomPaint(
                    size: const Size(54, 40),
                    painter: _GraphicModePreviewPainter(
                      mode: mode,
                      colors: colors,
                      selected: selected,
                    ),
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.t(title),
                        style: context.type.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: selected ? colors.primary : colors.onSurface,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(context.t(description), style: context.muted),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                AnimatedSwitcher(
                  duration: duration,
                  child: selected
                      ? Icon(
                          Icons.check_circle_rounded,
                          key: const ValueKey('selected'),
                          color: colors.primary,
                        )
                      : Icon(
                          Icons.circle_outlined,
                          key: const ValueKey('unselected'),
                          color: colors.onSurfaceVariant.withValues(alpha: .6),
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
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
            _graphicModePicker(context),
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

class _GraphicModePreviewPainter extends CustomPainter {
  const _GraphicModePreviewPainter({
    required this.mode,
    required this.colors,
    required this.selected,
  });

  final GraphicMode mode;
  final ColorScheme colors;
  final bool selected;

  @override
  void paint(Canvas canvas, Size size) {
    final full = Offset.zero & size;
    final rail = RRect.fromRectAndRadius(full, const Radius.circular(13));
    canvas.drawRRect(
      rail,
      Paint()..color = colors.surfaceContainerHigh.withValues(alpha: .65),
    );

    void surface(Rect rect, {required bool frosted, double radius = 5}) {
      final shape = RRect.fromRectAndRadius(rect, Radius.circular(radius));
      final accent = selected ? colors.primary : colors.onSurfaceVariant;
      canvas.drawRRect(
        shape,
        Paint()
          ..color = frosted
              ? Color.alphaBlend(
                  accent.withValues(
                    alpha: mode == GraphicMode.liquidGlass ? .16 : .09,
                  ),
                  colors.surface,
                ).withValues(alpha: .82)
              : colors.surface.withValues(alpha: .86),
      );
      if (frosted) {
        canvas.drawRRect(
          shape.deflate(.5),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = .7
            ..color = colors.onSurface.withValues(
              alpha: mode == GraphicMode.liquidGlass ? .20 : .12,
            ),
        );
        canvas.drawLine(
          Offset(rect.left + radius, rect.top + .8),
          Offset(rect.right - radius, rect.top + .8),
          Paint()
            ..strokeWidth = .7
            ..color = Colors.white.withValues(
              alpha: colors.brightness == Brightness.light ? .34 : .20,
            ),
        );
      }
    }

    surface(
      Rect.fromLTWH(
        size.width * .11,
        size.height * .12,
        size.width * .66,
        size.height * .36,
      ),
      frosted: mode == GraphicMode.liquidGlass,
      radius: 6,
    );
    surface(
      Rect.fromLTWH(
        size.width * .11,
        size.height * .59,
        size.width * .48,
        size.height * .20,
      ),
      frosted: mode != GraphicMode.lite,
      radius: 4,
    );
    surface(
      Rect.fromLTWH(
        size.width * .65,
        size.height * .54,
        size.width * .23,
        size.height * .27,
      ),
      frosted: mode != GraphicMode.lite,
      radius: 4,
    );
  }

  @override
  bool shouldRepaint(_GraphicModePreviewPainter oldDelegate) =>
      oldDelegate.mode != mode ||
      oldDelegate.colors != colors ||
      oldDelegate.selected != selected;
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
