pragma Singleton
import QtQuick
import Quickshell

// Two skins over the same store: "astrax" (tinted dark glass, violet accent, Rubik) and "ishell" (macOS 27 dark values
// from the iShell MacStyle: sidebar #0C0C0C@85%, content #1E1E1E, accent #0a84ff, SF Pro). ASTRAX_STORE_THEME=ishell|astrax.
Singleton {
    id: t
    readonly property string name: Quickshell.env("ASTRAX_STORE_THEME") === "ishell" ? "ishell" : "astrax"
    readonly property bool mac: name === "ishell"

    readonly property color window: mac ? "#1e1e1e" : Qt.rgba(0.047, 0.047, 0.063, 0.82)
    readonly property color sidebar: mac ? Qt.rgba(0.047, 0.047, 0.047, 0.85) : Qt.rgba(0.082, 0.082, 0.106, 0.70)
    readonly property color surface: mac ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(0.106, 0.106, 0.133, 0.72)
    readonly property color surfaceHi: mac ? Qt.rgba(1, 1, 1, 0.11) : Qt.rgba(0.141, 0.141, 0.176, 0.85)
    readonly property color line: mac ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(1, 1, 1, 0.08)
    readonly property color text: mac ? "#f2f2f7" : "#ececf2"
    readonly property color textDim: mac ? "#9b9ba1" : "#8b8b9a"
    readonly property color accent: mac ? "#0a84ff" : "#8f7cf4"
    readonly property color accentFill: mac ? "#0071e3" : "#6d58e0"   // white text on it >= 4.5:1; `accent` stays for text and marks
    readonly property color accentText: "#ffffff"
    readonly property color danger: mac ? "#ff453a" : "#e5646e"
    readonly property color ok: mac ? "#30d158" : "#7bd3a0"
    readonly property string font: mac ? "SF Pro Text" : "Rubik"
    readonly property string fontDisplay: mac ? "SF Pro Display" : "Noto Serif"   // same serif as the shell greeting
    readonly property string iconFont: "Material Symbols Outlined"

    // type scale (5 sizes) and spacing (4/8)
    readonly property int t1: 11
    readonly property int t2: 13
    readonly property int t3: 15
    readonly property int t4: 22
    readonly property int t5: mac ? 30 : 42
    readonly property int titleWeight: mac ? Font.DemiBold : Font.Normal
    readonly property real titleTrack: mac ? 0 : -0.8      // tight tracking only on large display text
    readonly property int pageX: 48
    readonly property int slow: 420
    readonly property int sp1: 4
    readonly property int sp2: 8
    readonly property int sp3: 16
    readonly property int sp4: 24
    readonly property int sp5: 32
    readonly property int tileRadius: mac ? 14 : 28
    readonly property int controlRadius: mac ? 8 : 12
    readonly property real iconRadiusK: 0.2237      // app icon corner = 22.37 % of its side (Apple icon shape)
    readonly property int rowH: 64                 // touch target >= 44, whole row clickable
    readonly property int ease: 220
    readonly property var curve: [0.23, 1, 0.32, 1, 1, 1]   // ease-out expo-ish, no bounce
}
