import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../app/strings.dart';
import '../music/track.dart';
import 'liquid_glass.dart';

export 'liquid_glass.dart';

const pageInsets = EdgeInsets.fromLTRB(20, 8, 20, 24);
const gentle = Duration(milliseconds: 240);

bool isLandscapePhoneLayout(BuildContext context) {
  final size = MediaQuery.sizeOf(context);
  final mobilePlatform = !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);
  return mobilePlatform && size.width > size.height;
}

double pageBottomInset(BuildContext context, {double portrait = 170}) =>
    isLandscapePhoneLayout(context) ? 24 : portrait;

double landscapePlayerPaneWidth(BuildContext context) =>
    (MediaQuery.sizeOf(context).width * .38).clamp(252.0, 340.0).toDouble();

extension AuralisStyle on BuildContext {
  ColorScheme get colors => Theme.of(this).colorScheme;
  TextTheme get type => Theme.of(this).textTheme;
  TextStyle? get muted =>
      type.bodyMedium?.copyWith(color: colors.onSurfaceVariant);
}

Widget withoutTapFeedback(BuildContext context, Widget child) => Theme(
  data: Theme.of(context).copyWith(
    splashFactory: NoSplash.splashFactory,
    splashColor: Colors.transparent,
    highlightColor: context.colors.primary.withValues(alpha: .055),
    hoverColor: context.colors.primary.withValues(alpha: .045),
    focusColor: context.colors.primary.withValues(alpha: .12),
  ),
  child: child,
);

// Shared by library search, playlist filtering and numeric metadata input.
String latinDigits(String text) => text.replaceAllMapped(RegExp('[۰-۹٠-٩]'), (m) => (m[0]!.codeUnitAt(0) & 15).toString());

final _vocalization = RegExp(r'[\u0640\u064B-\u065F\u0670\u200C\u200D]');
final _spaces = RegExp(r'\s+');
String musicSearchKey(String text) => latinDigits(text.toLowerCase()
    .replaceAll('ي', 'ی').replaceAll('ى','ی').replaceAll('ك', 'ک')
    .replaceAll(_vocalization, '').replaceAll(_spaces, ' ').trim());

class MetricPill extends StatelessWidget {
  const MetricPill(this.text, {this.active = false, super.key});
  final String text;
  final bool active;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: (active ? context.colors.primary : context.colors.onSurface).withValues(alpha: active ? .115 : .055),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Padding(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      child: Text(text, style: context.type.labelMedium?.copyWith(fontWeight: FontWeight.w700, color: active ? context.colors.primary : context.colors.onSurfaceVariant))),
  );
}

class AmbientBackground extends StatelessWidget {
  const AmbientBackground({
    required this.child,
    this.backgroundImagePath,
    this.overlayOpacity = .72,
    super.key,
  });
  final Widget child;
  final String? backgroundImagePath;
  final double overlayOpacity;

  Widget _backgroundImage() {
    final image = Image.file(
      File(backgroundImagePath!),
      fit: BoxFit.cover,
      cacheWidth: 1600,
      filterQuality: FilterQuality.low,
      gaplessPlayback: true,
      errorBuilder: (context, error, stackTrace) => const SizedBox.expand(),
    );
    return image;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final base = colors.surfaceContainerLowest;
    final hasImage = backgroundImagePath != null &&
        backgroundImagePath!.isNotEmpty;
    final overlay = hasImage
        ? base.withValues(alpha: overlayOpacity.clamp(0, 1).toDouble())
        : base;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (hasImage)
          Positioned.fill(
            child: ClipRect(
              child: RepaintBoundary(
                child: _backgroundImage(),
              ),
            ),
          ),
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color.alphaBlend(
                    colors.secondary.withValues(
                      alpha: colors.brightness == Brightness.light ? .10 : .16,
                    ),
                    overlay,
                  ),
                  overlay,
                  Color.alphaBlend(
                    colors.primary.withValues(alpha: .045),
                    overlay,
                  ),
                ],
                stops: const [0, .58, 1],
              ),
            ),
          ),
        ),
        child,
      ],
    );
  }
}

class NowPlayingEqualizer extends StatefulWidget {
  const NowPlayingEqualizer({
    this.color = Colors.white,
    this.height = 14,
    super.key,
  });

  final Color color;
  final double height;

  @override
  State<NowPlayingEqualizer> createState() => _NowPlayingEqualizerState();
}

class _NowPlayingEqualizerState extends State<NowPlayingEqualizer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1180),
  )..repeat();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _motion.stop();
    } else if (!_motion.isAnimating) {
      _motion.repeat();
    }
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: SizedBox(
      width: widget.height * 1.05,
      height: widget.height,
      child: CustomPaint(
        painter: _EqualizerPainter(motion: _motion, color: widget.color),
      ),
    ),
  );
}

class _EqualizerPainter extends CustomPainter {
  _EqualizerPainter({required this.motion, required this.color})
    : super(repaint: motion);

  final Animation<double> motion;
  final Color color;

  late final Paint _bar = Paint()..color = color;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    final barWidth = size.height * .19;
    final gap = (size.width - barWidth * 3) / 2;
    final paint = _bar;

    for (var index = 0; index < 3; index++) {
      final wave =
          (0.5 +
                  0.5 *
                      math.sin(
                        motion.value * math.pi * 2 + index * math.pi * .72,
                      ))
              .abs();
      final barHeight = size.height * (.28 + .68 * wave);
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(
          index * (barWidth + gap),
          size.height - barHeight,
          barWidth,
          barHeight,
        ),
        const Radius.circular(3),
      );
      canvas.drawRRect(rect, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _EqualizerPainter oldDelegate) =>
      oldDelegate.motion != motion || oldDelegate.color != color;
}

class Artwork extends StatelessWidget {
  const Artwork({
    this.path,
    this.icon = Icons.album_rounded,
    this.radius = 12,
    this.decodeSize = 224,
    super.key,
  });
  final String? path;
  final IconData icon;
  final double radius;
  final int decodeSize;

  @override
  Widget build(BuildContext context) {
    final file = _artworkFile(path);
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: file == null
          ? _fallback(context)
          : Image.file(
              file,
              fit: BoxFit.cover,
              width: double.infinity,
              height: double.infinity,
              cacheWidth: decodeSize,
              cacheHeight: decodeSize,
              filterQuality: FilterQuality.medium,
              gaplessPlayback: true,
              excludeFromSemantics: true,
              errorBuilder: (_, _, _) => _fallback(context),
            ),
    );
  }

  Widget _fallback(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) => DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.alphaBlend(
              context.colors.primary.withValues(alpha: .21),
              context.colors.surfaceContainerHigh,
            ),
            context.colors.surface,
          ],
        ),
      ),
      child: CustomPaint(
        foregroundPainter: LensCoating(
          context.colors.brightness == Brightness.light,
          radius: radius,
          accent: context.colors.secondary,
          sheen: .53,
        ),
        child: Center(
          child: Icon(
            icon,
            size: (bounds.biggest.shortestSide * .47)
                .clamp(18.0, 94.0)
                .toDouble(),
            color: context.colors.primary,
          ),
        ),
      ),
    ),
  );
}

File? _artworkFile(String? source) {
  if (source == null || source.isEmpty) return null;
  final uri = Uri.tryParse(source);
  if (uri?.scheme == 'file') return File.fromUri(uri!);
  if (uri == null || uri.scheme.isEmpty) return File(source);
  return null;
}

String? artworkPath(Uri? uri) =>
    uri != null && uri.scheme == 'file' ? uri.toFilePath() : null;
String? coverOf(List<Track> tracks) =>
    tracks.map((track) => track.artworkPath).whereType<String>().firstOrNull;

class PlaylistCover extends StatelessWidget {
  const PlaylistCover(this.tracks, {super.key});
  final List<Track> tracks;

  @override
  Widget build(BuildContext context) {
    final distinct = <String>{};
    for (final track in tracks) {
      final path = track.artworkPath;
      if (path == null || path.isEmpty) continue;
      distinct.add(path);
      if (distinct.length == 4) break;
    }
    final paths = distinct.toList(growable: false);
    if (paths.length < 4) {
      return Artwork(
        path: paths.firstOrNull,
        radius: 20,
        decodeSize: 560,
        icon: Icons.queue_music_rounded,
      );
    }
    Widget row(int start) => Expanded(
      child: Row(
        children: [
          for (var i = start; i < start + 2; i++)
            Expanded(child: Artwork(path: paths[i], radius: 0)),
        ],
      ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: Column(children: [row(0), row(2)]),
    );
  }
}

class PageHeader extends StatelessWidget {
  const PageHeader(
    this.title, {
    this.eyebrow,
    this.actions = const [],
    this.includeTopInset = true,
    this.compact = false,
    super.key,
  });
  final String title;
  final String? eyebrow;
  final List<Widget> actions;
  final bool includeTopInset;
  final bool compact;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsetsDirectional.fromSTEB(
      20,
      compact
          ? 8
          : (includeTopInset ? MediaQuery.paddingOf(context).top : 0) + 14,
      12,
      compact ? 6 : 13,
    ),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (eyebrow != null) ...[
                AnimatedSwitcher(
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 220),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  transitionBuilder: (child, animation) => FadeTransition(
                    opacity: animation,
                    child: SlideTransition(
                      position: Tween<Offset>(
                        begin: const Offset(0, .12),
                        end: Offset.zero,
                      ).animate(
                        CurvedAnimation(
                          parent: animation,
                          curve: Curves.easeOutCubic,
                        ),
                      ),
                      child: child,
                    ),
                  ),
                  child: Text(
                    eyebrow!,
                    key: ValueKey(eyebrow),
                    style: context.type.labelLarge?.copyWith(
                      color: context.colors.primary,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                SizedBox(height: compact ? 2 : 4),
              ],
              Semantics(header: true, child: Text(
                title,
                style: (compact
                        ? context.type.headlineMedium
                        : context.type.headlineLarge)
                    ?.copyWith(fontWeight: FontWeight.w800, height: 1.16),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              )),
            ],
          ),
        ),
        ...actions,
      ],
    ),
  );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {this.action, super.key});
  final String title;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12, bottom: 8),
    child: Row(
      children: [
        Expanded(child: Semantics(header: true, child: Text(title, style: context.type.titleLarge?.copyWith(fontWeight: FontWeight.w700)))),
        ?action,
      ],
    ),
  );
}

class BlankState extends StatelessWidget {
  const BlankState({
    required this.icon,
    required this.title,
    required this.detail,
    this.action,
    super.key,
  });
  final IconData icon;
  final String title;
  final String detail;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Glass(
    radius: 27,
    elevation: false,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 30),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 62,
            height: 62,
            decoration: BoxDecoration(
              gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [context.colors.primary.withValues(alpha: .16), context.colors.secondary.withValues(alpha: .055)]),
              borderRadius: BorderRadius.circular(21),
            ),
            child: Icon(icon, size: 29, color: context.colors.primary),
          ),
          const SizedBox(height: 16),
          Text(
            title,
            textAlign: TextAlign.center,
            style: context.type.titleLarge,
          ),
          const SizedBox(height: 7),
          Text(detail, textAlign: TextAlign.center, style: context.muted),
          if (action != null) ...[const SizedBox(height: 16), action!],
        ],
      ),
    ),
  );
}

Future<T?> present<T>(
  BuildContext context,
  Widget page, {
  bool animate = true,
}) {
  final animationsEnabled =
      animate && !MediaQuery.disableAnimationsOf(context);
  return Navigator.of(context).push<T>(
    PageRouteBuilder<T>(
      pageBuilder: (_, _, _) => AmbientBackground(child: page),
      transitionDuration: animationsEnabled
          ? const Duration(milliseconds: 340)
          : Duration.zero,
      reverseTransitionDuration: animationsEnabled ? gentle : Duration.zero,
      transitionsBuilder: (context, animation, _, child) {
        final eased = animation.drive(CurveTween(curve: Curves.easeOutCubic));
        return SlideTransition(
          position: eased.drive(
            Tween(begin: const Offset(0, .026), end: Offset.zero),
          ),
          child: ScaleTransition(
            scale: eased.drive(Tween(begin: .985, end: 1.0)),
            child: child,
          ),
        );
      },
    ),
  );
}

typedef SheetContentBuilder = Widget Function(
  BuildContext context,
  ScrollController scrollController,
);

Widget _sheetSurface(
  BuildContext context,
  String title,
  SheetContentBuilder content,
  ScrollController scrollController,
) => Padding(
  padding: EdgeInsets.fromLTRB(
    isLandscapePhoneLayout(context) ? 14 : 10,
    isLandscapePhoneLayout(context) ? 12 : 8,
    isLandscapePhoneLayout(context) ? 14 : 10,
    isLandscapePhoneLayout(context)
        ? 8
        : 8 + MediaQuery.viewInsetsOf(context).bottom,
  ),
  child: SafeArea(
    top: false,
    child: Glass(
      radius: isLandscapePhoneLayout(context) ? 26 : 29,
      role: GlassRole.floating,
      elevation: true,
      child: Column(
        children: [
          const SizedBox(height: 9),
          Container(
            width: 32,
            height: 4,
            decoration: BoxDecoration(
              color: context.colors.outline,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(18, 4, 8, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: context.type.titleLarge,
                  ),
                ),
                LiquidIcon(
                  tooltip: context.t('Done'),
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
          ),
          const SizedBox(height: 2),
          Expanded(child: content(context, scrollController)),
        ],
      ),
    ),
  ),
);

Future<T?> sheet<T>(
  BuildContext context,
  String title,
  SheetContentBuilder content, {
  double fraction = .76,
}) {
  if (isLandscapePhoneLayout(context)) {
    return showDialog<T>(
      context: context,
      barrierDismissible: true,
      barrierColor: Colors.black.withValues(alpha: .48),
      builder: (dialogContext) {
        final size = MediaQuery.sizeOf(dialogContext);
        final viewInsets = MediaQuery.viewInsetsOf(dialogContext);
        final availableHeight = (size.height - viewInsets.vertical - 36)
            .clamp(0.0, size.height)
            .toDouble();
        final availableWidth = (size.width - viewInsets.horizontal - 36)
            .clamp(0.0, size.width)
            .toDouble();
        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 12,
          ),
          child: SizedBox(
            width: math.min(math.min(size.width * .78, availableWidth), 620.0),
            height: math.min(size.height * .88, availableHeight),
            child: DraggableScrollableSheet(
              expand: true,
              initialChildSize: 1,
              minChildSize: 1,
              maxChildSize: 1,
              builder: (context, scrollController) => _sheetSurface(
                context,
                title,
                content,
                scrollController,
              ),
            ),
          ),
        );
      },
    );
  }

  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    enableDrag: true,
    barrierColor: Colors.black.withValues(alpha: .45),
    sheetAnimationStyle: MediaQuery.disableAnimationsOf(context)
        ? AnimationStyle.noAnimation
        : const AnimationStyle(
            duration: gentle,
            reverseDuration: Duration(milliseconds: 190),
          ),
    backgroundColor: Colors.transparent,
    builder: (context) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: fraction.clamp(.28, .95).toDouble(),
      minChildSize: .10,
      maxChildSize: .96,
      shouldCloseOnMinExtent: true,
      builder: (context, scrollController) => _sheetSurface(
        context,
        title,
        content,
        scrollController,
      ),
    ),
  );
}

Future<T?> options<T>(
  BuildContext context,
  String title,
  List<({T value, String label, IconData icon, bool selected})> options,
) => sheet<T>(
  context,
  title,
  (context, scrollController) => ListView(
    controller: scrollController,
    shrinkWrap: true,
    padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
    children: [
      for (final item in options)
        withoutTapFeedback(context, LiquidPress(
          radius: 16,
          onTap: () => Navigator.pop(context, item.value),
          child: ListTile(
            leading: Icon(item.icon),
            title: Text(item.label),
            selected: item.selected,
            trailing: item.selected ? const Icon(Icons.check_rounded) : null,
          ),
        )),
    ],
  ),
);

Future<bool> confirm(
  BuildContext context,
  String title,
  String detail,
  String action,
) async =>
    (await showDialog<bool>(
      context: context,
      useSafeArea: true,
      builder: (context) {
        final colors = context.colors;
        final landscape = isLandscapePhoneLayout(context);
        final size = MediaQuery.sizeOf(context);
        return AlertDialog(
          scrollable: landscape,
          insetPadding: EdgeInsets.symmetric(
            horizontal: landscape
                ? (size.width * .15).clamp(28.0, 112.0).toDouble()
                : 40,
            vertical: landscape ? 12 : 24,
          ),
          icon: DecoratedBox(
            decoration: BoxDecoration(
              color: colors.errorContainer,
              shape: BoxShape.circle,
            ),
            child: SizedBox.square(
              dimension: 54,
              child: Icon(
                Icons.delete_outline_rounded,
                color: colors.error,
                size: 27,
              ),
            ),
          ),
          iconPadding: EdgeInsets.only(
            top: landscape ? 12 : 24,
            bottom: 8,
          ),
          title: Text(title, textAlign: TextAlign.center),
          titlePadding: const EdgeInsets.fromLTRB(24, 0, 24, 10),
          content: DecoratedBox(
            decoration: BoxDecoration(
              color: colors.surfaceContainerHigh.withValues(alpha: .55),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Text(
                detail,
                textAlign: TextAlign.center,
                style: context.type.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                  height: 1.5,
                ),
              ),
            ),
          ),
          contentPadding: EdgeInsets.fromLTRB(
            landscape ? 18 : 24,
            0,
            landscape ? 18 : 24,
            landscape ? 12 : 20,
          ),
          actionsAlignment: MainAxisAlignment.center,
          actionsPadding: EdgeInsets.fromLTRB(
            landscape ? 16 : 20,
            0,
            landscape ? 16 : 20,
            landscape ? 12 : 20,
          ),
          actions: [
            SizedBox(
              height: 48,
              child: OutlinedButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(context.t('Cancel')),
              ),
            ),
            SizedBox(
              height: 48,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: colors.error,
                  foregroundColor: colors.onError,
                ),
                onPressed: () => Navigator.pop(context, true),
                icon: const Icon(Icons.delete_outline_rounded, size: 19),
                label: Text(action),
              ),
            ),
          ],
        );
      },
    )) ??
    false;

void feedback(BuildContext context, String text) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(content: Text(text), behavior: SnackBarBehavior.floating),
    );
}

Future<void> attempt(
  BuildContext context,
  Future<void> Function() operation, {
  String error = 'Something went wrong. Please try again.',
}) async {
  try {
    await operation();
  } on Exception {
    if (context.mounted) feedback(context, context.t(error));
  }
}

const playbackError =
    'Unable to play this track. Check that the audio file is still accessible.';

class DetailPage extends StatelessWidget {
  const DetailPage({
    required this.title,
    required this.child,
    this.actions = const [],
    super.key,
  });
  final String title;
  final List<Widget> actions;
  final Widget child;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      leading: BackButton(color: context.colors.onSurface),
      title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      actions: actions,
    ),
    body: SafeArea(top: false, child: child),
  );
}
