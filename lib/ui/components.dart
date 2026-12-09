import 'dart:io';
import 'dart:ui';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../app/strings.dart';
import '../music/track.dart';

const pageInsets = EdgeInsets.fromLTRB(20, 8, 20, 24);
const gentle = Duration(milliseconds: 240);

extension AuralisStyle on BuildContext {
  ColorScheme get colors => Theme.of(this).colorScheme;
  TextTheme get type => Theme.of(this).textTheme;
  TextStyle? get muted =>
      type.bodyMedium?.copyWith(color: colors.onSurfaceVariant);
}

class Glass extends StatelessWidget {
  const Glass({
    required this.child,
    this.radius = 24,
    this.elevation = true,
    super.key,
  });
  final Widget child;
  final double radius;
  final bool elevation;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final shape = BorderRadius.circular(radius);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: shape,
        boxShadow: elevation
            ? [
                BoxShadow(
                  color: colors.shadow.withValues(alpha: .18),
                  blurRadius: 18,
                  offset: const Offset(0, 5),
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: shape,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: shape,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  colors.surfaceContainerHigh.withValues(alpha: .94),
                  colors.surface.withValues(alpha: .86),
                ],
              ),
              border: Border.all(
                color: colors.onSurface.withValues(alpha: .15),
              ),
            ),
            child: Material(type: MaterialType.transparency, child: child),
          ),
        ),
      ),
    );
  }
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
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(radius),
    child: path == null
        ? _fallback(context)
        : Image.file(
            File(path!),
            fit: BoxFit.cover,
            width: double.infinity,
            height: double.infinity,
            cacheWidth: decodeSize,
            gaplessPlayback: false,
            excludeFromSemantics: true,
            errorBuilder: (_, _, _) => _fallback(context),
          ),
  );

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
  );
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
    super.key,
  });
  final String title;
  final String? eyebrow;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.fromSTEB(20, 14, 12, 13),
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
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 30),
    decoration: BoxDecoration(
      color: context.colors.surface,
      borderRadius: BorderRadius.circular(24),
      border: Border.all(color: context.colors.outlineVariant),
    ),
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
  );
}

Future<T?> present<T>(
  BuildContext context,
  Widget page, {
  bool player = false,
}) => Navigator.of(context).push<T>(
  PageRouteBuilder<T>(
    pageBuilder: (_, _, _) => page,
    transitionDuration: const Duration(milliseconds: 340),
    reverseTransitionDuration: gentle,
    transitionsBuilder: (context, animation, _, child) {
      final eased = animation.drive(CurveTween(curve: Curves.easeOutCubic));
      return FadeTransition(
        opacity: eased,
        child: SlideTransition(
          position: eased.drive(
            Tween(begin: Offset(0, player ? .10 : .026), end: Offset.zero),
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
}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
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
                    IconButton(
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
        ListTile(
          leading: Icon(item.icon),
          title: Text(item.label),
          selected: item.selected,
          trailing: item.selected ? const Icon(Icons.check_rounded) : null,
          onTap: () => Navigator.pop(context, item.value),
        ),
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
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(detail),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.t('Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(
              backgroundColor: context.colors.error,
              foregroundColor: context.colors.onError,
            ),
            child: Text(action),
          ),
        ],
      ),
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
