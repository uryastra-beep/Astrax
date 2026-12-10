import QtQuick
import QtQuick.Effects
import QtQuick.Shapes

// Astrax SDDM: the user's wallpaper (bg.png, copied by astrax-sddm-sync), light blur,
// iPhone-style clock (frosted glass digits) and a Liquid Glass pill for the password.
Item {
    id: root
    width: 1920
    height: 1080

    readonly property real u: height / 1080
    readonly property color ink: "#f4eefb"
    readonly property color accent: "#d9c2ff"
    readonly property color errorCol: "#ffb4ab"
    readonly property bool hasSddm: typeof sddm !== "undefined"
    property int sessionIndex: (typeof sessionModel !== "undefined" && sessionModel.lastIndex >= 0) ? sessionModel.lastIndex : 0
    property bool active: false
    property bool busy: false
    property string errorText: ""
    property var now: new Date()

    function reveal() {
        if (busy) return
        active = true
        pwd.forceActiveFocus()
    }
    function hide() {
        active = false
        pwd.text = ""
        errorText = ""
        root.forceActiveFocus()
    }
    function submit() {
        if (busy || pwd.text.length === 0 || !hasSddm) return
        busy = true
        errorText = ""
        let user = userHelper.currentItem ? userHelper.currentItem.uLogin : userModel.lastUser
        sddm.login(user, pwd.text, sessionIndex)
    }

    focus: true
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Escape) { hide(); return }
        if (!active) { reveal() }
    }

    Timer { interval: 1000; running: true; repeat: true; onTriggered: root.now = new Date() }
    Timer { id: errTimer; interval: 4000; onTriggered: root.errorText = "" }

    ListView {
        id: userHelper
        model: typeof userModel !== "undefined" ? userModel : null
        currentIndex: (typeof userModel !== "undefined" && userModel.lastIndex >= 0) ? userModel.lastIndex : 0
        width: 1; height: 1; opacity: 0
        delegate: Item { property string uLogin: model.name || "" }
    }

    Connections {
        target: root.hasSddm ? sddm : null
        function onLoginFailed() {
            root.busy = false
            pwd.text = ""
            root.errorText = "Wrong password. Check caps lock and try again."
            errTimer.restart()
            shake.restart()
            pwd.forceActiveFocus()
        }
    }

    // ---------- background ----------
    Rectangle { anchors.fill: parent; color: "#150d1c" }

    Item {
        id: scene
        anchors.fill: parent
        Image {
            id: bgImg
            anchors.fill: parent
            source: "bg.png"
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            visible: false
        }
        MultiEffect {
            anchors.fill: parent
            source: bgImg
            blurEnabled: true
            blur: root.active ? 0.42 : 0.28
            blurMax: 48
            Behavior on blur { NumberAnimation { duration: 450; easing.type: Easing.OutCubic } }
        }
        Rectangle {
            anchors.fill: parent
            color: "#150d1c"
            opacity: root.active ? 0.10 : 0.18
            Behavior on opacity { NumberAnimation { duration: 450; easing.type: Easing.OutCubic } }
        }
    }

    ShaderEffectSource { id: sceneTex; sourceItem: scene; live: true; visible: false }

    MouseArea { anchors.fill: parent; onClicked: root.reveal() }

    // ---------- iPhone clock ----------
    Item {
        id: clock
        width: 520 * root.u
        height: 420 * root.u
        x: (root.width - width) / 2
        y: root.height * 0.40 - height / 2

        readonly property string hourStr: String((root.now.getHours() % 12) || 12)
        readonly property string minStr: (root.now.getMinutes() < 10 ? "0" : "") + root.now.getMinutes()
        readonly property var chars: (hourStr + ":" + minStr).split("")
        readonly property int digitCount: chars.length - 1
        readonly property real dateH: Math.max(18 * root.u, height * 0.075)
        readonly property real areaTop: dateH + height * 0.04
        readonly property real areaW: width * 0.94
        readonly property real areaH: Math.max(1, height - areaTop - height * 0.03)
        readonly property real gapR: 0.12
        readonly property real colonR: 0.4
        readonly property real cw: Math.max(1, Math.min(areaH * 0.34, areaW / (digitCount + colonR + (digitCount + 1) * gapR)))
        readonly property real gap: cw * gapR
        readonly property real colonW: cw * colonR
        readonly property real contentW: cw * (digitCount + colonR) + gap * digitCount
        readonly property real stroke: cw * 0.26

        readonly property string dateStr: {
            let s = Qt.locale("es_ES").toString(root.now, "ddd d MMM").replace(/\./g, "")
            return s.charAt(0).toUpperCase() + s.slice(1)
        }

        function rr(x0, y0, x1, y1, r) {
            return "M" + (x0 + r) + " " + y0 + " H" + (x1 - r) + " A" + r + " " + r + " 0 0 1 " + x1 + " " + (y0 + r)
                + " V" + (y1 - r) + " A" + r + " " + r + " 0 0 1 " + (x1 - r) + " " + y1
                + " H" + (x0 + r) + " A" + r + " " + r + " 0 0 1 " + x0 + " " + (y1 - r)
                + " V" + (y0 + r) + " A" + r + " " + r + " 0 0 1 " + (x0 + r) + " " + y0 + " Z"
        }
        function glyphPath(ch, w, h, s) {
            let x0 = s / 2, x1 = w - s / 2, y0 = s / 2, y1 = h - s / 2
            let ym = h / 2, r = (x1 - x0) / 2
            switch (ch) {
            case "0": return rr(x0, y0, x1, y1, r)
            case "1": return "M" + x0 + " " + (y0 + r) + " L" + x1 + " " + y0 + " V" + y1
            case "2": {
                let d = (y1 - y0 - r) * 0.45
                return "M" + x0 + " " + (y0 + r) + " A" + r + " " + r + " 0 0 1 " + x1 + " " + (y0 + r)
                    + " C" + x1 + " " + (y0 + r + d) + " " + x0 + " " + (y1 - d) + " " + x0 + " " + y1 + " H" + x1
            }
            case "3":
                return "M" + x0 + " " + (y0 + r) + " A" + r + " " + r + " 0 0 1 " + x1 + " " + (y0 + r)
                    + " V" + (ym - r) + " A" + r + " " + r + " 0 0 1 " + (x1 - r) + " " + ym
                    + " H" + (x0 + r * 0.3)
                    + " M" + (x1 - r) + " " + ym + " A" + r + " " + r + " 0 0 1 " + x1 + " " + (ym + r)
                    + " V" + (y1 - r) + " A" + r + " " + r + " 0 0 1 " + x0 + " " + (y1 - r)
            case "4": {
                let xs = x0 + (x1 - x0) * 0.68, yb = y0 + (y1 - y0) * 0.7
                return "M" + xs + " " + y1 + " V" + y0 + " L" + x0 + " " + yb + " H" + x1
            }
            case "5": {
                let yq = ym + 0.04 * h
                return "M" + x1 + " " + y0 + " H" + x0 + " V" + yq + " H" + (x1 - r)
                    + " A" + r + " " + r + " 0 0 1 " + x1 + " " + (yq + r)
                    + " V" + (y1 - r) + " A" + r + " " + r + " 0 0 1 " + (x1 - r) + " " + y1 + " H" + x0
            }
            case "6": case "9": {
                let yq = ym + 0.04 * h
                return "M" + x1 + " " + y0 + " H" + (x0 + r)
                    + " A" + r + " " + r + " 0 0 0 " + x0 + " " + (y0 + r)
                    + " V" + (y1 - r) + " A" + r + " " + r + " 0 0 0 " + (x0 + r) + " " + y1
                    + " H" + (x1 - r) + " A" + r + " " + r + " 0 0 0 " + x1 + " " + (y1 - r)
                    + " V" + (yq + r) + " A" + r + " " + r + " 0 0 0 " + (x1 - r) + " " + yq + " H" + x0
            }
            case "7": return "M" + x0 + " " + y0 + " H" + x1 + " L" + (x0 + (x1 - x0) * 0.3) + " " + y1
            case "8": return rr(x0, y0, x1, ym, r) + " " + rr(x0, ym, x1, y1, r)
            }
            return ""
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            y: clock.height * 0.01
            height: clock.dateH
            verticalAlignment: Text.AlignVCenter
            text: clock.dateStr
            color: root.ink
            opacity: 0.85
            font.weight: Font.DemiBold
            font.pixelSize: clock.dateH * 0.8
        }

        component GlyphRow: Row {
            id: gr
            property color col: "white"
            property real sw: clock.stroke
            spacing: clock.gap
            Repeater {
                model: clock.chars.length
                Item {
                    id: cell
                    required property int index
                    readonly property string ch: clock.chars[index] !== undefined ? clock.chars[index] : ""
                    readonly property bool colon: ch === ":"
                    width: colon ? clock.colonW : clock.cw
                    height: clock.areaH
                    Shape {
                        anchors.fill: parent
                        visible: !cell.colon && cell.ch !== ""
                        rotation: cell.ch === "9" ? 180 : 0
                        preferredRendererType: Shape.CurveRenderer
                        ShapePath {
                            strokeWidth: gr.sw
                            strokeColor: gr.col
                            fillColor: "transparent"
                            capStyle: ShapePath.RoundCap
                            joinStyle: ShapePath.RoundJoin
                            PathSvg { path: clock.glyphPath(cell.ch, cell.width, cell.height, clock.stroke) }
                        }
                    }
                    Repeater {
                        model: cell.colon ? 2 : 0
                        Rectangle {
                            required property int index
                            width: Math.max(1, clock.stroke * 1.1 - (clock.stroke - gr.sw))
                            height: width
                            radius: width / 2
                            color: gr.col
                            x: (cell.width - width) / 2
                            y: cell.height * (index === 0 ? 0.35 : 0.65) - height / 2
                        }
                    }
                }
            }
        }

        Item {
            id: digits
            x: (clock.width - clock.contentW) / 2
            y: clock.areaTop
            width: clock.contentW
            height: clock.areaH

            GlyphRow { id: maskRow; col: "white" }
            ShaderEffectSource {
                id: maskSrc
                sourceItem: maskRow
                hideSource: true
                visible: false
                live: true
                smooth: true
            }
            // Liquid Glass of the digits (same shader as srp's iPhone clock)
            ShaderEffect {
                anchors.fill: parent
                property var src: sceneTex
                property var maskTex: maskSrc
                property real strength: 0.7
                property real band: Math.max(2, Math.min(clock.stroke * 0.45, 24))
                property real hasBackdrop: 1
                property real vignette: 0.65
                property real outline: 0.9
                property vector2d size: Qt.vector2d(width, height)
                property vector2d origin: Qt.vector2d(clock.x + digits.x, clock.y + digits.y)
                property vector2d screen: Qt.vector2d(root.width, root.height)
                property color tint: "#d9b8ff"
                fragmentShader: Qt.resolvedUrl("glass-glyph.frag.qsb")
            }
        }
    }

    // ---------- Liquid Glass pill ----------
    Item {
        id: pill
        width: 380 * root.u
        height: 60 * root.u
        x: (root.width - width) / 2
        property real t: root.active ? 1 : 0
        y: root.height * 0.70 - height / 2 + 14 * root.u * (1 - t)
        opacity: t
        scale: 0.94 + 0.06 * t
        visible: opacity > 0.01
        Behavior on t { NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }

        transform: Translate { id: shakeT; x: 0 }
        SequentialAnimation {
            id: shake
            NumberAnimation { target: shakeT; property: "x"; to: -9 * root.u; duration: 50 }
            NumberAnimation { target: shakeT; property: "x"; to: 9 * root.u; duration: 70 }
            NumberAnimation { target: shakeT; property: "x"; to: -6 * root.u; duration: 70 }
            NumberAnimation { target: shakeT; property: "x"; to: 0; duration: 60 }
        }

        ShaderEffectSource {
            id: pillSrc
            sourceItem: scene
            sourceRect: Qt.rect(pill.x, pill.y, pill.width, pill.height)
            live: true
            visible: false
        }
        Item {
            id: pillMask
            anchors.fill: parent
            visible: false
            layer.enabled: true
            Rectangle { anchors.fill: parent; radius: height / 2 }
        }
        MultiEffect {
            anchors.fill: parent
            source: pillSrc
            blurEnabled: true
            blur: 1.0
            blurMax: 40
            saturation: 0.25
            brightness: 0.10
            maskEnabled: true
            maskSource: pillMask
        }
        // edge refraction (the island's LG shader)
        ShaderEffect {
            anchors.fill: parent
            property var src: sceneTex
            property real radius: height / 2
            property real strength: 0.6
            property real band: Math.min(height / 2, 14 + 0.6 * 20)
            property vector2d stretch: Qt.vector2d(1, 1)
            property vector2d size: Qt.vector2d(width, height)
            property vector2d origin: Qt.vector2d(pill.x, pill.y)
            property vector2d screen: Qt.vector2d(root.width, root.height)
            fragmentShader: Qt.resolvedUrl("glass-soft-blur.frag.qsb")
        }
        Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: Qt.rgba(1, 1, 1, 0.05)
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.24)
        }
        // top edge highlight
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 1
            width: parent.width - pill.height
            height: 1
            color: Qt.rgba(1, 1, 1, 0.35)
        }

        // skeleton while validating
        Rectangle {
            id: shimmer
            anchors.fill: parent
            radius: height / 2
            visible: root.busy
            color: "transparent"
            clip: true
            Rectangle {
                id: sweep
                width: parent.width * 0.35
                height: parent.height
                radius: height / 2
                color: Qt.rgba(1, 1, 1, 0.16)
                NumberAnimation on x {
                    running: root.busy
                    loops: Animation.Infinite
                    from: -sweep.width
                    to: shimmer.width
                    duration: 1100
                }
            }
        }

        // padlock
        Item {
            id: lockIcon
            width: pill.height - 12 * root.u
            height: width
            x: 6 * root.u
            anchors.verticalCenter: parent.verticalCenter
            Rectangle { anchors.fill: parent; radius: width / 2; color: Qt.rgba(1, 1, 1, 0.12) }
            Rectangle {
                id: body
                width: parent.width * 0.34
                height: parent.width * 0.26
                radius: 3 * root.u
                color: root.ink
                anchors.horizontalCenter: parent.horizontalCenter
                y: parent.height * 0.48
            }
            Rectangle {
                width: body.width * 0.62
                height: parent.width * 0.22
                radius: width / 2
                color: "transparent"
                border.width: 2 * root.u
                border.color: root.ink
                anchors.horizontalCenter: parent.horizontalCenter
                y: parent.height * 0.30
            }
        }

        TextInput {
            id: pwd
            anchors.left: lockIcon.right
            anchors.right: goBtn.left
            anchors.leftMargin: 14 * root.u
            anchors.rightMargin: 10 * root.u
            anchors.verticalCenter: parent.verticalCenter
            echoMode: TextInput.Password
            passwordCharacter: "•"
            color: root.ink
            selectionColor: root.accent
            selectedTextColor: "#150d1c"
            font.pixelSize: 18 * root.u
            clip: true
            enabled: !root.busy
            horizontalAlignment: TextInput.AlignHCenter
            onAccepted: root.submit()
            Keys.onEscapePressed: root.hide()
            Text {
                anchors.fill: parent
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                visible: pwd.text.length === 0
                text: "Password"
                color: root.ink
                opacity: 0.55
                font.pixelSize: 16 * root.u
            }
        }

        // submit button
        Rectangle {
            id: goBtn
            width: pill.height - 12 * root.u
            height: width
            radius: width / 2
            anchors.right: parent.right
            anchors.rightMargin: 6 * root.u
            anchors.verticalCenter: parent.verticalCenter
            color: pwd.text.length > 0 ? root.accent : Qt.rgba(1, 1, 1, 0.12)
            scale: goArea.pressed ? 0.95 : 1
            Behavior on color { ColorAnimation { duration: 160 } }
            Behavior on scale { NumberAnimation { duration: 100 } }
            // arrow
            Shape {
                anchors.centerIn: parent
                width: parent.width * 0.4
                height: width
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeWidth: 2.2 * root.u
                    strokeColor: pwd.text.length > 0 ? "#150d1c" : root.ink
                    fillColor: "transparent"
                    capStyle: ShapePath.RoundCap
                    joinStyle: ShapePath.RoundJoin
                    PathSvg { path: "M2 10 H18 M11 3 L18 10 L11 17" }
                }
            }
            MouseArea {
                id: goArea
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.submit()
            }
        }
    }

    // error message (cause + what to do)
    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        y: pill.y + pill.height + 18 * root.u
        text: root.errorText
        color: root.errorCol
        opacity: root.errorText.length > 0 ? 1 : 0
        font.pixelSize: 15 * root.u
        Behavior on opacity { NumberAnimation { duration: 200 } }
    }

    // ---------- power (bottom right) ----------
    Row {
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 32 * root.u
        spacing: 12 * root.u
        visible: root.hasSddm

        Repeater {
            model: [
                { tip: "Reiniciar", act: "reboot", path: "M14 4 A7 7 0 1 0 17 10 M14 1 V5 H10" },
                { tip: "Apagar", act: "off", path: "M10 2 V9 M5.5 5 A7 7 0 1 0 14.5 5" }
            ]
            Rectangle {
                id: pb
                required property var modelData
                width: 48 * root.u
                height: width
                radius: width / 2
                color: pbArea.containsMouse ? Qt.rgba(1, 1, 1, 0.20) : Qt.rgba(1, 1, 1, 0.10)
                border.width: 1
                border.color: Qt.rgba(1, 1, 1, 0.18)
                Behavior on color { ColorAnimation { duration: 140 } }
                Shape {
                    anchors.centerIn: parent
                    width: parent.width * 0.42
                    height: width
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        strokeWidth: 2 * root.u
                        strokeColor: root.ink
                        fillColor: "transparent"
                        capStyle: ShapePath.RoundCap
                        joinStyle: ShapePath.RoundJoin
                        PathSvg { path: pb.modelData.path }
                    }
                }
                MouseArea {
                    id: pbArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: pb.modelData.act === "off" ? sddm.powerOff() : sddm.reboot()
                }
                ToolTipLabel { target: pb; text: pb.modelData.tip; show: pbArea.containsMouse }
            }
        }
    }

    component ToolTipLabel: Rectangle {
        property Item target
        property string text
        property bool show: false
        parent: target
        anchors.bottom: target.top
        anchors.bottomMargin: 8 * root.u
        anchors.horizontalCenter: target.horizontalCenter
        width: tl.implicitWidth + 16 * root.u
        height: tl.implicitHeight + 8 * root.u
        radius: height / 2
        color: Qt.rgba(0.08, 0.05, 0.11, 0.8)
        opacity: show ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 120 } }
        Text { id: tl; anchors.centerIn: parent; text: parent.text; color: root.ink; font.pixelSize: 13 * root.u }
    }

    Component.onCompleted: root.forceActiveFocus()
}
