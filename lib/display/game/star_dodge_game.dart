import 'dart:async';
import 'dart:math';

import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'dart:ui' as ui;

import '../../config.dart';
import '../../protocol/messages.dart';
import '../../transport/link.dart';
import '../../transport/wifi_link.dart';
import 'game_common.dart';

class _Meteor {
  _Meteor(this.x, this.y, this.r, this.speed);
  double x;
  double y;
  final double r;
  final double speed;
}

class _Star {
  _Star(this.x, this.y);
  double x;
  double y;
}

class StarDodgeGame extends FlameGame {
  StarDodgeGame({required this.link, required this.hud, this.hostIp});

  final Link link;
  final HudNotifier hud;
  final String? hostIp;
  final Random _rng = Random();

  StreamSubscription<ProtocolMessage>? _sub;
  InputMessage _input = InputMessage.neutral;
  DateTime? _inputAt;

  final List<_Meteor> _meteors = <_Meteor>[];
  final List<_Star> _stars = <_Star>[];
  double _px = 0;
  double _py = 0;
  bool _init = false;
  double _spawn = 0;
  double _starSpawn = 0;
  double _invuln = 0;
  double _hudT = 0;
  int _score = 0;
  int _lives = 3;
  String _status = 'PLAYING';

  @override
  void onMount() {
    super.onMount();
    _sub = link.messages.listen(_onMsg);
    link.connected.addListener(_publish);
    _publish();
  }

  @override
  void onRemove() {
    link.connected.removeListener(_publish);
    _sub?.cancel();
    super.onRemove();
  }

  void _onMsg(ProtocolMessage m) {
    if (m is InputMessage) {
      _input = m;
      _inputAt = DateTime.now();
      if (m.pressed(kButtonStart) && _status != 'PLAYING') _reset();
      _publish();
    }
  }

  void _reset() {
    _meteors.clear();
    _stars.clear();
    _score = 0;
    _lives = 3;
    _invuln = 1.5;
    _status = 'PLAYING';
    _publish();
  }

  void restart() => _reset();

  void _publish() {
    hud.value = GameHudSnapshot(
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
    if (!_init) {
      _px = size.x / 2;
      _py = size.y * 0.75;
      _init = true;
    }
    final double s = min(dt, 0.05);
    _hudT += s;
    if (_hudT >= 0.15) {
      _hudT = 0;
      _publish();
    }

    final InputMessage inpt = _active();
    final bool playing = _status == 'PLAYING';
    final double speed = inpt.pressed(kButtonA) ? 560 : 340;
    if (playing) {
      _px = (_px + inpt.stickX * speed * s).clamp(24.0, size.x - 24).toDouble();
      _py = (_py + inpt.stickY * speed * s).clamp(40.0, size.y - 24).toDouble();
      _invuln = max(0.0, _invuln - s);
      _score += (s * 8).floor();

      _spawn -= s;
      if (_spawn <= 0) {
        final double r = 12 + _rng.nextDouble() * 20;
        _meteors.add(_Meteor(_rng.nextDouble() * (size.x - 2 * r) + r, -r, r,
            180 + _rng.nextDouble() * 160 + _score * 0.03));
        _spawn = max(0.18, 0.7 - _score * 0.0005);
      }
      _starSpawn -= s;
      if (_starSpawn <= 0) {
        _stars.add(_Star(20 + _rng.nextDouble() * (size.x - 40), -10));
        _starSpawn = 0.9 + _rng.nextDouble() * 0.8;
      }
    }

    for (int i = _meteors.length - 1; i >= 0; i--) {
      _meteors[i].y += _meteors[i].speed * s;
      if (_meteors[i].y - _meteors[i].r > size.y) {
        _meteors.removeAt(i);
        continue;
      }
      if (playing && _invuln <= 0 && _dist(_px, _py, _meteors[i].x, _meteors[i].y) < _meteors[i].r + 16) {
        _meteors.removeAt(i);
        _lives -= 1;
        _invuln = 1.2;
        if (_lives <= 0) {
          _lives = 0;
          _status = 'GAME OVER - press START to retry';
        }
        _publish();
      }
    }
    for (int i = _stars.length - 1; i >= 0; i--) {
      _stars[i].y += 160 * s;
      if (_stars[i].y > size.y + 20) {
        _stars.removeAt(i);
        continue;
      }
      if (playing && _dist(_px, _py, _stars[i].x, _stars[i].y) < 26) {
        _stars.removeAt(i);
        _score += 25;
        _publish();
      }
    }
  }

  InputMessage _active() {
    final DateTime? at = _inputAt;
    if (at == null || DateTime.now().difference(at) > kInputStaleAfter) {
      return InputMessage.neutral;
    }
    final InputMessage m = _input;
    if (m.stickX.abs() < 0.1 && m.stickY.abs() < 0.1 && m.tiltX != null && m.tiltY != null) {
      return InputMessage(seq: m.seq, timestampMs: m.timestampMs,
          stickX: (m.tiltX! / 2.5).clamp(-1.0, 1.0).toDouble(),
          stickY: (m.tiltY! / 2.5).clamp(-1.0, 1.0).toDouble(),
          buttons: m.buttons);
    }
    return m;
  }

  double _dist(double x1, double y1, double x2, double y2) {
    final double dx = x1 - x2;
    final double dy = y1 - y2;
    return sqrt(dx * dx + dy * dy);
  }

  @override
  void render(Canvas canvas) {
    super.render(canvas);
    canvas.drawRect(ui.Rect.fromLTWH(0, 0, size.x, size.y), Paint()..color = const ui.Color(0xFF061225));
    final Paint grid = Paint()..color = const ui.Color(0xFF10223F)..strokeWidth = 1;
    for (double x = 0; x < size.x; x += 48) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.y), grid);
    }
    for (double y = 0; y < size.y; y += 48) {
      canvas.drawLine(Offset(0, y), Offset(size.x, y), grid);
    }

    // stars (collectibles)
    final Paint starPaint = Paint()..color = const ui.Color(0xFFFFF176);
    for (final _Star st in _stars) {
      _drawStar(canvas, Offset(st.x, st.y), 9, 4, starPaint);
    }

    // meteors
    for (final _Meteor m in _meteors) {
      final Paint p = Paint()..color = const ui.Color(0xFFFF6B6B)..style = PaintingStyle.fill;
      canvas.drawCircle(Offset(m.x, m.y), m.r, p);
      canvas.drawCircle(Offset(m.x, m.y), m.r, Paint()
        ..color = const ui.Color(0xFFFFB3B3)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2);
    }

    // player
    final bool blink = _invuln > 0 && ((_invuln * 10).floor() % 2 == 0);
    if (!blink) {
      final Path ship = Path()
        ..moveTo(_px, _py - 20)
        ..lineTo(_px + 16, _py + 16)
        ..lineTo(_px, _py + 8)
        ..lineTo(_px - 16, _py + 16)
        ..close();
      canvas.drawPath(ship, Paint()..color = const ui.Color(0xFF38E8FF));
      canvas.drawPath(ship, Paint()
        ..color = const ui.Color(0xFFB8F7FF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2);
    }

    if (_status != 'PLAYING') {
      _centerText(canvas, _status, size.y / 2 - 10, 22, const ui.Color(0xFFFFFFFF));
      _centerText(canvas, 'Use the other phone to press START', size.y / 2 + 24, 14, const ui.Color(0xFF9FB3C8));
    }
  }

  void _drawStar(Canvas canvas, Offset c, double outer, double inner, Paint paint) {
    final Path path = Path();
    for (int i = 0; i < 10; i++) {
      final double r = i.isEven ? outer : inner;
      final double a = (pi / 5) * i - pi / 2;
      final double x = c.dx + cos(a) * r;
      final double y = c.dy + sin(a) * r;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    path.close();
    canvas.drawPath(path, paint);
  }

  void _centerText(Canvas canvas, String text, double y, double fontSize, ui.Color color) {
    final TextPainter tp = TextPainter(
      text: TextSpan(text: text, style: TextStyle(color: color, fontSize: fontSize, fontWeight: FontWeight.bold)),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: size.x - 40);
    tp.paint(canvas, Offset((size.x - tp.width) / 2, y));
  }
}
