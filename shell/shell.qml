// ─────────────────────────────────────────────────────────────────────────
//  Rocksy Shell — конфиг Quickshell для driftwm / oxide
//
//  Состав: обои (слой Background), верхний бар с треем, док окон,
//  лаунчер с поиском, календарь, буфер обмена, эмодзи, настройки,
//  AI-панель, рисовалка и OSD громкости.
//  Палитра — Nord: Polar Night 2E3440/3B4252/434C5E/4C566A,
//  Snow Storm D8DEE9/ECEFF4, Frost 88C0D0.
//
//  Проверено на Quickshell 0.3.2 / Qt 6.12: PanelWindow, IconImage,
//  SystemTray, SplitParser, Process, PopupWindow, слои wlr-layer-shell.
//
//  ВАЖНО про проверку: quickshell можно проверить офлайн командой
//    QT_QPA_PLATFORM=offscreen XDG_RUNTIME_DIR=/tmp/qr quickshell -p <config>
//  Она ловит ошибки типов и синтаксиса, но НЕ проверяет данные в
//  рантайме: PanelWindow на offscreen падает раньше, чем оживает QML.
//  Штатная проверка — `rocksy check` (сам подставляет бинарь и время).
//
//  Потоки данных из ~/.local/bin (все — построчно через SplitParser):
//    driftshell-line  — "cpu mem net vol mute rec ..." раз в секунду
//    driftshell-state — JSON окон/камеры/раскладки (wm-msg subscribe)
//    driftshell-apps  — список .desktop для лаунчера (SUPER+D)
//    IPC `roksi sig <word>` — команды от биндов композитора (driftshell-signal)
// ─────────────────────────────────────────────────────────────────────────

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import Quickshell.Services.SystemTray
import Quickshell.Services.Notifications
import Quickshell.Services.Pam
import Quickshell.Widgets
import Quickshell.Wayland._WlrLayerShell
import Quickshell.Wayland
import "emoji-data.js" as EmojiData

ShellRoot {
    id: root

    // ── палитра ────────────────────────────────────────────────────────────
    readonly property color bg:        "#2E3440"
    readonly property color surface:   "#3B4252"
    readonly property color surfaceHi: "#434C5E"
    readonly property color line:      "#4C566A"
    readonly property color accent:    "#88C0D0"
    readonly property color text:      "#ECEFF4"
    readonly property color muted:     "#D8DEE9"
    readonly property color dim:       "#4C566A"
    readonly property string fontPixel: "Monocraft, Press Start 2P, JetBrainsMono Nerd Font, monospace"
    readonly property string fontMono: "Monocraft, JetBrainsMono Nerd Font, monospace"

    // ── настройки индикатора пространств ──────────────────────────────────
    // Всё оформление полосы собрано здесь; WorkspaceStrip получает готовый
    // style и не знает ни о палитре, ни о путях к командам.
    readonly property var wsBarStyle: ({
        cellWidth: 18,
        cellHeight: 18,
        cellRadius: 0,
        cellSpacing: 3,
        borderWidth: 1,
        hitHeight: 36,
        labelSize: 9,
        labelFamily: root.fontPixel,
        idleTextOpacity: 0.5,
        activeFill: root.accent,
        activeText: root.bg,
        busyFill: root.line,
        busyText: root.text,
        busyBorder: root.line,
        idleText: root.muted,
        idleBorder: root.dim,
        hoverBorder: root.accent
    })
    // Единая точка для клиента wm-msg (oxide или driftwm — по сокету).
    readonly property string wmMsg: "$HOME/.local/bin/wm-msg"

    // ── состояние ──────────────────────────────────────────────────────────
    property string cpu: "—"
    property string mem: "—"
    property string net: ""
    // Железо для дашборда: температуры, загрузка GPU и память в гигабайтах
    property string cpuTemp: "—"
    property string gpuTemp: "—"
    property string gpuUtil: "—"
    property string ramUsed: "—"
    property string ramTotal: "—"
    // из fastfetch-сведений driftshell-line: имя композитора и модель CPU
    property string wm: "—"
    property string cpuName: "—"
    property string title: ""
    property string layout: ""
    property var windows: []          // [{id, app, title, focused, frame, fsize, x, y, w, h}]
    // Камера/зум активного выхода — для рисовалки: штрихи живут в
    // координатах холста и окон, а не экрана.
    property real camX: 0
    property real camY: 0
    property real zoom: 1
    property string winSig: ""        // подпись windows, чтобы не репейнтить зря
    // Кадры кассеты: [{n, count, focused, id, apps, titles}] — бар и дашборд
    property var frames: []
    // oxide: активное рабочее пространство (1-based) и их число. 0 —
    // у композитора нет такой модели (driftwm), бар рисует точки кадров.
    property int wsCurrent: 0
    property int wsCount: 0
    property int stateVerShown: 0
    // Занятость пространств для полосы: { "<номер>": <окон> }.
    property var wsCounts: ({})
    // Обои: список ~/Pictures/wallpapers/*.png и сохранённый выбор
    property var walls: []
    property int wallIdx: -1
    property bool wallsReady: false
    property bool wallPrefReady: false
    property string wallSaved: ""
    property bool launcherOpen: false
    // Режим назначения комбо (Super+Alt+Z → комбо) — индикатор в баре.
    property bool assignOpen: false
    property string vol: "0"
    property int isMuted: 0
    property int recording: 0
    // Программная гамма монитора (яркость через таблицу гаммы driftwm).
    // 100 — без изменений, 25 — четверть яркости. Крутится колесом в левом
    // углу бара; значение переживает перезапуск в ~/.cache/roksi/gamma.
    property int gamma: 25
    property string gammaMsg: ""
    // Пикер цвета
    property bool colorOpen: false
    property string pickImg: ""
    property bool pickReady: false
    property int pickW: 0
    property int pickH: 0
    property var pickZooms: [4, 8, 16]
    property int pickZoomIdx: 0
    property real drawX: -100
    property real drawY: -100
    // Трансформация, замороженная на время штриха: обновления камеры и окон
    // посреди движения не должны давать вертикальные «отстрелы».
    property real strokeCamX: 0
    property real strokeCamY: 0
    property real strokeZoom: 1
    property real strokeWinX: 0
    property real strokeWinY: 0
    // Якорь прямой линии (Shift): точка и её индекс в curPts. Shift,
    // нажатый посреди штриха, переставляет якорь на последнюю точку —
    // прямая идёт от неё, уже нарисованное не перестраивается.
    property real strokeAnchorX: 0
    property real strokeAnchorY: 0
    property int strokeAnchorIdx: 0
    property bool strokeShift: false
    // Диагностика рисовалки: пишем в shell.log только события вокруг штриха.
    property bool drawMismatch: false
    property string drawDbgLast: ""
    property double drawDbgLastT: 0
    property real pickX: 0
    property real pickY: 0
    property string pickHex: ""
    property string pickRgb: ""
    property string pickHsv: ""
    property int pickLastRead: 0
    property int pickCapSeen: 0     // длина pickCapOut.text на момент открытия (см. тик)
    // Рисовалка: режим-тоггл (Super+G), штрихи привязаны к окнам.
    property bool drawing: false
    property bool erasing: false
    // Правая кнопка зажата: ластик без тоггла — кольцо видно, пока зажата.
    property bool rightHeld: false
    property bool strokeActive: false
    property int curWin: -1          // id окна текущего штриха (-1 — пустой холст)
    property int curWs: 0            // воркспейс текущего штриха (0 — нет модели, driftwm)
    property int penColor: 0
    property var penColors: ["#5E81AC", "#88C0D0", "#81A1C1", "#EBCB8B", "#A3BE8C", "#BF616A", "#ECEFF4"]
    property var strokes: []         // [{color, w, win, ws, wx, wy, pts}] — pts в координатах окна/холста
    property var curPts: []
    function penHex() { return penColors[penColor % penColors.length]; }
    property bool clipboardOpen: false
    property bool emojiOpen: false
    property string emojiFilter: ""
    property var clipEntries: []      // [{id, kind, preview}]
    property string clipPreview: ""   // file:// путь картинки для просмотра
    property string clipPreviewCid: ""
    property var clipThumbs: ({})     // id -> file:// мини-превью (список)
    property string clipThumbsRaw: ""
    property string clipFilter: ""
    property string clipListRaw: ""
    property string clipShowSeen: ""
    property string statusMsg: ""
    property int statusUntil: 0

    // Активный плеер (MPRIS): выбираемый из списка (попап, "откуда").
    // null, если музыки нет — тогда весь блок плеера в баре прячется.
    property int playerIdx: 0
    property bool playerPickOpen: false
    // Трей: SystemTray — синглтон-хост StatusNotifier (ничего создавать не
    // надо — само присутствие обращения регистрирует хост на DBus).
    // Без хоста иконки (tgp и др.) стартуют, но им негде показаться.
    readonly property var mprisPlayer: Mpris.players.values.length > 0
        ? Mpris.players.values[Math.max(0, Math.min(root.playerIdx, Mpris.players.values.length - 1))] : null
    function playerName(pl) {
        if (!pl) return "";
        return pl.identity || pl.dbusName || "?";
    }

    function trackLabel() {
        var pl = root.mprisPlayer;
        if (!pl) return "";
        // Треки с сайтов часто без артиста — тогда один заголовок
        var a = pl.trackArtist || "";
        var t = pl.trackTitle || "";
        if (a.length > 0 && t.length > 0) return a + " – " + t;
        return t.length > 0 ? t : a;
    }

    // ── дашборд: вычисления ───────────────────────────────────────────────
    function toggleDash() {
        if (root.dashOpen) { root.dashOpen = false; root.dashSetOpen = false; return; }
        var d = new Date();
        root.dashMonth = d.getMonth();
        root.dashYear = d.getFullYear();
        root.dashOpen = true;
    }
    function p2(n) { return (n < 10 ? "0" : "") + n; }
    function dashTime() { return p2(root.hours) + ":" + p2(root.mins) + ":" + p2(root.secs); }
    function dashMonthName(m) {
        var a = ["Январь","Февраль","Март","Апрель","Май","Июнь",
                 "Июль","Август","Сентябрь","Октябрь","Ноябрь","Декабрь"];
        return a[((m % 12) + 12) % 12];
    }
    function dashMonthFull(m) {
        var a = ["января","февраля","марта","апреля","мая","июня",
                 "июля","августа","сентября","октября","ноября","декабря"];
        return a[((m % 12) + 12) % 12];
    }
    function dashWeekday() {
        return ["Воскресенье","Понедельник","Вторник","Среда",
                "Четверг","Пятница","Суббота"][root.weekdayIdx];
    }
    function dashCells() {
        var cells = [];
        var first = new Date(root.dashYear, root.dashMonth, 1);
        var start = (first.getDay() + 6) % 7;
        var days = new Date(root.dashYear, root.dashMonth + 1, 0).getDate();
        var i;
        for (i = 0; i < start; i++) cells.push(0);
        for (i = 1; i <= days; i++) cells.push(i);
        return cells;
    }
    function dashIsToday(day) {
        var n = new Date();
        return day === n.getDate() && root.dashMonth === n.getMonth()
               && root.dashYear === n.getFullYear();
    }
    function dashShift(delta) {
        var m = root.dashMonth + delta;
        if (m < 0) { root.dashMonth = 11; root.dashYear = root.dashYear - 1; }
        else if (m > 11) { root.dashMonth = 0; root.dashYear = root.dashYear + 1; }
        else root.dashMonth = m;
    }
    function plural(n, one, few, many) {
        var m10 = n % 10, m100 = n % 100;
        if (m10 === 1 && m100 !== 11) return one;
        if (m10 >= 2 && m10 <= 4 && (m100 < 12 || m100 > 14)) return few;
        return many;
    }
    function numOf(s) {
        var v = parseInt(s);
        return isNaN(v) ? 0 : v;
    }
    function tempTxt(s) {
        return (s === null || s === "" || s === "-" || s === "—") ? "—" : s + "°";
    }
    function loadTxt(s) {
        return (s === null || s === "" || s === "-" || s === "—") ? "—" : s + "%";
    }
    function dashBar(s) { return Math.max(0, Math.min(100, numOf(s))); }
    function frameTitles(f) {
        var out = [];
        for (var i = 0; i < f.titles.length; i++)
            if (f.titles[i] && f.titles[i].length > 0) out.push(f.titles[i]);
        return out.length > 0 ? out.join(" · ") : f.apps.join(" · ");
    }
    function wsGo(n) {
        if (n < 1 || n > root.wsCount || n === root.wsCurrent) return;
        root.roksiSh(root.wmMsg + " action workspace " + n);
    }
    function wsStep(direction) {
        if (root.wsCount < 2 || root.wsCurrent < 1 || !direction) return;
        // direction: -1 — предыдущее, +1 — следующее, по кругу.
        var n = ((root.wsCurrent - 1 + direction + root.wsCount) % root.wsCount) + 1;
        root.wsGo(n);
    }
    function dashFocus(id) {
        root.roksiSh(root.wmMsg + " focus --id " + id);
        root.dashOpen = false;
    }
    function dashAi() { root.dashOpen = false; root.aiOpen = true; }
    function dashSettings() { root.dashSetOpen = true; }

    /* Меню питания дашборда: lock/suspend — сразу, reboot/off/exit
     * ждут второй тап по той же кнопке (powerPending гаснет через 3 с). */
    property string powerPending: ""
    function runPower(action) {
        if (action !== "lock" && action !== "suspend"
            && root.powerPending !== action) {
            root.powerPending = action;
            return;
        }
        root.powerPending = "";
        root.dashOpen = false;
        if (action === "lock") {
            root.handleSignalLine("lock");
            return;
        }
        else if (action === "suspend")
            powerProc.command = ["bash", "-lc", "systemctl suspend"];
        else if (action === "reboot")
            powerProc.command = ["bash", "-lc", "systemctl reboot"];
        else if (action === "off")
            powerProc.command = ["bash", "-lc", "systemctl poweroff"];
        else if (action === "exit")
            // wm-msg сам выбирает oxide или driftwm по сокету сессии —
            // не привязываемся к одному бинарю и одному пользователю.
            powerProc.command = ["bash", "-lc",
                "\"$HOME/.local/bin/wm-msg\" action quit"];
        powerProc.running = true;
    }
    Timer {
        interval: 3000
        running: root.powerPending !== ""
        repeat: false
        onTriggered: root.powerPending = ""
    }
    function timerFmt(sec) {
        var m = Math.floor(sec / 60), s = sec % 60;
        if (m >= 60) {
            var h = Math.floor(m / 60);
            return h + ":" + p2(m % 60) + ":" + p2(s);
        }
        return p2(m) + ":" + p2(s);
    }
    function timerStart(min) {
        root.timerTotal = min * 60;
        root.timerLeft = min * 60;
        root.timerRunning = true;
        root.timerDone = false;
        root.timerPreset = min;
        root.timerActive = true;
    }
    function timerToggle() {
        if (root.timerDone) { root.timerReset(); return; } /* «стоп», не «ещё раз» */
        if (root.timerLeft <= 0) { root.timerStart(root.timerPreset); return; }
        root.timerRunning = !root.timerRunning;
    }
    function timerReset() {
        root.timerLeft = root.timerTotal;
        root.timerRunning = false;
        root.timerDone = false;
        root.timerActive = false;
    }
    function timerNudge(sec) {
        var v = root.timerLeft + sec;
        if (v < 0) v = 0;
        if (v > 5999) v = 5999;
        root.timerLeft = v;
        root.timerRunning = false;
        root.timerDone = false;
    }
    function dashPos(ms) {
        var s = Math.floor(ms / 1000);
        return Math.floor(s / 60) + ":" + p2(s % 60);
    }
    function playPos() { return root.mprisPlayer ? root.mprisPlayer.position : 0; }
    function playLen() { return root.mprisPlayer ? root.mprisPlayer.length : 0; }
    function playFrac() {
        var l = root.playerLen();
        return l > 0 ? Math.max(0, Math.min(1, root.playerPos() / l)) : 0;
    }

    // Живое чтение позиции плеера (см. выше про positionChanged).
    property int playerTick: 0
    function playerPos() {
        if (root.playerTick < 0) return 0;
        return root.mprisPlayer ? root.mprisPlayer.position : 0;
    }
    function playerLen() {
        if (root.playerTick < 0) return 0;
        return root.mprisPlayer ? root.mprisPlayer.length : 0;
    }
    Timer {
        interval: 1000
        running: (root.playerOpen || root.dashOpen) && root.mprisPlayer !== null
        repeat: true
        triggeredOnStart: true
        onTriggered: root.playerTick++
    }
    function fmtTime(sec) {
        if (isNaN(sec) || sec < 0) sec = 0;
        var m = Math.floor(sec / 60), r = Math.floor(sec % 60);
        return m + ":" + (r < 10 ? "0" + r : r);
    }

    function toast(msg) {
        statusMsg = msg;
        statusUntil = Date.now() + 1600;
    }

    // ── глифы вместо иконок: IconImage в этой сборке отсутствует ────────────
    function glyphFor(app) {
        var a = (app || "").toLowerCase();
        if (a.indexOf("kitty") >= 0) return "";
        if (a.indexOf("alacritty") >= 0) return "";
        if (a.indexOf("foot") >= 0) return "";
        if (a.indexOf("chrom") >= 0 || a.indexOf("brave") >= 0) return "";
        if (a.indexOf("firefox") >= 0) return "";
        if (a.indexOf("code") >= 0 || a.indexOf("codium") >= 0) return "";
        if (a.indexOf("zed") >= 0) return "";
        if (a.indexOf("thunder") >= 0) return "";
        if (a.indexOf("mpv") >= 0 || a.indexOf("vlc") >= 0) return "";
        if (a.indexOf("obs") >= 0) return "";
        if (a.indexOf("chat") >= 0 || a.indexOf("discord") >= 0) return "";
        if (a.indexOf("telegram") >= 0) return "";
        if (a.indexOf("blender") >= 0) return "";
        if (a.indexOf("gimp") >= 0 || a.indexOf("inkscape") >= 0) return "";
        if (a.indexOf("nautilus") >= 0 || a.indexOf("thunar") >= 0) return "";
        return "";
    }

    // Тинт строк пикера: { bg, fg }. bg — едва заметная подложка (10% alpha),
    // fg — цвет имени в полную силу. Остальным — прозрачный фон и обычный текст.
    // Тинт: сначала смотрим ИМЯ (у SSB-обёрток вроде PRISM в exec висит
    // "chromium --app=", и матчинг по exec красил бы их как браузер).
    // grad — цвет для правого градиента (35% alpha).
    function appTint(name, exec) {
        var n = (name || "").toLowerCase();
        var e = (exec || "").toLowerCase();
        var ssb = e.indexOf("--app=") >= 0;
        function hit(k) {
            if (n.indexOf(k) >= 0) return true;
            return !ssb && e.indexOf(k) >= 0;
        }
        if (hit("telegram")) return { fg: "#88C0D0", grad: "#5988C0D0" };
        if (hit("chrom") || hit("brave")) return { fg: "#81A1C1", grad: "#5981A1C1" };
        if (hit("discord")) return { fg: "#5E81AC", grad: "#595E81AC" };
        if (hit("firefox")) return { fg: "#D08770", grad: "#59D08770" };
        if (hit("zed")) return { fg: "#AEB8C8", grad: "#59AEB8C8" };
        if (hit("zen")) return { fg: "#EBCB8B", grad: "#59EBCB8B" };
        if (hit("happ")) return { fg: "#B48EAD", grad: "#59B48EAD" };
        if (hit("steam")) return { fg: "#8FBCBB", grad: "#598FBCBB" };
        if (hit("oneclient") || hit("minecraft")) return { fg: "#A3BE8C", grad: "#59A3BE8C" };
        return { fg: root.text, grad: "transparent" };
    }

    // ── потоки данных ─────────────────────────────────────────────────────
    // Непрерывные построчные потоки (состояние driftwm, сигналы) идут через
    // SplitParser: он отдаёт только целые строки. StdioCollector остался
    // для коротких/редких команд (метрики, буфер обмена), где нужен весь
    // накопленный вывод.

    Process {
        id: metrics
        command: ["bash", "-lc", "$HOME/.local/bin/driftshell-line"]
        running: true
        // SplitParser: driftshell-line печатает ровно одну строку в секунду,
        // поэтому разбираем её сразу по приходу. StdioCollector копил весь
        // вывод, а таймер раз в секунду заново брал последнюю строку — на
        // старте мог поймать недописанную.
        stdout: SplitParser {
            onRead: function(line) { root.applyMetricsLine(line); }
        }
    }

    property double metricsLastAt: 0
    // Сторож: если поток замолчал (процесс умер или завис), перезапускаем
    // его. Раньше процесс дёргали каждые 30 секунд без причины.
    Timer {
        interval: 30000
        running: true
        repeat: true
        onTriggered: {
            if (root.metricsLastAt > 0 && Date.now() - root.metricsLastAt < 5000) return;
            metrics.running = false;
            metrics.running = true;
        }
    }

    function applyMetricsLine(line) {
        var t = (line || "").trim();
        if (t.length === 0) return;
        var d = t.split(" ");
        if (d.length < 3) return;
        root.cpu  = d[0];
        root.mem  = d[1];
        root.net  = d[2];
        if (d.length >= 4 && !root.pwSinkAudio) root.vol = d[3];
        if (d.length >= 5 && !root.pwSinkAudio) root.isMuted = (d[4] === "1") ? 1 : 0;
        if (d.length >= 6) root.recording = (d[5] === "1") ? 1 : 0;
        if (d.length >= 7) root.cpuTemp = d[6];
        if (d.length >= 8) root.gpuTemp = d[7];
        if (d.length >= 9) root.gpuUtil = d[8];
        if (d.length >= 10) root.ramUsed = d[9];
        if (d.length >= 11) root.ramTotal = d[10];
        if (d.length >= 12) root.wm = d[11];
        if (d.length > 12) root.cpuName = d.slice(12).join(" ");
        root.metricsLastAt = Date.now();
        // Заголовок сюда больше не входит: он прилетает мгновенно
        // через driftshell-state (T-строки), а не раз в секунду.
    }

    Process {
        id: stateProc
        command: ["bash", "-lc", "$HOME/.local/bin/driftshell-state"]
        running: true
        stdout: SplitParser {
            // Один снапшот — одна строка. StdioCollector отдавал весь
            // накопленный буфер, и onDataChanged мог разобрать последнюю
            // строку недописанной: окна и камера дёргались.
            onRead: function(line) { root.handleStateLine(line); }
        }
    }

    function drawDbg(msg) {
        var now = Date.now();
        if (msg === root.drawDbgLast && now - root.drawDbgLastT < 1000) return;
        root.drawDbgLast = msg;
        root.drawDbgLastT = now;
        console.log("DRAWDBG " + now + " " + msg);
    }

    // Сигналы от driftwm (Super-тап и др.) разбираем сразу, как только
    // tail выдал строку. Раньше это делал таймер 250 мс — Super открывал
    // launcher с задержкой до четверти секунды. Файл сигналов чистится
    // при старте, поэтому каждая прочитанная строка — новая.
    function handleSignalLine(line) {
        if (!line) return;
        var sp = line.indexOf(" ");
        var word = sp > 0 ? line.slice(0, sp) : line;
        if (word === "launcher") root.toggleLauncher();
        else if (word === "voice") root.aiVoicePrompt(sp > 0 ? line.slice(sp + 1) : "");
        else if (word === "assign") root.assignOpen = true;
        else if (word === "assigned" || word === "assign-off") root.assignOpen = false;
        else if (word === "calendar") root.toggleCalendar();
        else if (word === "clipboard") root.clipboardOpen = !root.clipboardOpen;
        else if (word === "emoji") root.emojiOpen = !root.emojiOpen;
        else if (word === "notif") root.notifPanelOpen = !root.notifPanelOpen;
        else if (word === "dnd") {
            root.notifDnd = !root.notifDnd;
            root.toast(root.notifDnd ? "уведомления выключены" : "уведомления включены");
        }
        else if (word === "settings") root.settingsOpen = !root.settingsOpen;
        else if (word === "ai") root.aiOpen = !root.aiOpen;
        else if (word === "dash") root.toggleDash();
        else if (word === "player") root.playerOpen = !root.playerOpen;
        else if (word === "volume") root.toggleVolume();
        else if (word === "wallpaper") root.nextWallpaper();
        else if (word === "lock") root.lockOpen = true;
        else if (word === "color") root.openColorPick();
        else if (word === "drawclear") {
            root.strokes = [];
            root.curPts = [];
            root.curWin = -1;
            root.strokeActive = false;
            drawCanvas.requestPaint();
        }
        else if (word === "drawtoggle") {
            // Super+G: включить/выключить режим рисования.
            root.drawing = !root.drawing;
            root.erasing = false;
            root.rightHeld = false;
            root.curPts = [];
            root.curWin = -1;
            root.strokeActive = false;
            drawCanvas.requestPaint();
        }
        else if (word === "drawerase") {
            // Super+Alt+G: ластик-тоггл (включает режим, если был выкл).
            root.drawing = true;
            root.erasing = !root.erasing;
            root.curPts = [];
            root.curWin = -1;
            root.strokeActive = false;
            drawCanvas.requestPaint();
        }
        else if (word === "drawcolor") {
            root.penColor = (root.penColor + 1) % root.penColors.length;
            drawCanvas.requestPaint();
        }
    }

    // Состояние окон и камеры — тоже по событию: driftshell-state печатает
    // только изменившиеся снапшоты. Тик 250 мс задерживал заголовки в баре
    // и заставлял слой рисования отставать от камеры и окон.
    function handleStateLine(line) {
        if (!line) return;
        var parts = line.split("\u001f");  // \x1f unit separator, см. driftshell-state
        if (parts.length < 3) return;
        root.layout = (parts[0] !== "-") ? parts[0] : "";
        root.title = parts[2];
        // oxide добавляет номер активного пространства и их число; у
        // driftwm этих полей нет — остаются нули и старое поведение.
        if (parts.length >= 5) {
            var wcur = parseInt(parts[4]);
            if (isFinite(wcur) && wcur !== root.wsCurrent) {
                root.wsCurrent = wcur;
                // Штрихи привязаны к воркспейсам — переключение обязано
                // перерисовать слой, даже если окна не изменились.
                drawCanvas.requestPaint();
            }
        }
        if (parts.length >= 6) {
            var wcnt = parseInt(parts[5]);
            if (isFinite(wcnt)) root.wsCount = wcnt;
        }
        // Версия формата снапшота: oxide шлёт 1, driftwm — поле отсутствует (0).
        // Неизвестная версия — только предупреждение: парсер ниже терпит
        // лишнее и недостающее, но молча есть кашу он не должен.
        if (parts.length >= 7) {
            var sver = parseInt(parts[6]);
            if (isFinite(sver) && sver > 1 && root.stateVerShown !== sver) {
                root.stateVerShown = sver;
                console.log("STATEVER unknown snapshot version " + sver + " (expected <=1)");
            }
        }
        // Камера активного выхода: без неё штрихи не привязать к окнам.
        if (parts.length >= 4) {
            var cam = parts[3].split(" ");
            if (cam.length >= 3) {
                var nx = parseFloat(cam[0]), ny = parseFloat(cam[1]);
                var nz = parseFloat(cam[2]);
                if (isFinite(nx) && isFinite(ny) && isFinite(nz)) {
                    if (nx !== root.camX || ny !== root.camY || nz !== root.zoom) {
                        if (root.strokeActive)
                            root.drawDbg("state cam " + root.camX + "," + root.camY
                                         + "@" + root.zoom + " -> " + nx + "," + ny
                                         + "@" + nz);
                        root.camX = nx; root.camY = ny; root.zoom = nz || 1;
                        drawCanvas.requestPaint();
                    }
                }
            }
        }
        var list = [];
        if (parts[1].length > 0) {
            var ws = parts[1].split("\u001e");  // \x1e record separator
            for (var j = 0; j < ws.length; j++) {
                var f = ws[j].split(" ");
                if (f.length >= 3)
                    list.push({
                        id: parseInt(f[0]), app: f[1], focused: f[2] === "1",
                        frame: (f.length >= 4) ? parseInt(f[3]) : 0,
                        fsize: (f.length >= 5) ? parseInt(f[4]) : 0,
                        x: (f.length >= 6) ? parseFloat(f[5]) : 0,
                        y: (f.length >= 7) ? parseFloat(f[6]) : 0,
                        w: (f.length >= 8) ? parseFloat(f[7]) : 0,
                        h: (f.length >= 9) ? parseFloat(f[8]) : 0,
                        title: (f.length >= 10) ? f.slice(9).join(" ") : ""
                    });
            }
        }
        if (list.length > 0) {
            // Окна перетаскивают — штрихи должны ехать следом. Репейнт
            // только когда геометрия/фокус реально изменились. Пустой
            // список не применяем: переходный снапшот без модели окон
            // иначе сбросил бы привязку штрихов посреди линии.
            var wsig = JSON.stringify(list);
            if (wsig !== root.winSig) {
                if (root.strokeActive && root.curWin >= 0) {
                    var ow = root.winById(root.curWin), nw = null;
                    for (var q = 0; q < list.length; q++)
                        if (list[q].id === root.curWin) { nw = list[q]; break; }
                    if (ow && nw)
                        root.drawDbg("state win " + root.curWin + " " + ow.x + "," + ow.y
                                     + " -> " + nw.x + "," + nw.y);
                    else if (ow && !nw)
                        root.drawDbg("state win " + root.curWin + " gone");
                    else if (!ow && nw)
                        root.drawDbg("state win " + root.curWin + " appeared "
                                     + nw.x + "," + nw.y);
                }
                root.winSig = wsig;
                root.windows = list;
                // Последняя известная позиция каждого привязанного окна —
                // запасной якорь: закрытое окно оставит штрих на месте
                // в его воркспейсе, а не сделает невидимым навсегда.
                for (var si = 0; si < root.strokes.length; si++) {
                    var ss = root.strokes[si];
                    if (ss.win < 0) continue;
                    for (var sj = 0; sj < list.length; sj++)
                        if (list[sj].id === ss.win) {
                            ss.wx = list[sj].x; ss.wy = list[sj].y;
                            break;
                        }
                }
                drawCanvas.requestPaint();
            }
        }
        // Кадры для индикатора: окна приходят в порядке фокуса, поэтому
        // собираем их по номеру кадра и сортируем — тики идут по ленте.
        // Кадр 0 (driftwm без модели кадров) просто не попадает сюда.
        var fmap = ({});
        for (var wi = 0; wi < list.length; wi++) {
            var wv = list[wi];
            if (!wv.frame) continue;
            var fe = fmap[wv.frame];
            if (!fe) {
                fmap[wv.frame] = { n: wv.frame, count: wv.fsize || 1,
                                   focused: wv.focused, id: wv.id,
                                   apps: [wv.app], titles: [wv.title] };
            } else {
                fe.apps.push(wv.app);
                fe.titles.push(wv.title);
                if (wv.focused) {
                    fe.focused = true;
                    fe.id = wv.id;
                }
            }
        }
        var fl = [];
        for (var fk in fmap) fl.push(fmap[fk]);
        fl.sort(function(a, b) { return a.n - b.n; });
        root.frames = fl;
        // Отдельная карта занятости: WorkspaceStrip не зависит от формата
        // кадров driftwm и знает только «номер → окон».
        var counts = ({});
        for (var fi = 0; fi < fl.length; fi++) counts[fl[fi].n] = fl[fi].count;
        root.wsCounts = counts;
    }

    // Сигналы от биндов композитора — IPC: `quickshell ipc call roksi sig <word>`
    // (см. driftshell-signal). Раньше был хвост signals.log: тогглы по факту
    // записи в файл (гонки при спаме, чужие записи, tail-процесс). IPC — вызов
    // в живой шелл с подтверждением доставки.
    IpcHandler {
        target: "roksi"
        function sig(word: string, arg: string): void {
            root.handleSignalLine(arg ? word + " " + arg : word);
        }
    }

    Process {
        id: powerProc
        command: []
        running: false
    }

    Timer {
        interval: 250
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            // буфер обмена: список перечитываем, только пока панель открыта
            if (root.clipboardOpen) {
                var ct = clipOut.text || "";
                if (ct !== root.clipListRaw) {
                    root.clipListRaw = ct;
                    var ce = [];
                    var cl = ct.split("\n");
                    var ci;
                    for (ci = 0; ci < cl.length; ci++) {
                        var cp = cl[ci].split("\t");
                        // "id<TAB>preview"; картинки определяет сам cliphist:
                        // "[[ binary data 177 B png 64x64 ]]"
                        if (cp.length < 2 || cp[0].trim().length === 0) continue;
                        ce.push({
                            cid: cp[0].trim(),
                            kind: (cp[1].indexOf("[[ binary data") === 0) ? "image" : "text",
                            preview: cp[1].slice(0, 90)
                        });
                    }
                    root.clipEntries = ce;
                }
                // мини-превью: "id<TAB>path" на строку -> карта id->file://
                var tt = clipThumbsOut.text || "";
                if (tt !== root.clipThumbsRaw && tt.length > 0) {
                    root.clipThumbsRaw = tt;
                    var tm = ({}), tl = tt.split("\n"), ti;
                    for (ti = 0; ti < tl.length; ti++) {
                        var tp = tl[ti].split("\t");
                        if (tp.length >= 2 && tp[0].trim().length > 0)
                            tm[tp[0].trim()] = "file://" + tp[1].trim();
                    }
                    root.clipThumbs = tm;
                }
                // путь превью: последняя непустая строка show
                var st = clipShowOut.text || "";
                if (st.length > 0) {
                    var sl = st.split("\n");
                    var si;
                    for (si = sl.length - 1; si >= 0; si--) {
                        if (sl[si].trim().length > 0) {
                            var p = "file://" + sl[si].trim();
                            if (root.clipPreview !== p) root.clipPreview = p;
                            break;
                        }
                    }
                }
            }
            // qalc: забираем последнюю непустую строку
            {
                var cqt = calcOut.text || "";
                if (cqt.length > 0) {
                    var cql = cqt.trim().split("\n");
                    if (cql.length > 0) {
                        var cqr = cql[cql.length - 1].trim();
                        if (cqr.length > 0 && cqr !== root.calcResult)
                            root.calcResult = cqr;
                    }
                }
            }
            // Пикер: разбор меты захвата живёт в onDataChanged pickCapOut
            // (по событию, без ожидания тика). Здесь только сторож сэмплера.
            // сэмплер умер (а панель открыта) — поднять заново
            if (root.colorOpen && root.pickW > 0 && !pixServe.running) {
                pixServe.command = ["bash", "-lc", "$HOME/.local/bin/driftshell-pixel serve"];
                pixServe.running = true;
            }
        }
    }

    // Часы тут, а не в driftshell-line: QML считает их сам, без внешнего
    // процесса. (Это свойство и таймер однажды уже съела моя правка —
    // не удалять: без них часы пустые, а док невидим.)
    property string clock: ""

    // Календарь и квадратный циферблат
    property bool calendarOpen: false
    property bool playerOpen: false
    // Настройки (персист ~/.config/roksi/settings.conf, KEY=0/1).
    property bool settingsOpen: false
    // AI-чат: сайдбар слева на всю высоту, Super+A или ромб. История в памяти
    // сессии (до 50). Контекст склеивается в промпт (бэкенд одноразовый).
    property bool aiOpen: false
    // ── дашборд (клик по ◆) ────────────────────────────────────────────────
    // Бенто-сетка: время, дата, железо, таймер, календарь, кадры, музыка.
    property bool dashOpen: false
    // Шторка настроек поверх дашборда (⚙ в правом нижнем углу)
    property bool dashSetOpen: false
    property int dashMonth: 0
    property int dashYear: 0
    // «Сейчас» — обновляется секундным таймером часов (см. ниже).
    property int dayNum: 1
    property int monthIdx: 0
    property int yearNum: 2026
    property int weekdayIdx: 0
    property int timerLeft: 600
    property int timerTotal: 600
    property bool timerRunning: false
    property bool timerDone: false
    property int timerPreset: 10
    // Заведён ли таймер (включая паузу и «время вышло») — для чипа в баре.
    property bool timerActive: false
    property var aiMessages: []
    property bool aiBusy: false
    property int aiSeen: 0
    property string aiLineBuf: ""
    // Модель: OpenCode Zen Free, список актуальных бесплатных (обновлён 2026-10).
    // flag — id для ROKSI_MODEL, name — как показываем в пикере.
    property string aiModelFlag: "deepseek-v4.1-flash-free"
    property bool aiModelOpen: false
    property var aiModels: [
        { flag: "big-pickle", name: "Big Pickle" },
        { flag: "nemotron-3.5-super-vl-free", name: "Nemotron 3.5 Super VL" },
        { flag: "beam-free", name: "Beam" },
        { flag: "longcat-2.5-preview-free", name: "LongCat 2.5 Preview" },
        { flag: "space-bunny-free", name: "Space Bunny" },
        { flag: "mimo-v2.6-flash-free", name: "MiMo-V2.6-Flash" },
        { flag: "deepseek-v4.1-flash-free", name: "DeepSeek V4.1 Flash" },
        { flag: "glm-5.3-flash-free", name: "GLM-5.3-Flash" }
    ]
    function aiModelName() {
        var i;
        for (i = 0; i < root.aiModels.length; i++)
            if (root.aiModels[i].flag === root.aiModelFlag) return root.aiModels[i].name;
        return root.aiModelFlag;
    }

    // Голосовой промпт (Эй Окси / Окей Гугл): панель НЕ открываем — это
    // поведение Super+A. Вопрос летит в бэкенд фоном, готовый ответ
    // зачитывает espeak-ng (thinking/reasoning не читается и не показывается).
    function aiVoicePrompt(text) {
        var t = (text || "").trim();
        if (t.length === 0) return;
        root.aiSpeakAfter = true;
        root.aiAsk(t);
    }
    property bool aiSpeakAfter: false
    function aiFinalAnswer() {
        var m = root.aiMessages, i;
        for (i = m.length - 1; i >= 0; i--)
            if (m[i].role === "a") return m[i].msg;
        return "";
    }
    function aiSpeakText(text) {
        var clean = (text || "")
            .replace(/```[\s\S]*?```/g, " код ")
            .replace(/[#*_`>|~]/g, "")
            .replace(/\[([^\]]*)\]\([^)]*\)/g, "$1")
            .replace(/\s+/g, " ").trim();
        if (clean.length === 0) return;
        ttsProc.command = [(Quickshell.env("HOME") || "$HOME") + "/.local/bin/vox-say", clean.slice(0, 600)];
        ttsProc.running = true;
    }
    Process { id: ttsProc; command: []; running: false }
    // ── Диктовка микрофоном ─────────────────────────────────────────────
    // Кнопка в баре: текст печатается (wtype) в активное окно.
    // Кнопка в AI-панели: текст кладётся в поле ввода (правка руками).
    // Одна капча-сессия vox-capture: стоп по 1.5 c тишины, повторный
    // клик — досрочный стоп (partial тоже доедет: скрипт его вывел).
    property bool dictOn: false
    property string dictTarget: "wtype"
    function dictStart(target) {
        if (root.dictOn) { dictProc.running = false; return; }
        root.dictTarget = target;
        root.dictOn = true;
        var cmd = [(Quickshell.env("HOME") || "$HOME") + "/.local/bin/vox-capture"];
        if (target === "wtype") cmd.push("--wtype");
        dictProc.command = cmd;
        dictProc.running = true;
    }
    Process {
        id: dictProc
        command: []
        running: false
        stdout: StdioCollector { id: dictOut }
        onRunningChanged: {
            if (running || !root.dictOn) return;
            root.dictOn = false;
            if (root.dictTarget !== "field") return; // wtype сам всё напечатал
            var t = (dictOut.text || "").trim();
            if (t.length === 0) return;
            aiInput.text = t;
            aiInput.forceActiveFocus();
        }
    }
    Connections {
        target: root
        function onAiBusyChanged() {
            if (root.aiBusy || !root.aiSpeakAfter) return;
            root.aiSpeakAfter = false;
            var ans = root.aiFinalAnswer();
            if (ans.length > 0) root.aiSpeakText(ans);
        }
    }
    property bool aiMenuOpen: false
    // Бэкенд — напрямую инференс-эндпоинт opencode (roksi-ask), не `opencode run`:
    // сессия регистрируется локальным сервисом, ответ приходит стримом (SSE).
    function aiModel() { return root.aiModelFlag; }
    function aiSys() {
        return "Ты в боковой панели Linux-десктопа (Arch). Отвечай кратко по-русски, Markdown, без воды.";
    }
    // Аттач картинки: путь + список свежих из ~/Pictures
    property string aiAttach: ""
    property bool aiPickOpen: false
    property var aiPickList: []
    function aiAsk(raw) {
        var q = (raw || "").trim().replace(/["$`\\]/g, "");
        if (q.length === 0 || root.aiBusy) return;
        // Контекст: последние 3 пары Q/A уходят в промпт (эндпоинт без памяти).
        var hist = "", hq = 0, hi;
        for (hi = root.aiMessages.length - 1; hi >= 0 && hq < 3; hi--) {
            var mm = root.aiMessages[hi];
            if (mm.msg === "\u22ef" || mm.msg === "(пусто)") continue;
            hist = (mm.role === "q" ? "Q: " : "A: ") + mm.msg + "\n" + hist;
            if (mm.role === "q") hq++;
        }
        var prompt = root.aiSys() + "\n"
            + (hist.length > 0 ? "Контекст:\n" + hist.slice(0, 1500) + "\n" : "")
            + (root.aiAttach.length > 0 ? "[Картинка: " + root.aiAttach + "]\n" : "")
            + "Вопрос: " + q;
        root.aiAttach = "";
        var m = root.aiMessages.slice();
        m.push({ role: "q", msg: q, parts: [] });
        m.push({ role: "a", msg: "\u22ef", parts: [] });
        while (m.length > 50) m.shift(2);
        root.aiMessages = m;
        root.aiBusy = true;
        root.aiSeen = 0;
        root.aiLineBuf = "";
        aiProc.running = false;
        aiProc.command = ["bash", "-lc",
            "ROKSI_MODEL='" + root.aiModel() + "' $HOME/bin/roksi-ask \""
            + prompt.replace(/["$`\\]/g, "") + "\" 2>/tmp/roksi-ask.err < /dev/null"];
        aiProc.running = true;
        aiTimeout.restart();
    }
    // Стрим: stdout — NDJSON, по событию на строку:
    //   {"k":"r",...} рассуждение, {"k":"t",...} ответ, {"k":"tool",...} инструмент.
    // События складываем в parts последнего ответа (reasoning — отдельным блоком).
    function aiFeed() {
        var full = aiOut.text || "";
        if (full.length <= root.aiSeen) return;
        root.aiLineBuf += full.slice(root.aiSeen);
        root.aiSeen = full.length;
        var lines = root.aiLineBuf.split("\n");
        root.aiLineBuf = lines.pop();
        if (lines.length === 0) return;
        var m = root.aiMessages.slice();
        if (m.length === 0 || m[m.length - 1].role !== "a") return;
        var last = m[m.length - 1];
        var parts = (last.parts || []).slice();
        var changed = false;
        for (var i = 0; i < lines.length; i++) {
            if (lines[i].length === 0) continue;
            var ev = null;
            try { ev = JSON.parse(lines[i]); } catch (e) { ev = null; }
            if (!ev || !ev.d) continue;
            var kind = ev.k || "t";
            var lp = parts.length > 0 ? parts[parts.length - 1] : null;
            if (lp && lp.k === kind) parts[parts.length - 1] = { k: kind, d: lp.d + ev.d };
            else parts.push({ k: kind, d: ev.d });
            changed = true;
        }
        if (!changed) return;
        var msg = "";
        for (var j = 0; j < parts.length; j++) if (parts[j].k === "t") msg += parts[j].d;
        m[m.length - 1] = { role: "a", msg: msg, parts: parts };
        root.aiMessages = m;
        aiTimeout.restart();
    }

    function aiStop() {
        root.aiBusy = false;
        aiProc.running = false;
        aiTimeout.running = false;
    }
    // Бэкенд иногда висит минутами в очереди (ep_poll, не дедлок):
    // убиваем через 150с с понятным сообщением, а не красным ■ навечно.
    Timer {
        id: aiTimeout
        interval: 150000
        running: false
        repeat: false
        onTriggered: {
            if (!root.aiBusy) return;
            root.aiBusy = false;
            aiProc.running = false;
            var m = root.aiMessages.slice();
            m.push({ role: "a", msg: "(долго думает — отменено по таймауту, спроси ещё раз)", parts: [] });
            while (m.length > 50) m.shift();
            root.aiMessages = m;
        }
    }
    function aiClear() {
        root.aiBusy = false;
        aiProc.running = false;
        root.aiMessages = [];
        root.aiMenuOpen = false;
    }
    property int setShowPlayer: 1
    property int setShowNet: 1
    property int setShowRec: 1
    property bool settingsLoaded: false
    function settingsSave() {
        roksiSh("printf 'SHOW_PLAYER=%d\\nSHOW_NET=%d\\nSHOW_REC=%d\\n' "
            + root.setShowPlayer + " " + root.setShowNet + " " + root.setShowRec
            + " > \"" + "$HOME/.config/roksi/settings.conf" + "\"");
    }
    property int calYear: 2026
    property int calMonth: 9
    property int hours: 0
    property int mins: 0
    property int secs: 0

    function openCalendar() {
        var d = new Date();
        root.calYear = d.getFullYear();
        root.calMonth = d.getMonth();
        root.calendarOpen = true;
    }

    function toggleCalendar() {
        if (root.calendarOpen) root.calendarOpen = false;
        else root.openCalendar();
    }

    // Ячейки месяца: 0 = пустая клетка до 1-го числа (неделя с понедельника)
    function calCells() {
        var cells = [];
        var first = new Date(root.calYear, root.calMonth, 1);
        var start = (first.getDay() + 6) % 7;
        var days = new Date(root.calYear, root.calMonth + 1, 0).getDate();
        var i;
        for (i = 0; i < start; i++) cells.push(0);
        for (i = 1; i <= days; i++) cells.push(i);
        return cells;
    }

    function calTitle() {
        var months = ["Январь","Февраль","Март","Апрель","Май","Июнь",
                      "Июль","Август","Сентябрь","Октябрь","Ноябрь","Декабрь"];
        return months[root.calMonth] + " " + root.calYear;
    }

    function isToday(d) {
        var now = new Date();
        return d === now.getDate() && root.calMonth === now.getMonth()
               && root.calYear === now.getFullYear();
    }

    function calShift(dir) {
        var m = root.calMonth + dir;
        if (m < 0) { root.calMonth = 11; root.calYear = root.calYear - 1; }
        else if (m > 11) { root.calMonth = 0; root.calYear = root.calYear + 1; }
        else root.calMonth = m;
    }

    Timer {
        interval: 1000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            var d = new Date();
            var days = ["Вс","Пн","Вт","Ср","Чт","Пт","Сб"];
            var months = ["янв","фев","мар","апр","мая","июн","июл","авг","сен","окт","ноя","дек"];
            function p2(n) { return (n < 10 ? "0" : "") + n; }
            root.clock = days[d.getDay()] + " " + d.getDate() + " " + months[d.getMonth()]
                          + "  " + p2(d.getHours()) + ":" + p2(d.getMinutes()) + ":" + p2(d.getSeconds());
            root.hours = d.getHours();
            root.mins = d.getMinutes();
            root.secs = d.getSeconds();
            root.dayNum = d.getDate();
            root.monthIdx = d.getMonth();
            root.yearNum = d.getFullYear();
            root.weekdayIdx = d.getDay();
        }
    }


    // ── Горячие клавиши живут в driftwm, НЕ здесь ─────────────────────────
    // QtQuick Shortcut срабатывает, только когда окно шелла в фокусе, —
    // т.е. почти никогда, поэтому все глобальные бинды (Super, Super+D,
    // Super+V, ...) заданы в driftwm/config.toml и дёргают шелл через
    // файл сигналов (см. driftshell-signal + sigTail ниже).
    // Escape внутри панелей по той же причине не работает: панели не
    // получают клавиатурный фокус (у PanelWindow нет keyboardFocus).
    // Закрытие панелей: Enter и клик мимо.

    // ── Горячие клавиши живут в композиторе, НЕ здесь ─────────────────────
    // QtQuick Shortcut срабатывает, только когда окно шелла в фокусе, —
    // т.е. почти никогда, поэтому все глобальные бинды (Super, Super+D,
    // Super+V, ...) заданы в композиторе и дёргают шелл через файл
    // сигналов (см. driftshell-signal + sigTail ниже).
    // Escape внутри панелей по той же причине не работает: панели не
    // получают клавиатурный фокус (у PanelWindow нет keyboardFocus).
    // Закрытие панелей: Enter и клик мимо.

    // ═══════════════════════════ WALLPAPER ═══════════════════════════════
    // Слой Background (под окнами и панелями, мышь сквозная): замена
    // GLSL-шейдеру driftwm (dark_sea.glsl), который в oxide не рисует.
    // Список картинок — один проход ls, сохранённый выбор — FileView,
    // запись — одноразовый bash (перечитывать каталог на каждый сигнал
    // не нужно: новые PNG подхватятся при reload шелла).
    // Переключение: Super+Shift+W → сигнал wallpaper (см. oxide seat.c).
    function nextWallpaper() {
        if (root.walls.length === 0) return;
        root.wallIdx = (root.wallIdx + 1) % root.walls.length;
        wallSave.command = ["bash", "-lc",
            "mkdir -p \"$HOME/.cache/roksi\" && printf %s \"$1\" > \"$HOME/.cache/roksi/wallpaper\"",
            "bash", root.walls[root.wallIdx]];
        wallSave.running = true;
    }

    function wallTryApply() {
        if (!root.wallsReady || !root.wallPrefReady) return;
        var idx = root.walls.indexOf(root.wallSaved);
        root.wallIdx = (idx >= 0) ? idx : 0;
    }

    Process {
        id: wallScan
        command: ["bash", "-lc", "ls -1 \"$HOME\"/Pictures/wallpapers/*.png 2>/dev/null | sort"]
        running: true
        stdout: StdioCollector { id: wallScanOut; waitForEnd: true }
        onExited: {
            var t = wallScanOut.text || "";
            var a = [];
            var lines = t.split("\n");
            for (var i = 0; i < lines.length; i++)
                if (lines[i].trim().length > 0) a.push(lines[i].trim());
            root.walls = a;
            root.wallsReady = true;
            root.wallTryApply();
        }
    }

    Process {
        id: wallPref
        // cat с "|| true": файла может не быть — это просто «без сохранённого
        // выбора», и onExited всё равно сработает.
        command: ["bash", "-lc", "cat \"$HOME/.cache/roksi/wallpaper\" 2>/dev/null || true"]
        running: true
        stdout: StdioCollector { id: wallPrefOut; waitForEnd: true }
        onExited: {
            root.wallSaved = (wallPrefOut.text || "").trim();
            root.wallPrefReady = true;
            root.wallTryApply();
        }
    }

    Process {
        id: wallSave
        stdout: StdioCollector {}
    }

    // Гамма монитора: прошлое значение из кэша; если файла нет — 25%.
    // Сам хелпер живёт отдельным демоном (гамма-таблица сбрасывается, когда
    // клиент Wayland отключается), поэтому здесь только читаем и применяем.
    Process {
        id: gammaLoad
        command: ["bash", "-lc", "cat \"$HOME/.cache/roksi/gamma\" 2>/dev/null || echo 25"]
        running: true
        stdout: StdioCollector { id: gammaLoadOut; waitForEnd: true }
        onExited: {
            var v = parseInt((gammaLoadOut.text || "").trim());
            if (isNaN(v)) v = 25;
            root.gammaSet(v, false);
        }
    }

    PanelWindow {
        id: wallWin
        anchors { top: true; bottom: true; left: true; right: true }
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Background
        WlrLayershell.namespace: "roksi-wallpaper"
        WlrLayershell.passthrough: true

        // Подложка, пока картинка не загрузилась или каталог пуст.
        Rectangle { anchors.fill: parent; color: root.bg }

        Image {
            anchors.fill: parent
            source: (root.wallIdx >= 0 && root.wallIdx < root.walls.length)
                        ? "file://" + root.walls[root.wallIdx] : ""
            fillMode: Image.PreserveAspectCrop
            asynchronous: false
            cache: true
        }
    }

    // ═══════════════════════════════ BAR ═══════════════════════════════════
    PanelWindow {
        anchors { top: true; left: true; right: true }
        implicitHeight: 36
        color: "transparent"
        // Auto, а НЕ Normal: Normal берёт зону из свойства exclusiveZone
        // (дефолт 0 — бар ничего не резервировал, и fit-window его накрывал),
        // а Auto выводит зону из размера окна (36px сверху). Проверено чтением
        // исходников driftwm: compute_fit_geometry идёт через usable_area =
        // viewport минус exclusive-зоны.
        exclusionMode: ExclusionMode.Auto

        Rectangle {
            anchors.fill: parent
            // Курсор-фон: стрелка на весь бар (без acceptedButtons клики
            // проходят мимо). Иначе залипает курсор прошлого окна (I-beam
            // из терминала и т.д.). Кликабельное ниже перебивает пальцем.
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.NoButton
                hoverEnabled: true
                cursorShape: Qt.ArrowCursor
            }
            // Градиент заменён на три полосы: LinearGradient доступен, но
            // тянет QtQuick.Shapes и лишнюю зависимость — тут не нужен.
            Rectangle {
                anchors { top: parent.top; left: parent.left; right: parent.right }
                height: parent.height * 0.5
                color: root.surfaceHi
            }
            Rectangle {
                anchors { top: parent.top; topMargin: parent.height * 0.5
                          left: parent.left; right: parent.right }
                height: parent.height * 0.5
                color: root.surface
            }
            Rectangle {
                anchors { bottom: parent.bottom; left: parent.left; right: parent.right }
                height: 1; color: root.accent; opacity: 0.35
            }

            // Три независимые группы вместо одного RowLayout со спейсерами:
            // спейсеры центрируют часы МЕЖДУ секциями, а левая секция
            // (длинный заголовок) шире правой — часы уезжали вправо.
            // Абсолютные якоря дают истинный центр экрана.
            RowLayout {
                anchors {
                    left: parent.left
                    leftMargin: 14
                    verticalCenter: parent.verticalCenter
                }
                spacing: 10

                // слева: логотип + активное окно
                Text {
                    text: "◆"
                    color: root.accent
                    font.pixelSize: 13
                    font.family: root.fontPixel
                    font.weight: Font.DemiBold
                    MouseArea {
                        anchors.fill: parent
                        // Хитбокс до самого верхне-левого угла экрана:
                        // topMargin добирает до верхнего края бара,
                        // leftMargin — до x=0 (Text стоит с отступом 14).
                        anchors.topMargin: -24
                        anchors.bottomMargin: -24
                        anchors.leftMargin: -14
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.toggleDash()
                        onWheel: function(wheel) {
                            if (wheel.angleDelta.y > 0) root.gammaUp();
                            else root.gammaDown();
                        }
                    }
                }
                // ── гамма монитора ─────────────────────────────────
                // Не подсветка: driftwm отдаёт gamma-таблицу, поэтому
                // затемняется всё, включая игру. Колесо меняет на 5%,
                // клик возвращает 100% (чип тогда прячется).
                Text {
                    visible: root.gamma < 100
                    text: "☀ " + root.gamma + "%"
                    color: root.gamma < 40 ? root.accent : root.muted
                    font.family: root.fontPixel
                    font.pixelSize: 11
                    MouseArea {
                        anchors.fill: parent
                        anchors.topMargin: -14
                        anchors.bottomMargin: -14
                        anchors.leftMargin: -6
                        anchors.rightMargin: -6
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.gammaSet(100)
                        onWheel: function(wheel) {
                            if (wheel.angleDelta.y > 0) root.gammaUp();
                            else root.gammaDown();
                        }
                    }
                }
                // ── рабочие пространства ───────────────────────────
                // Вся отрисовка и попадание мыши — в WorkspaceStrip.qml;
                // здесь только данные и команды. Линейка включается, когда
                // композитор отдаёт workspace_count (oxide), иначе ниже
                // остаётся лента кадров driftwm.
                WorkspaceStrip {
                    Layout.alignment: Qt.AlignVCenter
                    visible: root.wsCount > 0
                    style: root.wsBarStyle
                    current: root.wsCurrent
                    count: root.wsCount
                    windowCounts: root.wsCounts
                    onActivated: function(workspace) { root.wsGo(workspace); }
                    onStepped: function(direction) { root.wsStep(direction); }
                }
                // driftwm: модель кадров без номера активного пространства —
                // прежняя лента точек (точка/капсула, клик по окну кадра).
                Row {
                    Layout.alignment: Qt.AlignVCenter
                    visible: root.wsCount === 0 && root.frames.length > 0
                             && root.frames.length <= 20
                    spacing: 4
                    Repeater {
                        model: root.frames
                        delegate: Rectangle {
                            required property var modelData
                            width: modelData.count > 1 ? 10 : 6
                            height: 6
                            radius: 0
                            color: modelData.focused ? root.accent : root.dim
                            MouseArea {
                                anchors.fill: parent
                                anchors.leftMargin: -3
                                anchors.rightMargin: -3
                                anchors.topMargin: -12
                                anchors.bottomMargin: -12
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.roksiSh(root.wmMsg + " focus --id "
                                                        + modelData.id)
                            }
                        }
                    }
                }
                Text {
                    Layout.alignment: Qt.AlignVCenter
                    visible: root.wsCount === 0 && root.frames.length > 20
                    text: {
                        if (root.frames.length === 0) return "";
                        var cur = 1;
                        for (var i = 0; i < root.frames.length; i++)
                            if (root.frames[i].focused) cur = root.frames[i].n;
                        return cur + "/" + root.frames.length;
                    }
                    color: root.muted
                    font.family: root.fontPixel
                    font.pixelSize: 10
                }

                Text {
                    Layout.maximumWidth: 300
                    text: root.title
                    color: root.muted
                    font.family: root.fontPixel
                    font.pixelSize: 11
                    elide: Text.ElideRight
                }

                // ── плеер (MPRIS) ──────────────────────────────────
                // В баре только трек (клик — попап с кнопками, колесо —
                // следующий/предыдущий). Кнопки переехали в попап.
                RowLayout {
                    visible: root.mprisPlayer !== null && root.setShowPlayer === 1
                    spacing: 5
                    Text {
                        text: "|"
                        color: root.dim
                        font.pixelSize: 11
                        font.family: root.fontPixel
                    }
                    Text {
                        id: trackText
                        Layout.maximumWidth: 280
                        text: root.trackLabel()
                        color: root.text
                        font.family: root.fontPixel
                        font.pixelSize: 11
                        elide: Text.ElideRight
                        MouseArea {
                            anchors.fill: parent
                            anchors.topMargin: -14
                            anchors.bottomMargin: -14
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.playerOpen = !root.playerOpen
                            onWheel: function(wheel) {
                                if (!root.mprisPlayer) return;
                                if (wheel.angleDelta.y > 0) root.mprisPlayer.next();
                                else root.mprisPlayer.previous();
                            }
                        }
                    }
                }
            }

            // центр: часы — строго по центру экрана, независимо от боков.
            // Клик показывает полную дату (год тоже): явный запрос — можно.
            Text {
                id: barClock
                anchors {
                    horizontalCenter: parent.horizontalCenter
                    verticalCenter: parent.verticalCenter
                }
                text: root.clock
                color: root.text
                font.family: root.fontPixel
                font.pixelSize: 12
                font.weight: Font.DemiBold
                MouseArea {
                    anchors.fill: parent
                    anchors.topMargin: -14
                    anchors.bottomMargin: -14
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.toggleCalendar()
                }
            }

            // справа: метрики + раскладка + звук
            RowLayout {
                anchors {
                    right: parent.right
                    rightMargin: 14
                    verticalCenter: parent.verticalCenter
                }
                spacing: 14
                    // Таймер — чип в баре; клик открывает дашборд.
                    // Обёртка-Item поверх RowLayout: MouseArea не должна
                    // жить под управлением layout'а (undefined behavior).
                    Item {
                        visible: root.timerActive
                        Layout.alignment: Qt.AlignVCenter
                        width: chipRow.implicitWidth
                        height: chipRow.implicitHeight
                    RowLayout {
                        id: chipRow
                        spacing: 6
                        Text {
                            text: "|"
                            color: root.dim
                            font.pixelSize: 11
                            font.family: root.fontPixel
                        }
                        Item {
                            width: 12; height: 12
                            Layout.alignment: Qt.AlignVCenter
                            property color tone: root.timerDone ? "#BF616A"
                                : (root.timerRunning ? root.accent : root.dim)
                            Rectangle {
                                x: 1; y: 1; width: 10; height: 10
                                radius: 0
                                color: "transparent"
                                border.width: 1; border.color: parent.tone
                            }
                            Rectangle { x: 6; y: 3; width: 1; height: 4; color: parent.tone }
                            Rectangle { x: 6; y: 6; width: 3; height: 1; color: parent.tone }
                        }
                        Text {
                            text: root.timerFmt(root.timerLeft)
                            color: root.timerDone ? "#BF616A"
                                 : (root.timerRunning ? root.accent : root.muted)
                            font.family: root.fontPixel
                            font.pixelSize: 10
                        }
                    }
                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.toggleDash()
                    }
                    }
                    // Режим назначения: ждём комбо для окна (Super+Alt+Z).
                    Text {
                        visible: root.assignOpen
                        text: "assign…"
                        color: root.accent
                        font.pixelSize: 10
                        font.family: root.fontPixel
                    }
                    // Индикатор записи: виден, только пока идёт запись.
                    // Клик останавливает. Это не болтовня, а состояние,
                    // которое иначе вообще не видно (процесс в фоне).
                    Text {
                        visible: root.recording === 1 && root.setShowRec === 1
                        text: "●"
                        color: "#BF616A"
                        font.pixelSize: 13
                        font.family: root.fontPixel
                        MouseArea {
                            anchors.fill: parent
                            anchors.topMargin: -14
                            anchors.bottomMargin: -14
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.roksiSh("driftshell-record")
                        }
                    }
                    // Микрофон-диктовка: клик — говори, текст пойдёт в
                    // активное окно (wtype). Повторный клик — досрочный
                    // стоп (плоский текст всё равно выведется).
                    Text {
                        text: root.dictOn ? "󰖂" : "󰍬"
                        color: root.dictOn ? "#BF616A" : root.dim
                        font.family: root.fontPixel
                        font.pixelSize: 14
                        MouseArea {
                            anchors.fill: parent
                            anchors.topMargin: -14
                            anchors.bottomMargin: -14
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.dictStart("wtype")
                        }
                    }
                    // Точка рисовалки: цвет текущего пера (ластик — белый).
                    // Клик гасит режим (включить — только биндами).
                    Text {
                        visible: root.drawing
                        text: "●"
                        color: root.erasing ? "#ECEFF4" : root.penHex()
                        font.pixelSize: 13
                        font.family: root.fontPixel
                        MouseArea {
                            anchors.fill: parent
                            anchors.topMargin: -14
                            anchors.bottomMargin: -14
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.drawing = false;
                                root.erasing = false;
                                root.curPts = [];
                                root.strokeActive = false;
                                root.curWin = -1;
                                drawCanvas.requestPaint();
                            }
                        }
                    }
                    Text {
                        text: "󰍛 " + root.mem + "%"
                        color: root.muted
                        font.family: root.fontPixel
                        font.pixelSize: 11
                    }
                    Text {
                        text: "󰻥 " + root.cpu + "%"
                        color: root.muted
                        font.family: root.fontPixel
                        font.pixelSize: 11
                    }
                    Text {
                        visible: root.setShowNet === 1
                        text: "󰤨 " + root.net
                        color: root.muted
                        font.family: root.fontPixel
                        font.pixelSize: 11
                    }
                    // Индикатор раскладки полезен: по нему видно, что Caps
                    // реально переключает us <-> ru, а не просто молчит
                    Rectangle {
                        width: 26; height: 18; radius: 0
                        color: root.layout === "ru" ? root.accent : root.surfaceHi
                        Text {
                            anchors.centerIn: parent
                            text: root.layout.toUpperCase() || "?"
                            color: root.layout === "ru" ? root.bg : root.muted
                            font.family: root.fontPixel
                            font.pixelSize: 10
                            font.weight: Font.Bold
                        }
                        // Клик переключает раскладку — то же, что Caps.
                        MouseArea {
                            anchors.fill: parent
                            anchors.topMargin: -14
                            anchors.bottomMargin: -14
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.roksiSh("$HOME/.local/bin/wm-msg action switch-layout next")
                        }
                    }
                    Text {
                        text: (root.isMuted === 1 ? "\u2014 " : "\u266a ") + root.vol + "%"
                        color: root.isMuted === 1 ? root.dim : root.muted
                        font.family: root.fontPixel
                        font.pixelSize: 11
                        MouseArea {
                            anchors.fill: parent
                            anchors.topMargin: -14
                            anchors.bottomMargin: -14
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            anchors.rightMargin: -100
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            // ЛКМ — GUI громкости, ПКМ — быстрый мьют,
                            // колесо — шаг 2% без открытия панели.
                            onClicked: function(mouse) {
                                if (mouse.button === Qt.RightButton) root.volumeMute();
                                else root.toggleVolume();
                            }
                            onWheel: function(wheel) {
                                if (wheel.angleDelta.y > 0) root.volumeUp();
                                else root.volumeDown();
                            }
                        }
                    }
                    // Трей: хост StatusNotifier + иконки в самом углу.
                    // Клик по иконке открывает меню приложения (DBusMenu),
                    // если оно есть; иначе — обычное действие. Shift+клик
                    // всегда активирует приложение, средний клик — второе
                    // действие (secondaryActivate).
                    RowLayout {
                        visible: SystemTray.items.values.length > 0
                        spacing: 6
                        Repeater {
                            model: SystemTray.items.values
                            delegate: Item {
                                id: trayIcon
                                required property var modelData
                                required property int index
                                readonly property bool last: index === SystemTray.items.values.length - 1
                                width: 20
                                height: 20
                                IconImage {
                                    anchors.fill: parent
                                    source: modelData.icon
                                }
                                // Меню трея рисует сам шелл (см. TRAY MENU
                                // ниже), поэтому тут только иконка и клики.
                                MouseArea {
                                    anchors.fill: parent
                                    anchors.topMargin: -8
                                    anchors.bottomMargin: -8
                                    // Последняя иконка добирает хитбокс до
                                    // правого края экрана (RowLayout стоит
                                    // с отступом 14).
                                    anchors.rightMargin: trayIcon.last ? -14 : 0
                                    hoverEnabled: true
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                                     | Qt.MiddleButton
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: function(mouse) {
                                        // Правая кнопка — меню приложения (его
                                        // опции: пункты и подменю кликабельны).
                                        // Если меню нет — второе действие.
                                        if (mouse.button === Qt.RightButton) {
                                            root.openTrayMenu(trayIcon, modelData);
                                            return;
                                        }
                                        // Средняя — второе действие, ЛКМ —
                                        // обычный activate.
                                        if (mouse.button === Qt.MiddleButton) {
                                            modelData.secondaryActivate();
                                            return;
                                        }
                                        modelData.activate();
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

    // ═════════════════════════ МЕНЮ ТРЕЯ ══════════════════════════════════
    // Своё меню в стиле шелла вместо платформенного QsMenuAnchor (тот требует
    // запуска в режиме QApplication). Дерево DBusMenu раскладываем в колонки:
    // основное меню + два уровня подменю, этого трею хватает.
    property bool trayMenuOpen: false
    property var trayMenuHandle: null
    property var trayMenuPoint: null
    property string trayMenuTitle: ""
    property var traySubEntry: null
    property var traySub2Entry: null

    function openTrayMenu(icon, item) {
        if (!item) return;
        if (!item.hasMenu) { item.secondaryActivate(); return; }
        root.trayMenuHandle = item.menu;
        root.trayMenuTitle = item.title || item.tooltipTitle || "";
        root.traySubEntry = null;
        root.traySub2Entry = null;
        root.trayMenuPoint = icon ? icon.mapToGlobal(0, 0) : Qt.point(1700, 10);
        root.trayMenuOpen = true;
    }
    function closeTrayMenu() {
        root.trayMenuOpen = false;
        root.traySubEntry = null;
        root.traySub2Entry = null;
    }
    function trayHover(entry, level) {
        if (!entry) return;
        if (level === 1) {
            root.traySubEntry = entry.hasChildren ? entry : null;
            root.traySub2Entry = null;
        } else if (level === 2) {
            root.traySub2Entry = entry.hasChildren ? entry : null;
        }
    }
    function trayPick(entry, level) {
        if (!entry || !entry.enabled) return;
        if (entry.hasChildren && level < 3) {
            if (level === 1) {
                root.traySubEntry = entry;
                root.traySub2Entry = null;
            } else {
                root.traySub2Entry = entry;
            }
            return;
        }
        entry.triggered();
        root.closeTrayMenu();
    }

    // Одна строка меню на все три колонки: разделитель, чекбокс, стрелка
    // подменю, hover-подсветка и клик.
    component TrayMenuRow: Item {
        id: trayRow
        required property var modelData
        property var activeEntry: null
        signal rowHovered(var entry)
        signal rowPicked(var entry)

        height: modelData.isSeparator ? 9 : 26

        Rectangle {
            visible: trayRow.modelData.isSeparator
            anchors.verticalCenter: parent.verticalCenter
            x: 4
            width: parent.width - 8
            height: 1
            color: root.line
        }
        Rectangle {
            visible: !trayRow.modelData.isSeparator
                     && (trayMouse.containsMouse
                         || (trayRow.modelData.hasChildren
                             && trayRow.activeEntry === trayRow.modelData))
            anchors.fill: parent
            color: "#1FFFFFFF"
        }
        Text {
            visible: !trayRow.modelData.isSeparator
            anchors.left: parent.left
            anchors.leftMargin: 8
            anchors.right: trayArrow.left
            anchors.rightMargin: 6
            anchors.verticalCenter: parent.verticalCenter
            text: (trayRow.modelData.checkState === Qt.Checked ? "[x] "
                  : (trayRow.modelData.buttonType !== 0 ? "[ ] " : ""))
                  + ("" + trayRow.modelData.text).replace(/&(?=.)/g, "")
            color: trayRow.modelData.enabled ? root.text : root.dim
            font.family: root.fontMono
            font.pixelSize: 11
            elide: Text.ElideRight
        }
        Text {
            id: trayArrow
            visible: !trayRow.modelData.isSeparator
                     && trayRow.modelData.hasChildren
            anchors.right: parent.right
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            text: "\u203A"
            color: root.muted
            font.family: root.fontMono
            font.pixelSize: 12
        }
        MouseArea {
            id: trayMouse
            anchors.fill: parent
            hoverEnabled: true
            enabled: !trayRow.modelData.isSeparator
                     && trayRow.modelData.enabled
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: trayRow.rowPicked(trayRow.modelData)
            onEntered: trayRow.rowHovered(trayRow.modelData)
        }
    }

    QsMenuOpener { id: trayOpener; menu: root.trayMenuHandle }
    QsMenuOpener { id: traySubOpener; menu: root.traySubEntry }
    QsMenuOpener { id: traySub2Opener; menu: root.traySub2Entry }

    PanelWindow {
        anchors { top: true; bottom: true; left: true; right: true }
        color: "#00000000"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "roksi-tray-menu"
        visible: root.trayMenuOpen

        onVisibleChanged: {
            if (!visible || !root.trayMenuPoint) return;
            // Правый край меню — под иконкой, с клампом от края экрана.
            trayBox.x = Math.max(4, Math.min(width - trayBox.width - 4,
                root.trayMenuPoint.x + 20 - trayBox.width));
            trayBox.y = Math.max(4, Math.min(height - trayBox.height - 4,
                root.trayMenuPoint.y + 26));
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: root.closeTrayMenu()
        }

        Rectangle {
            id: trayBox
            width: 250
            height: trayCol.implicitHeight + 12
            color: root.surface
            border.width: 1
            border.color: root.line
            MouseArea { anchors.fill: parent }

            Column {
                id: trayCol
                anchors.fill: parent
                anchors.margins: 6
                spacing: 0

                Item {
                    width: trayCol.width
                    height: 18
                    Text {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        text: "МЕНЮ"
                        color: root.dim
                        font.family: root.fontPixel
                        font.pixelSize: 7
                        font.letterSpacing: 1
                    }
                    Text {
                        anchors.left: parent.left
                        anchors.leftMargin: 60
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.trayMenuTitle
                        color: root.muted
                        font.family: root.fontMono
                        font.pixelSize: 9
                        elide: Text.ElideRight
                        horizontalAlignment: Text.AlignRight
                    }
                }

                Repeater {
                    model: trayOpener.children.values
                    delegate: TrayMenuRow {
                        width: trayCol.width
                        activeEntry: root.traySubEntry
                        onRowHovered: function(e) { root.trayHover(e, 1); }
                        onRowPicked: function(e) { root.trayPick(e, 1); }
                    }
                }

                Text {
                    visible: trayOpener.children.values.length === 0
                    width: trayCol.width
                    height: 26
                    verticalAlignment: Text.AlignVCenter
                    leftPadding: 8
                    text: "пусто"
                    color: root.dim
                    font.family: root.fontMono
                    font.pixelSize: 10
                }
            }
        }

        Rectangle {
            id: traySubBox
            visible: root.traySubEntry !== null
            x: (trayBox.x + trayBox.width + 2 + width <= parent.width - 4)
                ? trayBox.x + trayBox.width + 2
                : Math.max(4, trayBox.x - width - 2)
            y: trayBox.y
            width: 230
            height: traySubCol.implicitHeight + 12
            color: root.surface
            border.width: 1
            border.color: root.line
            MouseArea { anchors.fill: parent }

            Column {
                id: traySubCol
                anchors.fill: parent
                anchors.margins: 6
                spacing: 0
                Repeater {
                    model: traySubOpener.children.values
                    delegate: TrayMenuRow {
                        width: traySubCol.width
                        activeEntry: root.traySub2Entry
                        onRowHovered: function(e) { root.trayHover(e, 2); }
                        onRowPicked: function(e) { root.trayPick(e, 2); }
                    }
                }
            }
        }

        Rectangle {
            id: traySub2Box
            visible: root.traySub2Entry !== null
            x: (traySubBox.x + traySubBox.width + 2 + width <= parent.width - 4)
                ? traySubBox.x + traySubBox.width + 2
                : Math.max(4, traySubBox.x - width - 2)
            y: traySubBox.y
            width: 230
            height: traySub2Col.implicitHeight + 12
            color: root.surface
            border.width: 1
            border.color: root.line
            MouseArea { anchors.fill: parent }

            Column {
                id: traySub2Col
                anchors.fill: parent
                anchors.margins: 6
                spacing: 0
                Repeater {
                    model: traySub2Opener.children.values
                    delegate: TrayMenuRow {
                        width: traySub2Col.width
                        onRowPicked: function(e) { root.trayPick(e, 3); }
                    }
                }
            }
        }
    }

    // ════════════════════════════ LAUNCHER ════════════════════════════════
    // ═══════════════════════════ ДАШБОРД ═════════════════════════════════
    // ◆ в баре (или сигнал dash). Бенто-сетка: часы и дата, железо,
    // таймер, календарь, кадры кассеты, музыка, настройки.
    Timer {
        interval: 1000
        repeat: true
        // Таймер идёт и с закрытым дашбордом: это таймер, а не экран.
        running: root.timerRunning
        onTriggered: {
            if (root.timerLeft > 1) {
                root.timerLeft = root.timerLeft - 1;
            } else {
                root.timerLeft = 0;
                root.timerRunning = false;
                root.timerDone = true;
                // Сигнал «время вышло» — тост нативного демона нотификаций.
                root.notifManual("timer",
                                 "Время вышло — " + root.timerFmt(root.timerTotal),
                                 "Таймер дзинькнул. Чип в баре покраснел.",
                                 8000);
            }
        }
    }

    PanelWindow {
        anchors { top: true; bottom: true; left: true; right: true }
        color: "#00000000"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
        // Overlay: дашборд — это отдельный экран, бар под ним не нужен.
        WlrLayershell.layer: WlrLayer.Overlay
        visible: root.dashOpen
        onVisibleChanged: if (visible) dashEsc.forceActiveFocus()

        // Фон: плотный, чтобы окна не просвечивали; поверх — кольца и ромб.
        Rectangle { anchors.fill: parent; color: root.bg }


        // клик по пустому фону — закрыть
        MouseArea {
            anchors.fill: parent
            onClicked: root.dashOpen = false
        }

        Item {
            id: dashEsc
            focus: true
            Keys.onEscapePressed: {
                if (root.dashSetOpen) root.dashSetOpen = false;
                else root.dashOpen = false;
            }
        }

        Item {
            id: dashContent
            // Дизайн-пространство 1280x720: на большом мониторе сетка
            // растягивается целиком, а не жмётся в левый верхний угол.
            width: 1192; height: 652
            anchors.centerIn: parent
            scale: Math.min(parent.width / 1280, parent.height / 720)
            // Глотаем клики внутри сетки: закрытие — фон, Esc или ◆.
            MouseArea { anchors.fill: parent }

            // ── шапка: часы ─────────────────────────────────────────────
            Rectangle {
                x: 0; y: 0; width: 830; height: 160
                color: "#F53B4252"
                border.width: 1; border.color: "#4A4C566A"
                clip: true

                Rectangle { x: 10; y: 10; width: 10; height: 2; color: root.accent; opacity: 0.4 }
                Rectangle { x: 10; y: 10; width: 2; height: 10; color: root.accent; opacity: 0.4 }
                Rectangle { x: 812; y: 10; width: 10; height: 2; color: root.accent; opacity: 0.4 }
                Rectangle { x: 820; y: 10; width: 2; height: 10; color: root.accent; opacity: 0.4 }
                Rectangle { x: 10; y: 148; width: 10; height: 2; color: root.accent; opacity: 0.4 }
                Rectangle { x: 10; y: 140; width: 2; height: 10; color: root.accent; opacity: 0.4 }
                Rectangle { x: 812; y: 148; width: 10; height: 2; color: root.accent; opacity: 0.4 }
                Rectangle { x: 820; y: 140; width: 2; height: 10; color: root.accent; opacity: 0.4 }

                // Абстракция: огромный ромб в правой части, почти прозрачный.
                Text {
                    text: "◆"
                    color: "#0A88C0D0"
                    font.pixelSize: 300
                    font.family: root.fontPixel
                    anchors.right: parent.right
                    anchors.rightMargin: 120
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.verticalCenterOffset: 26
                }

                Text {
                    anchors.left: parent.left; anchors.leftMargin: 24
                    anchors.top: parent.top; anchors.topMargin: 2
                    text: root.dashTime()
                    color: root.text
                    font.family: root.fontPixel
                    font.pixelSize: 92
                    font.weight: Font.Bold
                }
                Rectangle {
                    x: 28; y: 118; width: 54; height: 2
                    color: root.accent; opacity: 0.8
                }
                Row {
                    x: 28; y: 130; spacing: 3
                    Rectangle { width: 6; height: 2; color: root.accent; opacity: 0.7 }
                    Rectangle { width: 6; height: 2; color: root.accent; opacity: 0.55 }
                    Rectangle { width: 6; height: 2; color: root.accent; opacity: 0.45 }
                    Rectangle { width: 6; height: 2; color: root.accent; opacity: 0.35 }
                    Rectangle { width: 6; height: 2; color: root.accent; opacity: 0.25 }
                    Rectangle { width: 6; height: 2; color: "#3A4C566A" }
                    Rectangle { width: 6; height: 2; color: "#3A4C566A" }
                    Rectangle { width: 6; height: 2; color: "#3A4C566A" }
                    Rectangle { width: 6; height: 2; color: "#3A4C566A" }
                    Rectangle { width: 6; height: 2; color: "#3A4C566A" }
                }
                Text {
                    anchors.right: parent.right; anchors.rightMargin: 26
                    anchors.bottom: parent.bottom; anchors.bottomMargin: 16
                    text: "01101000 01101001"
                    color: "#3A4C566A"
                    font.family: root.fontMono
                    font.pixelSize: 8
                    font.letterSpacing: 2
                }
                Text {
                    anchors.right: parent.right; anchors.rightMargin: 24
                    anchors.top: parent.top; anchors.topMargin: 44
                    text: (root.wm === "—" || root.wm === "-" || root.wm.length === 0)
                          ? "wayland" : root.wm + " · wayland"
                    color: root.dim
                    font.family: root.fontMono
                    font.pixelSize: 11
                }
            }

            // ── шапка: дата ─────────────────────────────────────────────
            Rectangle {
                x: 842; y: 0; width: 350; height: 160
                color: "#F53B4252"
                border.width: 1; border.color: "#4A4C566A"

                Text {
                    anchors.left: parent.left; anchors.leftMargin: 22
                    anchors.top: parent.top; anchors.topMargin: 18
                    text: root.dashWeekday().toUpperCase()
                    color: root.accent
                    font.family: root.fontPixel
                    font.pixelSize: 9
                    font.letterSpacing: 2
                }
                Text {
                    anchors.left: parent.left; anchors.leftMargin: 20
                    anchors.top: parent.top; anchors.topMargin: 40
                    text: "" + root.dayNum
                    color: root.text
                    font.family: root.fontPixel
                    font.pixelSize: 64
                    font.weight: Font.Bold
                }
                Text {
                    anchors.left: parent.left; anchors.leftMargin: 148
                    anchors.top: parent.top; anchors.topMargin: 52
                    text: root.dashMonthFull(root.monthIdx)
                    color: root.text
                    font.family: root.fontPixel
                    font.pixelSize: 13
                }
                Text {
                    anchors.left: parent.left; anchors.leftMargin: 148
                    anchors.top: parent.top; anchors.topMargin: 80
                    text: "" + root.yearNum
                    color: root.dim
                    font.family: root.fontPixel
                    font.pixelSize: 13
                }
                Rectangle {
                    anchors.left: parent.left; anchors.leftMargin: 22
                    anchors.bottom: parent.bottom; anchors.bottomMargin: 18
                    width: 42; height: 2
                    color: root.accent; opacity: 0.55
                }
            }

            // ── железо: CPU ─────────────────────────────────────────────
            Rectangle {
                x: 0; y: 172; width: 262; height: 152
                color: "#F53B4252"
                border.width: 1; border.color: "#4A4C566A"

                Rectangle { y: 10; x: 10; width: 10; height: 2; color: root.accent; opacity: 0.35 }
                Rectangle { y: 10; x: 10; width: 2; height: 10; color: root.accent; opacity: 0.35 }
                Rectangle { y: 10; x: 242; width: 10; height: 2; color: root.accent; opacity: 0.35 }
                Rectangle { y: 10; x: 250; width: 2; height: 10; color: root.accent; opacity: 0.35 }
                Rectangle { y: 140; x: 10; width: 10; height: 2; color: root.accent; opacity: 0.35 }
                Rectangle { y: 132; x: 10; width: 2; height: 10; color: root.accent; opacity: 0.35 }
                Rectangle { y: 140; x: 242; width: 10; height: 2; color: root.accent; opacity: 0.35 }
                Rectangle { y: 132; x: 250; width: 2; height: 10; color: root.accent; opacity: 0.35 }

                Item {
                    x: 20; y: 14; width: 16; height: 16
                    Rectangle { anchors.centerIn: parent; width: 10; height: 10; color: "transparent"; border.width: 1; border.color: root.accent }
                    Rectangle { x: 4; y: 0; width: 2; height: 3; color: root.accent; opacity: 0.6 }
                    Rectangle { x: 10; y: 0; width: 2; height: 3; color: root.accent; opacity: 0.6 }
                    Rectangle { x: 4; y: 13; width: 2; height: 3; color: root.accent; opacity: 0.6 }
                    Rectangle { x: 10; y: 13; width: 2; height: 3; color: root.accent; opacity: 0.6 }
                    Rectangle { x: 0; y: 4; width: 3; height: 2; color: root.accent; opacity: 0.6 }
                    Rectangle { x: 13; y: 4; width: 3; height: 2; color: root.accent; opacity: 0.6 }
                    Rectangle { x: 0; y: 10; width: 3; height: 2; color: root.accent; opacity: 0.6 }
                    Rectangle { x: 13; y: 10; width: 3; height: 2; color: root.accent; opacity: 0.6 }
                }
                Text { x: 46; y: 16; text: "CPU"; color: root.dim; font.family: root.fontPixel; font.pixelSize: 9; font.letterSpacing: 1 }
                Text { x: 20; y: 40; text: root.tempTxt(root.cpuTemp); color: root.text; font.family: root.fontPixel; font.pixelSize: 28; font.weight: Font.Bold }
                Text { x: 0; y: 50; width: 240; horizontalAlignment: Text.AlignRight; text: root.cpu + "%"; color: root.accent; font.family: root.fontPixel; font.pixelSize: 14 }
                Rectangle { x: 20; y: 100; width: 222; height: 3; color: "#554C566A" }
                Rectangle { x: 20; y: 100; width: 222 * root.dashBar(root.cpu) / 100; height: 3; color: root.accent }
                Text { x: 20; y: 112; text: "загрузка"; color: root.dim; font.family: root.fontMono; font.pixelSize: 10 }
                Text { x: 20; y: 130; width: 222; elide: Text.ElideRight; text: root.cpuName === "—" ? "" : root.cpuName; color: root.dim; font.family: root.fontMono; font.pixelSize: 9 }
            }

            // ── железо: GPU ─────────────────────────────────────────────
            Rectangle {
                x: 0; y: 336; width: 262; height: 152
                color: "#F53B4252"
                border.width: 1; border.color: "#4A4C566A"

                Rectangle { y: 10; x: 10; width: 10; height: 2; color: root.accent; opacity: 0.35 }
                Rectangle { y: 10; x: 10; width: 2; height: 10; color: root.accent; opacity: 0.35 }
                Rectangle { y: 10; x: 242; width: 10; height: 2; color: root.accent; opacity: 0.35 }
                Rectangle { y: 10; x: 250; width: 2; height: 10; color: root.accent; opacity: 0.35 }
                Rectangle { y: 140; x: 10; width: 10; height: 2; color: root.accent; opacity: 0.35 }
                Rectangle { y: 132; x: 10; width: 2; height: 10; color: root.accent; opacity: 0.35 }
                Rectangle { y: 140; x: 242; width: 10; height: 2; color: root.accent; opacity: 0.35 }
                Rectangle { y: 132; x: 250; width: 2; height: 10; color: root.accent; opacity: 0.35 }

                Item {
                    x: 20; y: 14; width: 16; height: 16
                    Rectangle { anchors.centerIn: parent; width: 10; height: 10; color: "transparent"; border.width: 1; border.color: root.accent }
                    Rectangle { x: 4; y: 0; width: 2; height: 3; color: root.accent; opacity: 0.6 }
                    Rectangle { x: 10; y: 0; width: 2; height: 3; color: root.accent; opacity: 0.6 }
                    Rectangle { x: 4; y: 13; width: 2; height: 3; color: root.accent; opacity: 0.6 }
                    Rectangle { x: 10; y: 13; width: 2; height: 3; color: root.accent; opacity: 0.6 }
                    Rectangle { x: 0; y: 4; width: 3; height: 2; color: root.accent; opacity: 0.6 }
                    Rectangle { x: 13; y: 4; width: 3; height: 2; color: root.accent; opacity: 0.6 }
                    Rectangle { x: 0; y: 10; width: 3; height: 2; color: root.accent; opacity: 0.6 }
                    Rectangle { x: 13; y: 10; width: 3; height: 2; color: root.accent; opacity: 0.6 }
                }
                Text { x: 46; y: 16; text: "GPU"; color: root.dim; font.family: root.fontPixel; font.pixelSize: 9; font.letterSpacing: 1 }
                Text { x: 20; y: 40; text: root.tempTxt(root.gpuTemp); color: root.text; font.family: root.fontPixel; font.pixelSize: 28; font.weight: Font.Bold }
                Text { x: 0; y: 50; width: 240; horizontalAlignment: Text.AlignRight; text: root.loadTxt(root.gpuUtil); color: root.accent; font.family: root.fontPixel; font.pixelSize: 14 }
                Rectangle { x: 20; y: 100; width: 222; height: 3; color: "#554C566A" }
                Rectangle { x: 20; y: 100; width: 222 * root.dashBar(root.gpuUtil) / 100; height: 3; color: root.accent }
                Text { x: 20; y: 112; text: "загрузка"; color: root.dim; font.family: root.fontMono; font.pixelSize: 10 }
            }

            // ── железо: RAM ─────────────────────────────────────────────
            Rectangle {
                x: 0; y: 500; width: 262; height: 152
                color: "#F53B4252"
                border.width: 1; border.color: "#4A4C566A"

                Rectangle { y: 10; x: 10; width: 10; height: 2; color: root.accent; opacity: 0.35 }
                Rectangle { y: 10; x: 10; width: 2; height: 10; color: root.accent; opacity: 0.35 }
                Rectangle { y: 10; x: 242; width: 10; height: 2; color: root.accent; opacity: 0.35 }
                Rectangle { y: 10; x: 250; width: 2; height: 10; color: root.accent; opacity: 0.35 }
                Rectangle { y: 140; x: 10; width: 10; height: 2; color: root.accent; opacity: 0.35 }
                Rectangle { y: 132; x: 10; width: 2; height: 10; color: root.accent; opacity: 0.35 }
                Rectangle { y: 140; x: 242; width: 10; height: 2; color: root.accent; opacity: 0.35 }
                Rectangle { y: 132; x: 250; width: 2; height: 10; color: root.accent; opacity: 0.35 }

                Item {
                    x: 20; y: 14; width: 16; height: 16
                    Rectangle { x: 0; y: 2; width: 16; height: 10; color: "transparent"; border.width: 1; border.color: root.accent }
                    Rectangle { x: 4; y: 5; width: 1; height: 4; color: root.accent; opacity: 0.6 }
                    Rectangle { x: 8; y: 5; width: 1; height: 4; color: root.accent; opacity: 0.6 }
                    Rectangle { x: 12; y: 5; width: 1; height: 4; color: root.accent; opacity: 0.6 }
                    Rectangle { x: 4; y: 12; width: 2; height: 3; color: root.accent; opacity: 0.6 }
                    Rectangle { x: 10; y: 12; width: 2; height: 3; color: root.accent; opacity: 0.6 }
                }
                Text { x: 46; y: 16; text: "RAM"; color: root.dim; font.family: root.fontPixel; font.pixelSize: 9; font.letterSpacing: 1 }
                Text { x: 20; y: 44; text: root.ramUsed + "/" + root.ramTotal + "G"; color: root.text; font.family: root.fontPixel; font.pixelSize: 18; font.weight: Font.Bold }
                Text { x: 0; y: 48; width: 240; horizontalAlignment: Text.AlignRight; text: root.mem + "%"; color: root.accent; font.family: root.fontPixel; font.pixelSize: 14 }
                Rectangle { x: 20; y: 100; width: 222; height: 3; color: "#554C566A" }
                Rectangle { x: 20; y: 100; width: 222 * root.dashBar(root.mem) / 100; height: 3; color: root.accent }
                Text { x: 20; y: 112; text: "из " + root.ramTotal + " ГБ всего"; color: root.dim; font.family: root.fontMono; font.pixelSize: 10 }
            }

            // ── таймер ──────────────────────────────────────────────────
            Rectangle {
                x: 274; y: 172; width: 582; height: 150
                color: "#F53B4252"
                border.width: 1; border.color: "#4A4C566A"

                Text { x: 20; y: 16; text: "ТАЙМЕР"; color: root.dim; font.family: root.fontPixel; font.pixelSize: 9; font.letterSpacing: 1 }
                Rectangle { x: 20; y: 32; width: 26; height: 2; color: root.accent; opacity: 0.7 }

                Row {
                    x: 120; y: 10
                    spacing: 6
                    Repeater {
                        model: [5, 10, 25]
                        delegate: Rectangle {
                            required property int modelData
                            width: 34; height: 22
                            color: "transparent"
                            border.width: 1
                            border.color: root.timerPreset === modelData ? root.accent : root.dim
                            Text {
                                anchors.centerIn: parent
                                text: "" + modelData
                                color: root.timerPreset === modelData ? root.accent : root.dim
                                font.family: root.fontPixel
                                font.pixelSize: 8
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.timerStart(modelData)
                            }
                        }
                    }
                }

                Text {
                    x: 20; y: 38
                    text: root.timerFmt(root.timerLeft)
                    color: root.timerDone ? root.accent : root.text
                    font.family: root.fontPixel
                    font.pixelSize: 46
                    font.weight: Font.Bold
                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        onWheel: function(w) { root.timerNudge(w.angleDelta.y > 0 ? 60 : -60); }
                    }
                }
                Text {
                    x: 22; y: 106
                    text: root.timerDone
                        ? "время вышло · ■ — стоп, ↺ — сброс"
                        : ("из " + root.timerFmt(root.timerTotal) + " · колесо ±1 мин")
                    color: root.timerDone ? root.accent : root.dim
                    font.family: root.fontMono
                    font.pixelSize: 10
                }

                Rectangle {
                    x: 432; y: 34; width: 34; height: 34
                    color: "transparent"
                    border.width: 1; border.color: root.dim
                    Text { anchors.centerIn: parent; text: "↺"; color: root.muted; font.family: root.fontMono; font.pixelSize: 18 }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.timerReset() }
                }
                Rectangle {
                    x: 474; y: 24; width: 88; height: 52
                    color: "transparent"
                    border.width: 1; border.color: root.accent
                    Text {
                        anchors.centerIn: parent
                        text: root.timerDone ? "■" : (root.timerRunning ? "❚❚" : "▶")
                        color: root.accent
                        font.family: root.fontMono
                        font.pixelSize: 20
                    }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.timerToggle() }
                }

                Rectangle { x: 20; y: 128; width: 542; height: 3; color: "#554C566A" }
                Rectangle {
                    x: 20; y: 128; height: 3; color: root.accent
                    width: root.timerTotal > 0
                        ? 542 * Math.max(0, Math.min(1, root.timerLeft / root.timerTotal)) : 0
                }
            }

            // ── всё остальное: кадры + статус ───────────────────────────
            Rectangle {
                x: 274; y: 334; width: 582; height: 318
                color: "#F53B4252"
                border.width: 1; border.color: "#4A4C566A"

                Rectangle { x: 20; y: 16; width: 22; height: 2; color: root.accent; opacity: 0.7 }

                Column {
                    x: 20; y: 46; width: 336; spacing: 2
                    Repeater {
                        model: root.frames.slice(0, 6)
                        delegate: Rectangle {
                            required property var modelData
                            width: 336; height: 36
                            color: rowHover.containsMouse ? "#1F4C566A" : "#00000000"
                            Rectangle {
                                x: 0; y: 7; width: 2; height: 22
                                color: modelData.focused ? root.accent : "#00000000"
                            }
                            Text {
                                x: 12; anchors.verticalCenter: parent.verticalCenter
                                text: root.p2(modelData.n)
                                color: modelData.focused ? root.accent : root.dim
                                font.family: root.fontPixel
                                font.pixelSize: 10
                            }
                            Text {
                                x: 48; width: 244
                                anchors.verticalCenter: parent.verticalCenter
                                text: root.frameTitles(modelData)
                                color: modelData.focused ? root.text : root.muted
                                elide: Text.ElideRight
                                font.family: root.fontMono
                                font.pixelSize: 12
                            }
                            Text {
                                x: 298; width: 28; horizontalAlignment: Text.AlignRight
                                anchors.verticalCenter: parent.verticalCenter
                                text: modelData.count > 1 ? "×" + modelData.count : ""
                                color: root.accent
                                opacity: 0.7
                                font.family: root.fontPixel
                                font.pixelSize: 8
                            }
                            MouseArea {
                                id: rowHover
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.dashFocus(modelData.id)
                            }
                        }
                    }
                }
                Text {
                    x: 20; y: 46 + 6 * 38
                    visible: root.frames.length > 6
                    text: "+" + (root.frames.length - 6) + " ещё"
                    color: root.dim
                    font.family: root.fontPixel
                    font.pixelSize: 8
                }
                Text {
                    x: 20; y: parent.height - 24
                    text: root.frames.length === 0
                        ? "окон нет — Super+T откроет терминал"
                        : "клик по кадру — перейти"
                    color: root.dim
                    font.family: root.fontMono
                    font.pixelSize: 10
                }

                Column {
                    x: 372; y: 46; width: 190; spacing: 8

                    Item {
                        width: parent.width; height: 34
                        Text { text: "ЗВУК"; color: root.dim; font.family: root.fontPixel; font.pixelSize: 7; anchors.top: parent.top }
                        Text {
                            anchors.bottom: parent.bottom
                            text: root.isMuted === 1 ? "тишина" : (root.vol + "%")
                            color: root.isMuted === 1 ? root.dim : root.text
                            font.family: root.fontMono
                            font.pixelSize: 12
                        }
                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.toggleVolume()
                        }
                    }
                    Item {
                        width: parent.width; height: 34
                        Text { text: "СЕТЬ"; color: root.dim; font.family: root.fontPixel; font.pixelSize: 7; anchors.top: parent.top }
                        Text {
                            anchors.bottom: parent.bottom
                            text: root.net
                            color: root.text
                            font.family: root.fontMono
                            font.pixelSize: 12
                        }
                    }
                    Item {
                        width: parent.width; height: 34
                        Text { text: "РАСКЛАДКА"; color: root.dim; font.family: root.fontPixel; font.pixelSize: 7; anchors.top: parent.top }
                        Text {
                            anchors.bottom: parent.bottom
                            text: ("" + root.layout).toUpperCase()
                            color: root.text
                            font.family: root.fontMono
                            font.pixelSize: 12
                        }
                    }
                    Item {
                        width: parent.width; height: 34
                        Text { text: "ЗАПИСЬ"; color: root.dim; font.family: root.fontPixel; font.pixelSize: 7; anchors.top: parent.top }
                        Text {
                            anchors.bottom: parent.bottom
                            text: root.recording === 1 ? "● идёт" : "—"
                            color: root.recording === 1 ? "#BF616A" : root.dim
                            font.family: root.fontMono
                            font.pixelSize: 12
                        }
                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: if (root.recording === 1) root.roksiSh("driftshell-record")
                        }
                    }
                    Rectangle {
                        width: parent.width; height: 34
                        color: "transparent"
                        border.width: 1; border.color: "#6688C0D0"
                        Text {
                            anchors.centerIn: parent
                            text: "AI-панель  →"
                            color: root.accent
                            font.family: root.fontPixel
                            font.pixelSize: 8
                        }
                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.dashAi()
                        }
                    }
                }
            }

            // ── календарь ───────────────────────────────────────────────
            Rectangle {
                x: 868; y: 172; width: 324; height: 250
                color: "#F53B4252"
                border.width: 1; border.color: "#4A4C566A"

                Text { x: 18; y: 14; text: "КАЛЕНДАРЬ"; color: root.dim; font.family: root.fontPixel; font.pixelSize: 9; font.letterSpacing: 1 }
                Rectangle { x: 18; y: 30; width: 30; height: 2; color: root.accent; opacity: 0.7 }

                Row {
                    x: 18; y: 36; width: 288
                    Text {
                        width: 26
                        text: "‹"
                        color: root.muted
                        font.family: root.fontPixel
                        font.pixelSize: 14
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.dashShift(-1) }
                    }
                    Text {
                        width: 236
                        horizontalAlignment: Text.AlignHCenter
                        text: root.dashMonthName(root.dashMonth) + " " + root.dashYear
                        color: root.text
                        font.family: root.fontPixel
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                    }
                    Text {
                        width: 26
                        horizontalAlignment: Text.AlignRight
                        text: "›"
                        color: root.muted
                        font.family: root.fontPixel
                        font.pixelSize: 14
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.dashShift(1) }
                    }
                }

                Row {
                    x: 18; y: 64; width: 288
                    Repeater {
                        model: ["Пн","Вт","Ср","Чт","Пт","Сб","Вс"]
                        delegate: Text {
                            required property string modelData
                            width: 41
                            horizontalAlignment: Text.AlignHCenter
                            text: modelData
                            color: modelData === "Вс" ? "#5588C0D0" : root.dim
                            font.family: root.fontPixel
                            font.pixelSize: 7
                        }
                    }
                }

                Grid {
                    x: 18; y: 84
                    columns: 7
                    spacing: 0
                    Repeater {
                        model: root.dashCells()
                        delegate: Rectangle {
                            required property var modelData
                            width: 41; height: 23
                            color: "#00000000"
                            Text {
                                anchors.centerIn: parent
                                text: modelData === 0 ? "" : modelData
                                color: modelData === 0 ? root.dim
                                     : (root.dashIsToday(modelData) ? root.accent : root.muted)
                                font.family: root.fontPixel
                                font.pixelSize: 9
                                font.weight: root.dashIsToday(modelData) ? Font.Bold : Font.Normal
                            }
                            Rectangle {
                                visible: modelData !== 0 && root.dashIsToday(modelData)
                                width: 12; height: 2
                                color: root.accent
                                anchors.horizontalCenter: parent.horizontalCenter
                                anchors.bottom: parent.bottom
                                anchors.bottomMargin: 1
                            }
                        }
                    }
                }
            }

            // ── музыка ──────────────────────────────────────────────────
            Rectangle {
                x: 868; y: 434; width: 324; height: 172
                color: "#F53B4252"
                border.width: 1; border.color: "#4A4C566A"

                Text { x: 18; y: 14; text: "МУЗЫКА"; color: root.dim; font.family: root.fontPixel; font.pixelSize: 9; font.letterSpacing: 1 }
                Rectangle { x: 18; y: 30; width: 26; height: 2; color: root.accent; opacity: 0.7 }

                Rectangle {
                    x: 18; y: 38; width: 46; height: 46
                    color: "#1F4C566A"
                    border.width: 1; border.color: "#4A4C566A"
                    Image {
                        anchors.fill: parent
                        source: root.mprisPlayer ? root.mprisPlayer.trackArtUrl : ""
                        fillMode: Image.PreserveAspectCrop
                        visible: root.mprisPlayer && root.mprisPlayer.trackArtUrl.length > 0
                    }
                    Text {
                        anchors.centerIn: parent
                        text: "♪"
                        color: root.accent
                        font.family: root.fontMono
                        font.pixelSize: 20
                        visible: !(root.mprisPlayer && root.mprisPlayer.trackArtUrl.length > 0)
                    }
                }
                Text {
                    x: 74; y: 38; width: 232
                    text: root.mprisPlayer ? (root.mprisPlayer.trackTitle || "···") : "тишина"
                    color: root.mprisPlayer ? root.text : root.dim
                    elide: Text.ElideRight
                    font.family: root.fontMono
                    font.pixelSize: 12
                }
                Text {
                    x: 74; y: 58; width: 232
                    text: root.mprisPlayer ? (root.mprisPlayer.trackArtist || "") : "ничего не играет"
                    color: root.dim
                    elide: Text.ElideRight
                    font.family: root.fontMono
                    font.pixelSize: 10
                }
                Text {
                    anchors.right: parent.right; anchors.rightMargin: 18
                    anchors.top: parent.top; anchors.topMargin: 16
                    visible: root.mprisPlayer !== null
                    text: root.playerName(root.mprisPlayer)
                    color: root.dim
                    font.family: root.fontMono
                    font.pixelSize: 9
                }

                Rectangle {
                    x: 18; y: 98; width: 288; height: 3
                    visible: root.mprisPlayer !== null
                    color: "#554C566A"
                    Rectangle { width: parent.width * root.playFrac(); height: 3; color: root.accent }
                    MouseArea {
                        anchors.fill: parent
                        enabled: root.mprisPlayer !== null && root.playLen() > 0
                        cursorShape: Qt.PointingHandCursor
                        onClicked: function(m) {
                            if (root.mprisPlayer) { root.mprisPlayer.position = root.playLen() * (m.x / width); root.playerTick++; }
                        }
                    }
                }
                Text {
                    x: 18; y: 104
                    visible: root.mprisPlayer !== null
                    text: root.mprisPlayer ? root.fmtTime(root.playerPos()) : ""
                    color: root.dim
                    font.family: root.fontPixel
                    font.pixelSize: 7
                }
                Text {
                    x: 0; y: 104; width: 306; horizontalAlignment: Text.AlignRight
                    visible: root.mprisPlayer !== null
                    text: root.mprisPlayer ? root.fmtTime(root.playerLen()) : ""
                    color: root.dim
                    font.family: root.fontPixel
                    font.pixelSize: 7
                }

                Text {
                    x: 0; y: 126; width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    visible: root.mprisPlayer === null
                    text: "— плеер не запущен —"
                    color: root.dim
                    font.family: root.fontMono
                    font.pixelSize: 10
                }
                Text {
                    x: 18; y: 124; width: 34; height: 30
                    visible: root.mprisPlayer !== null
                    horizontalAlignment: Text.AlignHCenter
                    text: "⏮"
                    color: root.mprisPlayer ? root.muted : root.dim
                    font.family: root.fontMono
                    font.pixelSize: 16
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: if (root.mprisPlayer) root.mprisPlayer.previous() }
                }
                Text {
                    x: 62; y: 122; width: 44; height: 34
                    visible: root.mprisPlayer !== null
                    horizontalAlignment: Text.AlignHCenter
                    text: (root.mprisPlayer && root.mprisPlayer.isPlaying) ? "❚❚" : "▶"
                    color: root.accent
                    font.family: root.fontMono
                    font.pixelSize: 18
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: if (root.mprisPlayer) root.mprisPlayer.togglePlaying() }
                }
                Text {
                    x: 114; y: 124; width: 34; height: 30
                    visible: root.mprisPlayer !== null
                    horizontalAlignment: Text.AlignHCenter
                    text: "⏭"
                    color: root.mprisPlayer ? root.muted : root.dim
                    font.family: root.fontMono
                    font.pixelSize: 16
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: if (root.mprisPlayer) root.mprisPlayer.next() }
                }
            }

            // ── настройки ───────────────────────────────────────────────
            Rectangle {
                x: 868; y: 618; width: 166; height: 34
                color: "#F53B4252"
                border.width: 1; border.color: "#4A4C566A"
                Text {
                    x: 16; anchors.verticalCenter: parent.verticalCenter
                    text: "⚙  настройки"
                    color: root.muted
                    font.family: root.fontPixel
                    font.pixelSize: 9
                }
                Text {
                    id: dashCloseHint
                    anchors.right: parent.right; anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    text: "◆"
                    color: root.accent
                    font.family: root.fontMono
                    font.pixelSize: 10
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.dashSettings()
                }
                MouseArea {
                    anchors.fill: dashCloseHint
                    anchors.margins: -8
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.dashOpen = false
                }
            }

            // ── питание: lock / susp / rebt / off / exit ─────────────────
            Rectangle {
                x: 1042; y: 618; width: 150; height: 34
                color: "#F53B4252"
                border.width: 1; border.color: "#4A4C566A"
                Text {
                    x: 8; y: 3
                    text: "PWR"
                    color: root.dim
                    font.family: root.fontPixel
                    font.pixelSize: 6
                    opacity: 0.7
                }
                Repeater {
                    model: ["lock", "susp", "rebt", "off", "exit"]
                    Rectangle {
                        property string pact: modelData
                        y: 4
                        x: 34 + index * 22
                        width: 20; height: 26
                        radius: 0
                        color: root.powerPending === pact
                               ? "#3388C0D0" : "transparent"
                        border.width: root.powerPending === pact ? 1 : 0
                        border.color: "#889993B2"
                        Text {
                            anchors.centerIn: parent
                            text: pact
                            color: root.powerPending === pact
                                   ? root.accent : root.muted
                            font.family: root.fontMono
                            font.pixelSize: 7
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.runPower(pact)
                        }
                    }
                }
            }
        }

        // ── шторка настроек (⚙ внизу справа) ────────────────────────────
        Item {
            anchors.fill: parent
            visible: root.dashSetOpen

            Rectangle {
                anchors.fill: parent
                color: "#99000000"
                MouseArea {
                    anchors.fill: parent
                    onClicked: root.dashSetOpen = false
                }
            }

            Rectangle {
                width: 460; height: 340
                anchors.centerIn: parent
                scale: Math.min(parent.width / 1280, parent.height / 720)
                color: "#3B4252"
                border.width: 1; border.color: "#6688C0D0"

                Text {
                    x: 24; y: 22
                    text: "НАСТРОЙКИ"
                    color: root.text
                    font.family: root.fontPixel
                    font.pixelSize: 11
                    font.letterSpacing: 2
                }
                Rectangle { x: 24; y: 42; width: 34; height: 2; color: root.accent; opacity: 0.8 }
                Text {
                    anchors.right: parent.right; anchors.rightMargin: 24
                    anchors.top: parent.top; anchors.topMargin: 24
                    text: "roksi · settings.conf"
                    color: root.dim
                    font.family: root.fontMono
                    font.pixelSize: 10
                }

                Column {
                    x: 24; y: 60; width: 412; spacing: 2

                    Rectangle {
                        width: 412; height: 46
                        color: rowPlayer.containsMouse ? "#1F4C566A" : "#00000000"
                        Rectangle {
                            x: 0; y: 13; width: 20; height: 20
                            color: root.setShowPlayer === 1 ? root.accent : "transparent"
                            border.width: 1
                            border.color: root.setShowPlayer === 1 ? root.accent : root.dim
                            Text {
                                anchors.centerIn: parent
                                text: "✓"
                                color: "#2E3440"
                                font.family: root.fontPixel
                                font.pixelSize: 9
                                visible: root.setShowPlayer === 1
                            }
                        }
                        Text {
                            x: 36; anchors.verticalCenter: parent.verticalCenter
                            text: "Плеер в баре"
                            color: root.text
                            font.family: root.fontMono
                            font.pixelSize: 13
                        }
                        Text {
                            anchors.right: parent.right; anchors.rightMargin: 4
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.setShowPlayer === 1 ? "вкл" : "выкл"
                            color: root.setShowPlayer === 1 ? root.accent : root.dim
                            font.family: root.fontPixel
                            font.pixelSize: 8
                        }
                        MouseArea {
                            id: rowPlayer
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.setShowPlayer = root.setShowPlayer === 1 ? 0 : 1;
                                root.settingsSave();
                            }
                        }
                    }

                    Rectangle {
                        width: 412; height: 46
                        color: rowNet.containsMouse ? "#1F4C566A" : "#00000000"
                        Rectangle {
                            x: 0; y: 13; width: 20; height: 20
                            color: root.setShowNet === 1 ? root.accent : "transparent"
                            border.width: 1
                            border.color: root.setShowNet === 1 ? root.accent : root.dim
                            Text {
                                anchors.centerIn: parent
                                text: "✓"
                                color: "#2E3440"
                                font.family: root.fontPixel
                                font.pixelSize: 9
                                visible: root.setShowNet === 1
                            }
                        }
                        Text {
                            x: 36; anchors.verticalCenter: parent.verticalCenter
                            text: "Сеть в баре"
                            color: root.text
                            font.family: root.fontMono
                            font.pixelSize: 13
                        }
                        Text {
                            anchors.right: parent.right; anchors.rightMargin: 4
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.setShowNet === 1 ? "вкл" : "выкл"
                            color: root.setShowNet === 1 ? root.accent : root.dim
                            font.family: root.fontPixel
                            font.pixelSize: 8
                        }
                        MouseArea {
                            id: rowNet
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.setShowNet = root.setShowNet === 1 ? 0 : 1;
                                root.settingsSave();
                            }
                        }
                    }

                    Rectangle {
                        width: 412; height: 46
                        color: rowRec.containsMouse ? "#1F4C566A" : "#00000000"
                        Rectangle {
                            x: 0; y: 13; width: 20; height: 20
                            color: root.setShowRec === 1 ? root.accent : "transparent"
                            border.width: 1
                            border.color: root.setShowRec === 1 ? root.accent : root.dim
                            Text {
                                anchors.centerIn: parent
                                text: "✓"
                                color: "#2E3440"
                                font.family: root.fontPixel
                                font.pixelSize: 9
                                visible: root.setShowRec === 1
                            }
                        }
                        Text {
                            x: 36; anchors.verticalCenter: parent.verticalCenter
                            text: "Запись в баре"
                            color: root.text
                            font.family: root.fontMono
                            font.pixelSize: 13
                        }
                        Text {
                            anchors.right: parent.right; anchors.rightMargin: 4
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.setShowRec === 1 ? "вкл" : "выкл"
                            color: root.setShowRec === 1 ? root.accent : root.dim
                            font.family: root.fontPixel
                            font.pixelSize: 8
                        }
                        MouseArea {
                            id: rowRec
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.setShowRec = root.setShowRec === 1 ? 0 : 1;
                                root.settingsSave();
                            }
                        }
                    }

                    Rectangle {
                        width: 412; height: 46
                        color: rowWall.containsMouse ? "#1F4C566A" : "#00000000"
                        Text {
                            x: 0; anchors.verticalCenter: parent.verticalCenter
                            text: "ОБОИ"
                            color: root.dim
                            font.family: root.fontPixel
                            font.pixelSize: 9
                            font.letterSpacing: 1
                        }
                        Text {
                            anchors.right: parent.right; anchors.rightMargin: 4
                            anchors.verticalCenter: parent.verticalCenter
                            text: "следующие  →"
                            color: root.accent
                            font.family: root.fontMono
                            font.pixelSize: 12
                        }
                        MouseArea {
                            id: rowWall
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.nextWallpaper()
                        }
                    }
                }

                Rectangle {
                    x: 24; y: 300; width: 412; height: 1
                    color: "#334C566A"
                }
                Text {
                    x: 24; y: 312
                    text: "Esc — закрыть · меняется сразу"
                    color: root.dim
                    font.family: root.fontMono
                    font.pixelSize: 10
                }
            }
        }
    }

    // ═══════════════════════════ LAUNCHER ════════════════════════════════
    PanelWindow {
        anchors { top: true; bottom: true; left: true; right: true }
        color: "#00000000"
        exclusionMode: ExclusionMode.Ignore
        // Exclusive, а не OnDemand: on-demand фокус даётся только по клику,
        // а нам надо сразу при открытии (иначе набор уходит в приложение).
        // Бинды композитора при этом живы: driftwm матчит их ДО доставки
        // клиенту (проверено по input/keyboard.rs), так что Super-тап,
        // Super+Q и остальные работают поверх открытого пикера.
        // Закрытие: Enter (поиск), Escape (ниже), клик мимо.
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
        visible: root.launcherOpen
        // Автофокус поля поиска при открытии. (Keys на самом окне
        // НЕ работает — PanelWindow не Item, вешать только на потомков.)
        onVisibleChanged: if (visible) search.forceActiveFocus()
        // Клик мимо поиска — закрыть
        MouseArea {
            anchors.fill: parent
            onClicked: root.launcherOpen = false
        }

        // Всплывашка под баром, а не ящик по центру: компактно (высота
        // под ~7 строк), рядом с местом вызова, остальной экран свободен.
        Rectangle {
            width: 720
            height: 400
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            anchors.topMargin: 44
            radius: 0
            color: root.surface
            border.width: 1
            border.color: root.line

            MouseArea { anchors.fill: parent }  // глотаем клик, чтобы не закрывать

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 18
                spacing: 14

                // Поле поиска: рамка — это отдельный Rectangle, потому что
                // у TextInput свойства background нет (оно есть у TextField
                // из QtQuick.Controls), а подменять его пришлось бы костылём.
                Rectangle {
                    Layout.fillWidth: true
                    height: 42
                    radius: 0
                    color: root.bg
                    border.width: 1
                    border.color: search.activeFocus ? root.accent : root.line

                    // Подсказка отдельным Text: у TextInput в этой сборке
                    // нет ни placeholderText, ни background
                    Text {
                        anchors.left: parent.left
                        anchors.leftMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        visible: search.text.length === 0
                        text: "Поиск приложений…  (Enter — запустить, клик мимо — закрыть)"
                        color: root.dim
                        font.pixelSize: 14
                        font.family: root.fontPixel
                    }

                    TextInput {
                        id: search
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        verticalAlignment: TextInput.AlignVCenter
                        color: root.text
                        font.pixelSize: 14
                        font.family: root.fontPixel
                        selectByMouse: true
                        clip: true
                        onAccepted: root.runSelected()
                        onTextChanged: {
                            root.launchFilter = text;
                            root.selectedIndex = 0;
                            root.calcDebounceQ = text;
                            calcDebounce.restart();
                        }
                        // Стрелки ходят по selectedIndex с зацикливанием.
                        // TextInput однострочный — Up/Down свободны.
                        Keys.onUpPressed: {
                            var n = root.filteredApps().length;
                            if (n > 0) root.selectedIndex = ((root.selectedIndex - 1) % n + n) % n;
                        }
                        Keys.onDownPressed: {
                            var n = root.filteredApps().length;
                            if (n > 0) root.selectedIndex = (root.selectedIndex + 1) % n;
                        }
                        // Escape дублирует панельный: если фокус в поле —
                        // сработает тут, иначе всплывёт до PanelWindow.
                        Keys.onEscapePressed: root.launcherOpen = false
                    }

                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton
                        onClicked: search.forceActiveFocus()
                    }
                }

                Rectangle { Layout.fillWidth: true; height: 1; color: root.line }

                ListView {
                    id: appList
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    model: root.filteredApps()
                    spacing: 4
                    // Зацикливание стрелками: с последнего — на первое
                    keyNavigationWraps: true

                    // Пустой список — это либо загрузка (<1с), либо упавший
                    // appsProc. Молчать нельзя: иначе непонятно, работает или нет.
                    Text {
                        anchors.centerIn: parent
                        visible: appList.count === 0
                        text: "загрузка списка…"
                        color: root.dim
                        font.pixelSize: 12
                        font.family: root.fontPixel
                    }

                    delegate: Rectangle {
                        required property string name
                        required property string exec
                        required property string icon
                        required property int index
                        width: appList.width
                        height: 48
                        radius: 0
                        color: index === root.selectedIndex ? root.surfaceHi
                               : (rowMouse.containsMouse ? "#143B4252" : "transparent")

                        // Тинт-градиент справа: слева прозрачно, справа цвет.
                        // Фон всей строки тинтом НЕ заливаем — на нём не видно
                        // выделение (жалоба про PRISM и Chromium).
                        Rectangle {
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            width: 140
                            visible: root.appTint(name, exec).grad !== "transparent"
                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop { position: 0.0; color: "transparent" }
                                GradientStop { position: 1.0; color: root.appTint(name, exec).grad }
                            }
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            spacing: 10
                            // иконка приложения (путь резолвит driftshell-apps;
                            // file:// обязателен — голый путь QML не грузит).
                            // ВНИМАНИЕ: внутри RowLayout обычные width/height
                            // НЕ действуют — layout их переписывает, и картинка
                            // встаёт в натуральную величину (был гигант).
                            // Только Layout.preferred* + sourceSize.
                            Image {
                                Layout.preferredWidth: 24
                                Layout.preferredHeight: 24
                                sourceSize.width: 24
                                sourceSize.height: 24
                                source: icon.length > 0 ? "file://" + icon : ""
                                fillMode: Image.PreserveAspectFit
                                visible: icon.length > 0
                            }
                            Text {
                                Layout.fillWidth: true
                                text: name
                                color: root.appTint(name, exec).fg
                                font.pixelSize: 13
                                font.family: root.fontPixel
                                elide: Text.ElideRight
                            }
                        }

                        MouseArea {
                            id: rowMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: {
                                root.selectedIndex = index;
                                root.runExec(exec, name);
                                root.launcherOpen = false;
                                root.clearLauncherQuery();
                            }
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        text: "Rocksy Shell"
                        color: root.dim
                        font.pixelSize: 10
                        font.family: root.fontPixel
                    }
                    Item { Layout.fillWidth: true }
                    Text {
                        text: "SUPER — picker  •  SUPER+V — буфер обмена  •  клик мимо — закрыть"
                        color: root.dim
                        font.pixelSize: 10
                        font.family: root.fontPixel
                    }
                }
            }
        }
    }

    // ═══════════════════════ NOTIFICATION DAEMON ════════════════════════
    // Полноценный демон org.freedesktop.Notifications внутри шелла: тосты
    // справа сверху, слайд-ин/аут, критичные живут до клика. Ввод проходит
    // только в зоне тостов (window.mask по Item), остальное — сквозь.
    // Рис: радиус 0, Nord, Press Start 2P для имён, JetBrainsMono для тела.
    property var notifHist: []
    property bool notifDnd: false
    property bool notifPanelOpen: false

    NotificationServer {
        id: notifServer
        keepOnReload: true
        bodySupported: true
        bodyMarkupSupported: false
        actionsSupported: true
        actionIconsSupported: false
        imageSupported: false
        inlineReplySupported: false
        onNotification: (notif) => root.notifPush(notif)
    }

    ListModel { id: notifModel }

    function notifPush(notif) {
        var urg = Number(notif.urgency); // 0 Low, 1 Normal, 2 Critical
        var entry = {
            obj: notif,
            app: (notif.appName || "").slice(0, 24),
            sum: (notif.summary || "").replace(/[\r\n]+/g, " "),
            body: notif.body || "",
            urg: urg,
            glyph: root.glyphFor(notif.appIcon),
            timeout: (notif.expireTimeout > 0 && notif.expireTimeout <= 20000)
                        ? notif.expireTimeout : (urg >= 2 ? 0 : 5200)
        };
        // История: копия без живого объекта уведомления (действия после
        // expire всё равно мертвы), свежие — сверху, потолок 100.
        root.notifHist = [{ app: entry.app, sum: entry.sum, body: entry.body,
                            urg: urg, glyph: entry.glyph, ts: Date.now() }]
                         .concat(root.notifHist).slice(0, 100);
        // DND: в историю пишем, тост не показываем (крит — всегда).
        if (root.notifDnd && urg < 2) {
            notif.expire();
            return;
        }
        // Переполнение: выбрасываем самую старую некритичную.
        if (notifModel.count >= 5 && urg < 2) {
            var oldest = notifModel.get(0);
            if (oldest.obj) oldest.obj.expire();
            notifModel.remove(0);
        }
        notifModel.append(entry);
    }

    function notifClose(i, kind) {
        // ГАУРД от падения движка: делегат-призрак после remove-Transition
        // держит протухший index, и get() за пределами count уронял
        // quickshell SIGSEGV'ом в QQmlListModel::data (это убивало лоck
        // на Super+L, пока шелл мёртв — экран возвращался).
        if (i < 0 || i >= notifModel.count) {
            return;
        }
        var item = notifModel.get(i);
        if (item.obj) {
            if (kind === "expire") item.obj.expire();
            else item.obj.dismiss();
        }
        notifModel.remove(i);
    }

    // Тост без внешнего клиента (внутренние события: таймер и пр.).
    function notifManual(appName, summary, body, timeout) {
        root.notifHist = [{ app: appName, sum: summary, body: body,
                            urg: 1, glyph: "◷", ts: Date.now() }]
                         .concat(root.notifHist).slice(0, 100);
        if (root.notifDnd) return;
        notifModel.append({ obj: null, app: appName, sum: summary, body: body,
                            urg: 1, glyph: "◷", timeout: timeout });
    }

    PanelWindow {
        id: notifWindow
        anchors { top: true; bottom: true; left: true; right: true }
        color: "#00000000"
        exclusionMode: ExclusionMode.Ignore
        visible: notifModel.count > 0
        // Клики идут только в зону тостов, всё остальное — сквозь.
        mask: Region { item: notifStrip }

        ListView {
            id: notifStrip
            anchors { top: parent.top; right: parent.right }
            anchors.topMargin: 42
            anchors.rightMargin: 10
            width: 392
            height: contentHeight
            spacing: 8
            interactive: false
            clip: false
            model: notifModel

            // Слайд справа + fade-in; уход — слайд вправо + fade-out;
            // оставшиеся тосты плавно поднимаются (displaced).
            add: Transition {
                NumberAnimation { property: "x"; from: 430; duration: 280; easing.type: Easing.OutCubic }
                NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 220 }
            }
            remove: Transition {
                NumberAnimation { property: "x"; to: 440; duration: 240; easing.type: Easing.InCubic }
                NumberAnimation { property: "opacity"; to: 0; duration: 190 }
            }
            displaced: Transition {
                NumberAnimation { properties: "y"; duration: 280; easing.type: Easing.OutCubic }
            }

            delegate: Rectangle {
                id: toastItem
                readonly property int myIndex: index
                readonly property bool isCrit: model.urg >= 2
                width: 384
                height: toastCol.implicitHeight + 22
                color: root.bg
                border.width: 1
                border.color: toastItem.isCrit ? "#BF616A" : root.line
                opacity: toastItemHover.containsMouse ? 1.0 : 0.96
                radius: 0

                // Полоска срочности слева: крит — красная, обычное — акцент.
                Rectangle {
                    x: 0; y: 0
                    width: 3; height: parent.height
                    color: toastItem.isCrit ? "#BF616A" : root.accent
                    opacity: toastItem.isCrit ? 1.0 : 0.75
                }

                // Хит-зона тоста: под контентом (объявлена раньше Column),
                // чтобы кнопки действий были поверх и кликались первыми.
                MouseArea {
                    id: toastItemHover
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.notifClose(toastItem.myIndex, "dismiss")
                }

                Column {
                    id: toastCol
                    x: 14
                    y: 11
                    width: parent.width - 28
                    spacing: 4

                    Row {
                        spacing: 7
                        Text {
                            text: model.glyph.length > 0 ? model.glyph : "◆"
                            color: root.accent
                            font.pixelSize: 11
                            font.family: root.fontPixel
                        }
                        Text {
                            text: model.app.length > 0 ? model.app : "notify-send"
                            color: root.dim
                            font.pixelSize: 8
                            font.family: root.fontPixel
                            font.letterSpacing: 1
                            elide: Text.ElideRight
                            width: 300
                        }
                        Text {
                            text: toastItem.isCrit ? "!!! " : ""
                            color: "#BF616A"
                            font.pixelSize: 8
                            font.family: root.fontPixel
                        }
                    }

                    Text {
                        width: parent.width
                        visible: model.sum.length > 0
                        text: model.sum
                        color: root.text
                        font.pixelSize: 12
                        font.family: root.fontPixel
                        wrapMode: Text.WordWrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                    }

                    Text {
                        width: parent.width
                        visible: model.body.length > 0
                        text: model.body
                        color: root.text
                        opacity: 0.85
                        font.pixelSize: 12
                        font.family: root.fontMono
                        wrapMode: Text.WordWrap
                        maximumLineCount: 3
                        elide: Text.ElideRight
                    }

                    Row {
                        spacing: 6
                        Repeater {
                            model: Math.min(toastItem.obj ? toastItem.obj.actions.length : 0, 2)
                            delegate: Row {
                                spacing: 0
                                Text {
                                    text: " ["
                                    color: root.dim
                                    font.pixelSize: 10
                                    font.family: root.fontMono
                                }
                                Text {
                                    text: toastItem.obj.actions[index].text
                                    color: root.accent
                                    font.pixelSize: 10
                                    font.family: root.fontMono
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            toastItem.obj.actions[index].invoke();
                                            root.notifClose(toastItem.myIndex, "dismiss");
                                        }
                                    }
                                }
                                Text {
                                    text: "] "
                                    color: root.dim
                                    font.pixelSize: 10
                                    font.family: root.fontMono
                                }
                            }
                        }
                    }
                }

                // Таймер авто-истечения: критичные живут до клика.
                // Bindings interval/running на model.* переоцениваются на
                // вымирающем делегате (remove-Transition со старым index) и
                // роняли движок SIGSEGV'ом в QQmlListModel::data — это были
                // «Super+L не работает»: лок поднимался, PAM ждал пароль,
                // таймер тоста убивал шелл и лок-сёрфейс исчезал. Теперь
                // конфигурация одноразовая в onCompleted, без live-биндов.
                Timer {
                    id: toastExpiry
                    Component.onCompleted: {
                        let t = 5200;
                        try {
                            t = model.timeout > 0 ? model.timeout : 5200;
                        } catch (e) {}
                        toastExpiry.interval = t;
                        try {
                            if (model.urg < 2) {
                                toastExpiry.start();
                            }
                        } catch (e) {}
                    }
                    onTriggered: {
                        if (toastItem.myIndex < 0 ||
                            toastItem.myIndex >= notifModel.count) {
                            return;
                        }
                        root.notifClose(toastItem.myIndex, "expire");
                    }
                }
            }
        }
    }

    // История уведомлений (сигнал notif) + DND-тоггл в шапке. Esc/клик мимо — закрыть.
    PanelWindow {
        anchors { top: true; right: true }
        margins { top: 42; right: 10 }
        implicitWidth: 430
        implicitHeight: 520
        color: root.surface
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
        visible: root.notifPanelOpen

        Shortcut {
            sequences: ["Esc"]
            onActivated: root.notifPanelOpen = false
        }

        Rectangle {
            anchors.fill: parent
            color: root.surface
            border.width: 1
            border.color: root.line

            MouseArea { anchors.fill: parent }

            Column {
                anchors.fill: parent
                anchors.margins: 14
                spacing: 10

                Row {
                    width: parent.width
                    spacing: 10
                    Text {
                        text: "уведомления"
                        color: root.text
                        font.pixelSize: 13
                        font.family: root.fontPixel
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Text {
                        text: root.notifHist.length > 0 ? "(" + root.notifHist.length + ")" : ""
                        color: root.dim
                        font.pixelSize: 11
                        font.family: root.fontPixel
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Item { width: parent.width - 260 }
                    Text {
                        text: root.notifDnd ? "DND вкл" : "DND выкл"
                        color: root.notifDnd ? root.accent : root.dim
                        font.pixelSize: 11
                        font.family: root.fontPixel
                        anchors.verticalCenter: parent.verticalCenter
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.handleSignalLine("dnd")
                        }
                    }
                    Text {
                        text: "очистить"
                        color: root.dim
                        font.pixelSize: 11
                        font.family: root.fontPixel
                        anchors.verticalCenter: parent.verticalCenter
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.notifHist = []
                        }
                    }
                }

                ListView {
                    width: parent.width
                    height: parent.height - 44
                    clip: true
                    spacing: 8
                    model: root.notifHist
                    delegate: Rectangle {
                        required property var modelData
                        width: parent.width
                        height: histCol.implicitHeight + 16
                        color: root.bg
                        border.width: 1
                        border.color: modelData.urg >= 2 ? "#BF616A" : root.line
                        Column {
                            id: histCol
                            x: 10
                            y: 8
                            width: parent.width - 20
                            spacing: 3
                            Row {
                                spacing: 7
                                Text {
                                    text: modelData.glyph && modelData.glyph.length > 0 ? modelData.glyph : "◆"
                                    color: root.accent
                                    font.pixelSize: 11
                                    font.family: root.fontPixel
                                }
                                Text {
                                    text: modelData.app && modelData.app.length > 0 ? modelData.app : "notify-send"
                                    color: root.dim
                                    font.pixelSize: 9
                                    font.family: root.fontPixel
                                    elide: Text.ElideRight
                                    width: 200
                                }
                                Text {
                                    text: modelData.ts ? Qt.formatDateTime(new Date(modelData.ts), "hh:mm") : ""
                                    color: root.dim
                                    font.pixelSize: 9
                                    font.family: root.fontPixel
                                }
                            }
                            Text {
                                width: parent.width
                                visible: modelData.sum && modelData.sum.length > 0
                                text: modelData.sum || ""
                                color: root.text
                                font.pixelSize: 12
                                font.family: root.fontPixel
                                wrapMode: Text.Wrap
                                maximumLineCount: 2
                                elide: Text.ElideRight
                            }
                            Text {
                                width: parent.width
                                visible: modelData.body && modelData.body.length > 0
                                text: modelData.body
                                color: root.text
                                opacity: 0.85
                                font.pixelSize: 11
                                font.family: root.fontMono
                                wrapMode: Text.Wrap
                                maximumLineCount: 3
                                elide: Text.ElideRight
                            }
                        }
                    }
                }

                Text {
                    visible: root.notifHist.length === 0
                    text: "пусто — уведомления появятся здесь"
                    color: root.dim
                    font.pixelSize: 11
                    font.family: root.fontPixel
                }
            }
        }
    }

    // ══════════════════════════ LOCK (Super+L) ═══════════════════════════
    // ext_session_lock_v1: при локе композитор закрывает все выходы и отдаёт
    // клавиатуру эксклюзивно. Рис: тёмный фон, большие часы, дата, поле
    // пароля «буллетами». Разлочка — PAM (системный пароль юзера).
    // Сигнал lock приходит из oxide (Super+L → ox_signal("lock")).
    // ВАЖНО: содержимое WlSessionLockSurface инстанцируется как отдельный
    // компонент — `root.*` и внешние id там не видны, поэтому всё	local:
    // литеральные цвета/шрифты (тот же Nord), PamContext внутри.
    property bool lockOpen: false

    WlSessionLock {
        id: sessionLock
        locked: root.lockOpen
        // Безопасное завершение: внезапная смерть шелла не станет «мёртвым
        // локом» (композитор остался бы рисовать цвет и не пустить вход).
        Component.onDestruction: if (locked) locked = false

        WlSessionLockSurface {
            id: lockSurface
            color: "#0a1010"

            property bool pwFail: false
            property string pwBusyLabel: ""

            function pwDoShake() {
                pwShakeAnim.x = 10;
                pwShakeBack.restart();
            }

            Component.onCompleted: {
                pamCtx.start();
                pwInput.forceActiveFocus();
            }

            Rectangle { anchors.fill: parent; color: "#060a0a"; opacity: 0.9 }

            Column {
                anchors.centerIn: parent
                spacing: 16

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Qt.formatDateTime(new Date(), "HH:mm:ss")
                    color: "#ECEFF4"
                    font.family: root.fontPixel
                    font.pixelSize: 40
                    font.weight: Font.DemiBold
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Qt.formatDate(new Date(), "dddd, d MMMM")
                    color: "#D8DEE9"
                    font.family: root.fontPixel
                    font.pixelSize: 9
                    font.letterSpacing: 2
                }

                Item { width: 1; height: 4 }

                // Поле пароля: буллеты, шейк при промахе.
                Rectangle {
                    id: pwBox
                    width: 300
                    height: 42
                    color: "#3B4252"
                    border.width: 1
                    border.color: lockSurface.pwFail ? "#BF616A"
                                : (pwInput.activeFocus ? "#88C0D0" : "#4C566A")

                    transform: Translate {
                        id: pwShakeAnim
                        x: 0
                        Behavior on x { NumberAnimation { duration: 60 } }
                    }

                    TextInput {
                        id: pwInput
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        clip: true
                        echoMode: TextInput.Password
                        color: "#ECEFF4"
                        font.family: root.fontMono
                        font.pixelSize: 15
                        verticalAlignment: TextInput.AlignVCenter
                        onAccepted: if (pamCtx.responseRequired && text.length > 0) {
                            lockSurface.pwBusyLabel = "проверяю…";
                            pamCtx.respond(text);
                        }
                        Keys.onEscapePressed: text = ""
                    }

                    // Заглушка, когда поле пусто.
                    Text {
                        visible: pwInput.text.length === 0
                        text: "password —"
                        color: "#4C566A"
                        font.family: root.fontMono
                        font.pixelSize: 14
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.leftMargin: 14
                    }
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: lockSurface.pwFail ? "неверный пароль — снова"
                                 : (lockSurface.pwBusyLabel.length > 0 ? lockSurface.pwBusyLabel
                                                                       : "enter — unlock · esc — clear")
                    color: lockSurface.pwFail ? "#BF616A" : "#4C566A"
                    font.family: root.fontPixel
                    font.pixelSize: 8
                    font.letterSpacing: 1
                }
            }

            Timer {
                id: pwShakeBack
                interval: 70
                repeat: false
                onTriggered: pwShakeAnim.x = 0
            }

            PamContext {
                id: pamCtx
                config: "login"
                onCompleted: function(result) {
                    lockSurface.pwBusyLabel = "";
                    if (result === PamResult.Success) {
                        pwInput.text = "";
                        root.lockOpen = false;
                    } else {
                        pwInput.text = "";
                        lockSurface.pwDoShake();
                        lockSurface.pwFail = true;
                        if (result !== PamResult.MaxTries) pamCtx.start();
                        pwInput.forceActiveFocus();
                    }
                }
            }

            // Подпись снизу: юзер (как в дашбордах).
            Text {
                anchors { right: parent.right; bottom: parent.bottom }
                anchors.margins: 18
                text: "◆ " + (Quickshell.env("USER") || "user")
                color: "#4C566A"
                font.family: root.fontPixel
                font.pixelSize: 8
                font.letterSpacing: 1
            }
        }
    }

    // ═══════════════════════════ PLAYER POPUP     // ═══════════════════════════ PLAYER POPUP ══════════════════════════
    // По эскизу: арт + имя/артист + "откуда" (выбор плеера), таймлайн
    // с ручкой (клик — мотать), большие кнопки. Ширина фикс 380.
    PanelWindow {
        anchors { top: true; bottom: true; left: true; right: true }
        color: "#00000000"
        exclusionMode: ExclusionMode.Ignore
        visible: root.playerOpen && root.mprisPlayer !== null
        // Попап встаёт строго под текстом трека в баре (mapToItem в сцену —
        // обе панели фулскрин, координаты совпадают), с клампом от края.
        onVisibleChanged: {
            if (visible && trackText) playerBox.x = Math.max(4,
                Math.min(width - 384, trackText.mapToGlobal(0, 0).x));
        }
        MouseArea {
            anchors.fill: parent
            onClicked: { root.playerOpen = false; root.playerPickOpen = false; }
        }

        Rectangle {
            id: playerBox
            width: 380
            height: playerCol.implicitHeight + 24
            anchors.top: parent.top
            anchors.topMargin: 44
            radius: 0
            color: root.surface
            border.width: 1
            border.color: root.line

            MouseArea { anchors.fill: parent }

            Column {
                id: playerCol
                anchors.fill: parent
                anchors.margins: 12
                spacing: 10
                Row {
                    width: parent.width
                    spacing: 12
                    // арт 64: грузим trackArtUrl (http/file), иначе нотка
                    Rectangle {
                        width: 64; height: 64
                        color: root.bg
                        border.width: 1
                        border.color: root.line
                        Image {
                            anchors.fill: parent
                            anchors.margins: 1
                            source: root.mprisPlayer ? root.mprisPlayer.trackArtUrl : ""
                            fillMode: Image.PreserveAspectCrop
                            cache: false
                        }
                        Text {
                            anchors.centerIn: parent
                            visible: !(root.mprisPlayer && root.mprisPlayer.trackArtUrl.length > 0)
                            text: "\u266a"
                            color: root.dim
                            font.pixelSize: 24
                            font.family: root.fontPixel
                        }
                    }
                    Column {
                        width: parent.width - 76 - 110
                        spacing: 4
                        anchors.verticalCenter: parent.verticalCenter
                        Text {
                            width: parent.width
                            text: root.mprisPlayer ? (root.mprisPlayer.trackTitle || "···") : ""
                            color: root.text
                            font.family: root.fontPixel
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }
                        Text {
                            width: parent.width
                            text: root.mprisPlayer ? (root.mprisPlayer.trackArtist || "") : ""
                            color: root.muted
                            font.family: root.fontPixel
                            font.pixelSize: 11
                            elide: Text.ElideRight
                        }
                    }
                    // "откуда": текущий плеер + дропдаун
                    Column {
                        width: 110
                        spacing: 4
                        Text {
                            width: parent.width
                            text: "\u25bd " + root.playerName(root.mprisPlayer)
                            color: root.muted
                            font.family: root.fontPixel
                            font.pixelSize: 10
                            elide: Text.ElideRight
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.playerPickOpen = !root.playerPickOpen
                            }
                        }
                        Repeater {
                            model: root.playerPickOpen ? Mpris.players.values : []
                            delegate: Text {
                                required property var modelData
                                required property int index
                                width: 110
                                text: root.playerName(modelData)
                                color: index === root.playerIdx ? root.accent : root.text
                                font.family: root.fontPixel
                                font.pixelSize: 10
                                elide: Text.ElideRight
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        root.playerIdx = index;
                                        root.playerPickOpen = false;
                                    }
                                }
                            }
                        }
                    }
                }
                // Таймлайн: время, полоса с точками + заливка + ручка, время
                Row {
                    width: parent.width
                    spacing: 8
                    Text {
                        text: root.fmtTime(root.playerPos())
                        color: root.muted
                        font.family: root.fontPixel
                        font.pixelSize: 10
                    }
                    Item {
                        width: parent.width - 100
                        height: 12
                        anchors.verticalCenter: parent.verticalCenter
                        // пунктир-остаток
                        Repeater {
                            model: 38
                            delegate: Rectangle {
                                required property int index
                                x: index * 8
                                y: 5
                                width: 2
                                height: 2
                                color: root.dim
                            }
                        }
                        // заливка прошедшего
                        Rectangle {
                            height: 2
                            y: 5
                            width: parent.width * (root.playerLen() > 0
                                ? Math.max(0, Math.min(1, root.playerPos() / root.playerLen())) : 0)
                            color: root.accent
                        }
                        // ручка
                        Rectangle {
                            x: parent.width * (root.playerLen() > 0
                                ? Math.max(0, Math.min(1, root.playerPos() / root.playerLen())) : 0) - 5
                            y: 1
                            width: 10
                            height: 10
                            radius: 0
                            color: root.accent
                            border.width: 1
                            border.color: root.text
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: function(mouse) {
                                var len = root.playerLen();
                                if (root.mprisPlayer && len > 0) {
                                    root.mprisPlayer.position = (mouse.x / width) * len;
                                    root.playerTick++;
                                }
                            }
                        }
                    }
                    Text {
                        text: root.fmtTime(root.playerLen())
                        color: root.muted
                        font.family: root.fontPixel
                        font.pixelSize: 10
                    }
                }
                // Большие кнопки
                Row {
                    spacing: 32
                    anchors.horizontalCenter: parent.horizontalCenter
                    Text {
                        text: "\u25c0"
                        color: root.muted
                        font.pixelSize: 24
                        font.family: root.fontPixel
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: if (root.mprisPlayer) root.mprisPlayer.previous()
                        }
                    }
                    Text {
                        text: (root.mprisPlayer && root.mprisPlayer.isPlaying) ? "\u25a0\u25a0" : "\u25b6"
                        color: root.accent
                        font.pixelSize: 24
                        font.family: root.fontPixel
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: if (root.mprisPlayer) root.mprisPlayer.togglePlaying()
                        }
                    }
                    Text {
                        text: "\u25b6"
                        color: root.muted
                        font.pixelSize: 24
                        font.family: root.fontPixel
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: if (root.mprisPlayer) root.mprisPlayer.next()
                        }
                    }
                }
            }
        }
    }

    // ═══════════════════════════ CALENDAR ═════════════════════════════════
    // Всплывашка под баром: квадратный циферблат + дата + сетка месяца.
    // Закрытие кликом мимо. Фокус клавиатуры не нужен (кнопок с вводом нет),
    // поэтому только клики — им фокус не требуется.
    PanelWindow {
        // Якоря на все 4 стороны (как у лаунчера): окно во весь экран, иначе
        // клики мимо бокса (ниже 450px) вообще не попадают в окно и закрыть
        // кликом нельзя. implicitHeight тут не нужен — высота от якорей.
        anchors { top: true; bottom: true; left: true; right: true }
        color: "#00000000"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
        visible: root.calendarOpen
        MouseArea {
            anchors.fill: parent
            onClicked: root.calendarOpen = false
        }

        Rectangle {
            width: 380
            height: 400
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            anchors.topMargin: 44
            radius: 0
            color: root.surface
            border.width: 1
            border.color: root.line

            MouseArea { anchors.fill: parent }

            Column {
                anchors.fill: parent
                anchors.margins: 16
                spacing: 12

                // верх: циферблат + дата
                Row {
                    spacing: 16
                    // квадратный циферблат 110x110
                    Rectangle {
                        width: 110; height: 110
                        color: root.bg
                        border.width: 1
                        border.color: root.line
                        // риски по кругу (три длинные другим цветом)
                        Repeater {
                            model: 12
                            delegate: Rectangle {
                                required property int index
                                width: index % 3 === 0 ? 3 : 1.5
                                height: index % 3 === 0 ? 10 : 6
                                color: index % 3 === 0 ? root.accent : root.dim
                                x: 55 + 46 * Math.sin(index * Math.PI / 6) - width / 2
                                y: 55 - 46 * Math.cos(index * Math.PI / 6) - height / 2
                            }
                        }
                        // часовая
                        Rectangle {
                            width: 5; height: 26
                            color: root.text
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.bottom: parent.verticalCenter
                            transform: Rotation {
                                origin.x: 2.5; origin.y: 26
                                angle: (root.hours % 12) * 30 + root.mins * 0.5
                            }
                        }
                        // минутная
                        Rectangle {
                            width: 3.5; height: 38
                            color: root.text
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.bottom: parent.verticalCenter
                            transform: Rotation {
                                origin.x: 1.75; origin.y: 38
                                angle: root.mins * 6
                            }
                        }
                        // секундная
                        Rectangle {
                            width: 1.5; height: 42
                            color: "#BF616A"
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.bottom: parent.verticalCenter
                            transform: Rotation {
                                origin.x: 0.75; origin.y: 42
                                angle: root.secs * 6
                            }
                        }
                        // ось
                        Rectangle {
                            width: 7; height: 7
                            radius: 0
                            color: root.accent
                            anchors.centerIn: parent
                        }
                    }
                    // дата текстом
                    Column {
                        spacing: 2
                        anchors.verticalCenter: parent.verticalCenter
                        Text {
                            text: {
                                var d = new Date();
                                var days = ["Воскресенье","Понедельник","Вторник","Среда",
                                            "Четверг","Пятница","Суббота"];
                                return days[d.getDay()];
                            }
                            color: root.accent
                            font.pixelSize: 13
                            font.family: root.fontPixel
                            font.weight: Font.DemiBold
                        }
                        Text {
                            text: {
                                var d = new Date();
                                return "" + d.getDate();
                            }
                            color: root.text
                            font.pixelSize: 40
                            font.family: root.fontPixel
                            font.weight: Font.Bold
                        }
                        Text {
                            text: {
                                var d = new Date();
                                var months = ["января","февраля","марта","апреля","мая","июня",
                                              "июля","августа","сентября","октября","ноября","декабря"];
                                return months[d.getMonth()] + " " + d.getFullYear();
                            }
                            color: root.muted
                            font.pixelSize: 13
                            font.family: root.fontPixel
                        }
                    }
                }

                Rectangle { width: parent.width; height: 1; color: root.line }

                // шапка месяца: ‹ Октябрь 2026 ›
                Row {
                    width: parent.width
                    Text {
                        width: 30
                        text: "‹"
                        color: root.muted
                        font.pixelSize: 18
                        font.family: root.fontPixel
                        font.weight: Font.Bold
                        MouseArea { anchors.fill: parent; onClicked: root.calShift(-1) }
                    }
                    Text {
                        width: parent.width - 60
                        horizontalAlignment: Text.AlignHCenter
                        text: root.calTitle()
                        color: root.text
                        font.pixelSize: 14
                        font.family: root.fontPixel
                        font.weight: Font.DemiBold
                    }
                    Text {
                        width: 30
                        horizontalAlignment: Text.AlignRight
                        text: "›"
                        color: root.muted
                        font.pixelSize: 18
                        font.family: root.fontPixel
                        font.weight: Font.Bold
                        MouseArea { anchors.fill: parent; onClicked: root.calShift(1) }
                    }
                }

                // дни недели
                Row {
                    width: parent.width
                    spacing: 2
                    Repeater {
                        model: ["Пн","Вт","Ср","Чт","Пт","Сб","Вс"]
                        delegate: Text {
                            required property string modelData
                            width: 48
                            horizontalAlignment: Text.AlignHCenter
                            text: modelData
                            color: root.dim
                            font.pixelSize: 11
                            font.weight: Font.Bold
                        }
                    }
                }

                // сетка месяца
                Grid {
                    columns: 7
                    spacing: 2
                    Repeater {
                        model: root.calCells()
                        delegate: Rectangle {
                            required property var modelData
                            width: 48; height: 28
                            color: {
                                if (modelData === 0) return "#00000000";
                                return root.isToday(modelData) ? root.accent : "#00000000";
                            }
                            Text {
                                anchors.centerIn: parent
                                text: modelData === 0 ? "" : modelData
                                color: {
                                    if (modelData === 0) return root.dim;
                                    return root.isToday(modelData) ? root.bg : root.text;
                                }
                                font.pixelSize: 12
                                font.family: root.fontPixel
                                font.weight: root.isToday(modelData) ? Font.Bold : Font.Normal
                            }
                        }
                    }
                }
            }
        }
    }

    // ═══════════════════════════ CLIPBOARD ═══════════════════════════════
    // История буфера (персистентная, cliphist). Картинки — лениво: в списке
    // только строки вида "[[ binary data 177 B png 64x64 ]]", декодирование
    // в /tmp — лишь по клику на строке (фотки не тормозят открытие).
    // Клик по тексту: скопировать назад + закрыть. Клик по картинке: превью;
    // клик по превью: скопировать + закрыть. Поиск фильтрует по превью.
    Process {
        id: clipProc
        command: ["bash", "-lc", "$HOME/.local/bin/driftshell-clip list"]
        running: false
        stdout: StdioCollector { id: clipOut; waitForEnd: false }
    }
    Process {
        id: clipShow
        running: false
        stdout: StdioCollector { id: clipShowOut; waitForEnd: false }
    }
    // Мини-превью картинок (см. driftshell-clip thumbs): отдельный процесс,
    // чтобы полноразмерный список не ждал декодирования. Кеш на диске —
    // повторное открытие панели отдаёт карту мгновенно.
    Process {
        id: clipThumbsProc
        command: ["bash", "-lc", "$HOME/.local/bin/driftshell-clip thumbs"]
        running: false
        stdout: StdioCollector { id: clipThumbsOut; waitForEnd: false }
    }

    function clipFiltered() {
        var q = root.clipFilter.trim().toLowerCase();
        if (q.length === 0) return clipEntries;
        var out = [];
        var i;
        for (i = 0; i < clipEntries.length; i++) {
            if (clipEntries[i].preview.toLowerCase().indexOf(q) >= 0) out.push(clipEntries[i]);
        }
        return out;
    }

    function clipCopy(cid, closeAfter) {
        if (!(/^\d+$/.test(cid))) return;
        roksiSh("$HOME/.local/bin/driftshell-clip copy " + cid);
        if (closeAfter) root.clipboardOpen = false;
    }

    PanelWindow {
        anchors { top: true; bottom: true; left: true; right: true }
        color: "#00000000"
        exclusionMode: ExclusionMode.Ignore
        // Exclusive как у лаунчера: иначе Esc уходит в приложение под панелью
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
        visible: root.clipboardOpen
        onVisibleChanged: {
            if (visible) {
                root.clipPreview = "";
                root.clipFilter = "";
                clipSearch.text = "";
                clipProc.running = true;
                clipThumbsProc.running = true;
                clipSearch.forceActiveFocus();
            }
        }
        MouseArea {
            anchors.fill: parent
            onClicked: root.clipboardOpen = false
        }

        Rectangle {
            width: 720
            height: 440
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            anchors.topMargin: 44
            radius: 0
            color: root.surface
            border.width: 1
            border.color: root.line

            MouseArea { anchors.fill: parent }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 14
                spacing: 10

                Rectangle {
                    Layout.fillWidth: true
                    height: 42
                    radius: 0
                    color: root.bg
                    border.width: 1
                    border.color: clipSearch.activeFocus ? root.accent : root.line

                    Text {
                        anchors.left: parent.left
                        anchors.leftMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        visible: clipSearch.text.length === 0
                        text: "Поиск по истории…  (Enter — скопировать первое)"
                        color: root.dim
                        font.pixelSize: 14
                        font.family: root.fontPixel
                    }

                    TextInput {
                        id: clipSearch
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        verticalAlignment: TextInput.AlignVCenter
                        color: root.text
                        font.pixelSize: 14
                        font.family: root.fontPixel
                        selectByMouse: true
                        clip: true
                        onAccepted: {
                            var m = root.clipFiltered();
                            if (m.length > 0) root.clipCopy(m[0].cid, true);
                        }
                        onTextChanged: root.clipFilter = text
                        Keys.onEscapePressed: root.clipboardOpen = false
                    }

                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton
                        onClicked: clipSearch.forceActiveFocus()
                    }
                }

                // превью картинки (только по клику — ленивый рендер)
                Image {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 170
                    visible: root.clipPreview.length > 0
                    source: root.clipPreview
                    fillMode: Image.PreserveAspectFit
                    cache: false
                    MouseArea {
                        anchors.fill: parent
                        onClicked: {
                            // копируем то, что смотрим: id — из пути показать нельзя,
                            // поэтому храним текущий cid превью
                            if (root.clipPreviewCid !== "") root.clipCopy(root.clipPreviewCid, true);
                        }
                    }
                }

                ListView {
                    id: clipList
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    model: root.clipFiltered()
                    spacing: 4
                    keyNavigationWraps: true

                    delegate: Rectangle {
                        required property string cid
                        required property string kind
                        required property string preview
                        required property int index
                        width: clipList.width
                        height: 40
                        radius: 0
                        color: index === clipList.currentIndex ? root.surfaceHi : "transparent"

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            spacing: 10
                            // мини-превью для картинок; пока не готово кеш —
                            // иконка-заглушка
                            Image {
                                visible: kind === "image" && root.clipThumbs[cid] !== undefined
                                source: (kind === "image" && root.clipThumbs[cid] !== undefined)
                                        ? root.clipThumbs[cid] : ""
                                Layout.preferredWidth: 56
                                Layout.preferredHeight: 28
                                fillMode: Image.PreserveAspectFit
                                cache: false
                            }
                            Text {
                                visible: !(kind === "image" && root.clipThumbs[cid] !== undefined)
                                text: kind === "image" ? "🖼" : "ab"
                                color: kind === "image" ? root.accent : root.dim
                                font.pixelSize: 15
                                font.family: root.fontPixel
                            }
                            Text {
                                Layout.fillWidth: true
                                text: kind === "image" ? "изображение" : preview
                                color: root.text
                                font.pixelSize: 12
                                font.family: root.fontPixel
                                elide: Text.ElideRight
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (kind === "image") {
                                    // лениво: декодируем только выбранную
                                    clipShow.command = ["bash", "-lc",
                                        "$HOME/.local/bin/driftshell-clip show " + cid];
                                    clipShow.running = true;
                                    root.clipPreviewCid = cid;
                                } else {
                                    root.clipCopy(cid, true);
                                }
                            }
                            onEntered: clipList.currentIndex = index
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        text: "Rocksy буфер"
                        color: root.dim
                        font.pixelSize: 10
                        font.family: root.fontPixel
                    }
                    Item { Layout.fillWidth: true }
                    Text {
                        text: "клик по тексту — скопировать  •  клик по картинке — превью"
                        color: root.dim
                        font.pixelSize: 10
                        font.family: root.fontPixel
                    }
                }
            }
        }
    }

    // ═══════════════════════ COLOR PICKER ═════════════════════════════
    // Frozen-кадр + лупа за курсором. Левый HEX, правый HSV, колесо зум.
    // Быстрый сэмплер: постоянный Process (stdin) — один раз стартует
    // по готовности кадра и отвечает мгновенно, без форка на движение мыши.
    Process {
        id: pickCap
        running: false
        stdout: StdioCollector {
            id: pickCapOut
            waitForEnd: false
            // Мета захвата ("W H") прилетает один раз за открытие. Парсим
            // СРАЗУ по событию: тик 250мс (а по факту и того реже) давал
            // секундную задержку между нажатием и появлением картинки.
            // Срез по pickCapSeen отсекает строки прошлых захватов.
            onDataChanged: {
                if (!root.colorOpen || root.pickW > 0) return;
                var full = pickCapOut.text || "";
                if (full.length <= root.pickCapSeen) return;
                var cap = full.slice(root.pickCapSeen);
                if (cap.trim().length === 0) return;
                var cl = cap.trim().split("\n").pop().trim().split(" ");
                if (cl.length < 2) return;
                root.pickW = parseInt(cl[0]) || 0;
                root.pickH = parseInt(cl[1]) || 0;
                if (root.pickW > 0) {
                    root.pickImg = "file://" + (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/roksi-pick/screen.png";
                    if (!pixServe.running) {
                        pixServe.command = ["bash", "-lc", "$HOME/.local/bin/driftshell-pixel serve"];
                        pixServe.running = true;
                    }
                }
            }
        }
    }
    Process {
        id: pixServe
        stdinEnabled: true
        running: false
        stdout: StdioCollector {
            id: pixServeOut
            waitForEnd: false
            onDataChanged: {
                var lines = (pixServeOut.text || "").split("\n");
                for (var i = lines.length - 1; i >= 0; i--) {
                    var sp = lines[i].trim().split(" ");
                    if (sp.length >= 3) {
                        var r = parseInt(sp[0]), g = parseInt(sp[1]), b = parseInt(sp[2]);
                        if (!isNaN(r) && !isNaN(g) && !isNaN(b)) {
                            root.pickRgb = r + " " + g + " " + b;
                            root.pickHex = root.rgbHex(r, g, b);
                            root.pickHsv = root.rgbHsv(r, g, b);
                            break;
                        }
                    }
                }
            }
        }
    }

    function openColorPick() {
        root.pickW = 0; root.pickH = 0;
        root.pickImg = ""; root.pickHex = ""; root.pickRgb = ""; root.pickHsv = "";
        root.pickZoomIdx = 0;
        // сэмплер стартует ТОЛЬКО из тика по свежей мете (иначе два писателя
        // в один PNG: serve со своим автозахватом + cap — рваные кадры).
        if (pixServe.running) { pixServe.running = false; }
        root.pickCapSeen = (pickCapOut.text || "").length;
        pickCap.command = ["bash", "-lc", "$HOME/.local/bin/driftshell-pixel cap"];
        pickCap.running = true;
        root.colorOpen = true;
    }

    function rgbHex(r, g, b) {
        function h(v) {
            var s2 = Math.round(v).toString(16).toUpperCase();
            return s2.length < 2 ? "0" + s2 : s2;
        }
        return "#" + h(r) + h(g) + h(b);
    }

    function rgbHsv(r, g, b) {
        r /= 255; g /= 255; b /= 255;
        var mx = Math.max(r, g, b), mn = Math.min(r, g, b), d = mx - mn, h = 0;
        if (d !== 0) {
            if (mx === r) h = 60 * (((g - b) / d) % 6);
            else if (mx === g) h = 60 * ((b - r) / d + 2);
            else h = 60 * ((r - g) / d + 4);
        }
        if (h < 0) h += 360;
        return Math.round(h) + " " + Math.round((mx === 0 ? 0 : d / mx * 100))
               + " " + Math.round(mx * 100);
    }

    PanelWindow {
        anchors { top: true; bottom: true; left: true; right: true }
        color: "#00000000"
        exclusionMode: ExclusionMode.Ignore
        // Exclusive, а не OnDemand как у бара: полноэкранному модальному
        // пикеру нужен гарантированный клавиатурный фокус, иначе Escape
        // уходит в приложение под ним и панель не закрыть. Лаунчер уже
        // так делает — там Esc работает, здесь теперь тоже.
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
        visible: root.colorOpen
        onVisibleChanged: {
            if (visible) {
                pickFocus.forceActiveFocus();
            } else {
                if (pixServe.running) pixServe.running = false;
            }
        }

        Image {
            anchors.fill: parent
            source: root.pickImg
            cache: false
            fillMode: Image.Stretch
            visible: root.pickImg.length > 0
        }

        Item {
            id: pickFocus
            focus: true
            activeFocusOnTab: false
            Keys.onEscapePressed: { root.colorOpen = false; if (pixServe.running) pixServe.running = false; }
        }

        Rectangle { width: parent.width; height: 1; y: root.pickY; color: root.accent; opacity: 0.6 }
        Rectangle { width: 1; height: parent.height; x: root.pickX; color: root.accent; opacity: 0.6 }

        Rectangle {
            width: 180; height: 180
            x: Math.max(4, Math.min(parent.width - 184, root.pickX + 28))
            y: Math.max(4, Math.min(parent.height - 184, root.pickY + 28))
            color: "black"
            border.width: 1
            border.color: root.accent
            Image {
                anchors.fill: parent
                source: root.pickImg
                cache: false
                visible: root.pickImg.length > 0
                sourceClipRect: {
                    if (root.pickW <= 0) return Qt.rect(0, 0, 1, 1);
                    var z = root.pickZooms[root.pickZoomIdx];
                    var c = 180 / z;
                    var x0 = Math.max(0, Math.min(root.pickW - c, Math.round(root.pickX - c / 2)));
                    var y0 = Math.max(0, Math.min(root.pickH - c, Math.round(root.pickY - c / 2)));
                    return Qt.rect(x0, y0, Math.min(c, root.pickW), Math.min(c, root.pickH));
                }
            }
            Rectangle { width: 5; height: 5; anchors.centerIn: parent; color: "#00000000"; border.width: 1; border.color: "white" }
        }

        Rectangle {
            width: 300; height: 64
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom; anchors.bottomMargin: 24
            radius: 0; color: root.surface; border.width: 1; border.color: root.line
            Row {
                anchors.fill: parent; anchors.margins: 10; spacing: 12
                Rectangle { width: 44; height: 44; color: root.pickHex.length > 0 ? root.pickHex : "transparent"; border.width: 1; border.color: root.line }
                Column {
                    spacing: 2; anchors.verticalCenter: parent.verticalCenter
                    Text { text: root.pickHex.length > 0 ? root.pickHex : "···"; color: root.text; font.pixelSize: 16; font.weight: Font.DemiBold; font.family: root.fontPixel }
                    Text { text: root.pickRgb.length > 0 ? (root.pickRgb + "   " + root.pickHsv) : "наведи на точку"; color: root.muted; font.pixelSize: 11; font.family: root.fontPixel }
                }
            }
        }

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.CrossCursor
            onPositionChanged: function(mouse) {
                root.pickX = mouse.x;
                root.pickY = mouse.y;
                if (pixServe.running) pixServe.write(Math.round(mouse.x) + " " + Math.round(mouse.y) + "\n");
            }
            onClicked: function(mouse) {
                if (root.pickHex.length === 0) return;
                if (mouse.button === Qt.LeftButton)
                    roksiSh("printf '%s' '" + root.pickHex + "' | wl-copy");
                else
                    roksiSh("printf '%s' '" + root.pickHsv + "' | wl-copy");
                root.colorOpen = false;
            }
            onWheel: function(wheel) {
                if (wheel.angleDelta.y > 0) root.pickZoomIdx = (root.pickZoomIdx + 1) % 3;
                else root.pickZoomIdx = (root.pickZoomIdx + 2) % 3;
            }
        }
    }
    // Рисовалка теперь на тоггле: Super+G включает/выключает режим,
    // штрихи рисуются мышью (клик-протяжка) и привязаны к окнам.
    // Демон driftshell-hold больше не нужен — бинды обрабатывает driftwm.

    // Коммит текущего штриха: кнопку отпустили — штрих остался.
    function drawCommit() {
        if (root.curPts.length > 0 && !root.erasing) {
            // Тап без протяжки — ТОЧКА, а не коротенькая тонкая линия:
            // штрих, не ушедший дальше ~6 экранных пикселей от первой
            // точки, схлопывается в неё (рисуется кружком, см. onPaint).
            var cpts = root.curPts;
            if (cpts.length > 1) {
                var zc = root.strokeZoom || 1, small = true;
                for (var ci = 1; ci < cpts.length; ci++) {
                    var cdx = (cpts[ci][0] - cpts[0][0]) * zc;
                    var cdy = (cpts[ci][1] - cpts[0][1]) * zc;
                    if (cdx * cdx + cdy * cdy > 36) { small = false; break; }
                }
                if (small) cpts = [cpts[0]];
            }
            var all = root.strokes.slice();
            // Привязка: окно > воркспейс > место. wx/wy — центр окна на
            // момент коммита (дальше обновляется в handleStateLine):
            // если окно закроют, штрих останется здесь же на воркспейсе.
            all.push({ color: root.penHex(), w: 4, win: root.curWin,
                       ws: root.curWs, wx: root.strokeWinX, wy: root.strokeWinY,
                       pts: cpts });
            root.strokes = all;
            root.drawDbg("commit win=" + root.curWin + " ws=" + root.curWs
                         + " pts=" + cpts.length);
        }
        root.curPts = [];
        root.curWin = -1;
        root.strokeActive = false;
        root.strokeShift = false;
        root.drawMismatch = false;
        drawCanvas.requestPaint();
    }

    // ═══════════════════════════ DRAW OVERLAY ═══════════════════════════
    // Режим-тоггл (Super+G): включил — рисуешь мышью как человек (зажал
    // кнопку, провёл, отпустил), выключил — оверлей снова сквозной.
    // Штрих, начатый на окне, хранится в координатах ЭТОГО ОКНА (смещение
    // от центра, Y-up) и едет вместе с окном; штрих на пустом холсте — в
    // координатах холста. Экранные точки пересчитываются из camera/zoom
    // (driftshell-state), поэтому панорама и зум двигают рисунок вместе
    // с содержимым.
    // Ластик стирает штрих ЦЕЛИКОМ (а не выгрызает точки — так было криво),
    // дистанция — до отрезка между соседними точками, а не до точек:
    // быстрые движения больше не проскакивают мимо.
    // Тап без протяжки — точка-кружок; Shift в движении — прямая от якоря.
    // Привязка штриха: окно (едет за ним, воркспейс — его текущий) >
    // воркспейс, где нарисован > место на ленте (driftwm: координаты
    // холста без модели воркспейсов — виден везде, решает камера).
    function distSeg(px, py, ax, ay, bx, by) {
        var dx = bx - ax, dy = by - ay;
        var l2 = dx * dx + dy * dy;
        var t = (l2 === 0) ? 0 : ((px - ax) * dx + (py - ay) * dy) / l2;
        t = Math.max(0, Math.min(1, t));
        var cx = ax + t * dx - px, cy = ay + t * dy - py;
        return Math.sqrt(cx * cx + cy * cy);
    }
    function winById(id) {
        for (var i = 0; i < root.windows.length; i++)
            if (root.windows[i].id === id) return root.windows[i];
        return null;
    }
    function screenToCanvas(sx, sy) {
        var z = root.zoom || 1;
        return [(sx - drawCanvas.width / 2) / z + root.camX,
                root.camY - (sy - drawCanvas.height / 2) / z];
    }
    // Окно под курсором (список приходит в порядке фокуса — верхнее первым).
    function winAt(sx, sy) {
        var z = root.zoom || 1;
        for (var i = 0; i < root.windows.length; i++) {
            var w = root.windows[i];
            if (!w.w || !w.h) continue;
            var x1 = (w.x - w.w / 2 - root.camX) * z + drawCanvas.width / 2;
            var x2 = (w.x + w.w / 2 - root.camX) * z + drawCanvas.width / 2;
            var y1 = (root.camY - (w.y + w.h / 2)) * z + drawCanvas.height / 2;
            var y2 = (root.camY - (w.y - w.h / 2)) * z + drawCanvas.height / 2;
            if (sx >= x1 && sx <= x2 && sy >= y1 && sy <= y2) return w;
        }
        return null;
    }
    // Виден ли штрих сейчас. Есть модель воркспейсов (oxide): штрих на
    // окне следует за окном и виден на ЕГО воркспейсе; штрих по пустому
    // месту — только на воркспейсе, где нарисован. Нет модели (driftwm,
    // wsCount==0) — видны все: место на ленте задают координаты холста.
    function strokeShown(s) {
        if (root.wsCount <= 0) return true;
        if (s.win >= 0) {
            var w = root.winById(s.win);
            if (w) return !w.frame || w.frame === root.wsCurrent;
        }
        return !s.ws || s.ws === root.wsCurrent;
    }
    // Экранные точки штриха; пусто — окно закрылось и места не осталось.
    // frozen=true — активный штрих: пересчитываем по трансформации,
    // замороженной в beginStroke, а не по текущей камере. Иначе запоздавший
    // репейнт перерисовывает уже нарисованное по новой камере — линия
    // «отстреливает» вверх/вниз на ровном месте.
    function strokeScreenPts(s, frozen) {
        var w = (s.win >= 0) ? root.winById(s.win) : null;
        var wx = 0, wy = 0;
        if (s.win >= 0) {
            if (frozen && s.win === root.curWin) {
                // Активный штрих: даже если окно уже уехало в новом
                // снапшоте, держим его на замороженном месте — иначе
                // нарисованное дёргается вместе с окном посреди линии.
                wx = root.strokeWinX; wy = root.strokeWinY;
            }
            else if (w) { wx = w.x; wy = w.y; }
            // Окно закрылось/пропало: рисунок остаётся на последнем
            // месте окна в его воркспейсе (wx/wy), а не исчезает.
            else if (s.wx !== undefined) { wx = s.wx; wy = s.wy; }
            else return [];
        }
        var camX = frozen ? root.strokeCamX : root.camX;
        var camY = frozen ? root.strokeCamY : root.camY;
        var z = (frozen ? root.strokeZoom : root.zoom) || 1;
        var out = [];
        for (var i = 0; i < s.pts.length; i++) {
            var cx = (s.win >= 0) ? wx + s.pts[i][0] : s.pts[i][0];
            var cy = (s.win >= 0) ? wy + s.pts[i][1] : s.pts[i][1];
            out.push([(cx - camX) * z + drawCanvas.width / 2,
                      (camY - cy) * z + drawCanvas.height / 2]);
        }
        return out;
    }
    function beginStroke(sx, sy) {
        var w = root.winAt(sx, sy);
        root.curWin = w ? w.id : -1;
        // Воркспейс штриха: у окна — его кадр, по пустому месту — текущий.
        root.curWs = w ? (w.frame || root.wsCurrent) : root.wsCurrent;
        // Фиксируем систему координат на весь штрих: события камеры/окон,
        // прилетающие между движениями мыши, больше не ломают линию.
        root.strokeCamX = root.camX;
        root.strokeCamY = root.camY;
        root.strokeZoom = root.zoom || 1;
        root.strokeWinX = w ? w.x : 0;
        root.strokeWinY = w ? w.y : 0;
        root.curPts = [];
        root.strokeActive = true;
        root.drawMismatch = false;
        root.drawDbg("begin win=" + root.curWin + " at " + sx.toFixed(1) + "," + sy.toFixed(1)
                     + " cam=" + root.camX + "," + root.camY + "@" + root.zoom
                     + " wpos=" + root.strokeWinX + "," + root.strokeWinY);
        root.drawTo(sx, sy);
    }
    function eraseAt(x, y) {
        var r = 28, kept = [], i, j, changed = false;
        for (i = 0; i < root.strokes.length; i++) {
            var s = root.strokes[i];
            // Чужие воркспейсы ластик не трогает: их проекции совпадают
            // с текущим экраном и сносили бы невидимое отсюда.
            if (!root.strokeShown(s)) { kept.push(s); continue; }
            var pts = root.strokeScreenPts(s);
            var hit = false;
            if (pts.length === 1) {
                var dx = pts[0][0] - x, dy = pts[0][1] - y;
                if (dx * dx + dy * dy <= r * r) hit = true;
            } else {
                for (j = 0; j < pts.length - 1 && !hit; j++)
                    if (root.distSeg(x, y, pts[j][0], pts[j][1],
                                     pts[j + 1][0], pts[j + 1][1]) <= r) hit = true;
            }
            if (hit) changed = true;
            else kept.push(s);
        }
        if (changed) root.strokes = kept;
        // Репейнт ВСЕГДА: иначе кольцо хитбокса висит на месте, пока
        // ластик ничего не задевает.
        drawCanvas.requestPaint();
    }
    // Точка экрана → координаты штриха (окно или холст). Штрих НЕ режем на
    // куски по дороге: частичный коммит рисовался живой камерой, а хвост —
    // замороженной, и на стыке получался скачок. Один штрих = один объект.
    // Shift: прямая от якоря к курсору (якорь — первая точка штриха, а при
    // нажатии Shift посреди движения — последняя точка перед ним).
    function drawTo(sx, sy, shift) {
        var w = (root.curWin >= 0) ? root.winById(root.curWin) : null;
        if (root.curWin >= 0 && !w) {
            // Окно исчезло посреди штриха — дальше рисуем по холсту.
            root.drawDbg("window gone mid-stroke win=" + root.curWin);
            root.curWin = -1;
            root.curPts = [];
        }
        var z = root.strokeZoom || 1;
        var cx = (sx - drawCanvas.width / 2) / z + root.strokeCamX;
        var cy = root.strokeCamY - (sy - drawCanvas.height / 2) / z;
        var px = (root.curWin >= 0) ? cx - root.strokeWinX : cx;
        var py = (root.curWin >= 0) ? cy - root.strokeWinY : cy;
        var pts = root.curPts;
        if (pts.length === 0) {
            pts.push([px, py]);
            root.strokeAnchorX = px; root.strokeAnchorY = py;
            root.strokeAnchorIdx = 0;
            root.strokeShift = false;
        } else if (shift && !root.strokeShift) {
            // Shift только что нажали: якорь — последняя нарисованная
            // точка, дальше прямая от неё к курсору.
            root.strokeAnchorX = pts[pts.length - 1][0];
            root.strokeAnchorY = pts[pts.length - 1][1];
            root.strokeAnchorIdx = pts.length - 1;
            root.strokeShift = true;
            root.curPts = pts.slice(0, root.strokeAnchorIdx + 1);
            root.curPts.push([px, py]);
        } else if (shift) {
            // Прямая: всё после якоря заменяется одним отрезком до курсора.
            root.curPts = pts.slice(0, root.strokeAnchorIdx + 1);
            if (px !== root.strokeAnchorX || py !== root.strokeAnchorY)
                root.curPts.push([px, py]);
        } else {
            root.strokeShift = false;
            var step = 3 / z;
            var lx = pts[pts.length - 1][0], ly = pts[pts.length - 1][1];
            var dx = px - lx, dy = py - ly;
            var d = Math.sqrt(dx * dx + dy * dy);
            if (d * z > 40)
                root.drawDbg("jump " + (d * z).toFixed(0) + "px win=" + root.curWin
                             + " " + lx.toFixed(1) + "," + ly.toFixed(1)
                             + " -> " + px.toFixed(1) + "," + py.toFixed(1));
            if (d > step) {
                var n = Math.floor(d / step), k;
                for (k = 1; k <= n; k++)
                    pts.push([lx + dx * k / n, ly + dy * k / n]);
            } else if (d * z >= 0.35) {
                // На высоком polling не копим по сотне почти одинаковых
                // точек: шаг меньше 0.35 экранного пикселя не виден.
                pts.push([px, py]);
            }
        }
        drawCanvas.requestPaint();
    }

    // Видимость НЕ зависит от режима: штрихи остаются на экране и после
    // выключения рисовалки. Ввод (MouseArea) — только в режиме, иначе
    // оверлей съедал бы все клики.
    PanelWindow {
        anchors { top: true; bottom: true; left: true; right: true }
        color: "#00000000"
        exclusionMode: ExclusionMode.Ignore
        // Сквозной ввод, когда режим выключен: окно видно (штрихи), а клики
        // идут мимо в приложения. В режиме рисования — полный регион.
        // Свойство из нашего форка quickshell (WlrLayershell.passthrough).
        WlrLayershell.passthrough: !root.drawing
        // Фокус клавиатуры нужен, чтобы Qt видела модификаторы событий
        // мыши: без wl_keyboard enter/focus состояние Shift не обновляется
        // и mouse.modifiers в MouseArea всегда 0 (прямые на Shift не
        // работали). В режиме рисования ввод и так модальный, фокус
        // приложению вернётся при выключении режима.
        WlrLayershell.keyboardFocus: root.drawing
                                     ? WlrKeyboardFocus.Exclusive
                                     : WlrKeyboardFocus.None
        visible: root.drawing || root.strokes.length > 0

        Canvas {
            id: drawCanvas
            anchors.fill: parent
            onPaint: {
                var ctx = getContext("2d");
                ctx.clearRect(0, 0, width, height);
                ctx.lineCap = "round";
                ctx.lineJoin = "round";
                var i, j;
                function stroke(s, col) {
                    if (s.pts.length === 0) return;
                    // Активный штрих живёт в замороженном зуме, готовый —
                    // в текущем: толщина должна совпадать с его точками.
                    var lw = s.w * ((s.frozen ? root.strokeZoom : root.zoom) || 1);
                    if (s.pts.length === 1) {
                        // Точка по тапу: залитый кружок диаметром с толщину
                        // пера, а не вырожденный в нитку отрезок.
                        ctx.fillStyle = col;
                        ctx.beginPath();
                        ctx.arc(s.pts[0][0], s.pts[0][1],
                                Math.max(2, lw / 2), 0, Math.PI * 2);
                        ctx.fill();
                        return;
                    }
                    ctx.strokeStyle = col;
                    ctx.lineWidth = lw;
                    ctx.beginPath();
                    ctx.moveTo(s.pts[0][0], s.pts[0][1]);
                    for (j = 1; j < s.pts.length; j++) ctx.lineTo(s.pts[j][0], s.pts[j][1]);
                    ctx.stroke();
                }
                for (i = 0; i < root.strokes.length; i++) {
                    // Штрихи чужих воркспейсов не рисуем (привязка — см.
                    // strokeShown); на driftwm видимы все.
                    if (!root.strokeShown(root.strokes[i])) continue;
                    var sp = root.strokeScreenPts(root.strokes[i]);
                    if (sp.length > 0)
                        stroke({ w: root.strokes[i].w, pts: sp },
                               root.strokes[i].color);
                }
                // Кольцо хитбокса ластика (r=28 = eraseAt): двойное — чёрное
                // широкое + белое тонкое. На белом видно чёрное, на чёрном —
                // белое, на сером — оба. QML-Rectangle так не умеет.
                // Видно и в тоггл-ластике, и просто пока зажата правая кнопка.
                if (root.drawing && (root.erasing || root.rightHeld)) {
                    ctx.save();
                    ctx.beginPath();
                    ctx.arc(root.drawX, root.drawY, 28, 0, Math.PI * 2);
                    ctx.strokeStyle = "black";
                    ctx.lineWidth = 3;
                    ctx.stroke();
                    ctx.beginPath();
                    ctx.arc(root.drawX, root.drawY, 28, 0, Math.PI * 2);
                    ctx.strokeStyle = "white";
                    ctx.lineWidth = 1;
                    ctx.stroke();
                    ctx.restore();
                }
                var cp = root.curPts.length > 0
                    ? root.strokeScreenPts({ win: root.curWin, pts: root.curPts }, true)
                    : [];
                if (cp.length > 0) {
                    stroke({ w: 4, pts: cp, frozen: true },
                           root.erasing ? "#00000000" : root.penHex());
                    // Если живая трансформация уже уехала от замороженной,
                    // фиксируем это в логе (переход через 2px, не каждый кадр).
                    if (root.strokeActive) {
                        var lp = root.strokeScreenPts({ win: root.curWin, pts: root.curPts });
                        var md = 0;
                        if (lp.length === cp.length) {
                            for (var mi = 0; mi < lp.length; mi++) {
                                var mdx = lp[mi][0] - cp[mi][0];
                                var mdy = lp[mi][1] - cp[mi][1];
                                var mdd = Math.sqrt(mdx * mdx + mdy * mdy);
                                if (mdd > md) md = mdd;
                            }
                        }
                        if (md > 2 && !root.drawMismatch) {
                            root.drawMismatch = true;
                            root.drawDbg("frozen/live mismatch " + md.toFixed(1)
                                         + "px pts=" + cp.length + " win=" + root.curWin);
                        } else if (md <= 2 && root.drawMismatch) {
                            root.drawMismatch = false;
                            root.drawDbg("frozen/live aligned again");
                        }
                    }
                }
            }
        }

        MouseArea {
            anchors.fill: parent
            enabled: root.drawing
            hoverEnabled: true
            // Рисуем как человек: зажал кнопку — ведёшь, отпустил — штрих
            // остался. Тап без протяжки — точка, Shift в движении — прямая.
            // Правая кнопка — ластик, не выходя из режима; кольцо видно,
            // пока она зажата (rightHeld), а не только в тоггл-ластике.
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.CrossCursor
            onPressed: function(mouse) {
                root.drawX = mouse.x;
                root.drawY = mouse.y;
                if (mouse.button === Qt.RightButton) root.rightHeld = true;
                if (root.erasing || mouse.button === Qt.RightButton)
                    root.eraseAt(mouse.x, mouse.y);
                else
                    root.beginStroke(mouse.x, mouse.y);
            }
            onPositionChanged: function(mouse) {
                root.drawX = mouse.x;
                root.drawY = mouse.y;
                // Синхронизируем флаг с реальными кнопками: отпускание
                // могло потеряться, залипшее кольцо хуже потерянного.
                root.rightHeld = (mouse.buttons & Qt.RightButton) !== 0;
                var left = (mouse.buttons & Qt.LeftButton) !== 0;
                if (root.strokeActive && left) {
                    // Shift зажат — прямая от якоря (см. drawTo).
                    var shift = (mouse.modifiers & Qt.ShiftModifier) !== 0;
                    root.drawDbg("shiftcheck mod=" + mouse.modifiers
                                 + " shift=" + shift);
                    root.drawTo(mouse.x, mouse.y, shift);
                    return;
                }
                // Отпускание могло потеряться (фокус/панель) — не тянем
                // штрих к курсору после того, как кнопку уже отпустили.
                if (root.strokeActive) root.drawCommit();
                if (mouse.buttons & Qt.RightButton)
                    root.eraseAt(mouse.x, mouse.y);   // правая — ластик всегда
                else if (root.erasing && left)
                    root.eraseAt(mouse.x, mouse.y);
                else if (root.drawing && root.erasing)
                    // Кольцо ластика едет за курсором и без нажатой кнопки.
                    drawCanvas.requestPaint();
            }
            onReleased: function(mouse) {
                if (mouse.button === Qt.RightButton) {
                    root.rightHeld = false;
                    drawCanvas.requestPaint();
                }
                if (root.strokeActive) root.drawCommit();
            }
            onCanceled: function(mouse) {
                root.rightHeld = false;
                drawCanvas.requestPaint();
            }
        }
    }

    // ═══════════════════════════ AI CHAT v2 ════════════════════════
    // Сайдбар чата СЛЕВА на всю высоту: сверху модель и меню, снизу поле +
    // Ask. Контекст склеивается в промпт (бэкенд одноразовый), ответы —
    // Markdown, правый клик по ответу копирует его. Super+A или ромб ◆.
    // Сайдбар слева на всю высоту (как было).
    // Окно фулскрин (как все рабочие панели — частичные якоря driftwm
    // размечает криво), бокс 420 прибит влево.
    PanelWindow {
        anchors { top: true; bottom: true; left: true; right: true }
        color: "#00000000"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
        visible: root.aiOpen
        onVisibleChanged: if (visible) aiInput.forceActiveFocus()
        MouseArea {
            anchors.fill: parent
            onClicked: root.aiOpen = false
        }
        Item {
            id: aiEsc
            focus: true
            Keys.onEscapePressed: {
                root.aiStop();
                root.aiOpen = false;
            }
        }

        // Отступы от краёв + бар сверху прижимает (topMargin 44).
        Rectangle {
            anchors.left: parent.left
            anchors.leftMargin: 8
            anchors.top: parent.top
            anchors.topMargin: 44
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 8
            width: 420
            radius: 0
            color: root.surface
            border.width: 1
            border.color: root.line

            MouseArea { anchors.fill: parent }

            Rectangle {
                anchors.right: parent.right
                anchors.rightMargin: 14
                anchors.top: parent.top
                anchors.topMargin: 14
                width: 44
                height: 30
                radius: 0
                color: root.aiBusy ? "#BF616A" : root.bg
                border.width: 1
                border.color: root.aiBusy ? "#BF616A" : root.line
                Text {
                    anchors.centerIn: parent
                    text: root.aiBusy ? "■" : "···"
                    color: root.aiBusy ? root.bg : root.muted
                    font.family: root.fontPixel
                    font.pixelSize: 12
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (root.aiBusy) root.aiStop();
                        else root.aiMenuOpen = !root.aiMenuOpen;
                    }
                }
            }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 14
                spacing: 10
                Row {
                    Layout.fillWidth: true
                    spacing: 10
                    Text {
                        text: "Rocksy AI"
                        color: root.text
                        font.family: root.fontPixel
                        font.pixelSize: 14
                    }
                    Text {
                        text: "model: " + root.aiModelName()
                        color: root.accent
                        font.family: root.fontPixel
                        font.pixelSize: 11
                        anchors.verticalCenter: parent.verticalCenter
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.aiModelOpen = !root.aiModelOpen
                        }
                    }
                }
                Repeater {
                    model: root.aiModelOpen ? root.aiModels : []
                    delegate: Text {
                        required property string flag
                        required property string name
                        width: parent.width - 40
                        x: 12
                        height: 26
                        verticalAlignment: Text.AlignVCenter
                        text: (flag === root.aiModelFlag ? "> " : "    ") + name
                        color: flag === root.aiModelFlag ? root.accent : root.text
                        font.family: root.fontPixel
                        font.pixelSize: 12
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.aiModelFlag = flag;
                                root.aiModelOpen = false;
                            }
                        }
                    }
                }
                Rectangle {
                    visible: root.aiMenuOpen
                    width: parent.width - 28
                    height: 34
                    radius: 0
                    color: root.bg
                    border.width: 1
                    border.color: root.line
                    Text {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        verticalAlignment: TextInput.AlignVCenter
                        text: "Очистить чат"
                        color: root.text
                        font.family: root.fontPixel
                        font.pixelSize: 12
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.aiClear()
                    }
                }

                ListView {
                    id: aiList
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    spacing: 10
                    model: root.aiMessages
                    onCountChanged: positionViewAtEnd()
                    onContentHeightChanged: if (root.aiBusy) positionViewAtEnd()
                    delegate: Column {
                        required property string role
                        required property string msg
                        required property var parts
                        width: aiList.width
                        spacing: 4
                        Rectangle {
                            visible: role === "q"
                            width: aiList.width
                            height: qText.implicitHeight + 12
                            radius: 0
                            color: "#143B4252"
                            Text {
                                id: qText
                                x: 8
                                y: 6
                                width: parent.width - 16
                                text: "> " + msg
                                color: root.accent
                                font.family: root.fontPixel
                                font.pixelSize: 12
                                wrapMode: Text.Wrap
                            }
                            MouseArea {
                                anchors.fill: parent
                                acceptedButtons: Qt.RightButton
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    roksiSh("printf '%s' '" + msg.replace(/['"\\\n]/g, "") + "' | wl-copy");
                                    root.toast("скопировано");
                                }
                            }
                        }
                        // Части ответа по порядку: reasoning (свой блок), tool (строка),
                        // текст (рендерится как Markdown, LaTeX уже в Unicode).
                        Repeater {
                            model: role === "q" ? [] : (parts || [])
                            delegate: Item {
                                required property var modelData
                                width: aiList.width
                                readonly property bool isReason: modelData.k === "r"
                                readonly property bool isTool: modelData.k === "tool"
                                height: isReason ? rBox.height + 4
                                      : isTool ? toolLine.height + 4
                                      : Math.max(bodyText.implicitHeight, 1)
                                Rectangle {
                                    id: rBox
                                    visible: parent.isReason
                                    width: parent.width
                                    height: rText.implicitHeight + 24
                                    radius: 0
                                    color: "#F53B4252"
                                    border.width: 1
                                    border.color: "#2A88C0D0"
                                    Text {
                                        x: 8
                                        y: 6
                                        text: "▸ рассуждение"
                                        color: root.accent
                                        font.family: root.fontPixel
                                        font.pixelSize: 8
                                    }
                                    Text {
                                        id: rText
                                        x: 8
                                        y: 22
                                        width: parent.width - 16
                                        text: modelData.d
                                        color: "#AEB8C8"
                                        font.family: root.fontPixel
                                        font.pixelSize: 10
                                        font.italic: true
                                        wrapMode: Text.Wrap
                                        textFormat: Text.MarkdownText
                                    }
                                }
                                Text {
                                    id: toolLine
                                    visible: parent.isTool
                                    width: parent.width
                                    text: "⚙ " + modelData.d
                                    color: root.accent
                                    font.family: root.fontPixel
                                    font.pixelSize: 10
                                    wrapMode: Text.Wrap
                                }
                                Text {
                                    id: bodyText
                                    visible: !parent.isReason && !parent.isTool
                                    width: parent.width
                                    text: modelData.d
                                    color: root.text
                                    font.family: root.fontPixel
                                    font.pixelSize: 12
                                    wrapMode: Text.Wrap
                                    textFormat: Text.MarkdownText
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    acceptedButtons: Qt.RightButton
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        roksiSh("printf '%s' '"
                                            + modelData.d.replace(/['"\\\n]/g, "") + "' | wl-copy");
                                        root.toast("скопировано");
                                    }
                                }
                            }
                        }
                    }
                }

                Row {
                    Layout.fillWidth: true
                    spacing: 8
                    Rectangle {
                        width: parent.width - 126
                        height: 42
                        radius: 0
                        color: root.bg
                        border.width: 1
                        border.color: aiInput.activeFocus ? root.accent : root.line
                        TextInput {
                            id: aiInput
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            verticalAlignment: TextInput.AlignVCenter
                            color: root.text
                            font.family: root.fontPixel
                            font.pixelSize: 13
                            selectByMouse: true
                            clip: true
                            onAccepted: {
                                root.aiAsk(text);
                                text = "";
                            }
                            Keys.onEscapePressed: {
                                root.aiStop();
                                root.aiOpen = false;
                            }
                        }
                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.LeftButton
                            onClicked: aiInput.forceActiveFocus()
                        }
                    }
                    // Микрофон: сказал — промпт появляется в поле
                    // (поправишь руками), Ask по-прежнему руками.
                    Rectangle {
                        width: 42
                        height: 42
                        radius: 0
                        color: root.dictOn ? "#BF616A" : root.bg
                        border.width: 1
                        border.color: root.dictOn ? "#BF616A" : root.line
                        Text {
                            anchors.centerIn: parent
                            text: root.dictOn ? "󰖂" : "󰍬"
                            color: root.dictOn ? "#ECEFF4" : root.text
                            font.family: root.fontPixel
                            font.pixelSize: 15
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.dictStart("field")
                        }
                    }
                    Rectangle {
                        width: 68
                        height: 42
                        radius: 0
                        color: root.aiBusy ? "#BF616A" : root.accent
                        Text {
                            anchors.centerIn: parent
                            text: root.aiBusy ? "■" : "Ask"
                            color: root.bg
                            font.family: root.fontPixel
                            font.pixelSize: 13
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (root.aiBusy) root.aiStop();
                                else {
                                    root.aiAsk(aiInput.text);
                                    aiInput.text = "";
                                }
                            }
                        }
                    }
                }
            }
        }
    }


    // ═══════════════════════════ EMOJI ═════════════════════════════════
    // Полный набор Unicode (emoji-data.js: строки [эмодзи, поиск RU+EN,
    // группа, вариант тона]). Категории + недавние + тон кожи + поиск по
    // нескольким словам. Enter/клик: эмодзи в буфер обмена и попытка
    // вставить wtype в фокус после закрытия панели; если не вставилось —
    // Ctrl+V (эмодзи уже в буфере). Esc и клик мимо — закрыть.
    property string emojiTone: ""
    property int emojiCat: 0
    property var emojiRecents: []
    property string emojiPasteText: ""
    property var emojiCats: [
        { icon: "🕘", name: "Недавние" },
        { icon: "😀", name: "Смайлы" },
        { icon: "🧑", name: "Люди" },
        { icon: "🐱", name: "Животные" },
        { icon: "🍕", name: "Еда" },
        { icon: "🚗", name: "Пути" },
        { icon: "⚽", name: "Активности" },
        { icon: "💡", name: "Объекты" },
        { icon: "♥", name: "Символы" },
        { icon: "🏳", name: "Флаги" },
        { icon: "✦", name: "Все" }
    ]

    function emojiToneApply(e) {
        var base = e.replace(/[\u{1F3FB}-\u{1F3FF}]/gu, "");
        if (root.emojiTone === "") return base;
        var cps = Array.from(base);
        if (cps.length === 0) return base;
        var cand = cps[0] + root.emojiTone + cps.slice(1).join("");
        return EmojiData.SET[cand] ? cand : base;
    }
    function emojiFiltered() {
        var q = root.emojiFilter.trim().toLowerCase();
        var tokens = q.length > 0 ? q.split(/\s+/) : [];
        var out = [], seen = {}, i, j, row, t;
        function push(e) {
            var v = root.emojiToneApply(e);
            if (!seen[v]) { seen[v] = 1; out.push(v); }
        }
        if (tokens.length === 0 && root.emojiCat === 0) {
            for (i = 0; i < root.emojiRecents.length; i++) push(root.emojiRecents[i]);
            return out;
        }
        var rows = EmojiData.ROWS;
        for (i = 0; i < rows.length; i++) {
            row = rows[i];
            if (tokens.length === 0) {
                if (root.emojiTone === "" && row[3] === 1) continue;
                if (root.emojiCat === 0) continue;
                if (root.emojiCat !== 10 && row[2] !== root.emojiCat - 1) continue;
            } else {
                var ok = true;
                for (j = 0; j < tokens.length; j++)
                    if (row[1].indexOf(tokens[j]) < 0) { ok = false; break; }
                if (!ok) continue;
            }
            push(row[0]);
            if (out.length >= 800) break;
        }
        return out;
    }
    function emojiStep(dir) {
        var cols = Math.max(1, Math.floor(emojiGrid.width / emojiGrid.cellWidth));
        var d = dir === "down" ? cols : dir === "up" ? -cols : dir === "right" ? 1 : -1;
        var idx = Math.max(0, Math.min(emojiGrid.count - 1, emojiGrid.currentIndex + d));
        emojiGrid.currentIndex = idx;
        emojiGrid.positionViewAtIndex(idx, GridView.Contain);
    }
    function emojiSaveRecents() {
        var lines = root.emojiRecents.join("\\n") + "\\n";
        root.roksiSh("mkdir -p \"$HOME/.cache/roksi\" && printf '%b' '" + lines + "' > \"$HOME/.cache/roksi/emoji-recents\"");
    }
    function emojiPick(e) {
        var final = root.emojiToneApply(e);
        var rec = [final], i;
        for (i = 0; i < root.emojiRecents.length; i++)
            if (root.emojiRecents[i] !== final) rec.push(root.emojiRecents[i]);
        root.emojiRecents = rec.slice(0, 48);
        root.emojiSaveRecents();
        root.roksiSh("printf '%s' '" + final + "' | wl-copy");
        root.emojiPasteText = final;
        root.emojiOpen = false;
        emojiPasteTimer.restart();
    }
    Timer {
        id: emojiPasteTimer
        interval: 250
        repeat: false
        onTriggered: root.roksiSh("wtype -- '" + root.emojiPasteText + "'")
    }
    Process {
        id: emojiRecLoad
        command: ["bash", "-lc", "cat \"$HOME/.cache/roksi/emoji-recents\" 2>/dev/null || true"]
        running: true
        stdout: StdioCollector { id: emojiRecOut; waitForEnd: true }
        onExited: {
            var t = emojiRecOut.text || "", a = [], lines = t.split("\n"), i;
            for (i = 0; i < lines.length; i++)
                if (lines[i].trim().length > 0) a.push(lines[i].trim());
            root.emojiRecents = a.slice(0, 48);
        }
    }

    PanelWindow {
        anchors { top: true; bottom: true; left: true; right: true }
        color: "#00000000"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
        visible: root.emojiOpen
        onVisibleChanged: {
            if (visible) {
                root.emojiFilter = "";
                emojiSearch.text = "";
                emojiGrid.currentIndex = 0;
                if (root.emojiCat === 0 && root.emojiRecents.length === 0) root.emojiCat = 1;
                emojiSearch.forceActiveFocus();
            }
        }
        MouseArea {
            anchors.fill: parent
            onClicked: root.emojiOpen = false
        }

        Rectangle {
            width: 600
            height: 540
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            anchors.topMargin: 44
            radius: 0
            color: root.surface
            border.width: 1
            border.color: root.line

            MouseArea { anchors.fill: parent }

            Column {
                anchors.fill: parent
                anchors.margins: 14
                spacing: 10

                Rectangle {
                    width: parent.width - 28
                    height: 42
                    radius: 0
                    color: root.bg
                    border.width: 1
                    border.color: emojiSearch.activeFocus ? root.accent : root.line

                    Text {
                        anchors.left: parent.left
                        anchors.leftMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        visible: emojiSearch.text.length === 0
                        text: "Найти эмодзи…  (RU/EN, Enter — выбранное)"
                        color: root.dim
                        font.pixelSize: 14
                        font.family: root.fontPixel
                    }

                    TextInput {
                        id: emojiSearch
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        verticalAlignment: TextInput.AlignVCenter
                        color: root.text
                        font.pixelSize: 14
                        font.family: root.fontPixel
                        selectByMouse: true
                        clip: true
                        onAccepted: {
                            if (emojiGrid.count > 0) {
                                var idx = Math.max(0, emojiGrid.currentIndex);
                                root.emojiPick(emojiGrid.model[idx]);
                            }
                        }
                        onTextChanged: { root.emojiFilter = text; emojiGrid.currentIndex = 0; }
                        Keys.onEscapePressed: root.emojiOpen = false
                        Keys.onDownPressed: { root.emojiStep("down"); }
                        Keys.onUpPressed: { root.emojiStep("up"); }
                        Keys.onRightPressed: { root.emojiStep("right"); }
                        Keys.onLeftPressed: { root.emojiStep("left"); }
                    }

                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton
                        onClicked: emojiSearch.forceActiveFocus()
                    }
                }

                Row {
                    width: parent.width - 28
                    height: 34
                    spacing: 2
                    Repeater {
                        model: root.emojiCats
                        delegate: Rectangle {
                            required property var modelData
                            required property int index
                            width: parent.width / root.emojiCats.length
                            height: 34
                            color: "transparent"
                            Text {
                                anchors.centerIn: parent
                                text: modelData.icon
                                color: root.emojiCat === index ? root.accent : root.muted
                                font.pixelSize: 17
                                font.family: root.fontPixel
                            }
                            Rectangle {
                                anchors.bottom: parent.bottom
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: parent.width - 10
                                height: 2
                                visible: root.emojiCat === index
                                color: root.accent
                            }
                            MouseArea {
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: { root.emojiCat = index; emojiGrid.currentIndex = 0; }
                            }
                        }
                    }
                }

                Row {
                    width: parent.width - 28
                    height: 30
                    spacing: 6
                    Text {
                        text: "тон кожи:"
                        color: root.dim
                        font.pixelSize: 11
                        font.family: root.fontPixel
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Repeater {
                        model: ["", "🏻", "🏼", "🏽", "🏾", "🏿"]
                        delegate: Rectangle {
                            required property string modelData
                            width: 34
                            height: 30
                            radius: 0
                            color: root.emojiTone === modelData ? root.surfaceHi : "transparent"
                            border.width: 1
                            border.color: root.emojiTone === modelData ? root.accent : root.line
                            Text {
                                anchors.centerIn: parent
                                text: modelData === "" ? "∅" : modelData
                                font.pixelSize: 16
                                font.family: root.fontPixel
                            }
                            MouseArea {
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: { root.emojiTone = modelData; emojiGrid.currentIndex = 0; }
                            }
                        }
                    }
                }

                GridView {
                    id: emojiGrid
                    width: parent.width - 28
                    height: parent.height - 172
                    clip: true
                    cellWidth: 52
                    cellHeight: 52
                    currentIndex: 0
                    model: root.emojiFiltered()
                    delegate: Item {
                        required property string modelData
                        required property int index
                        width: 52
                        height: 52
                        Rectangle {
                            anchors.fill: parent
                            anchors.margins: 2
                            color: GridView.isCurrentItem ? root.surfaceHi : "transparent"
                            border.width: 1
                            border.color: GridView.isCurrentItem ? root.accent : "transparent"
                        }
                        Text {
                            anchors.centerIn: parent
                            text: modelData
                            font.pixelSize: 26
                            font.family: root.fontPixel
                        }
                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.emojiPick(modelData)
                            onEntered: emojiGrid.currentIndex = index
                        }
                    }
                }

                Text {
                    text: emojiGrid.count === 0 ? "ничего не нашлось" : "клик/Enter — вставить  •  стрелки — навигация  •  Esc — закрыть"
                    color: root.dim
                    font.pixelSize: 10
                    font.family: root.fontPixel
                }
            }
        }
    }

    // Плашка «ГАММА N%» живёт 1,4 с. Таймер явный, а не по Date.now():
    // скачок системных часов не должен оставлять её навсегда.
    Timer {
        id: gammaHide
        interval: 1400
        repeat: false
        onTriggered: root.gammaMsg = ""
    }

    // ── гамма: индикатор в левом верхнем углу ─────────────────────────────
    // Отдельная overlay-панель, чтобы значение было видно и над полноэкранной
    // игрой. Место не резервирует, клики вне плашки пропускает.
    PanelWindow {
        anchors { top: true; left: true }
        implicitWidth: 240
        implicitHeight: 84
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        visible: root.gammaMsg !== ""
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "roksi-gamma-osd"
        mask: Region { item: gammaBox }
        Rectangle {
            id: gammaBox
            width: Math.max(150, gammaLabel.implicitWidth + 30)
            height: 30
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.leftMargin: 14
            anchors.topMargin: 44
            radius: 0
            color: root.surface
            border.width: 1
            border.color: root.accent

            Text {
                id: gammaLabel
                anchors.centerIn: parent
                text: root.gammaMsg
                color: root.text
                font.pixelSize: 11
                font.family: root.fontPixel
            }
        }
    }

    // ═══════════════════════════════ OSD ══════════════════════════════════
    PanelWindow {
        anchors { top: true; left: true; right: true }
        implicitHeight: 84
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        visible: root.statusMsg !== ""
        // Только сам тост — остальная полоса пропускает клики в бар/окна.
        mask: Region { item: osdBox }

        Rectangle {
            id: osdBox
            width: Math.max(220, label.implicitWidth + 40)
            height: 34
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            anchors.topMargin: 10
            radius: 0
            color: root.surface
            border.width: 1
            border.color: root.accent

            Text {
                id: label
                anchors.centerIn: parent
                text: root.statusMsg
                color: root.text
                font.pixelSize: 12
                font.family: root.fontPixel
            }
        }

        // Живёт ровно до statusUntil и уходит сам (раньше тост залипал
        // навсегда: statusMsg никто не сбрасывал).
        Timer {
            interval: 250
            repeat: true
            running: root.statusMsg !== ""
            onTriggered: {
                if (root.statusUntil > 0 && Date.now() >= root.statusUntil) {
                    root.statusMsg = "";
                    root.statusUntil = 0;
                }
            }
        }
    }

    // ═════════════════════════ GUI ГРОМКОСТИ ══════════════════════════════
    // Клик по громкости в баре/дашборде. Свой попап в стиле шелла (Nord,
    // пиксельный шрифт): ползунок, мьют и список выходных устройств.
    PanelWindow {
        anchors { top: true; bottom: true; left: true; right: true }
        color: "#00000000"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "roksi-volume"
        visible: root.volumeOpen
        MouseArea {
            anchors.fill: parent
            onClicked: root.volumeOpen = false
        }

        Rectangle {
            id: volBox
            width: 340
            height: volCol.implicitHeight + 24
            anchors.top: parent.top
            anchors.topMargin: 44
            anchors.right: parent.right
            anchors.rightMargin: 12
            radius: 0
            color: root.surface
            border.width: 1
            border.color: root.line

            MouseArea { anchors.fill: parent }

            Column {
                id: volCol
                anchors.fill: parent
                anchors.margins: 12
                spacing: 10

                Item {
                    width: parent.width
                    height: 22
                    Text {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        text: "ЗВУК"
                        color: root.dim
                        font.family: root.fontPixel
                        font.pixelSize: 9
                        font.letterSpacing: 1
                    }
                    Text {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.isMuted === 1 ? "ТИШИНА" : (root.vol + "%")
                        color: root.isMuted === 1 ? root.dim : root.text
                        font.family: root.fontPixel
                        font.pixelSize: 11
                    }
                }

                // Ползунок: тянем — значение в volDragValue, отпускаем — wpctl.
                Item {
                    id: volSlider
                    width: parent.width
                    height: 22
                    property real frac: {
                        var v = root.volDragValue >= 0 ? root.volDragValue
                                                       : root.volNum();
                        return Math.max(0, Math.min(1, v / 100));
                    }
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width
                        height: 8
                        color: root.bg
                        border.width: 1
                        border.color: root.line
                    }
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width * volSlider.frac
                        height: 8
                        color: root.isMuted === 1 ? root.dim : root.accent
                    }
                    Rectangle {
                        width: 6
                        height: 18
                        color: root.text
                        anchors.verticalCenter: parent.verticalCenter
                        x: Math.max(0, Math.min(parent.width - width,
                                                parent.width * volSlider.frac - width / 2))
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onPressed: function(mouse) {
                            root.volDragValue = Math.round(
                                Math.max(0, Math.min(1, mouse.x / width)) * 100);
                        }
                        onPositionChanged: function(mouse) {
                            if (root.volDragValue < 0) return;
                            root.volDragValue = Math.round(
                                Math.max(0, Math.min(1, mouse.x / width)) * 100);
                        }
                        onReleased: function(mouse) {
                            if (root.volDragValue < 0) return;
                            var v = root.volDragValue;
                            root.volDragValue = -1;
                            root.setVolume(v);
                        }
                        onCanceled: root.volDragValue = -1
                    }
                }

                Row {
                    width: parent.width
                    spacing: 8
                    Rectangle {
                        width: 58; height: 30
                        color: root.bg
                        border.width: 1; border.color: root.line
                        Text {
                            anchors.centerIn: parent
                            text: "−"
                            color: root.text
                            font.family: root.fontPixel
                            font.pixelSize: 14
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.volumeStep(-5)
                        }
                    }
                    Rectangle {
                        width: parent.width - 58 - 58 - 16
                        height: 30
                        color: root.isMuted === 1 ? "#33BF616A" : root.bg
                        border.width: 1
                        border.color: root.isMuted === 1 ? "#BF616A" : root.line
                        Text {
                            anchors.centerIn: parent
                            text: root.isMuted === 1 ? "ВКЛЮЧИТЬ" : "MUTE"
                            color: root.isMuted === 1 ? "#BF616A" : root.muted
                            font.family: root.fontPixel
                            font.pixelSize: 8
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.volumeMute()
                        }
                    }
                    Rectangle {
                        width: 58; height: 30
                        color: root.bg
                        border.width: 1; border.color: root.line
                        Text {
                            anchors.centerIn: parent
                            text: "+"
                            color: root.text
                            font.family: root.fontPixel
                            font.pixelSize: 14
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.volumeStep(5)
                        }
                    }
                }

                Item {
                    width: parent.width
                    height: 16
                    Text {
                        anchors.left: parent.left
                        anchors.bottom: parent.bottom
                        text: "ВЫХОД"
                        color: root.dim
                        font.family: root.fontPixel
                        font.pixelSize: 7
                        font.letterSpacing: 1
                    }
                }

                Repeater {
                    model: root.audioSinks
                    delegate: Rectangle {
                        required property var modelData
                        width: volCol.width
                        height: 34
                        color: root.pwSink && modelData.id === root.pwSink.id
                            ? "#2A88C0D0" : root.bg
                        border.width: 1
                        border.color: root.pwSink && modelData.id === root.pwSink.id
                            ? root.accent : root.line
                        Text {
                            anchors.left: parent.left
                            anchors.leftMargin: 8
                            anchors.right: parent.right
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            text: modelData.description || modelData.name
                            color: root.text
                            font.family: root.fontMono
                            font.pixelSize: 10
                            elide: Text.ElideRight
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.selectSink(modelData)
                        }
                    }
                }

                Text {
                    visible: root.audioSinks.length === 0
                    text: "нет устройств вывода"
                    color: root.dim
                    font.family: root.fontMono
                    font.pixelSize: 10
                }
            }
        }
    }

    // ── помощники ──────────────────────────────────────────────────────────
    // Живой фильтр с ранжированием: точное совпадение > префикс имени >
    // префикс слова > подстрока в команде > подстрока в имени.
    // Иначе "One" находит Icon Explorer (у него one в exec) раньше OneClient.
    function appScore(name, exec, q) {
        var n = (name || "").toLowerCase();
        if (n === q) return 0;
        if (n.slice(0, q.length) === q) return 1;
        var words = n.split(/[^a-z0-9\u0430-\u044f\u0451]+/);
        var i;
        for (i = 0; i < words.length; i++) {
            if (words[i] === q) return 2;
            if (words[i].slice(0, q.length) === q) return 3;
        }
        if ((exec || "").toLowerCase().indexOf(q) >= 0) return 4;
        if (n.indexOf(q) >= 0) return 5;
        return -1;
    }

    // Спецрежимы поиска (первыми строками, выше приложений):
    //   "2+2*2"  — qalc считает асинхронно, Enter копирует результат
    //   "?вопрос" — нейросеть (/usr/local/bin/ai) в терминале
    //   "??запрос" — Google в chromium
    // Запрос чистим до безопасного алфавита — иначе инъекция в bash.
    // Буквы допустимы только внутри известных функций/констант qalc:
    // иначе "mpv 12" уедет в qalc как м·п·в·12 (он такое молча «считает»).
    function mathQuery(q) {
        if (!/[0-9]/.test(q)) return "";
        var s = q.toLowerCase().replace(
            /\b(sqrt|cbrt|root|abs|exp|ln|log2?|sin|cos|tan|cot|asin|acos|atan|sinh|cosh|tanh|floor|ceil|round|trunc|min|max|mod|gcd|lcm|pi|tau|e)\b/g, "");
        if (/[^0-9+\-*\/(). %^!,]/.test(s)) return "";
        return q.trim();
    }
    function specialRows(q) {
        var out = [];
        if (q.length >= 2 && q[0] === "?") {
            // ? и ?? — сразу в Google (?вопрос: чат переехал в сайдбар Super+A)
            var g = (q.slice(0, 2) === "??" ? q.slice(2) : q.slice(1)).trim();
            if (g.length > 0) out.push({
                name: "? google: " + g, icon: "",
                exec: "chromium --new-tab \"https://www.google.com/search?q="
                      + encodeURIComponent(g) + "\"" });
        } else {
            var m = root.mathQuery(q);
            if (m.length > 0 && root.calcFor === m && root.calcResult.length > 0)
                out.push({ name: "= " + root.calcResult, icon: "",
                           exec: "__COPY__" + root.calcResult });
            else if (m.length > 0)
                out.push({ name: "= считаю…", icon: "", exec: "__COPY__" + m });
        }
        return out;
    }
    // Единая точка запуска (клик и Enter): __COPY__ — в буфер + тост,
    // остальное — запомнить + запустить.
    function runExec(exec, name) {
        if (exec.indexOf("__COPY__") === 0) {
            var payload = exec.slice(8).replace(/['"\\\n]/g, "");
            roksiSh("printf '%s' '" + payload + "' | wl-copy");
            root.toast("скопировано: " + payload);
            return true;
        }
        root.markRecent(exec);
        return roksiSh(exec);
    }
    function filteredApps() {
        var q = root.launchFilter.trim().toLowerCase();
        // Недавние запуски — всегда первыми (в порядке свежести),
        // дальше обычный ранк. exec сравниваем как есть.
        var rpos = {};
        var r;
        for (r = 0; r < recentApps.length; r++) rpos[recentApps[r]] = r;
        var out = [];
        var i;
        var pool = (q.length === 0) ? launcherModel : rankedPool(q);
        for (i = 0; i < pool.length; i++) {
            // rankedPool отдаёт обёрнутые {ap, sc}, а голый launcherModel —
            // сырые {name, icon, exec}: заворачиваем, иначе x.ap undefined
            // и сортировка падает с TypeError
            if (q.length === 0) out.push({ ap: pool[i], sc: 0 });
            else out.push(pool[i]);
        }
        out.sort(function(x, y) {
            var xi = rpos[x.ap.exec], yi = rpos[y.ap.exec];
            var xr = (xi === undefined) ? 1 : 0, yr = (yi === undefined) ? 1 : 0;
            if (xr !== yr) return xr - yr;
            if (xr === 0) return xi - yi;
            if (x.sc !== y.sc) return x.sc - y.sc;
            return x.ap.name < y.ap.name ? -1 : 1;
        });
        var res = root.specialRows(q);
        for (i = 0; i < out.length; i++) res.push(out[i].ap);
        return res;
    }

    // Кандидаты под запрос (без учёта recent): {ap, sc}
    function rankedPool(q) {
        var out = [];
        for (var i = 0; i < launcherModel.length; i++) {
            var sc = appScore(launcherModel[i].name, launcherModel[i].exec, q);
            if (sc >= 0) out.push({ ap: launcherModel[i], sc: sc });
        }
        return out;
    }

    // Запуск команды через bash. Специально НЕ через Process на каждый клик:
    // так синхронно и без лишнего процесса quickshell на каждый клик.
    // Запуск произвольной команды. В QML нельзя писать в stdin процесса,
    // поэтому единственный рабочий способ — пересоздавать процесс с новой
    // командой. setsid -f отвязывает её от шелла: иначе закрытие quickshell
    // убьёт и приложение, которое он запустил.
    // Пул запусков: клик по приложению делает ДВА вызова подряд
    // (markRecent "запомнить" + собственно запуск), а один Process стартует
    // только первое: второе застаёт running=true и молча глотается.
    // Именно поэтому "запомнить" работало (файл recent обновлялся), а само
    // приложение — никогда. Раньше это лечила очередь на один процесс
    // (head-of-line blocking: долгая команда держала все остальные), теперь
    // пул до 4 параллельных Process — очередь только когда все заняты.
    property var runQueue: []
    property var runnerPool: []
    function roksiSh(cmd) {
        runQueue.push(cmd);
        runPump();
        return true;
    }
    function runnerIdle() {
        for (var i = 0; i < root.runnerPool.length; i++)
            if (!root.runnerPool[i].running) return root.runnerPool[i];
        return null;
    }
    function runPump() {
        while (root.runQueue.length > 0) {
            var r = root.runnerIdle();
            if (!r) return;
            var cmd = runQueue.shift();
            r.command = ["bash", "-lc", "setsid -f bash -lc \"" + cmd.replace(/"/g, '\\"') + "\" >/dev/null 2>&1"];
            r.running = true;
        }
    }

    // Громкость — оптимистично: сначала предсказываем новое значение и
    // показываем СРАЗУ (тот же тик), потом команда реально применяется, а
    // секундный опрос сверяет с фактом и правит, если предсказание
    // промахнулось (кламп на 0/100, изменение извне, ошибка wpctl).
    // ── гамма монитора ─────────────────────────────────────────────────────
    // 5..100%: значение уходит хелперу roksi-gamma, тот держит gamma-таблицу
    // в driftwm. В отличие от wpctl, это не звук и не подсветка — темнеет
    // весь вывод композитора, включая полноэкранную игру.
    function gammaClamp(value) {
        var v = Math.round(value);
        if (isNaN(v)) v = 25;
        return Math.max(5, Math.min(100, v));
    }
    function gammaSet(value, announce) {
        var v = root.gammaClamp(value);
        root.gamma = v;
        root.roksiSh("$HOME/.local/bin/roksi-gamma --set " + v);
        if (announce !== false) {
            root.gammaMsg = "ГАММА " + v + "%";
            gammaHide.restart();
        }
    }
    function gammaUp() { root.gammaSet(root.gamma + 5); }
    function gammaDown() { root.gammaSet(root.gamma - 5); }

    function volNum() {
        var v = parseInt(root.vol);
        return isNaN(v) ? 0 : v;
    }

    // ── GUI громкости (клик по громкости в баре/дашборде) ─────────────────
    // Свой попап в стиле шелла: ползунок, мьют, выбор выходного устройства.
    // Источник данных — PipeWire-события Quickshell, без опроса раз в секунду:
    // громкость/мьют и список устройств приходят мгновенно.
    property bool volumeOpen: false
    property int volDragValue: -1     // значение ползунка, пока его тянут
    // Только железные выходы (не потоки приложений), реактивно из PipeWire.
    property var audioSinks: []
    // Текущий выход по умолчанию и его аудио-интерфейс (может быть null).
    property var pwSink: Pipewire.defaultAudioSink
    property var pwSinkAudio: root.pwSink ? root.pwSink.audio : null

    // Bind'ы нужны, чтобы audio.volume/muted были валидны.
    PwObjectTracker { objects: root.audioSinks }

    function syncVolume() {
        var a = root.pwSinkAudio;
        if (!a) return;
        root.vol = "" + Math.round(Math.max(0, Math.min(1, a.volume)) * 100);
        root.isMuted = a.muted ? 1 : 0;
    }
    function refreshSinks() {
        var nodes = Pipewire.nodes.values;
        var out = [];
        for (var i = 0; i < nodes.length; i++) {
            var n = nodes[i];
            if (n && n.isSink && !n.isStream && n.audio) out.push(n);
        }
        root.audioSinks = out;
    }

    Connections {
        target: Pipewire.nodes
        function onValuesChanged() { root.refreshSinks(); }
    }
    Connections {
        target: root.pwSinkAudio
        function onVolumesChanged() { root.syncVolume(); }
        function onMutedChanged() { root.syncVolume(); }
    }
    onPwSinkAudioChanged: root.syncVolume()
    Component.onCompleted: { root.refreshSinks(); root.runnerPool = [runner0, runner1, runner2, runner3]; }

    function toggleVolume() { root.volumeOpen = !root.volumeOpen; }

    function setVolume(pct) {
        var v = Math.max(0, Math.min(100, Math.round(pct)));
        var a = root.pwSinkAudio;
        if (a) {
            a.muted = false;
            a.volume = v / 100;
        }
        // Оптимистично на этот же тик; событие PipeWire подтвердит факт.
        root.vol = "" + v;
        root.isMuted = 0;
    }
    function volumeStep(delta) {
        var a = root.pwSinkAudio;
        if (!a) {
            roksiSh("wpctl set-volume @DEFAULT_AUDIO_SINK@ "
                + Math.abs(delta) + "%" + (delta > 0 ? "+" : "-"));
            return;
        }
        root.setVolume(root.volNum() + delta);
    }
    function selectSink(node) {
        if (!node) return;
        // Сначала просим PipeWire, затем переключаем дефолт и текущие потоки
        // через pactl (проверенный путь: звук уезжает на новое устройство).
        Pipewire.preferredDefaultAudioSink = node;
        var name = "" + node.name;
        if (!/^[A-Za-z0-9_.:-]+$/.test(name)) return;
        sinkSwitchProc.exec(["bash", "-lc",
            'pactl set-default-sink "$1"; for i in $(pactl list short sink-inputs | cut -f1); do pactl move-sink-input "$i" "$1" 2>/dev/null || true; done',
            "bash", name]);
    }
    Process { id: sinkSwitchProc; command: []; running: false }

    function volumeUp() { root.volumeStep(2); }
    function volumeDown() { root.volumeStep(-2); }
    function volumeMute() {
        var a = root.pwSinkAudio;
        if (a) a.muted = !a.muted;
        else roksiSh("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle");
    }

    // Пул запусков: 4 статичных Process, runPump() берёт свободный.
    // (Один Process на команду больше не нужен — очередь на нём
    // блокировала все запуски, пока долгий вызов не завершится.)
    Process { id: runner0; running: false; onExited: { running = false; root.runPump(); } }
    Process { id: runner1; running: false; onExited: { running = false; root.runPump(); } }
    Process { id: runner2; running: false; onExited: { running = false; root.runPump(); } }
    Process { id: runner3; running: false; onExited: { running = false; root.runPump(); } }


    // ── модель лаунчера ────────────────────────────────────────────────────
    property var launcherModel: []
    property string launchFilter: ""
    // Выбранный элемент — отдельно от ховера мыши: стрелки и Enter ходят
    // по нему, мышь только подсвечивает (иначе ховер уводит выбор).
    property int selectedIndex: 0
    // Недавние запуски (exec-строки, сначала свежие): висят первыми.
    property var recentApps: []
    property bool recentLoaded: false
    property int recentTicks: 0
    property bool appsLoaded: false
    Process {
        id: appsProc
        command: ["bash", "-lc", "$HOME/.local/bin/driftshell-apps"]
        // Грузим сразу при старте шелла, а не при первом открытии пикера:
        // ~0.15с один раз, и Super открывает готовый список мгновенно.
        running: true
        stdout: StdioCollector { id: appsOut; waitForEnd: false }
    }

    property string appsBuf: ""

    Timer {
        interval: 400
        // крутится только пока список и настройки не наполнены — потом не тратим CPU
        running: !(root.appsLoaded && root.recentLoaded && root.settingsLoaded)
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            // настройки: один проход при старте
            if (!root.settingsLoaded) {
                var st = settingsOut.text || "";
                if (st.indexOf("DEFAULTS") >= 0 || st.length > 0) {
                    var sl = st.split("\n"), sii;
                    for (sii = 0; sii < sl.length; sii++) {
                        var sm = sl[sii].split("=");
                        if (sm.length < 2) continue;
                        var sv = (sm[1].trim() === "1") ? 1 : 0;
                        if (sm[0] === "SHOW_PLAYER") root.setShowPlayer = sv;
                        else if (sm[0] === "SHOW_NET") root.setShowNet = sv;
                        else if (sm[0] === "SHOW_REC") root.setShowRec = sv;
                    }
                    root.settingsLoaded = true;
                    settingsProc.running = false;
                }
            }
            // recent: один проход, дальше файл не меняется без нас
            if (!root.recentLoaded) {
                root.recentTicks = root.recentTicks + 1;
                var rt = recentOut.text || "";
                if (rt.length > 0 || root.recentTicks > 20) {
                    var rl = [];
                    var rlines = rt.split("\n");
                    var ri;
                    for (ri = 0; ri < rlines.length; ri++) {
                        var rl2 = rlines[ri].trim();
                        if (rl2.length > 0) rl.push(rl2);
                    }
                    root.recentApps = rl.slice(0, 8);
                    root.recentLoaded = true;
                    recentProc.running = false;
                }
            }
            var t = appsOut.text || "";
            if (t.length === 0) return;
            var lines = (root.appsBuf + t).split("\n");
            root.appsBuf = lines.pop();
            var acc = [];
            for (var i = 0; i < lines.length; i++) {
                // Формат хелпера: A <TAB> имя <TAB> иконка <TAB> команда.
                // Иконка может быть пустой строкой (тогда глиф).
                var toks = lines[i].split("\t");
                if (toks.length < 4 || toks[0] !== "A") continue;
                if (toks[1].trim().length === 0) continue;
                acc.push({ name: toks[1], icon: toks[2], exec: toks[3] });
            }
            if (acc.length > 0) {
                // дедуп по имени: если .text отдаёт весь буфер, строки
                // приходят повторно на каждом тике
                var seen = {};
                var uniq = [];
                for (var j = 0; j < acc.length; j++) {
                    var key = acc[j].name.toLowerCase();
                    if (seen[key]) continue;
                    seen[key] = 1;
                    uniq.push(acc[j]);
                }
                root.launcherModel = uniq;
                root.appsLoaded = true;
                appsProc.running = false;
            }
        }
    }

    // qalc для спецрежима "= ": один выстрел на смену запроса
    property string calcResult: ""
    property string calcFor: ""
    Process {
        id: aiProc
        running: false
        stdout: StdioCollector {
            id: aiOut
            waitForEnd: false
            // JSON-события разбираем живьём, не дожидаясь выхода
            onDataChanged: root.aiFeed()
        }
        // onExited — только страховка (пустой ответ / обрыв)
        onExited: {
            aiTimeout.running = false;
            if (!root.aiBusy) return;
            root.aiFeed();
            var m = root.aiMessages.slice();
            if (m.length > 0 && m[m.length - 1].role === "a"
                    && m[m.length - 1].msg === "\u22ef") {
                m[m.length - 1] = { role: "a", msg: "(пусто)", parts: [] };
                root.aiMessages = m;
            }
            root.aiBusy = false;
        }
    }
    Process {
        id: calcProc
        running: false
        stdout: StdioCollector { id: calcOut; waitForEnd: false }
    }
    // Дебаунс набора: пинаем qalc только когда юзер замолчал на 300мс.
    // Без него каждая буква убивала и поднимала процесс — при быстрой
    // печати running=true терялось и ответ не приходил никогда.
    Timer {
        id: calcDebounce
        interval: 300
        running: false
        repeat: false
        onTriggered: root.calcKick(calcDebounceQ)
    }
    property string calcDebounceQ: ""
    function calcKick(raw) {
        var m = root.mathQuery(raw.trim().toLowerCase());
        if (m.length === 0) { root.calcResult = ""; root.calcFor = ""; return; }
        if (m === root.calcFor && root.calcResult.length > 0) return;
        root.calcFor = m;
        root.calcResult = "";
        calcProc.running = false;
        calcProc.command = ["bash", "-lc", "qalc -t \"" + m + "\" 2>/dev/null"];
        calcProc.running = true;
    }
    // Недавнее наверх (и в память, и на диск через хелпер)
    function markRecent(exec) {
        var lst = [exec];
        var i;
        for (i = 0; i < recentApps.length; i++)
            if (recentApps[i] !== exec) lst.push(recentApps[i]);
        root.recentApps = lst.slice(0, 8);
        roksiSh("$HOME/.local/bin/driftshell-recent add \"" + exec.replace(/"/g, '\\"') + "\"");
    }

    // Настройки читаем один раз при старте (файла может не быть — тогда дефолты 1)
    Process {
        id: settingsProc
        command: ["bash", "-lc", "cat \"$HOME/.config/roksi/settings.conf\" 2>/dev/null; echo DEFAULTS"]
        running: true
        stdout: StdioCollector { id: settingsOut; waitForEnd: false }
    }
    Process {
        id: recentProc
        command: ["bash", "-lc", "$HOME/.local/bin/driftshell-recent list"]
        running: true
        stdout: StdioCollector { id: recentOut; waitForEnd: false }
    }

    // Открытие лаунчера: поднимаем список один раз, дальше он в памяти
    function openLauncher() {
        if (root.launcherModel.length === 0) appsProc.running = true;
        root.launcherOpen = true;
    }

    // Тоггл для сигналов от driftwm (Super-тап и др.): открывать только
    // через openLauncher, иначе список приложений не загрузится —
    // appsProc поднимается именно там.
    function toggleLauncher() {
        if (root.launcherOpen) root.launcherOpen = false;
        else root.openLauncher();
    }

    // Enter запускает ВЫДЕЛЕННОЕ стрелками/мышью (а не всегда первое).
    // currentIndex может протухнуть при смене фильтра — чиним фолбэком на 0.
    function runSelected() {
        var m = root.filteredApps();
        if (m.length === 0) return;
        var i = root.selectedIndex;
        if (i < 0 || i >= m.length) i = 0;
        root.runExec(m[i].exec, m[i].name);
        root.launcherOpen = false;
        root.clearLauncherQuery();
    }
    /* После запуска приложения поле поиска очищается: следующий
     * открытие лаунчера начинается с пустого ввода. */
    function clearLauncherQuery() {
        search.text = "";
        root.launchFilter = "";
    }
}