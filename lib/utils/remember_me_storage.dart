import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

class RememberMeData {
  final bool rememberMe;
  final String savedEmail;

  const RememberMeData({
    required this.rememberMe,
    required this.savedEmail,
  });
}

class RememberMeStorage {
  static const String _fileName = 'storynest_remember_me.json';

  static Future<File?> _getFile() async {
    if (kIsWeb) return null;
    try {
      final dir = await getApplicationDocumentsDirectory();
      return File('${dir.path}${Platform.pathSeparator}$_fileName');
    } catch (_) {
      return null;
    }
  }

  static Future<RememberMeData> load() async {
    try {
      final file = await _getFile();
      if (file == null || !await file.exists()) {
        return const RememberMeData(rememberMe: true, savedEmail: '');
      }
      final raw = await file.readAsString();
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return RememberMeData(
        rememberMe: decoded['remember_me'] == true,
        savedEmail: (decoded['saved_email'] ?? '').toString(),
      );
    } catch (_) {
      return const RememberMeData(rememberMe: true, savedEmail: '');
    }
  }

  static Future<void> save({
    required bool rememberMe,
    required String email,
  }) async {
    try {
      final file = await _getFile();
      if (file == null) return;
      final payload = jsonEncode({
        'remember_me': rememberMe,
        'saved_email': rememberMe ? email.trim().toLowerCase() : '',
      });
      await file.writeAsString(payload, flush: true);
    } catch (e) {
      debugPrint('RememberMeStorage save error: $e');
    }
  }
}

