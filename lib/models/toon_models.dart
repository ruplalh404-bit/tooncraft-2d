import 'dart:convert';
import 'package:flutter/material.dart';

enum ViewAngle { front, side, back }
enum EyeDirection { front, up, down, left, right }
enum EmotionPreset {
  neutral, happy, sad, crying, angry, scared,
  shocked, surprised, sweating, laughing, confused, tense
}
enum RigTestMode { none, walk, talk, wave, blink }
enum LayerType { background, object, character, vehicle, audio }

class BodyPart {
  final String id;
  final String label;
  String? imagePath;
  double x;
  double y;
  double scale;
  double rotation;
  bool isLocked;
  int zIndex;

  BodyPart({
    required this.id,
    required this.label,
    this.imagePath,
    this.x = 0.0,
    this.y = 0.0,
    this.scale = 1.0,
    this.rotation = 0.0,
    this.isLocked = false,
    this.zIndex = 0,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'label': label,
        'imagePath': imagePath,
        'x': x,
        'y': y,
        'scale': scale,
        'rotation': rotation,
        'isLocked': isLocked,
        'zIndex': zIndex,
      };

  factory BodyPart.fromJson(Map<String, dynamic> j) => BodyPart(
        id: j['id'],
        label: j['label'],
        imagePath: j['imagePath'],
        x: (j['x'] ?? 0.0).toDouble(),
        y: (j['y'] ?? 0.0).toDouble(),
        scale: (j['scale'] ?? 1.0).toDouble(),
        rotation: (j['rotation'] ?? 0.0).toDouble(),
        isLocked: j['isLocked'] ?? false,
        zIndex: j['zIndex'] ?? 0,
      );
}

List<BodyPart> createDefaultBodyParts() => [
      BodyPart(id: 'leg_l_full', label: 'বাম পা (Full)', x: -22, y: 80, zIndex: 1),
      BodyPart(id: 'leg_r_full', label: 'ডান পা (Full)', x: 22, y: 80, zIndex: 2),
      BodyPart(id: 'arm_l_upper', label: 'বাম হাত (ওপর)', x: -48, y: -15, zIndex: 3),
      BodyPart(id: 'arm_l_lower', label: 'বাম হাত (নিচ)', x: -58, y: 30, zIndex: 4),
      BodyPart(id: 'torso', label: 'মূল বডি (Torso)', x: 0, y: 0, zIndex: 5),
      BodyPart(id: 'arm_r_upper', label: 'ডান হাত (ওপর)', x: 48, y: -15, zIndex: 6),
      BodyPart(id: 'arm_r_lower', label: 'ডান হাত (নিচ)', x: 58, y: 30, zIndex: 7),
      BodyPart(id: 'head', label: 'মাথা (Head)', x: 0, y: -78, zIndex: 8),
      BodyPart(id: 'eyes', label: 'চোখ (Eyes)', x: 0, y: -82, zIndex: 9),
      BodyPart(id: 'brows', label: 'ভ্রু (Eyebrow)', x: 0, y: -96, zIndex: 10),
      BodyPart(id: 'mouth', label: 'মুখ (Mouth)', x: 0, y: -62, zIndex: 11),
    ];

class CharacterRig {
  final String id;
  String name;
  Map<ViewAngle, List<BodyPart>> views;
  List<String?> mouthVariants; // 7 types
  List<String?> browVariants;  // 7 types

  CharacterRig({
    required this.id,
    required this.name,
    required this.views,
    required this.mouthVariants,
    required this.browVariants,
  });

  factory CharacterRig.createEmpty(String id, String name) => CharacterRig(
        id: id,
        name: name,
        views: {
          ViewAngle.front: createDefaultBodyParts(),
          ViewAngle.side: createDefaultBodyParts(),
          ViewAngle.back: createDefaultBodyParts(),
        },
        mouthVariants: List.filled(7, null),
        browVariants: List.filled(7, null),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'views': views.map(
          (k, v) => MapEntry(k.name, v.map((p) => p.toJson()).toList()),
        ),
        'mouthVariants': mouthVariants,
        'browVariants': browVariants,
      };

  factory CharacterRig.fromJson(Map<String, dynamic> j) {
    final viewsMap = <ViewAngle, List<BodyPart>>{};
    final rawViews = (j['views'] as Map<String, dynamic>? ?? {});
    for (final angle in ViewAngle.values) {
      final list = rawViews[angle.name] as List<dynamic>?;
      viewsMap[angle] = list != null
          ? list.map((e) => BodyPart.fromJson(e)).toList()
          : createDefaultBodyParts();
    }
    return CharacterRig(
      id: j['id'],
      name: j['name'],
      views: viewsMap,
      mouthVariants: List<String?>.from(j['mouthVariants'] ?? List.filled(7, null)),
      browVariants: List<String?>.from(j['browVariants'] ?? List.filled(7, null)),
    );
  }

  String encode() => jsonEncode(toJson());
  static CharacterRig decode(String s) => CharacterRig.fromJson(jsonDecode(s));
}

class SceneLayer {
  final String id;
  String name;
  LayerType type;
  String? characterId;
  String? imagePath;
  double startSec;
  double endSec;
  double x;
  double y;
  double scaleX;
  double scaleY;
  double opacity;
  double blur;
  bool enableShadow;
  double shadowX;
  double shadowY;
  bool enableRim;
  int rimColorValue;
  double rimX;
  double rimY;
  double rimSize;
  ViewAngle viewAngle;
  EyeDirection eyeDir;
  EmotionPreset emotion;
  bool isTalking;
  bool isBlinking;
  int passengerCount;

  SceneLayer({
    required this.id,
    required this.name,
    required this.type,
    this.characterId,
    this.imagePath,
    this.startSec = 0,
    this.endSec = 10,
    this.x = 0,
    this.y = 0,
    this.scaleX = 1,
    this.scaleY = 1,
    this.opacity = 1,
    this.blur = 0,
    this.enableShadow = false,
    this.shadowX = 8,
    this.shadowY = 12,
    this.enableRim = false,
    this.rimColorValue = 0xFFFFD600,
    this.rimX = -3,
    this.rimY = -2,
    this.rimSize = 4,
    this.viewAngle = ViewAngle.front,
    this.eyeDir = EyeDirection.front,
    this.emotion = EmotionPreset.neutral,
    this.isTalking = false,
    this.isBlinking = true,
    this.passengerCount = 1,
  });

  SceneLayer copyWith({String? id, double? startSec, double? endSec}) => SceneLayer(
        id: id ?? this.id,
        name: name,
        type: type,
        characterId: characterId,
        imagePath: imagePath,
        startSec: startSec ?? this.startSec,
        endSec: endSec ?? this.endSec,
        x: x,
        y: y,
        scaleX: scaleX,
        scaleY: scaleY,
        opacity: opacity,
        blur: blur,
        enableShadow: enableShadow,
        shadowX: shadowX,
        shadowY: shadowY,
        enableRim: enableRim,
        rimColorValue: rimColorValue,
        rimX: rimX,
        rimY: rimY,
        rimSize: rimSize,
        viewAngle: viewAngle,
        eyeDir: eyeDir,
        emotion: emotion,
        isTalking: isTalking,
        isBlinking: isBlinking,
        passengerCount: passengerCount,
      );
}
