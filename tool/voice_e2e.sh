#!/usr/bin/env bash
# End-to-end voice test with Apple's real speech recognizer on the iOS simulator.
#
#   tool/voice_e2e.sh [simulator-udid]
#
# The integration test (app/integration_test/voice_e2e_test.dart) opens the microphone and prints
# `E2E_SAY_NOW:<phrase>`. This script speaks that phrase through the Mac speakers with `say`;
# the simulator records from the Mac microphone, so the real recognizer hears it.
#
# Needs: a booted simulator and the Mac's built-in mic and speakers (not headphones).
# The app stays installed after the run (--no-uninstall), so iOS remembers the Speech Recognition
# permission. On the very first run iOS asks for it: tap Allow in the Simulator once.
set -euo pipefail
cd "$(dirname "$0")/../app"

DEVICE="${1:-$(xcrun simctl list devices booted | grep -oE '[0-9A-F]{8}-([0-9A-F]{4}-){3}[0-9A-F]{12}' | head -1)}"
if [[ -z "$DEVICE" ]]; then
  echo "Boot an iOS simulator first (open -a Simulator)." >&2
  exit 1
fi
xcrun simctl privacy "$DEVICE" grant microphone com.chattytestovoe.chatty >/dev/null 2>&1 || true

echo "Running the voice E2E test on $DEVICE — the Mac will speak a few phrases out loud."
set +e
flutter test integration_test/voice_e2e_test.dart -d "$DEVICE" --no-uninstall 2>&1 | while IFS= read -r line; do
  echo "$line"
  if [[ "$line" == *"E2E_ALLOW_SPEECH"* ]]; then
    echo ">>> iOS is asking for Speech Recognition: tap Allow in the Simulator (only needed once)."
  fi
  if [[ "$line" == *"E2E_SAY_NOW:"* ]]; then
    phrase="${line##*E2E_SAY_NOW:}"
    (sleep 0.7; say -v Samantha -r 165 "$phrase") &
  fi
done
status=${PIPESTATUS[0]}
exit "$status"
