#!/bin/sh
# Gera as imagens do README (docs/en e docs/pt) com dados inventados, numa pasta pessoal de demonstração.
# Não toca na configuração verdadeira nem captura o ecrã: a app desenha os ecrãs fora da área visível.
set -e
cd "$(dirname "$0")/.."
TMP="$(mktemp -d)"; DM="$TMP/home"; APP="$TMP/AI Folder.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$TMP/AppIcon.iconset"

# app num pacote (para ter o ícone)
swift Sources/icone.swift "$TMP/icone.png"
for t in 16 32 128 256 512; do
  sips -z $t $t "$TMP/icone.png" --out "$TMP/AppIcon.iconset/icon_${t}x${t}.png" >/dev/null
  t2=$((t*2)); sips -z $t2 $t2 "$TMP/icone.png" --out "$TMP/AppIcon.iconset/icon_${t}x${t}@2x.png" >/dev/null
done
iconutil -c icns "$TMP/AppIcon.iconset" -o "$APP/Contents/Resources/AppIcon.icns"
swiftc -O -parse-as-library Sources/main.swift -o "$APP/Contents/MacOS/AIFolder"
cat > "$APP/Contents/Info.plist" <<PL
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>io.github.pedrocasss.ai-folder.imagens</string>
<key>CFBundleExecutable</key><string>AIFolder</string><key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundlePackageType</key><string>APPL</string><key>LSUIElement</key><true/>
</dict></plist>
PL

# dados de demonstração
mkdir -p "$DM/.ai-folder/perfis/work" "$DM/.local/bin" "$DM/.claude" "$DM/.codex" "$DM/.grok"
for p in api website data-lab scripts notes; do mkdir -p "$DM/Projects/$p"; done
for b in claude codex gemini grok muse; do printf '#!/bin/sh\n' > "$DM/.local/bin/$b"; chmod +x "$DM/.local/bin/$b"; done
echo '{"oauthAccount":{"emailAddress":"me@example.com"}}' > "$DM/.claude.json"
echo '{"oauthAccount":{"emailAddress":"work@example.com"}}' > "$DM/.ai-folder/perfis/work/.claude.json"
echo '{}' > "$DM/.codex/auth.json"; echo '{}' > "$DM/.grok/auth.json"

config() {  # $1 nome pessoal, $2 nome trabalho
  H="$DM"; P="$DM/Projects"
  cat > "$DM/.ai-folder/config.json" <<JS
{"perfis":[
 {"id":"principal-claude","nome":"$1","cor":"#5B5BD6","agente":"claude","pastaConfig":"$H/.claude","modelo":"","navegador":"copiar"},
 {"id":"work","nome":"$2","cor":"#1A9B6B","agente":"claude","pastaConfig":"$H/.ai-folder/perfis/work","modelo":"opus","navegador":"copiar"},
 {"id":"principal-codex","nome":"$1","cor":"#F76B15","agente":"codex","pastaConfig":"$H/.codex","modelo":"","navegador":"copiar"},
 {"id":"principal-grok","nome":"$1","cor":"#0090FF","agente":"grok","pastaConfig":"$H/.grok","modelo":"","navegador":"copiar"}],
"regras":[
 {"pasta":"$P/api","agente":"claude","perfil":"work","modelo":""},
 {"pasta":"$P/website","agente":"codex","perfil":"","modelo":"gpt-5.5"},
 {"pasta":"$P/data-lab","agente":"grok","perfil":"","modelo":"grok-build"},
 {"pasta":"$P/notes","agente":"claude","perfil":"","modelo":"haiku"}],
"agentesPasta":[{"pasta":"$P/api","agente":"claude"},{"pasta":"$P/website","agente":"codex"},{"pasta":"$P/data-lab","agente":"grok"}],
"raizes":["$P"],"padroes":{"claude":"principal-claude","codex":"principal-codex","grok":"principal-grok"},
"agentePadrao":"claude","atalho":"ai","agentesProprios":[]}
JS
}

for L in en pt; do
  if [ $L = pt ]; then config Pessoal Trabalho; else config Personal Work; fi
  HOME="$DM" PATH="$DM/.local/bin:/usr/bin:/bin" AI_FOLDER_HOME="$DM" AI_FOLDER_LANG=$L AI_FOLDER_FOTOS="$PWD/docs/$L" "$APP/Contents/MacOS/AIFolder"
done
rm -rf "$TMP"
ls docs/en docs/pt
