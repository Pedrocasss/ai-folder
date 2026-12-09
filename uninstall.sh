#!/bin/sh
# Remove a app e o porteiro. As pastas de configuração dos perfis (~/.ai-folder/perfis) ficam, a não ser que passes --tudo.
pkill -x AIFolder 2>/dev/null || true
rm -rf "$HOME/Applications/AI Folder.app" "$HOME/.ai-folder/bin"
for rc in "$HOME/.zshrc" "$HOME/.bashrc"; do [ -f "$rc" ] && sed -i '' '/# AI Folder$/d' "$rc"; done
if [ "$1" = "--tudo" ]; then
  rm -rf "$HOME/.ai-folder"
fi
echo "AI Folder removido."
