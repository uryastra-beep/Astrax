import QtQuick
import QtQuick.Effects
import Quickshell

// App icon: the catalog file when there is one, the installed theme icon otherwise, and as last resort the initial
// on a tinted tile (only used for AUR packages, which ship no icon at all).
Item {
    id: r
    property string source: ""
    property string stock: ""
    property string label: ""
    property real size: 64
    width: size; height: size

    readonly property string themed: stock !== "" ? Quickshell.iconPath(stock, true) : ""
    readonly property string url: source !== "" ? source : themed

    // every icon sits in the same continuous-corner shape, so third-party icons read as one curated set
    Item { id: mk; anchors.fill: parent; visible: false; layer.enabled: true
        Rectangle { anchors.fill: parent; radius: r.size * Theme.iconRadiusK; color: "#fff" } }
    Item {
        anchors.fill: parent
        layer.enabled: img.status === Image.Ready
        layer.effect: MultiEffect { maskEnabled: true; maskSource: mk; maskThresholdMin: 0.5; maskSpreadAtMin: 1.0 }
    Image {
        id: img
        anchors.fill: parent
        source: r.url
        sourceSize: Qt.size(r.size * 2, r.size * 2)
        fillMode: Image.PreserveAspectFit
        asynchronous: true
        smooth: true; mipmap: true
        visible: status === Image.Ready
        opacity: status === Image.Ready ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 160 } }
    }
    }
    Rectangle {
        anchors.fill: parent
        visible: r.url === "" || img.status === Image.Error
        radius: r.size * 0.2237
        color: Qt.hsla((r.label.charCodeAt(0) * 37 % 360) / 360, 0.28, 0.30, 1)
        Text {
            anchors.centerIn: parent
            text: r.label.charAt(0).toUpperCase()
            color: "#f4f4f8"
            font.family: Theme.fontDisplay; font.pixelSize: r.size * 0.46; font.weight: Font.DemiBold
        }
    }
}
