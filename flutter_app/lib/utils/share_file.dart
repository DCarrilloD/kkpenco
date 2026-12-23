import 'dart:typed_data';

import 'package:share_plus/share_plus.dart';

/// Comparte [bytes] como un archivo llamado [name]. En el móvil abre el menú de
/// compartir (share_plus crea el temporal); en web, el del navegador o, si no
/// lo tiene, descarga el archivo.
Future<void> shareFile(
  Uint8List bytes, {
  required String name,
  required String mimeType,
  required String text,
}) async {
  await SharePlus.instance.share(
    ShareParams(
      files: [XFile.fromData(bytes, mimeType: mimeType)],
      fileNameOverrides: [name],
      text: text,
    ),
  );
}
