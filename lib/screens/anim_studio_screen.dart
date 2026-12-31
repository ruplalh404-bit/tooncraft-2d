import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:audioplayers/audioplayers.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:uuid/uuid.dart';
import '../models/toon_models.dart';
import '../services/storage_service.dart';

class AnimStudioScreen extends StatefulWidget {
  final List<CharacterRig>? savedCharacters;
  const AnimStudioScreen({super.key, this.savedCharacters});

  @override
  State<AnimStudioScreen> createState() => _AnimStudioScreenState();
}

class _AnimStudioScreenState extends State<AnimStudioScreen> {
  final GlobalKey _stageKey = GlobalKey();
  final AudioPlayer _audioPlayer = AudioPlayer();

  List<CharacterRig> _characters = [];
  List<SceneLayer> _layers = [];
  List<List<SceneLayer>> _undoStack = [];
  String? _selectedId;

  Color _bgColor = const Color(0xFF0E3B2E);
  String? _bgImagePath;
  double _playhead = 0;
  bool _isPlaying = false;
  Timer? _timer;

  double _camX = 0;
  double _camY = 0;
  double _camZoom = 1.0;
  String _exportQuality = '2K';

  @override
  void initState() {
    super.initState();
    _loadCharacters();
  }

  Future<void> _loadCharacters() async {
    if (widget.savedCharacters != null && widget.savedCharacters!.isNotEmpty) {
      if (mounted) {
        setState(() => _characters = List.from(widget.savedCharacters!));
      }
    }
    final chars = await StorageService.loadCharacters();
    if (!mounted) return;
    setState(() => _characters = chars);
  }

  SceneLayer? get _selected {
    for (final l in _layers) {
      if (l.id == _selectedId) return l;
    }
    return null;
  }

  void _pushUndo() {
    _undoStack.add(_layers.map((e) => e.copyWith()).toList());
    if (_undoStack.length > 25) _undoStack.removeAt(0);
  }

  void _undo() {
    if (_undoStack.isEmpty) return;
    setState(() {
      _layers = _undoStack.removeLast();
      _selectedId = _layers.isNotEmpty ? _layers.first.id : null;
    });
  }

  void _togglePlay() async {
    if (_isPlaying) {
      _timer?.cancel();
      await _audioPlayer.pause();
      setState(() => _isPlaying = false);
      return;
    }

    final audioLayer = _layers.cast<SceneLayer?>().firstWhere(
          (l) => l != null && l.category == AssetCategory.audio && l.mediaPath != null,
          orElse: () => null,
        );
    if (audioLayer != null) {
      await _audioPlayer.play(DeviceFileSource(audioLayer.mediaPath!));
    }

    setState(() => _isPlaying = true);
    _timer = Timer.periodic(const Duration(milliseconds: 50), (_) {
      if (!mounted) return;
      setState(() {
        _playhead += 0.05;
        if (_playhead > 30) _playhead = 0;
      });
    });
  }

  void _cutSelected() {
    final sel = _selected;
    if (sel == null || _playhead <= sel.startSec || _playhead >= sel.endSec) return;
    _pushUndo();
    final idx = _layers.indexWhere((l) => l.id == sel.id);
    final right = sel.copyWith(startSec: _playhead);
    setState(() {
      _layers[idx] = sel.copyWith(endSec: _playhead);
      _layers.insert(
        idx + 1,
        SceneLayer(
          id: const Uuid().v4(),
          category: right.category,
          name: right.name,
          characterId: right.characterId,
          mediaPath: right.mediaPath,
          viewAngle: right.viewAngle,
          emotion: right.emotion,
          actionClip: right.actionClip,
          startSec: right.startSec,
          endSec: right.endSec,
          x: right.x,
          y: right.y,
          scale: right.scale,
          flipX: right.flipX,
          opacity: right.opacity,
          blur: right.blur,
          shadowEnabled: right.shadowEnabled,
          shadowOffsetX: right.shadowOffsetX,
          shadowOffsetY: right.shadowOffsetY,
          shadowOpacity: right.shadowOpacity,
          rimLightEnabled: right.rimLightEnabled,
          rimColorValue: right.rimColorValue,
          rimIntensity: right.rimIntensity,
        ),
      );
    });
  }

  Future<void> _addAsset(AssetCategory cat, String label) async {
    if (cat == AssetCategory.audio) {
      final res = await FilePicker.platform.pickFiles(type: FileType.audio);
      final path = res?.files.single.path;
      if (path == null) return;
      _pushUndo();
      final layer = SceneLayer(
        id: const Uuid().v4(),
        category: AssetCategory.audio,
        name: res!.files.single.name,
        mediaPath: path,
        startSec: _playhead,
        endSec: _playhead + 20,
      );
      setState(() {
        _layers.add(layer);
        _selectedId = layer.id;
      });
      return;
    }

    if (cat == AssetCategory.background) {
      final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
      if (picked == null) return;
      setState(() => _bgImagePath = picked.path);
      return;
    }

    final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (picked == null) return;
    _pushUndo();
    final layer = SceneLayer(
      id: const Uuid().v4(),
      category: cat,
      name: label,
      mediaPath: picked.path,
      startSec: _playhead,
      endSec: _playhead + 12,
      scale: cat == AssetCategory.vehicle ? 1.25 : 0.85,
    );
    setState(() {
      _layers.add(layer);
      _selectedId = layer.id;
    });
  }

  void _addCharacterToScene(CharacterRig rig) {
    _pushUndo();
    final layer = SceneLayer(
      id: const Uuid().v4(),
      category: AssetCategory.character,
      name: rig.name,
      characterId: rig.id,
      startSec: _playhead,
      endSec: _playhead + 15,
    );
    setState(() {
      _layers.add(layer);
      _selectedId = layer.id;
    });
  }

  Future<void> _exportFrameAndShare() async {
    try {
      final boundary = _stageKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return;
      final ratio = _exportQuality == '4K' ? 3.0 : 2.0;
      final ui.Image image = await boundary.toImage(pixelRatio: ratio);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) return;

      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/taletime_${_exportQuality}_${DateTime.now().millisecondsSinceEpoch}.png');
      await file.writeAsBytes(byteData.buffer.asUint8List());
      await Share.shareXFiles([XFile(file.path)], text: 'Tale Time - $_exportQuality Frame');
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Export error: $e')));
    }
  }

  Widget _buildCharacterWidget(SceneLayer layer) {
    CharacterRig? rig;
    for (final c in _characters) {
      if (c.id == layer.characterId) {
        rig = c;
        break;
      }
    }
    final parts = rig?.partsByAngle[layer.viewAngle] ?? [];
    final sorted = [...parts]..sort((a, b) => a.zIndex.compareTo(b.zIndex));

    double bobY = 0;
    double tilt = 0;
    if (_isPlaying) {
      final t = _playhead * 8;
      if (layer.actionClip == 'walk') {
        bobY = math.sin(t) * 6;
        tilt = math.cos(t) * 0.03;
      } else if (layer.actionClip == 'talk') {
        bobY = math.sin(t * 1.5).abs() * -3;
      } else if (layer.actionClip == 'wave') {
        tilt = math.sin(t) * 0.08;
      }
    }

    return Transform.rotate(
      angle: tilt,
      child: Transform.translate(
        offset: Offset(0, bobY),
        child: SizedBox(
          width: 180,
          height: 240,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              if (sorted.isEmpty)
                Center(
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    color: Colors.black54,
                    child: Text('${layer.name}\n(${layer.viewAngle.name})', textAlign: TextAlign.center),
                  ),
                ),
              for (final p in sorted)
                if (p.imagePath != null && File(p.imagePath!).existsSync())
                  Positioned(
                    left: 50 + p.dx,
                    top: 30 + p.dy,
                    child: Transform.rotate(
                      angle: p.rotation,
                      child: Image.file(
                        File(p.imagePath!),
                        width: 80 * p.scale,
                        height: 80 * p.scale,
                        fit: BoxFit.contain,
                      ),
                    ),
                  ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLayerVisual(SceneLayer layer) {
    final active = _playhead >= layer.startSec && _playhead <= layer.endSec;
    if (layer.isHidden || !active || layer.category == AssetCategory.audio) {
      return const SizedBox.shrink();
    }

    Widget child;
    if (layer.category == AssetCategory.character) {
      child = _buildCharacterWidget(layer);
    } else if (layer.mediaPath != null && File(layer.mediaPath!).existsSync()) {
      child = Image.file(
        File(layer.mediaPath!),
        width: layer.category == AssetCategory.vehicle ? 220 : 130,
        fit: BoxFit.contain,
      );
    } else {
      child = Text(layer.name);
    }

    if (layer.flipX) {
      child = Transform(alignment: Alignment.center, transform: Matrix4.rotationY(math.pi), child: child);
    }

    if (layer.shadowEnabled) {
      child = Stack(
        clipBehavior: Clip.none,
        children: [
          Transform.translate(
            offset: Offset(layer.shadowOffsetX, layer.shadowOffsetY),
            child: ColorFiltered(
              colorFilter: ColorFilter.mode(Colors.black.withOpacity(layer.shadowOpacity), BlendMode.srcATop),
              child: child,
            ),
          ),
          child,
        ],
      );
    }

    if (layer.rimLightEnabled) {
      child = Container(
        decoration: BoxDecoration(
          boxShadow: [
            BoxShadow(
              color: Color(layer.rimColorValue).withOpacity(layer.rimIntensity),
              blurRadius: 16,
              spreadRadius: 2,
            ),
          ],
        ),
        child: child,
      );
    }

    if (layer.blur > 0) {
      child = ImageFiltered(
        imageFilter: ui.ImageFilter.blur(sigmaX: layer.blur, sigmaY: layer.blur),
        child: child,
      );
    }

    return Positioned(
      left: 160 + layer.x,
      top: 60 + layer.y,
      child: GestureDetector(
        onTap: () => setState(() => _selectedId = layer.id),
        onPanUpdate: layer.isLocked
            ? null
            : (d) {
                _pushUndo();
                setState(() {
                  layer.x += d.delta.dx;
                  layer.y += d.delta.dy;
                });
              },
        child: Opacity(
          opacity: layer.opacity.clamp(0.05, 1.0),
          child: Transform.scale(
            scale: layer.scale,
            child: Container(
              decoration: BoxDecoration(
                border: _selectedId == layer.id ? Border.all(color: Colors.amber, width: 1.5) : null,
              ),
              child: child,
            ),
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    _audioPlayer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sel = _selected;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Animation Studio (16:9)'),
        actions: [
          DropdownButton<String>(
            value: _exportQuality,
            dropdownColor: const Color(0xFF1A1B2E),
            items: const [
              DropdownMenuItem(value: '2K', child: Text('2K')),
              DropdownMenuItem(value: '4K', child: Text('4K')),
            ],
            onChanged: (v) => setState(() => _exportQuality = v ?? '2K'),
          ),
          IconButton(icon: const Icon(Icons.download), onPressed: _exportFrameAndShare),
        ],
      ),
      body: Column(
        children: [
          AspectRatio(
            aspectRatio: 16 / 9,
            child: RepaintBoundary(
              key: _stageKey,
              child: ClipRect(
                child: Transform(
                  alignment: Alignment.center,
                  transform: Matrix4.identity()
                    ..translate(_camX, _camY)
                    ..scale(_camZoom),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Container(color: _bgColor),
                      if (_bgImagePath != null && File(_bgImagePath!).existsSync())
                        Image.file(File(_bgImagePath!), fit: BoxFit.cover),
                      for (final l in _layers) _buildLayerVisual(l),
                    ],
                  ),
                ),
              ),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                IconButton(icon: const Icon(Icons.skip_previous), onPressed: () => setState(() => _playhead = 0)),
                IconButton(
                  icon: Icon(_isPlaying ? Icons.pause : Icons.play_arrow),
                  onPressed: _togglePlay,
                ),
                IconButton(icon: const Icon(Icons.undo), onPressed: _undo),
                IconButton(icon: const Icon(Icons.content_cut), onPressed: _cutSelected),
                if (sel != null)
                  IconButton(
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () {
                      _pushUndo();
                      setState(() {
                        _layers.removeWhere((l) => l.id == sel.id);
                        _selectedId = null;
                      });
                    },
                  ),
                Text('  ${_playhead.toStringAsFixed(1)}s  '),
              ],
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                for (final rig in _characters)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ActionChip(label: Text('+ ${rig.name}'), onPressed: () => _addCharacterToScene(rig)),
                  ),
                ActionChip(label: const Text('+ BG'), onPressed: () => _addAsset(AssetCategory.background, 'BG')),
                ActionChip(label: const Text('+ Prop'), onPressed: () => _addAsset(AssetCategory.prop, 'Prop')),
                ActionChip(label: const Text('+ Animal'), onPressed: () => _addAsset(AssetCategory.animal, 'Animal')),
                ActionChip(label: const Text('+ Bird'), onPressed: () => _addAsset(AssetCategory.bird, 'Bird')),
                ActionChip(label: const Text('+ Vehicle'), onPressed: () => _addAsset(AssetCategory.vehicle, 'Vehicle')),
                ActionChip(label: const Text('+ Audio'), onPressed: () => _addAsset(AssetCategory.audio, 'Audio')),
              ],
            ),
          ),
          if (sel != null)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(
                children: [
                  DropdownButton<ViewAngle>(
                    value: sel.viewAngle,
                    items: ViewAngle.values.map((v) => DropdownMenuItem(value: v, child: Text(v.name))).toList(),
                    onChanged: (v) => setState(() => sel.viewAngle = v ?? ViewAngle.front),
                  ),
                  const SizedBox(width: 8),
                  DropdownButton<String>(
                    value: sel.actionClip,
                    items: const ['idle', 'walk', 'talk', 'wave', 'blink']
                        .map((a) => DropdownMenuItem(value: a, child: Text(a)))
                        .toList(),
                    onChanged: (v) => setState(() => sel.actionClip = v ?? 'idle'),
                  ),
                  FilterChip(
                    label: const Text('Flip'),
                    selected: sel.flipX,
                    onSelected: (v) => setState(() => sel.flipX = v),
                  ),
                  const SizedBox(width: 6),
                  FilterChip(
                    label: const Text('Shadow'),
                    selected: sel.shadowEnabled,
                    onSelected: (v) => setState(() => sel.shadowEnabled = v),
                  ),
                  const SizedBox(width: 6),
                  FilterChip(
                    label: const Text('Rim Light'),
                    selected: sel.rimLightEnabled,
                    onSelected: (v) => setState(() => sel.rimLightEnabled = v),
                  ),
                  SizedBox(
                    width: 110,
                    child: Slider(
                      value: _camZoom.clamp(0.6, 2.5),
                      min: 0.6,
                      max: 2.5,
                      onChanged: (v) => setState(() => _camZoom = v),
                    ),
                  ),
                ],
              ),
            ),
          Expanded(
            child: ReorderableListView.builder(
              itemCount: _layers.length,
              onReorder: (oldIndex, newIndex) {
                if (newIndex > oldIndex) newIndex--;
                _pushUndo();
                setState(() {
                  final item = _layers.removeAt(oldIndex);
                  _layers.insert(newIndex, item);
                });
              },
              itemBuilder: (context, i) {
                final l = _layers[i];
                return ListTile(
                  key: ValueKey(l.id),
                  dense: true,
                  selected: l.id == _selectedId,
                  leading: IconButton(
                    icon: Icon(l.isLocked ? Icons.lock : Icons.lock_open),
                    onPressed: () => setState(() => l.isLocked = !l.isLocked),
                  ),
                  title: Text('${l.name} (${l.startSec.toStringAsFixed(1)}s - ${l.endSec.toStringAsFixed(1)}s)'),
                  subtitle: Text('${l.category.name} • ${l.actionClip}'),
                  trailing: IconButton(
                    icon: Icon(l.isHidden ? Icons.visibility_off : Icons.visibility),
                    onPressed: () => setState(() => l.isHidden = !l.isHidden),
                  ),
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

