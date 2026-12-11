import QtQuick
import QtQuick.Effects

// Bento tile. With a screenshot it becomes the backdrop (dimmed to a tinted scrim), without one it is a flat surface.
Item {
    id: t
    property var app: ({})
    property string btnState: "idle"
    property real btnProgress: -1
    property bool large: false
    property string shot: ""
    signal opened(var iconItem)
    signal acquire()
    signal openApp()
    activeFocusOnTab: true

    Item { id: tmask; anchors.fill: parent; visible: false; layer.enabled: true
        Rectangle { anchors.fill: parent; radius: Theme.tileRadius; color: "#fff" } }
    Item {
        id: body
        anchors.fill: parent
        layer.enabled: true
        layer.effect: MultiEffect { maskEnabled: true; maskSource: tmask; maskThresholdMin: 0.5; maskSpreadAtMin: 1.0 }
        Rectangle { anchors.fill: parent; color: Theme.surface }
        Image {
            id: bg
            anchors.fill: parent
            source: t.shot; asynchronous: true; fillMode: Image.PreserveAspectCrop
            sourceSize.width: 1000
            opacity: status === Image.Ready ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Theme.slow + 200 } }
        }
        Rectangle {
            anchors.fill: parent
            visible: t.shot !== ""
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.rgba(0.04, 0.04, 0.06, t.large ? 0.58 : 0.72) }
                GradientStop { position: 0.55; color: Qt.rgba(0.04, 0.04, 0.06, t.large ? 0.72 : 0.88) }
                GradientStop { position: 1.0; color: Qt.rgba(0.04, 0.04, 0.06, 0.97) }
            }
        }
        // light from above: a 1 px lit edge that fades out, instead of a drop shadow
        Rectangle {
            anchors { left: parent.left; right: parent.right; top: parent.top }
            height: 56
            gradient: Gradient { GradientStop { position: 0; color: Qt.rgba(1, 1, 1, 0.07) } GradientStop { position: 1; color: "transparent" } }
        }
        Rectangle { anchors.fill: parent; color: Theme.surfaceHi; opacity: area.containsMouse && t.shot === "" ? 0.5 : 0; Behavior on opacity { NumberAnimation { duration: 240 } } }
    }
    Rectangle { anchors.fill: parent; radius: Theme.tileRadius; color: "transparent"; border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.10) }
    AppIcon {
        id: ic
        x: t.large ? 32 : 20; y: t.large ? parent.height - 32 - 88 : 20
        size: t.large ? 88 : 60
        source: t.app.icon || ""; stock: t.app.stock || ""; label: t.app.name || ""
    }
    Text {
        visible: t.large
        x: 32; y: 28
        text: "Destacada de hoy"
        color: Qt.rgba(1, 1, 1, 0.62); font.family: Theme.font; font.pixelSize: Theme.t2
    }
    Column {
        anchors { left: ic.right; leftMargin: 20; right: btn.left; rightMargin: 16; verticalCenter: ic.verticalCenter }
        spacing: 4
        Text {
            width: parent.width; elide: Text.ElideRight; text: t.app.name || ""
            color: "#f6f6fa"; font.family: Theme.fontDisplay; font.pixelSize: t.large ? 34 : Theme.t3; font.weight: t.large ? Theme.titleWeight : Font.Medium
            font.letterSpacing: t.large ? Theme.titleTrack : 0
        }
        Text {
            width: parent.width; elide: Text.ElideRight; text: t.app.summary || ""
            color: Qt.rgba(1, 1, 1, 0.68); font.family: Theme.font; font.pixelSize: Theme.t2
        }
    }
    MouseArea {
        id: area; anchors.fill: parent
        hoverEnabled: true; cursorShape: Qt.PointingHandCursor
        onClicked: t.opened(ic)
    }
    GetButton {
        id: btn
        anchors { right: parent.right; rightMargin: t.large ? 32 : 20; verticalCenter: ic.verticalCenter }
        big: t.large
        state: t.btnState; progress: t.btnProgress
        onAcquire: t.acquire()
        onOpen: t.openApp()
    }
    Keys.onReturnPressed: t.opened(ic)
}
