import 'dart:io';
import 'package:flutter/foundation.dart';

class ApiConfig {
  static const String awsBackendUrl = 'http://13.48.133.47:8090';
  static const String _envBaseUrl = String.fromEnvironment('API_BASE_URL');

  static bool get _isDeployedWebOrigin {
    if (!kIsWeb) return false;
    final host = Uri.base.host.toLowerCase();
    return host.isNotEmpty && host != 'localhost' && host != '127.0.0.1';
  }

  /// Base URL of the story generator FastAPI server.
  static String get baseUrl {
    if (_envBaseUrl.isNotEmpty) return _envBaseUrl;
    if (_isDeployedWebOrigin) return Uri.base.origin;
    return awsBackendUrl;
  }

  static List<String> get candidateBaseUrls {
    final urls = <String>[
      if (_envBaseUrl.isNotEmpty) _envBaseUrl,
      if (_isDeployedWebOrigin) Uri.base.origin,
      awsBackendUrl,
    ];
    if (kIsWeb) {
      urls.add('http://127.0.0.1:8090');
    } else {
      try {
        if (Platform.isAndroid) {
          urls.add('http://10.0.2.2:8090');
        }
      } catch (_) {}
      urls.add('http://127.0.0.1:8090');
    }
    return urls.toSet().toList();
  }

  static String get storyGenerateUrl => '$baseUrl/api/story/generate';
  static String get healthUrl => '$baseUrl/health';

  /// Modal Cloud Serverless FLUX.1-schnell Image Generation Endpoint
  static String fluxBaseUrl = 'https://sarimsatti662--storynest-flux-schnell-fluxmodel-web.us-east.modal.run';
  static String get imageGenerateUrl => '$fluxBaseUrl/generate';

  /// Azure Cognitive Services Text-to-Speech API Credentials (pass via --dart-define)
  static String azureTtsKey = const String.fromEnvironment('AZURE_TTS_KEY');
  static String azureTtsRegion = const String.fromEnvironment('AZURE_TTS_REGION', defaultValue: 'southeastasia');

  /// OpenAI API Key for Agentic Narrative Pipeline (pass via --dart-define)
  static String openAiApiKey = const String.fromEnvironment('OPENAI_API_KEY');
}
