import 'dart:js_interop';

import 'package:web/web.dart' as web;

@JS('navigator.userActivation')
external web.UserActivation? get _activation;

// Wheel events can turn cards before the first click or tap on a fresh page.
bool get hasUserActivation => _activation?.hasBeenActive ?? false;
