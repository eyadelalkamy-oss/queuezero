import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'android.dart';

/// Finds, downloads and installs a newer APK. Android itself only accepts an
/// update signed with the same key as the installed app.
class Updater {
  static const _info =
      'https://raw.githubusercontent.com/eyadelalkamy-oss/queuezero/apk/version.json';

  /// The newer version's name, or null when the app is up to date.
  static final available = ValueNotifier<String?>(null);

  /// 0 to 1 while downloading, otherwise null.
  static final progress = ValueNotifier<double?>(null);

  static String? _url;

  static Future<void> check() async {
    if (!isAndroid) return;

    try {
      final build = await androidChannel.invokeMethod<int>('build') ?? 0;
      final time = DateTime.now().millisecondsSinceEpoch;
      final res = await http
          .get(Uri.parse('$_info?t=$time'))
          .timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) return;

      final info = jsonDecode(res.body) as Map<String, dynamic>;
      if ((info['build'] as int) > build) {
        _url = info['url'] as String;
        available.value = info['version'] as String;
      }
    } catch (e) {
      debugPrint('Update check failed: $e');
    }
  }

  static Future<void> install() async {
    final url = _url;
    if (url == null || progress.value != null) return;

    final client = http.Client();
    progress.value = 0;

    try {
      final res = await client.send(http.Request('GET', Uri.parse(url)));
      if (res.statusCode != 200) {
        throw Exception('The download failed (${res.statusCode}).');
      }

      final path = await androidChannel.invokeMethod<String>('updateFile');
      final file = File(path!).openWrite();
      final total = res.contentLength ?? 0;
      var done = 0;

      try {
        await for (final chunk
            in res.stream.timeout(const Duration(seconds: 30))) {
          file.add(chunk);
          done += chunk.length;
          if (total > 0) progress.value = done / total;
        }
      } finally {
        await file.close();
      }

      await androidChannel.invokeMethod<void>('install', path);
    } finally {
      client.close();
      progress.value = null;
    }
  }
}
