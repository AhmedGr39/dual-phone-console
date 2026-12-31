import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:dual_phone_console/config.dart';
import 'package:dual_phone_console/protocol/codec.dart';
import 'package:dual_phone_console/protocol/messages.dart';

void main() {
  group('FrameCodec', () {
    test('round-trips a single frame', () {
      const String sample = '{"type":"ping","t":42}';
      final FrameCodec codec = FrameCodec();
      final Uint8List frame = codec.encode(sample);
      expect(frame.length, 4 + sample.length);
      expect(codec.decode(frame), <String>[sample]);
    });

    test('handles partial chunks and multiple frames per chunk', () {
      const String first = '{"type":"ping","t":1}';
      const String second = '{"type":"pong","t":2}';
      final FrameCodec codec = FrameCodec();
      final Uint8List a = codec.encode(first);
      final Uint8List b = codec.encode(second);
      final List<int> stream = <int>[...a, ...b];

      expect(codec.decode(stream.sublist(0, a.length - 3)), isEmpty);
      expect(
        codec.decode(stream.sublist(a.length - 3, a.length)),
        <String>[first],
      );
      expect(codec.decode(stream.sublist(a.length)), <String>[second]);
    });

    test('rejects oversized frames and resets buffer', () {
      final FrameCodec codec = FrameCodec(maxFrameBytes: 16);
      final Uint8List header = Uint8List(4);
      ByteData.sublistView(header).setUint32(0, 999, Endian.big);
      expect(() => codec.decode(header), throwsFormatException);
      expect(codec.decode(codec.encode('{}')), <String>['{}']);
    });
  });

  group('ProtocolMessage', () {
    test('round-trips input with buttons and tilt', () {
      final InputMessage input = InputMessage(
        seq: 17,
        timestampMs: 1710000000123,
        stickX: -0.75,
        stickY: 0.25,
        buttons: kButtonA | kButtonB,
        tiltX: 1.2,
        tiltY: -0.4,
      );
      final InputMessage decoded = decodeMessage(input.encode()) as InputMessage;
      expect(decoded.seq, 17);
      expect(decoded.stickX, -0.75);
      expect(decoded.stickY, 0.25);
      expect(decoded.buttons, kButtonA | kButtonB);
      expect(decoded.pressed(kButtonA), isTrue);
      expect(decoded.pressed(kButtonX), isFalse);
      expect(decoded.tiltX, 1.2);
      expect(decoded.tiltY, -0.4);
    });

    test('round-trips handshake messages', () {
      final HelloMessage hello = HelloMessage(
        role: 'controller',
        deviceName: 'Galaxy S10 5G',
      );
      final HelloMessage decodedHello = decodeMessage(hello.encode()) as HelloMessage;
      expect(decodedHello.role, 'controller');
      expect(decodedHello.deviceName, 'Galaxy S10 5G');
      expect(decodedHello.version, kProtocolVersion);

      final HelloAckMessage ack = HelloAckMessage(
        role: 'display',
        deviceName: 'iPhone 15 Pro Max',
      );
      final HelloAckMessage decodedAck = decodeMessage(ack.encode()) as HelloAckMessage;
      expect(decodedAck.deviceName, 'iPhone 15 Pro Max');
      expect(decodedAck.inputRateHz, kInputRateHz);
    });

    test('rejects unknown message types', () {
      expect(() => decodeMessage('{"type":"wat"}'), throwsFormatException);
    });

    test('round-trips game select message', () {
      const GameSelectMessage msg = GameSelectMessage(gameId: 'paddle_blitz');
      final GameSelectMessage decoded = decodeMessage(msg.encode()) as GameSelectMessage;
      expect(decoded.gameId, 'paddle_blitz');
    });
  });
}
