// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app/auralis_theme.dart';
import 'app/strings.dart';
import 'music/app_controller.dart';
import 'ui/components.dart';
import 'ui/home.dart';
import 'ui/import_music.dart';
import 'ui/library.dart';
import 'ui/player.dart';
import 'ui/playlists.dart';
import 'ui/search.dart';
import 'ui/settings.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(_Bootstrap(initialization: initializeApp()));
}

class _Bootstrap extends StatelessWidget {
  const _Bootstrap({required this.initialization});
  final Future<AppController> initialization;

  @override
  Widget build(BuildContext context) => FutureBuilder<AppController>(
    future: initialization,
    builder: (_, snapshot) {
      final app = snapshot.data;
      if (app != null) return AuralisApp(controller: app);
      return _MaterialShell(
        preset: ThemePreset.obsidian,
        home: Builder(
          builder: (context) => Scaffold(
            body: SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: pageInsets,
                  child: snapshot.hasError
                      ? BlankState(
                          icon: Icons.error_outline_rounded,
                          title: context.t('Could not open your library'),
                          detail: context.t(
                            'Restart Auralis and check that device storage is available.',
                          ),
                        )
                      : Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.graphic_eq_rounded,
                              size: 53,
                              color: context.colors.primary,
                            ),
                            const SizedBox(height: 14),
                            Text(
                              context.t('Auralis'),
                              style: context.type.headlineLarge,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              context.t('Opening your library…'),
                              style: context.muted,
                            ),
                            const SizedBox(height: 17),
                            const SizedBox(
                              width: 88,
                              child: LinearProgressIndicator(minHeight: 2),
                            ),
                          ],
                        ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

class AuralisApp extends StatelessWidget {
  const AuralisApp({required this.controller, super.key});
  final AppController controller;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    child: AuralisShell(controller: controller),
    builder: (context, child) => _MaterialShell(
      preset: controller.themePreset,
      persian: controller.preferPersian,
      home: child!,
    ),
  );
}

class _MaterialShell extends StatefulWidget {
  const _MaterialShell({
    required this.preset,
    required this.home,
    this.persian,
  });
  final ThemePreset preset;
  final bool? persian;
  final Widget home;

  @override
  State<_MaterialShell> createState() => _MaterialShellState();
}

class _MaterialShellState extends State<_MaterialShell>
    with WidgetsBindingObserver {
  bool get _devicePersian =>
      WidgetsBinding.instance.platformDispatcher.locale.languageCode == 'fa';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeLocales(List<Locale>? locales) {
    if (widget.persian == null) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final persian = widget.persian ?? _devicePersian;
    final overlay =
        (widget.preset.isLight
                ? SystemUiOverlayStyle.dark
                : SystemUiOverlayStyle.light)
            .copyWith(
              statusBarColor: Colors.transparent,
              systemNavigationBarColor: widget.preset.background,
              systemNavigationBarDividerColor: Colors.transparent,
            );
    return MaterialApp(
      title: 'Auralis',
      debugShowCheckedModeBanner: false,
      theme: widget.preset.themeData,
      themeAnimationDuration: gentle,
      themeAnimationCurve: Curves.easeInOutCubic,
      builder: (context, navigator) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: overlay,
        child: AuralisLanguage(
          persian: persian,
          child: Directionality(
            textDirection: persian ? TextDirection.rtl : TextDirection.ltr,
            child: navigator!,
          ),
        ),
      ),
      home: widget.home,
    );
  }
}

enum _Destination {
  home('Home', Icons.home_outlined, Icons.home_rounded),
  library('Library', Icons.library_music_outlined, Icons.library_music_rounded),
  search('Search', Icons.search_rounded, Icons.search_rounded),
  playlists('Playlists', Icons.queue_music_rounded, Icons.queue_music_rounded);

  const _Destination(this.label, this.icon, this.activeIcon);
  final String label;
  final IconData icon;
  final IconData activeIcon;
}

class AuralisShell extends StatefulWidget {
  const AuralisShell({required this.controller, super.key});
  final AppController controller;

  @override
  State<AuralisShell> createState() => _AuralisShellState();
}

class _AuralisShellState extends State<AuralisShell> {
  _Destination _destination = _Destination.home;
  CollectionTab _collection = CollectionTab.songs;
  AppController get app => widget.controller;

  void _select(_Destination destination) {
    if (_destination == destination) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _destination = destination);
  }

  void _openCollection(CollectionTab tab) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _collection = tab;
      _destination = _Destination.library;
    });
  }

  @override
  Widget build(BuildContext context) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    return Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              context.colors.surfaceContainerLowest,
              context.colors.surfaceContainerLowest,
              Color.alphaBlend(
                context.colors.primary.withValues(alpha: .065),
                context.colors.surfaceContainerLowest,
              ),
            ],
            stops: const [0, .68, 1],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              ListenableBuilder(
                listenable: app,
                builder: (context, _) => app.importing
                    ? LinearProgressIndicator(
                        minHeight: 2,
                        semanticsLabel: context.t('Importing music…'),
                      )
                    : const SizedBox.shrink(),
              ),
              Expanded(
                child: ListenableBuilder(
                  listenable: app,
                  builder: (context, _) {
                    final pages = [
                      HomePage(
                        app: app,
                        onOpen: _openCollection,
                        onImport: () => openImport(context, app),
                        onPlaylists: () => _select(_Destination.playlists),
                        onSettings: () => openSettings(context, app),
                      ),
                      LibraryPage(
                        app: app,
                        tab: _collection,
                        onTab: (tab) => setState(() => _collection = tab),
                        onImport: () => openImport(context, app),
                        onSearch: () => _select(_Destination.search),
                      ),
                      SearchPage(app: app),
                      PlaylistOverview(app: app, showHeader: true),
                    ];
                    return Stack(
                      fit: StackFit.expand,
                      children: [
                        for (final (index, page) in pages.indexed)
                          Offstage(
                            offstage: index != _destination.index,
                            child: TickerMode(
                              enabled: index == _destination.index,
                              child: AnimatedOpacity(
                                duration:
                                    reducedMotion || index != _destination.index
                                    ? Duration.zero
                                    : gentle,
                                opacity: index == _destination.index ? 1 : 0,
                                child: ExcludeFocus(
                                  excluding: index != _destination.index,
                                  child: page,
                                ),
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
              if (!keyboard)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 3, 12, 7),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      MiniPlayer(app: app),
                      const SizedBox(height: 6),
                      _Dock(destination: _destination, onSelect: _select),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Dock extends StatelessWidget {
  const _Dock({required this.destination, required this.onSelect});
  final _Destination destination;
  final ValueChanged<_Destination> onSelect;

  @override
  Widget build(BuildContext context) => Glass(
    radius: 28,
    child: Padding(
      padding: const EdgeInsets.all(4),
      child: Row(
        children: [
          for (final item in _Destination.values)
            Expanded(child: _button(context, item)),
        ],
      ),
    ),
  );

  Widget _button(BuildContext context, _Destination item) {
    final active = destination == item;
    final color = active
        ? context.colors.primary
        : context.colors.onSurfaceVariant;
    final label = context.t(item.label);
    return Semantics(
      button: true,
      selected: active,
      label: label,
      child: InkWell(
        onTap: () => onSelect(item),
        borderRadius: BorderRadius.circular(24),
        child: AnimatedContainer(
          duration: gentle,
          curve: Curves.easeInOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 5),
          constraints: const BoxConstraints(minHeight: 48),
          decoration: BoxDecoration(
            color: context.colors.primary.withValues(alpha: active ? .14 : 0),
            borderRadius: BorderRadius.circular(24),
          ),
          child: ExcludeSemantics(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedScale(
                  scale: active ? 1.08 : 1,
                  duration: gentle,
                  curve: Curves.easeOutCubic,
                  child: Icon(
                    active ? item.activeIcon : item.icon,
                    size: 21,
                    color: color,
                  ),
                ),
                const SizedBox(height: 3),
                AnimatedDefaultTextStyle(
                  duration: gentle,
                  style: TextStyle(
                    color: color,
                    fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                    fontSize: 11,
                  ),
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
