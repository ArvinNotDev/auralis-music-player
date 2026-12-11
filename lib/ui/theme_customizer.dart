import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as liquid;

import '../app/auralis_theme.dart';
import '../app/glass_appearance.dart';
import '../app/strings.dart';
import '../music/app_controller.dart';
import 'components.dart';

class ThemeGalleryPage extends StatelessWidget {
  const ThemeGalleryPage({required this.app, super.key});

  final AppController app;

  void _create(BuildContext context) {
    final base = app.currentTheme;
    final theme = base.copyWith(
      id: 'custom:' + DateTime.now().microsecondsSinceEpoch.toString(),
      name: 'My theme',
      description: 'Custom color palette',
    );
    unawaited(
      present<void>(
        context,
        ThemeEditorPage(app: app, initialTheme: theme),
      ).then((_) {}),
    );
  }

  Future<void> _edit(BuildContext context, AuralisTheme theme) =>
      present<void>(context, ThemeEditorPage(app: app, initialTheme: theme));

  Future<void> _delete(BuildContext context, AuralisTheme theme) async {
    final accepted = await confirm(
      context,
      context.t('Delete this theme?'),
      theme.name + ' · ' + context.t('This preset will be removed from this device.'),
      context.t('Delete'),
    );
    if (!context.mounted || !accepted) return;
    await attempt(context, () => app.deleteCustomTheme(theme.id));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: app,
    builder: (context, _) => DetailPage(
      title: context.t('Theme'),
      child: ListView(
        padding: pageInsets,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.t('Make it yours'),
                  style: context.type.headlineLarge,
                ),
                const SizedBox(height: 6),
                Text(
                  context.t('Choose a built-in palette or create your own colors.'),
                  style: context.muted,
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: AuralisGlassAppearance.isLiquid(context)
                      ? LiquidAction.icon(
                          onPressed: () => _create(context),
                          icon: const Icon(Icons.add_rounded),
                          label: Text(context.t('Create custom theme')),
                        )
                      : FilledButton.icon(
                          onPressed: () => _create(context),
                          icon: const Icon(Icons.add_rounded),
                          label: Text(context.t('Create custom theme')),
                        ),
                ),
              ],
            ),
          ),
          SectionTitle(context.t('Built-in themes')),
          for (final preset in ThemePreset.values)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _ThemeCard(
                theme: preset.palette,
                selected: app.currentTheme.id == preset.palette.id,
                onSelect: () => attempt(
                  context,
                  () => app.selectTheme(preset.palette.id),
                ),
              ),
            ),
          SectionTitle(context.t('Your presets')),
          if (app.customThemes.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 7, bottom: 14),
              child: BlankState(
                icon: Icons.color_lens_outlined,
                title: context.t('No custom themes yet'),
                detail: context.t(
                  'Create a palette, choose every color, and save it here for later.',
                ),
              ),
            )
          else
            for (final theme in app.customThemes)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _ThemeCard(
                  theme: theme,
                  selected: app.currentTheme.id == theme.id,
                  onSelect: () => attempt(
                    context,
                    () => app.selectTheme(theme.id),
                  ),
                  onEdit: () => _edit(context, theme),
                  onDelete: () => _delete(context, theme),
                ),
              ),
          const SizedBox(height: 10),
        ],
      ),
    ),
  );
}

class _ThemeCard extends StatelessWidget {
  const _ThemeCard({
    required this.theme,
    required this.selected,
    required this.onSelect,
    this.onEdit,
    this.onDelete,
  });

  final AuralisTheme theme;
  final bool selected;
  final VoidCallback onSelect;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) => Material(
    color: theme.background,
    borderRadius: BorderRadius.circular(21),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onSelect,
      child: AnimatedContainer(
        duration: gentle,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(21),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [theme.surface, theme.background],
          ),
          border: Border.all(
            color: selected
                ? theme.accent
                : theme.mutedForeground.withValues(alpha: .27),
            width: selected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            SizedBox(width: 82, child: _ThemeMiniPreview(theme: theme)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.t(theme.name),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.type.titleMedium?.copyWith(
                      color: theme.foreground,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    context.t(theme.description),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: context.type.bodySmall?.copyWith(
                      color: theme.mutedForeground,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 5,
                    children: [
                      for (final color in [
                        theme.accent,
                        theme.secondaryAccent,
                        theme.surface,
                        theme.raisedSurface,
                      ])
                        Container(
                          width: 13,
                          height: 13,
                          decoration: BoxDecoration(
                            color: color,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: theme.mutedForeground.withValues(alpha: .4),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            if (onEdit != null && onDelete != null)
              AuralisGlassAppearance.isLiquid(context)
                  ? LiquidIcon(
                      tooltip: context.t('Theme actions'),
                      color: theme.foreground,
                      onPressed: () async {
                        final action = await options<String>(
                          context,
                          context.t('Theme actions'),
                          [
                            (
                              value: 'edit',
                              label: context.t('Edit'),
                              icon: Icons.edit_outlined,
                              selected: false,
                            ),
                            (
                              value: 'delete',
                              label: context.t('Delete'),
                              icon: Icons.delete_outline_rounded,
                              selected: false,
                            ),
                          ],
                        );
                        if (!context.mounted || action == null) return;
                        if (action == 'edit') onEdit!();
                        if (action == 'delete') onDelete!();
                      },
                      icon: const Icon(Icons.more_vert_rounded),
                    )
                  : PopupMenuButton<String>(
                      tooltip: context.t('Theme actions'),
                      icon: Icon(Icons.more_vert_rounded, color: theme.foreground),
                      color: theme.surface,
                      onSelected: (action) {
                        if (action == 'edit') onEdit!();
                        if (action == 'delete') onDelete!();
                      },
                      itemBuilder: (context) => [
                        PopupMenuItem(
                          value: 'edit',
                          child: Row(
                            children: [
                              const Icon(Icons.edit_outlined, size: 19),
                              const SizedBox(width: 10),
                              Text(context.t('Edit')),
                            ],
                          ),
                        ),
                        PopupMenuItem(
                          value: 'delete',
                          child: Row(
                            children: [
                              const Icon(Icons.delete_outline_rounded, size: 19),
                              const SizedBox(width: 10),
                              Text(context.t('Delete')),
                            ],
                          ),
                        ),
                      ],
                    )
            else
              Icon(
                selected
                    ? Icons.check_circle_rounded
                    : Icons.radio_button_unchecked_rounded,
                size: 21,
                color: selected ? theme.accent : theme.mutedForeground,
              ),
          ],
        ),
      ),
    ),
  );
}

class _ThemeMiniPreview extends StatelessWidget {
  const _ThemeMiniPreview({required this.theme});

  final AuralisTheme theme;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      padding: const EdgeInsets.all(7),
      decoration: BoxDecoration(
        color: theme.background,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(
          color: theme.mutedForeground.withValues(alpha: .22),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Auralis',
            maxLines: 1,
            style: TextStyle(
              color: theme.foreground,
              fontSize: 10,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 5),
          Container(
            height: 36,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(7),
              gradient: LinearGradient(
                colors: [
                  theme.raisedSurface,
                  theme.accent.withValues(alpha: .35),
                ],
              ),
            ),
            child: Icon(Icons.album_rounded, size: 22, color: theme.accent),
          ),
          const SizedBox(height: 5),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
            decoration: BoxDecoration(
              color: theme.raisedSurface,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Container(
                    height: 3,
                    decoration: BoxDecoration(
                      color: theme.foreground.withValues(alpha: .67),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Icon(Icons.play_circle_fill_rounded, size: 14, color: theme.accent),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class ThemeEditorPage extends StatefulWidget {
  const ThemeEditorPage({
    required this.app,
    required this.initialTheme,
    super.key,
  });

  final AppController app;
  final AuralisTheme initialTheme;

  @override
  State<ThemeEditorPage> createState() => _ThemeEditorPageState();
}

class _ThemeEditorPageState extends State<ThemeEditorPage> {
  late final TextEditingController _nameController;
  late AuralisTheme _draft;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _draft = widget.initialTheme;
    _nameController = TextEditingController(text: _draft.name);
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _pickColor(
    String label,
    Color current,
    AuralisTheme Function(Color) update,
  ) async {
    final selected = await sheet<Color>(
      context,
      context.t(label),
      (_) => _ColorPickerContents(initialColor: current),
      fraction: .9,
    );
    if (!mounted || selected == null) return;
    setState(() => _draft = update(selected));
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      feedback(context, context.t('Enter a name for this theme.'));
      return;
    }
    if (name.length > 32) {
      feedback(context, context.t('Theme names can contain up to 32 characters.'));
      return;
    }

    setState(() => _saving = true);
    try {
      await widget.app.saveCustomTheme(_draft.copyWith(name: name));
      if (mounted) Navigator.of(context).pop();
    } on Exception {
      if (mounted) feedback(context, context.t('Theme could not be saved.'));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => DetailPage(
    title: context.t('Customize theme'),
    actions: [
      AuralisGlassAppearance.isLiquid(context)
          ? LiquidAction(
              secondary: true,
              onPressed: _saving ? null : _save,
              label: Text(context.t('Save')),
            )
          : TextButton(
              onPressed: _saving ? null : _save,
              child: Text(context.t('Save')),
            ),
      const SizedBox(width: 8),
    ],
    child: ListView(
      padding: pageInsets,
      children: [
        AuralisGlassAppearance.isLiquid(context)
            ? liquid.GlassTextField(
                controller: _nameController,
                placeholder: context.t('Give your palette a name'),
                prefixIcon: Icon(
                  Icons.drive_file_rename_outline_rounded,
                  color: context.colors.onSurfaceVariant,
                ),
                maxLength: 32,
                textCapitalization: TextCapitalization.words,
                useOwnLayer: true,
                quality: liquid.GlassQuality.standard,
                surfaceStyle: liquid.GlassSurfaceStyle.glass,
                textStyle: context.type.bodyLarge?.copyWith(
                  color: context.colors.onSurface,
                ),
                placeholderStyle: context.muted,
              )
            : TextField(
                controller: _nameController,
                maxLength: 32,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(
                  labelText: context.t('Preset name'),
                  hintText: context.t('Give your palette a name'),
                  prefixIcon: const Icon(
                    Icons.drive_file_rename_outline_rounded,
                  ),
                ),
              ),
        const SizedBox(height: 8),
        _LivePalettePreview(theme: _draft),
        const SizedBox(height: 8),
        SectionTitle(context.t('Choose every color')),
        Text(
          context.t(
            'Each color is independent. Changes are previewed here and applied to the app when you save.',
          ),
          style: context.muted,
        ),
        const SizedBox(height: 12),
        _ColorRoleTile(
          title: 'Background',
          detail: 'Main app background',
          color: _draft.background,
          onTap: () => _pickColor(
            'Background color',
            _draft.background,
            (color) => _draft.copyWith(background: color),
          ),
        ),
        _ColorRoleTile(
          title: 'Surface',
          detail: 'Cards, sheets and panels',
          color: _draft.surface,
          onTap: () => _pickColor(
            'Surface color',
            _draft.surface,
            (color) => _draft.copyWith(surface: color),
          ),
        ),
        _ColorRoleTile(
          title: 'Raised surface',
          detail: 'Elevated cards and controls',
          color: _draft.raisedSurface,
          onTap: () => _pickColor(
            'Raised surface color',
            _draft.raisedSurface,
            (color) => _draft.copyWith(raisedSurface: color),
          ),
        ),
        _ColorRoleTile(
          title: 'Primary accent',
          detail: 'Main actions, selection and progress',
          color: _draft.accent,
          onTap: () => _pickColor(
            'Primary accent color',
            _draft.accent,
            (color) => _draft.copyWith(accent: color),
          ),
        ),
        _ColorRoleTile(
          title: 'Secondary accent',
          detail: 'Secondary actions and ambient highlights',
          color: _draft.secondaryAccent,
          onTap: () => _pickColor(
            'Secondary accent color',
            _draft.secondaryAccent,
            (color) => _draft.copyWith(secondaryAccent: color),
          ),
        ),
        _ColorRoleTile(
          title: 'Main text',
          detail: 'Titles and primary content',
          color: _draft.foreground,
          onTap: () => _pickColor(
            'Main text color',
            _draft.foreground,
            (color) => _draft.copyWith(foreground: color),
          ),
        ),
        _ColorRoleTile(
          title: 'Muted text',
          detail: 'Descriptions, hints and inactive labels',
          color: _draft.mutedForeground,
          onTap: () => _pickColor(
            'Muted text color',
            _draft.mutedForeground,
            (color) => _draft.copyWith(mutedForeground: color),
          ),
        ),
        const SizedBox(height: 14),
        _ContrastSummary(theme: _draft),
        const SizedBox(height: 20),
        AuralisGlassAppearance.isLiquid(context)
            ? LiquidAction.icon(
                onPressed: _saving ? null : _save,
                icon: const Icon(Icons.save_rounded),
                label: Text(context.t('Save preset')),
              )
            : FilledButton.icon(
                onPressed: _saving ? null : _save,
                icon: const Icon(Icons.save_rounded),
                label: Text(context.t('Save preset')),
              ),
        const SizedBox(height: 12),
      ],
    ),
  );
}

class _LivePalettePreview extends StatelessWidget {
  const _LivePalettePreview({required this.theme});

  final AuralisTheme theme;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: theme.background,
      borderRadius: BorderRadius.circular(22),
      border: Border.all(
        color: theme.mutedForeground.withValues(alpha: .35),
      ),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.graphic_eq_rounded, color: theme.accent, size: 21),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Auralis',
                style: TextStyle(
                  color: theme.foreground,
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            Text(
              context.t(theme.isLight ? 'Light' : 'Dark'),
              style: TextStyle(
                color: theme.mutedForeground,
                fontSize: 10,
                fontWeight: FontWeight.w700,
                letterSpacing: 1,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: theme.surface,
            borderRadius: BorderRadius.circular(15),
          ),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: theme.raisedSurface,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.album_rounded, color: theme.accent),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.t('Now Playing'),
                      style: TextStyle(
                        color: theme.foreground,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      context.t('Custom palette preview'),
                      style: TextStyle(color: theme.mutedForeground, fontSize: 12),
                    ),
                  ],
                ),
              ),
              Icon(Icons.play_circle_fill_rounded, color: theme.accent, size: 29),
            ],
          ),
        ),
        const SizedBox(height: 11),
        Row(
          children: [
            Expanded(
              child: Container(
                height: 5,
                decoration: BoxDecoration(
                  color: theme.accent,
                  borderRadius: BorderRadius.circular(5),
                ),
              ),
            ),
            const SizedBox(width: 5),
            Expanded(
              child: Container(
                height: 5,
                decoration: BoxDecoration(
                  color: theme.mutedForeground.withValues(alpha: .3),
                  borderRadius: BorderRadius.circular(5),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 9),
        Row(
          children: [
            _AccentChip(color: theme.accent, label: 'Primary'),
            const SizedBox(width: 7),
            _AccentChip(color: theme.secondaryAccent, label: 'Secondary'),
          ],
        ),
      ],
    ),
  );
}

class _AccentChip extends StatelessWidget {
  const _AccentChip({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
    decoration: BoxDecoration(
      color: color.withValues(alpha: .16),
      borderRadius: BorderRadius.circular(30),
      border: Border.all(color: color.withValues(alpha: .65)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          context.t(label),
          style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.w700),
        ),
      ],
    ),
  );
}

class _ContrastSummary extends StatelessWidget {
  const _ContrastSummary({required this.theme});

  final AuralisTheme theme;

  @override
  Widget build(BuildContext context) {
    final surfaces = [theme.background, theme.surface, theme.raisedSurface];
    final mainRatio = surfaces
        .map((surface) => _contrastRatio(theme.foreground, surface))
        .reduce((first, second) => math.min(first, second).toDouble());
    final mutedRatio = surfaces
        .map((surface) => _contrastRatio(theme.mutedForeground, surface))
        .reduce((first, second) => math.min(first, second).toDouble());
    final mainPasses = mainRatio >= 4.5;
    final mutedPasses = mutedRatio >= 4.5;
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: context.colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.t('Text contrast'), style: context.type.titleSmall),
          const SizedBox(height: 5),
          _ContrastLine(
            label: context.t('Main text'),
            ratio: mainRatio,
            passes: mainPasses,
          ),
          _ContrastLine(
            label: context.t('Muted text'),
            ratio: mutedRatio,
            passes: mutedPasses,
          ),
          if (!mainPasses || !mutedPasses) ...[
            const SizedBox(height: 5),
            Text(
              context.t('Low contrast may make text difficult to read.'),
              style: context.type.bodySmall?.copyWith(color: context.colors.error),
            ),
          ],
        ],
      ),
    );
  }

  double _contrastRatio(Color foreground, Color background) {
    final first = foreground.computeLuminance();
    final second = background.computeLuminance();
    return (math.max(first, second) + .05) / (math.min(first, second) + .05);
  }
}

class _ContrastLine extends StatelessWidget {
  const _ContrastLine({
    required this.label,
    required this.ratio,
    required this.passes,
  });

  final String label;
  final double ratio;
  final bool passes;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 5),
    child: Row(
      children: [
        Expanded(child: Text(label, style: context.muted)),
        Text(
          ratio.toStringAsFixed(2) + ':1',
          style: TextStyle(
            color: passes ? context.colors.primary : context.colors.error,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(width: 7),
        Icon(
          passes ? Icons.check_circle_rounded : Icons.warning_amber_rounded,
          size: 17,
          color: passes ? context.colors.primary : context.colors.error,
        ),
      ],
    ),
  );
}

class _ColorRoleTile extends StatelessWidget {
  const _ColorRoleTile({
    required this.title,
    required this.detail,
    required this.color,
    required this.onTap,
  });

  final String title;
  final String detail;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Material(
      color: context.colors.surfaceContainerLow,
      borderRadius: BorderRadius.circular(17),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(17),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
          child: Row(
            children: [
              Container(
                width: 37,
                height: 37,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(
                    color: context.colors.outlineVariant,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(context.t(title), style: context.type.titleSmall),
                    const SizedBox(height: 2),
                    Text(context.t(detail), style: context.muted),
                  ],
                ),
              ),
              Text(
                '#' + _hexColor(color),
                style: context.type.labelMedium,
              ),
              const SizedBox(width: 5),
              const Icon(Icons.chevron_right_rounded, size: 19),
            ],
          ),
        ),
      ),
    ),
  );
}

class _ColorPickerContents extends StatefulWidget {
  const _ColorPickerContents({required this.initialColor});

  final Color initialColor;

  @override
  State<_ColorPickerContents> createState() => _ColorPickerContentsState();
}

class _ColorPickerContentsState extends State<_ColorPickerContents> {
  late HSVColor _hsv;
  late Color _color;
  late final TextEditingController _hexController;
  bool _hexValid = true;

  @override
  void initState() {
    super.initState();
    _color = widget.initialColor;
    _hsv = HSVColor.fromColor(_color);
    _hexController = TextEditingController(text: _hexColor(_color));
  }

  @override
  void dispose() {
    _hexController.dispose();
    super.dispose();
  }

  void _setFromHsv(HSVColor value) {
    setState(() {
      _hsv = value;
      _color = value.toColor();
      _hexController.text = _hexColor(_color);
      _hexValid = true;
    });
  }

  void _setFromHex(String value) {
    final parsed = _parseHex(value);
    setState(() {
      _hexValid = parsed != null;
      if (parsed != null) {
        _color = parsed;
        _hsv = HSVColor.fromColor(parsed);
      }
    });
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(18, 5, 18, 18),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 62,
          decoration: BoxDecoration(
            color: _color,
            borderRadius: BorderRadius.circular(15),
            border: Border.all(color: context.colors.outlineVariant),
          ),
        ),
        const SizedBox(height: 13),
        if (AuralisGlassAppearance.isLiquid(context)) ...[
          Text(
            context.t('HEX color'),
            style: context.type.labelLarge,
          ),
          const SizedBox(height: 5),
          liquid.GlassTextField(
            controller: _hexController,
            placeholder: 'RRGGBB',
            prefixIcon: const Text('#'),
            maxLength: 6,
            textCapitalization: TextCapitalization.characters,
            keyboardType: TextInputType.visiblePassword,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp('[0-9a-fA-F]')),
              LengthLimitingTextInputFormatter(6),
            ],
            onChanged: _setFromHex,
            useOwnLayer: true,
            quality: liquid.GlassQuality.standard,
            surfaceStyle: liquid.GlassSurfaceStyle.glass,
            textStyle: context.type.bodyLarge?.copyWith(
              color: context.colors.onSurface,
            ),
            placeholderStyle: context.muted,
          ),
        ] else
          TextField(
            controller: _hexController,
            maxLength: 6,
            textCapitalization: TextCapitalization.characters,
            keyboardType: TextInputType.visiblePassword,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp('[0-9a-fA-F]')),
              LengthLimitingTextInputFormatter(6),
            ],
            decoration: InputDecoration(
              labelText: context.t('HEX color'),
              prefixText: '#',
              counterText: '',
            ),
            onChanged: _setFromHex,
          ),
        const SizedBox(height: 8),
        _ColorSlider(
          label: 'Hue',
          value: _hsv.hue,
          min: 0,
          max: 360,
          onChanged: (value) => _setFromHsv(_hsv.withHue(value)),
        ),
        _ColorSlider(
          label: 'Saturation',
          value: _hsv.saturation,
          min: 0,
          max: 1,
          onChanged: (value) => _setFromHsv(_hsv.withSaturation(value)),
        ),
        _ColorSlider(
          label: 'Brightness',
          value: _hsv.value,
          min: 0,
          max: 1,
          onChanged: (value) => _setFromHsv(_hsv.withValue(value)),
        ),
        const SizedBox(height: 8),
        AuralisGlassAppearance.isLiquid(context)
            ? LiquidAction(
                onPressed: _hexValid
                    ? () => Navigator.of(context).pop(_color)
                    : null,
                label: Text(context.t('Use this color')),
              )
            : FilledButton(
                onPressed: _hexValid
                    ? () => Navigator.of(context).pop(_color)
                    : null,
                child: Text(context.t('Use this color')),
              ),
      ],
    ),
  );
}

class _ColorSlider extends StatelessWidget {
  const _ColorSlider({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Expanded(child: Text(context.t(label), style: context.type.labelLarge)),
          Text(
            max > 1 ? value.round().toString() : (value * 100).round().toString() + '%',
            style: context.muted,
          ),
        ],
      ),
      AuralisGlassAppearance.isLiquid(context)
          ? liquid.GlassSlider(
              value: value.clamp(min, max).toDouble(),
              min: min,
              max: max,
              activeColor: context.colors.primary,
              quality: liquid.GlassQuality.standard,
              onChanged: onChanged,
            )
          : Slider(
              value: value.clamp(min, max).toDouble(),
              min: min,
              max: max,
              onChanged: onChanged,
            ),
    ],
  );
}

String _hexColor(Color color) =>
    (color.toARGB32() & 0x00FFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase();

Color? _parseHex(String value) {
  final normalized = value.trim().replaceAll('#', '');
  if (normalized.length != 6) return null;
  final parsed = int.tryParse(normalized, radix: 16);
  if (parsed == null) return null;
  return Color(0xFF000000 | parsed);
}
