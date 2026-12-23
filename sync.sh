#!/usr/bin/env bash
# Копирует живое состояние Rocksy Shell в репозиторий.
# По умолчанию только коммит; отправка — явно: ./sync.sh --push
set -euo pipefail
cd "$(dirname "$0")"

PUSH=0
case "${1:-}" in
    --push) PUSH=1 ;;
    "") ;;
    *) echo "usage: $0 [--push]" >&2; exit 2 ;;
esac

cp "$HOME/.config/quickshell/roksi/shell.qml" shell/
# WorkspaceStrip.qml — компонент полосы воркспейсов, без него shell.qml
# из репозитория не собирается (раньше жил только в живом конфиге).
cp "$HOME/.config/quickshell/roksi/WorkspaceStrip.qml" shell/
cp "$HOME/.config/quickshell/roksi/emoji-data.js" shell/
cp "$HOME/.config/quickshell/roksi/README.md" shell/README.md
cp "$HOME/bin/rocksy" bin/rocksy

# Хелперы — часть шелла: без них не работают панель, буфер, запись и
# пикер цвета. Копируем только живые файлы, без .bak-хвостов.
mkdir -p bin
for h in driftshell-apps driftshell-clip driftshell-line driftshell-pixel \
         driftshell-recent driftshell-record driftshell-shot \
         driftshell-signal driftshell-state wm-msg; do
    [ -f "$HOME/.local/bin/$h" ] || { echo "нет хелпера: $h" >&2; exit 1; }
    cp "$HOME/.local/bin/$h" bin/
done

cp "$HOME/.config/roksi/settings.conf" \
   "$HOME/.config/roksi/tts.conf" \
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
if [ "$PUSH" -eq 1 ]; then
  git push
else
  echo "rocksy-shell: коммит создан; push — ./sync.sh --push"
fi
