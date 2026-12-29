import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../config.dart';
import '../protocol/codec.dart';
import '../protocol/messages.dart';
import 'link.dart';

Uint8List _frame(ProtocolMessage message) => FrameCodec().encode(message.encode());

/// Hosts a TCP server; the iPhone (game display) runs this.
class DisplayLink implements Link {
  DisplayLink({required this.deviceName, this.port = kTcpPort});

  final String deviceName;
  final int port;

  @override
  final ValueNotifier<bool> connected = ValueNotifier<bool>(false);

  final StreamController<ProtocolMessage> _messages =
      StreamController<ProtocolMessage>.broadcast();

  ServerSocket? _server;
  Socket? _client;
  FrameCodec? _codec;
  Timer? _heartbeat;
  DateTime? _lastPongUtc;
  String? peerName;

  @override
  Stream<ProtocolMessage> get messages => _messages.stream;

  Future<void> start() async {
    _server = await ServerSocket.bind(InternetAddress.anyIPv4, port);
    _server!.listen(_adoptClient);
  }

  void _adoptClient(Socket socket) {
    // Only one active controller at a time; a new one replaces the old.
    _dropClient();
    socket.setOption(SocketOption.tcpNoDelay, true);
    _client = socket;
    _codec = FrameCodec();
    _lastPongUtc = DateTime.now().toUtc();
    connected.value = true;
    socket.listen(
      (chunk) => _onData(socket, chunk),
      onDone: () => _dropClient(socket),
      onError: (Object _) => _dropClient(socket),
      cancelOnError: true,
    );
    _heartbeat?.cancel();
    _heartbeat = Timer.periodic(kHeartbeatInterval, (_) => _checkHeartbeat());
  }

  void _onData(Socket socket, List<int> chunk) {
    if (!identical(socket, _client)) return;
    final codec = _codec;
    if (codec == null) return;
    try {
      for (final String json in codec.decode(chunk)) {
        final ProtocolMessage message = decodeMessage(json);
        if (message is HelloMessage) {
          peerName = message.deviceName;
          send(HelloAckMessage(role: 'display', deviceName: deviceName));
        } else if (message is PingMessage) {
          send(PongMessage(message.timestampMs));
        } else if (message is PongMessage) {
          _lastPongUtc = DateTime.now().toUtc();
        }
        _messages.add(message);
      }
    } on FormatException catch (error) {
      send(ErrorMessage(code: 'bad_frame', message: error.toString()));
      _dropClient(socket);
    } catch (_) {
      _dropClient(socket);
    }
  }

  void _checkHeartbeat() {
    if (!connected.value) return;
    final DateTime? last = _lastPongUtc;
    if (last != null &&
        DateTime.now().toUtc().difference(last) > kConnectionTimeout) {
      _dropClient();
      return;
    }
    send(PingMessage(DateTime.now().millisecondsSinceEpoch));
  }

  void _dropClient([Socket? expected]) {
    if (expected != null && !identical(expected, _client)) return;
    final Socket? client = _client;
    _client = null;
    _codec = null;
    _heartbeat?.cancel();
    _heartbeat = null;
    _lastPongUtc = null;
    peerName = null;
    connected.value = false;
    client?.close();
  }

  @override
  void send(ProtocolMessage message) {
    final Socket? client = _client;
    if (client == null) return;
    try {
      client.add(_frame(message));
    } catch (_) {
      _dropClient(client);
    }
  }

  @override
  Future<void> dispose() async {
    _dropClient();
    await _server?.close();
    _server = null;
    await _messages.close();
    connected.dispose();
  }
}

/// Connects to the display's TCP server; the S10 (gamepad) runs this.
class ControllerLink implements Link {
  ControllerLink({
    required this.host,
    required this.deviceName,
    this.port = kTcpPort,
    this.autoReconnect = true,
  });

  String host;
  final String deviceName;
  final int port;
  final bool autoReconnect;

  @override
  final ValueNotifier<bool> connected = ValueNotifier<bool>(false);

  final StreamController<ProtocolMessage> _messages =
      StreamController<ProtocolMessage>.broadcast();

  Socket? _socket;
  FrameCodec? _codec;
  Timer? _heartbeat;
  Timer? _reconnect;
  DateTime? _lastPongUtc;
  int _seq = 0;
  int inputRateHz = kInputRateHz;
  String? peerName;
  bool _disposed = false;

  @override
  Stream<ProtocolMessage> get messages => _messages.stream;

  Future<void> connect() async {
    if (_disposed) return;
    _reconnect?.cancel();
    _reconnect = null;
    await _closeSocket();
    try {
      final Socket socket = await Socket.connect(
        host,
        port,
        timeout: const Duration(seconds: 3),
      );
      if (_disposed) {
        socket.close();
        return;
      }
      socket.setOption(SocketOption.tcpNoDelay, true);
      _socket = socket;
      _codec = FrameCodec();
      _lastPongUtc = DateTime.now().toUtc();
      connected.value = true;
      socket.listen(
        (chunk) => _onData(socket, chunk),
        onDone: () => _onDisconnected(socket),
        onError: (Object _) => _onDisconnected(socket),
        cancelOnError: true,
      );
      send(HelloMessage(role: 'controller', deviceName: deviceName));
      _heartbeat?.cancel();
      _heartbeat = Timer.periodic(kHeartbeatInterval, (_) => _checkHeartbeat());
    } catch (_) {
      _scheduleReconnect();
    }
  }

  void _onData(Socket socket, List<int> chunk) {
    if (!identical(socket, _socket)) return;
    final codec = _codec;
    if (codec == null) return;
    try {
      for (final String json in codec.decode(chunk)) {
        final ProtocolMessage message = decodeMessage(json);
        if (message is HelloAckMessage) {
          peerName = message.deviceName;
          inputRateHz = message.inputRateHz;
        } else if (message is PingMessage) {
          send(PongMessage(message.timestampMs));
        } else if (message is PongMessage) {
          _lastPongUtc = DateTime.now().toUtc();
        }
        _messages.add(message);
      }
    } catch (_) {
      _onDisconnected(socket);
    }
  }

  void _checkHeartbeat() {
    if (!connected.value) return;
    final DateTime? last = _lastPongUtc;
    if (last != null &&
        DateTime.now().toUtc().difference(last) > kConnectionTimeout) {
      _closeSocket();
      _scheduleReconnect();
      return;
    }
    send(PingMessage(DateTime.now().millisecondsSinceEpoch));
  }

  void _onDisconnected(Socket socket) {
    if (!identical(socket, _socket)) return;
    _closeSocket();
    _scheduleReconnect();
  }

  Future<void> _closeSocket() async {
    _heartbeat?.cancel();
    _heartbeat = null;
    final Socket? socket = _socket;
    _socket = null;
    _codec = null;
    _lastPongUtc = null;
    connected.value = false;
    if (socket != null) {
      try {
        await socket.close();
      } catch (_) {}
    }
  }

  void _scheduleReconnect() {
    if (_disposed || !autoReconnect || _reconnect != null) return;
    _reconnect = Timer.periodic(kReconnectInterval, (_) => connect());
  }

  Future<void> setHost(String newHost) async {
    if (newHost == host) return;
    host = newHost;
    await _closeSocket();
    await connect();
  }

  /// Stop trying to reconnect without changing the saved host.
  Future<void> disconnect() async {
    _reconnect?.cancel();
    _reconnect = null;
    await _closeSocket();
  }

  void sendInput({
    required double stickX,
    required double stickY,
    required int buttons,
    double? tiltX,
    double? tiltY,
  }) {
    send(InputMessage(
      seq: ++_seq,
      timestampMs: DateTime.now().millisecondsSinceEpoch,
      stickX: stickX,
      stickY: stickY,
      buttons: buttons,
      tiltX: tiltX,
      tiltY: tiltY,
    ));
  }

  @override
  void send(ProtocolMessage message) {
    final Socket? socket = _socket;
    if (socket == null) return;
    try {
      socket.add(_frame(message));
    } catch (_) {
      _onDisconnected(socket);
    }
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
    _reconnect?.cancel();
    _reconnect = null;
    await _closeSocket();
    await _messages.close();
    connected.dispose();
  }
}
