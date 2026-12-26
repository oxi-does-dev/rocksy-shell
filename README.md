# Rocksy Shell

Рабочий стол для Wayland: панель с треем, лаунчер, календарь, буфер обмена,
эмодзи, настройки, AI-панель, рисовалка и управление гаммой на Quickshell
(Qt Quick), плюс управляющий скрипт `rocksy`.

Композитор — **driftwm** 0.19; `wm-msg` умеет говорить и с **oxide**, если
его сокет есть в сессии. Оболочка не привязана к одному из них.

## Состав

- `shell/shell.qml` — весь QML одним файлом (бар, обои, лаунчер, панели,
  рисовалка, трей, OSD).
- `bin/rocksy` — запуск/остановка/перезапуск, `status`, `check`, `log`.
- `bin/driftshell-*` — хелперы: метрики, состояние окон, сигналы, буфер,
  пикер цвета, скриншот, запись, недавние приложения.
- `bin/wm-msg` — команда композитору (oxide или driftwm по сокету сессии).
- `config/` — настройки панели, TTS, заметки, дифф локального Quickshell.
- `gamma/` — исходники `roksi-gamma` (яркость через wlr-gamma-control).

## Что где лежит локально

| В репозитории | Живой путь |
|---|---|
| `shell/shell.qml` | `~/.config/quickshell/roksi/shell.qml` |
| `shell/README.md` | `~/.config/quickshell/roksi/README.md` |
| `bin/rocksy` | `~/bin/rocksy` |
| `bin/driftshell-*`, `bin/wm-msg` | `~/.local/bin/` |
| `config/settings.conf` | `~/.config/roksi/settings.conf` |
| `config/tts.conf` | `~/.config/roksi/tts.conf` |
| `config/TODO.md` | `~/.config/roksi/TODO.md` |
| `config/quickshell-rocksy-local.patch` | `~/.config/roksi/quickshell-rocksy-local.patch` |
| `config/README.md` | `~/.config/roksi/README.md` |
| `gamma/*` | `~/.config/roksi/gamma/*` |

Не бэкапится намеренно: история буфера обмена
(`~/.local/share/roksi/clipboard/db`) — там пароли и токены. Сам шелл держит
временные файлы буфера и пикера в `$XDG_RUNTIME_DIR/roksi*` (0700).

## Синхронизация

```sh
./sync.sh          # скопировать живое состояние сюда и закоммитить
./sync.sh --push   # то же + git push
```

Скрипт только читает живые файлы и пишет в репозиторий — обратной
перезаписи нет. Без `--push` ничего не уходит на GitHub.

## Восстановление на новой машине

```sh
git clone https://github.com/oxi-does-dev/rocksy-shell.git
cd rocksy-shell

mkdir -p ~/.config/quickshell/roksi ~/.config/roksi/gamma ~/.local/bin ~/bin
install -m644 shell/shell.qml shell/README.md ~/.config/quickshell/roksi/
install -m755 bin/rocksy ~/bin/
install -m755 bin/driftshell-* bin/wm-msg ~/.local/bin/
install -m644 config/settings.conf config/tts.conf config/README.md \
    config/TODO.md config/quickshell-rocksy-local.patch ~/.config/roksi/
cp gamma/* ~/.config/roksi/gamma/

# roksi-gamma (нужен wayland-client)
cd ~/.config/roksi/gamma
cc -O2 -o ~/.local/bin/roksi-gamma roksi-gamma.c \
   wlr-gamma-control-unstable-v1-protocol.c \
   $(pkg-config --cflags --libs wayland-client) -lm
```

Дальше: локально собрать Quickshell с патчем (см. ниже), прописать
`rocksy reload` в `autostart` driftwm и запустить `rocksy check`.

## Quickshell

Шелл рассчитан на локальную сборку Quickshell 0.3.2 (ветка/ревизия
`4f508be`) из `~/src/quickshell-build`. Патч
`src/wayland/wlr_layershell/{surface.cpp,surface.hpp,wlr_layershell.cpp,wlr_layershell.hpp}`
возвращает панели после hotplug монитора; дифф сохранён в
`config/quickshell-rocksy-local.patch`.

Сборка и перезапуск:

```sh
ninja -C ~/src/quickshell-build/build
rocksy reload
```

Если `quickshell --version` пишет «system has updated … without rebuilding»,
бинарь собран под другую Qt — пересобери перед запуском.

## Проверка

```sh
rocksy check                 # офлайн-разбор QML
rocksy status                # процесс, лог, хелперы, clipd, gamma
qmllint shell/shell.qml
driftwm --check-config
```

## Экосистема Oxi

Стиль — **Nord + No-round**: палитра Nord, радиусы 0. Карта экосистемы и
общие соглашения — в репозитории [oxi](https://github.com/oxi-does-dev/oxi).
Соседние проекты: [oxide](https://github.com/oxi-does-dev/oxide),
[OpenSchool](https://github.com/oxi-does-dev/openschool),
[xiboard](https://github.com/oxi-does-dev/xiboard).
