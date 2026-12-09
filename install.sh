#!/bin/sh
# Compila e instala o AI Folder (janela + barra de menu), o ícone, os porteiros (claude, codex, gemini e o atalho) e o arranque automático.
set -e
cd "$(dirname "$0")"
APP="$HOME/Applications/AI Folder.app"
BASE="$HOME/.ai-folder"
TMP="$(mktemp -d)"
command -v swiftc >/dev/null || { echo "Falta o Swift: instala as Command Line Tools (xcode-select --install)."; exit 1; }
[ -x "$HOME/.local/bin/claude" ] || echo "Aviso: não encontrei o Claude Code em ~/.local/bin/claude (define AI_FOLDER_CLAUDE com o caminho certo)."
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$BASE/bin"

echo "· ícone"
swift Sources/icone.swift "$TMP/icone.png"
mkdir -p "$TMP/AppIcon.iconset"
for t in 16 32 128 256 512; do
  sips -z $t $t "$TMP/icone.png" --out "$TMP/AppIcon.iconset/icon_${t}x${t}.png" >/dev/null
  t2=$((t*2)); sips -z $t2 $t2 "$TMP/icone.png" --out "$TMP/AppIcon.iconset/icon_${t}x${t}@2x.png" >/dev/null
done
iconutil -c icns "$TMP/AppIcon.iconset" -o "$APP/Contents/Resources/AppIcon.icns"

echo "· app"
swiftc -O -parse-as-library Sources/main.swift -o "$APP/Contents/MacOS/AIFolder" 2>"$TMP/build.log" || { cat "$TMP/build.log"; exit 1; }
cat > "$APP/Contents/Info.plist" <<PL
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>AI Folder</string>
<key>CFBundleDisplayName</key><string>AI Folder</string>
<key>CFBundleIdentifier</key><string>io.github.pedrocasss.ai-folder</string>
<key>CFBundleExecutable</key><string>AIFolder</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.1.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PL
codesign --force --sign - --identifier io.github.pedrocasss.ai-folder "$APP"
touch "$APP"

echo "· porteiro"
cp bin/ai-folder-run bin/claude bin/codex bin/gemini bin/open-login "$BASE/bin/"
chmod +x "$BASE/bin/ai-folder-run" "$BASE/bin/claude" "$BASE/bin/codex" "$BASE/bin/gemini" "$BASE/bin/open-login"
LINHA='export PATH="$HOME/.ai-folder/bin:$PATH"   # AI Folder'
for rc in "$HOME/.zshrc" "$HOME/.bashrc"; do
  [ -f "$rc" ] || [ "$rc" = "$HOME/.zshrc" ] || continue
  grep -q '.ai-folder/bin' "$rc" 2>/dev/null || printf '\n%s\n' "$LINHA" >> "$rc"
done
rm -rf "$TMP"

pkill -x AIFolder 2>/dev/null || true
sleep 1
open "$APP"
echo "Instalado: $APP"
echo "Abre um terminal novo para o comando \`claude\` passar a usar o AI Folder."
