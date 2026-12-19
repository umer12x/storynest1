import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../utils/api_config.dart';
import '../utils/local_story_cache.dart';

class FluxImageService {
  static final FluxImageService _instance = FluxImageService._internal();
  factory FluxImageService() => _instance;
  FluxImageService._internal();

  /// In-memory cache for prompt -> Uint8List generated image bytes
  final Map<String, Uint8List> _imageCache = {};
  final Map<String, Future<Uint8List?>> _inFlightImageRequests = {};

  /// Returns cached image bytes for a prompt if available
  Uint8List? getCachedImage(String prompt) {
    final key = prompt.trim().toLowerCase();
    return _imageCache[key];
  }

  /// Store pre-generated image bytes directly into memory and local mobile cache
  void cacheImage(String prompt, Uint8List bytes) {
    final key = prompt.trim().toLowerCase();
    _imageCache[key] = bytes;
    if (key.isNotEmpty && bytes.isNotEmpty) {
      LocalStoryCache.saveImageBytes(key, bytes);
    }
  }

  /// Loads image bytes from RAM -> local mobile disk cache -> remote [url],
  /// saving remote downloads to both RAM and disk for instant offline reopens.
  Future<Uint8List?> loadCachedOrFetch(String url, {String? promptKey}) async {
    final normPrompt = promptKey?.trim().toLowerCase() ?? '';
    if (normPrompt.isNotEmpty && _imageCache.containsKey(normPrompt)) {
      return _imageCache[normPrompt];
    }
    if (normPrompt.isNotEmpty) {
      final diskByPrompt = await LocalStoryCache.loadImageBytes(normPrompt);
      if (diskByPrompt != null && diskByPrompt.isNotEmpty) {
        _imageCache[normPrompt] = diskByPrompt;
        return diskByPrompt;
      }
    }
    final trimmedUrl = url.trim();
    if (trimmedUrl.isNotEmpty) {
      final diskByUrl = await LocalStoryCache.loadImageBytes(trimmedUrl);
      if (diskByUrl != null && diskByUrl.isNotEmpty) {
        if (normPrompt.isNotEmpty) _imageCache[normPrompt] = diskByUrl;
        return diskByUrl;
      }
      if (trimmedUrl.startsWith('http://') || trimmedUrl.startsWith('https://')) {
        try {
          final resp = await http.get(Uri.parse(trimmedUrl)).timeout(const Duration(seconds: 20));
          if (resp.statusCode == 200 && resp.bodyBytes.isNotEmpty) {
            if (normPrompt.isNotEmpty) {
              _imageCache[normPrompt] = resp.bodyBytes;
              LocalStoryCache.saveImageBytes(normPrompt, resp.bodyBytes);
            }
            LocalStoryCache.saveImageBytes(trimmedUrl, resp.bodyBytes);
            return resp.bodyBytes;
          }
        } catch (_) {}
      }
    }
    return null;
  }

  /// Optional runtime override for the Modal FLUX.1-schnell endpoint
  String? _customFluxUrl;
  Future<bool>? _inFlightWarmup;
  DateTime? _lastWarmAt;

  /// Active Modal FLUX.1-schnell base URL
  String get fluxUrl => _customFluxUrl ?? ApiConfig.fluxBaseUrl;

  /// Override active FLUX.1-schnell backend URL
  void setFluxUrl(String url) {
    _customFluxUrl = url.trim().replaceAll(RegExp(r'/$'), '');
    _inFlightWarmup = null;
    _lastWarmAt = null;
  }

  /// Generates a 1024x576 storybook illustration using FLUX.1-schnell on Modal GPU.
  /// Coalesces concurrent requests for the same normalized prompt so background
  /// streaming and interactive reader pages never trigger duplicate GPU calls.
  Future<Uint8List?> generateImage({
    required String prompt,
    int numInferenceSteps = 20,
    int width = 1024,
    int height = 576,
    int? seed,
  }) {
    final norm = prompt.trim().toLowerCase();
    if (norm.isEmpty) return Future.value(null);
    final cacheKey = norm;
    if (_imageCache.containsKey(cacheKey)) {
      debugPrint('⚡ [FLUX.1-schnell] Returning cached image for prompt: "$prompt"');
      return Future.value(_imageCache[cacheKey]);
    }
    final existing = _inFlightImageRequests[cacheKey];
    if (existing != null) {
      debugPrint('🔁 [FLUX.1-schnell] Joining in-flight request for prompt: "$prompt"');
      return existing;
    }

    final future = _executeGenerateImage(
      cacheKey: cacheKey,
      prompt: prompt,
      numInferenceSteps: numInferenceSteps,
      width: width,
      height: height,
      seed: seed,
    );
    _inFlightImageRequests[cacheKey] = future;
    future.whenComplete(() {
      if (identical(_inFlightImageRequests[cacheKey], future)) {
        _inFlightImageRequests.remove(cacheKey);
      }
    });
    return future;
  }

  Future<Uint8List?> _executeGenerateImage({
    required String cacheKey,
    required String prompt,
    required int numInferenceSteps,
    required int width,
    required int height,
    int? seed,
  }) async {
    final diskCached = await LocalStoryCache.loadImageBytes(cacheKey);
    if (diskCached != null && diskCached.isNotEmpty) {
      _imageCache[cacheKey] = diskCached;
      debugPrint('💾 [FLUX.1-schnell] Loaded illustration from local mobile cache');
      return diskCached;
    }

    if (_inFlightWarmup != null) {
      try {
        await _inFlightWarmup!.timeout(const Duration(seconds: 35));
      } catch (_) {}
    }

    final targetUrl = '$fluxUrl/generate';
    debugPrint('🎨 [FLUX.1-schnell] Requesting illustration from Modal: $targetUrl');

    final Map<String, dynamic> payload = {
      'prompt': prompt,
      'width': width,
      'height': height,
      'num_inference_steps': numInferenceSteps,
      if (seed != null) 'seed': seed,
    };

    for (int attempt = 1; attempt <= 2; attempt++) {
      try {
        final response = await http
            .post(
              Uri.parse(targetUrl),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode(payload),
            )
            .timeout(const Duration(seconds: 150));

        if (response.statusCode == 200) {
          final data = jsonDecode(response.body);
          if (data['success'] == true && data['image_base64'] != null) {
            String rawBase64 = data['image_base64'];
            if (rawBase64.contains(',')) {
              rawBase64 = rawBase64.split(',').last;
            }

            final Uint8List bytes = base64Decode(rawBase64);
            _imageCache[cacheKey] = bytes;
            LocalStoryCache.saveImageBytes(cacheKey, bytes);
            _lastWarmAt = DateTime.now();
            debugPrint('✅ [FLUX.1-Kontext] Illustration generated (${bytes.lengthInBytes} bytes)');
            return bytes;
          }
        } else {
          debugPrint('⚠️ [FLUX.1-Kontext] Modal server returned HTTP ${response.statusCode} (attempt $attempt)');
          if (attempt == 1 && response.statusCode >= 500) {
            await Future.delayed(const Duration(seconds: 2));
            continue;
          }
        }
      } catch (e) {
        debugPrint('❌ [FLUX.1-Kontext] Error connecting to Modal backend ($targetUrl, attempt $attempt): $e');
        if (attempt == 1) {
          await Future.delayed(const Duration(seconds: 2));
          continue;
        }
      }
      break;
    }

    return null;
  }

  /// Check health / wake up the serverless Modal FLUX.1-schnell GPU container.
  /// Coalesces concurrent callers so startup/story creation only runs one warmup request.
  Future<bool> checkFluxHealth() async {
    final lastWarm = _lastWarmAt;
    if (lastWarm != null &&
        DateTime.now().difference(lastWarm) < const Duration(minutes: 2)) {
      return true;
    }
    if (_inFlightWarmup != null) {
      return _inFlightWarmup!;
    }
    final future = () async {
      try {
        final response = await http
            .get(Uri.parse('$fluxUrl/health'))
            .timeout(const Duration(seconds: 90));
        final ok = response.statusCode == 200;
        if (ok) _lastWarmAt = DateTime.now();
        return ok;
      } catch (_) {
        return false;
      } finally {
        _inFlightWarmup = null;
      }
    }();
    _inFlightWarmup = future;
    return future;
  }
}

