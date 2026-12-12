// Calls use Agora's native SDK, so the web version shows a stand-in that points to the Android app.
export 'call_screen.dart' if (dart.library.js_interop) 'call_screen_web.dart';
