import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flame/game.dart';
import 'package:flutter/material.dart';

import '../../config.dart';
import '../../protocol/messages.dart';
import '../../transport/link.dart';
import '../../transport/wifi_link.dart';

class GameSnapshot {
  const GameSnapshot({
    required this.score,
    required this.lives,
    required this.status,
    required this.connected,
    this.peerName,
    this.hostIp,
    this.inputSeq = 0,
  });

  final int score;
  final int lives;
  final String status;
  final bool connected;
  final String? peerName;
  final String? hostIp;
  final int inputSeq;
}

class _Bullet {
  _Bullet(this.x, this.y);
  double x;
  double y;
}

class _Rock {
  _Rock(this.x, this.y, this.radius, this.speed, this.sides);
  double x;
  double y;
  final double radius;
  final double speed;
  final int sides;
  double angle = 0;
}

/// A small playable game that proves the two-phone link end-to-end.
/// Left/right (or joystick/tilt) steers, A shoots, B dashes, START restarts.
class NeonRunnerGame extends FlameGame {
  NeonRunnerGame({
    required this.link,
    required this.hud,
    this.hostIp,
  });

  final Link link;
  final ValueNotifier<GameSnapshot> hud;
  final String? hostIp;
  final Random _random = Random();

  StreamSubscription<ProtocolMessage>? _subscription;
  InputMessage _input = InputMessage.neutral;
  DateTime? _inputReceivedAt;

  final List<_Bullet> _bullets = <_Bullet>[];
  final List<_Rock> _rocks = <_Rock>[];
  double _playerX = 0;
  double _playerY = 0;
  double _spawnTimer = 0;
  double _fireCooldown = 0;
  double _invulnerable = 0;
  double _hudTimer = 0;
  int _score = 0;
  int _lives = 3;
  String _status = 'PLAYING';
  bool _initialized = false;

  @override
  void onMount() {
    super.onMount();
    _subscription = link.messages.listen(_onMessage);
    link.connected.addListener(_publishHud);
    _publishHud();
  }

  @override
  void onRemove() {
    link.connected.removeListener(_publishHud);
    _subscription?.cancel();
    _subscription = null;
    super.onRemove();
  }

  void _onMessage(ProtocolMessage message) {
    if (message is InputMessage) {
      _input = message;
      _inputReceivedAt = DateTime.now();
      if (message.pressed(kButtonStart) && _status != 'PLAYING') {
        _reset();
      }
      _publishHud();
    } else if (message is StateMessage) {
      _status = message.status;
    }
  }

  void _reset() {
    _bullets.clear();
    _rocks.clear();
    _score = 0;
    _lives = 3;
    _invulnerable = 1.5;
    _status = 'PLAYING';
  }

  void _publishHud() {
    hud.value = GameSnapshot(
      score: _score,
      lives: _lives,
      status: _status,
      connected: link.connected.value,
      peerName: link is DisplayLink ? (link as DisplayLink).peerName : null,
      hostIp: hostIp,
      inputSeq: _input.seq,
    );
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (size.x <= 0 || size.y <= 0) return;
    if (!_initialized) {
      _playerX = size.x / 2;
      _playerY = size.y - 72;
      _initialized = true;
    }

    final double step = min(dt, 0.05);
    _hudTimer += step;
    if (_hudTimer >= 0.15) {
      _hudTimer = 0;
      _publishHud();
    }

    final InputMessage input = _activeInput();
    final bool playing = _status == 'PLAYING';
    final double speed = input.pressed(kButtonB) ? 620 : 360;

    if (playing) {
      _playerX = (_playerX + input.stickX * speed * step)
          .clamp(24.0, size.x - 24)
          .toDouble();
      _playerY = (_playerY + input.stickY * speed * step)
          .clamp(60.0, size.y - 24)
          .toDouble();
      _invulnerable = max(0.0, _invulnerable - step);
      _score += (step * 5).toInt();

      _fireCooldown -= step;
      if (input.pressed(kButtonA) && _fireCooldown <= 0) {
        _bullets.add(_Bullet(_playerX, _playerY - 22));
        _fireCooldown = 0.14;
      }

      _spawnTimer -= step;
      if (_spawnTimer <= 0) {
        final double radius = 14 + _random.nextDouble() * 18;
        _rocks.add(_Rock(
          _random.nextDouble() * (size.x - 2 * radius) + radius,
          -radius,
          radius,
          150 + _random.nextDouble() * 130 + _score * 0.02,
          _random.nextInt(3) + 5,
        ));
        _spawnTimer = max(0.28, 0.85 - _score * 0.0006);
      }
    }

    // Move bullets.
    for (int i = _bullets.length - 1; i >= 0; i--) {
      _bullets[i].y -= 580 * step;
      if (_bullets[i].y < -10) _bullets.removeAt(i);
    }

    // Move rocks, check collisions.
    for (int i = _rocks.length - 1; i >= 0; i--) {
      final _Rock rock = _rocks[i];
      rock.y += rock.speed * step;
      rock.angle += step * 1.2;
      if (rock.y - rock.radius > size.y) {
        _rocks.removeAt(i);
        continue;
      }
      bool removed = false;
      for (int j = _bullets.length - 1; j >= 0; j--) {
        final _Bullet bullet = _bullets[j];
        if (_distance(bullet.x, bullet.y, rock.x, rock.y) < rock.radius + 5) {
          _bullets.removeAt(j);
          _rocks.removeAt(i);
          _score += 10;
          removed = true;
          break;
        }
      }
      if (removed) continue;
      if (playing &&
          _invulnerable <= 0 &&
          _distance(_playerX, _playerY, rock.x, rock.y) < rock.radius + 15) {
        _rocks.removeAt(i);
        _lives -= 1;
        _invulnerable = 1.5;
        if (_lives <= 0) {
          _lives = 0;
          _status = 'GAME OVER - press START to retry';
        }
        _publishHud();
      }
    }
  }

  InputMessage _activeInput() {
    final DateTime? received = _inputReceivedAt;
    if (received == null ||
        DateTime.now().difference(received) > kInputStaleAfter) {
      return InputMessage.neutral;
    }
    final InputMessage input = _input;
    if (input.stickX.abs() < 0.1 && input.stickY.abs() < 0.1 &&
        input.tiltX != null && input.tiltY != null) {
      return InputMessage(
        seq: input.seq,
        timestampMs: input.timestampMs,
        stickX: (input.tiltX! / 2.5).clamp(-1.0, 1.0).toDouble(),
        stickY: (input.tiltY! / 2.5).clamp(-1.0, 1.0).toDouble(),
        buttons: input.buttons,
      );
    }
    return input;
  }

  double _distance(double x1, double y1, double x2, double y2) =>
      sqrt((x1 - x2) * (x1 - x2) + (y1 - y2) * (y1 - y2));

  @override
  void render(Canvas canvas) {
    super.render(canvas);
    const ui.Color background = ui.Color(0xFF0B1020);
    canvas.drawRect(ui.Rect.fromLTWH(0, 0, size.x, size.y), Paint()..color = background);

    // Subtle grid so movement feels responsive.
    final Paint grid = Paint()
      ..color = const ui.Color(0xFF17223B)
      ..strokeWidth = 1;
    for (double x = 0; x < size.x; x += 48) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.y), grid);
    }
    for (double y = 0; y < size.y; y += 48) {
      canvas.drawLine(Offset(0, y), Offset(size.x, y), grid);
    }

    final Paint bulletPaint = Paint()..color = const ui.Color(0xFF38E8FF);
    for (final _Bullet bullet in _bullets) {
      canvas.drawCircle(Offset(bullet.x, bullet.y), 4, bulletPaint);
    }

    final Paint rockPaint = Paint()
      ..color = const ui.Color(0xFFFF5C8A)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5;
    for (final _Rock rock in _rocks) {
      final Path path = Path();
      for (int i = 0; i < rock.sides; i++) {
        final double a = rock.angle + i * 2 * pi / rock.sides;
        final Offset point = Offset(
          rock.x + cos(a) * rock.radius,
          rock.y + sin(a) * rock.radius,
        );
        if (i == 0) {
          path.moveTo(point.dx, point.dy);
        } else {
          path.lineTo(point.dx, point.dy);
        }
      }
      path.close();
      canvas.drawPath(path, rockPaint);
    }

    if (_invulnerable <= 0 || (_invulnerable * 8).toInt().isEven) {
      final Path ship = Path()
        ..moveTo(_playerX, _playerY - 20)
        ..lineTo(_playerX + 16, _playerY + 14)
        ..lineTo(_playerX, _playerY + 7)
        ..lineTo(_playerX - 16, _playerY + 14)
        ..close();
      canvas.drawPath(
        ship,
        Paint()
          ..color = const ui.Color(0xFF4CFFB0)
          ..style = PaintingStyle.fill,
      );
    }
  }
}
