import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ai/server_client.dart';

/// A signed-in Google account. Sign-in is optional: it unlocks server summaries and feedback, never captions.
class Account {
  const Account({required this.uid, required this.email, this.name = ''});
  final String uid;
  final String email;
  final String name;
}

abstract class AccountService {
  /// The current account, then every change (sign-in, sign-out, expiry).
  Stream<Account?> changes();

  /// Shows Google's account picker. Null when the student cancels.
  Future<Account?> signIn();

  Future<void> signOut();

  /// A fresh token proving who is signed in, for the server; null when nobody is.
  Future<String?> idToken();
}

/// Until Firebase is set up in this build, sign-in explains that instead of failing quietly.
class UnavailableAccounts implements AccountService {
  const UnavailableAccounts();

  @override
  Stream<Account?> changes() => Stream.value(null);

  @override
  Future<Account?> signIn() => throw StateError('Google sign-in is not available in this build.');

  @override
  Future<void> signOut() async {}

  @override
  Future<String?> idToken() async => null;
}

/// Replaced in main() with the Firebase implementation.
final accountServiceProvider = Provider<AccountService>((ref) => const UnavailableAccounts());

final accountProvider = StreamProvider<Account?>((ref) => ref.watch(accountServiceProvider).changes());

final serverClientProvider = Provider<ServerClient>(
  (ref) => ServerClient(idToken: () => ref.read(accountServiceProvider).idToken()),
);
