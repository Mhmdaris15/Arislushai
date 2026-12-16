import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

import 'account.dart';

/// What the student reads when Google sign-in fails.
String signInErrorText(GoogleSignInExceptionCode code) => switch (code) {
  GoogleSignInExceptionCode.clientConfigurationError || GoogleSignInExceptionCode.providerConfigurationError =>
    'Google sign-in is not set up in this version of the app yet. Use your own key above meanwhile.',
  _ => 'Google sign-in failed (${code.name}). Check the internet connection and try again.',
};

/// Google sign-in through Firebase Auth. The server checks the Firebase token, so it never sees a password.
class FirebaseAccounts implements AccountService {
  FirebaseAccounts({FirebaseAuth? auth}) : _auth = auth ?? FirebaseAuth.instance;

  final FirebaseAuth _auth;
  Future<void>? _google;

  // The web client id comes from google-services.json, so initialize() needs no arguments.
  Future<void> _ready() => _google ??= GoogleSignIn.instance.initialize();

  static Account? _toAccount(User? u) =>
      u == null ? null : Account(uid: u.uid, email: u.email ?? '', name: u.displayName ?? '');

  @override
  Stream<Account?> changes() => _auth.authStateChanges().map(_toAccount);

  @override
  Future<Account?> signIn() async {
    await _ready();
    final GoogleSignInAccount google;
    try {
      google = await GoogleSignIn.instance.authenticate();
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) return null;
      throw StateError(signInErrorText(e.code));
    }
    final idToken = google.authentication.idToken;
    if (idToken == null) throw StateError('Google did not return a sign-in token. Try again.');
    final result = await _auth.signInWithCredential(GoogleAuthProvider.credential(idToken: idToken));
    return _toAccount(result.user);
  }

  @override
  Future<void> signOut() async {
    await _auth.signOut();
    await _ready();
    await GoogleSignIn.instance.signOut();
  }

  @override
  Future<String?> idToken() async => _auth.currentUser?.getIdToken();
}
