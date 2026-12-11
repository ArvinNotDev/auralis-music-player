// ignore: deprecated_member_use
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as liquid;

import 'app/auralis_theme.dart';
import 'app/glass_appearance.dart';
import 'app/strings.dart';
import 'music/app_controller.dart';
import 'ui/components.dart';
import 'ui/home.dart';
import 'ui/import_music.dart';
import 'ui/library.dart';
import 'ui/liquid_dock.dart';
import 'ui/player.dart';
import 'ui/playlists.dart';
import 'ui/search.dart';
import 'ui/settings.dart';

const MethodChannel _notificationPermissionChannel = MethodChannel(
  'dev.auralis.auralis/notifications',
);

Future<void> _requestNotificationPermission() async {
  try {
    await _notificationPermissionChannel.invokeMethod<bool>(
      'requestPermission',
    );
  } on PlatformException catch (error) {
    debugPrint('Notification permission request failed: ${error.message}');
  } on MissingPluginException {
    // The Android permission bridge is unavailable on other platforms.
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await liquid.LiquidGlassWidgets.initialize();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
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
        theme: AuralisTheme.fromPreset(ThemePreset.obsidian),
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
      theme: controller.currentTheme,
      persian: controller.preferPersian,
      glass: controller.glassEffects,
      liquidGlass: controller.liquidGlassMode,
      home: child!,
    ),
  );
}

class _MaterialShell extends StatefulWidget {
  const _MaterialShell({
    required this.theme,
    required this.home,
    this.persian,
    this.glass = true,
    this.liquidGlass = false,
  });
  final AuralisTheme theme;
  final bool? persian;
  final bool glass;
  final bool liquidGlass;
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
        (widget.theme.isLight
                ? SystemUiOverlayStyle.dark
                : SystemUiOverlayStyle.light)
            .copyWith(
              statusBarColor: Colors.transparent,
              statusBarIconBrightness: widget.theme.isLight
                  ? Brightness.dark
                  : Brightness.light,
              statusBarBrightness: widget.theme.isLight
                  ? Brightness.light
                  : Brightness.dark,
              systemNavigationBarColor: Colors.transparent,
              systemNavigationBarIconBrightness: widget.theme.isLight
                  ? Brightness.dark
                  : Brightness.light,
              systemNavigationBarContrastEnforced: false,
              systemStatusBarContrastEnforced: false,
              systemNavigationBarDividerColor: Colors.transparent,
            );
    final materialApp = MaterialApp(
      title: 'Auralis',
      debugShowCheckedModeBanner: false,
      locale: Locale(persian ? 'fa' : 'en'),
      supportedLocales: const [Locale('en'), Locale('fa')],
      // Flutter 3.50 still ships these delegates through flutter_localizations.
      // ignore: deprecated_member_use
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: widget.theme.themeData,
      themeAnimationDuration:
          WidgetsBinding
              .instance
              .platformDispatcher
              .accessibilityFeatures
              .disableAnimations
          ? Duration.zero
          : gentle,
      themeAnimationCurve: Curves.easeInOutCubic,
      builder: (context, navigator) => AuralisGlassAppearance(
        mode: widget.liquidGlass
            ? AuralisGlassMode.liquidGlass
            : AuralisGlassMode.frostedGlass,
        child: AnnotatedRegion<SystemUiOverlayStyle>(
          value: overlay,
          child: AmbientBackground(
            child: AuralisLanguage(
              persian: persian,
              child: Directionality(
                textDirection: persian ? TextDirection.rtl : TextDirection.ltr,
                child: GlassQuality(enabled: widget.glass, child: navigator!),
              ),
            ),
          ),
        ),
      ),
      home: widget.home,
    );
    return liquid.LiquidGlassWidgets.wrap(
      child: materialApp,
      theme: widget.liquidGlass
          ? const liquid.GlassThemeData.ios27()
          : const liquid.GlassThemeData.minimal(),
      adaptiveQuality: widget.liquidGlass,
      adaptiveConfig: widget.liquidGlass
          ? const liquid.GlassAdaptiveScopeConfig(
              initialQuality: liquid.GlassQuality.standard,
              allowStepUp: true,
              frostStep: true,
            )
          : null,
      brightnessResolver: Theme.maybeBrightnessOf,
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

class _AuralisShellState extends State<AuralisShell>
    with WidgetsBindingObserver {
  bool _startupFlowRunning = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_startStartupFlow());
    });
  }

  Future<void> _startStartupFlow() async {
    try {
      final firstRun = app.tracks.isEmpty &&
          !(app.preferences.getBool('initial_import_page_shown') ?? false);
      if (firstRun) {
        await app.preferences.setBool('initial_import_page_shown', true);
        if (!mounted) return;
        unawaited(openImport(context, app));
      } else {
        app.discovery.resume();
      }

      // Keep Android's runtime permission dialogs sequential rather than racing.
      await _requestNotificationPermission();
      if (!mounted || !firstRun) return;
      await app.discovery.sync(request: true);
    } finally {
      _startupFlowRunning = false;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_startupFlowRunning) {
      app.discovery.resume();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    for (final controller in _tabScrollControllers) {
      controller.dispose();
    }
    super.dispose();
  }

  late final List<ScrollController> _tabScrollControllers = List.generate(
    _Destination.values.length,
    (_) => ScrollController(),
    growable: false,
  );

  _Destination _destination = _Destination.home;
  CollectionTab _collection = CollectionTab.songs;
  AppController get app => widget.controller;

  void _select(_Destination destination) {
    _lastBackAt = null;
    FocusManager.instance.primaryFocus?.unfocus();
    if (_destination == destination) {
      _scrollToTop(destination);
      return;
    }
    setState(() => _destination = destination);
  }

  void _scrollToTop(_Destination destination) {
    final controller = _tabScrollControllers[destination.index];
    if (!controller.hasClients) return;
    final position = controller.position;
    final target = position.minScrollExtent;
    if ((position.pixels - target).abs() < 1) return;
    unawaited(
      controller.animateTo(
        target,
        duration: const Duration(milliseconds: 420),
        curve: Curves.easeOutCubic,
      ),
    );
  }

  void _openCollection(CollectionTab tab) {
    _lastBackAt = null;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _collection = tab;
      _destination = _Destination.library;
    });
  }

  @override
  Widget build(BuildContext context) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    final destinations = _Destination.values;
    final edgeFadeColor = AuralisGlassAppearance.isLiquid(context)
        ? context.colors.surfaceContainerLowest
        : Colors.black;
    return PopScope<Object?>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        FocusManager.instance.primaryFocus?.unfocus();
        if (_destination != _Destination.home) {
          _lastBackAt = null;
          setState(() => _destination = _Destination.home);
          return;
        }
        final now = DateTime.now();
        if (_lastBackAt != null &&
            now.difference(_lastBackAt!) <= const Duration(seconds: 2)) {
          SystemNavigator.pop();
          return;
        }
        _lastBackAt = now;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(context.t('Press back again to exit')),
              duration: const Duration(seconds: 2),
              behavior: SnackBarBehavior.floating,
            ),
          );
      },
      child: Scaffold(
        body: Stack(
          fit: StackFit.expand,
          clipBehavior: Clip.none,
          children: [
            Stack(
              fit: StackFit.expand,
              children: [
                Stack(
                  fit: StackFit.expand,
                  children:
                      [
                            HomePage(
                              app: app,
                              onOpen: _openCollection,
                              onImport: () => openImport(context, app),
                              onPlaylists: () =>
                                  _select(_Destination.playlists),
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
                          ].indexed
                          .map((entry) {
                            final index = entry.$1;
                            return PrimaryScrollController(
                              controller: _tabScrollControllers[index],
                              child: Offstage(
                                offstage: index != _destination.index,
                                child: TickerMode(
                                  enabled: index == _destination.index,
                                  child: ExcludeFocus(
                                    excluding: index != _destination.index,
                                    child: entry.$2,
                                  ),
                                ),
                              ),
                            );
                          })
                          .toList(growable: false),
                ),
                PositionedDirectional(
                  top: 0,
                  start: 0,
                  end: 0,
                  height: MediaQuery.paddingOf(context).top + 62,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            edgeFadeColor.withValues(alpha: .48),
                            Colors.transparent,
                          ],
                          stops: const [0, 1],
                        ),
                      ),
                    ),
                  ),
                ),
                PositionedDirectional(
                  bottom: 0,
                  start: 0,
                  end: 0,
                  height: MediaQuery.paddingOf(context).bottom + 122,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.transparent,
                            edgeFadeColor.withValues(alpha: .58),
                          ],
                          stops: const [0, 1],
                        ),
                      ),
                    ),
                  ),
                ),
                PositionedDirectional(
                  top: MediaQuery.paddingOf(context).top,
                  start: 0,
                  end: 0,
                  child: ListenableBuilder(
                    listenable: app,
                    builder: (context, _) => app.importing
                        ? const LinearProgressIndicator(minHeight: 2)
                        : const SizedBox.shrink(),
                  ),
                ),
                if (!keyboard)
                  PositionedDirectional(
                    start: 12,
                    end: 12,
                    bottom: MediaQuery.paddingOf(context).bottom + 8,
                    child: app.liquidGlassMode
                        ? StreamBuilder(
                            stream: app.playback.mediaItem,
                            initialData: app.playback.mediaItem.value,
                            builder: (context, snapshot) => LiquidDock(
                              liquidGlass: true,
                              bottomAccessoryEnabled: snapshot.data != null,
                              bottomAccessory: MiniPlayer(app: app),
                              index: _destination.index,
                              items: [
                                for (final item in destinations)
                                  (
                                    label: context.t(item.label),
                                    icon: item.icon,
                                    activeIcon: item.activeIcon,
                                  ),
                              ],
                              onSelect: (index) =>
                                  _select(destinations[index]),
                            ),
                          )
                        : Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              MiniPlayer(app: app),
                              const SizedBox(height: 9),
                              LiquidDock(
                                index: _destination.index,
                                items: [
                                  for (final item in destinations)
                                    (
                                      label: context.t(item.label),
                                      icon: item.icon,
                                      activeIcon: item.activeIcon,
                                    ),
                                ],
                                onSelect: (index) =>
                                    _select(destinations[index]),
                              ),
                            ],
                          ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  DateTime? _lastBackAt;
}
