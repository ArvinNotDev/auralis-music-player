import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

Future<Uint8List> readPickedFile(
  PlatformFile file, {
  required int maxBytes,
}) async {
  if (file.size > maxBytes) throw const PickedFileTooLarge();
  final path = file.path;
  final stream =
      file.readStream ?? (path == null ? null : File(path).openRead());
  if (stream == null)
    throw const FileSystemException('Could not open selection');
  final bytes = BytesBuilder(copy: false);
  await for (final chunk in stream) {
    if (chunk.length > maxBytes - bytes.length)
      throw const PickedFileTooLarge();
    bytes.add(chunk);
  }
  return bytes.takeBytes();
}

class PickedFileTooLarge extends FormatException {
  const PickedFileTooLarge() : super('The selected file is too large.');
}
