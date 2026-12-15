#!/bin/bash
# Pacer build helper.
# Performs ONLY these fixed actions when a request file appears in .build/:
#   .build/request-build    -> xcodebuild (Release) into ./DerivedData, log to .build/build.log
#   .build/request-launch   -> quit and relaunch the freshly built app
#   .build/request-install  -> copy the built app to /Applications and launch it
# It never reads commands from those files. Press Ctrl-C to stop.
cd "$(dirname "$0")/.." || exit 1
mkdir -p .build
APP="DerivedData/Build/Products/Release/Pacer.app"
{ sw_vers; echo; xcodebuild -version; echo; xcrun --show-sdk-version; echo; \
  security find-identity -v -p codesigning | sed -E 's/^ *[0-9]+\) [0-9A-F]+ //'; echo; \
  echo "TEAM_IDS:"; security find-certificate -a -c "Apple Development" -p 2>/dev/null \
    | awk '/BEGIN CERT/{c=""} {c=c $0 "\n"} /END CERT/{printf "%s", c | "openssl x509 -noout -subject"; close("openssl x509 -noout -subject")}' \
    | grep -oE 'OU ?= ?[A-Z0-9]{10}' | sort -u; } > .build/env.txt 2>&1
echo "Pacer build helper is running in $(pwd). Leave this window open; press Ctrl-C to stop."
while true; do
  if [ -f .build/request-build ]; then
    rm -f .build/request-build
    echo "[$(date +%H:%M:%S)] Building…"
    echo running > .build/status
    xcodebuild -project ClaudePulse.xcodeproj -scheme ClaudePulse -configuration Release \
      -derivedDataPath DerivedData -allowProvisioningUpdates build > .build/build.log 2>&1
    code=$?
    echo "exit=$code $(date +%s)" > .build/status
    grep -E "error:|BUILD (SUCCEEDED|FAILED)" .build/build.log | tail -5
  fi
  if [ -f .build/request-launch ]; then
    rm -f .build/request-launch
    echo "[$(date +%H:%M:%S)] Relaunching Pacer"
    pkill -x "Pacer"; sleep 1
    open "$APP" && echo "launched $(date +%s)" > .build/launch-status
  fi
  if [ -f .build/request-install ]; then
    rm -f .build/request-install
    echo "[$(date +%H:%M:%S)] Installing to /Applications"
    pkill -x "Pacer"; sleep 1
    rm -rf "/Applications/Pacer.app" && ditto "$APP" "/Applications/Pacer.app" \
      && open "/Applications/Pacer.app" && echo "installed $(date +%s)" > .build/install-status
  fi
  sleep 2
done
