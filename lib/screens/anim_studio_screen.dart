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

  static const List<String> _actionClips = [
    'idle',
    'walk',
    'run',
    'talk',
    'wave',
    'blink',
    'jump',
    'sit',
    'cry',
    'laugh',
    'shake',
    'nod',
  ];

  static const List<Color> _rimPalette = [
    Color(0xFFFFB74D),
    Color(0xFF4FC3F7),
    Color(0xFFFF5252),
    Color(0xFF69F0AE),
    Color(0xFFE040FB),
    Colors.white,
  ];

  List<CharacterRig> _characters = [];
  List<SceneLayer> _layers = [];
  final List<List<SceneLayer>> _undoStack = [];
  String? _selectedId;

  final Color _bgColor = const Color(0xFF0E3B2E);
  String? _bgImagePath;
  double _playhead = 0;
  double _durationSec = 60;
  bool _isPlaying = false;
  Timer? _timer;

  double _camX = 0;
  double _camY = 0;
  double _camZoom = 1.0;
  double _timelineZoom = 1.0;
  String _exportQuality = '2K';
  int _inspectorTab = 0; // 0: Move/Scale, 1: Face/Eyes, 2: Shadow/Rim, 3: Camera/BG
  int _trackFilter = 0;

  // Per-selected-layer face & FX overrides (keyed by layer.id)
  final Map<String, int> _mouthSlot = {};
  final Map<String, int> _browSlot = {};
  final Map<String, bool> _eyesClosed = {};
  final Map<String, double> _eyeBallX = {};
  final Map<String, double> _eyeBallY = {};
  final Map<String, bool> _eyeRoll = {};
  final Map<String, double> _sweatOpacity = {};
  final Map<String, double> _sweatX = {};
  final Map<String, double> _sweatY = {};
  final Map<String, double> _sweatScale = {};
  final Map<String, double> _tearOpacity = {};
  final Map<String, double> _tearX = {};
  final Map<String, double> _tearY = {};
  final Map<String, double> _tearScale = {};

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
    if (_undoStack.length > 30) _undoStack.removeAt(0);
  }
  final Map<String, Map<int, Map<String, dynamic>>> _exprKeyframes = {};

  void _splitSelectedLayer() {
    final selId = _selectedId;
    if (selId == null) return;
    final idx = _layers.indexWhere((x) => x.id == selId);
    if (idx == -1) return;

    final orig = _layers[idx];
    if (_playhead <= orig.startSec + 0.1 || _playhead >= orig.endSec - 0.1) {
      return;
    }

    _pushUndo();
    final splitAt = double.parse(_playhead.toStringAsFixed(2));
    final oldEnd = orig.endSec;

    setState(() {
      orig.endSec = splitAt;
      final copy = SceneLayer(
        id: '${orig.id}_split_${DateTime.now().millisecondsSinceEpoch}',
        category: orig.category,
        name: '${orig.name} (part)',
        characterId: orig.characterId,
        mediaPath: orig.mediaPath,
        viewAngle: orig.viewAngle,
        emotion: orig.emotion,
        actionClip: orig.actionClip,
        startSec: splitAt,
        endSec: oldEnd,
        x: orig.x,
        y: orig.y,
        scale: orig.scale,
        
        isHidden: orig.isHidden,
        isLocked: orig.isLocked,
      );
      _layers.insert(idx + 1, copy);
      _selectedId = copy.id;
    });
  }

  void _saveExprKeyframeForSelected() {
    final selId = _selectedId;
    if (selId == null) return;
    final idx = _layers.indexWhere((x) => x.id == selId);
    if (idx == -1) return;
    final layer = _layers[idx];

    final keyMs = (_playhead * 1000).round();
    final map = _exprKeyframes.putIfAbsent(selId, () => {});
    map[keyMs] = {
      'emotion': layer.emotion.index,
      'mouth': _mouthSlot[selId] ?? (layer.emotion.index % 7),
      'brow': _browSlot[selId] ?? 0,
      'eyesClosed': _eyesClosed[selId] ?? false,
    };

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Keyframe saved at ${_playhead.toStringAsFixed(1)}s'),
        duration: const Duration(seconds: 1),
      ),
    );
  }

  void _applyKeyframesAtPlayhead(SceneLayer layer) {
    final map = _exprKeyframes[layer.id];
    if (map == null || map.isEmpty) return;

    final nowMs = (_playhead * 1000).round();
    final keys = map.keys.toList()..sort();

    int? activeKey;
    for (final k in keys) {
      if (k <= nowMs) {
        activeKey = k;
      } else {
        break;
      }
    }
    if (activeKey == null) return;

    final data = map[activeKey]!;
    final eIdx = (data['emotion'] as int?) ?? layer.emotion.index;
    if (eIdx >= 0 && eIdx < EmotionPreset.values.length) {
      layer.emotion = EmotionPreset.values[eIdx];
    }
    if (data['mouth'] != null) _mouthSlot[layer.id] = data['mouth'] as int;
    if (data['brow'] != null) _browSlot[layer.id] = data['brow'] as int;
    if (data['eyesClosed'] != null) {
      _eyesClosed[layer.id] = data['eyesClosed'] as bool;
    }
  }

  Widget _buildClipTrimBar(SceneLayer l) {
    final maxDur = (_durationSec > 0 ? _durationSec : 60.0);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      color: Colors.black26,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${l.name}: ${l.startSec.toStringAsFixed(1)}s → ${l.endSec.toStringAsFixed(1)}s',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              TextButton.icon(
                onPressed: _splitSelectedLayer,
                icon: const Icon(Icons.content_cut, size: 16),
                label: const Text('Split'),
              ),
              TextButton.icon(
                onPressed: _saveExprKeyframeForSelected,
                icon: const Icon(Icons.add_reaction_outlined, size: 16),
                label: const Text('+Key'),
              ),
            ],
          ),
          Row(
            children: [
              const Text('Start', style: TextStyle(fontSize: 11)),
              Expanded(
                child: Slider(
                  min: 0,
                  max: (l.endSec - 0.2).clamp(0.2, maxDur),
                  value: l.startSec.clamp(0, (l.endSec - 0.2).clamp(0, maxDur)),
                  onChanged: l.isLocked
                      ? null
                      : (v) => setState(() => l.startSec = v),
                ),
              ),
              const Text('End', style: TextStyle(fontSize: 11)),
              Expanded(
                child: Slider(
                  min: (l.startSec + 0.2).clamp(0.2, maxDur),
                  max: maxDur,
                  value: l.endSec.clamp((l.startSec + 0.2).clamp(0.2, maxDur), maxDur),
                  onChanged: l.isLocked
                      ? null
                      : (v) => setState(() => l.endSec = v),
                ),
              ),
            ],
          ),
        ],
      ),
    );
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
        if (_playhead > _durationSec) _playhead = 0;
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

  Future<void> _pickFaceSlotImage(CharacterRig rig, {required bool isMouth, required int index}) async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (picked == null) return;
    setState(() {
      if (isMouth) {
        while (rig.mouthVariants.length < 7) {
          rig.mouthVariants.add(null);
        }
        rig.mouthVariants[index] = picked.path;
      } else {
        while (rig.browVariants.length < 7) {
          rig.browVariants.add(null);
        }
        rig.browVariants[index] = picked.path;
      }
    });
    await StorageService.saveCharacter(rig);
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
        endSec: math.min(_durationSec, _playhead + 30),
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
      endSec: math.min(_durationSec, _playhead + 15),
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
      endSec: math.min(_durationSec, _playhead + 20),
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
      await Share.shareXFiles([XFile(file.path)], text: 'Tale Time - $_exportQuality Frame (PNG)');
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
    final sorted = [...parts]
  ..sort((a, b) {
    int rank(String id) {
      if (id == 'hair_back') return 0;
      if (id == 'dupatta') return 1;
      if (id == 'torso' || id == 'body') return 3;
      if (id == 'head') return 5;
      if (id == 'eyes') return 6;
      if (id == 'mouth') return 7;
      return 4;
    }
    final byZ = a.zIndex.compareTo(b.zIndex);
    return byZ != 0 ? byZ : rank(a.id).compareTo(rank(b.id));
  });
    

    double bobY = 0;
    double bobX = 0;
    double tilt = 0;
    bool blinkClosed = false;
    bool mouthClosedByTalk = false;

    if (_isPlaying) {
      final t = _playhead * 8;
      switch (layer.actionClip) {
        case 'walk':
          bobY = math.sin(t) * 5;
          tilt = math.cos(t) * 0.025;
          break;
        case 'run':
          bobY = math.sin(t * 1.8) * 8;
          tilt = math.cos(t * 1.8) * 0.05;
          break;
        case 'talk':
          mouthClosedByTalk = math.sin(_playhead * 10) < 0;
          break;
        case 'wave':
          tilt = math.sin(t) * 0.07;
          break;
        case 'blink':
          blinkClosed = math.sin(_playhead * 2.2) > 0.9;
          break;
        case 'jump':
          bobY = -math.sin(t * 0.6).abs() * 20;
          break;
        case 'sit':
          bobY = 12;
          break;
        case 'cry':
          bobY = math.sin(t * 2) * 1.5;
          break;
        case 'laugh':
          bobY = -math.sin(t * 2).abs() * 4;
          break;
        case 'shake':
          bobX = math.sin(t * 3) * 4;
          break;
        case 'nod':
          tilt = math.sin(t * 1.4) * 0.04;
          break;
      }
    }
    double sway = 0;
    if (_isPlaying) {
      if (layer.actionClip == 'run') {
        sway = math.sin(_playhead * 12) * 0.14;
      } else if (layer.actionClip == 'walk') {
        sway = math.sin(_playhead * 8) * 0.08;
      } else {
        sway = math.sin(_playhead * 3) * 0.03;
      }
    }
    _applyKeyframesAtPlayhead(layer);
    
    final isClosedEyes = (_eyesClosed[layer.id] ?? false) || blinkClosed;
    final eyeRollOn = (_eyeRoll[layer.id] ?? false) && _isPlaying;
    final ex = (_eyeBallX[layer.id] ?? 0) + (eyeRollOn ? math.cos(_playhead * 5) * 6 : 0);
    final ey = (_eyeBallY[layer.id] ?? 0) + (eyeRollOn ? math.sin(_playhead * 5) * 6 : 0);

    final mIdx = (_mouthSlot[layer.id] ?? layer.emotion.index % 7).clamp(0, 6);
    final bIdx = (_browSlot[layer.id] ?? 0).clamp(0, 6);

    final customMouth = (rig != null && mIdx < rig.mouthVariants.length) ? rig.mouthVariants[mIdx] : null;
    final customBrow = (rig != null && bIdx < rig.browVariants.length) ? rig.browVariants[bIdx] : null;

    final sweatOp = (_sweatOpacity[layer.id] ?? (layer.emotion == EmotionPreset.sweating ? 0.85 : 0)).clamp(0.0, 1.0);
    final tearOp = (_tearOpacity[layer.id] ?? (layer.emotion == EmotionPreset.crying ? 0.9 : 0)).clamp(0.0, 1.0);

    // Unified rig anchor so head/eyes/mouth stay locked to body
    return Transform.translate(
      offset: Offset(bobX, bobY),
      child: Transform.rotate(
        angle: tilt,
        child: SizedBox(
          width: 240,
          height: 300,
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
                if (p.imagePath != null && File(p.imagePath!).existsSync()) ...[
                  if (p.id == 'eyes')
                    Positioned(
                      left: 120 + p.dx - 40 + ex,
                      top: 140 + p.dy - 40 + ey,
                      child: Opacity(
                        opacity: isClosedEyes ? 0.0 : 1.0,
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
                    )
                  else if (p.id == 'mouth')
                    Positioned(
                      left: 120 + p.dx - 40,
                      top: 140 + p.dy - 40,
                      child: Opacity(
                        opacity: mouthClosedByTalk ? 0.0 : 1.0,
                        child: Transform.rotate(
                          angle: p.rotation,
                          child: Image.file(
                            File(customMouth != null && File(customMouth).existsSync() ? customMouth : p.imagePath!),
                            width: 80 * p.scale,
                            height: 80 * p.scale,
                            fit: BoxFit.contain,
                          ),
                        ),
                      ),
                    )
                  else
                    Positioned(
                      left: 120 + p.dx - 40,
                      top: 140 + p.dy - 40,
                      child: Transform.rotate(
                                                angle: p.rotation + ((p.id == 'hair_back' || p.id == 'dupatta') ? sway : 0),
                        
                        child: Image.file(
                          File(p.imagePath!),
                          width: 80 * p.scale,
                          height: 80 * p.scale,
                          fit: BoxFit.contain,
                        ),
                      ),
                    ),
                ],
              if (isClosedEyes)
                const Positioned(
                  left: 88,
                  top: 78,
                  child: Row(
                    children: [
                      SizedBox(width: 24, height: 3, child: ColoredBox(color: Colors.black87)),
                      SizedBox(width: 16),
                      SizedBox(width: 24, height: 3, child: ColoredBox(color: Colors.black87)),
                    ],
                  ),
                ),
              if (customBrow != null && File(customBrow).existsSync())
                Positioned(
                  left: 80,
                  top: 56,
                  child: Image.file(File(customBrow), width: 80, height: 28, fit: BoxFit.contain),
                ),
              if (sweatOp > 0.02)
                Positioned(
                  left: 148 + (_sweatX[layer.id] ?? 0),
                  top: 58 + (_sweatY[layer.id] ?? 0),
                  child: Opacity(
                    opacity: sweatOp,
                    child: Transform.scale(
                      scale: (_sweatScale[layer.id] ?? 1.0).clamp(0.4, 2.5),
                      child: const Icon(Icons.water_drop, color: Colors.lightBlueAccent, size: 22),
                    ),
                  ),
                ),
              if (tearOp > 0.02)
                Positioned(
                  left: 92 + (_tearX[layer.id] ?? 0),
                  top: 94 + (_tearY[layer.id] ?? 0),
                  child: Opacity(
                    opacity: tearOp,
                    child: Transform.scale(
                      scale: (_tearScale[layer.id] ?? 1.0).clamp(0.4, 2.5),
                      child: const Row(
                        children: [
                          Icon(Icons.water_drop, color: Colors.cyanAccent, size: 16),
                          SizedBox(width: 30),
                          Icon(Icons.water_drop, color: Colors.cyanAccent, size: 16),
                        ],
                      ),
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

    Widget content;
    if (layer.category == AssetCategory.character) {
      content = _buildCharacterWidget(layer);
    } else if (layer.mediaPath != null && File(layer.mediaPath!).existsSync()) {
      content = Image.file(
        File(layer.mediaPath!),
        width: layer.category == AssetCategory.vehicle ? 220 : 130,
        fit: BoxFit.contain,
      );
    } else {
      content = Text(layer.name);
    }

    if (layer.flipX) {
      content = Transform(
        alignment: Alignment.center,
        transform: Matrix4.rotationY(math.pi),
        child: content,
      );
    }

    if (layer.shadowEnabled) {
      content = Stack(
        clipBehavior: Clip.none,
        children: [
          Transform.translate(
            offset: Offset(layer.shadowOffsetX, layer.shadowOffsetY),
            child: ColorFiltered(
              colorFilter: ColorFilter.mode(
                Colors.black.withOpacity(layer.shadowOpacity.clamp(0.0, 1.0)),
                BlendMode.srcATop,
              ),
              child: content,
            ),
          ),
          content,
        ],
      );
    }

    if (layer.rimLightEnabled) {
      content = Container(
        decoration: BoxDecoration(
          boxShadow: [
            BoxShadow(
              color: Color(layer.rimColorValue).withOpacity(layer.rimIntensity.clamp(0.0, 1.0)),
              blurRadius: 18,
              spreadRadius: 2,
            ),
          ],
        ),
        child: content,
      );
    }

    return Positioned(
      left: 120 + layer.x,
      top: 10 + layer.y,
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
            scale: layer.scale.clamp(0.25, 3.0),
            child: Container(
              decoration: BoxDecoration(
                border: _selectedId == layer.id ? Border.all(color: Colors.amber, width: 1.5) : null,
              ),
              child: content,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildInspector(SceneLayer? sel) {
    CharacterRig? rig;
    if (sel != null && sel.category == AssetCategory.character) {
      for (final c in _characters) {
        if (c.id == sel.characterId) {
          rig = c;
          break;
        }
      }
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            children: [
              ChoiceChip(label: const Text('Move/Scale'), selected: _inspectorTab == 0, onSelected: (_) => setState(() => _inspectorTab = 0)),
              const SizedBox(width: 6),
              ChoiceChip(label: const Text('Face/Eyes/FX'), selected: _inspectorTab == 1, onSelected: (_) => setState(() => _inspectorTab = 1)),
              const SizedBox(width: 6),
              ChoiceChip(label: const Text('Shadow/Rim'), selected: _inspectorTab == 2, onSelected: (_) => setState(() => _inspectorTab = 2)),
              const SizedBox(width: 6),
              ChoiceChip(label: const Text('Camera/BG'), selected: _inspectorTab == 3, onSelected: (_) => setState(() => _inspectorTab = 3)),
            ],
          ),
        ),
        if (_inspectorTab == 0 && sel != null)

                  SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                Text('X:${sel.x.toInt()}'),
                SizedBox(
                  width: 85,
                  child: Slider(
                    min: -260,
                    max: 260,
                    value: sel.x.clamp(-260, 260),
                    onChanged: (v) => setState(() => sel.x = v),
                  ),
                ),
                Text('Y:${sel.y.toInt()}'),
                SizedBox(
                  width: 85,
                  child: Slider(
                    min: -160,
                    max: 180,
                    value: sel.y.clamp(-160, 180),
                    onChanged: (v) => setState(() => sel.y = v),
                  ),
                ),
                Text('Size:${sel.scale.toStringAsFixed(1)}'),
                SizedBox(
                  width: 85,
                  child: Slider(
                    min: 0.3,
                    max: 2.5,
                    value: sel.scale.clamp(0.3, 2.5),
                    onChanged: (v) => setState(() => sel.scale = v),
                  ),
                ),
                FilterChip(
                  label: const Text('Flip'),
                  selected: sel.flipX,
                  onSelected: (v) => setState(() => sel.flipX = v),
                ),
                const SizedBox(width: 6),
                Text('Op:${(sel.opacity * 100).toInt()}%'),
                SizedBox(
                  width: 80,
                  child: Slider(
                    min: 0.1,
                    max: 1.0,
                    value: sel.opacity.clamp(0.1, 1.0),
                    onChanged: (v) => setState(() => sel.opacity = v),
                  ),
                ),
              ],
            ),
          ),
        if (_inspectorTab == 1 && sel != null)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                DropdownButton<int>(
                  value: _mouthSlot[sel.id] ?? 0,
                  items: List.generate(
                    7,
                    (i) => DropdownMenuItem(value: i, child: Text('Mouth ${i + 1}')),
                  ),
                  onChanged: (v) => setState(() => _mouthSlot[sel.id] = v ?? 0),
                ),
                if (rig != null)
                  IconButton(
                    icon: const Icon(Icons.add_photo_alternate),
                    tooltip: 'Set Mouth PNG',
                    onPressed: () => _pickFaceSlotImage(
                      rig!,
                      isMouth: true,
                      index: _mouthSlot[sel.id] ?? 0,
                    ),
                  ),
                DropdownButton<int>(
                  value: _browSlot[sel.id] ?? 0,
                  items: List.generate(
                    7,
                    (i) => DropdownMenuItem(value: i, child: Text('Brow ${i + 1}')),
                  ),
                  onChanged: (v) => setState(() => _browSlot[sel.id] = v ?? 0),
                ),
                if (rig != null)
                  IconButton(
                    icon: const Icon(Icons.face),
                    tooltip: 'Set Eyebrow PNG',
                    onPressed: () => _pickFaceSlotImage(
                      rig!,
                      isMouth: false,
                      index: _browSlot[sel.id] ?? 0,
                    ),
                  ),
                FilterChip(
                  label: const Text('Eyes Closed'),
                  selected: _eyesClosed[sel.id] ?? false,
                  onSelected: (v) => setState(() => _eyesClosed[sel.id] = v),
                ),
                const SizedBox(width: 4),
                FilterChip(
                  label: const Text('Eye Roll'),
                  selected: _eyeRoll[sel.id] ?? false,
                  onSelected: (v) => setState(() => _eyeRoll[sel.id] = v),
                ),
                const Text(' EyeX:'),
                SizedBox(
                  width: 70,
                  child: Slider(
                    min: -18,
                    max: 18,
                    value: (_eyeBallX[sel.id] ?? 0).clamp(-18, 18),
                    onChanged: (v) => setState(() => _eyeBallX[sel.id] = v),
                  ),
                ),
                const Text('EyeY:'),
                SizedBox(
                  width: 70,
                  child: Slider(
                    min: -14,
                    max: 14,
                    value: (_eyeBallY[sel.id] ?? 0).clamp(-14, 14),
                    onChanged: (v) => setState(() => _eyeBallY[sel.id] = v),
                  ),
                ),
                const Text(' Sweat:'),
                SizedBox(
                  width: 70,
                  child: Slider(
                    min: 0,
                    max: 1,
                    value: (_sweatOpacity[sel.id] ?? 0).clamp(0, 1),
                    onChanged: (v) => setState(() => _sweatOpacity[sel.id] = v),
                  ),
                ),
                const Text(' Tear:'),
                SizedBox(
                  width: 70,
                  child: Slider(
                    min: 0,
                    max: 1,
                    value: (_tearOpacity[sel.id] ?? 0).clamp(0, 1),
                    onChanged: (v) => setState(() => _tearOpacity[sel.id] = v),
                  ),
                ),
              ],
            ),
          ),
        if (_inspectorTab == 2 && sel != null)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                FilterChip(
                  label: const Text('Shadow'),
                  selected: sel.shadowEnabled,
                  onSelected: (v) => setState(() => sel.shadowEnabled = v),
                ),
                SizedBox(
                  width: 75,
                  child: Slider(
                    min: -60,
                    max: 60,
                    value: sel.shadowOffsetX.clamp(-60, 60),
                    onChanged: (v) => setState(() => sel.shadowOffsetX = v),
                  ),
                ),
                SizedBox(
                  width: 75,
                  child: Slider(
                    min: -40,
                    max: 80,
                    value: sel.shadowOffsetY.clamp(-40, 80),
                    onChanged: (v) => setState(() => sel.shadowOffsetY = v),
                  ),
                ),
                SizedBox(
                  width: 75,
                  child: Slider(
                    min: 0,
                    max: 1,
                    value: sel.shadowOpacity.clamp(0, 1),
                    onChanged: (v) => setState(() => sel.shadowOpacity = v),
                  ),
                ),
                FilterChip(
                  label: const Text('Rim'),
                  selected: sel.rimLightEnabled,
                  onSelected: (v) => setState(() => sel.rimLightEnabled = v),
                ),
                SizedBox(
                  width: 75,
                  child: Slider(
                    min: 0,
                    max: 1,
                    value: sel.rimIntensity.clamp(0, 1),
                    onChanged: (v) => setState(() => sel.rimIntensity = v),
                  ),
                ),
                for (final c in _rimPalette)
                  GestureDetector(
                    onTap: () => setState(() => sel.rimColorValue = c.value),
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: c,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: sel.rimColorValue == c.value
                              ? Colors.amber
                              : Colors.white54,
                          width: 2,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        if (_inspectorTab == 3)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                const Text('Cam Z:'),
                SizedBox(
                  width: 85,
                  child: Slider(
                    min: 0.6,
                    max: 2.5,
                    value: _camZoom.clamp(0.6, 2.5),
                    onChanged: (v) => setState(() => _camZoom = v),
                  ),
                ),
                const Text('X:'),
                SizedBox(
                  width: 75,
                  child: Slider(
                    min: -180,
                    max: 180,
                    value: _camX.clamp(-180, 180),
                    onChanged: (v) => setState(() => _camX = v),
                  ),
                ),
                const Text('Y:'),
                SizedBox(
                  width: 75,
                  child: Slider(
                    min: -120,
                    max: 120,
                    value: _camY.clamp(-120, 120),
                    onChanged: (v) => setState(() => _camY = v),
                  ),
                ),
                DropdownButton<double>(
                  value: _durationSec,
                  items: const [
                    DropdownMenuItem(value: 60, child: Text('1m')),
                    DropdownMenuItem(value: 300, child: Text('5m')),
                    DropdownMenuItem(value: 1200, child: Text('20m')),
                  ],
                  onChanged: (v) => setState(() => _durationSec = v ?? 60),
                ),
                IconButton(
                  icon: const Icon(Icons.refresh),
                  onPressed: () => setState(() {
                    _camX = 0;
                    _camY = 0;
                    _camZoom = 1.0;
                  }),
                ),
              ],
            ),
          ),
      ],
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
    final filteredLayers = _layers.where((l) {
      if (_trackFilter == 1) return l.category == AssetCategory.character;
      if (_trackFilter == 2) {
        return l.category != AssetCategory.character &&
            l.category != AssetCategory.audio;
      }
      if (_trackFilter == 3) return l.category == AssetCategory.audio;
      return true;
    }).toList();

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
          IconButton(
            icon: const Icon(Icons.download),
            onPressed: _exportFrameAndShare,
          ),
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
          Row(
            children: [
              IconButton(
                icon: const Icon(Icons.skip_previous),
                onPressed: () => setState(() => _playhead = 0),
              ),
              IconButton(
                icon: Icon(_isPlaying ? Icons.pause : Icons.play_arrow),
                onPressed: _togglePlay,
              ),
              IconButton(icon: const Icon(Icons.undo), onPressed: _undo),
              IconButton(
                icon: const Icon(Icons.content_cut),
                onPressed: _cutSelected,
              ),
              Expanded(
                child: Slider(
                  min: 0,
                  max: _durationSec,
                  value: _playhead.clamp(0, _durationSec),
                  onChanged: (v) => setState(() => _playhead = v),
                ),
              ),
              Text('${_playhead.toStringAsFixed(1)}s  '),
            ],
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                for (final rig in _characters)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ActionChip(
                      label: Text('+ ${rig.name}'),
                      onPressed: () => _addCharacterToScene(rig),
                    ),
                  ),
                ActionChip(
                  label: const Text('+ BG'),
                  onPressed: () => _addAsset(AssetCategory.background, 'BG'),
                ),
                ActionChip(
                  label: const Text('+ Prop'),
                  onPressed: () => _addAsset(AssetCategory.prop, 'Prop'),
                ),
                ActionChip(
                  label: const Text('+ Animal'),
                  onPressed: () => _addAsset(AssetCategory.animal, 'Animal'),
                ),
                ActionChip(
                  label: const Text('+ Bird'),
                  onPressed: () => _addAsset(AssetCategory.bird, 'Bird'),
                ),
                ActionChip(
                  label: const Text('+ Vehicle'),
                  onPressed: () => _addAsset(AssetCategory.vehicle, 'Vehicle'),
                ),
                ActionChip(
                  label: const Text('+ Audio'),
                  onPressed: () => _addAsset(AssetCategory.audio, 'Audio'),
                ),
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
                    items: ViewAngle.values
                        .map((v) => DropdownMenuItem(value: v, child: Text(v.name)))
                        .toList(),
                    onChanged: (v) =>
                        setState(() => sel.viewAngle = v ?? ViewAngle.front),
                  ),
                  const SizedBox(width: 6),
                  DropdownButton<EmotionPreset>(
                    value: sel.emotion,
                    items: EmotionPreset.values
                        .map((e) => DropdownMenuItem(value: e, child: Text(e.name)))
                        .toList(),
                    onChanged: (v) =>
                        setState(() => sel.emotion = v ?? EmotionPreset.neutral),
                  ),
                  const SizedBox(width: 6),
                  DropdownButton<String>(
                    value: sel.actionClip,
                    items: _actionClips
                        .map((a) => DropdownMenuItem(value: a, child: Text(a)))
                        .toList(),
                    onChanged: (v) =>
                        setState(() => sel.actionClip = v ?? 'idle'),
                  ),
                ],
              ),
            ),
          _buildInspector(sel),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Row(
              children: [
                ChoiceChip(
                  label: const Text('All Tracks'),
                  selected: _trackFilter == 0,
                  onSelected: (_) => setState(() => _trackFilter = 0),
                ),
                const SizedBox(width: 6),
                ChoiceChip(
                  label: const Text('Characters'),
                  selected: _trackFilter == 1,
                  onSelected: (_) => setState(() => _trackFilter = 1),
                ),
                const SizedBox(width: 6),
                ChoiceChip(
                  label: const Text('BG / Objects'),
                  selected: _trackFilter == 2,
                  onSelected: (_) => setState(() => _trackFilter = 2),
                ),
                const SizedBox(width: 6),
                ChoiceChip(
                  label: const Text('Audio'),
                  selected: _trackFilter == 3,
                  onSelected: (_) => setState(() => _trackFilter = 3),
                ),
                const SizedBox(width: 10),
                const Text('TL:'),
                SizedBox(
                  width: 75,
                  child: Slider(
                    min: 0.7,
                    max: 2.0,
                    value: _timelineZoom,
                    onChanged: (v) => setState(() => _timelineZoom = v),
                  ),
                ),
              ],
            ),
          ),
                  if (_selected != null) _buildClipTrimBar(_selected!),
          
          Expanded(
            child: ReorderableListView.builder(
              itemCount: filteredLayers.length,
              onReorder: (oldIndex, newIndex) {
                if (newIndex > oldIndex) newIndex--;
                final item = filteredLayers[oldIndex];
                final realOld = _layers.indexWhere((l) => l.id == item.id);
                final target = newIndex < filteredLayers.length
                    ? filteredLayers[newIndex]
                    : null;
                final realNew = target != null
                    ? _layers.indexWhere((l) => l.id == target.id)
                    : _layers.length;
                _pushUndo();
                setState(() {
                  final moved = _layers.removeAt(realOld);
                  _layers.insert(realNew.clamp(0, _layers.length), moved);
                });
              },
              itemBuilder: (context, i) {
                final l = filteredLayers[i];
                return ListTile(
                  key: ValueKey(l.id),
                  dense: true,
                  selected: l.id == _selectedId,
                  leading: IconButton(
                    icon: Icon(l.isLocked ? Icons.lock : Icons.lock_open),
                    onPressed: () => setState(() => l.isLocked = !l.isLocked),
                  ),
                  title: Text(
                    '${l.name} (${l.startSec.toStringAsFixed(1)}s - ${l.endSec.toStringAsFixed(1)}s)',
                  ),
                  subtitle: Text(
                    '${l.category.name} • ${l.actionClip} • ${l.emotion.name}',
                  ),
                  trailing: Row(
                                      mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: Icon(
                          l.isHidden ? Icons.visibility_off : Icons.visibility,
                        ),
                        onPressed: () => setState(() => l.isHidden = !l.isHidden),
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () {
                          _pushUndo();
                          setState(() {
                            _layers.removeWhere((x) => x.id == l.id);
                            if (_selectedId == l.id) _selectedId = null;
                          });
                        },
                      ),
                    ],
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
