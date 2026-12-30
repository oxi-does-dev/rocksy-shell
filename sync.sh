#!/usr/bin/env bash
# Снимает рантайм-состояние Rocksy в репозиторий (config/).
# По умолчанию только коммит; отправка — явно: ./sync.sh --push
#
# Исходники (shell/, bin/, gamma/) живут ТОЛЬКО в репозитории, а живые пути
# (~/.config/quickshell/roksi, ~/.config/roksi/gamma, ~/bin/rocksy,
# ~/.local/bin/driftshell-*) — симлинки на них. Их копировать не надо.
# Здесь остаются только живые рантайм-файлы из ~/.config/roksi/, которые
# пишет сам шелл/пользователь: settings.conf, tts.conf, TODO.md и патч.
set -euo pipefail
cd "$(dirname "$0")"

PUSH=0
case "${1:-}" in
    --push) PUSH=1 ;;
    "") ;;
    *) echo "usage: $0 [--push]" >&2; exit 2 ;;
esac

cp "$HOME/.config/roksi/settings.conf" \
   "$HOME/.config/roksi/tts.conf" \
   "$HOME/.config/roksi/TODO.md" \
   "$HOME/.config/roksi/quickshell-rocksy-local.patch" \
   config/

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
