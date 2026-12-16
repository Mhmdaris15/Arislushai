import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'summary_prompt.dart';

/// Where summaries are written. Each provider has its own key, model and key page; the app keeps both keys, so a
/// student can switch when one is blocked or out of quota.
enum AiProvider {
  /// Free tier on Gemini 3.1 Flash-Lite; confirmed with live lecture transcripts in the Kotlin app (1.0.1).
  gemini(
    label: 'Gemini',
    company: 'Google',
    defaultModel: 'gemini-3.1-flash-lite',
    keySite: 'Google AI Studio',
    keyPage: 'https://aistudio.google.com/apikey',
  ),

  /// Free endpoints on build.nvidia.com, about 40 requests a minute. Qwen lists Russian among its languages, and its
  /// 35B-A3B mixture of experts runs only 3B parameters per word, so it answers fast.
  nvidia(
    label: 'NVIDIA',
    company: 'NVIDIA',
    defaultModel: 'qwen/qwen4-35b-a3b',
    keySite: 'build.nvidia.com',
    keyPage: 'https://build.nvidia.com/settings/api-keys',
  ),

  /// The app owner's relay (VPS in Germany): no key, needs Google sign-in. The server holds the key and the prompt,
  /// so students need only a connection that reaches it.
  server(
    label: 'Arislushai server',
    company: 'the Arislushai server',
    defaultModel: 'gemini-3.1-flash-lite',
    keySite: '',
    keyPage: '',
  );

  /// Whether the student brings their own key; the server needs a Google sign-in instead.
  bool get needsKey => this != AiProvider.server;

  const AiProvider({
    required this.label,
    required this.company,
    required this.defaultModel,
    required this.keySite,
    required this.keyPage,
  });

  final String label;
  final String company;
  final String defaultModel;

  /// Where a student creates a key, by name and address.
  final String keySite;
  final String keyPage;
}

class AiException implements Exception {
  AiException(this.message, {this.code = 0});

  final String message;

  /// HTTP status, 0 for network problems.
  final int code;

  @override
  String toString() => message;
}

/// One way to have a transcript summarized. PRIVACY: implementations send only transcript text, keep the key out of
/// URLs and never log it.
abstract class AiClient {
  Future<String> generate({
    required String apiKey,
    required String model,
    required String system,
    required String user,
  });

  /// Models this key can use for text.
  Future<List<String>> listModels(String apiKey);

  /// A one-word round trip: proves the key and the model work.
  Future<void> test({required String apiKey, required String model});

  /// The model's reply to a summary request ([parseSummary] reads it). Key-based providers build the prompt here;
  /// the relay server builds it itself.
  Future<String> summarize({
    required String apiKey,
    required String model,
    required String transcript,
    required String? previous,
    required String language,
  }) => generate(
    apiKey: apiKey,
    model: model,
    system: summarySystemPrompt(language),
    user: summaryRequest(transcript: transcript, previous: previous),
  );
}

/// Runs [once] up to 3 times, retrying only overload and rate limits (429, 5xx), which usually clear in seconds. A bad
/// key or a missing model fails at once.
Future<String> withRetries(Future<String> Function() once, {required Duration backoff}) async {
  var wait = backoff;
  for (var attempt = 1; ; attempt++) {
    try {
      return await once();
    } on AiException catch (e) {
      final transient = e.code == 429 || e.code >= 500;
      if (!transient || attempt == 3) rethrow;
    }
    await Future<void>.delayed(wait);
    wait *= 2;
  }
}

/// Sends [req] and returns the status and the body as text. Network failures become an [AiException] naming [who].
Future<(int, String)> sendRequest(http.Client client, http.BaseRequest req, String who) async {
  try {
    final res = await http.Response.fromStream(await client.send(req).timeout(const Duration(seconds: 120)));
    return (res.statusCode, utf8.decode(res.bodyBytes));
  } on SocketException {
    throw AiException('No internet connection. Summaries need the internet; captions do not.');
  } on TimeoutException {
    throw AiException('$who did not answer in time. Try again.');
  } on http.ClientException catch (e) {
    throw AiException('Network error: ${e.message}');
  }
}

/// The human part of an error body, whichever shape the service uses: Google and OpenAI put it in `error.message`,
/// NVIDIA in `detail` or `title`.
String errorText(String body) {
  try {
    final j = jsonDecode(body) as Map;
    final e = j['error'];
    final msg = e is Map ? e['message'] : (e is String ? e : null);
    return (msg ?? j['detail'] ?? j['message'] ?? j['title'] ?? body).toString();
  } catch (_) {
    return body.length > 200 ? body.substring(0, 200) : body;
  }
}
