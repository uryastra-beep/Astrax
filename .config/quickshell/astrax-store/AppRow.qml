import QtQuick

// Compact list entry: icon, name + summary, button. The whole row opens the detail.
Item {
    id: r
    property var app: ({})
    property string btnState: "idle"
    property real btnProgress: -1
    signal opened(var iconItem)
    signal acquire()
    signal openApp()
    property int enterDelay: -1          // >= 0: short staggered entrance (first rows of a page only)
    height: Theme.rowH + 24
    activeFocusOnTab: true
    opacity: enterDelay >= 0 ? 0 : 1
    transform: Translate { id: tr; y: r.enterDelay >= 0 ? 12 : 0 }
    Component.onCompleted: if (enterDelay >= 0) enter.start()
    SequentialAnimation {
        id: enter
        PauseAnimation { duration: Math.max(0, r.enterDelay) }
        ParallelAnimation {
            NumberAnimation { target: r; property: "opacity"; to: 1; duration: Theme.slow; easing.type: Easing.OutCubic }
            NumberAnimation { target: tr; property: "y"; to: 0; duration: Theme.slow; easing.type: Easing.OutExpo }
        }
    }

    Rectangle {
        anchors.fill: parent; radius: Theme.controlRadius + 4
        color: Theme.surfaceHi
        opacity: area.containsMouse || r.activeFocus ? 0.5 : 0
        Behavior on opacity { NumberAnimation { duration: 240 } }
    }
    AppIcon {
        id: ic
        x: 12; anchors.verticalCenter: parent.verticalCenter
        size: 60; source: r.app.icon || ""; stock: r.app.stock || ""; label: r.app.name || ""
    }
    Column {
        anchors { left: ic.right; leftMargin: 14; right: btn.left; rightMargin: 14; verticalCenter: parent.verticalCenter }
        spacing: 2
        Text {
            width: parent.width; elide: Text.ElideRight; text: r.app.name || ""
            color: Theme.text; font.family: Theme.font; font.pixelSize: Theme.t3; font.weight: Font.Medium
        }
        Text {
            width: parent.width; elide: Text.ElideRight; text: r.app.summary || ""
            color: Theme.textDim; font.family: Theme.font; font.pixelSize: Theme.t2
        }
    }
    GetButton {
        id: btn
        anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
        state: r.btnState; progress: r.btnProgress
        onAcquire: r.acquire()
        onOpen: r.openApp()
    }
    MouseArea {
        id: area; anchors { left: parent.left; top: parent.top; bottom: parent.bottom; right: btn.left }
        hoverEnabled: true; cursorShape: Qt.PointingHandCursor
        onClicked: r.opened(ic)
    }
    Keys.onReturnPressed: r.opened(ic)
}
