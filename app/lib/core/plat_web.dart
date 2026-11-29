import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:web/web.dart' as web;

const bool isWebApp = true;

String osName() {
  final ua = web.window.navigator.userAgent;
  return 'web ${ua.length > 36 ? ua.substring(0, 36) : ua}';
}

Future<String> voicePath(String ext) async => '';

/// On the web the recorder returns a blob: URL.
Future<Uint8List> readPathBytes(String path) => http.readBytes(Uri.parse(path));

Future<void> deletePath(String path) async {
  if (path.startsWith('blob:')) web.URL.revokeObjectURL(path);
}
