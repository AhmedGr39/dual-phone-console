import 'package:flame/game.dart';
import 'package:flutter/material.dart';

import '../../transport/link.dart';
import 'game_common.dart';
import 'neon_runner_game.dart';
import 'star_dodge_game.dart';
import 'paddle_blitz_game.dart';

export 'game_common.dart';

class GameEntry {
  const GameEntry({
    required this.id,
    required this.name,
    required this.tagline,
    required this.description,
    required this.icon,
    required this.accent,
    required this.controls,
    required this.create,
  });

  final String id;
  final String name;
  final String tagline;
  final String description;
  final IconData icon;
  final Color accent;
  final List<String> controls;
  final FlameGame Function({
    required Link link,
    required HudNotifier hud,
    String? hostIp,
  }) create;
}

final List<GameEntry> kGames = <GameEntry>[
  GameEntry(
    id: 'neon_runner',
    name: 'Neon Runner',
    tagline: 'Space shooter',
    description: 'Dodge asteroids and blast them apart. Survive as long as you can.',
    icon: Icons.rocket_launch,
    accent: const Color(0xFF4CFFB0),
    controls: const <String>['Joystick: Move', 'A: Fire', 'B: Dash', 'START: Restart'],
    create: ({required Link link, required HudNotifier hud, String? hostIp}) =>
        NeonRunnerGame(link: link, hud: hud, hostIp: hostIp),
  ),
  GameEntry(
    id: 'star_dodge',
    name: 'Star Dodge',
    tagline: 'Dodge & collect',
    description: 'Weave through falling meteors and grab stars for points.',
    icon: Icons.auto_awesome,
    accent: const Color(0xFF38E8FF),
    controls: const <String>['Joystick: Move', 'A: Boost', 'START: Restart'],
    create: ({required Link link, required HudNotifier hud, String? hostIp}) =>
        StarDodgeGame(link: link, hud: hud, hostIp: hostIp),
  ),
  GameEntry(
    id: 'paddle_blitz',
    name: 'Paddle Blitz',
    tagline: 'Brick breaker',
    description: 'Launch the ball and smash every brick. Don\'t let it drop.',
    icon: Icons.sports_tennis,
    accent: const Color(0xFFFFD166),
    controls: const <String>['Joystick: Move paddle', 'A: Launch ball', 'START: Restart'],
    create: ({required Link link, required HudNotifier hud, String? hostIp}) =>
        PaddleBlitzGame(link: link, hud: hud, hostIp: hostIp),
  ),
];

GameEntry gameById(String id) {
  for (final GameEntry game in kGames) {
    if (game.id == id) return game;
  }
  return kGames.first;
}
