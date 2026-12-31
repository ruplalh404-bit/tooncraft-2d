import 'dart:convert';

enum ViewAngle { front, side, back }

enum RigTestMode { none, walk, talk, wave, blink }

enum AssetCategory {
  character,
  background,
  prop,
  animal,
  bird,
  vehicle,
  audio,
}

enum EmotionPreset {
  neutral,
  happy,
  sad,
  crying,
  angry,
  scared,
  shocked,
  surprised,
  sweating,
  laughing,
  confused,
  tense,
}

class BodyPart {
  final String id;
  final String name;
  String? imagePath;
  double dx;
  double dy;
  double scale;
  double rotation;
  int zIndex;
  bool isLocked;

  BodyPart({
    required this.id,
    required this.name,
    this.imagePath,
    this.dx = 0,
    this.dy = 0,
    this.scale = 1,
    this.rotation = 0,
    this.zIndex = 0,
    this.isLocked = false,
  });

  String get label => name;
  double get x => dx;
  set x(double value) => dx = value;
  double get y => dy;
  set y(double value) => dy = value;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'imagePath': imagePath,
        'dx': dx,
        'dy': dy,
        'scale': scale,
        'rotation': rotation,
        'zIndex': zIndex,
        'isLocked': isLocked,
      };

  factory BodyPart.fromJson(Map<String, dynamic> j) => BodyPart(
        id: j['id'],
        name: j['name'] ?? j['label'] ?? 'part',
        imagePath: j['imagePath'],
        dx: (j['dx'] ?? j['x'] ?? 0).toDouble(),
        dy: (j['dy'] ?? j['y'] ?? 0).toDouble(),
        scale: (j['scale'] ?? 1).toDouble(),
        rotation: (j['rotation'] ?? 0).toDouble(),
        zIndex: j['zIndex'] ?? 0,
        isLocked: j['isLocked'] ?? false,
      );
}

class CharacterRig {
  final String id;
  String name;
  Map<ViewAngle, List<BodyPart>> partsByAngle;
  List<String?> mouthVariants;
  List<String?> browVariants;

  CharacterRig({
    required this.id,
    required this.name,
    required this.partsByAngle,
    List<String?>? mouthVariants,
    List<String?>? browVariants,
  })  : mouthVariants = mouthVariants ?? List.filled(7, null),
        browVariants = browVariants ?? List.filled(7, null);

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'partsByAngle': {
          for (final e in partsByAngle.entries)
            e.key.name: e.value.map((p) => p.toJson()).toList(),
        },
        'mouthVariants': mouthVariants,
        'browVariants': browVariants,
      };

  factory CharacterRig.fromJson(Map<String, dynamic> j) {
    final raw = (j['partsByAngle'] as Map<String, dynamic>? ?? {});
    final map = <ViewAngle, List<BodyPart>>{};
    for (final angle in ViewAngle.values) {
      final list = (raw[angle.name] as List<dynamic>? ?? [])
          .map((e) => BodyPart.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      map[angle] = list;
    }
    return CharacterRig(
      id: j['id'],
      name: j['name'],
      partsByAngle: map,
      mouthVariants: List<String?>.from(j['mouthVariants'] ?? List.filled(7, null)),
      browVariants: List<String?>.from(j['browVariants'] ?? List.filled(7, null)),
    );
  }

  String encode() => jsonEncode(toJson());
  static CharacterRig decode(String s) => CharacterRig.fromJson(jsonDecode(s));
}

class SceneLayer {
  final String id;
  final AssetCategory category;
  final String name;
  final String? characterId;
  final String? mediaPath;
  ViewAngle viewAngle;
  EmotionPreset emotion;
  String actionClip;
  double startSec;
  double endSec;
  double x;
  double y;
  double scale;
  bool flipX;
  double opacity;
  double blur;
  bool shadowEnabled;
  double shadowOffsetX;
  double shadowOffsetY;
  double shadowOpacity;
  bool rimLightEnabled;
  int rimColorValue;
  double rimIntensity;
  bool isLocked;
  bool isHidden;

  SceneLayer({
    required this.id,
    required this.category,
    required this.name,
    this.characterId,
    this.mediaPath,
    this.viewAngle = ViewAngle.front,
    this.emotion = EmotionPreset.neutral,
    this.actionClip = 'idle',
    this.startSec = 0,
    this.endSec = 10,
    this.x = 0,
    this.y = 0,
    this.scale = 1,
    this.flipX = false,
    this.opacity = 1,
    this.blur = 0,
    this.shadowEnabled = true,
    this.shadowOffsetX = 0,
    this.shadowOffsetY = 24,
    this.shadowOpacity = 0.45,
    this.rimLightEnabled = false,
    this.rimColorValue = 0xFFFFB74D,
    this.rimIntensity = 0.7,
    this.isLocked = false,
    this.isHidden = false,
  });

  SceneLayer copyWith({
    double? startSec,
    double? endSec,
    ViewAngle? viewAngle,
    EmotionPreset? emotion,
    String? actionClip,
    double? x,
    double? y,
    double? scale,
    bool? flipX,
    double? opacity,
    double? blur,
    bool? shadowEnabled,
    double? shadowOffsetX,
    double? shadowOffsetY,
    double? shadowOpacity,
    bool? rimLightEnabled,
    int? rimColorValue,
    double? rimIntensity,
    bool? isLocked,
    bool? isHidden,
  }) =>
      SceneLayer(
        id: id,
        category: category,
        name: name,
        characterId: characterId,
        mediaPath: mediaPath,
        viewAngle: viewAngle ?? this.viewAngle,
        emotion: emotion ?? this.emotion,
        actionClip: actionClip ?? this.actionClip,
        startSec: startSec ?? this.startSec,
        endSec: endSec ?? this.endSec,
        x: x ?? this.x,
        y: y ?? this.y,
        scale: scale ?? this.scale,
        flipX: flipX ?? this.flipX,
        opacity: opacity ?? this.opacity,
        blur: blur ?? this.blur,
        shadowEnabled: shadowEnabled ?? this.shadowEnabled,
        shadowOffsetX: shadowOffsetX ?? this.shadowOffsetX,
        shadowOffsetY: shadowOffsetY ?? this.shadowOffsetY,
        shadowOpacity: shadowOpacity ?? this.shadowOpacity,
        rimLightEnabled: rimLightEnabled ?? this.rimLightEnabled,
        rimColorValue: rimColorValue ?? this.rimColorValue,
        rimIntensity: rimIntensity ?? this.rimIntensity,
        isLocked: isLocked ?? this.isLocked,
        isHidden: isHidden ?? this.isHidden,
      );
}
