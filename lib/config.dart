/// Shared networking constants for both phones.
const int kTcpPort = 45678;
const int kUdpPort = 45679;
const int kProtocolVersion = 1;
const int kMaxFrameBytes = 64 * 1024;

const Duration kHeartbeatInterval = Duration(seconds: 1);
const Duration kConnectionTimeout = Duration(seconds: 3);
const Duration kReconnectInterval = Duration(seconds: 2);
const Duration kDiscoveryInterval = Duration(seconds: 2);
const Duration kDiscoveryStaleAfter = Duration(seconds: 6);

/// Controller sends input at this rate, plus immediately on any button edge.
const int kInputRateHz = 60;

/// Display ignores input older than this (safety on disconnect).
const Duration kInputStaleAfter = Duration(milliseconds: 500);
