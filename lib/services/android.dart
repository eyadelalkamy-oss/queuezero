import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

bool get isAndroid =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

/// Calls into MainActivity.kt.
const androidChannel = MethodChannel('queuezero/android');
