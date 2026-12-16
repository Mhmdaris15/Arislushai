import 'dart:convert';

import 'package:http/http.dart' as http;

import 'ai_client.dart';

/// Gemini API over plain HTTPS. The key travels in the `x-goog-api-key` header, never in a URL.
class GeminiClient implements AiClient {
  GeminiClient({http.Client? client, this.backoff = const Duration(seconds: 2)}) : _http = client ?? http.Client();

  final http.Client _http;

  /// Wait before the first retry; doubles each time.
  final Duration backoff;

  static const _base = 'https://generativelanguage.googleapis.com/v1beta';

  @override
  Future<String> generate({
    required String apiKey,
    required String model,
    required String system,
    required String user,
  }) => withRetries(() => _generateOnce(apiKey, model, system, user), backoff: backoff);

  Future<String> _generateOnce(String apiKey, String model, String system, String user) async {
    final body = jsonEncode({
      'systemInstruction': {
        'parts': [
          {'text': system},
        ],
      },
      'contents': [
        {
          'role': 'user',
          'parts': [
            {'text': user},
          ],
        },
      ],
      'generationConfig': {'temperature': 0.3, 'maxOutputTokens': 2048},
    });
    final j = await _send('POST', '/models/${model.replaceFirst('models/', '')}:generateContent', apiKey, body);
    final parts = (((j['candidates'] as List?)?.firstOrNull as Map?)?['content'] as Map?)?['parts'] as List?;
    final text = [for (final p in parts ?? const []) (p as Map)['text'] ?? ''].join();
    if (text.trim().isEmpty) {
      final blocked = (j['promptFeedback'] as Map?)?['blockReason'];
      throw AiException('Gemini sent an empty reply${blocked == null ? '' : ' (blocked: $blocked)'}. Try again.');
    }
    return text;
  }

  /// Models this key can use for text, e.g. `gemini-3.1-flash-lite`. Google lists them only for a valid key.
  @override
  Future<List<String>> listModels(String apiKey) async {
    final j = await _send('GET', '/models?pageSize=200', apiKey, null);
    return [
      for (final m in (j['models'] as List? ?? const []).cast<Map>())
        if ((m['supportedGenerationMethods'] as List?)?.contains('generateContent') ?? true)
          (m['name'] as String).replaceFirst('models/', ''),
    ]..sort();
  }

  @override
  Future<void> test({required String apiKey, required String model}) =>
      generate(apiKey: apiKey, model: model, system: 'Reply with the single word OK.', user: 'ping');

  Future<Map<String, dynamic>> _send(String method, String path, String apiKey, String? body) async {
    final req = http.Request(method, Uri.parse('$_base$path'))..headers['x-goog-api-key'] = apiKey;
    if (body != null) {
      req.headers['content-type'] = 'application/json; charset=utf-8';
      req.body = body;
    }
    final (code, text) = await sendRequest(_http, req, 'Gemini');
    if (code < 200 || code > 299) throw AiException(_explain(code, errorText(text)), code: code);
    return jsonDecode(text) as Map<String, dynamic>;
  }

  static String _explain(int code, String msg) => switch (code) {
    400 when msg.toLowerCase().contains('location is not supported') =>
      'Google does not offer the Gemini API where this phone connects from. Turn on a VPN on this phone (a VPN on a '
          'computer does not help), or switch to NVIDIA above.',
    400 when msg.toLowerCase().contains('api key') => 'This API key is not valid. Copy it again from Google AI Studio.',
    403 => 'This key may not use that model ($msg). Choose another model in Settings.',
    404 => 'That model does not exist any more. Choose another one in Settings.',
    429 => 'Gemini says this key has reached its limit for now. Wait a minute, or choose another model. ($msg)',
    >= 500 => 'Gemini is busy right now ($code). Try again in a minute.',
    _ => 'Gemini refused the request ($code): $msg',
  };
}
