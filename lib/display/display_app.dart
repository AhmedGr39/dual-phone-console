import 'dart:async';

import 'package:flame/game.dart';
import 'package:flutter/material.dart';

import '../config.dart';
import '../transport/discovery.dart';
import '../transport/wifi_link.dart';
import 'game/neon_runner_game.dart';

class DisplayScreen extends StatefulWidget {
  const DisplayScreen({super.key, required this.deviceName});

  final String deviceName;

  @override
  State<DisplayScreen> createState() => _DisplayScreenState();
}

class _DisplayScreenState extends State<DisplayScreen> {
  late final DisplayLink _link;
  late final DisplayBeacon _beacon;
  late final ValueNotifier<GameSnapshot> _hud;
  NeonRunnerGame? _game;
  String _hostIp = '...';
  String? _error;

  @override
  void initState() {
    super.initState();
    _link = DisplayLink(deviceName: widget.deviceName);
    _beacon = DisplayBeacon(name: widget.deviceName, device: widget.deviceName);
    _hud = ValueNotifier<GameSnapshot>(
      const GameSnapshot(
        score: 0,
        lives: 3,
        status: 'WAITING FOR CONTROLLER',
        connected: false,
      ),
    );
    _start();
  }

  Future<void> _start() async {
    try {
      await _link.start();
      await _beacon.start();
      final String ip = await localIpAddress();
      if (!mounted) return;
      setState(() {
        _hostIp = ip;
        _game = NeonRunnerGame(link: _link, hud: _hud, hostIp: ip);
      });
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    }
  }

  @override
  void dispose() {
    unawaited(_beacon.dispose());
    unawaited(_link.dispose());
    _hud.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0B1020),
      body: SafeArea(
        child: Stack(
          children: <Widget>[
            if (_error != null)
              Center(child: Text('Failed to start host: $_error'))
            else if (_game == null)
              const Center(child: CircularProgressIndicator())
            else
              GameWidget(game: _game!),
            Positioned(
              top: 12,
              left: 16,
              child: _badge('DISPLAY  ·  ${widget.deviceName}'),
            ),
            Positioned(
              top: 12,
              right: 16,
              child: ValueListenableBuilder<GameSnapshot>(
                valueListenable: _hud,
                builder: (BuildContext context, GameSnapshot hud, Widget? child) {
                  return _statusBadge(hud);
                },
              ),
            ),
            Positioned(
              bottom: 12,
              left: 16,
              child: _badge('HOST  $_hostIp:$kTcpPort'),
            ),
            Positioned(
              bottom: 12,
              right: 16,
              child: ValueListenableBuilder<GameSnapshot>(
                valueListenable: _hud,
                builder: (BuildContext context, GameSnapshot hud, Widget? child) {
                  return _badge(
                    'SCORE ${hud.score}   LIVES ${hud.lives}   ${hud.status}',
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _badge(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0x990B1020),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0x334CFFB0)),
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: Color(0xFFC7F9E5),
          fontSize: 12,
          fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
        ),
      ),
    );
  }

  Widget _statusBadge(GameSnapshot hud) {
    final Color color = hud.connected ? const Color(0xFF4CFFB0) : const Color(0xFFFF5C8A);
    final String label = hud.connected
        ? 'CONNECTED  ${hud.peerName ?? 'controller'}  ·  #${hud.inputSeq}'
        : 'WAITING FOR CONTROLLER';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0x990B1020),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 8,
            height: 8,
            margin: const EdgeInsets.only(right: 8),
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          Text(label, style: TextStyle(color: color, fontSize: 12)),
        ],
      ),
    );
  }
}
