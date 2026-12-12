import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

const bool isWebApp = false;

String osName() {
  final v = Platform.operatingSystemVersion;
  return v.length > 40 ? v.substring(0, 40) : v;
}

/// A file path for a voice recording, or '' where the recorder picks its own place.
Future<String> voicePath(String ext) async {
  final dir = await getTemporaryDirectory();
  return '${dir.path}/voice_${DateTime.now().millisecondsSinceEpoch}.$ext';
}

Future<Uint8List> readPathBytes(String path) => File(path).readAsBytes();

Future<void> deletePath(String path) async {
  final f = File(path);
  if (await f.exists()) await f.delete();
}
