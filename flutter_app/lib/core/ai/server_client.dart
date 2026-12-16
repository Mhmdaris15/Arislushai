import 'dart:convert';

import 'package:http/http.dart' as http;

import 'ai_client.dart';

/// Where the relay runs: the owner's VPS, behind Traefik with a Let's Encrypt certificate.
const kServerBase = 'https://arislushai-api.191.218.161.220.sslip.io';

class ServerUsage {
  const ServerUsage({required this.email, required this.usedToday, required this.dailyLimit});
  final String email;
  final int usedToday;
  final int dailyLimit;
}

/// What the owner can change on the server without a release.
class ServerConfig {
  const ServerConfig({this.serverSummaries = true, this.notice = ''});
  final bool serverSummaries;
  final String notice;
}

/// The owner's relay. It verifies the Google sign-in, writes the prompt, calls Gemini with the owner's key and
/// returns the reply. The phone sends only transcript text, the summary so far and the language.
class ServerClient extends AiClient {
  ServerClient({required this.idToken, this.base = kServerBase, http.Client? client}) : _http = client ?? http.Client();

  /// A fresh Firebase ID token, or null when nobody is signed in.
  final Future<String?> Function() idToken;
  final String base;
  final http.Client _http;

  @override
  Future<String> summarize({
    required String apiKey,
    required String model,
    required String transcript,
    required String? previous,
    required String language,
  }) async {
    final j = await _call('POST', '/v1/summarize', {
      'transcript': transcript,
      'previous': ?previous,
      'language': language,
    });
    final reply = j['reply'] as String? ?? '';
    if (reply.trim().isEmpty) throw AiException('The server sent an empty reply. Try again.');
    return reply;
  }

  /// The server writes its own prompts; a free-form request is not offered.
  @override
  Future<String> generate({
    required String apiKey,
    required String model,
    required String system,
    required String user,
  }) => throw UnsupportedError('The Arislushai server only writes summaries.');

  @override
  Future<List<String>> listModels(String apiKey) async => const [];

  /// Proves the sign-in works and the server is reachable.
  @override
  Future<void> test({required String apiKey, required String model}) => me();

  Future<ServerUsage> me() async {
    final j = await _call('GET', '/v1/me', null);
    return ServerUsage(
      email: j['email'] as String? ?? '',
      usedToday: (j['usedToday'] as num?)?.toInt() ?? 0,
      dailyLimit: (j['dailyLimit'] as num?)?.toInt() ?? 0,
    );
  }

  Future<ServerConfig> config() async {
    final j = await _call('GET', '/v1/config', null, auth: false);
    return ServerConfig(serverSummaries: j['serverSummaries'] as bool? ?? true, notice: j['notice'] as String? ?? '');
  }

  Future<void> sendFeedback(String message, {required String appVersion, required String device}) =>
      _call('POST', '/v1/feedback', {'message': message, 'appVersion': appVersion, 'device': device});

  Future<Map<String, dynamic>> _call(String method, String path, Map<String, Object?>? body, {bool auth = true}) async {
    final req = http.Request(method, Uri.parse('$base$path'))..headers['accept'] = 'application/json';
    if (auth) {
      final token = await idToken();
      if (token == null) throw AiException('Sign in with Google in Settings, AI summaries, to use the server.');
      req.headers['authorization'] = 'Bearer $token';
    }
    if (body != null) {
      req.headers['content-type'] = 'application/json; charset=utf-8';
      req.body = jsonEncode(body);
    }
    final (code, text) = await sendRequest(_http, req, 'The Arislushai server');
    if (code < 200 || code > 299) {
      final msg = errorText(text);
      throw AiException(
        code == 404 || msg.isEmpty
            ? 'The Arislushai server could not do that ($code). Update the app, or try later.'
            : msg,
        code: code,
      );
    }
    return jsonDecode(text) as Map<String, dynamic>;
  }
}
