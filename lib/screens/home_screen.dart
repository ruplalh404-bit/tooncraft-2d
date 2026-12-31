import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import '../models/toon_models.dart';
import '../services/storage_service.dart';
import 'rig_studio_screen.dart';
import 'anim_studio_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<CharacterRig> _characters = [];

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final list = await StorageService.loadCharacters();
    setState(() => _characters = list);
  }

  void _newCharacter() async {
    final nameCtrl = TextEditingController(text: 'Hero ${_characters.length + 1}');
    final name = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('নতুন Character নাম'),
        content: TextField(controller: nameCtrl, autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('বাতিল')),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, nameCtrl.text.trim()),
            child: const Text('শুরু করুন'),
          ),
        ],
      ),
    );
    if (name == null || name.isEmpty || !mounted) return;
    final rig = CharacterRig.createEmpty(const Uuid().v4(), name);
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => RigStudioScreen(character: rig)),
    );
    _refresh();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Icons.play_circle_fill, color: Color(0xFFFFB703), size: 28),
            SizedBox(width: 8),
            Text('ToonCraft 2D', style: TextStyle(fontWeight: FontWeight.bold)),
          ],
        ),
      ),
      body: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFFFB703),
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    onPressed: _newCharacter,
                    icon: const Icon(Icons.accessibility_new),
                    label: const Text('Rig Character (Full Screen)'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF00E5FF),
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => AnimStudioScreen(savedCharacters: _characters),
                        ),
                      );
                    },
                    icon: const Icon(Icons.movie_creation),
                    label: const Text('Animation Studio'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            const Text('Saved Characters', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Expanded(
              child: _characters.isEmpty
                  ? const Center(child: Text('এখনও কোনো Character Save করা হয়নি।'))
                  : ListView.builder(
                      itemCount: _characters.length,
                      itemBuilder: (_, i) {
                        final c = _characters[i];
                        return Card(
                          color: const Color(0xFF1C1C28),
                          child: ListTile(
                            leading: const CircleAvatar(
                              backgroundColor: Color(0xFFFFB703),
                              child: Icon(Icons.person, color: Colors.black),
                            ),
                            title: Text(c.name),
                            subtitle: const Text('Front • Side • Back View Ready'),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  icon: const Icon(Icons.edit, color: Colors.cyanAccent),
                                  onPressed: () async {
                                    await Navigator.push(
                                      context,
                                      MaterialPageRoute(builder: (_) => RigStudioScreen(character: c)),
                                    );
                                    _refresh();
                                  },
                                ),
                                IconButton(
                                  icon: const Icon(Icons.delete, color: Colors.redAccent),
                                  onPressed: () async {
                                    await StorageService.deleteCharacter(c.id);
                                    _refresh();
                                  },
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
