import QtQuick

// A row of options (wraps to several lines). One value is selected; clicking the selected one again does nothing.
Flow {
    id: c
    property var options: []            // [{ label, value }]
    property var current: ""
    property bool multi: false          // multi: current is an array of values
    signal picked(var value)
    spacing: 6
    Repeater {
        model: c.options
        delegate: Rectangle {
            required property var modelData
            readonly property bool on: c.multi ? c.current.indexOf(modelData.value) >= 0 : c.current === modelData.value
            height: 32; width: lb.implicitWidth + 24; radius: 16
            color: on ? Theme.accentFill : (ma.containsMouse ? Theme.surfaceHi : Theme.surface)
            border.width: 1; border.color: on ? "transparent" : Theme.line
            Behavior on color { ColorAnimation { duration: 160 } }
            Accessible.role: c.multi ? Accessible.CheckBox : Accessible.RadioButton
            Accessible.name: modelData.label; Accessible.checked: on
            Text { id: lb; anchors.centerIn: parent; text: modelData.label; color: on ? Theme.accentText : Theme.text
                font.family: Theme.font; font.pixelSize: Theme.t2; font.weight: on ? Font.Medium : Font.Normal }
            scale: ma.pressed ? 0.97 : 1
            Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
            MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: c.picked(modelData.value) }
        }
    }
}
