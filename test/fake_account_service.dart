import 'dart:async';

import 'package:farkle/account/account_service.dart';

/// Service de comptes en mémoire, pour tester les écrans sans Firebase.
class FakeAccountService implements AccountService {
  final _users = StreamController<AccountUser?>.broadcast();
  final _profiles = StreamController<void>.broadcast();
  final Map<String, String> passwords = {}; // email -> mot de passe
  final Map<String, String> pseudos = {}; // uid -> pseudo
  AccountUser? _current;

  void _setUser(AccountUser? u) {
    _current = u;
    _users.add(u);
  }

  @override
  Stream<AccountUser?> userChanges() async* {
    yield _current;
    yield* _users.stream;
  }

  @override
  AccountUser? get currentUser => _current;

  @override
  Stream<Profile?> profile(String uid) async* {
    Profile? read() =>
        pseudos[uid] == null ? null : Profile(uid: uid, pseudo: pseudos[uid]!);
    yield read();
    await for (final _ in _profiles.stream) {
      yield read();
    }
  }

  @override
  Future<void> signIn({required String email, required String password}) async {
    if (passwords[email] != password) {
      throw const AccountException('Email ou mot de passe incorrect.');
    }
    _setUser(AccountUser(uid: 'uid-$email', email: email));
  }

  @override
  Future<void> signUp({required String email, required String password}) async {
    if (passwords.containsKey(email)) {
      throw const AccountException('Un compte existe déjà avec cet email.');
    }
    passwords[email] = password;
    _setUser(AccountUser(uid: 'uid-$email', email: email));
  }

  @override
  Future<void> signInWithGoogle() async =>
      _setUser(const AccountUser(uid: 'uid-google', email: 'g@example.com'));

  @override
  Future<void> sendPasswordReset(String email) async {}

  @override
  Future<void> signOut() async => _setUser(null);

  @override
  Future<void> setPseudo(String pseudo) async {
    final error = validatePseudo(pseudo);
    if (error != null) throw AccountException(error);
    final lower = pseudo.trim().toLowerCase();
    final taken = pseudos.entries.any(
      (e) => e.key != _current!.uid && e.value.toLowerCase() == lower,
    );
    if (taken) throw const AccountException('Ce pseudo est déjà pris.');
    pseudos[_current!.uid] = pseudo.trim();
    _profiles.add(null);
  }

  @override
  Future<void> deleteAccount() async {
    final uid = _current!.uid;
    pseudos.remove(uid);
    passwords.remove(_current!.email);
    _profiles.add(null);
    _setUser(null);
  }
}
