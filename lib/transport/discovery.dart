import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../config.dart';

class DiscoveredDisplay {
  const DiscoveredDisplay({
    required this.host,
    required this.name,
    required this.device,
    required this.tcpPort,
    required this.seenAt,
  });

  final String host;
  final String name;
  final String device;
  final int tcpPort;
  final DateTime seenAt;

  String get endpoint => '$host:$tcpPort';
}

/// Simple UDP broadcast discovery. Manual IP entry is always available as a
/// fallback (iOS can restrict UDP broadcast unless Local Network permission
/// is granted).
class DisplayBeacon {
  DisplayBeacon({
    required this.name,
    this.device = 'Phone',
    this.tcpPort = kTcpPort,
    this.udpPort = kUdpPort,
  });

  final String name;
  final String device;
  final int tcpPort;
  final int udpPort;

  RawDatagramSocket? _socket;
  Timer? _timer;

  Future<void> start() async {
    _socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, udpPort);
    try {
      _socket!.broadcastEnabled = true;
    } catch (_) {}
    _socket!.listen((RawSocketEvent event) {
      if (event != RawSocketEvent.read) return;
      final Datagram? datagram = _socket!.receive();
      if (datagram == null) return;
      final String text = utf8.decode(datagram.data, allowMalformed: true);
      try {
        final dynamic msg = jsonDecode(text);
        if (msg is Map<String, dynamic> && msg['type'] == 'discover') {
          _sendBeacon(datagram.address, datagram.port);
        }
      } catch (_) {}
    });
    _timer = Timer.periodic(kDiscoveryInterval, (_) => _broadcast());
  }

  void _sendBeacon(InternetAddress address, int port) {
    final String json = jsonEncode(<String, dynamic>{
      'type': 'beacon',
      'version': kProtocolVersion,
      'name': name,
      'device': device,
      'tcpPort': tcpPort,
    });
    _socket?.send(utf8.encode(json), address, port);
  }

  void _broadcast() {
    try {
      _sendBeacon(InternetAddress('255.255.255.255'), udpPort);
    } catch (_) {
      // Some iOS network configurations block broadcast; discovery via
      // incoming DISCOVER or manual IP still works.
    }
  }

  Future<void> dispose() async {
    _timer?.cancel();
    _timer = null;
    _socket?.close();
    _socket = null;
  }
}

/// Scans for [DisplayBeacon]s and exposes the live list of displays.
class DisplayFinder {
  DisplayFinder({this.udpPort = kUdpPort});

  final int udpPort;
  final Map<String, DiscoveredDisplay> _found = <String, DiscoveredDisplay>{};
  final StreamController<List<DiscoveredDisplay>> _controller =
      StreamController<List<DiscoveredDisplay>>.broadcast();

  RawDatagramSocket? _socket;
  Timer? _timer;

  Stream<List<DiscoveredDisplay>> get displays => _controller.stream;
  List<DiscoveredDisplay> get current => _found.values.toList();

  Future<void> start() async {
    _socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
    try {
      _socket!.broadcastEnabled = true;
    } catch (_) {}
    _socket!.listen((RawSocketEvent event) {
      if (event != RawSocketEvent.read) return;
      final Datagram? datagram = _socket!.receive();
      if (datagram == null) return;
      final String text = utf8.decode(datagram.data, allowMalformed: true);
      try {
        final dynamic msg = jsonDecode(text);
        if (msg is Map<String, dynamic> && msg['type'] == 'beacon') {
          final String host = datagram.address.address;
          _found[host] = DiscoveredDisplay(
            host: host,
            name: msg['name'] as String? ?? 'Display',
            device: msg['device'] as String? ?? 'Phone',
            tcpPort: (msg['tcpPort'] as num?)?.toInt() ?? kTcpPort,
            seenAt: DateTime.now(),
          );
          _emit();
        }
      } catch (_) {}
    });
    _broadcastDiscover();
    _timer = Timer.periodic(kDiscoveryInterval, (_) {
      _broadcastDiscover();
      _pruneStale();
    });
  }

  void _broadcastDiscover() {
    try {
      _socket?.send(
        utf8.encode(jsonEncode(<String, dynamic>{'type': 'discover'})),
        InternetAddress('255.255.255.255'),
        udpPort,
      );
    } catch (_) {}
  }

  void _pruneStale() {
    final DateTime now = DateTime.now();
    final int before = _found.length;
    _found.removeWhere(
      (String key, DiscoveredDisplay value) =>
          now.difference(value.seenAt) > kDiscoveryStaleAfter,
    );
    if (_found.length != before) _emit();
  }

  void _emit() {
    if (!_controller.isClosed) _controller.add(current);
  }

  Future<void> dispose() async {
    _timer?.cancel();
    _timer = null;
    _socket?.close();
    _socket = null;
    await _controller.close();
  }
}

/// Best-effort local IPv4 address for the "connect manually" hint.
Future<String> localIpAddress() async {
  try {
    for (final NetworkInterface iface in await NetworkInterface.list(
      type: InternetAddressType.IPv4,
      includeLoopback: false,
    )) {
      for (final InternetAddress addr in iface.addresses) {
        if (!addr.isLoopback) return addr.address;
      }
    }
  } catch (_) {}
  return 'unknown';
}
