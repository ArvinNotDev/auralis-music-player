import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as liquid;

import '../app/glass_appearance.dart';
import '../app/strings.dart';
import '../music/app_controller.dart';
import '../music/track.dart';
import 'components.dart';

Future<void> editTrackMetadata(
  BuildContext context,
  AppController app,
  Track track,
) async {
  if (AuralisGlassAppearance.isLiquid(context)) {
    await liquid.GlassModalSheet.show<void>(
      context: context,
      halfSize: .90,
      fullSize: .96,
      initialState: liquid.GlassSheetState.half,
      detents: const {
        liquid.GlassSheetDetent.medium,
        liquid.GlassSheetDetent.large,
      },
      surfaceStyle: liquid.GlassSurfaceStyle.glass,
      builder: (context) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: SafeArea(
          top: false,
          child: liquid.InheritedGlassSurfaceStyle(
            surfaceStyle: liquid.GlassSurfaceStyle.solid,
            child: _EditMetadataPanel(app: app, track: track),
          ),
        ),
      ),
    );
    return;
  }

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (context) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: Stack(
          fit: StackFit.passthrough,
          children: [
            Positioned.fill(
              child: Glass(
                radius: 28,
                child: const SizedBox.expand(),
              ),
            ),
            _EditMetadataPanel(app: app, track: track),
          ],
        ),
      ),
    ),
  );
}

class _EditMetadataPanel extends StatefulWidget {
  const _EditMetadataPanel({required this.app, required this.track});

  final AppController app;
  final Track track;

  @override
  State<_EditMetadataPanel> createState() => _EditMetadataPanelState();
}

class _EditMetadataPanelState extends State<_EditMetadataPanel> {
  final _formKey = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.track.title);
  late final _artist = TextEditingController(text: widget.track.artist);
  late final _album = TextEditingController(text: widget.track.album);
  late final _albumArtist = TextEditingController(
    text: widget.track.albumArtist ?? '',
  );
  late final _genre = TextEditingController(text: widget.track.genre ?? '');
  late final _trackNumber = TextEditingController(
    text: widget.track.trackNumber?.toString() ?? '',
  );

  String? _artworkPath;
  bool _saving = false;

  @override
  void dispose() {
    _title.dispose();
    _artist.dispose();
    _album.dispose();
    _albumArtist.dispose();
    _genre.dispose();
    _trackNumber.dispose();
    super.dispose();
  }

  Future<void> _chooseArtwork() async {
    try {
      final selection = await FilePicker.pickFiles(
        type: FileType.image,
        allowMultiple: false,
      );
      if (!mounted || selection == null || selection.files.isEmpty) return;
      final path = selection.files.single.path;
      if (path == null || path.isEmpty) {
        feedback(context, context.t('The selected image could not be read.'));
        return;
      }

      final extension = path.split('.').last.toLowerCase();
      if (!const {'jpg', 'jpeg', 'png', 'webp'}.contains(extension)) {
        feedback(context, context.t('Choose a JPG, PNG, or WebP image.'));
        return;
      }
      final size = await File(path).length();
      if (size == 0 || size > 12 * 1024 * 1024) {
        feedback(context, context.t('Artwork must be smaller than 12 MB.'));
        return;
      }
      setState(() => _artworkPath = path);
    } on Exception {
      if (mounted) {
        feedback(context, context.t('The selected image could not be read.'));
      }
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    if (AuralisGlassAppearance.isLiquid(context)) {
      if (_title.text.trim().isEmpty) {
        feedback(context, context.t('A title is required.'));
        return;
      }
      final trackNumber = _trackNumber.text.trim();
      final parsedTrackNumber = int.tryParse(trackNumber);
      if (trackNumber.isNotEmpty &&
          (parsedTrackNumber == null || parsedTrackNumber <= 0)) {
        feedback(context, context.t('Enter a valid track number.'));
        return;
      }
    } else if (_formKey.currentState?.validate() != true) {
      return;
    }
    setState(() => _saving = true);
    try {
      await widget.app.updateTrackMetadata(
        widget.track,
        title: _title.text,
        artist: _artist.text,
        album: _album.text,
        albumArtist: _albumArtist.text,
        genre: _genre.text,
        trackNumber: int.tryParse(_trackNumber.text.trim()),
        artworkSourcePath: _artworkPath,
      );
      if (mounted) {
        feedback(context, context.t('Track metadata updated.'));
        Navigator.pop(context);
      }
    } on Object {
      if (mounted) {
        feedback(context, context.t('Track metadata could not be saved.'));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _metadataField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    TextCapitalization capitalization = TextCapitalization.none,
    TextInputType? keyboardType,
    FormFieldValidator<String>? validator,
  }) {
    if (AuralisGlassAppearance.isLiquid(context)) {
      return liquid.GlassTextField(
        controller: controller,
        placeholder: context.t(label),
        prefixIcon: Icon(
          icon,
          color: context.colors.onSurfaceVariant,
        ),
        enabled: !_saving,
        textCapitalization: capitalization,
        keyboardType: keyboardType,
        useOwnLayer: true,
        quality: liquid.GlassQuality.standard,
        surfaceStyle: liquid.GlassSurfaceStyle.solid,
        textStyle: context.type.bodyLarge?.copyWith(
          color: context.colors.onSurface,
        ),
        placeholderStyle: context.muted,
      );
    }
    return TextFormField(
      controller: controller,
      enabled: !_saving,
      textCapitalization: capitalization,
      keyboardType: keyboardType,
      decoration: InputDecoration(
        labelText: context.t(label),
        prefixIcon: Icon(icon),
      ),
      validator: validator,
    );
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
    child: Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  context.t('Edit metadata'),
                  style: context.type.titleLarge,
                ),
              ),
              LiquidIcon(
                tooltip: context.t('Close'),
                onPressed: _saving ? null : () => Navigator.pop(context),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              SizedBox.square(
                dimension: 76,
                child: Artwork(
                  path: _artworkPath ?? widget.track.artworkPath,
                  radius: 14,
                  decodeSize: 228,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.t('Album artwork'),
                      style: context.type.titleMedium,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      context.t('Choose a new cover image for this track.'),
                      style: context.muted,
                    ),
                    const SizedBox(height: 7),
                    AuralisGlassAppearance.isLiquid(context)
                        ? LiquidAction.icon(
                            secondary: true,
                            onPressed: _saving ? null : _chooseArtwork,
                            icon: const Icon(Icons.image_outlined, size: 18),
                            label: Text(context.t('Change artwork')),
                          )
                        : OutlinedButton.icon(
                            onPressed: _saving ? null : _chooseArtwork,
                            icon: const Icon(Icons.image_outlined, size: 18),
                            label: Text(context.t('Change artwork')),
                          ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _metadataField(
            controller: _title,
            label: 'Track title',
            icon: Icons.music_note_rounded,
            capitalization: TextCapitalization.sentences,
            validator: (value) => value?.trim().isNotEmpty == true
                ? null
                : context.t('A title is required.'),
          ),
          const SizedBox(height: 10),
          _metadataField(
            controller: _artist,
            label: 'Artist',
            icon: Icons.person_outline_rounded,
            capitalization: TextCapitalization.words,
          ),
          const SizedBox(height: 10),
          _metadataField(
            controller: _album,
            label: 'Album',
            icon: Icons.album_outlined,
            capitalization: TextCapitalization.words,
          ),
          const SizedBox(height: 10),
          _metadataField(
            controller: _albumArtist,
            label: 'Album artist',
            icon: Icons.groups_outlined,
            capitalization: TextCapitalization.words,
          ),
          const SizedBox(height: 10),
          _metadataField(
            controller: _genre,
            label: 'Genre',
            icon: Icons.category_outlined,
            capitalization: TextCapitalization.words,
          ),
          const SizedBox(height: 10),
          _metadataField(
            controller: _trackNumber,
            label: 'Track number',
            icon: Icons.numbers_rounded,
            keyboardType: TextInputType.number,
            validator: (value) {
              final text = value?.trim() ?? '';
              final number = int.tryParse(text);
              if (text.isEmpty || (number != null && number > 0)) return null;
              return context.t('Enter a valid track number.');
            },
          ),
          const SizedBox(height: 18),
          AuralisGlassAppearance.isLiquid(context)
              ? LiquidAction.icon(
                  onPressed: _saving ? null : _save,
                  icon: _saving
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.check_rounded),
                  label: Text(context.t('Save changes')),
                )
              : FilledButton.icon(
                  onPressed: _saving ? null : _save,
                  icon: _saving
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.check_rounded),
                  label: Text(context.t('Save changes')),
                ),
        ],
      ),
    ),
  );
}
