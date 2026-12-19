// ignore: deprecated_member_use
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'app/auralis_theme.dart';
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
            backgroundColor: const Color(0xFF0B031D),
            body: AnnotatedRegion<SystemUiOverlayStyle>(
              value: SystemUiOverlayStyle.light.copyWith(
                statusBarColor: Colors.transparent,
                systemNavigationBarColor: const Color(0xFF0B031D),
                systemNavigationBarIconBrightness: Brightness.light,
              ),
              child: SafeArea(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const _AuralisBrandMark(size: 78),
                        const SizedBox(height: 22),
                        Text(
                          'AURALIS',
                          style: context.type.titleLarge?.copyWith(
                            color: const Color(0xFFEAF5FA),
                            fontWeight: FontWeight.w800,
                            letterSpacing: 4.5,
                          ),
                        ),
                        const SizedBox(height: 10),
                        if (snapshot.hasError) ...[
                          Text(
                            context.t('Could not open your library'),
                            textAlign: TextAlign.center,
                            style: context.type.titleMedium?.copyWith(
                              color: const Color(0xFFEAF5FA),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            context.t(
                              'Restart Auralis and check that device storage is available.',
                            ),
                            textAlign: TextAlign.center,
                            style: context.muted?.copyWith(
                              color: const Color(0xFF9FB5C5),
                            ),
                          ),
                        ] else ...[
                          Text(
                            context.t('Opening your library…'),
                            style: context.muted?.copyWith(
                              color: const Color(0xFF9FB5C5),
                            ),
                          ),
                          const SizedBox(height: 22),
                          SizedBox(
                            width: 76,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: const LinearProgressIndicator(
                                minHeight: 3,
                                backgroundColor: Color(0xFF263447),
                                color: Color(0xFF42CFE2),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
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

class _AuralisBrandMark extends StatelessWidget {
  const _AuralisBrandMark({this.size = 78});

  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: const Color(0xFF081724),
      borderRadius: BorderRadius.circular(size * .265),
      border: Border.all(
        color: Color(0xFF42CFE2).withValues(alpha: .18),
      ),
      boxShadow: [
        BoxShadow(
          color: Color(0xFF42CFE2).withValues(alpha: .12),
          blurRadius: 28,
          spreadRadius: 1,
        ),
      ],
    ),
    child: CustomPaint(
      painter: _AuralisBrandMarkPainter(),
    ),
  );
}

class _AuralisBrandMarkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 144;
    canvas.save();
    canvas.scale(scale);

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTRB(13, 13, 131, 131),
        const Radius.circular(31),
      ),
      Paint()..color = const Color(0xFF102D3B),
    );

    final wave = Path()
      ..moveTo(31, 83)
      ..cubicTo(40, 83, 40, 56, 50, 56)
      ..cubicTo(60, 56, 59, 98, 72, 98)
      ..cubicTo(85, 98, 84, 41, 98, 41)
      ..cubicTo(112, 41, 110, 83, 123, 83);

    canvas.drawPath(
      wave,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 9
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: const [
            Color(0xFF7CF0E8),
            Color(0xFF42CFE2),
            Color(0xFF669BFF),
          ],
        ).createShader(const Rect.fromLTWH(25, 35, 102, 66)),
    );

    canvas.drawLine(
      const Offset(45, 111),
      const Offset(109, 111),
      Paint()
        ..color = Color(0xFFB3F4F2).withValues(alpha: .8)
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round,
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _AuralisBrandMarkPainter oldDelegate) => false;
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
      glassBlurEnabled: controller.glassBlurEnabled,
      home: child!,
    ),
  );
}

class _MaterialShell extends StatefulWidget {
  const _MaterialShell({
    required this.theme,
    required this.home,
    this.persian,
    this.glassBlurEnabled = true,
    this.backgroundImagePath,
  });
  final AuralisTheme theme;
  final bool? persian;
  final bool glassBlurEnabled;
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
          blurSigma: 0,
          overlayOpacity: .70,
          child: AuralisLanguage(
            persian: persian,
            child: Directionality(
              textDirection: persian ? TextDirection.rtl : TextDirection.ltr,
              child: GlassQuality(
                realBlurEnabled: widget.glassBlurEnabled,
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
        body: Stack(
          fit: StackFit.expand,
          clipBehavior: Clip.none,
          children: [
            NotificationListener<ScrollStartNotification>(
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
              height: MediaQuery.paddingOf(context).bottom + 122,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.transparent,
                        Colors.black.withValues(alpha: .58),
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
            _KeyboardAwareBottomControls(
              app: app,
              index: _destination.index,
              destinations: destinations,
              onSelect: (index) => _select(destinations[index]),
            ),
          ],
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
  });

  final AppController app;
  final int index;
  final List<_Destination> destinations;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.viewInsetsOf(context).bottom > 0) {
      return const SizedBox.shrink();
    }

    return PositionedDirectional(
      start: 12,
      end: 12,
      bottom: MediaQuery.paddingOf(context).bottom + 8,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          MiniPlayer(app: app),
          const SizedBox(height: 9),
          LiquidDock(
            index: index,
            items: [
              for (final item in destinations)
                (
                  label: context.t(item.label),
                  icon: item.icon,
                  activeIcon: item.activeIcon,
                ),
            ],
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
