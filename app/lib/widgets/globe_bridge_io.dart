import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

/// Hosts assets/globe/globe.html in a WebView (Android).
class GlobeBridge {
  GlobeBridge() {
    _c = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFF02060F))
      ..addJavaScriptChannel('Bridge', onMessageReceived: (m) {
        if (m.message == 'ready') onReady?.call();
      })
      ..loadFlutterAsset('assets/globe/globe.html');
    // Let the globe play the pigeon's sounds (take-off, flight, landing) without waiting for a tap.
    final p = _c.platform;
    if (p is AndroidWebViewController) p.setMediaPlaybackRequiresUserGesture(false);
  }

  late final WebViewController _c;
  VoidCallback? onReady;

  void set(String json) => _c.runJavaScript('window.zajel && zajel.set($json)');

  void dispose() {}

  Widget build() => WebViewWidget(
        controller: _c,
        gestureRecognizers: {Factory<OneSequenceGestureRecognizer>(() => EagerGestureRecognizer())},
      );
}
