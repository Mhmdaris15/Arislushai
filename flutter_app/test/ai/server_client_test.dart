import 'dart:convert';

import 'package:arislushai/core/ai/ai_client.dart';
import 'package:arislushai/core/ai/server_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

ServerClient client(Future<http.Response> Function(http.Request r) handler, {String? token = 'id-token'}) =>
    ServerClient(base: 'https://relay.test', idToken: () async => token, client: MockClient(handler));

Matcher saying(String text) => throwsA(isA<AiException>().having((e) => e.message, 'message', contains(text)));

void main() {
  test('sends only the transcript, the summary so far and the language, with the sign-in token', () async {
    late http.Request seen;
    final c = client((r) async {
      seen = r;
      return http.Response(
        jsonEncode({'reply': 'TITLE: Клетки\nSUMMARY:\n- a'}),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });
    final reply = await c.summarize(
      apiKey: '',
      model: '',
      transcript: 'митохондрии',
      previous: '- old',
      language: 'English',
    );
    expect(reply, startsWith('TITLE: Клетки'));
    expect(seen.url.toString(), 'https://relay.test/v1/summarize');
    expect(seen.headers['authorization'], 'Bearer id-token');
    expect(jsonDecode(seen.body), {'transcript': 'митохондрии', 'previous': '- old', 'language': 'English'});
  });

  test('without a sign-in it asks for one and sends nothing', () async {
    var calls = 0;
    final c = client((r) async => http.Response('{}', 200 + calls++ * 0), token: null);
    await expectLater(
      c.summarize(apiKey: '', model: '', transcript: 't', previous: null, language: 'English'),
      saying('Sign in with Google'),
    );
    expect(calls, 0);
  });

  test("shows the server's own explanation, such as the daily limit", () async {
    final c = client(
      (r) async => http.Response(jsonEncode({'error': 'You have used your 60 summaries a day on the server.'}), 429),
    );
    await expectLater(
      c.summarize(apiKey: '', model: '', transcript: 't', previous: null, language: 'English'),
      saying('60 summaries a day'),
    );
  });

  test('reads the account usage and the remote config', () async {
    final c = client(
      (r) async => switch (r.url.path) {
        '/v1/me' => http.Response(jsonEncode({'email': 'a@b.c', 'usedToday': 3, 'dailyLimit': 60}), 200),
        '/v1/config' => http.Response(jsonEncode({'serverSummaries': false, 'notice': 'Back Monday'}), 200),
        _ => http.Response('{}', 404),
      },
    );
    final me = await c.me();
    expect((me.usedToday, me.dailyLimit), (3, 60));
    final cfg = await c.config();
    expect((cfg.serverSummaries, cfg.notice), (false, 'Back Monday'));
  });

  test('feedback goes to the server with the app version', () async {
    late Map<String, dynamic> body;
    final c = client((r) async {
      body = jsonDecode(r.body) as Map<String, dynamic>;
      return http.Response('{"ok":true}', 200);
    });
    await c.sendFeedback('Great app', appVersion: '2.1.0', device: 'Android 15');
    expect(body, {'message': 'Great app', 'appVersion': '2.1.0', 'device': 'Android 15'});
  });

  test('key-based providers build the prompt themselves', () async {
    final seen = <String>[];
    final fake = _Echo(seen);
    await fake.summarize(apiKey: 'k', model: 'm', transcript: 'новое', previous: '- old', language: 'Russian');
    expect(seen[0], contains('Write in Russian'));
    expect(seen[1], contains('- old'));
    expect(seen[1], contains('новое'));
  });
}

class _Echo extends AiClient {
  _Echo(this.seen);
  final List<String> seen;

  @override
  Future<String> generate({
    required String apiKey,
    required String model,
    required String system,
    required String user,
  }) async {
    seen.addAll([system, user]);
    return 'TITLE: x';
  }

  @override
  Future<List<String>> listModels(String apiKey) async => const [];

  @override
  Future<void> test({required String apiKey, required String model}) async {}
}
