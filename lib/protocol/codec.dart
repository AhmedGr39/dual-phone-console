import 'dart:convert';
import 'dart:typed_data';

import '../config.dart';

/// 4-byte big-endian length prefix + UTF-8 JSON payload.
/// Works over TCP stream chunks of arbitrary size.
class FrameCodec {
  FrameCodec({this.maxFrameBytes = kMaxFrameBytes});

  final int maxFrameBytes;
  final List<int> _buffer = <int>[];

  Uint8List encode(String json) {
    final List<int> payload = utf8.encode(json);
    if (payload.length > maxFrameBytes) {
      throw ArgumentError('Frame too large: ${payload.length} bytes');
    }
    final Uint8List frame = Uint8List(4 + payload.length);
    ByteData.sublistView(frame).setUint32(0, payload.length, Endian.big);
    frame.setRange(4, frame.length, payload);
    return frame;
  }

  /// Returns zero or more complete JSON messages decoded from [chunk].
  List<String> decode(List<int> chunk) {
    _buffer.addAll(chunk);
    final List<String> frames = <String>[];
    while (_buffer.length >= 4) {
      final int length = ByteData.sublistView(
        Uint8List.fromList(_buffer.sublist(0, 4)),
      ).getUint32(0, Endian.big);
      if (length > maxFrameBytes) {
        _buffer.clear();
        throw const FormatException('Incoming frame exceeds maxFrameBytes');
      }
      if (_buffer.length < 4 + length) break;
      frames.add(utf8.decode(_buffer.sublist(4, 4 + length)));
      _buffer.removeRange(0, 4 + length);
    }
    return frames;
  }

  void clear() => _buffer.clear();
}
