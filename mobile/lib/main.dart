import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;

import 'app.dart';
import 'data/demo_api.dart';
import 'data/demo_storage_stub.dart'
    if (dart.library.js_interop) 'data/demo_storage_web.dart';
import 'data/rest_api.dart';
import 'data/origin.dart';
import 'data/session_store.dart';
import 'data/photo_disk_stub.dart' if (dart.library.io) 'data/photo_disk.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  const demo = kIsWeb || (kDebugMode && bool.fromEnvironment('DEMO_MODE'));
  const apiBase = String.fromEnvironment('API_BASE_URL');

  if (demo) {
    final api = DemoApi(storage: openDemoStorage());
    runApp(CardholderApp(api: api, store: api, demo: true));
    return;
  }

  final host = defaultTargetPlatform == TargetPlatform.android
      ? '10.0.2.2'
      : '127.0.0.1';
  final base = apiOrigin(
    apiBase.isEmpty && kDebugMode ? 'http://$host:18080' : apiBase,
    release: !kDebugMode,
  );
  runApp(
    CardholderApp(
      api: RestApi(base, http.Client()),
      store: const SecureSessionStore(),
      demo: false,
      photoDisk: openPhotoDisk,
    ),
  );
}
