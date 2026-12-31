import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../models/toon_models.dart';
import '../services/storage_service.dart';

class RigStudioScreen extends StatefulWidget {
  final CharacterRig character;
  const RigStudioScreen({super.key, required this.character});

  @override
  State<RigStudioScreen> createState() => _RigStudioScreenState();
}

class _RigStudioScreenState extends State<RigStudioScreen>
    with SingleTickerProviderStateMixin {
  ViewAngle _angle = ViewAngle.front;
  String? _selectedPartId;
  RigTestMode _testMode = RigTestMode.none;
  late AnimationController _animCtrl;
  final ImagePicker _picker = ImagePicker();

  @override
  void initState() {
    super.initState();
    _animCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _selectedPartId = widget.character.views[_angle]!.first.id;
  }

  @override
  void dispose() {
    _animCtrl.dispose();
    super.dispose();
  }

  List<BodyPart> get _parts => widget.character.views[_angle]!;

  BodyPart get _selectedPart =>
      _parts.firstWhere((p) => p.id == _selectedPartId, orElse: () => _parts.first);

  Future<void> _pickPartImage() async {
    final file = await _picker.pickImage(source: ImageSource.gallery);
    if (file == null) return;
    setState(() => _selectedPart.imagePath = file.path);
  }

  void _setTestMode(RigTestMode mode) {
    setState(() {
      _testMode = (_testMode == mode) ? RigTestMode.none : mode;
      if (_testMode == RigTestMode.none) {
        _animCtrl.stop();
        _animCtrl.value = 0;
      } else {
        _animCtrl.repeat();
      }
    });
  }

  Offset _testOffset(BodyPart p, double t) {
    final s = math.sin(t * math.pi * 2);
    if (_testMode == RigTestMode.walk) {
      if (p.id == 'leg_l_full') return Offset(s * 12, 0);
      if (p.id == 'leg_r_full') return Offset(-s * 12, 0);
      if (p.id == 'arm_l_upper' || p.id == 'arm_l_lower') return Offset(-s * 8, 0);
      if (p.id == 'arm_r_upper' || p.id == 'arm_r_lower') return Offset(s * 8, 0);
      if (p.id == 'torso' || p.id == 'head') return Offset(0, -s.abs() * 5);
    } else if (_testMode == RigTestMode.talk && p.id == 'mouth') {
      return Offset(0, s.abs() * 4);
    }
    return Offset.zero;
  }

  double _testRotation(BodyPart p, double t) {
    final s = math.sin(t * math.pi * 2);
    if (_testMode == RigTestMode.wave && (p.id == 'arm_r_upper' || p.id == 'arm_r_lower')) {
      return s * 0.35;
    }
    if (_testMode == RigTestMode.walk) {
      if (p.id == 'leg_l_full') return s * 0.25;
      if (p.id == 'leg_r_full') return -s * 0.25;
    }
    return 0;
  }

  double _testScaleY(BodyPart p, double t) {
    if (_testMode == RigTestMode.blink && p.id == 'eyes') {
      return (t > 0.85 && t < 0.95) ? 0.1 : 1.0;
    }
    if (_testMode == RigTestMode.talk && p.id == 'mouth') {
      return 0.6 + (math.sin(t * math.pi * 4).abs() * 0.8);
    }
    return 1.0;
  }

  @override
  Widget build(BuildContext context) {
    final part = _selectedPart;
    return Scaffold(
      appBar: AppBar(
        title: Text('Rig: ${widget.character.name}'),
        actions: [
          IconButton(
            tooltip: 'Delete Character',
            icon: const Icon(Icons.delete_forever, color: Colors.redAccent),
            onPressed: () async {
              await StorageService.deleteCharacter(widget.character.id);
              if (mounted) Navigator.pop(context);
            },
          ),
          IconButton(
            tooltip: 'Save Character',
            icon: const Icon(Icons.save, color: Color(0xFFFFB703)),
            onPressed: () async {
              await StorageService.saveCharacter(widget.character);
              if (!mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Character Save হয়েছে!')),
              );
            },
          ),
        ],
      ),
      body: Column(
        children: [
          // 1) Front / Side / Back View Switcher
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Row(
              children: ViewAngle.values.map((v) {
                final active = _angle == v;
                return Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: ChoiceChip(
                      label: Text(v.name.toUpperCase()),
                      selected: active,
                      selectedColor: const Color(0xFFFFB703),
                      labelStyle: TextStyle(color: active ? Colors.black : Colors.white),
                      onSelected: (_) => setState(() {
                        _angle = v;
                        _selectedPartId = _parts.first.id;
                      }),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),

          // 2) Full-Screen Canvas with Live Test Animation
          Expanded(
            child: AnimatedBuilder(
              animation: _animCtrl,
              builder: (_, __) {
                final t = _animCtrl.value;
                return Container(
                  margin: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1F1F2E),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.white24),
                  ),
                  child: LayoutBuilder(
                    builder: (_, box) {
                      final cx = box.maxWidth / 2;
                      final cy = box.maxHeight / 2;
                      return Stack(
                        clipBehavior: Clip.none,
                        children: _parts.map((p) {
                          final isSel = p.id == _selectedPartId;
                          final animOff = _testOffset(p, t);
                          final animRot = _testRotation(p, t);
                          final animSy = _testScaleY(p, t);

                          return Positioned(
                            left: cx + p.x + animOff.dx - 40,
                            top: cy + p.y + animOff.dy - 40,
                            child: GestureDetector(
                              onTap: () => setState(() => _selectedPartId = p.id),
                              onPanUpdate: (d) {
                                // 🔒 লক থাকলে টাচ করলেও নড়বে না
                                if (p.isLocked) return;
                                setState(() {
                                  p.x += d.delta.dx;
                                  p.y += d.delta.dy;
                                });
                              },
                              child: Transform.rotate(
                                angle: p.rotation + animRot,
                                child: Transform.scale(
                                  scaleX: p.scale,
                                  scaleY: p.scale * animSy,
                                  child: Container(
                                    width: 80,
                                    height: 80,
                                    decoration: BoxDecoration(
                                      border: Border.all(
                                        color: isSel
                                            ? (p.isLocked ? Colors.redAccent : const Color(0xFF00E5FF))
                                            : Colors.transparent,
                                        width: 2,
                                      ),
                                    ),
                                    child: p.imagePath != null
                                        ? Image.file(File(p.imagePath!), fit: BoxFit.contain)
                                        : Center(
                                            child: Container(
                                              padding: const EdgeInsets.all(4),
                                              color: Colors.black54,
                                              child: Text(
                                                p.id.replaceAll('_', '\n'),
                                                textAlign: TextAlign.center,
                                                style: const TextStyle(fontSize: 9),
                                              ),
                                            ),
                                          ),
                                  ),
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      );
                    },
                  ),
                );
              },
            ),
          ),

          // 3) Live Test Animation Bar (সেভ করার আগে চেক করার জন্য)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            child: Row(
              children: [
                const Text('Test: ', style: TextStyle(fontWeight: FontWeight.bold)),
                _testChip('Stop', RigTestMode.none, Icons.stop),
                _testChip('Walk', RigTestMode.walk, Icons.directions_walk),
                _testChip('Talk', RigTestMode.talk, Icons.record_voice_over),
                _testChip('Wave', RigTestMode.wave, Icons.waving_hand),
                _testChip('Blink', RigTestMode.blink, Icons.remove_red_eye),
              ],
            ),
          ),

          // 4) Selected Part Controls (Lock / Unlock / PNG Import / Scale / Rotate)
          Container(
            padding: const EdgeInsets.all(8),
            color: const Color(0xFF161622),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: DropdownButton<String>(
                        isExpanded: true,
                        value: part.id,
                        items: _parts
                            .map((p) => DropdownMenuItem(
                                  value: p.id,
                                  child: Text('${p.isLocked ? "🔒" : "🔓"} ${p.label}'),
                                ))
                            .toList(),
                        onChanged: (v) => setState(() => _selectedPartId = v),
                      ),
                    ),
                    IconButton(
                      icon: Icon(
                        part.isLocked ? Icons.lock : Icons.lock_open,
                        color: part.isLocked ? Colors.redAccent : Colors.greenAccent,
                      ),
                      onPressed: () => setState(() => part.isLocked = !part.isLocked),
                    ),
                    ElevatedButton.icon(
                      onPressed: _pickPartImage,
                      icon: const Icon(Icons.image, size: 16),
                      label: const Text('PNG'),
                    ),
                  ],
                ),
                Row(
                  children: [
                    const Text('Scale', style: TextStyle(fontSize: 11)),
                    Expanded(
                      child: Slider(
                        value: part.scale,
                        min: 0.3,
                        max: 3.0,
                        onChanged: part.isLocked ? null : (v) => setState(() => part.scale = v),
                      ),
                    ),
                    const Text('Rotate', style: TextStyle(fontSize: 11)),
                    Expanded(
                      child: Slider(
                        value: part.rotation,
                        min: -math.pi,
                        max: math.pi,
                        onChanged: part.isLocked ? null : (v) => setState(() => part.rotation = v),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _testChip(String label, RigTestMode mode, IconData icon) {
    final active = _testMode == mode && mode != RigTestMode.none;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: ActionChip(
        avatar: Icon(icon, size: 15, color: active ? Colors.black : Colors.white),
        label: Text(label, style: TextStyle(fontSize: 11, color: active ? Colors.black : Colors.white)),
        backgroundColor: active ? const Color(0xFF00E5FF) : const Color(0xFF28283A),
        onPressed: () => _setTestMode(mode),
      ),
    );
  }
}
