#!/usr/bin/env bash
# Generate native iOS/Android folders and permissions for Dual Phone Console.
# Override bundle/app id with: ORG=com.yourname ./scripts/bootstrap.sh
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

ORG="${ORG:-com.dualphoneconsole}"
APP_NAME="${APP_NAME:-dual_phone_console}"

if ! command -v flutter >/dev/null 2>&1; then
  echo "Flutter SDK not found on PATH. Install it first: https://docs.flutter.dev/get-started/install" >&2
  exit 1
fi
if ! command -v python3 >/dev/null 2>&1; then
  echo "python3 is required to patch platform permissions." >&2
  exit 1
fi

if [[ ! -d ios || ! -d android ]]; then
  flutter create . --platforms=ios,android --org="$ORG" --project-name="$APP_NAME"
else
  echo "ios/ and android/ already exist; skipping flutter create."
fi

# Flutter's default counter-app smoke test does not match this app.
rm -f test/widget_test.dart

python3 scripts/patch_platform_permissions.py "$ROOT"
flutter pub get

cat <<'EOF'

Setup complete. Next:
  1. Connect the iPhone and S10 by USB (or use a macOS CI runner for iOS).
  2. flutter devices
  3. flutter run -d <iphone-id>   -> tap "Start as DISPLAY"
  4. flutter run -d <s10-id>      -> tap "Start as CONTROLLER", enter the host IP
  5. Optional single-phone link test from this machine:
     python3 tools/protocol_sim.py controller --host <display-ip>
EOF
