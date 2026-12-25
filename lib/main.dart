// ignore: deprecated_member_use
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'app/auralis_theme.dart';
import 'app/graphic_mode.dart';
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
import 'ui/system_volume_button.dart';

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

void main() {
  WidgetsFlutterBinding.ensureInitialized();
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
            backgroundColor: const Color(0xFF05051B),
            body: AnnotatedRegion<SystemUiOverlayStyle>(
              value: SystemUiOverlayStyle.light.copyWith(
                statusBarColor: Colors.transparent,
                systemNavigationBarColor: Colors.transparent,
                systemNavigationBarIconBrightness: Brightness.light,
                systemNavigationBarContrastEnforced: false,
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  const CustomPaint(painter: _AuralisSplashPainter()),
                  if (snapshot.hasError)
                    PositionedDirectional(
                      start: 24,
                      end: 24,
                      bottom: 42,
                      child: Text(
                        context.t(
                          'Could not open your library. Restart Auralis and check device storage.',
                        ),
                        textAlign: TextAlign.center,
                        style: context.type.bodyMedium?.copyWith(
                          color: const Color(0xFFDCEBFA),
                          shadows: const [
                            Shadow(
                              color: Color(0xD9000014),
                              blurRadius: 12,
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 48,
                      child: Center(
                        child: SizedBox(
                          width: 42,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: const LinearProgressIndicator(
                              minHeight: 3,
                              backgroundColor: Color(0x332D8DCC),
                              color: Color(0xFF4BD9F0),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _AuralisSplashPainter extends CustomPainter {
  const _AuralisSplashPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFF05051B),
            Color(0xFF07152D),
            Color(0xFF050719),
          ],
        ).createShader(bounds),
    );

    final shortestSide = size.shortestSide;
    final center = Offset(size.width / 2, size.height * .405);
    final glowBounds = Rect.fromCircle(
      center: center,
      radius: shortestSide * .66,
    );
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = const RadialGradient(
          colors: [
            Color(0x5530BDEB),
            Color(0x1B2457A9),
            Color(0x0005051B),
          ],
          stops: [0, .48, 1],
        ).createShader(glowBounds),
    );

    for (var ring = 0; ring < 4; ring++) {
      canvas.drawCircle(
        center,
        shortestSide * (.25 + ring * .105),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = const Color(0xFF54C9ED).withValues(
            alpha: .15 - ring * .025,
          ),
      );
    }

    final tileSide = shortestSide * .32;
    final tileRect = Rect.fromCenter(
      center: center,
      width: tileSide,
      height: tileSide,
    );
    final tile = RRect.fromRectAndRadius(
      tileRect,
      Radius.circular(tileSide * .23),
    );
    final tilePath = Path()..addRRect(tile);
    canvas.drawShadow(tilePath, const Color(0xDD000008), 30, true);
    canvas.drawRRect(
      tile,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF182A49), Color(0xFF09152B)],
        ).createShader(tileRect),
    );
    canvas.drawRRect(
      tile,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = const Color(0xFFB4EFFF).withValues(alpha: .2),
    );

    final wave = Path()
      ..moveTo(center.dx - tileSide * .29, center.dy)
      ..cubicTo(
        center.dx - tileSide * .18,
        center.dy - tileSide * .23,
        center.dx - tileSide * .09,
        center.dy - tileSide * .23,
        center.dx,
        center.dy,
      )
      ..cubicTo(
        center.dx + tileSide * .10,
        center.dy + tileSide * .23,
        center.dx + tileSide * .18,
        center.dy + tileSide * .23,
        center.dx + tileSide * .29,
        center.dy,
      );
    final waveRect = Rect.fromCenter(
      center: center,
      width: tileSide * .7,
      height: tileSide * .55,
    );
    canvas.drawPath(
      wave,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = tileSide * .105
        ..color = const Color(0xFF39CFEA).withValues(alpha: .24),
    );
    canvas.drawPath(
      wave,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = tileSide * .048
        ..shader = const LinearGradient(
          colors: [Color(0xFF4DA8FF), Color(0xFF55E2E9)],
        ).createShader(waveRect),
    );
    canvas.drawLine(
      Offset(center.dx - tileSide * .19, center.dy + tileSide * .25),
      Offset(center.dx + tileSide * .19, center.dy + tileSide * .25),
      Paint()
        ..strokeCap = StrokeCap.round
        ..strokeWidth = tileSide * .025
        ..color = const Color(0xFF55D8F0).withValues(alpha: .9),
    );

    final name = TextPainter(
      text: TextSpan(
        text: 'AURALIS',
        style: TextStyle(
          color: const Color(0xFFF2F8FF),
          fontSize: shortestSide * .065,
          fontWeight: FontWeight.w700,
          letterSpacing: shortestSide * .018,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    name.paint(
      canvas,
      Offset(center.dx - name.width / 2, tileRect.bottom + shortestSide * .105),
    );

    final tagline = TextPainter(
      text: TextSpan(
        text: 'MUSIC IN MOTION',
        style: TextStyle(
          color: const Color(0xFFA8D7EA).withValues(alpha: .85),
          fontSize: shortestSide * .024,
          fontWeight: FontWeight.w500,
          letterSpacing: shortestSide * .009,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tagline.paint(
      canvas,
      Offset(
        center.dx - tagline.width / 2,
        tileRect.bottom + shortestSide * .18,
      ),
    );
  }

  @override
  bool shouldRepaint(covariant _AuralisSplashPainter oldDelegate) => false;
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
      backgroundImagePath: controller.backgroundImagePath,
      graphicMode: controller.graphicMode,
      home: child!,
    ),
  );
}

class _MaterialShell extends StatefulWidget {
  const _MaterialShell({
    required this.theme,
    required this.home,
    this.persian,
    this.graphicMode = GraphicMode.medium,
    this.backgroundImagePath,
  });
  final AuralisTheme theme;
  final bool? persian;
  final GraphicMode graphicMode;
  final String? backgroundImagePath;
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
    return MaterialApp(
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
      builder: (context, navigator) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: overlay,
        child: AmbientBackground(
          backgroundImagePath: widget.backgroundImagePath,
          overlayOpacity: .70,
          child: AuralisLanguage(
            persian: persian,
            child: Directionality(
              textDirection: persian ? TextDirection.rtl : TextDirection.ltr,
              child: GlassQuality(
                mode: widget.graphicMode,
                child: navigator!,
              ),
            ),
          ),
        ),
      ),
      home: widget.home,
    );
  }
}

class _TabPageScrollPhysics extends ScrollPhysics {
  const _TabPageScrollPhysics({super.parent});

  static final SpringDescription _snapSpring =
      SpringDescription.withDampingRatio(
        mass: 0.5,
        stiffness: 300,
        ratio: 1.0,
      );

  @override
  _TabPageScrollPhysics applyTo(ScrollPhysics? ancestor) =>
      _TabPageScrollPhysics(parent: buildParent(ancestor));

  @override
  SpringDescription get spring => _snapSpring;

  // Require a more deliberate horizontal fling to avoid accidental tab changes.
  @override
  double get minFlingVelocity =>
      (parent?.minFlingVelocity ?? 50.0) * 1.35;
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
  bool _landscapePlayerCollapsed = false;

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
      unawaited(
        app.restoreQueue().catchError((Object error, StackTrace stackTrace) {
          debugPrint('Could not restore the playback queue: $error');
        }),
      );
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
    _pageController.dispose();
    for (final controller in _tabScrollControllers) {
      controller.dispose();
    }
    super.dispose();
  }

  late final PageController _pageController = PageController();
  late final List<ScrollController> _tabScrollControllers = List.generate(
    _Destination.values.length,
    (_) => ScrollController(),
    growable: false,
  );

  int _navigationRevision = 0;
  bool _programmaticPageChange = false;
  _Destination _destination = _Destination.home;
  CollectionTab _collection = CollectionTab.songs;
  AppController get app => widget.controller;

  void _select(
    _Destination destination, {
    CollectionTab? collection,
    bool scrollToTop = true,
  }) {
    _lastBackAt = null;
    FocusManager.instance.primaryFocus?.unfocus();

    final currentPage = _pageController.hasClients
        ? _pageController.page
        : _destination.index.toDouble();
    if (_destination == destination &&
        (currentPage == null ||
            (currentPage - destination.index).abs() < .01)) {
      if (collection != null && collection != _collection) {
        setState(() => _collection = collection);
      }
      if (scrollToTop) _scrollToTop(destination);
      return;
    }

    final revision = ++_navigationRevision;
    _programmaticPageChange = true;
    setState(() {
      _destination = destination;
      if (collection != null) _collection = collection;
    });

    if (!_pageController.hasClients) {
      _programmaticPageChange = false;
      return;
    }
    unawaited(_animateToPage(destination, revision));
  }

  Future<void> _animateToPage(
    _Destination destination,
    int revision,
  ) async {
    try {
      await _pageController.animateToPage(
        destination.index,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 380),
        curve: Curves.easeInOutCubic,
      );
    } finally {
      if (mounted && revision == _navigationRevision) {
        _programmaticPageChange = false;
      }
    }
  }

  void _handlePageChanged(int index) {
    if (_programmaticPageChange) return;
    final destination = _Destination.values[index];
    if (_destination == destination) return;
    _lastBackAt = null;
    FocusManager.instance.primaryFocus?.unfocus();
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

  void _openCollection(CollectionTab tab) => _select(
    _Destination.library,
    collection: tab,
    scrollToTop: false,
  );

  @override
  Widget build(BuildContext context) {
    final destinations = _Destination.values;
    final pages = <Widget>[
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
    return PopScope<Object?>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        FocusManager.instance.primaryFocus?.unfocus();
        if (_destination != _Destination.home) {
          _select(_Destination.home, scrollToTop: false);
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
        resizeToAvoidBottomInset: false,
        body: LayoutBuilder(
          builder: (context, bounds) {
            final landscape = isLandscapePhoneLayout(context);
            final safe = MediaQuery.paddingOf(context);
            final playerWidth = landscapePlayerPaneWidth(context);
            final leftInset = !landscape
                ? 0.0
                : safe.left +
                    (_landscapePlayerCollapsed ? 96.0 : playerWidth + 24.0);
            final rightInset = landscape ? safe.right + 144.0 : 0.0;

            return Stack(
              fit: StackFit.expand,
              clipBehavior: Clip.none,
              children: [
                AnimatedPadding(
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 240),
                  curve: Curves.easeInOutCubic,
                  padding: EdgeInsets.only(
                    left: leftInset,
                    right: landscape ? rightInset : 0,
                  ),
                  child: NotificationListener<ScrollStartNotification>(
                    onNotification: (notification) {
                      if (notification.depth == 0 &&
                          notification.dragDetails != null) {
                        // User-driven scrolling takes priority over a tab animation.
                        _navigationRevision++;
                        _programmaticPageChange = false;
                      }
                      return false;
                    },
                    child: PageView(
                      controller: _pageController,
                      physics: const _TabPageScrollPhysics(),
                      onPageChanged: _handlePageChanged,
                      children: [
                        for (final (index, page) in pages.indexed)
                          _PersistentPage(
                            child: PrimaryScrollController(
                              controller: _tabScrollControllers[index],
                              child: TickerMode(
                                enabled: index == _destination.index,
                                child: ExcludeFocus(
                                  excluding: index != _destination.index,
                                  child: page,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                if (landscape)
                  Positioned(
                    right: safe.right + 136,
                    top: safe.top,
                    bottom: safe.bottom,
                    width: 24,
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.centerLeft,
                            end: Alignment.centerRight,
                            colors: [
                              Colors.transparent,
                              Theme.of(context).colorScheme.onSurface.withValues(
                                alpha: .045,
                              ),
                              Theme.of(context).colorScheme.onSurface.withValues(
                                alpha: .085,
                              ),
                              Colors.transparent,
                            ],
                            stops: const [0, .38, .68, 1],
                          ),
                        ),
                      ),
                    ),
                  ),
                PositionedDirectional(
                  top: 0,
                  start: 0,
                  end: 0,
                  height: safe.top + 62,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.black.withValues(alpha: .48),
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
                  height: safe.bottom + (landscape ? 42 : 122),
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.transparent,
                            Colors.black.withValues(alpha: landscape ? .30 : .58),
                          ],
                          stops: const [0, 1],
                        ),
                      ),
                    ),
                  ),
                ),
                PositionedDirectional(
                  top: safe.top,
                  start: 0,
                  end: 0,
                  child: ListenableBuilder(
                    listenable: app,
                    builder: (context, _) => app.importing
                        ? const LinearProgressIndicator(minHeight: 2)
                        : const SizedBox.shrink(),
                  ),
                ),
                _KeyboardAwareBottomControls(
                  app: app,
                  index: _destination.index,
                  destinations: destinations,
                  onSelect: (index) => _select(destinations[index]),
                  onImport: () => openImport(context, app),
                ),
                if (landscape)
                  AnimatedPositioned(
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 240),
                    curve: Curves.easeInOutCubic,
                    left: safe.left + 12,
                    top: safe.top + 6,
                    bottom: safe.bottom + 6,
                    width: _landscapePlayerCollapsed ? 72 : playerWidth,
                    child: LandscapeNowPlayingPane(
                      app: app,
                      collapsed: _landscapePlayerCollapsed,
                      onToggleCollapsed: () => setState(
                        () => _landscapePlayerCollapsed =
                            !_landscapePlayerCollapsed,
                      ),
                    ),
                  ),
                Positioned(
                  right: 0,
                  top: 0,
                  bottom: 0,
                  child: SafeArea(
                    left: false,
                    right: false,
                    child: const SystemVolumeButton(),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  DateTime? _lastBackAt;
}

class _KeyboardAwareBottomControls extends StatelessWidget {
  const _KeyboardAwareBottomControls({
    required this.app,
    required this.index,
    required this.destinations,
    required this.onSelect,
    required this.onImport,
  });

  final AppController app;
  final int index;
  final List<_Destination> destinations;
  final ValueChanged<int> onSelect;
  final VoidCallback onImport;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.viewInsetsOf(context).bottom > 0) {
      return const SizedBox.shrink();
    }

    final dockItems = [
      for (final item in destinations)
        (
          label: context.t(item.label),
          icon: item.icon,
          activeIcon: item.activeIcon,
        ),
    ];
    final safe = MediaQuery.paddingOf(context);

    if (isLandscapePhoneLayout(context)) {
      return Stack(
        fit: StackFit.expand,
        children: [
          Positioned(
            right: safe.right + 54,
            top: safe.top + 8,
            bottom: safe.bottom + 8,
            width: 82,
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    LiquidIcon.filledTonal(
                      tooltip: context.t('Import music'),
                      onPressed: onImport,
                      icon: const Icon(Icons.add_rounded),
                      iconSize: 24,
                      size: 46,
                    ),
                    const SizedBox(height: 8),
                    LiquidDock(
                      index: index,
                      items: dockItems,
                      vertical: true,
                      onSelect: onSelect,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      );
    }

    return PositionedDirectional(
      start: 12,
      end: 12,
      bottom: safe.bottom + 8,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          MiniPlayer(app: app),
          const SizedBox(height: 9),
          LiquidDock(
            index: index,
            items: dockItems,
            onSelect: onSelect,
          ),
        ],
      ),
    );
  }
}

class _PersistentPage extends StatefulWidget {
  const _PersistentPage({required this.child});

  final Widget child;

  @override
  State<_PersistentPage> createState() => _PersistentPageState();
}

class _PersistentPageState extends State<_PersistentPage>
    with AutomaticKeepAliveClientMixin<_PersistentPage> {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
