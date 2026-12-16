import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

/// The model a new install uses: free on the Gemini API free tier, and confirmed with live lecture transcripts in the
/// Kotlin app (1.0.1).
const kDefaultGeminiModel = 'gemini-3.1-flash-lite';

class GeminiException implements Exception {
  GeminiException(this.message, {this.code = 0});

  final String message;

  /// HTTP status, 0 for network problems.
  final int code;

  @override
  String toString() => message;
}

/// Gemini API over plain HTTPS. PRIVACY: only transcript text is sent, the key travels in the `x-goog-api-key` header
/// (never in a URL) and is never logged.
class GeminiClient {
  GeminiClient({http.Client? client, this.backoff = const Duration(seconds: 2)}) : _http = client ?? http.Client();

  final http.Client _http;

  /// Wait before the first retry; doubles each time.
  final Duration backoff;

  static const _base = 'https://generativelanguage.googleapis.com/v1beta';

  /// One reply, retried up to 3 times on overload and rate limits (429, 5xx), which usually clear in seconds. A bad
  /// key or a retired model fails at once.
  Future<String> generate({required String apiKey, required String model, required String system, required String user}) async {
    var wait = backoff;
    for (var attempt = 1; ; attempt++) {
      try {
        return await _generateOnce(apiKey, model, system, user);
      } on GeminiException catch (e) {
        final transient = e.code == 429 || e.code >= 500;
        if (!transient || attempt == 3) rethrow;
      }
      await Future<void>.delayed(wait);
      wait *= 2;
    }
  }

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
      throw GeminiException('Gemini sent an empty reply${blocked == null ? '' : ' (blocked: $blocked)'}. Try again.');
    }
    return text;
  }

  /// Models this key can use for text, e.g. `gemini-3.1-flash-lite`. Google lists them only for a valid key.
  Future<List<String>> listModels(String apiKey) async {
    final j = await _send('GET', '/models?pageSize=200', apiKey, null);
    return [
      for (final m in (j['models'] as List? ?? const []).cast<Map>())
        if ((m['supportedGenerationMethods'] as List?)?.contains('generateContent') ?? true)
          (m['name'] as String).replaceFirst('models/', ''),
    ]..sort();
  }

  /// A one-word round trip: proves the key and the model work.
  Future<void> test({required String apiKey, required String model}) =>
      generate(apiKey: apiKey, model: model, system: 'Reply with the single word OK.', user: 'ping');

  Future<Map<String, dynamic>> _send(String method, String path, String apiKey, String? body) async {
    final http.Response res;
    try {
      final req = http.Request(method, Uri.parse('$_base$path'))..headers['x-goog-api-key'] = apiKey;
      if (body != null) {
        req.headers['content-type'] = 'application/json; charset=utf-8';
        req.body = body;
      }
      res = await http.Response.fromStream(await _http.send(req).timeout(const Duration(seconds: 120)));
    } on SocketException {
      throw GeminiException('No internet connection. Summaries need the internet; captions do not.');
    } on TimeoutException {
      throw GeminiException('Gemini did not answer in time. Try again.');
    } on http.ClientException catch (e) {
      throw GeminiException('Network error: ${e.message}');
    }
    final text = utf8.decode(res.bodyBytes);
    if (res.statusCode < 200 || res.statusCode > 299) {
      String msg;
      try {
        msg = ((jsonDecode(text) as Map)['error'] as Map)['message'] as String;
      } catch (_) {
        msg = text.length > 200 ? text.substring(0, 200) : text;
      }
      throw GeminiException(_explain(res.statusCode, msg), code: res.statusCode);
    }
    return jsonDecode(text) as Map<String, dynamic>;
  }

  static String _explain(int code, String msg) => switch (code) {
    400 when msg.toLowerCase().contains('api key') => 'This API key is not valid. Copy it again from Google AI Studio.',
    403 => 'This key may not use that model ($msg). Choose another model in Settings.',
    404 => 'That model does not exist any more. Choose another one in Settings.',
    429 => 'Gemini says this key has reached its limit for now. Wait a minute, or choose another model. ($msg)',
    >= 500 => 'Gemini is busy right now ($code). Try again in a minute.',
    _ => 'Gemini refused the request ($code): $msg',
  };
}

class Summary {
  const Summary({required this.title, required this.text});

  final String title;

  /// Bullets, one per line, starting with "- ".
  final String text;
}

/// Languages a summary can be written in.
const kSummaryLanguages = ['English', 'Indonesian', 'Russian'];

/// The instructions for summarizing a lecture transcript (ported from the Kotlin app).
String summarySystemPrompt(String language) =>
    'You summarize university lectures and seminars. The input is an automatic speech-recognition transcript in '
    'Russian; it can contain recognition errors, missing punctuation and filler words. Do not invent facts that are '
    'not in the transcript, and skip passages that are unclear. Write in $language. Reply in exactly this format and '
    'nothing else:\n'
    'TITLE: <a specific title of 3 to 8 words>\n'
    'SUMMARY:\n- <bullet>\n'
    'Use 3 to 8 bullets covering the main topics and arguments, key terms with a short explanation, important numbers, '
    'dates and names, and any assignments, deadlines or exam hints. If the transcript is too short or unclear, say so '
    'in one bullet.';

/// The first summary sends the transcript; later ones send the summary so far and only what is new, so a long lecture
/// never resends everything.
String summaryRequest({required String transcript, required String? previous}) => previous == null || previous.trim().isEmpty
    ? 'Transcript:\n$transcript'
    : 'Current summary of the recording so far:\n$previous\n\nNew transcript since that summary:\n$transcript\n\n'
          'Update the summary so it covers the whole recording, keeping it concise.';

Summary parseSummary(String reply) {
  // Models often wrap the labels in markdown bold, before and/or after the colon.
  final title = RegExp(r'^\s*\**TITLE\**\s*:\**\s*(.+)$', multiLine: true, caseSensitive: false)
          .firstMatch(reply)
          ?.group(1)
          ?.replaceAll(RegExp(r'''^[\s*"«»]+|[\s*"«»]+$'''), '') ??
      '';
  final body = RegExp(r'SUMMARY\**\s*:\**\s*(.*)$', caseSensitive: false, dotAll: true).firstMatch(reply)?.group(1)?.trim() ??
      reply.trim();
  final fallback = body.split('\n').first.replaceFirst(RegExp(r'^[\s*\-]+'), '');
  final t = title.isNotEmpty ? title : fallback;
  return Summary(title: t.length > 80 ? t.substring(0, 80) : t, text: body);
}
