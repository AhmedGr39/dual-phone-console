import 'dart:convert';

import '../config.dart';

/// Button bitmask shared by the gamepad UI and the game.
const int kButtonA = 1 << 0; // shoot / primary
const int kButtonB = 1 << 1; // dash / secondary
const int kButtonX = 1 << 2;
const int kButtonY = 1 << 3;
const int kButtonUp = 1 << 4;
const int kButtonDown = 1 << 5;
const int kButtonLeft = 1 << 6;
const int kButtonRight = 1 << 7;
const int kButtonStart = 1 << 8;
const int kButtonSelect = 1 << 9;

abstract class ProtocolMessage {
  const ProtocolMessage();

  String get type;
  Map<String, dynamic> toJson();

  String encode() => jsonEncode(toJson());
}

class HelloMessage extends ProtocolMessage {
  const HelloMessage({
    required this.role,
    required this.deviceName,
    this.version = kProtocolVersion,
  });

  final String role; // 'display' or 'controller'
  final String deviceName;
  final int version;

  @override
  String get type => 'hello';

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
        'type': type,
        'version': version,
        'role': role,
        'device': deviceName,
      };
}

class HelloAckMessage extends ProtocolMessage {
  const HelloAckMessage({
    required this.role,
    required this.deviceName,
    this.accepted = true,
    this.inputRateHz = kInputRateHz,
    this.version = kProtocolVersion,
  });

  final String role;
  final String deviceName;
  final bool accepted;
  final int inputRateHz;
  final int version;

  @override
  String get type => 'hello_ack';

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
        'type': type,
        'version': version,
        'accepted': accepted,
        'role': role,
        'device': deviceName,
        'inputRateHz': inputRateHz,
      };
}

class InputMessage extends ProtocolMessage {
  const InputMessage({
    required this.seq,
    required this.timestampMs,
    required this.stickX,
    required this.stickY,
    required this.buttons,
    this.tiltX,
    this.tiltY,
  });

  final int seq;
  final int timestampMs;
  final double stickX; // -1..1
  final double stickY; // -1..1
  final int buttons; // bitmask of kButton* constants
  final double? tiltX;
  final double? tiltY;

  static const InputMessage neutral = InputMessage(
    seq: 0,
    timestampMs: 0,
    stickX: 0,
    stickY: 0,
    buttons: 0,
  );

  bool pressed(int mask) => (buttons & mask) != 0;

  @override
  String get type => 'input';

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
        'type': type,
        'seq': seq,
        't': timestampMs,
        'sx': stickX,
        'sy': stickY,
        'b': buttons,
        if (tiltX != null && tiltY != null) 'tx': tiltX, 'ty': tiltY,
      };
}

class PingMessage extends ProtocolMessage {
  const PingMessage(this.timestampMs);

  final int timestampMs;

  @override
  String get type => 'ping';

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
        'type': type,
        't': timestampMs,
      };
}

class PongMessage extends ProtocolMessage {
  const PongMessage(this.timestampMs);

  final int timestampMs;

  @override
  String get type => 'pong';

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
        'type': type,
        't': timestampMs,
      };
}

/// Optional display -> controller feedback (score, haptics, status).
class StateMessage extends ProtocolMessage {
  const StateMessage({
    required this.score,
    required this.lives,
    required this.status,
  });

  final int score;
  final int lives;
  final String status;

  @override
  String get type => 'state';

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
        'type': type,
        'score': score,
        'lives': lives,
        'status': status,
      };
}

/// Display -> controller: which game is active (controls controller UI).
class GameSelectMessage extends ProtocolMessage {
  const GameSelectMessage({required this.gameId});

  final String gameId;

  @override
  String get type => 'game_select';

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
        'type': type,
        'game': gameId,
      };
}

class ErrorMessage extends ProtocolMessage {
  const ErrorMessage({required this.code, required this.message});

  final String code;
  final String message;

  @override
  String get type => 'error';

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
        'type': type,
        'code': code,
        'message': message,
      };
}

double _asDouble(dynamic value) => (value as num).toDouble();

ProtocolMessage decodeMessage(String source) {
  final dynamic raw = jsonDecode(source);
  if (raw is! Map<String, dynamic>) {
    throw const FormatException('Message must be a JSON object');
  }
  final String? type = raw['type'] as String?;
  switch (type) {
    case 'hello':
      return HelloMessage(
        role: raw['role'] as String,
        deviceName: raw['device'] as String? ?? 'Unknown',
        version: (raw['version'] as num?)?.toInt() ?? 1,
      );
    case 'hello_ack':
      return HelloAckMessage(
        role: raw['role'] as String,
        deviceName: raw['device'] as String? ?? 'Unknown',
        accepted: raw['accepted'] as bool? ?? true,
        inputRateHz: (raw['inputRateHz'] as num?)?.toInt() ?? kInputRateHz,
        version: (raw['version'] as num?)?.toInt() ?? 1,
      );
    case 'input':
      final Map<String, dynamic> stick = raw['sx'] is num
          ? <String, dynamic>{'x': raw['sx'], 'y': raw['sy']}
          : (raw['stick'] as Map<String, dynamic>? ?? <String, dynamic>{});
      return InputMessage(
        seq: (raw['seq'] as num?)?.toInt() ?? 0,
        timestampMs: (raw['t'] as num?)?.toInt() ?? 0,
        stickX: _asDouble(stick['x'] ?? 0),
        stickY: _asDouble(stick['y'] ?? 0),
        buttons: (raw['b'] as num?)?.toInt() ?? 0,
        tiltX: raw['tx'] is num ? _asDouble(raw['tx']) : null,
        tiltY: raw['ty'] is num ? _asDouble(raw['ty']) : null,
      );
    case 'ping':
      return PingMessage((raw['t'] as num?)?.toInt() ?? 0);
    case 'pong':
      return PongMessage((raw['t'] as num?)?.toInt() ?? 0);
    case 'state':
      return StateMessage(
        score: (raw['score'] as num?)?.toInt() ?? 0,
        lives: (raw['lives'] as num?)?.toInt() ?? 0,
        status: raw['status'] as String? ?? '',
      );
    case 'game_select':
      return GameSelectMessage(gameId: raw['game'] as String? ?? 'neon_runner');
    case 'error':
      return ErrorMessage(
        code: raw['code'] as String? ?? 'unknown',
        message: raw['message'] as String? ?? '',
      );
    default:
      throw FormatException('Unknown message type: $type');
  }
}
