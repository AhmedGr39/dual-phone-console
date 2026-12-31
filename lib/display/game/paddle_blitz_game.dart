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

class _Brick {
  _Brick(this.rect, this.hp, this.color);
  final ui.Rect rect;
  int hp;
  final ui.Color color;
}

class PaddleBlitzGame extends FlameGame {
  PaddleBlitzGame({required this.link, required this.hud, this.hostIp});

  final Link link;
  final HudNotifier hud;
  final String? hostIp;

  StreamSubscription<ProtocolMessage>? _sub;
  InputMessage _input = InputMessage.neutral;
  DateTime? _inputAt;

  double _paddleX = 0;
  final double _paddleW = 110;
  final double _paddleH = 16;
  double _ballX = 0;
  double _ballY = 0;
  double _ballVX = 0;
  double _ballVY = 0;
  bool _ballStuck = true;
  bool _init = false;
  final List<_Brick> _bricks = <_Brick>[];
  int _score = 0;
  int _lives = 3;
  String _status = 'PLAYING';
  double _hudT = 0;
  bool _prevA = false;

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

  void _buildBricks() {
    _bricks.clear();
    const int cols = 8;
    const int rows = 4;
    final double pad = 10;
    final double bw = (size.x - pad * (cols + 1)) / cols;
    final double bh = 22;
    final List<ui.Color> colors = <ui.Color>[
      const ui.Color(0xFFFF5C8A),
      const ui.Color(0xFFFFD166),
      const ui.Color(0xFF4CFFB0),
      const ui.Color(0xFF38E8FF),
    ];
    for (int r = 0; r < rows; r++) {
      for (int c = 0; c < cols; c++) {
        final double x = pad + c * (bw + pad);
        final double y = 70 + r * (bh + 8);
        _bricks.add(_Brick(ui.Rect.fromLTWH(x, y, bw, bh), 1, colors[r % colors.length]));
      }
    }
  }

  void _reset() {
    _score = 0;
    _lives = 3;
    _status = 'PLAYING';
    _ballStuck = true;
    _ballVX = 0;
    _ballVY = 0;
    _paddleX = size.x / 2;
    _ballX = _paddleX;
    _ballY = size.y - 60;
    _buildBricks();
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
      _paddleX = size.x / 2;
      _ballX = _paddleX;
      _ballY = size.y - 60;
      _buildBricks();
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
    final double speed = 520;
    if (playing) {
      _paddleX = (_paddleX + inpt.stickX * speed * s)
          .clamp(_paddleW / 2 + 8, size.x - _paddleW / 2 - 8)
          .toDouble();

      final bool aNow = inpt.pressed(kButtonA);
      final bool aEdge = aNow && !_prevA;
      _prevA = aNow;

      if (_ballStuck) {
        _ballX = _paddleX;
        _ballY = size.y - 60;
        if (aEdge) {
          _ballStuck = false;
          _ballVX = 240 * (inpt.stickX.abs() > 0.1 ? inpt.stickX.sign : 1);
          _ballVY = -360;
        }
      } else {
        _ballX += _ballVX * s;
        _ballY += _ballVY * s;
        // walls
        if (_ballX < 10) {
          _ballX = 10;
          _ballVX = _ballVX.abs();
        }
        if (_ballX > size.x - 10) {
          _ballX = size.x - 10;
          _ballVX = -_ballVX.abs();
        }
        if (_ballY < 40) {
          _ballY = 40;
          _ballVY = _ballVY.abs();
        }
        // paddle
        final ui.Rect paddle = ui.Rect.fromCenter(
            center: Offset(_paddleX, size.y - 40), width: _paddleW, height: _paddleH);
        if (_ballVY > 0 && ui.Rect.fromCircle(center: Offset(_ballX, _ballY), radius: 9).overlaps(paddle)) {
          _ballY = paddle.top - 10;
          _ballVY = -_ballVY.abs();
          final double hit = ((_ballX - _paddleX) / (_paddleW / 2)).clamp(-1.0, 1.0);
          _ballVX = 320 * hit;
          if (_ballVX.abs() < 80) _ballVX = 80 * (hit >= 0 ? 1 : -1);
        }
        // bricks
        for (int i = _bricks.length - 1; i >= 0; i--) {
          final _Brick b = _bricks[i];
          if (b.rect.inflate(8).contains(Offset(_ballX, _ballY))) {
            _bricks.removeAt(i);
            _score += 10;
            _ballVY = -_ballVY;
            break;
          }
        }
        // lost ball
        if (_ballY > size.y + 20) {
          _lives -= 1;
          if (_lives <= 0) {
            _lives = 0;
            _status = 'GAME OVER - press START to retry';
          } else {
            _ballStuck = true;
            _ballX = _paddleX;
            _ballY = size.y - 60;
            _ballVX = 0;
            _ballVY = 0;
          }
          _publish();
        }
        // win
        if (_bricks.isEmpty && _status == 'PLAYING') {
          _status = 'YOU WIN! - press START to replay';
          _ballStuck = true;
          _publish();
        }
      }
    } else {
      _prevA = inpt.pressed(kButtonA);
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

  @override
  void render(Canvas canvas) {
    super.render(canvas);
    canvas.drawRect(ui.Rect.fromLTWH(0, 0, size.x, size.y), Paint()..color = const ui.Color(0xFF141028));

    for (final _Brick b in _bricks) {
      final RRect rr = RRect.fromRectAndRadius(b.rect, const Radius.circular(4));
      canvas.drawRRect(rr, Paint()..color = b.color);
      canvas.drawRRect(rr, Paint()
        ..color = const ui.Color(0x66FFFFFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5);
    }

    // paddle
    final RRect paddle = RRect.fromRectAndRadius(
      ui.Rect.fromCenter(center: Offset(_paddleX, size.y - 40), width: _paddleW, height: _paddleH),
      const Radius.circular(8),
    );
    canvas.drawRRect(paddle, Paint()..color = const ui.Color(0xFF4CFFB0));

    // ball
    canvas.drawCircle(Offset(_ballX, _ballY), 9, Paint()..color = const ui.Color(0xFFFFFFFF));

    if (_ballStuck && _status == 'PLAYING') {
      _centerText(canvas, 'Press A to launch', size.y / 2 + 40, 16, const ui.Color(0xFF9FB3C8));
    }
    if (_status != 'PLAYING') {
      _centerText(canvas, _status, size.y / 2 - 10, 22, const ui.Color(0xFFFFFFFF));
      _centerText(canvas, 'Use the other phone to press START', size.y / 2 + 24, 14, const ui.Color(0xFF9FB3C8));
    }
  }

  void _centerText(Canvas canvas, String text, double y, double fontSize, ui.Color color) {
    final TextPainter tp = TextPainter(
      text: TextSpan(text: text, style: TextStyle(color: color, fontSize: fontSize, fontWeight: FontWeight.bold)),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: size.x - 40);
    tp.paint(canvas, Offset((size.x - tp.width) / 2, y));
  }
}
