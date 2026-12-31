import 'package:flutter/material.dart';

class GameHudSnapshot {
  const GameHudSnapshot({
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

typedef HudNotifier = ValueNotifier<GameHudSnapshot>;
