# Wire protocol (v1)

## Transport
- **TCP**, port `45678`, `TCP_NODELAY` enabled.
- **Framing:** 4-byte big-endian unsigned length followed by UTF-8 JSON. Max frame: 64 KiB.
- **Roles:** Display phone = TCP server (host), Controller phone = TCP client.
  The client reconnects every 2 seconds after a drop.
- **Discovery:** UDP broadcast on port `45679`:
  - Controller → `{"type":"discover"}` to `255.255.255.255:45679` every 2s.
  - Display → `{"type":"beacon","version":1,"name":"...","device":"...","tcpPort":45678}`
    both in reply to `discover` (unicast) and broadcast every 2s.
  - Manual IP entry on the controller is always supported as fallback.
- **Heartbeat:** Both sides send `ping` every 1s; no `pong` for 3s closes the link.
  Display drops input older than 500ms to neutral for safety.

## Messages

All messages are JSON objects with a `type` field.

| Message | Direction | Fields |
|---|---|---|
| `hello` | controller → display | `version`, `role`, `device` |
| `hello_ack` | display → controller | `version`, `accepted`, `role`, `device`, `inputRateHz` |
| `input` | controller → display | `seq`, `t` (epoch ms), `sx`, `sy` (-1..1), `b` (bitmask), optional `tx`, `ty` (tilt m/s²) |
| `ping` / `pong` | both | `t` (epoch ms) |
| `state` | display → controller | `score`, `lives`, `status` |
| `error` | both | `code`, `message` |

### Button bitmask (`b`)
| Bit | Button | In demo game |
|---|---|---|
| `1 << 0` | A | Fire |
| `1 << 1` | B | Dash |
| `1 << 2` | X | - |
| `1 << 3` | Y | - |
| `1 << 4..7` | D-pad up/down/left/right | - |
| `1 << 8` | START | Restart after game over |
| `1 << 9` | SELECT | - |

Example input packet (~80 bytes):
```json
{"type":"input","seq":1234,"t":1710000000123,"sx":0.42,"sy":-0.85,"b":1}
```

The controller sends at 60 Hz plus an immediate packet on every button press/release.
The display uses the newest packet each frame; packets are not buffered (freshness beats
queueing for real-time control).

## Reference implementation
`tools/protocol_sim.py` implements the same framing and handshake in Python:
```bash
python3 tools/protocol_sim.py selftest
python3 tools/protocol_sim.py controller --host <display-ip>
```
