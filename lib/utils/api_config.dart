import 'dart:io';
import 'package:flutter/foundation.dart';

class ApiConfig {
  /// Base URL of the story generator FastAPI server.
  /// 
  /// - **Web / iOS Simulator**: Can connect to `127.0.0.1` (localhost).
  /// - **Android Emulator**: Needs `10.0.2.2` to connect to the host computer.
  /// - **Physical Mobile Phone**: Needs the computer's active Wi-Fi IP address (e.g., `10.120.13.151`).
  /// 
  /// IMPORTANT: Both the computer and the physical phone MUST be connected to the SAME Wi-Fi network.
  static String get baseUrl {
    if (kIsWeb) {
      return 'http://127.0.0.1:8090';
    }
    
    try {
      if (Platform.isAndroid) {
        // Change this to 'http://10.0.2.2:8090' if you are ONLY using the Android Emulator.
        // Change this to your computer's local Wi-Fi IP (e.g. 'http://10.120.13.151:8090') for physical phones.
        return 'http://10.120.13.151:8090';
      } else if (Platform.isIOS) {
        // iOS Simulator works with localhost, but physical iOS devices need the Wi-Fi IP.
        return 'http://10.120.13.151:8090';
      }
    } catch (_) {
      // Fallback
    }
    
    return 'http://127.0.0.1:8090';
  }

  static String get storyGenerateUrl => '$baseUrl/api/story/generate';
}
