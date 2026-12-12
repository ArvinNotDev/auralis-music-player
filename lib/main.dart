// ignore: deprecated_member_use
import 'dart:async';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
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
  });
  final AuralisTheme theme;
  final bool? persian;
  final bool glass;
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
          child: AuralisLanguage(
            persian: persian,
            child: Directionality(
              textDirection: persian ? TextDirection.rtl : TextDirection.ltr,
              child: GlassQuality(enabled: widget.glass, child: navigator!),
            ),
          ),
        ),
      ),
      home: widget.home,
    );
  }
}

const double _maxVerticalToHorizontalSwipeRatio = 0.57735026919;
const double _pageSwipeFlingVelocity = 100;

class _AngleAwareHorizontalDragGestureRecognizer
    extends HorizontalDragGestureRecognizer {
  double _verticalDistance = 0;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    _verticalDistance = 0;
    super.addAllowedPointer(event);
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event is PointerMoveEvent) {
      _verticalDistance += event.delta.dy;
    }
    super.handleEvent(event);
  }

  @override
  bool hasSufficientGlobalDistanceToAccept(
    PointerDeviceKind pointerDeviceKind,
    double? deviceTouchSlop,
  ) {
    final horizontalDistance = globalDistanceMoved.abs();
    return super.hasSufficientGlobalDistanceToAccept(
          pointerDeviceKind,
          deviceTouchSlop,
        ) &&
        _verticalDistance.abs() <=
            horizontalDistance * _maxVerticalToHorizontalSwipeRatio;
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
  bool _pageDragActive = false;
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

  void _handlePageDragStart(DragStartDetails details) {
    _pageDragActive = true;
    // A user drag takes control from any in-flight programmatic tab animation.
    _navigationRevision++;
    _programmaticPageChange = false;
  }

  void _handlePageDragUpdate(DragUpdateDetails details) {
    if (!_pageController.hasClients) return;

    final direction = Directionality.of(context);
    final logicalDelta = direction == TextDirection.ltr
        ? -(details.primaryDelta ?? 0)
        : (details.primaryDelta ?? 0);
    final position = _pageController.position;
    final target = (_pageController.offset + logicalDelta)
        .clamp(position.minScrollExtent, position.maxScrollExtent)
        .toDouble();
    _pageController.jumpTo(target);
  }

  void _handlePageDragEnd(DragEndDetails details) {
    if (!_pageDragActive) return;
    _pageDragActive = false;
    if (!_pageController.hasClients) return;

    final direction = Directionality.of(context);
    final physicalVelocity = details.primaryVelocity ?? 0;
    final logicalVelocity = direction == TextDirection.ltr
        ? -physicalVelocity
        : physicalVelocity;
    final currentPage =
        _pageController.page ?? _destination.index.toDouble();

    final targetPage = logicalVelocity.abs() > _pageSwipeFlingVelocity
        ? logicalVelocity > 0
            ? currentPage.floor() + 1
            : currentPage.ceil() - 1
        : currentPage.round();

    final targetIndex = targetPage
        .clamp(0, _Destination.values.length - 1)
        .toInt();
    _select(_Destination.values[targetIndex], scrollToTop: false);
  }

  void _handlePageDragCancel() {
    if (!_pageDragActive) return;
    _pageDragActive = false;
    if (!_pageController.hasClients) return;
    final currentPage =
        _pageController.page ?? _destination.index.toDouble();
    final targetIndex = currentPage
        .round()
        .clamp(0, _Destination.values.length - 1)
        .toInt();
    _select(_Destination.values[targetIndex], scrollToTop: false);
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
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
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
        body: Stack(
          fit: StackFit.expand,
          clipBehavior: Clip.none,
          children: [
            RawGestureDetector(
              gestures: <Type, GestureRecognizerFactory>{
                _AngleAwareHorizontalDragGestureRecognizer:
                    GestureRecognizerFactoryWithHandlers<
                      _AngleAwareHorizontalDragGestureRecognizer
                    >(
                      () => _AngleAwareHorizontalDragGestureRecognizer(),
                      (instance) {
                        instance
                          ..onStart = _handlePageDragStart
                          ..onUpdate = _handlePageDragUpdate
                          ..onEnd = _handlePageDragEnd
                          ..onCancel = _handlePageDragCancel;
                      },
                    ),
              },
              child: PageView(
                controller: _pageController,
                physics: const NeverScrollableScrollPhysics(),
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
            if (!keyboard)
              PositionedDirectional(
                start: 12,
                end: 12,
                bottom: MediaQuery.paddingOf(context).bottom + 8,
                child: Column(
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
                      onSelect: (index) => _select(destinations[index]),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  DateTime? _lastBackAt;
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
