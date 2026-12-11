import QtQuick

// One icon set (Material Symbols Outlined, ligatures), one stroke weight.
Text {
    property string name: ""
    text: name
    font.family: Theme.iconFont
    font.pixelSize: 20
    font.variableAxes: ({ "wght": 300, "FILL": 0, "opsz": 24 })
    color: Theme.text
    renderType: Text.NativeRendering
}
