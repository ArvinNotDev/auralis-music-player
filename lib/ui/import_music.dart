// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as liquid;

import '../app/glass_appearance.dart';
import '../app/strings.dart';
import '../music/app_controller.dart';
import '../music/device_discovery.dart';
import 'components.dart';

Future<void> openImport(BuildContext context, AppController app) =>
    present<void>(context, _ImportPage(app: app));

class _ImportPage extends StatefulWidget {
  const _ImportPage({required this.app});
  final AppController app;
  @override
  State<_ImportPage> createState() => _ImportPageState();
}

class _ImportPageState extends State<_ImportPage> {
  bool _busy = false;
  bool _failed = false;
  int? _imported;

  Future<void> _import({required bool folder}) async {
    if (_busy || widget.app.importing) return;
    setState(() {
      _busy = true;
      _failed = false;
      _imported = null;
    });
    int? imported;
    var failed = false;
    try {
      imported = await (folder
          ? widget.app.importFolder()
          : widget.app.importFiles());
      failed = widget.app.importError != null;
    } on Exception {
      failed = true;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _failed = failed;
      _imported = imported;
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.app, widget.app.discovery]),
    builder: (context, _) {
      final busy = _busy || widget.app.importing;
      return DetailPage(
        title: context.t('Import music'),
        child: ListView(
          padding: pageInsets,
          children: [
            _DeviceScan(app: widget.app),
            const SizedBox(height: 18),
            SectionTitle(context.t('Manual import')),
            AuralisGlassAppearance.isLiquid(context)
                ? liquid.GlassGroupedSection(
                    margin: const EdgeInsets.symmetric(vertical: 6),
                    surfaceStyle: liquid.GlassSurfaceStyle.solid,
                    children: [
                      liquid.GlassListTile(
                        leading: const Icon(Icons.audio_file_outlined),
                        title: Text(context.t('Choose files')),
                        subtitle: Text(context.t('Choose one or more audio files.')),
                        onTap: busy ? null : () => _import(folder: false),
                      ),
                      liquid.GlassListTile(
                        leading: const Icon(Icons.folder_open_rounded),
                        title: Text(context.t('Choose a folder')),
                        subtitle: Text(
                          context.t('Include audio files in its subfolders.'),
                        ),
                        onTap: busy ? null : () => _import(folder: true),
                      ),
                    ],
                  )
                : Card(
                    child: Column(
                      children: [
                        ListTile(
                          leading: const Icon(Icons.audio_file_outlined),
                          title: Text(context.t('Choose files')),
                          subtitle: Text(
                            context.t('Choose one or more audio files.'),
                          ),
                          enabled: !busy,
                          onTap: busy ? null : () => _import(folder: false),
                        ),
                        const Divider(indent: 16, endIndent: 16),
                        ListTile(
                          leading: const Icon(Icons.folder_open_rounded),
                          title: Text(context.t('Choose a folder')),
                          subtitle: Text(
                            context.t('Include audio files in its subfolders.'),
                          ),
                          enabled: !busy,
                          onTap: busy ? null : () => _import(folder: true),
                        ),
                      ],
                    ),
                  ),
            const SizedBox(height: 15),
            AnimatedSwitcher(
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : gentle,
              child: busy
                  ? Card(
                      key: const ValueKey('progress'),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              context.t('Importing music…'),
                              style: context.type.titleMedium,
                            ),
                            const SizedBox(height: 12),
                            AuralisGlassAppearance.isLiquid(context)
                                ? liquid.GlassProgressIndicator.linear(
                                    height: 3,
                                    color: context.colors.primary,
                                    useOwnLayer: true,
                                    quality: liquid.GlassQuality.standard,
                                  )
                                : const LinearProgressIndicator(),
                          ],
                        ),
                      ),
                    )
                  : _failed
                  ? Card(
                      key: const ValueKey('failure'),
                      child: ListTile(
                        leading: Icon(
                          Icons.error_outline_rounded,
                          color: context.colors.error,
                        ),
                        title: Text(
                          context.t(
                            'Music could not be imported. Check file or folder access and try again.',
                          ),
                        ),
                      ),
                    )
                  : _imported != null
                  ? Card(
                      key: ValueKey(_imported),
                      child: ListTile(
                        leading: Icon(
                          _imported! > 0
                              ? Icons.check_circle_outline_rounded
                              : Icons.info_outline_rounded,
                          color: context.colors.primary,
                        ),
                        title: Text(context.t('Import complete')),
                        subtitle: Text(
                          _imported! > 0
                              ? context.count(
                                  _imported!,
                                  _imported == 1 ? 'track' : 'tracks',
                                )
                              : context.t(
                                  'No new tracks were added. Files may already be in your library or may be unsupported.',
                                ),
                        ),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      );
    },
  );
}

class _DeviceScan extends StatelessWidget {
  const _DeviceScan({required this.app});
  final AppController app;

  @override
  Widget build(BuildContext context) {
    final scan = app.discovery;
    final detail = switch (scan.access) {
      AudioAccess.available =>
        scan.failed
            ? 'The scan could not finish. Try again.'
            : scan.completed
            ? 'Device library indexed'
            : 'Ready for the first scan',
      AudioAccess.denied || AudioAccess.blocked =>
        'Audio access is off. You can still import files below.',
      AudioAccess.unsupported => 'Device scanning is not available here. You can still import manually below.',
      _ => 'Allow audio access to find music in Android’s media library.',
    };
    return Glass(
      blur: false,
      elevation: false,
      radius: 28,
      accented: true,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.radar_rounded, color: context.colors.primary, size: 31),
            const SizedBox(height: 12),
            Text(
              context.t('Device discovery'),
              style: context.type.headlineSmall,
            ),
            const SizedBox(height: 5),
            Text(
              context.t(scan.scanning ? 'Scanning device library…' : detail),
              style: context.muted,
            ),
            if (scan.scanning) ...[
              const SizedBox(height: 14),
              AuralisGlassAppearance.isLiquid(context)
                  ? liquid.GlassProgressIndicator.linear(
                      height: 3,
                      color: context.colors.primary,
                      useOwnLayer: true,
                      quality: liquid.GlassQuality.standard,
                      semanticLabel: context.t('Scanning device library…'),
                    )
                  : LinearProgressIndicator(
                      minHeight: 3,
                      semanticsLabel: context.t('Scanning device library…'),
                    ),
              const SizedBox(height: 8),
              Text(
                '${context.t('Records checked')}: ${context.digits(scan.examined)}',
                style: context.muted,
              ),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 5,
              children: [
                Text(
                  '${context.t('Library')}: ${context.count(app.tracks.length, 'tracks')}',
                  style: context.type.labelLarge,
                ),
                if (scan.access == AudioAccess.available)
                  Text(
                    '${context.t('Indexed')}: ${context.digits(scan.indexed)}',
                    style: context.type.labelLarge,
                  ),
                if (scan.added > 0)
                  Text(
                    '${context.t('New tracks')}: ${context.digits(scan.added)}',
                    style: context.type.labelLarge,
                  ),
              ],
            ),
            if (scan.access != AudioAccess.unsupported) ...[
              const SizedBox(height: 13),
              LiquidAction.icon(
                onPressed: scan.scanning || scan.requesting || app.importing
                    ? null
                    : () {
                        if (scan.access == AudioAccess.blocked) {
                          scan.openSettings();
                        } else if (scan.access == AudioAccess.available) {
                          scan.sync(force: true);
                        } else {
                          scan.sync(request: true);
                        }
                      },
                icon: Icon(
                  scan.access == AudioAccess.blocked
                      ? Icons.settings_outlined
                      : Icons.radar_rounded,
                ),
                label: Text(
                  context.t(switch (scan.access) {
                    AudioAccess.available =>
                      scan.failed ? 'Retry scan' : 'Find music',
                    AudioAccess.blocked => 'Open Android settings',
                    _ => 'Allow audio access',
                  }),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
