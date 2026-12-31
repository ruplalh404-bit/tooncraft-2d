import 'package:shared_preferences/shared_preferences.dart';
import '../models/toon_models.dart';

class StorageService {
  static const String _charsKey = 'tooncraft_characters_v1';

  static Future<List<CharacterRig>> loadCharacters() async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(_charsKey) ?? [];
    final result = <CharacterRig>[];
    for (final raw in list) {
      try {
        result.add(CharacterRig.decode(raw));
      } catch (_) {}
    }
    return result;
  }

  static Future<void> saveCharacter(CharacterRig rig) async {
    final prefs = await SharedPreferences.getInstance();
    final chars = await loadCharacters();
    final idx = chars.indexWhere((c) => c.id == rig.id);
    if (idx >= 0) {
      chars[idx] = rig;
    } else {
      chars.add(rig);
    }
    await prefs.setStringList(
      _charsKey,
      chars.map((c) => c.encode()).toList(),
    );
  }

  static Future<void> deleteCharacter(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final chars = await loadCharacters();
    chars.removeWhere((c) => c.id == id);
    await prefs.setStringList(
      _charsKey,
      chars.map((c) => c.encode()).toList(),
    );
  }

  Future<List<CharacterRig>> getCharacters() => loadCharacters();
  Future<void> save(CharacterRig rig) => saveCharacter(rig);
  Future<void> remove(String id) => deleteCharacter(id);
}

