import 'dart:async';
import 'dart:convert';

import 'package:arislushai/core/account/account.dart';
import 'package:arislushai/core/ai/server_client.dart';
import 'package:arislushai/core/theme/app_theme.dart';
import 'package:arislushai/features/settings/feedback_screen.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _FakeAccounts implements AccountService {
  _FakeAccounts(Account? start) : _now = start {
    _ctl.add(start);
  }
  Account? _now;
  final _ctl = StreamController<Account?>.broadcast();
  int signIns = 0;

  @override
  Stream<Account?> changes() async* {
    yield _now;
    yield* _ctl.stream;
  }

  @override
  Future<Account?> signIn() async {
    signIns++;
    _now = const Account(uid: 'u', email: 'ana@example.com');
    _ctl.add(_now);
    return _now;
  }

  @override
  Future<void> signOut() async {}

  @override
  Future<String?> idToken() async => _now == null ? null : 'tok';
}

Future<List<http.Request>> _pumpFeedback(WidgetTester tester, _FakeAccounts accounts) async {
  final sent = <http.Request>[];
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        accountServiceProvider.overrideWithValue(accounts),
        serverClientProvider.overrideWithValue(
          ServerClient(
            base: 'https://relay.test',
            idToken: accounts.idToken,
            client: MockClient((r) async {
              sent.add(r);
              return http.Response('{"ok":true}', 200);
            }),
          ),
        ),
      ],
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: const MediaQueryData(size: Size(390, 1000), disableAnimations: true),
          child: AppTheme.standard(
            child: Navigator(
              onGenerateRoute: (_) => PageRouteBuilder(pageBuilder: (_, _, _) => const FeedbackScreen()),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return sent;
}

void main() {
  testWidgets('a signed-in student sends feedback to the server and is thanked', (tester) async {
    final sent = await _pumpFeedback(tester, _FakeAccounts(const Account(uid: 'u', email: 'ana@example.com')));
    await tester.enterText(find.byType(EditableText), 'Translation lags in long lectures');
    await tester.tap(find.text('Send'));
    await tester.pumpAndSettle();

    expect(sent, hasLength(1));
    expect(sent.single.url.path, '/v1/feedback');
    final body = jsonDecode(sent.single.body) as Map<String, dynamic>;
    expect(body['message'], 'Translation lags in long lectures');
    expect(body['appVersion'], isNotEmpty);
    expect(find.textContaining('Thank you'), findsWidgets);
    expect(find.text('Translation lags in long lectures'), findsNothing, reason: 'the box is cleared');
    await tester.pump(const Duration(seconds: 10)); // let the toast leave
  });

  testWidgets('without a sign-in, the button signs in first', (tester) async {
    final accounts = _FakeAccounts(null);
    final sent = await _pumpFeedback(tester, accounts);
    expect(find.text('Sign in with Google to send'), findsOneWidget);
    await tester.tap(find.text('Sign in with Google to send'));
    await tester.pumpAndSettle();
    expect(accounts.signIns, 1);
    expect(find.text('Send'), findsOneWidget);
    expect(sent, isEmpty);
  });
}
