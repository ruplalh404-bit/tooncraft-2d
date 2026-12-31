import 'dart:io';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';
import 'package:uuid/uuid.dart';
import '../models/toon_models.dart';

class AnimStudioScreen extends StatefulWidget {
  final List<CharacterRig> savedCharacters;
  const AnimStudioScreen({super.key, required this.savedCharacters});

  @override
  State<AnimStudioScreen> createState() => _AnimStudioScreenState();
}

class _AnimStudioScreenState extends State<AnimStudioScreen> {
  final List<SceneLayer> _layers = [];
  final List<List<SceneLayer>> _undoStack = [];
  String? _selectedId;
  Color _bgColor = const Color(0xFF004D40);
  double _camZoom = 1.0;
  double _playhead = 0.0;
  bool _isPlaying = false;
  String _exportQuality = '2K';
  final _picker = ImagePicker();

  SceneLayer? get _selected => _layers.isEmpty
      ? null
      : _layers.firstWhere((l) => l.id == _selectedId, orElse: () => _layers.first);

  void _pushUndo() {
    _undoStack.add(_layers.map((e) => e.copyWith()).toList());
    if (_undoStack.length > 20) _undoStack.removeAt(0);
  }

  void _undo() {
    if (_undoStack.isEmpty) return;
    setState(() {
      _layers
        ..clear()
        ..addAll(_undoStack.removeLast());
    });
  }

  Future<void> _addGalleryLayer(LayerType type) async {
    final f = await _picker.pickImage(source: ImageSource.gallery);
    if (f == null) return;
    _pushUndo();
    final layer = SceneLayer(
      id: const Uuid().v4(),
      name: '${type.name.toUpperCase()} ${_layers.length + 1}',
      type: type,
      imagePath: f.path,
      startSec: _playhead,
      endSec: _playhead + 15,
    );
    setState(() {
      _layers.add(layer);
      _selectedId = layer.id;
    });
  }

  void _addSavedCharacter(CharacterRig c) {
    _pushUndo();
    final layer = SceneLayer(
      id: const Uuid().v4(),
      name: c.name,
      type: LayerType.character,
      characterId: c.id,
      startSec: _playhead,
      endSec: _playhead + 20,
    );
    setState(() {
      _layers.add(layer);
      _selectedId = layer.id;
    });
  }

  void _cutSelected() {
    final l = _selected;
    if (l == null) return;
    if (_playhead <= l.startSec || _playhead >= l.endSec) return;
    _pushUndo();
    final right = l.copyWith(id: const Uuid().v4(), startSec: _playhead, endSec: l.endSec);
    setState(() {
      l.endSec = _playhead;
      _layers.add(right);
    });
  }

  void _deleteSelected() {
    final l = _selected;
    if (l == null) return;
    _pushUndo();
    setState(() {
      _layers.removeWhere((e) => e.id == l.id);
      _selectedId = _layers.isNotEmpty ? _layers.first.id : null;
    });
  }

  void _pickColor(Color current, ValueChanged<Color> onPicked) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Color বেছে নিন'),
        content: SingleChildScrollView(
          child: ColorPicker(pickerColor: current, onColorChanged: onPicked),
        ),
        actions: [
          ElevatedButton(onPressed: () => Navigator.pop(context), child: const Text('Done')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sel = _selected;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Animation Studio'),
        actions: [
          DropdownButton<String>(
            value: _exportQuality,
            underline: const SizedBox(),
            items: const [
              DropdownMenuItem(value: '2K', child: Text('2K')),
              DropdownMenuItem(value: '4K', child: Text('4K')),
            ],
            onChanged: (v) => setState(() => _exportQuality = v ?? '2K'),
          ),
          IconButton(
            icon: const Icon(Icons.download, color: Color(0xFFFFB703)),
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('$_exportQuality রেন্ডার পাইপলাইন রেডি (FFmpeg যুক্ত করুন)')),
              );
            },
          ),
        ],
      ),
      body: Column(
        children: [
          // Canvas Preview
          Expanded(
            flex: 5,
            child: ClipRect(
              child: Container(
                width: double.infinity,
                color: _bgColor,
                child: Transform.scale(
                  scale: _camZoom,
                  child: Stack(
                    alignment: Alignment.center,
                    children: _layers
                        .where((l) => _playhead >= l.startSec && _playhead <= l.endSec)
                        .map((l) {
                      Widget content = l.imagePath != null
                          ? Image.file(File(l.imagePath!), width: 150, height: 150, fit: BoxFit.contain)
                          : Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: Colors.black54,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: l.id == _selectedId ? const Color(0xFF00E5FF) : Colors.white30,
                                ),
                              ),
                              child: Text('${l.name}\n${l.viewAngle.name} | ${l.emotion.name}',
                                  textAlign: TextAlign.center, style: const TextStyle(fontSize: 11)),
                            );

                      if (l.blur > 0) {
                        content = ImageFiltered(
                          imageFilter: ImageFilter.blur(sigmaX: l.blur, sigmaY: l.blur),
                          child: content,
                        );
                      }

                      return Positioned(
                        left: 120 + l.x,
                        top: 80 + l.y,
                        child: GestureDetector(
                          onTap: () => setState(() => _selectedId = l.id),
                          onPanUpdate: (d) => setState(() {
                            l.x += d.delta.dx;
                            l.y += d.delta.dy;
                          }),
                          child: Opacity(
                            opacity: l.opacity.clamp(0.0, 1.0),
                            child: Transform.scale(
                              scaleX: l.scaleX,
                              scaleY: l.scaleY,
                              child: Container(
                                decoration: BoxDecoration(
                                  boxShadow: [
                                    if (l.enableShadow)
                                      BoxShadow(
                                        color: Colors.black.withOpacity(0.6),
                                        offset: Offset(l.shadowX, l.shadowY),
                                        blurRadius: 10,
                                      ),
                                    if (l.enableRim)
                                      BoxShadow(
                                        color: Color(l.rimColorValue),
                                        offset: Offset(l.rimX, l.rimY),
                                        blurRadius: l.rimSize,
                                      ),
                                  ],
                                ),
                                child: content,
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ),
            ),
          ),

          // Playback & Edit Bar
          Container(
            color: const Color(0xFF161622),
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  IconButton(icon: const Icon(Icons.skip_previous), onPressed: () => setState(() => _playhead = (_playhead - 1).clamp(0, 1200))),
                  IconButton(
                    icon: Icon(_isPlaying ? Icons.pause : Icons.play_arrow, color: const Color(0xFFFFB703)),
                    onPressed: () => setState(() => _isPlaying = !_isPlaying),
                  ),
                  IconButton(icon: const Icon(Icons.stop), onPressed: () => setState(() { _isPlaying = false; _playhead = 0; })),
                  IconButton(icon: const Icon(Icons.skip_next), onPressed: () => setState(() => _playhead = (_playhead + 1).clamp(0, 1200))),
                  IconButton(icon: const Icon(Icons.undo), onPressed: _undo),
                  IconButton(icon: const Icon(Icons.content_cut), onPressed: _cutSelected),
                  IconButton(icon: const Icon(Icons.delete, color: Colors.redAccent), onPressed: _deleteSelected),
                  TextButton(
                    onPressed: () => _pickColor(_bgColor, (c) => setState(() => _bgColor = c)),
                    child: const Text('BG Color'),
                  ),
                ],
              ),
            ),
          ),

          // Add Layer Buttons
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Row(
              children: [
                ActionChip(label: const Text('+ BG'), onPressed: () => _addGalleryLayer(LayerType.background)),
                const SizedBox(width: 6),
                ActionChip(label: const Text('+ Object'), onPressed: () => _addGalleryLayer(LayerType.object)),
                const SizedBox(width: 6),
                ActionChip(label: const Text('+ Vehicle'), onPressed: () => _addGalleryLayer(LayerType.vehicle)),
                const SizedBox(width: 6),
                ...widget.savedCharacters.map((c) => Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ActionChip(
                        avatar: const Icon(Icons.person, size: 15),
                        label: Text('+ ${c.name}'),
                        onPressed: () => _addSavedCharacter(c),
                      ),
                    )),
              ],
            ),
          ),

          // Layer Controls (Shadow, Rim Light, Opacity, Blur, Zoom, Emotion)
          if (sel != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              color: const Color(0xFF1C1C28),
              child: Column(
                children: [
                  Row(
                    children: [
                      const Text('Opacity', style: TextStyle(fontSize: 10)),
                      Expanded(child: Slider(value: sel.opacity, onChanged: (v) => setState(() => sel.opacity = v))),
                      const Text('Blur', style: TextStyle(fontSize: 10)),
                      Expanded(child: Slider(value: sel.blur, max: 15, onChanged: (v) => setState(() => sel.blur = v))),
                      const Text('Cam', style: TextStyle(fontSize: 10)),
                      Expanded(child: Slider(value: _camZoom, min: 0.5, max: 3.0, onChanged: (v) => setState(() => _camZoom = v))),
                    ],
                  ),
                  Row(
                    children: [
                      FilterChip(
                        label: const Text('Shadow', style: TextStyle(fontSize: 10)),
                        selected: sel.enableShadow,
                        onSelected: (v) => setState(() => sel.enableShadow = v),
                      ),
                      const SizedBox(width: 6),
                      FilterChip(
                        label: const Text('Rim Light', style: TextStyle(fontSize: 10)),
                        selected: sel.enableRim,
                        onSelected: (v) => setState(() => sel.enableRim = v),
                      ),
                      const SizedBox(width: 6),
                      ActionChip(
                        label: const Text('Rim Color', style: TextStyle(fontSize: 10)),
                        onPressed: () => _pickColor(Color(sel.rimColorValue), (c) => setState(() => sel.rimColorValue = c.value)),
                      ),
                      const Spacer(),
                      DropdownButton<EmotionPreset>(
                        value: sel.emotion,
                        underline: const SizedBox(),
                        items: EmotionPreset.values
                            .map((e) => DropdownMenuItem(value: e, child: Text(e.name, style: const TextStyle(fontSize: 11))))
                            .toList(),
                        onChanged: (v) => setState(() => sel.emotion = v ?? EmotionPreset.neutral),
                      ),
                    ],
                  ),
                ],
              ),
            ),

          // Multi-Track Reorderable Timeline (ওপর-নিচে করে সামনে/পেছনে)
          Expanded(
            flex: 3,
            child: ReorderableListView.builder(
              itemCount: _layers.length,
              onReorder: (oldIndex, newIndex) {
                setState(() {
                  if (newIndex > oldIndex) newIndex--;
                  final item = _layers.removeAt(oldIndex);
                  _layers.insert(newIndex, item);
                });
              },
              itemBuilder: (_, i) {
                final l = _layers[i];
                final isSel = l.id == _selectedId;
                return ListTile(
                  key: ValueKey(l.id),
                  dense: true,
                  tileColor: isSel ? const Color(0xFF2B2B40) : const Color(0xFF161622),
                  leading: const Icon(Icons.drag_handle, size: 18),
                  title: Text('${l.name} (${l.startSec.toStringAsFixed(0)}s - ${l.endSec.toStringAsFixed(0)}s)',
                      style: const TextStyle(fontSize: 12)),
                  trailing: Text(l.type.name, style: const TextStyle(fontSize: 10, color: Colors.white54)),
                  onTap: () => setState(() => _selectedId = l.id),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
