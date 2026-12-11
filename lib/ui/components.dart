import 'dart:io';
import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as liquid;

import '../app/glass_appearance.dart';
import '../app/strings.dart';
import '../music/track.dart';
import 'liquid_glass.dart';

export 'liquid_glass.dart';

const pageInsets = EdgeInsets.fromLTRB(20, 8, 20, 24);
const gentle = Duration(milliseconds: 240);

extension AuralisStyle on BuildContext {
  ColorScheme get colors => Theme.of(this).colorScheme;
  TextTheme get type => Theme.of(this).textTheme;
  TextStyle? get muted =>
      type.bodyMedium?.copyWith(color: colors.onSurfaceVariant);
}

class AmbientBackground extends StatelessWidget {
  const AmbientBackground({required this.child, super.key});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final base = colors.surfaceContainerLowest;
    if (AuralisGlassAppearance.isLiquid(context)) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: base,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color.alphaBlend(
                colors.primary.withValues(
                  alpha: colors.brightness == Brightness.light ? .13 : .22,
                ),
                base,
              ),
              Color.alphaBlend(
                colors.secondary.withValues(
                  alpha: colors.brightness == Brightness.light ? .08 : .13,
                ),
                base,
              ),
              base,
            ],
          ),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Positioned(
              top: -150,
              right: -110,
              child: IgnorePointer(
                child: Container(
                  width: 330,
                  height: 330,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        colors.primary.withValues(alpha: .20),
                        colors.primary.withValues(alpha: 0),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: -180,
              left: -130,
              child: IgnorePointer(
                child: Container(
                  width: 390,
                  height: 390,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        colors.secondary.withValues(alpha: .17),
                        colors.secondary.withValues(alpha: 0),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            child,
          ],
        ),
      );
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.alphaBlend(
              colors.secondary.withValues(
                alpha: colors.brightness == Brightness.light ? .10 : .16,
              ),
              base,
            ),
            base,
          ],
        ),
      ),
      child: child,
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
    duration: const Duration(milliseconds: 760),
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
      child: AnimatedBuilder(
        animation: _motion,
        builder: (context, _) => Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (var index = 0; index < 3; index++)
              Container(
                width: widget.height * .19,
                height: widget.height *
                    (.28 +
                        .68 *
                            (0.5 +
                                .5 *
                                    math.sin(
                                      (_motion.value * math.pi * 2) +
                                          index * math.pi * .72,
                                    )).abs()),
                decoration: BoxDecoration(
                  color: widget.color,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
          ],
        ),
      ),
    ),
  );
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
    final paths = tracks
        .map((track) => track.artworkPath)
        .whereType<String>()
        .toSet()
        .take(4)
        .toList();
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
    super.key,
  });
  final String title;
  final String? eyebrow;
  final List<Widget> actions;
  final bool includeTopInset;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsetsDirectional.fromSTEB(
      20,
      (includeTopInset ? MediaQuery.paddingOf(context).top : 0) + 14,
      12,
      13,
    ),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (eyebrow != null) ...[
                Text(
                  eyebrow!,
                  style: context.type.labelLarge?.copyWith(
                    color: context.colors.primary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
              ],
              Text(
                title,
                style: context.type.headlineLarge,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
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
        Expanded(child: Text(title, style: context.type.titleLarge)),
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
    blur: false,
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
              color: context.colors.primary.withValues(alpha: .10),
              borderRadius: BorderRadius.circular(19),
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

Future<T?> present<T>(BuildContext context, Widget page) =>
    Navigator.of(context).push<T>(
      PageRouteBuilder<T>(
        pageBuilder: (_, _, _) => AmbientBackground(child: page),
        transitionDuration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 340),
        reverseTransitionDuration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : gentle,
        transitionsBuilder: (context, animation, _, child) {
          final eased = animation.drive(CurveTween(curve: Curves.easeOutCubic));
          return FadeTransition(
            opacity: eased,
            child: SlideTransition(
              position: eased.drive(
                Tween(begin: const Offset(0, .026), end: Offset.zero),
              ),
              child: child,
            ),
          );
        },
      ),
    );

Future<T?> sheet<T>(
  BuildContext context,
  String title,
  WidgetBuilder content, {
  double fraction = .76,
}) {
  if (AuralisGlassAppearance.isLiquid(context)) {
    return liquid.GlassModalSheet.show<T>(
      context: context,
      halfSize: fraction,
      initialState: liquid.GlassSheetState.half,
      detents: const {
        liquid.GlassSheetDetent.medium,
        liquid.GlassSheetDetent.large,
      },
      surfaceStyle: liquid.GlassSurfaceStyle.glass,
      builder: (context) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: liquid.InheritedGlassSurfaceStyle(
          surfaceStyle: liquid.GlassSurfaceStyle.solid,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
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
              Flexible(child: Builder(builder: content)),
            ],
          ),
        ),
      )
    );
  }
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    barrierColor: Colors.black.withValues(alpha: .45),
    sheetAnimationStyle: MediaQuery.disableAnimationsOf(context)
        ? AnimationStyle.noAnimation
        : const AnimationStyle(
            duration: gentle,
            reverseDuration: Duration(milliseconds: 190),
          ),
    backgroundColor: Colors.transparent,
    builder: (context) => Padding(
      padding: EdgeInsets.fromLTRB(
        10,
        8,
        10,
        8 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SafeArea(
        top: false,
        child: Glass(
          radius: 29,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight:
                  (MediaQuery.sizeOf(context).height * fraction -
                          MediaQuery.viewInsetsOf(context).bottom)
                      .clamp(180.0, double.infinity)
                      .toDouble(),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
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
                Flexible(child: Builder(builder: content)),
              ],
            ),
          ),
        ),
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
  (context) => ListView(
    shrinkWrap: true,
    padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
    children: [
      for (final item in options)
        LiquidPress(
          radius: 16,
          onTap: () => Navigator.pop(context, item.value),
          child: ListTile(
            leading: Icon(item.icon),
            title: Text(item.label),
            selected: item.selected,
            trailing: item.selected ? const Icon(Icons.check_rounded) : null,
          ),
        ),
    ],
  ),
);

Future<bool> confirm(
  BuildContext context,
  String title,
  String detail,
  String action,
) async {
  if (AuralisGlassAppearance.isLiquid(context)) {
    return (await liquid.GlassDialog.show<bool>(
          context: context,
          title: title,
          message: detail,
          barrierDismissible: true,
          actions: [
            liquid.GlassDialogAction(
              label: context.t('Cancel'),
              onPressed: () =>
                  Navigator.of(context, rootNavigator: true).pop(false),
            ),
            liquid.GlassDialogAction(
              label: action,
              isPrimary: true,
              onPressed: () =>
                  Navigator.of(context, rootNavigator: true).pop(true),
            ),
          ],
        )) ??
        false;
  }
  return (await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(detail),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(context.t('Cancel')),
            ),
            LiquidAction(
              secondary: true,
              onPressed: () => Navigator.pop(context, true),
              label: Text(action, style: TextStyle(color: context.colors.error)),
            ),
          ],
        ),
      )) ??
      false;
}

void feedback(BuildContext context, String text) {
  if (!context.mounted) return;
  if (AuralisGlassAppearance.isLiquid(context)) {
    liquid.GlassToast.show(
      context,
      message: text,
      type: liquid.GlassToastType.neutral,
      position: liquid.GlassToastPosition.bottom,
    );
    return;
  }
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
  Widget build(BuildContext context) {
    final liquidMode = AuralisGlassAppearance.isLiquid(context);
    return Scaffold(
      backgroundColor: liquidMode ? Colors.transparent : null,
      appBar: liquidMode
          ? liquid.GlassAppBar(
              title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
              leading: liquid.GlassIconButton(
                icon: const Icon(Icons.arrow_back_rounded),
                onPressed: () => Navigator.of(context).maybePop(),
                size: 44,
                iconSize: 22,
                useOwnLayer: true,
                quality: liquid.GlassQuality.standard,
                semanticLabel: context.t('Back'),
              ),
              actions: actions,
              centerTitle: false,
              surfaceStyle: liquid.GlassAppBarSurfaceStyle.fullBlur,
              backdropTint: context.colors.surface.withValues(alpha: .35),
              backdropBlurSigma: 13,
            )
          : AppBar(
              leading: BackButton(color: context.colors.onSurface),
              title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
              actions: actions,
            ),
      body: SafeArea(top: false, child: child),
    );
  }
}
