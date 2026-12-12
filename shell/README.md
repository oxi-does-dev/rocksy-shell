# Rocksy Shell

Оболочка для **driftwm** (и oxide) на Quickshell: верхний бар с треем, док
окон, лаунчер, календарь, буфер обмена, эмодзи, настройки, AI-панель,
рисовалка и OSD громкости.

```
~/.config/quickshell/roksi/shell.qml   весь QML (один файл)
~/.local/bin/driftshell-line           метрики, раз в секунду
~/.local/bin/driftshell-state          окна/камера/раскладка/активное пространство (wm-msg subscribe)
~/.local/bin/driftshell-apps           список .desktop для лаунчера
~/.local/bin/driftshell-signal         файловый IPC от биндов композитора
~/.local/bin/driftshell-clip           мост к cliphist (list/copy/show/thumbs)
~/.local/bin/driftshell-pixel          пикер цвета (cap/serve/get/hex/hsv)
~/.local/bin/driftshell-shot           скриншот области (slurp + grim)
~/.local/bin/driftshell-record         старт/стоп записи (wf-recorder)
~/.local/bin/driftshell-recent         недавние приложения для лаунчера
~/.local/bin/wm-msg                    команда oxide или driftwm по сокету
```

## Клавиши

Все глобальные бинды живут в `~/.config/driftwm/config.toml`: QtQuick
Shortcut срабатывает только в фокусе, а панели layer-shell фокус не получают.
Композитор дёргает `driftshell-signal <слово>`, шелл читает
`~/.cache/roksi/signals.log` через `tail -F` + `SplitParser`.

| Комбо | Действие |
|---|---|
| `SUPER` (tap), `SUPER+D` | лаунчер с поиском |
| `SUPER+V` | история буфера |
| `SUPER+A` | AI-панель |
| `SUPER+SHIFT+S` | скриншот области |
| `SUPER+SHIFT+C` | пикер цвета (`rocksy-picker`) |
| `SUPER+G` | режим рисования вкл/выкл |
| `SUPER+ALT+G` | ластик вкл/выкл |
| `SUPER+CTRL+G` | цвет пера |
| `SUPER+SHIFT+G` | стереть весь холст |
| `SUPER+SHIFT+R`, `SUPER+ALT+R` | запись экрана вкл/выкл |
| `SUPER+L` | блокировка (swaylock) |

Те же панели можно открыть из терминала: `rocksy calendar`, `rocksy dash`,
`rocksy player`, `rocksy volume`, `rocksy wallpaper`, `rocksy lock`;
гамма монитора — `rocksy gamma [N|+N|-N]`.

Escape внутри панелей не работает по той же причине — панели не получают
клавиатурный фокус. Закрытие: Enter, клик по пункту или мимо панели.

## Потоки данных

- `driftshell-line` — одна строка в секунду: CPU, память, сеть, громкость,
  mute, запись, температуры, RAM, композитор, модель CPU. QML разбирает её
  сразу в `SplitParser.onRead`, без накопления буфера.
- `driftshell-state` — JSON-строки от `wm-msg subscribe --json`: окна, камера,
  зум, раскладка. Заголовок активного окна приходит оттуда же.
- `driftshell-apps` — список `.desktop` для лаунчера (кэшируется при старте).
- `signals.log` — команды от биндов: `launcher`, `clipboard`, `ai`,
  `drawtoggle`, `drawerase`, `drawclear`, `drawcolor` и т.д.

Если `driftshell-line` замолчал, сторож в QML перезапускает его; состояние
записи дополнительно сверяется с PID `wf-recorder`, чтобы красная точка не
врала после падения рекордера.

## Запись экрана

`driftshell-record` пишет `~/Videos/rec-<дата>.mp4` через `wf-recorder`
(только видео). Стоп — SIGINT, чтобы mp4 финализировался; если процесс не
ответил, дальше SIGTERM/SIGKILL. PID проверяется вместе с `comm`, поэтому
переиспользованный номер не убьёт чужой процесс. Состояние —
`~/.cache/roksi/recording` и `recorder.pid`.

## Буфер обмена и приватность

БД `~/.local/share/roksi/clipboard/db` намеренно **не** бэкапится: там
пароли, токены и личные фото. Временные файлы декодирования и скриншот
пикера лежат в `$XDG_RUNTIME_DIR/roksi*` с правами 0700, а не в общем `/tmp`.
Превью старше часа подчищаются при следующем `show`.

## Проверка

```bash
rocksy check          # офлайн-разбор QML (offscreen, без layer-shell)
rocksy status         # шелл, лог, хелперы, clipd, gamma
qmllint ~/.config/quickshell/roksi/shell.qml
driftwm --check-config
```

`rocksy check` останавливается на `No PanelWindow backend loaded` — это
успех: QML разобран целиком, у offscreen просто нет layer-shell.

## Quickshell

Шелл запускается локальной сборкой `~/src/quickshell-build/build/src/quickshell`
(0.3.2), а не пакетом из репозитория. Причина — патч hotplug монитора:
upstream закрывает `PanelWindow` навсегда, когда выход исчезает; локальная
правка пересоздаёт панель при появлении реального выхода. Дифф лежит в
`~/.config/roksi/quickshell-rocksy-local.patch`.

После обновления Qt пересобрать:

```bash
ninja -C ~/src/quickshell-build/build
rocksy reload
```

Если `quickshell --version` предупреждает «system has updated … without
rebuilding», значит бинарь собран под другую Qt — пересборка обязательна.

## Запуск

В `driftwm/config.toml` в `autostart` прописан `rocksy reload`: он гасит
остатки прошлого шелла, чистит сирот и поднимает новый фоном с логом в
`~/.cache/roksi/shell.log`. Вручную:

```bash
rocksy            # запустить, если ещё не запущен
rocksy reload     # перезапустить
rocksy stop       # остановить
rocksy log 50     # хвост лога
```
