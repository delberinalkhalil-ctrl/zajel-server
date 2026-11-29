import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:ui_web' as ui_web;

import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

int _next = 0;

/// Hosts assets/globe/globe.html in an iframe (web). Same origin, so the page's zajel.set() is called directly.
class GlobeBridge {
  GlobeBridge() : _type = 'zajel-globe-${_next++}' {
    _frame = web.HTMLIFrameElement()
      ..src = 'assets/assets/globe/globe.html'
      ..title = 'Zajel globe'
      ..allow = 'autoplay';
    _frame.style
      ..border = '0'
      ..width = '100%'
      ..height = '100%'
      ..backgroundColor = '#02060F';
    _frame.addEventListener('load', ((web.Event _) => onReady?.call()).toJS);
    ui_web.platformViewRegistry.registerViewFactory(_type, (int id) => _frame);
  }

  final String _type;
  late final web.HTMLIFrameElement _frame;
  VoidCallback? onReady;

  void set(String json) {
    try {
      final w = _frame.contentWindow as JSObject?;
      if (w == null) return;
      final z = w['zajel'];
      if (z == null || z.isUndefinedOrNull) return;
      final parsed = (w['JSON'] as JSObject).callMethod<JSAny?>('parse'.toJS, json.toJS);
      (z as JSObject).callMethod<JSAny?>('set'.toJS, parsed);
    } catch (_) {/* the globe is still loading */}
  }

  void dispose() {}

  Widget build() => HtmlElementView(viewType: _type);
}
