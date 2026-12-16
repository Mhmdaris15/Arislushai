import 'package:arislushai/core/account/firebase_accounts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';

void main() {
  test('a setup problem says so instead of blaming the connection', () {
    final text = signInErrorText(GoogleSignInExceptionCode.clientConfigurationError);
    expect(text, contains('not set up'));
    expect(text, isNot(contains('internet')));
  });

  test('other failures point at the connection', () {
    expect(signInErrorText(GoogleSignInExceptionCode.unknownError), contains('internet'));
  });
}
