import 'package:shared_preferences/shared_preferences.dart';
import '../models/toon_models.dart';

class StorageService {
  static const _keyCharacters = 'saved_characters_v1';

  static Future<List<CharacterRig>> loadCharacters() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_keyCharacters) ?? [];
    return raw.map(CharacterRig.decode).toList();
  }

  static Future<void> saveCharacter(CharacterRig rig) async {
    final list = await loadCharacters();
    final idx = list.indexWhere((c) => c.id == rig.id);
    if (idx >= 0) {
      list[idx] = rig;
    } else {
      list.add(rig);
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_keyCharacters, list.map((c) => c.encode()).toList());
  }

  static Future<void> deleteCharacter(String id) async {
    final list = await loadCharacters();
    list.removeWhere((c) => c.id == id);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_keyCharacters, list.map((c) => c.encode()).toList());
  }
}
