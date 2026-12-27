#!/bin/bash
cd "$(dirname "$0")"
if ! xcode-select -p >/dev/null 2>&1; then xcode-select --install; echo "Установи инструменты и запусти ещё раз."; exit 1; fi
if ! swift build -c release 2>&1 | tee build_log.txt; [ "${PIPESTATUS[0]}" -ne 0 ]; then
  pbcopy < build_log.txt; echo "ОШИБКА. Лог скопирован, вставь его в чат (Cmd+V)."; exit 1
fi
APP=SmileBuddy.app
rm -rf "$APP"; mkdir -p "$APP/Contents/MacOS"
cp "$(swift build -c release --show-bin-path)/SmileBuddy" "$APP/Contents/MacOS/"
cat > "$APP/Contents/Info.plist" <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>SmileBuddy</string>
<key>CFBundleIdentifier</key><string>local.smilebuddy.app</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>LSUIElement</key><true/>
</dict></plist>
P
codesign --force -s - "$APP"
# Копия для автозапуска
mkdir -p "$HOME/Applications" "$HOME/Library/LaunchAgents"
pkill -x SmileBuddy; sleep 1
rm -rf "$HOME/Applications/$APP"; cp -R "$APP" "$HOME/Applications/"
cat > "$HOME/Library/LaunchAgents/local.smilebuddy.plist" <<P
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>Label</key><string>local.smilebuddy</string>
<key>ProgramArguments</key><array><string>/usr/bin/open</string><string>$HOME/Applications/$APP</string></array>
<key>RunAtLoad</key><true/>
</dict></plist>
P
open "$HOME/Applications/$APP"
echo "Готово! SmileBuddy.app лежит в этой папке, автозапуск включён."
