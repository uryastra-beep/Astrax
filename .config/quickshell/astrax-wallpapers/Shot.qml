import QtQuick
import QtQuick.Effects

// One wallpaper in the gallery. No frame and no card: the picture is the design. Title, author and size
// appear on hover over a soft scrim; the save button lives in the same corner.
Item {
    id: s
    property var wp: ({})
    property real saving: -2          // -2 not saving, -1 unknown, 0..100
    property int enterDelay: -1
    signal opened(var tile)
    signal save()
    readonly property real ratio: wp.w > 0 && wp.h > 0 ? wp.h / wp.w : 0.5625
    height: width * ratio
    activeFocusOnTab: true
    Accessible.role: Accessible.Button; Accessible.name: wp.title || "Wallpaper"
    opacity: enterDelay >= 0 ? 0 : 1
    transform: Translate { id: tr; y: s.enterDelay >= 0 ? 14 : 0 }
    Component.onCompleted: if (enterDelay >= 0) enter.start()
    SequentialAnimation {
        id: enter
        PauseAnimation { duration: Math.max(0, s.enterDelay) }
        ParallelAnimation {
            NumberAnimation { target: s; property: "opacity"; to: 1; duration: Theme.slow; easing.type: Easing.OutCubic }
            NumberAnimation { target: tr; property: "y"; to: 0; duration: Theme.slow; easing.type: Easing.OutExpo }
        }
    }

    Item { id: mask; anchors.fill: parent; visible: false; layer.enabled: true
        Rectangle { anchors.fill: parent; radius: 20; color: "#fff" } }
    Item {
        anchors.fill: parent
        layer.enabled: true
        layer.effect: MultiEffect { maskEnabled: true; maskSource: mask; maskThresholdMin: 0.5; maskSpreadAtMin: 1.0 }
        Rectangle { anchors.fill: parent; color: Theme.surface }
        Skeleton { anchors.fill: parent; radius: 0; visible: img.status !== Image.Ready }
        Image {
            id: img
            anchors.fill: parent
            source: s.wp.thumb || ""; asynchronous: true; fillMode: Image.PreserveAspectCrop
            sourceSize.width: 520
            opacity: status === Image.Ready ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Theme.slow } }
        }
        Rectangle {
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            height: parent.height * 0.55
            opacity: area.containsMouse || s.activeFocus || s.saving > -2 ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 240 } }
            gradient: Gradient { GradientStop { position: 0; color: "transparent" } GradientStop { position: 1; color: Qt.rgba(0.03, 0.03, 0.05, 0.88) } }
        }
    }
    Rectangle { anchors.fill: parent; radius: 20; color: "transparent"; border.width: 1; border.color: Qt.rgba(1, 1, 1, area.containsMouse ? 0.22 : 0.10)
        Behavior on border.color { ColorAnimation { duration: 240 } } }

    Column {
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 16 }
        anchors.rightMargin: 64
        spacing: 2
        opacity: area.containsMouse || s.activeFocus ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 240 } }
        Text { width: parent.width; elide: Text.ElideRight; text: s.wp.title || ""; color: "#f6f6fa"; font.family: Theme.fontDisplay; font.pixelSize: Theme.t3; font.weight: Theme.titleWeight }
        Text { width: parent.width; elide: Text.ElideRight; color: Qt.rgba(1, 1, 1, 0.66); font.family: Theme.font; font.pixelSize: Theme.t1; font.features: ({ "tnum": 1 })
            text: (s.wp.author || "") + (s.wp.w > 0 ? "  ·  " + s.wp.w + "×" + s.wp.h : "") }
    }
    MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: s.opened(s) }
    Keys.onReturnPressed: s.opened(s)

    // save button
    Rectangle {
        id: sb
        width: 40; height: 40; radius: 20
        anchors { right: parent.right; bottom: parent.bottom; margins: 12 }
        color: s.wp.saved ? Theme.accentFill : Qt.rgba(0.05, 0.05, 0.07, 0.72)
        border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.16)
        opacity: area.containsMouse || sArea.containsMouse || s.activeFocus || s.saving > -2 || s.wp.saved ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 240 } }
        Behavior on color { ColorAnimation { duration: 200 } }
        Accessible.role: Accessible.Button; Accessible.name: s.wp.saved ? "Guardado" : "Guardar"
        Icon { anchors.centerIn: parent; visible: s.saving <= -2; name: s.wp.saved ? "check" : "download"; color: "#fff"; font.pixelSize: 20 }
        Text { anchors.centerIn: parent; visible: s.saving > -2; text: s.saving < 0 ? "…" : Math.round(s.saving); color: "#fff"; font.family: Theme.font; font.pixelSize: Theme.t2; font.features: ({ "tnum": 1 }) }
        scale: sArea.pressed ? 0.94 : 1
        Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
        MouseArea { id: sArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; enabled: !s.wp.saved && s.saving <= -2; onClicked: s.save() }
    }
}
