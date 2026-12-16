import 'dart:convert';

import 'package:http/http.dart' as http;

import 'ai_client.dart';

/// NVIDIA's hosted models (build.nvidia.com) through their OpenAI-compatible API. The key travels as a bearer token,
/// never in a URL.
class NvidiaClient implements AiClient {
  NvidiaClient({http.Client? client, this.backoff = const Duration(seconds: 2)}) : _http = client ?? http.Client();

  final http.Client _http;

  /// Wait before the first retry; doubles each time.
  final Duration backoff;

  static const _base = 'https://integrate.api.nvidia.com/v1';

  /// Parts of a model id that mark it as something other than a chat model: embeddings, retrieval, safety filters,
  /// classifiers and code completion. They would fail or write nonsense if asked for a summary.
  static const _notChat = [
    'embed', 'retriever', 'rerank', 'guard', 'safety', 'clip', 'pii', 'detector', 'starcoder', 'calibration', //
    'decider', 'decision', 'reward', 'translate', 'parse', 'ocr', 'riva', 'cosmos',
  ];

  @override
  Future<String> generate({
    required String apiKey,
    required String model,
    required String system,
    required String user,
  }) => withRetries(() => _generateOnce(apiKey, model, system, user), backoff: backoff);

  Future<String> _generateOnce(String apiKey, String model, String system, String user) async {
    final j = await _send('POST', '/chat/completions', apiKey, {
      'model': model,
      'messages': [
        {'role': 'system', 'content': system},
        {'role': 'user', 'content': user},
      ],
      'temperature': 0.3,
      'max_tokens': 2048,
      'stream': false,
    });
    final content = (((j['choices'] as List?)?.firstOrNull as Map?)?['message'] as Map?)?['content'] as String? ?? '';
    // Reasoning models may think aloud first; the summary is what follows.
    final text = content.replaceAll(RegExp(r'<think>.*?</think>', dotAll: true), '').trim();
    if (text.isEmpty) throw AiException('$model sent an empty reply. Try again, or choose another model.');
    return text;
  }

  @override
  Future<List<String>> listModels(String apiKey) async {
    final j = await _send('GET', '/models', apiKey, null);
    return [
      for (final m in (j['data'] as List? ?? const []).cast<Map>())
        if (!_notChat.any((m['id'] as String).toLowerCase().contains)) m['id'] as String,
    ]..sort();
  }

  @override
  Future<void> test({required String apiKey, required String model}) =>
      generate(apiKey: apiKey, model: model, system: 'Reply with the single word OK.', user: 'ping');

  Future<Map<String, dynamic>> _send(String method, String path, String apiKey, Map<String, Object?>? body) async {
    final req = http.Request(method, Uri.parse('$_base$path'))
      ..headers['authorization'] = 'Bearer $apiKey'
      ..headers['accept'] = 'application/json';
    if (body != null) {
      req.headers['content-type'] = 'application/json; charset=utf-8';
      req.body = jsonEncode(body);
    }
    final (code, text) = await sendRequest(_http, req, 'NVIDIA');
    if (code < 200 || code > 299) throw AiException(_explain(code, errorText(text)), code: code);
    return jsonDecode(text) as Map<String, dynamic>;
  }

  static String _explain(int code, String msg) => switch (code) {
    401 => 'This NVIDIA key is not valid. Copy it again from build.nvidia.com.',
    402 => 'This model is not free for your account. Choose one marked Free Endpoint on build.nvidia.com.',
    403 => 'This key may not use that model ($msg). Choose another model in Settings.',
    404 => 'NVIDIA does not offer that model any more. Choose another one in Settings.',
    451 =>
      'NVIDIA does not serve the place this phone connects from. Turn on a VPN on this phone (a VPN on a computer '
          'does not help), or switch to Gemini.',
    429 => 'NVIDIA says this key has reached its limit (about 40 requests a minute). Wait a minute and try again.',
    >= 500 => 'NVIDIA is busy right now ($code). Try again in a minute.',
    _ => 'NVIDIA refused the request ($code): $msg',
  };
}
