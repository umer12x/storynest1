import 'package:flutter/foundation.dart';

class ApiConfig {
  /// Live AWS EC2 Multi-Container LangGraph & Hugging Face Models Server (`m7i-flex.large`)
  static const String awsBaseUrl = 'http://13.48.133.47:8090';
  static const String _envBaseUrl = String.fromEnvironment('API_BASE_URL');

  static bool get _isDeployedWebOrigin {
    if (!kIsWeb) return false;
    final host = Uri.base.host.toLowerCase();
    return host.isNotEmpty && host != 'localhost' && host != '127.0.0.1';
  }

  /// Base URL of the story generator FastAPI server.
  /// On deployed Web (Nginx / AWS CloudFront / ALB), uses the active origin so
  /// `/api/*` stays same-origin over HTTP/HTTPS without mixed-content blocks.
  static String get baseUrl {
    if (_envBaseUrl.isNotEmpty) return _envBaseUrl;
    if (_isDeployedWebOrigin) return Uri.base.origin;
    return awsBaseUrl;
  }

  static String get storyGenerateUrl => '$baseUrl/api/story/generate';
  static String get healthUrl => '$baseUrl/health';

  /// Candidate backend base URLs tried in order (Same-Origin Web / AWS EC2 -> Localhost / Emulator fallback)
  static List<String> get candidateBaseUrls {
    final all = <String>[
      if (_envBaseUrl.isNotEmpty) _envBaseUrl,
      if (_isDeployedWebOrigin) Uri.base.origin,
      awsBaseUrl,
      'http://13.48.133.47',
      'http://127.0.0.1:8090',
      'http://192.168.18.61:8090',
      if (!kIsWeb) 'http://10.0.2.2:8090',
    ];
    final seen = <String>{};
    return all.where((u) => seen.add(u)).toList();
  }

  /// When false, the backend & app use OpenAI GPT-4o-mini for unique prompt-driven
  /// story writing together with the AWS Hugging Face safety/vocab/emotion containers.
  static bool useLocalModelsOnly = false;

  /// Modal Cloud Serverless FLUX.1-schnell Image Generation Endpoint
  static String fluxBaseUrl = 'https://sarimsatti662--storynest-flux-schnell-fluxmodel-web.us-east.modal.run';

  static String get imageGenerateUrl => '$fluxBaseUrl/generate';

  /// Azure Cognitive Services Text-to-Speech API Credentials (pass via --dart-define)
  static String azureTtsKey = const String.fromEnvironment('AZURE_TTS_KEY');
  static String azureTtsRegion = const String.fromEnvironment('AZURE_TTS_REGION', defaultValue: 'southeastasia');

  /// OpenAI API Key for Agentic Narrative Pipeline (pass via --dart-define)
  static String openAiApiKey = const String.fromEnvironment('OPENAI_API_KEY');
}
