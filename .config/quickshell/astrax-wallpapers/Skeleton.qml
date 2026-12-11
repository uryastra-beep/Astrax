import QtQuick

// Loading placeholder (never a spinner): a soft block with a light sweep.
Rectangle {
    id: s
    color: Theme.surface
    clip: true
    radius: Theme.controlRadius
    Rectangle {
        width: parent.width * 0.5; height: parent.height
        x: -width
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: "transparent" }
            GradientStop { position: 0.5; color: Qt.rgba(1, 1, 1, 0.07) }
            GradientStop { position: 1; color: "transparent" }
        }
        NumberAnimation on x { from: -s.width * 0.5; to: s.width; duration: 1400; loops: Animation.Infinite; running: s.visible }
    }
}
