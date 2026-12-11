import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import "../"
import "../reusables"
import "../reusables/guide"
import "../reusables/inputs"
import "../reusables/buttons"

// Astrax > Windows. The look of every window, and of single apps. Choices are written by
// scripts/astrax-windows.sh to ~/.config/astrax/windows.json (and the Hyprland side,
// ~/.config/astrax/windows.lua, which config/windows.lua reads). A change applies a moment after the last
// one with a config-only reload, so sliders can be dragged without reloading on every step.
Item {
    id: winTabRoot
    required property var rootObj
    required property int tabIndex
    anchors.fill: parent
    visible: rootObj.currentTab === tabIndex
    opacity: visible ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

    readonly property string cmd: Quickshell.env("HOME") + "/scripts/astrax-windows.sh"

    // { global: {...effective values}, apps: [{class, ...overrides}], borders: [...] }
    property var cfg: ({ global: { style: "astrax", active_opacity: 0.95, inactive_opacity: 0.85, border_size: 2, rounding: 14, bar_height: 30, border_color: "astrax" }, apps: [] })
    property var openClasses: []
    property string selApp: ""
    property bool loaded: false
    property bool confirmReset: false

    readonly property var kittyNames: ["Transparent (default)", "Black", "Dark gray", "Purple", "Blue", "Green", "Theme color"]
    readonly property var kittyIds: ["transparent", "black", "gray", "purple", "blue", "green", "theme"]
    readonly property bool kittySelected: selApp === "kitty"
    function kittyPreset() { return (cfg.kitty && cfg.kitty.preset) ? cfg.kitty.preset : "transparent"; }
    function kittyOpacity() { return (cfg.kitty && cfg.kitty.opacity !== undefined) ? cfg.kitty.opacity : 0.92; }
    property var pendingKitty: ({})
    function previewKitty(key, val) {
        const c = JSON.parse(JSON.stringify(cfg)); if (!c.kitty) c.kitty = {};
        if (val === null || val === "transparent") delete c.kitty[key]; else c.kitty[key] = val;
        if (c.kitty.preset === undefined) delete c.kitty.opacity;
        cfg = c;
    }
    function setKitty(key, val) {            // kitty re-reads its own config, so no Hyprland reload is needed
        previewKitty(key, val);
        pendingKitty[key] = val; kittyTimer.restart();
    }
    Timer {
        id: kittyTimer; interval: 500
        onTriggered: {
            const p = winTabRoot.pendingKitty; winTabRoot.pendingKitty = {};
            if (Object.keys(p).length > 0) Quickshell.execDetached([winTabRoot.cmd, "set-kitty", JSON.stringify(p)]);
        }
    }

    readonly property var styleNames: ["Astrax (macOS)", "Classic (Hyprland)"]
    readonly property var styleIds: ["astrax", "classic"]
    readonly property var borderNames: ["Astrax theme", "Purple", "Blue", "Pink", "Orange", "White"]
    readonly property var borderIds: ["astrax", "purple", "blue", "pink", "orange", "white"]
    readonly property var inheritStyleNames: ["Same as all windows", "Astrax (macOS)", "Classic (Hyprland)"]
    readonly property var inheritStyleIds: ["", "astrax", "classic"]
    readonly property var inheritBorderNames: ["Same as all windows", "Astrax theme", "Purple", "Blue", "Pink", "Orange", "White"]
    readonly property var inheritBorderIds: ["", "astrax", "purple", "blue", "pink", "orange", "white"]

    // sliders: key, text, range in the unit shown (opacity is shown as %, stored 0..1)
    readonly property var sliders: [
        { key: "border_size", title: "Border size", desc: "Thickness of the window border.", from: 0, to: 12, step: 1, scale: 1, unit: " px", icon: "󰝤" },
        { key: "rounding", title: "Rounded corners", desc: "How round the window corners are.", from: 0, to: 30, step: 1, scale: 1, unit: " px", icon: "󰹞" },
        { key: "active_opacity", title: "Opacity, focused", desc: "Background transparency of the window you are using.", from: 30, to: 100, step: 1, scale: 100, unit: " %", icon: "󰃟" },
        { key: "inactive_opacity", title: "Opacity, other windows", desc: "Background transparency of the windows you are not using.", from: 30, to: 100, step: 1, scale: 100, unit: " %", icon: "󰃞" }
    ]

    // ── data ────────────────────────────────────────────────────────────────────────
    function appOf(cls) {
        for (let i = 0; i < cfg.apps.length; ++i) if (cfg.apps[i].class === cls) return cfg.apps[i];
        return null;
    }
    function isOpaque(cls) {                  // terminals, browsers, players: Hyprland adds no transparency by default
        const l = cfg.opaque || [];
        for (let i = 0; i < l.length; ++i) { try { if (new RegExp(l[i]).test(cls)) return true; } catch (e) {} }
        return false;
    }
    function appValue(cls, key) {            // override if there is one, else the app's default, else the global value
        const a = appOf(cls);
        if (a && a[key] !== undefined) return a[key];
        if ((key === "active_opacity" || key === "inactive_opacity") && isOpaque(cls)) return 1.0;
        return cfg.global[key];
    }
    function inheritNote(cls, key) {
        if (appOverrides(cls, key)) return "Only for this app.";
        if ((key === "active_opacity" || key === "inactive_opacity") && isOpaque(cls)) return "App default: no transparency from Hyprland.";
        return "Same as all windows.";
    }
    function appOverrides(cls, key) {
        const a = appOf(cls);
        return !!(a && a[key] !== undefined);
    }
    function appList() {                      // apps with overrides first, then the open ones
        const out = [];
        for (let i = 0; i < cfg.apps.length; ++i) out.push(cfg.apps[i].class);
        for (let j = 0; j < openClasses.length; ++j) if (out.indexOf(openClasses[j]) < 0) out.push(openClasses[j]);
        if (out.indexOf("kitty") < 0) out.push("kitty");   // its background can be set even when no terminal is open
        return out;
    }
    function appLabel(cls) { return (appOf(cls) ? "● " : "") + cls; }

    // ── applying: changes pile up for a moment, then one process writes them and reloads ─────
    property var pendingGlobal: ({})
    property var pendingApps: ({})            // class -> patch ; "\u0000reset" flag below
    property bool pendingReset: false
    property var pendingRemove: []

    function touch() { flushTimer.restart(); }
    function setGlobal(key, val) {
        const g = JSON.parse(JSON.stringify(cfg)); g.global[key] = val; cfg = g;
        pendingGlobal[key] = val; touch();
    }
    function setApp(cls, key, val) {          // val === null puts it back to "same as all windows"
        const c = JSON.parse(JSON.stringify(cfg));
        let a = null;
        for (let i = 0; i < c.apps.length; ++i) if (c.apps[i].class === cls) a = c.apps[i];
        if (!a) { a = { class: cls }; c.apps.push(a); }
        if (val === null) delete a[key]; else a[key] = val;
        if (Object.keys(a).length === 1) c.apps = c.apps.filter(function(x) { return x.class !== cls; });
        cfg = c;
        const p = pendingApps[cls] || {}; p[key] = val; pendingApps[cls] = p; touch();
    }
    function previewGlobal(key, val) {
        const g = JSON.parse(JSON.stringify(cfg)); g.global[key] = val; cfg = g;
    }
    function previewApp(cls, key, val) {
        const c = JSON.parse(JSON.stringify(cfg));
        let a = null;
        for (let i = 0; i < c.apps.length; ++i) if (c.apps[i].class === cls) a = c.apps[i];
        if (!a) { a = { class: cls }; c.apps.push(a); }
        a[key] = val;
        cfg = c;
    }
    function removeApp(cls) {
        const c = JSON.parse(JSON.stringify(cfg));
        c.apps = c.apps.filter(function(x) { return x.class !== cls; });
        cfg = c;
        delete pendingApps[cls];
        pendingRemove = pendingRemove.concat([cls]); touch();
    }
    function resetAll() {
        const c = JSON.parse(JSON.stringify(cfg)); c.apps = []; cfg = c;
        pendingGlobal = {}; pendingApps = {}; pendingRemove = []; pendingReset = true; touch();
        refresh();
    }
    function flush() {
        const args = [];
        if (pendingReset) args.push("R");
        if (Object.keys(pendingGlobal).length > 0) args.push("G", JSON.stringify(pendingGlobal));
        for (let i = 0; i < pendingRemove.length; ++i) args.push("D", pendingRemove[i]);
        for (const cls in pendingApps) args.push("A", cls, JSON.stringify(pendingApps[cls]));
        pendingGlobal = {}; pendingApps = {}; pendingRemove = []; pendingReset = false;
        if (args.length === 0) return;
        const script = 'c=$1; shift; while [ $# -gt 0 ]; do case $1 in R) "$c" reset >/dev/null; shift;; G) "$c" set "$2"; shift 2;; ' +
                       'A) "$c" set-app "$2" "$3"; shift 3;; D) "$c" rm-app "$2"; shift 2;; *) shift;; esac; done; "$c" apply';
        Quickshell.execDetached(["bash", "-c", script, "_", cmd].concat(args));
        refreshTimer.restart();
    }
    Timer { id: refreshTimer; interval: 2200; onTriggered: winTabRoot.refresh() }
    Timer { id: flushTimer; interval: 700; onTriggered: winTabRoot.flush() }
    Timer { id: confirmTimer; interval: 4000; onTriggered: winTabRoot.confirmReset = false }

    function refresh() {
        if (!getProc.running) getProc.running = true;
        if (!classesProc.running) classesProc.running = true;
    }
    Component.onCompleted: refresh()
    onVisibleChanged: if (visible) refresh()

    Process {
        id: getProc
        command: [winTabRoot.cmd, "get"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    if (flushTimer.running) return;     // do not overwrite a change that is still pending
                    winTabRoot.cfg = JSON.parse(this.text.trim());
                    winTabRoot.loaded = true;
                } catch (e) {}
            }
        }
    }
    Process {
        id: classesProc
        command: [winTabRoot.cmd, "classes"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    winTabRoot.openClasses = JSON.parse(this.text.trim());
                    if (winTabRoot.selApp === "" && winTabRoot.appList().length > 0) winTabRoot.selApp = winTabRoot.appList()[0];
                } catch (e) {}
            }
        }
    }

    // ── UI ──────────────────────────────────────────────────────────────────────────
    Flickable {
        anchors.fill: parent; anchors.margins: rootObj.s(8)
        contentHeight: col.implicitHeight + 12
        clip: true; boundsBehavior: Flickable.StopAtBounds
        ColumnLayout {
            id: col
            width: parent.width
            spacing: rootObj.s(6)

            // ── All windows ─────────────────────────────────────────────────────────────
            SettingsBlob {
                SettingsRow {
                    rootObj: winTabRoot.rootObj
                    settingId: "windows_style"; searchKeywords: "windows style macos classic hyprland title bar traffic lights border"
                    icon: "󰖯"; title: "Window style"; titleBold: true
                    description: "Astrax: title bar with the traffic lights and a coloured border. Classic: plain Hyprland windows, no title bar."
                    wrapText: true
                    Dropdown {
                        Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                        implicitWidth: winTabRoot.rootObj.s(190); implicitHeight: winTabRoot.rootObj.s(32)
                        options: winTabRoot.styleNames
                        currentIndex: Math.max(0, winTabRoot.styleIds.indexOf(winTabRoot.cfg.global.style))
                        accentColor: ThemeBackend.mauve; baseColor: ThemeBackend.surface0; hoverColor: ThemeBackend.surface1
                        dropdownColor: ThemeBackend.surface0; borderColor: Qt.alpha(ThemeBackend.surface2, 0.6)
                        textColor: ThemeBackend.text; activeTextColor: ThemeBackend.crust
                        fontPixelSize: winTabRoot.rootObj.s(11)
                        onValueChanged: function(index, value) {
                            if (winTabRoot.styleIds[index] !== winTabRoot.cfg.global.style) winTabRoot.setGlobal("style", winTabRoot.styleIds[index]);
                        }
                    }
                }
                SettingsRow {
                    rootObj: winTabRoot.rootObj
                    settingId: "windows_border_color"; searchKeywords: "windows border colour color purple blue pink orange white"
                    icon: "󰏘"; title: "Border color"
                    description: "The colour of the focused window's border."
                    Dropdown {
                        Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                        implicitWidth: winTabRoot.rootObj.s(190); implicitHeight: winTabRoot.rootObj.s(32)
                        options: winTabRoot.borderNames
                        currentIndex: Math.max(0, winTabRoot.borderIds.indexOf(winTabRoot.cfg.global.border_color))
                        accentColor: ThemeBackend.mauve; baseColor: ThemeBackend.surface0; hoverColor: ThemeBackend.surface1
                        dropdownColor: ThemeBackend.surface0; borderColor: Qt.alpha(ThemeBackend.surface2, 0.6)
                        textColor: ThemeBackend.text; activeTextColor: ThemeBackend.crust
                        fontPixelSize: winTabRoot.rootObj.s(11)
                        onValueChanged: function(index, value) {
                            if (winTabRoot.borderIds[index] !== winTabRoot.cfg.global.border_color) winTabRoot.setGlobal("border_color", winTabRoot.borderIds[index]);
                        }
                    }
                }
                Repeater {
                    model: winTabRoot.sliders
                    delegate: SettingsRow {
                        required property var modelData
                        rootObj: winTabRoot.rootObj
                        icon: modelData.icon; title: modelData.title
                        description: modelData.desc
                        Draggable {
                            Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                            implicitWidth: winTabRoot.rootObj.s(200); implicitHeight: winTabRoot.rootObj.s(18)
                            from: modelData.from; to: modelData.to; stepSize: modelData.step
                            showValueBubble: true
                            valueFormatter: function(v) { return Math.round(v) + modelData.unit; }
                            property real pv: -1
                            value: Math.round(winTabRoot.cfg.global[modelData.key] * modelData.scale)
                            backgroundColor: ThemeBackend.surface0; accentColor: ThemeBackend.mauve
                            handleColor: ThemeBackend.text; handleBorderColor: ThemeBackend.mantle
                            onMoved: function(val) { pv = val; winTabRoot.previewGlobal(modelData.key, Math.round(val) / modelData.scale); }
                            onDragFinished: { if (pv >= 0) { winTabRoot.setGlobal(modelData.key, Math.round(pv) / modelData.scale); pv = -1; } }
                        }
                    }
                }
                SettingsRow {
                    rootObj: winTabRoot.rootObj
                    visible: winTabRoot.cfg.global.style === "astrax"
                    icon: "󰕮"; title: "Title bar height"
                    description: "Height of the bar with the traffic lights."
                    Draggable {
                        Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                        implicitWidth: winTabRoot.rootObj.s(200); implicitHeight: winTabRoot.rootObj.s(18)
                        from: 18; to: 48; stepSize: 1
                        showValueBubble: true
                        valueFormatter: function(v) { return Math.round(v) + " px"; }
                        property real pv: -1
                        value: winTabRoot.cfg.global.bar_height
                        backgroundColor: ThemeBackend.surface0; accentColor: ThemeBackend.mauve
                        handleColor: ThemeBackend.text; handleBorderColor: ThemeBackend.mantle
                        onMoved: function(val) { pv = val; winTabRoot.previewGlobal("bar_height", Math.round(val)); }
                        onDragFinished: { if (pv >= 0) { winTabRoot.setGlobal("bar_height", Math.round(pv)); pv = -1; } }
                    }
                }
            }

            // ── One app ─────────────────────────────────────────────────────────────────
            SettingsBlob {
                SettingsRow {
                    rootObj: winTabRoot.rootObj
                    settingId: "windows_app"; searchKeywords: "windows per app application override class"
                    icon: "󰀻"; title: "Per app"; titleBold: true
                    description: "Pick an open app and give it its own look. A dot marks apps that already have one."
                    wrapText: true
                    Dropdown {
                        id: appDrop
                        Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                        implicitWidth: winTabRoot.rootObj.s(230); implicitHeight: winTabRoot.rootObj.s(32)
                        options: winTabRoot.appList().map(winTabRoot.appLabel)
                        placeholderText: "Open an app first"
                        currentIndex: Math.max(0, winTabRoot.appList().indexOf(winTabRoot.selApp))
                        accentColor: ThemeBackend.mauve; baseColor: ThemeBackend.surface0; hoverColor: ThemeBackend.surface1
                        dropdownColor: ThemeBackend.surface0; borderColor: Qt.alpha(ThemeBackend.surface2, 0.6)
                        textColor: ThemeBackend.text; activeTextColor: ThemeBackend.crust
                        fontPixelSize: winTabRoot.rootObj.s(11)
                        onValueChanged: function(index, value) {
                            const l = winTabRoot.appList();
                            if (index >= 0 && index < l.length) winTabRoot.selApp = l[index];
                        }
                    }
                }
                SettingsRow {
                    rootObj: winTabRoot.rootObj
                    visible: winTabRoot.selApp !== ""
                    icon: "󰖯"; title: "Style"
                    description: winTabRoot.appOverrides(winTabRoot.selApp, "style") ? "Only for this app." : "Same as all windows."
                    Dropdown {
                        Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                        implicitWidth: winTabRoot.rootObj.s(190); implicitHeight: winTabRoot.rootObj.s(32)
                        options: winTabRoot.inheritStyleNames
                        currentIndex: {
                            const a = winTabRoot.appOf(winTabRoot.selApp);
                            return Math.max(0, winTabRoot.inheritStyleIds.indexOf(a && a.style ? a.style : ""));
                        }
                        accentColor: ThemeBackend.mauve; baseColor: ThemeBackend.surface0; hoverColor: ThemeBackend.surface1
                        dropdownColor: ThemeBackend.surface0; borderColor: Qt.alpha(ThemeBackend.surface2, 0.6)
                        textColor: ThemeBackend.text; activeTextColor: ThemeBackend.crust
                        fontPixelSize: winTabRoot.rootObj.s(11)
                        onValueChanged: function(index, value) {
                            const id = winTabRoot.inheritStyleIds[index];
                            const a = winTabRoot.appOf(winTabRoot.selApp);
                            if ((a && a.style ? a.style : "") !== id) winTabRoot.setApp(winTabRoot.selApp, "style", id === "" ? null : id);
                        }
                    }
                }
                SettingsRow {
                    rootObj: winTabRoot.rootObj
                    visible: winTabRoot.selApp !== ""
                    icon: "󰏘"; title: "Border color"
                    description: winTabRoot.appOverrides(winTabRoot.selApp, "border_color") ? "Only for this app." : "Same as all windows."
                    Dropdown {
                        Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                        implicitWidth: winTabRoot.rootObj.s(190); implicitHeight: winTabRoot.rootObj.s(32)
                        options: winTabRoot.inheritBorderNames
                        currentIndex: {
                            const a = winTabRoot.appOf(winTabRoot.selApp);
                            return Math.max(0, winTabRoot.inheritBorderIds.indexOf(a && a.border_color ? a.border_color : ""));
                        }
                        accentColor: ThemeBackend.mauve; baseColor: ThemeBackend.surface0; hoverColor: ThemeBackend.surface1
                        dropdownColor: ThemeBackend.surface0; borderColor: Qt.alpha(ThemeBackend.surface2, 0.6)
                        textColor: ThemeBackend.text; activeTextColor: ThemeBackend.crust
                        fontPixelSize: winTabRoot.rootObj.s(11)
                        onValueChanged: function(index, value) {
                            const id = winTabRoot.inheritBorderIds[index];
                            const a = winTabRoot.appOf(winTabRoot.selApp);
                            if ((a && a.border_color ? a.border_color : "") !== id) winTabRoot.setApp(winTabRoot.selApp, "border_color", id === "" ? null : id);
                        }
                    }
                }
                SettingsRow {
                    rootObj: winTabRoot.rootObj
                    visible: winTabRoot.kittySelected
                    settingId: "windows_kitty_bg"; searchKeywords: "kitty terminal background fondo black gray purple transparent"
                    icon: "󰋩"; title: "Terminal background"
                    description: "kitty draws its own background. Transparent shows the wallpaper through it."
                    wrapText: true
                    Dropdown {
                        Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                        implicitWidth: winTabRoot.rootObj.s(190); implicitHeight: winTabRoot.rootObj.s(32)
                        options: winTabRoot.kittyNames
                        currentIndex: Math.max(0, winTabRoot.kittyIds.indexOf(winTabRoot.kittyPreset()))
                        accentColor: ThemeBackend.mauve; baseColor: ThemeBackend.surface0; hoverColor: ThemeBackend.surface1
                        dropdownColor: ThemeBackend.surface0; borderColor: Qt.alpha(ThemeBackend.surface2, 0.6)
                        textColor: ThemeBackend.text; activeTextColor: ThemeBackend.crust
                        fontPixelSize: winTabRoot.rootObj.s(11)
                        onValueChanged: function(index, value) {
                            const id = winTabRoot.kittyIds[index];
                            if (id !== winTabRoot.kittyPreset()) winTabRoot.setKitty("preset", id);
                        }
                    }
                }
                SettingsRow {
                    rootObj: winTabRoot.rootObj
                    visible: winTabRoot.kittySelected && winTabRoot.kittyPreset() !== "transparent"
                    icon: "󰃟"; title: "Terminal opacity"
                    description: "How solid the terminal background is."
                    Draggable {
                        Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                        implicitWidth: winTabRoot.rootObj.s(200); implicitHeight: winTabRoot.rootObj.s(18)
                        from: 0; to: 100; stepSize: 1
                        showValueBubble: true
                        valueFormatter: function(v) { return Math.round(v) + " %"; }
                        property real pv: -1
                        value: Math.round(winTabRoot.kittyOpacity() * 100)
                        backgroundColor: ThemeBackend.surface0; accentColor: ThemeBackend.mauve
                        handleColor: ThemeBackend.text; handleBorderColor: ThemeBackend.mantle
                        onMoved: function(val) { pv = val; winTabRoot.previewKitty("opacity", Math.round(val) / 100); }
                        onDragFinished: { if (pv >= 0) { winTabRoot.setKitty("opacity", Math.round(pv) / 100); pv = -1; } }
                    }
                }
                Repeater {
                    model: winTabRoot.sliders
                    delegate: SettingsRow {
                        required property var modelData
                        rootObj: winTabRoot.rootObj
                        visible: winTabRoot.selApp !== ""
                        icon: modelData.icon; title: modelData.title
                        description: winTabRoot.inheritNote(winTabRoot.selApp, modelData.key)
                        ClickButton {
                            visible: winTabRoot.appOverrides(winTabRoot.selApp, modelData.key)
                            Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                            implicitHeight: rootObj.s(28)
                            horizontalPadding: rootObj.s(10)
                            buttonText: "Same"; buttonIcon: "󰑐"
                            iconFontSize: rootObj.s(12); textFontSize: rootObj.s(10)
                            accentColor: ThemeBackend.surface0; textColor: ThemeBackend.text
                            cornerRadius: ThemeBackend.borderRadius
                            onClicked: winTabRoot.setApp(winTabRoot.selApp, modelData.key, null)
                        }
                        Draggable {
                            Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                            implicitWidth: winTabRoot.rootObj.s(170); implicitHeight: winTabRoot.rootObj.s(18)
                            from: modelData.from; to: modelData.to; stepSize: modelData.step
                            showValueBubble: true
                            valueFormatter: function(v) { return Math.round(v) + modelData.unit; }
                            property real pv: -1
                            value: Math.round(winTabRoot.appValue(winTabRoot.selApp, modelData.key) * modelData.scale)
                            backgroundColor: ThemeBackend.surface0; accentColor: ThemeBackend.mauve
                            handleColor: ThemeBackend.text; handleBorderColor: ThemeBackend.mantle
                            onMoved: function(val) { pv = val; winTabRoot.previewApp(winTabRoot.selApp, modelData.key, Math.round(val) / modelData.scale); }
                            onDragFinished: { if (pv >= 0) { winTabRoot.setApp(winTabRoot.selApp, modelData.key, Math.round(pv) / modelData.scale); pv = -1; } }
                        }
                    }
                }
                SettingsRow {
                    rootObj: winTabRoot.rootObj
                    visible: winTabRoot.selApp !== "" && winTabRoot.appOf(winTabRoot.selApp) !== null
                    icon: "󰆴"; title: "Forget this app's look"
                    description: "Removes every override for " + winTabRoot.selApp + "."
                    wrapText: true
                    ClickButton {
                        Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                        implicitHeight: rootObj.s(32)
                        horizontalPadding: rootObj.s(12)
                        buttonText: "Forget"; buttonIcon: "󰆴"
                        iconFontSize: rootObj.s(13); textFontSize: rootObj.s(11)
                        accentColor: ThemeBackend.surface0; textColor: ThemeBackend.text
                        cornerRadius: ThemeBackend.borderRadius
                        onClicked: winTabRoot.removeApp(winTabRoot.selApp)
                    }
                }
            }

            // ── Back to the start ───────────────────────────────────────────────────────
            SettingsBlob {
                SettingsRow {
                    rootObj: winTabRoot.rootObj
                    icon: "󰑐"; title: "Back to the Astrax look"
                    description: "Clears every choice on this page, for all windows and for each app."
                    wrapText: true
                    ClickButton {
                        Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                        implicitHeight: rootObj.s(32)
                        horizontalPadding: rootObj.s(12)
                        buttonText: winTabRoot.confirmReset ? "Click again to reset" : "Reset"
                        buttonIcon: "󰑐"
                        iconFontSize: rootObj.s(13); textFontSize: rootObj.s(11)
                        accentColor: winTabRoot.confirmReset ? ThemeBackend.red : ThemeBackend.surface0
                        textColor: winTabRoot.confirmReset ? ThemeBackend.crust : ThemeBackend.text
                        cornerRadius: ThemeBackend.borderRadius
                        onClicked: {
                            if (!winTabRoot.confirmReset) { winTabRoot.confirmReset = true; confirmTimer.restart(); return; }
                            winTabRoot.confirmReset = false;
                            winTabRoot.resetAll();
                        }
                    }
                }
            }
        }
    }
}
