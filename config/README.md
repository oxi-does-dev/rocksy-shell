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

БД намеренно не бэкапится. Временные файлы `driftshell-clip` и скриншот
`driftshell-pixel` живут в `$XDG_RUNTIME_DIR/roksi{,-pick}` с правами 0700,
а не в общем `/tmp`; превью старше часа подчищаются сами.

## Сигналы (композитор → шелл)
Глобальные хоткеи живут в driftwm и дёргают шелл через файл
`~/.cache/roksi/signals.log` (`driftshell-signal <слово>`), потому что
QtQuick Shortcut работает только в фокусе. Слова:
`launcher`, `clipboard`, `ai`, `calendar`, `settings`, `emoji`, `color`,
`dash`, `player`, `volume`, `wallpaper`, `lock`, `voice`,
`drawtoggle`, `drawerase`, `drawclear`, `drawcolor`.

Рисовалка — режим-тоггл (не удержание): `Super+G` включает/выключает,
`Super+Alt+G` — ластик, `Super+Ctrl+G` — цвет, `Super+Shift+G` — стереть
холст. Штрих, начатый на окне, едет вместе с окном; на пустом холсте —
привязан к холсту. Демон `driftshell-hold` больше не нужен.

## TTS
`~/.config/roksi/tts.conf`:
`TTS_ENGINE=silero|piper|espeak`, `TTS_VOICE=xenia|baya|...`. Читает
`~/.local/bin/vox-say`; шелл вызывает его после ответа AI, если включено
озвучивание. Захват микрофона — `vox-capture`.

## Перезапуск
Только через `rocksy stop/reload/--force` — ручной `pkill` плодит
сирот (subscribe+jq переезжают на init). Чистка сирот — `clean_orphans`
в `bin/rocksy`, только когда шелл мёртв. `rocksy` убивает только процесс
своего конфига (`-p .../roksi/shell.qml`), чужие quickshell не трогает.

## Монитор: выключение и возврат
При выключении питания монитора (не DPMS, а реальный hotplug) driftwm убивает
`wl_output` и рассылает layer-поверхностям `closed`. Qt создаёт placeholder
screen, а upstream Quickshell закрывает `PanelWindow` навсегда — бар и обои
после включения монитора не возвращались.

В локальной сборке Quickshell (`~/src/quickshell-build`) это поправлено:
`WlrLayershell` запоминает, что панель была видима, и пересоздаёт её, когда
появляется реальный выход (`screenAdded`/`screenRemoved`). Панели, скрытые
пользователем, не трогаются. Правка в
`src/wayland/wlr_layershell/{surface.cpp,surface.hpp,wlr_layershell.cpp,wlr_layershell.hpp}`;
резервная копия диффа — `~/.config/roksi/quickshell-rocksy-local.patch`.
После пересборки Quickshell: `rocksy reload`; при hotplug в
`~/.cache/roksi/shell.log` должны быть строки
`Layer surface ... closed by the compositor` и `Restoring layer surface ...`.

## Настройки
`~/.config/roksi/settings.conf` (KEY=0/1), панель — `rocksy settings`.
Гамма монитора: `rocksy gamma 25` (обёртка над `roksi-gamma --set 25`),
`rocksy gamma +5`/`-5` — относительно, `rocksy gamma` — показать текущую.
100 = без изменений, значение хранится в `~/.cache/roksi/gamma`; шелл
поднимает демон при первом изменении. Текущая гамма видна в `rocksy status`.
