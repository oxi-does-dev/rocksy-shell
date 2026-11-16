# Rocksy Shell

Оболочка для **driftwm** на quickshell: бар, док окон, лаунчер с поиском, OSD.

```
~/.config/quickshell/roksi/shell.qml    сам шелл
~/.local/bin/driftshell-line            метрики и заголовок, раз в секунду
~/.local/bin/driftshell-state           окна и раскладка driftwm, раз в 2с
~/.local/bin/driftshell-apps            список .desktop для лаунчера
```

## Клавиши

| Комбо | Действие |
|---|---|
| `SUPER+D` | лаунчер с поиском (Enter — запуск, Esc — закрыть) |
| `SUPER+B` | показать/скрыть док |
| клик по окну в доке | сфокусировать (`driftwm msg focus --id N`) |
| наведение на окно в доке | полный заголовок в OSD |

Эти клавиши перехватываются **внутри шелла**, поэтому в `driftwm/config.toml`
они сняты (`"mod+d" = "none"`, `"mod+b" = "none"`) — иначе композитор перехватил бы
их раньше, чем дойдёт до quickshell.

## Что внутри бара

Заголовок активного окна · часы · память · CPU · сеть · **индикатор раскладки**
(`US`/`RU` — видно, что Caps реально переключает) · громкость.

## Чего в шелле нет и почему

| Не работает | Причина |
|---|---|
| Иконки приложений | `IconImage` **отсутствует** в quickshell 0.3.1 (проверено пробой типов). Док рисует глифы Nerd Font по `app_id`. |
| Системный лоток | `SystemTray` **отсутствует** там же. Если нужен трей — оставляем waybar ради одного модуля. |
| Значок в `Exec` | Оставлен как есть: очистка плейсхолдеров `%f`/`%U` иногда ломает команды с кавычками. |

## Особенности этой версии QML

Здесь QML **не поддерживает** `const`/`let` и стрелочные функции — только ES5-стиль
с `var` и `function`. Градиенты заменены на полосы (`LinearGradient` доступен, но
тянет `QtQuick.Shapes`). Разбор данных идёт через `StdioCollector.text` целыми
строками, а не по токенам: в JSON окон и именах приложений есть пробелы.

## Запись экрана

`SUPER+SHIFT+R` — старт/стоп (переключатель `~/.local/bin/driftshell-record`,
пишет `~/Videos/rec-<дата>.mp4` через wf-recorder, только видео). Пока идёт
запись, в баре горит красная точка; клик по ней останавливает. Состояние
читается из `~/.cache/roksi/recording`, в бар прилетает шестым полем
driftshell-line. Остановка идёт через SIGINT, файл финализируется.

## Проверка конфига офлайн

```bash
mkdir -p /tmp/qr && chmod 700 /tmp/qr
QT_QPA_PLATFORM=offscreen XDG_RUNTIME_DIR=/tmp/qr \
  quickshell -p ~/.config/quickshell/roksi/shell.qml
```

Останавливается на `No PanelWindow backend loaded` — это **успех**: значит QML
разобран целиком, а ошибка только в том, что у offscreen нет layer-shell.
Останавливается раньше, с `Expected token` или `X is not a type` — вот это
настоящая ошибка конфига.

## Известный блокер

`quickshell-git` собран под Qt 6.11.2, а в системе Qt 6.12.0. Сам quickshell
предупреждает: *«likely to cause crashes, the package must be rebuilt»*.
До пересборки шелл запускать не стоит:

```bash
sudo pacman -S quickshell-git
```

## Запуск

После пересборки — из шелла: `quickshell -p ~/.config/quickshell/roksi/shell.qml`.
Сейчас в конфиге driftwm автозапуск **не прописан** намеренно: пока пакет не
пересобран, он уронит сессию. Добавлю в `autostart` после пересборки.