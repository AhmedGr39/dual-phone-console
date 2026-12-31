import 'dart:async';

import 'package:flutter/material.dart';
import 'package:sensors_plus/sensors_plus.dart';

import '../config.dart';
import '../protocol/messages.dart';
import '../transport/discovery.dart';
import '../transport/wifi_link.dart';

class ControllerGameProfile {
  const ControllerGameProfile({
    required this.id,
    required this.name,
    required this.accent,
    required this.buttons,
    this.showTilt = true,
  });

  final String id;
  final String name;
  final Color accent;
  final List<ControllerButtonDef> buttons;
  final bool showTilt;
}

class ControllerButtonDef {
  const ControllerButtonDef({required this.label, required this.mask, required this.color, this.large = false});
  final String label;
  final int mask;
  final Color color;
  final bool large;
}

const Map<String, ControllerGameProfile> kControllerProfiles = <String, ControllerGameProfile>{
  'menu': ControllerGameProfile(
    id: 'menu',
    name: 'Menu',
    accent: Color(0xFF9FB3C8),
    showTilt: false,
    buttons: <ControllerButtonDef>[
      ControllerButtonDef(label: 'A  SELECT', mask: kButtonA, color: Color(0xFF4CFFB0), large: true),
      ControllerButtonDef(label: 'START', mask: kButtonStart, color: Color(0xFF9FB3C8)),
    ],
  ),
  'neon_runner': ControllerGameProfile(
    id: 'neon_runner',
    name: 'Neon Runner',
    accent: Color(0xFF4CFFB0),
    showTilt: true,
    buttons: <ControllerButtonDef>[
      ControllerButtonDef(label: 'A  FIRE', mask: kButtonA, color: Color(0xFF4CFFB0), large: true),
      ControllerButtonDef(label: 'B  DASH', mask: kButtonB, color: Color(0xFFFF5C8A)),
      ControllerButtonDef(label: 'START', mask: kButtonStart, color: Color(0xFF9FB3C8)),
    ],
  ),
  'star_dodge': ControllerGameProfile(
    id: 'star_dodge',
    name: 'Star Dodge',
    accent: Color(0xFF38E8FF),
    showTilt: true,
    buttons: <ControllerButtonDef>[
      ControllerButtonDef(label: 'A  BOOST', mask: kButtonA, color: Color(0xFF38E8FF), large: true),
      ControllerButtonDef(label: 'START', mask: kButtonStart, color: Color(0xFF9FB3C8)),
    ],
  ),
  'paddle_blitz': ControllerGameProfile(
    id: 'paddle_blitz',
    name: 'Paddle Blitz',
    accent: Color(0xFFFFD166),
    showTilt: false,
    buttons: <ControllerButtonDef>[
      ControllerButtonDef(label: 'A  LAUNCH', mask: kButtonA, color: Color(0xFFFFD166), large: true),
      ControllerButtonDef(label: 'START', mask: kButtonStart, color: Color(0xFF9FB3C8)),
    ],
  ),
};

ControllerGameProfile profileFor(String id) => kControllerProfiles[id] ?? kControllerProfiles['menu']!;

class ControllerScreen extends StatefulWidget {
  const ControllerScreen({super.key, required this.deviceName});

  final String deviceName;

  @override
  State<ControllerScreen> createState() => _ControllerScreenState();
}

class _ControllerScreenState extends State<ControllerScreen> {
  late final ControllerLink _link;
  late final DisplayFinder _finder;
  final TextEditingController _hostController = TextEditingController();

  StreamSubscription<List<DiscoveredDisplay>>? _finderSub;
  StreamSubscription<AccelerometerEvent>? _sensorSub;
  StreamSubscription<ProtocolMessage>? _msgSub;
  Timer? _inputTimer;

  Offset _stick = Offset.zero;
  int _buttons = 0;
  bool _tiltEnabled = false;
  double _tiltX = 0;
  double _tiltY = 0;
  List<DiscoveredDisplay> _discovered = <DiscoveredDisplay>[];
  String? _error;
  String _activeGameId = 'menu';

  @override
  void initState() {
    super.initState();
    _link = ControllerLink(host: '', deviceName: widget.deviceName);
    _finder = DisplayFinder();
    _msgSub = _link.messages.listen(_onMessage);
    _startDiscovery();
    _inputTimer = Timer.periodic(
      Duration(microseconds: 1000000 ~/ kInputRateHz),
      (_) => _sendInput(),
    );
  }

  void _onMessage(ProtocolMessage message) {
    if (message is GameSelectMessage) {
      if (!mounted) return;
      setState(() {
        _activeGameId = message.gameId;
        // reset transient input when switching games
        _stick = Offset.zero;
        _buttons = 0;
        if (!profileFor(_activeGameId).showTilt && _tiltEnabled) {
          _tiltEnabled = false;
          unawaited(_sensorSub?.cancel());
          _sensorSub = null;
          _tiltX = 0;
          _tiltY = 0;
        }
      });
    }
  }

  Future<void> _startDiscovery() async {
    try {
      await _finder.start();
      _finderSub = _finder.displays.listen((List<DiscoveredDisplay> list) {
        if (!mounted) return;
        setState(() => _discovered = list);
      });
    } catch (error) {
      if (mounted) setState(() => _error = 'Discovery unavailable: $error');
    }
  }

  Future<void> _connect(String host) async {
    final String trimmed = host.trim();
    if (trimmed.isEmpty) return;
    setState(() => _error = null);
    _hostController.text = trimmed;
    await _link.setHost(trimmed);
  }

  void _sendInput() {
    if (!_link.connected.value) return;
    _link.sendInput(
      stickX: _stick.dx,
      stickY: _stick.dy,
      buttons: _buttons,
      tiltX: _tiltEnabled ? _tiltX : null,
      tiltY: _tiltEnabled ? _tiltY : null,
    );
  }

  void _setButton(int mask, bool down) {
    final int next = down ? (_buttons | mask) : (_buttons & ~mask);
    if (next == _buttons) return;
    _buttons = next;
    _sendInput();
  }

  Future<void> _toggleTilt(bool enabled) async {
    await _sensorSub?.cancel();
    _sensorSub = null;
    _tiltEnabled = enabled;
    _tiltX = 0;
    _tiltY = 0;
    if (enabled) {
      _sensorSub = accelerometerEventStream().listen((AccelerometerEvent event) {
        _tiltX = event.x;
        _tiltY = event.y;
        _sendInput();
      });
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _inputTimer?.cancel();
    unawaited(_msgSub?.cancel());
    unawaited(_finderSub?.cancel());
    unawaited(_sensorSub?.cancel());
    unawaited(_finder.dispose());
    unawaited(_link.dispose());
    _hostController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0B1020),
      body: SafeArea(
        child: ValueListenableBuilder<bool>(
          valueListenable: _link.connected,
          builder: (BuildContext context, bool connected, Widget? child) {
            return connected ? _buildGamepad() : _buildConnectScreen();
          },
        ),
      ),
    );
  }

  Widget _buildConnectScreen() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                'CONTROLLER  ·  ${widget.deviceName}',
                style: const TextStyle(color: Color(0xFF4CFFB0), fontSize: 13, letterSpacing: 1.4),
              ),
              const SizedBox(height: 8),
              const Text(
                'Connect to the display phone',
                style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              const Text(
                'Both phones on the same Wi-Fi, or join the display phone\'s hotspot. Auto-discovery may be restricted on iOS; enter the host IP shown on the display if needed.',
                style: TextStyle(color: Color(0xFF9FB3C8), fontSize: 13),
              ),
              const SizedBox(height: 20),
              if (_discovered.isNotEmpty) ...<Widget>[
                const Text('FOUND DISPLAYS', style: TextStyle(color: Color(0xFF9FB3C8), fontSize: 11)),
                const SizedBox(height: 8),
                ..._discovered.map((DiscoveredDisplay display) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      tileColor: const Color(0xFF18243A),
                      leading: const Icon(Icons.tv, color: Color(0xFF38E8FF)),
                      title: Text(display.name, style: const TextStyle(color: Colors.white)),
                      subtitle: Text('${display.endpoint}  ·  ${display.device}', style: const TextStyle(color: Color(0xFF9FB3C8))),
                      trailing: const Icon(Icons.arrow_forward, color: Color(0xFF4CFFB0)),
                      onTap: () => _connect(display.host),
                    ),
                  );
                }),
                const SizedBox(height: 12),
              ],
              const Text('HOST IP', style: TextStyle(color: Color(0xFF9FB3C8), fontSize: 11)),
              const SizedBox(height: 6),
              Row(
                children: <Widget>[
                  Expanded(
                    child: TextField(
                      controller: _hostController,
                      keyboardType: TextInputType.number,
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        hintText: '192.168.1.10',
                        hintStyle: const TextStyle(color: Color(0xFF546A82)),
                        filled: true,
                        fillColor: const Color(0xFF18243A),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                      ),
                      onSubmitted: _connect,
                    ),
                  ),
                  const SizedBox(width: 10),
                  FilledButton.icon(
                    onPressed: () => _connect(_hostController.text),
                    icon: const Icon(Icons.link),
                    label: const Text('Connect'),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF4CFFB0),
                      foregroundColor: const Color(0xFF0B1020),
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
                    ),
                  ),
                ],
              ),
              if (_error != null) ...<Widget>[
                const SizedBox(height: 12),
                Text(_error!, style: const TextStyle(color: Color(0xFFFF5C8A))),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildGamepad() {
    final ControllerGameProfile profile = profileFor(_activeGameId);
    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 8, 0),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              _chip('CONTROLLER  ·  ${widget.deviceName}', profile.accent),
              Row(
                children: <Widget>[
                  _chip(profile.name.toUpperCase(), profile.accent),
                  const SizedBox(width: 8),
                  _chip('60 Hz  ·  ${_link.host}', const Color(0xFF38E8FF)),
                  const SizedBox(width: 4),
                  IconButton(
                    icon: const Icon(Icons.link_off, color: Color(0xFFFF5C8A)),
                    tooltip: 'Disconnect',
                    onPressed: () => _link.disconnect(),
                  ),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    _VirtualJoystick(
                      onChange: (Offset value) {
                        _stick = value;
                        _sendInput();
                      },
                    ),
                    const SizedBox(height: 12),
                    if (profile.showTilt)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          const Text('TILT', style: TextStyle(color: Color(0xFF9FB3C8), fontSize: 11)),
                          Switch(
                            value: _tiltEnabled,
                            activeColor: profile.accent,
                            onChanged: _toggleTilt,
                          ),
                        ],
                      )
                    else
                      const Text('Tilt not used for this game', style: TextStyle(color: Color(0xFF546A82), fontSize: 11)),
                  ],
                ),
              ),
              Expanded(
                child: Center(child: _buildButtons(profile)),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Text(
            _activeGameId == 'menu'
                ? 'Pick a game on the display phone — controls will update here.'
                : 'Controller layout updated for ${profile.name}.',
            style: const TextStyle(color: Color(0xFF9FB3C8), fontSize: 11),
          ),
        ),
      ],
    );
  }

  Widget _buildButtons(ControllerGameProfile profile) {
    final List<ControllerButtonDef> main = profile.buttons.where((ControllerButtonDef b) => b.mask != kButtonStart).toList();
    final ControllerButtonDef? start = profile.buttons.where((ControllerButtonDef b) => b.mask == kButtonStart).cast<ControllerButtonDef?>().firstWhere((ControllerButtonDef? e) => e != null, orElse: () => null);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 18,
          runSpacing: 18,
          children: main.map((ControllerButtonDef b) {
            final double size = b.large ? 96 : 78;
            return _ActionButton(
              label: b.label,
              color: b.color,
              width: size,
              height: size,
              onPressed: (bool down) => _setButton(b.mask, down),
            );
          }).toList(),
        ),
        if (start != null) ...<Widget>[
          const SizedBox(height: 22),
          _ActionButton(
            label: start.label,
            color: start.color,
            width: 110,
            height: 44,
            onPressed: (bool down) => _setButton(start.mask, down),
          ),
        ],
      ],
    );
  }

  Widget _chip(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0x990B1020),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color),
      ),
      child: Text(text, style: TextStyle(color: color, fontSize: 11)),
    );
  }
}

class _VirtualJoystick extends StatefulWidget {
  const _VirtualJoystick({required this.onChange});
  final ValueChanged<Offset> onChange;
  @override
  State<_VirtualJoystick> createState() => _VirtualJoystickState();
}

class _VirtualJoystickState extends State<_VirtualJoystick> {
  Offset _knob = Offset.zero;
  static const double _radius = 72;

  void _update(Offset local, Size size) {
    final Offset center = Offset(size.width / 2, size.height / 2);
    Offset delta = local - center;
    final double distance = delta.distance;
    if (distance > _radius) delta = delta / distance * _radius;
    setState(() => _knob = delta);
    widget.onChange(Offset(delta.dx / _radius, delta.dy / _radius));
  }

  void _reset() {
    setState(() => _knob = Offset.zero);
    widget.onChange(Offset.zero);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onPanStart: (DragStartDetails d) => _update(d.localPosition, const Size(180, 180)),
      onPanUpdate: (DragUpdateDetails d) => _update(d.localPosition, const Size(180, 180)),
      onPanEnd: (_) => _reset(),
      onPanCancel: _reset,
      child: Container(
        width: 180,
        height: 180,
        decoration: BoxDecoration(
          color: const Color(0xFF18243A),
          shape: BoxShape.circle,
          border: Border.all(color: const Color(0x444CFFB0), width: 2),
        ),
        child: Center(
          child: Transform.translate(
            offset: _knob,
            child: Container(
              width: 62,
              height: 62,
              decoration: const BoxDecoration(color: Color(0xFF4CFFB0), shape: BoxShape.circle),
            ),
          ),
        ),
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({required this.label, required this.color, required this.onPressed, this.width = 82, this.height = 82});

  final String label;
  final Color color;
  final ValueChanged<bool> onPressed;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) => onPressed(true),
      onPointerUp: (_) => onPressed(false),
      onPointerCancel: (_) => onPressed(false),
      child: Container(
        width: width,
        height: height,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: color.withOpacity(0.18),
          shape: BoxShape.circle,
          border: Border.all(color: color, width: 2.5),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(color: color, fontSize: width > 90 ? 13 : 15, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }
}
