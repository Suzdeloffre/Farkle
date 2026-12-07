import 'package:shared_preferences/shared_preferences.dart';

/// Mémorise le dernier mode choisi pour jouer contre Henris.
abstract class HenrisModeStore {
  /// `true` = didactique, `false` = strict, `null` = jamais choisi.
  Future<bool?> loadDidactic();

  Future<void> saveDidactic(bool didactic);
}

/// Implémentation persistante (shared_preferences).
class PrefsHenrisModeStore implements HenrisModeStore {
  const PrefsHenrisModeStore();
  static const _key = 'henris_mode_didactic';

  @override
  Future<bool?> loadDidactic() async =>
      (await SharedPreferences.getInstance()).getBool(_key);

  @override
  Future<void> saveDidactic(bool didactic) async =>
      (await SharedPreferences.getInstance()).setBool(_key, didactic);
}

/// Implémentation en mémoire, pour les tests.
class MemoryHenrisModeStore implements HenrisModeStore {
  MemoryHenrisModeStore([this.value]);
  bool? value;

  @override
  Future<bool?> loadDidactic() async => value;

  @override
  Future<void> saveDidactic(bool didactic) async => value = didactic;
}
