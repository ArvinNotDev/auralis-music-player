import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

Future<Uint8List> readPickedFile(
  PlatformFile file, {
  required int maxBytes,
}) async {
  final reportedLength = file.lengthSync() ?? await file.length();
  if (reportedLength != null && reportedLength > maxBytes) {
    throw const PickedFileTooLarge();
  }

  final bytes = BytesBuilder(copy: false);
  await for (final chunk in file.readAsByteStream()) {
    if (chunk.length > maxBytes - bytes.length) {
      throw const PickedFileTooLarge();
    }
    bytes.add(chunk);
  }
  return bytes.takeBytes();
}

class PickedFileTooLarge extends FormatException {
  const PickedFileTooLarge() : super('The selected file is too large.');
}
