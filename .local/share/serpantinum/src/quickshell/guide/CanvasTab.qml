import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import "../"
import "../reusables"
import "../reusables/guide"
import "../reusables/buttons"

// Astrax > Infinite Canvas. The module itself (zoom and pan for floating windows) is Infinite Canvas
// for Hyprland by sarodscommits (MIT), downloaded at a pinned commit by scripts/astrax-canvas.sh.
// Settings live in ~/.config/hypr/infinite-canvas.lua and are written through that script; turning
// it on or off, and the plugin-side settings, apply at the next login (never hot-loaded).
Item {
    id: canvasTabRoot
    required property var rootObj
    required property int tabIndex
    anchors.fill: parent
    visible: rootObj.currentTab === tabIndex
    opacity: visible ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

    readonly property string cmd: Quickshell.env("HOME") + "/scripts/astrax-canvas.sh"

    // state from `astrax-canvas status` and the settings from `astrax-canvas get`
    property var st: ({ installed: false, built: false, upToDate: false, enabled: false, active: false, inputGroup: true, pin: "", missing: "" })
    property var cfg: ({})
    property bool statusLoaded: false
    property bool failed: false
    property string lastLine: ""
    property bool confirmRemove: false

    readonly property bool busy: installProc.running
    readonly property string stage: !st.installed ? "none" : (!st.upToDate ? "stale" : "ready")

    function value(sec, key, fallback) {
        const s = cfg[sec];
        return (s && s[key] !== undefined) ? s[key] : fallback;
    }
    function setCfg(sec, key, val) {
        const upd = {}; upd[sec] = {}; upd[sec][key] = val;
        const next = JSON.parse(JSON.stringify(cfg));
        if (!next[sec]) next[sec] = {};
        next[sec][key] = val;
        cfg = next;
        Quickshell.execDetached([cmd, "set", JSON.stringify(upd)]);
    }
    function refresh() {
        if (!statusProc.running) statusProc.running = true;
        if (st.installed && !getProc.running) getProc.running = true;
    }
    function runInstall() {
        failed = false;
        lastLine = "Starting...";
        installProc.command = ["bash", "-c", "exec \"$1\" " + (stage === "stale" ? "build" : "install") + " 2>&1", "_", cmd];
        installProc.running = true;
    }
    function statusText() {
        if (busy) return lastLine;
        if (failed) return "Something failed: " + lastLine + " (log: ~/.cache/astrax-canvas.log)";
        if (st.missing && st.missing.trim() !== "") return "Missing: " + st.missing.trim() + ". Install it, then come back.";
        if (stage === "none") return "Zoom and pan for your floating windows. Downloads one audited version from Codeberg and builds it for your Hyprland (a few minutes).";
        if (stage === "stale") return "Hyprland was updated since the last build. Rebuild it, then log out and back in.";
        if (st.enabled && st.active) return "Running.";
        if (st.enabled) return "Built and turned on. Log out and back in to start it.";
        if (st.active) return "Running now. It stops at the next login.";
        return "Built. Turn it on below.";
    }

    Component.onCompleted: refresh()
    onVisibleChanged: if (visible) refresh()
    Timer { interval: 2500; repeat: true; running: canvasTabRoot.visible && canvasTabRoot.busy; onTriggered: canvasTabRoot.refresh() }

    Process {
        id: statusProc
        command: [canvasTabRoot.cmd, "status"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { canvasTabRoot.st = JSON.parse(this.text.trim()); canvasTabRoot.statusLoaded = true; } catch (e) {}
                if (canvasTabRoot.st.installed && !getProc.running) getProc.running = true;
            }
        }
    }
    Process {
        id: getProc
        command: [canvasTabRoot.cmd, "get"]
        stdout: StdioCollector {
            onStreamFinished: { try { canvasTabRoot.cfg = JSON.parse(this.text.trim()); } catch (e) {} }
        }
    }
    Process {
        id: installProc
        stdout: SplitParser {
            onRead: function(line) { if (line.trim() !== "") canvasTabRoot.lastLine = line.trim(); }
        }
        onExited: function(code, status) {
            canvasTabRoot.failed = code !== 0;
            canvasTabRoot.refresh();
        }
    }
    Timer { id: confirmTimer; interval: 4000; onTriggered: canvasTabRoot.confirmRemove = false }

    Flickable {
        anchors.fill: parent; anchors.margins: rootObj.s(8)
        contentHeight: settingsCol.implicitHeight + 12
        clip: true; boundsBehavior: Flickable.StopAtBounds
        ColumnLayout {
            id: settingsCol
            width: parent.width
            spacing: rootObj.s(6)

            // ── State, download and turn on ─────────────────────────────────────────────
            SettingsBlob {
                SettingsRow {
                    rootObj: canvasTabRoot.rootObj
                    settingId: "canvas_status"; searchKeywords: "infinite canvas zoom pan floating windows download build"
                    icon: "󰛤"; title: "Infinite Canvas"; titleBold: true
                    description: canvasTabRoot.statusText()
                    wrapText: true
                    ClickButton {
                        visible: !canvasTabRoot.busy && (canvasTabRoot.stage !== "ready") && (canvasTabRoot.st.missing || "").trim() === ""
                        Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                        implicitHeight: rootObj.s(32)
                        horizontalPadding: rootObj.s(12)
                        buttonText: canvasTabRoot.stage === "stale" ? "Rebuild" : "Download and build"
                        buttonIcon: canvasTabRoot.stage === "stale" ? "󰑐" : "󰇚"
                        iconFontSize: rootObj.s(13); textFontSize: rootObj.s(11)
                        accentColor: ThemeBackend.mauve; textColor: ThemeBackend.crust
                        cornerRadius: ThemeBackend.borderRadius
                        onClicked: canvasTabRoot.runInstall()
                    }
                    // loading is a skeleton, never a spinner
                    Rectangle {
                        id: skeleton
                        visible: canvasTabRoot.busy
                        Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                        implicitWidth: rootObj.s(150); implicitHeight: rootObj.s(32)
                        radius: ThemeBackend.borderRadius
                        color: ThemeBackend.surface0
                        clip: true
                        Rectangle {
                            id: shimmer
                            width: parent.width * 0.45; height: parent.height
                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop { position: 0.0; color: "transparent" }
                                GradientStop { position: 0.5; color: Qt.alpha(ThemeBackend.text, 0.12) }
                                GradientStop { position: 1.0; color: "transparent" }
                            }
                            NumberAnimation on x {
                                running: skeleton.visible
                                from: -shimmer.width; to: skeleton.width
                                duration: 1100; loops: Animation.Infinite
                                easing.type: Easing.InOutSine
                            }
                        }
                    }
                }
                SettingsRow {
                    rootObj: canvasTabRoot.rootObj
                    settingId: "canvas_enabled"; searchKeywords: "infinite canvas turn on enable"
                    visible: canvasTabRoot.stage === "ready"
                    icon: "󰛤"; title: "Turn on"
                    description: "Takes over SUPER+D and the arrow binds from the previous infinite-desktop (same keys). Applies at the next login."
                    Toggle {
                        Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                        checked: canvasTabRoot.st.enabled === true
                        accentColor: ThemeBackend.mauve; baseColor: ThemeBackend.surface1
                        handleColor: ThemeBackend.crust; handleOffColor: ThemeBackend.text
                        onToggled: function(c) {
                            Quickshell.execDetached([canvasTabRoot.cmd, c ? "enable" : "disable"]);
                            const s = JSON.parse(JSON.stringify(canvasTabRoot.st));
                            s.enabled = c;
                            canvasTabRoot.st = s;
                        }
                    }
                }
                SettingsRow {
                    rootObj: canvasTabRoot.rootObj
                    visible: canvasTabRoot.statusLoaded && canvasTabRoot.st.installed && canvasTabRoot.st.inputGroup === false
                    icon: "󰀦"; title: "Add yourself to the input group"
                    description: "The pan daemon reads the mouse directly. Run: sudo usermod -aG input $USER, then log in again."
                }
            }

            // ── Behaviour ─────────────────────────────────────────────────────────────────
            SettingsBlob {
                visible: canvasTabRoot.st.installed
                Repeater {
                    model: [
                        {sec:"general", key:"all_floating", fallback:false, title:"Every new window opens floating", desc:"Off: windows stay as they are until you press SUPER+D on a workspace. Next login."},
                        {sec:"canvas", key:"inertia", fallback:true, title:"Glide after panning", desc:"The canvas keeps moving a moment after you let go."},
                        {sec:"canvas", key:"invert_pan", fallback:false, title:"Reverse pan direction", desc:"Move the canvas the other way."},
                        {sec:"magnet", key:"enabled", fallback:true, title:"Window magnets", desc:"Floating windows snap to each other while you drag or resize."},
                        {sec:"touchcanvas", key:"enabled", fallback:true, title:"Touchpad gestures", desc:"One finger pans and a pinch zooms while SUPER+ALT is held. Next login."},
                        {sec:"livedrag", key:"enabled", fallback:false, title:"Live reflow of tiled windows", desc:"The other tiled windows move aside while you drag one. Next login."},
                        {sec:"drawterm", key:"enabled", fallback:false, title:"Draw a terminal", desc:"Drag on the empty desktop with SUPER to open a terminal in that rectangle. Next login."}
                    ]
                    delegate: SettingsRow {
                        required property var modelData
                        rootObj: canvasTabRoot.rootObj
                        icon: "󰒓"; title: modelData.title
                        description: modelData.desc
                        Toggle {
                            Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                            checked: canvasTabRoot.value(modelData.sec, modelData.key, modelData.fallback) === true
                            accentColor: ThemeBackend.mauve; baseColor: ThemeBackend.surface1
                            handleColor: ThemeBackend.crust; handleOffColor: ThemeBackend.text
                            onToggled: function(c) { canvasTabRoot.setCfg(modelData.sec, modelData.key, c); }
                        }
                    }
                }
                SettingsRow {
                    rootObj: canvasTabRoot.rootObj
                    icon: "󰒓"; title: "Pan speed"
                    description: "Canvas pixels per mouse pixel"
                    Draggable {
                        Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                        implicitWidth: canvasTabRoot.rootObj.s(200); implicitHeight: canvasTabRoot.rootObj.s(18)
                        from: 5; to: 30; stepSize: 1; defaultValue: 16
                        showValueBubble: true
                        valueFormatter: function(v) { return (Math.round(v) / 10).toFixed(1) + "x"; }
                        value: Math.round(canvasTabRoot.value("canvas", "pan_speed", 1.6) * 10)
                        backgroundColor: ThemeBackend.surface0; accentColor: ThemeBackend.mauve
                        handleColor: ThemeBackend.text; handleBorderColor: ThemeBackend.mantle
                        property real pv: -1
                        onMoved: function(val) { pv = val; }
                        onDragFinished: { if (pv >= 0) { canvasTabRoot.setCfg("canvas", "pan_speed", Math.round(pv) / 10); pv = -1; } }
                    }
                }
                SettingsRow {
                    rootObj: canvasTabRoot.rootObj
                    icon: "󰒓"; title: "Snap distance"
                    description: "How close a window gets before it snaps to a neighbour"
                    Draggable {
                        Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                        implicitWidth: canvasTabRoot.rootObj.s(200); implicitHeight: canvasTabRoot.rootObj.s(18)
                        from: 4; to: 40; stepSize: 2; defaultValue: 16
                        showValueBubble: true
                        valueFormatter: function(v) { return Math.round(v) + " px"; }
                        value: canvasTabRoot.value("magnet", "snap", 16)
                        backgroundColor: ThemeBackend.surface0; accentColor: ThemeBackend.mauve
                        handleColor: ThemeBackend.text; handleBorderColor: ThemeBackend.mantle
                        property real pv: -1
                        onMoved: function(val) { pv = val; }
                        onDragFinished: { if (pv >= 0) { canvasTabRoot.setCfg("magnet", "snap", Math.round(pv)); pv = -1; } }
                    }
                }
            }

            // ── Shortcuts and removal ─────────────────────────────────────────────────────
            SettingsBlob {
                visible: canvasTabRoot.st.installed
                SettingsRow {
                    rootObj: canvasTabRoot.rootObj
                    icon: "󰌌"; title: "Shortcuts"; titleBold: true
                    description: "Zoom: CTRL+SUPER+wheel, CTRL+SUPER+= / - / 0\nPan: hold SUPER+ALT and drag with the left button\nTile or float the workspace: SUPER+D\nGo to the next window: SUPER+arrows\nMove a window: SUPER+SHIFT+arrows or SUPER+ALT+arrows\nResize: SUPER+CTRL+arrows"
                    wrapText: true
                }
                SettingsRow {
                    rootObj: canvasTabRoot.rootObj
                    icon: "󰆴"; title: "Remove Infinite Canvas"
                    description: "Deletes the downloaded code and the build. Your settings file stays. The previous infinite-desktop comes back at the next login."
                    ClickButton {
                        Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                        implicitHeight: rootObj.s(32)
                        horizontalPadding: rootObj.s(12)
                        buttonText: canvasTabRoot.confirmRemove ? "Click again to remove" : "Remove"
                        buttonIcon: "󰆴"
                        iconFontSize: rootObj.s(13); textFontSize: rootObj.s(11)
                        accentColor: canvasTabRoot.confirmRemove ? ThemeBackend.red : ThemeBackend.surface0
                        textColor: canvasTabRoot.confirmRemove ? ThemeBackend.crust : ThemeBackend.text
                        cornerRadius: ThemeBackend.borderRadius
                        onClicked: {
                            if (!canvasTabRoot.confirmRemove) {
                                canvasTabRoot.confirmRemove = true;
                                confirmTimer.restart();
                                return;
                            }
                            canvasTabRoot.confirmRemove = false;
                            Quickshell.execDetached([canvasTabRoot.cmd, "uninstall"]);
                            const s = JSON.parse(JSON.stringify(canvasTabRoot.st));
                            s.installed = false; s.built = false; s.upToDate = false; s.enabled = false;
                            canvasTabRoot.st = s;
                        }
                    }
                }
            }
        }
    }
}
