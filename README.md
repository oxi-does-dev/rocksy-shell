# Rocksy Shell

Рабочий стол для Wayland: панель, лаунчер, календарь, буфер обмена, эмодзи,
настройки и рисовалка на Quickshell (Qt Quick), плюс управляющий скрипт
`rocksy` и вспомогательный `roksi-gamma` (управление гаммой через
wlr-gamma-control).

Композитор — [oxiDE](../oxide) (Oxide/Rocksy-интеграция).

## Что где лежит локально

| В репозитории | Живой путь |
|---|---|
| `shell/shell.qml` | `~/.config/quickshell/roksi/shell.qml` |
| `shell/README.md` | `~/.config/quickshell/roksi/README.md` |
| `bin/rocksy` | `~/bin/rocksy` |
| `config/settings.conf` | `~/.config/roksi/settings.conf` |
| `config/TODO.md` | `~/.config/roksi/TODO.md` |
| `config/quickshell-rocksy-local.patch` | `~/.config/roksi/quickshell-rocksy-local.patch` |
| `config/README.md` | `~/.config/roksi/README.md` |
| `gamma/*` | `~/.config/roksi/gamma/*` |

Не бэкапится намеренно: история буфера обмена
(`~/.local/share/roksi/clipboard/db`) — там пароли и токены.

## Синхронизация

```sh
./sync.sh          # скопировать живое состояние сюда и запушить
```

Скрипт только читает живые файлы и пишет в репозиторий — обратной
перезаписи нет.
