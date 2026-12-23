import QtQuick

// Полоса рабочих пространств для бара — только представление.
//
// Компонент не знает ни о композиторе, ни о командах: состояние приходит
// через current/count/windowCounts, внешний вид — через style, а клик и
// колесо уходят наружу сигналами activated/stepped. Все размеры и цвета
// собраны в style (см. wsBarStyle в shell.qml), поэтому в разметке нет
// магических чисел, а палитра остаётся в одном месте.
//
// style:
//   cellWidth, cellHeight, cellRadius, cellSpacing, borderWidth,
//   hitHeight, labelSize, labelFamily, idleTextOpacity,
//   activeFill, activeText, busyFill, busyText, busyBorder,
//   idleText, idleBorder, hoverBorder.
Row {
    id: strip

    required property var style
    property int current: 0
    property int count: 0
    // Занятость: { "<номер пространства>": <окон> }; нет ключа — пусто.
    property var windowCounts: ({})

    signal activated(int workspace)
    signal stepped(int direction)

    spacing: style.cellSpacing

    function windowCount(workspace) {
        if (!windowCounts) {
            return 0;
        }
        var value = windowCounts[workspace];
        return value === undefined || value === null ? 0 : value;
    }

    Repeater {
        model: strip.count
        delegate: Rectangle {
            id: cell
            required property int index
            readonly property int workspace: index + 1
            readonly property bool busy: strip.windowCount(workspace) > 0
            readonly property bool active: strip.current === workspace

            width: strip.style.cellWidth
            height: strip.style.cellHeight
            radius: strip.style.cellRadius
            color: active ? strip.style.activeFill
                 : busy ? strip.style.busyFill : "transparent"
            border.width: strip.style.borderWidth
            border.color: active ? strip.style.activeFill
                        : hit.containsMouse ? strip.style.hoverBorder
                        : busy ? strip.style.busyBorder : strip.style.idleBorder

            Text {
                anchors.centerIn: parent
                text: cell.workspace
                color: cell.active ? strip.style.activeText
                     : cell.busy ? strip.style.busyText : strip.style.idleText
                opacity: cell.active || cell.busy ? 1 : strip.style.idleTextOpacity
                font.family: strip.style.labelFamily
                font.pixelSize: strip.style.labelSize
            }

            // Хитбокс на всю высоту бара и встык с соседними ячейками:
            // клик у самого края экрана и по промежутку между ячейками
            // попадает в ближайшее пространство.
            MouseArea {
                id: hit
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width + strip.style.cellSpacing
                height: strip.style.hitHeight ? strip.style.hitHeight : parent.height
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: strip.activated(cell.workspace)
                onWheel: function(wheel) {
                    strip.stepped(wheel.angleDelta.y > 0 ? -1 : 1);
                }
            }
        }
    }
}
