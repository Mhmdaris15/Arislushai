import 'dart:convert';

import 'package:arislushai/core/ai/ai_client.dart';
import 'package:arislushai/core/ai/gemini_client.dart';
import 'package:arislushai/core/ai/summary_prompt.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

http.Response reply(String text) => http.Response(
  jsonEncode({
    'candidates': [
      {
        'content': {
          'parts': [
            {'text': text},
          ],
        },
      },
    ],
  }),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  test('sends the key in a header, never in the URL, and returns the text', () async {
    late http.Request seen;
    final c = GeminiClient(
      client: MockClient((r) async {
        seen = r;
        return reply('OK');
      }),
    );
    expect(await c.generate(apiKey: 'secret-key', model: 'gemini-3.1-flash-lite', system: 's', user: 'u'), 'OK');
    expect(seen.url.toString(), isNot(contains('secret-key')));
    expect(seen.url.path, endsWith('/models/gemini-3.1-flash-lite:generateContent'));
    expect(seen.headers['x-goog-api-key'], 'secret-key');
    final body = jsonDecode(seen.body) as Map<String, dynamic>;
    expect(body['systemInstruction']['parts'][0]['text'], 's');
  });

  test('retries overload errors, then succeeds', () async {
    var calls = 0;
    final c = GeminiClient(
      backoff: Duration.zero,
      client: MockClient(
        (r) async => ++calls < 3 ? http.Response('{"error":{"message":"high demand"}}', 503) : reply('done'),
      ),
    );
    expect(await c.generate(apiKey: 'k', model: 'm', system: 's', user: 'u'), 'done');
    expect(calls, 3);
  });

  test('does not retry a bad key, and says what went wrong', () async {
    var calls = 0;
    final c = GeminiClient(
      backoff: Duration.zero,
      client: MockClient((r) async {
        calls++;
        return http.Response('{"error":{"message":"API key not valid"}}', 400);
      }),
    );
    await expectLater(
      c.generate(apiKey: 'k', model: 'm', system: 's', user: 'u'),
      throwsA(isA<AiException>().having((e) => e.message, 'message', contains('key is not valid'))),
    );
    expect(calls, 1);
  });

  test('a location block says the VPN must be on the phone, not the computer', () async {
    final c = GeminiClient(
      backoff: Duration.zero,
      client: MockClient(
        (r) async => http.Response(
          '{"error":{"code":400,"message":"User location is not supported for the API use.","status":"FAILED_PRECONDITION"}}',
          400,
        ),
      ),
    );
    await expectLater(
      c.generate(apiKey: 'k', model: 'm', system: 's', user: 'u'),
      throwsA(isA<AiException>().having((e) => e.message, 'message', contains('VPN on this phone'))),
    );
  });

  test('lists only models that can generate text', () async {
    final c = GeminiClient(
      client: MockClient(
        (r) async => http.Response(
          jsonEncode({
            'models': [
              {
                'name': 'models/gemini-3.1-flash-lite',
                'supportedGenerationMethods': ['generateContent'],
              },
              {
                'name': 'models/text-embedding-5',
                'supportedGenerationMethods': ['embedContent'],
              },
              {
                'name': 'models/gemini-3.1-pro',
                'supportedGenerationMethods': ['generateContent', 'countTokens'],
              },
            ],
          }),
          200,
        ),
      ),
    );
    expect(await c.listModels('k'), ['gemini-3.1-flash-lite', 'gemini-3.1-pro']);
  });

  test('summary reply is split into title and bullets, even with markdown labels', () {
    final s = parseSummary('**TITLE:** «Donna Tartt and The Goldfinch»\n**SUMMARY:**\n- Third novel\n- Trauma and art');
    expect(s.title, 'Donna Tartt and The Goldfinch');
    expect(s.text, '- Third novel\n- Trauma and art');
  });

  test('a reply without labels still gives a title', () {
    final s = parseSummary('- The lecture covers photosynthesis\n- Light reactions');
    expect(s.title, 'The lecture covers photosynthesis');
    expect(s.text, startsWith('- The lecture'));
  });

  test('a later summary sends the previous summary and only the new transcript', () {
    final first = summaryRequest(transcript: 'новый текст', previous: null);
    expect(first, startsWith('Transcript:'));
    final next = summaryRequest(transcript: 'новый текст', previous: '- old point');
    expect(next, contains('- old point'));
    expect(next, contains('новый текст'));
  });
}
