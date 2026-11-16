#!/usr/bin/env bash
# Копирует живое состояние Rocksy Shell в репозиторий и пушит.
set -euo pipefail
cd "$(dirname "$0")"

cp "$HOME/.config/quickshell/roksi/shell.qml" shell/
cp "$HOME/.config/quickshell/roksi/README.md" shell/README.md
cp "$HOME/bin/rocksy" bin/rocksy
cp "$HOME/.config/roksi/settings.conf" \
   "$HOME/.config/roksi/TODO.md" \
   "$HOME/.config/roksi/quickshell-rocksy-local.patch" \
   "$HOME/.config/roksi/README.md" config/
mkdir -p gamma
cp "$HOME"/.config/roksi/gamma/* gamma/

git add -A
if git diff --cached --quiet; then
  echo "rocksy-shell: без изменений"
  exit 0
fi
git commit -m "sync: $(date '+%Y-%m-%d %H:%M')"
git push
