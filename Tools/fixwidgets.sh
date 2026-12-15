#!/bin/bash
# Makes macOS use the widget from /Applications/Pacer.app and restarts the widget process.
cd "$(dirname "$0")/.." || exit 1
DD="DerivedData/Build/Products/Release/Pacer.app"
LSREG=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
# 1. Unregister the build copy so only the installed app provides the widget
pluginkit -r "$DD/Contents/PlugIns/ClaudePulseWidget.appex" 2>/dev/null
"$LSREG" -u "$DD" 2>/dev/null
# 2. Register the installed copy
"$LSREG" -f "/Applications/Pacer.app"
pluginkit -a "/Applications/Pacer.app/Contents/PlugIns/ClaudePulseWidget.appex"
# 3. Stop the old widget process (macOS restarts it with the new code)
killall ClaudePulseWidget 2>/dev/null
# 4. Diagnostics for Claude (no personal data)
{ echo "== registered widget copies"; pluginkit -mAvvv -i com.yahesh.claudepulse.widget 2>&1 | grep -E "Path|Version|com.yahesh"
  echo "== recent crash reports"; ls -t ~/Library/Logs/DiagnosticReports 2>/dev/null | grep -i -m5 -E "pulse|widget"
  echo "== widget log (last 5 min)"; log show --last 5m --style compact --predicate 'process == "ClaudePulseWidget" OR (process == "chronod" AND eventMessage CONTAINS[c] "claudepulse")' 2>/dev/null | tail -40
} > .build/diag.txt
echo "Done. Now remove the Pacer widgets from the desktop and add them again."
