import 'package:flutter/foundation.dart';

import '../protocol/messages.dart';

/// Common interface so the game and gamepad UI do not care whether the
/// underlying link is Wi-Fi TCP (now) or BLE (later).
abstract class Link {
  ValueNotifier<bool> get connected;
  Stream<ProtocolMessage> get messages;
  void send(ProtocolMessage message);
  Future<void> dispose();
}
