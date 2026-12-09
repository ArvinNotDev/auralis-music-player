// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../app/strings.dart';
import '../music/app_controller.dart';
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
    listenable: widget.app,
    builder: (context, _) {
      final busy = _busy || widget.app.importing;
      return DetailPage(
        title: context.t('Import music'),
        child: ListView(
          padding: pageInsets,
          children: [
            BlankState(
              icon: Icons.library_add_outlined,
              title: context.t('Import music'),
              detail: context.t(
                'Add your own music. Auralis reads supported audio files available on this device.',
              ),
            ),
            const SizedBox(height: 16),
            Card(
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
              duration: gentle,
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
                            const LinearProgressIndicator(),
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
