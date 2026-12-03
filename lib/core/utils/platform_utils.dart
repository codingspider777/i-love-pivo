import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;

/// Безопасные проверки платформы (не падают в вебе и в тестах).
bool get isIOS => !kIsWeb && Platform.isIOS;
bool get isAndroid => !kIsWeb && Platform.isAndroid;
