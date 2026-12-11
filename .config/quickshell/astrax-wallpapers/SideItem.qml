import QtQuick

// Sidebar entry. The active pill is one shared element in the sidebar (it slides between entries).
Item {
    id: s
    property string icon: ""
    property string label: ""
    property bool active: false
    property int badge: 0
    signal clicked()
    height: 36

    Rectangle {
        anchors.fill: parent; radius: Theme.controlRadius + 2
        color: Theme.surfaceHi
        opacity: !s.active && area.containsMouse ? 0.7 : 0
        Behavior on opacity { NumberAnimation { duration: 140 } }
    }
    Icon {
        x: 10; anchors.verticalCenter: parent.verticalCenter; width: 24
        name: s.icon; horizontalAlignment: Text.AlignHCenter
        color: s.active ? Theme.accent : Theme.textDim
        Behavior on color { ColorAnimation { duration: Theme.ease } }
    }
    Text {
        x: 42; anchors.verticalCenter: parent.verticalCenter
        text: s.label
        color: s.active ? Theme.text : Theme.textDim
        font.family: Theme.font; font.pixelSize: Theme.t2; font.weight: s.active ? Font.Medium : Font.Normal
        Behavior on color { ColorAnimation { duration: Theme.ease } }
    }
    Rectangle {
        visible: s.badge > 0
        anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
        height: 20; width: Math.max(20, bt.implicitWidth + 12); radius: 10; color: Theme.surfaceHi
        Text { id: bt; anchors.centerIn: parent; text: s.badge; color: Theme.textDim; font.family: Theme.font; font.pixelSize: Theme.t1; font.features: ({ "tnum": 1 }) }
    }
    scale: area.pressed ? 0.98 : 1
    Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
    MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; onClicked: s.clicked() }
}
