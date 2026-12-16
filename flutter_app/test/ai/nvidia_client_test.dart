import 'dart:convert';

import 'package:arislushai/core/ai/ai_client.dart';
import 'package:arislushai/core/ai/nvidia_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

http.Response reply(String text) => http.Response(
  jsonEncode({
    'choices': [
      {
        'message': {'role': 'assistant', 'content': text},
      },
    ],
  }),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

NvidiaClient failing(int code, String body, {void Function()? onCall}) => NvidiaClient(
  backoff: Duration.zero,
  client: MockClient((r) async {
    onCall?.call();
    return http.Response(body, code);
  }),
);

Matcher saying(String text) => throwsA(isA<AiException>().having((e) => e.message, 'message', contains(text)));

void main() {
  test('sends an OpenAI-style chat request with the key as a bearer token, never in the URL', () async {
    late http.Request seen;
    final c = NvidiaClient(
      client: MockClient((r) async {
        seen = r;
        return reply('OK');
      }),
    );
    expect(await c.generate(apiKey: 'nvapi-secret', model: 'qwen/qwen4-35b-a3b', system: 's', user: 'u'), 'OK');
    expect(seen.url.toString(), 'https://integrate.api.nvidia.com/v1/chat/completions');
    expect(seen.headers['authorization'], 'Bearer nvapi-secret');
    final body = jsonDecode(seen.body) as Map<String, dynamic>;
    expect(body['model'], 'qwen/qwen4-35b-a3b');
    expect(body['stream'], false);
    expect(body['messages'], [
      {'role': 'system', 'content': 's'},
      {'role': 'user', 'content': 'u'},
    ]);
  });

  test('drops the thinking a reasoning model writes before its answer', () async {
    final c = NvidiaClient(
      client: MockClient((r) async => reply('<think>\nThe user wants…\n</think>\n\nTITLE: Cells')),
    );
    expect(await c.generate(apiKey: 'k', model: 'm', system: 's', user: 'u'), 'TITLE: Cells');
  });

  test('retries rate limits and overload, then succeeds', () async {
    var calls = 0;
    final c = NvidiaClient(
      backoff: Duration.zero,
      client: MockClient(
        (r) async => ++calls < 3 ? http.Response('{"status":429,"title":"Too Many Requests"}', 429) : reply('done'),
      ),
    );
    expect(await c.generate(apiKey: 'k', model: 'm', system: 's', user: 'u'), 'done');
    expect(calls, 3);
  });

  test('does not retry a bad key, and says what went wrong', () async {
    var calls = 0;
    final c = failing(
      401,
      '{"status":401,"title":"Unauthorized","detail":"Authentication failed"}',
      onCall: () => calls++,
    );
    await expectLater(c.generate(apiKey: 'k', model: 'm', system: 's', user: 'u'), saying('NVIDIA key is not valid'));
    expect(calls, 1);
  });

  test('a location block tells the student to turn on a VPN on the phone itself', () async {
    final c = failing(451, '{"status":451,"title":"Unavailable For Legal Reasons"}');
    await expectLater(c.generate(apiKey: 'k', model: 'm', system: 's', user: 'u'), saying('VPN on this phone'));
  });

  test('an OpenAI-style error message is shown too', () async {
    final c = failing(404, '{"error":{"message":"Function not found for account"}}');
    await expectLater(c.generate(apiKey: 'k', model: 'm', system: 's', user: 'u'), saying('Choose another one'));
  });

  test('lists chat models only, not embedding, safety or retrieval models', () async {
    final c = NvidiaClient(
      client: MockClient(
        (r) async => http.Response(
          jsonEncode({
            'data': [
              for (final id in [
                'qwen/qwen4-35b-a3b',
                'nvidia/nemotron-3.5-embed-1b',
                'nvidia/llama-3.1-nemotron-safety-guard-8b-v3',
                'nvidia/llama-3.2-nemoretriever-1b-vlm-embed-v1',
                'moonshotai/kimi-k3.1-pro',
                'nvidia/nvclip',
                'fastino/gliner2-pii',
                'snowflake/arctic-embed-l',
                'bigcode/starcoder2-15b',
              ])
                {'id': id, 'object': 'model'},
            ],
          }),
          200,
        ),
      ),
    );
    expect(await c.listModels('k'), ['moonshotai/kimi-k3.1-pro', 'qwen/qwen4-35b-a3b']);
  });
}
