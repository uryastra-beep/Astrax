import QtQuick

// Obtener -> (progress capsule) -> Abrir. The capsule is the same object in the three states, so the change reads as
// one thing transforming, like the real App Store button.
Item {
    id: b
    property string state: "idle"        // idle | busy | installed
    property real progress: -1           // 0..100, -1 = unknown
    property string idleText: "Obtener"
    property bool big: false
    signal acquire()
    signal open()
    implicitWidth: big ? 104 : 76
    implicitHeight: big ? 36 : 30
    width: implicitWidth; height: implicitHeight
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: state === "installed" ? "Abrir" : state === "busy" ? "Instalando" : idleText

    readonly property bool busy: state === "busy"
    Rectangle {
        id: cap
        anchors.fill: parent
        radius: height / 2
        clip: true
        color: b.big && b.state === "idle" ? Theme.accentFill : b.busy ? Theme.surface : Theme.surfaceHi
        border.width: b.activeFocus ? 2 : 0; border.color: Theme.text
        Behavior on color { ColorAnimation { duration: Theme.ease } }
        // progress fill
        Rectangle {
            visible: b.busy
            anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
            width: b.progress < 0 ? 0 : parent.width * b.progress / 100
            color: Theme.accentFill
            Behavior on width { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
        }
        // unknown progress: a sweep instead of a spinner
        Rectangle {
            visible: b.busy && b.progress < 0
            width: parent.width * 0.4; height: parent.height; color: Theme.accentFill; opacity: 0.55
            NumberAnimation on x { from: -cap.width * 0.4; to: cap.width; duration: 1100; loops: Animation.Infinite; running: b.busy && b.progress < 0 }
        }
        Text {
            anchors.centerIn: parent
            text: b.state === "installed" ? "Abrir" : b.busy ? (b.progress < 0 ? "Instalando" : Math.round(b.progress) + " %") : b.idleText
            color: b.state === "installed" ? Theme.text : b.busy ? Theme.text : (b.big ? Theme.accentText : Theme.accent)
            font.family: Theme.font; font.pixelSize: Theme.t2; font.weight: Font.DemiBold
            font.features: ({ "tnum": 1 })
        }
    }
    scale: area.pressed ? 0.97 : 1
    Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
    opacity: area.containsMouse && !busy ? 0.92 : 1
    MouseArea {
        id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
        enabled: !b.busy
        onClicked: b.state === "installed" ? b.open() : b.acquire()
    }
    Keys.onReturnPressed: if (!busy) (state === "installed" ? open() : acquire())
    Keys.onSpacePressed: if (!busy) (state === "installed" ? open() : acquire())
}
