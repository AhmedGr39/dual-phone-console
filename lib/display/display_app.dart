import 'dart:async';

import 'package:flame/game.dart';
import 'package:flutter/material.dart';

import '../config.dart';
import '../protocol/messages.dart';
import '../transport/discovery.dart';
import '../transport/wifi_link.dart';
import 'game/game_catalog.dart';

class DisplayScreen extends StatefulWidget {
  const DisplayScreen({super.key, required this.deviceName});

  final String deviceName;

  @override
  State<DisplayScreen> createState() => _DisplayScreenState();
}

class _DisplayScreenState extends State<DisplayScreen> {
  late final DisplayLink _link;
  late final DisplayBeacon _beacon;
  late final HudNotifier _hud;
  FlameGame? _game;
  GameEntry? _selected;
  String _hostIp = '...';
  String? _error;

  @override
  void initState() {
    super.initState();
    _link = DisplayLink(deviceName: widget.deviceName);
    _beacon = DisplayBeacon(name: widget.deviceName, device: widget.deviceName);
    _hud = ValueNotifier<GameHudSnapshot>(
      const GameHudSnapshot(
        score: 0,
        lives: 3,
        status: 'WAITING FOR CONTROLLER',
        connected: false,
      ),
    );
    _link.connected.addListener(_onConnectionChanged);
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
      });
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    }
  }

  void _onConnectionChanged() {
    if (_link.connected.value) {
      _link.send(GameSelectMessage(gameId: _selected?.id ?? 'menu'));
    }
  }

  void _selectGame(GameEntry entry) {
    setState(() {
      _selected = entry;
      _game = entry.create(link: _link, hud: _hud, hostIp: _hostIp);
    });
    _link.send(GameSelectMessage(gameId: entry.id));
  }

  void _backToMenu() {
    setState(() {
      _selected = null;
      _game = null;
      _hud.value = GameHudSnapshot(
        score: 0,
        lives: 3,
        status: 'WAITING FOR CONTROLLER',
        connected: _link.connected.value,
        peerName: _link.peerName,
        hostIp: _hostIp,
      );
    });
    _link.send(const GameSelectMessage(gameId: 'menu'));
  }

  @override
  void dispose() {
    _link.connected.removeListener(_onConnectionChanged);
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
        child: _error != null
            ? Center(child: Text('Failed to start host: $_error', style: const TextStyle(color: Colors.white)))
            : (_selected == null || _game == null ? _buildMenu() : _buildGame()),
      ),
    );
  }

  Widget _buildMenu() {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              _badge('DISPLAY  ·  ${widget.deviceName}'),
              ValueListenableBuilder<bool>(
                valueListenable: _link.connected,
                builder: (BuildContext context, bool connected, Widget? child) {
                  return _statusBadge(connected, _link.peerName);
                },
              ),
            ],
          ),
          const SizedBox(height: 18),
          const Text(
            'CHOOSE A GAME',
            style: TextStyle(color: Color(0xFF4CFFB0), fontSize: 14, letterSpacing: 2, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          Text(
            'HOST  $_hostIp:$kTcpPort  ·  The controller will adapt to the selected game.',
            style: const TextStyle(color: Color(0xFF9FB3C8), fontSize: 12),
          ),
          const SizedBox(height: 18),
          Expanded(
            child: LayoutBuilder(
              builder: (BuildContext context, BoxConstraints c) {
                final int cols = c.maxWidth > 900 ? 3 : (c.maxWidth > 560 ? 2 : 1);
                return GridView.count(
                  crossAxisCount: cols,
                  crossAxisSpacing: 14,
                  mainAxisSpacing: 14,
                  childAspectRatio: 1.35,
                  children: kGames.map((GameEntry g) => _gameCard(g)).toList(),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _gameCard(GameEntry g) {
    return InkWell(
      onTap: () => _selectGame(g),
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: const Color(0xFF18243A),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: g.accent.withOpacity(0.7), width: 1.5),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(g.icon, color: g.accent, size: 30),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: g.accent.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(g.tagline, style: TextStyle(color: g.accent, fontSize: 10, fontWeight: FontWeight.bold)),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(g.name, style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            Text(g.description, style: const TextStyle(color: Color(0xFF9FB3C8), fontSize: 12)),
            const Spacer(),
            Text(g.controls.join('  ·  '), style: TextStyle(color: g.accent.withOpacity(0.9), fontSize: 10)),
          ],
        ),
      ),
    );
  }

  Widget _buildGame() {
    final GameEntry g = _selected!;
    return Stack(
      children: <Widget>[
        GameWidget(game: _game!),
        Positioned(top: 12, left: 16, child: _badge('DISPLAY  ·  ${widget.deviceName}  ·  ${g.name}')),
        Positioned(
          top: 12,
          left: 0,
          right: 0,
          child: Center(
            child: TextButton.icon(
              onPressed: _backToMenu,
              icon: const Icon(Icons.grid_view, size: 14),
              label: const Text('Games'),
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xFF9FB3C8),
                backgroundColor: const Color(0x990B1020),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              ),
            ),
          ),
        ),
        Positioned(
          top: 12,
          right: 16,
          child: ValueListenableBuilder<GameHudSnapshot>(
            valueListenable: _hud,
            builder: (BuildContext context, GameHudSnapshot hud, Widget? child) {
              return _statusBadge(hud.connected, hud.peerName, seq: hud.inputSeq);
            },
          ),
        ),
        Positioned(bottom: 12, left: 16, child: _badge('HOST  $_hostIp:$kTcpPort')),
        Positioned(
          bottom: 12,
          right: 16,
          child: ValueListenableBuilder<GameHudSnapshot>(
            valueListenable: _hud,
            builder: (BuildContext context, GameHudSnapshot hud, Widget? child) {
              return _badge('SCORE ${hud.score}   LIVES ${hud.lives}   ${hud.status}');
            },
          ),
        ),
      ],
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

  Widget _statusBadge(bool connected, String? peerName, {int? seq}) {
    final Color color = connected ? const Color(0xFF4CFFB0) : const Color(0xFFFF5C8A);
    final String label = connected
        ? 'CONNECTED  ${peerName ?? 'controller'}${seq != null ? '  ·  #$seq' : ''}'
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
          Container(width: 8, height: 8, margin: const EdgeInsets.only(right: 8), decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
          Text(label, style: TextStyle(color: color, fontSize: 12)),
        ],
      ),
    );
  }
}
