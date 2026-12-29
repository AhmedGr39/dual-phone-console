import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'controller/controller_app.dart';
import 'display/display_app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations(<DeviceOrientation>[
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  runApp(const DualPhoneConsoleApp());
}

class DualPhoneConsoleApp extends StatelessWidget {
  const DualPhoneConsoleApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Dual Phone Console',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF4CFFB0),
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      home: const RoleScreen(),
    );
  }
}

class RoleScreen extends StatefulWidget {
  const RoleScreen({super.key});

  @override
  State<RoleScreen> createState() => _RoleScreenState();
}

class _RoleScreenState extends State<RoleScreen> {
  final TextEditingController _displayName =
      TextEditingController(text: 'iPhone 15 Pro Max');
  final TextEditingController _controllerName =
      TextEditingController(text: 'Galaxy S10 5G');

  @override
  void dispose() {
    _displayName.dispose();
    _controllerName.dispose();
    super.dispose();
  }

  void _open(bool isDisplay) {
    final String name = (isDisplay ? _displayName.text : _controllerName.text)
        .trim()
        .isEmpty
        ? (isDisplay ? 'Display' : 'Controller')
        : (isDisplay ? _displayName.text : _controllerName.text).trim();
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => isDisplay
            ? DisplayScreen(deviceName: name)
            : ControllerScreen(deviceName: name),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0B1020),
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const Text(
                  'DUAL PHONE CONSOLE',
                  style: TextStyle(
                    color: Color(0xFF4CFFB0),
                    fontSize: 14,
                    letterSpacing: 2.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Two phones, one horizontal console',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Place both phones side by side in landscape. One plays the '
                  'game, the other becomes the gamepad over local Wi-Fi.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Color(0xFF9FB3C8), fontSize: 13),
                ),
                const SizedBox(height: 28),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 820),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: _roleCard(
                          icon: Icons.sports_esports,
                          title: 'DISPLAY',
                          subtitle: 'Hosts the game and the Wi-Fi server',
                          color: const Color(0xFF38E8FF),
                          controller: _displayName,
                          onTap: () => _open(true),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: _roleCard(
                          icon: Icons.gamepad,
                          title: 'CONTROLLER',
                          subtitle: 'Virtual joystick + buttons, sends input',
                          color: const Color(0xFF4CFFB0),
                          controller: _controllerName,
                          onTap: () => _open(false),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _roleCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required Color color,
    required TextEditingController controller,
    required VoidCallback onTap,
  }) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF18243A),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withOpacity(0.6), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(icon, color: color, size: 34),
          const SizedBox(height: 12),
          Text(
            title,
            style: TextStyle(
              color: color,
              fontSize: 18,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: const TextStyle(color: Color(0xFF9FB3C8), fontSize: 13),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: controller,
            style: const TextStyle(color: Colors.white, fontSize: 14),
            decoration: InputDecoration(
              labelText: 'Device name',
              labelStyle: const TextStyle(color: Color(0xFF9FB3C8)),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: Color(0xFF33445E)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide(color: color),
              ),
              isDense: true,
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: onTap,
              icon: const Icon(Icons.arrow_forward),
              label: Text('Start as $title'),
              style: FilledButton.styleFrom(
                backgroundColor: color,
                foregroundColor: const Color(0xFF0B1020),
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
