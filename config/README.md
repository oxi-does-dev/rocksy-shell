# Rocksy Shell — заметки

## Буфер обмена и пароли
История буфера (`Super+V`, БД `~/.local/share/roksi/clipboard/db`)
пишет ВСЁ, что попадает в clipboard — включая пароли из менеджеров
паролей и токены. Это осознанный компромисс (как у всех clipboard
менеджеров). Что делать:
- не копировать секреты при открытом вотчере — или чистить запись
  (`cliphist -db-path ~/.local/share/roksi/clipboard/db delete-query ...`);
- БД можно снести целиком: `rm ~/.local/share/roksi/clipboard/db`
  (вотчер создаст пустую).

## Сигналы (driftwm → шелл)
Глобальные хоткеи живут в driftwm и дёргают шелл через файл
`~/.cache/roksi/signals.log` (`driftshell-signal <слово>`), потому что
QtQuick Shortcut работает только в фокусе. Панели:
launcher, calendar, clipboard, emoji, settings, color, drawcolor,
drawclear. Рисовалка — холдом Super+G / Super+Alt+G через driftshell-hold
(evdev), очистка — Super+Shift+G.

## Перезапуск
Только через `rocksy stop/reload/--force` — ручной `pkill` плодит
сирот (subscribe+jq переезжают на init). Чистка сирот — `clean_orphans`
в `bin/rocksy`, только когда шелл мёртв.

## Монитор: выключение и возврат
При выключении питания монитора (не DPMS, а реальный hotplug) driftwm убивает
`wl_output` и рассылает layer-поверхностям `closed`. Qt создаёт placeholder
screen, а upstream Quickshell закрывает `PanelWindow` навсегда — бар и обои
после включения монитора не возвращались.

В локальной сборке Quickshell (`~/src/quickshell-build`) это поправлено:
`WlrLayershell` запоминает, что панель была видима, и пересоздаёт её, когда
появляется реальный выход (`screenAdded`/`screenRemoved`). Панели, скрытые
пользователем, не трогаются. Правка в
`src/wayland/wlr_layershell/{surface.cpp,wlr_layershell.cpp,wlr_layershell.hpp}`;
резервная копия диффа — `~/.config/roksi/quickshell-rocksy-local.patch`.
После пересборки Quickshell: `rocksy reload`; при hotplug в
`~/.cache/roksi/shell.log` должны быть строки
`Layer surface ... closed by the compositor` и `Restoring layer surface ...`.

## Настройки
`~/.config/roksi/settings.conf` (KEY=0/1), панель — `rocksy settings`.
