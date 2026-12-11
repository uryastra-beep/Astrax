//@ pragma AppId com.astrax.wallpapers
import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import Quickshell
import Quickshell.Io

// Astrax Wallpapers: a gallery of wallpapers from human-curated sources (Wallhaven, Bing, NASA, Wikimedia Commons).
// Feeds and downloads come from scripts/astrax-wallpapers.py. "Save" puts the file in the wallpaper folder that
// SUPER+W already reads. ASTRAX_STORE_THEME=ishell|astrax picks the skin, like the app store.
//
//   qs -p ~/.config/quickshell/astrax-wallpapers/shell.qml --no-duplicate
ShellRoot {
    id: gal

    readonly property string py: Quickshell.env("ASTRAX_WALLPAPERS_PY") || (Quickshell.env("HOME") + "/scripts/astrax-wallpapers.py")

    // sidebar entries: tag -> { source, q, label }
    readonly property var sources: [
        { tag: "all", source: "all", q: "", label: "Descubrir", icon: "explore" },
        { tag: "wallhaven", source: "wallhaven", q: "", label: "Wallhaven", icon: "photo_library" },
        { tag: "bing", source: "bing", q: "", label: "Bing del día", icon: "wb_twilight" },
        { tag: "nasa", source: "nasa", q: "", label: "NASA", icon: "rocket_launch" },
        { tag: "commons", source: "commons", q: "", label: "Wikimedia Commons", icon: "public" }
    ]
    readonly property var themes: [
        { tag: "t-nature", q: "nature", label: "Naturaleza", icon: "forest" },
        { tag: "t-space", q: "space", label: "Espacio", icon: "dark_mode" },
        { tag: "t-city", q: "city", label: "Ciudad", icon: "location_city" },
        { tag: "t-minimal", q: "minimal", label: "Minimal", icon: "crop_square" },
        { tag: "t-mountain", q: "mountain", label: "Montañas", icon: "landscape" },
        { tag: "t-sea", q: "ocean", label: "Mar", icon: "waves" }
    ]

    property string tag: "all"
    property string source: "all"
    property string query: ""
    property string title: "Descubrir"
    property var items: []
    property int page: 1
    property bool loading: false
    property bool more: true
    property string toast: ""
    property bool toastOk: true
    property var saving: ({})            // key -> progress
    property var detail: null
    property bool detailOpen: false
    // advanced filters (see astrax-wallpapers.py): color, minimum size, ratio, sort, favorites, categories, format
    property var filters: ({ colors: "", min: "", ratio: "", sort: "", minfav: 0, cats: ["100"], ext: "" })
    property bool filtersOpen: false
    readonly property int activeFilters: (filters.colors ? 1 : 0) + (filters.min ? 1 : 0) + (filters.ratio ? 1 : 0) + (filters.sort ? 1 : 0)
        + (filters.minfav > 0 ? 1 : 0) + (filters.ext ? 1 : 0) + (catBits() !== "100" ? 1 : 0)
    function catBits() {
        const c = filters.cats; return (c.indexOf("100") >= 0 ? "1" : "0") + (c.indexOf("010") >= 0 ? "1" : "0") + (c.indexOf("001") >= 0 ? "1" : "0");
    }
    function filterArgs() {
        const a = [], f = filters;
        if (f.colors) a.push("--colors", f.colors);
        if (f.min) a.push("--min", f.min);
        if (f.ratio) a.push("--ratio", f.ratio);
        if (f.sort) a.push("--sort", f.sort);
        if (f.minfav > 0) a.push("--minfav", String(f.minfav));
        const b = catBits(); if (b !== "100" && b !== "000") a.push("--cats", b);
        if (f.ext) a.push("--ext", f.ext);
        return a;
    }
    function setFilter(k, v) {
        const n = Object.assign({}, filters); n[k] = v; filters = n;
        refilter.restart();
    }
    function resetFilters() { filters = { colors: "", min: "", ratio: "", sort: "", minfav: 0, cats: ["100"], ext: "" }; refilter.restart(); }
    Timer { id: refilter; interval: 450; onTriggered: { gal.items = []; gal.more = true; fade.restart(); gal.load(1); } }
    property int cols: Math.max(2, Math.floor((gallery.width - Theme.pageX * 2 + 16) / 272))

    component Job: Process {
        id: j
        signal done(var data)
        stdout: StdioCollector {
            onStreamFinished: { let d = null; try { d = JSON.parse(text); } catch (e) {} j.done(d); }
        }
        function run(args) { running = false; command = ["python3", "-I", gal.py].concat(args); running = true; }
    }
    Job {
        id: feedJob
        property int forPage: 1
        onDone: d => {
            gal.loading = false;
            const list = d || [];
            gal.more = list.length >= 8;
            gal.items = forPage <= 1 ? list : gal.items.concat(list.filter(n => !gal.items.some(o => o.key === n.key)));
        }
    }
    Job { id: detailJob; onDone: d => { if (d && gal.detail && d.key === gal.detail.key) gal.detail = Object.assign({}, gal.detail, d); } }

    function load(p) {
        page = p;
        loading = true;
        feedJob.forPage = p;
        feedJob.run(["feed", "--source", source, "--q", query, "--page", String(p)].concat(filterArgs()));
    }
    function go(tagName, src, q, label) {
        if (detailOpen) detailOpen = false;
        tag = tagName; source = src; query = q; title = label;
        items = []; more = true;
        fade.restart();
        load(1);
    }
    function say(t, ok) { toast = t; toastOk = ok; toastTimer.restart(); }
    Timer { id: toastTimer; interval: 3600; onTriggered: gal.toast = "" }

    function setSaved(key) {
        items = items.map(i => i.key === key ? Object.assign({}, i, { saved: true }) : i);
        if (detail && detail.key === key) detail = Object.assign({}, detail, { saved: true });
    }
    function save(w) {
        if (saving[w.key] !== undefined || w.saved) return;
        const m = Object.assign({}, saving); m[w.key] = -1; saving = m;
        const p = saveProc.createObject(gal, { wallKey: w.key });
        p.command = ["python3", "-I", py, "save", w.key, JSON.stringify({ full: w.full, title: w.title, author: w.author, license: w.license, page: w.page, source: w.source })];
        p.running = true;
    }
    Component {
        id: saveProc
        Process {
            id: sp
            property string wallKey: ""
            stdout: SplitParser {
                onRead: line => {
                    let m; try { m = JSON.parse(line); } catch (e) { return; }
                    if (m.type === "progress") { const s = Object.assign({}, gal.saving); s[sp.wallKey] = m.value; gal.saving = s; }
                    else if (m.type === "done") {
                        const s = Object.assign({}, gal.saving); delete s[sp.wallKey]; gal.saving = s;
                        if (m.ok) { gal.setSaved(sp.wallKey); gal.say("Guardado en Wallpapers", true); }
                        else gal.say("No se pudo guardar" + (m.error ? ": " + m.error : ""), false);
                    }
                }
            }
            onExited: sp.destroy(2000)
        }
    }
    function open(w, tile) {
        const r = tile.mapToItem(detailLayer, 0, 0);
        dFrom = Qt.rect(r.x, r.y, tile.width, tile.height);
        detail = w; detailOpen = true; detailAnim.restart();
        if (w.source === "wh") detailJob.run(["detail", w.key]);
    }
    property rect dFrom: Qt.rect(0, 0, 100, 60)

    // masonry: every picture goes to the shortest column
    function layout() {
        const c = Math.max(2, cols);
        const hs = new Array(c).fill(0), out = [];
        for (let i = 0; i < c; i++) out.push([]);
        for (const it of items) {
            let k = 0;
            for (let i = 1; i < c; i++) if (hs[i] < hs[k]) k = i;
            out[k].push(it);
            hs[k] += (it.w > 0 && it.h > 0 ? it.h / it.w : 0.5625) + 0.04;
        }
        return out;
    }
    property var columns: layout()
    onItemsChanged: columns = layout()
    onColsChanged: columns = layout()

    Process {
        id: rule
        command: ["hyprctl", "eval", "hl.window_rule({ match = { class = \"^(com.astrax.wallpapers)$\" }, float = true, center = true, size = { 1180, 760 } })"]
    }
    Component.onCompleted: {
        if (Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") && !Quickshell.env("ASTRAX_STORE_SHOT")) rule.running = true;
        load(1);
    }

    FloatingWindow {
        id: win
        title: "Astrax Wallpapers"
        visible: true
        implicitWidth: 1180; implicitHeight: 760
        color: Theme.mac ? "#1e1e1e" : "transparent"

        Item {
            id: root
            anchors.fill: parent
            focus: true
            Keys.onEscapePressed: { if (gal.detailOpen) gal.detailOpen = false; }
            Rectangle { anchors.fill: parent; color: Theme.window }

            // harness: ASTRAX_STORE_SHOT=<png> [ASTRAX_STORE_PAGE=detail|tag:<tag>]
            Timer {
                interval: parseInt(Quickshell.env("ASTRAX_STORE_DELAY") || "5000"); running: !!Quickshell.env("ASTRAX_STORE_SHOT")
                onTriggered: {
                    const p = Quickshell.env("ASTRAX_STORE_PAGE") || "";
                    if (p === "detail" && gal.items.length) gal.open(gal.items[0], gallery);
                    else if (p === "filters") { gal.filtersOpen = true; gal.setFilter("colors", "0066cc"); gal.setFilter("min", "3840x2160"); }
                    shotGrab.start();
                }
            }
            Timer { id: shotGrab; interval: parseInt(Quickshell.env("ASTRAX_STORE_DELAY2") || "3000"); onTriggered: root.grabToImage(r => { r.saveToFile(Quickshell.env("ASTRAX_STORE_SHOT")); Qt.quit(); }) }

            // ---------------- sidebar
            Rectangle {
                id: side
                width: 236; anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                color: Theme.sidebar
                Rectangle { anchors { right: parent.right; top: parent.top; bottom: parent.bottom } width: 1; color: Theme.line }

                Text { x: 20; y: 20; text: "Wallpapers"; color: Theme.text; font.family: Theme.fontDisplay; font.pixelSize: Theme.t3 + 4; font.weight: Theme.titleWeight; font.letterSpacing: -0.2 }

                Rectangle {
                    id: search
                    anchors { left: parent.left; right: parent.right; top: parent.top; margins: 16; topMargin: 64 }
                    height: 40; radius: Theme.controlRadius + 2
                    color: Theme.surface
                    border.width: field.activeFocus ? 2 : 1
                    border.color: field.activeFocus ? Theme.accent : Theme.line
                    Behavior on border.color { ColorAnimation { duration: 140 } }
                    Icon { x: 12; anchors.verticalCenter: parent.verticalCenter; name: "search"; color: Theme.textDim; font.pixelSize: 18 }
                    TextInput {
                        id: field
                        anchors { left: parent.left; leftMargin: 40; right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                        color: Theme.text; selectionColor: Theme.accent
                        font.family: Theme.font; font.pixelSize: Theme.t2; clip: true
                        Accessible.name: "Buscar wallpapers"
                        onAccepted: { const t = text.trim(); if (t) gal.go("search", "wallhaven", t, "Resultados para «" + t + "»"); }
                        Text { visible: !field.text && !field.activeFocus; anchors.verticalCenter: parent.verticalCenter; text: "Buscar en Wallhaven"; color: Theme.textDim; font: field.font }
                    }
                }
                Rectangle {
                    id: pill
                    x: 12; width: 212; height: 36; radius: Theme.controlRadius
                    color: Theme.surfaceHi; border.width: 1; border.color: Theme.line
                    visible: y >= 0
                    y: {
                        const si = gal.sources.findIndex(s => s.tag === gal.tag);
                        if (si >= 0) return nav.y + si * 38;
                        const ti = gal.themes.findIndex(t => t.tag === gal.tag);
                        if (ti >= 0) return nav.y + gal.sources.length * 38 + 36 + 2 + ti * 38;
                        return -100;
                    }
                    Behavior on y { NumberAnimation { duration: 280; easing.type: Easing.OutExpo } }
                }
                Column {
                    id: nav
                    x: 12; width: 212
                    anchors.top: search.bottom; anchors.topMargin: 12
                    spacing: 2
                    Repeater {
                        model: gal.sources
                        delegate: SideItem {
                            required property var modelData
                            width: nav.width; icon: modelData.icon; label: modelData.label; active: gal.tag === modelData.tag
                            onClicked: { field.text = ""; gal.go(modelData.tag, modelData.source, modelData.q, modelData.label); }
                        }
                    }
                    Item { width: nav.width; height: 36
                        Text { x: 10; anchors.bottom: parent.bottom; anchors.bottomMargin: 4; text: "Temas"; color: Theme.textDim; font.family: Theme.font; font.pixelSize: Theme.t1 } }
                    Repeater {
                        model: gal.themes
                        delegate: SideItem {
                            required property var modelData
                            width: nav.width; icon: modelData.icon; label: modelData.label; active: gal.tag === modelData.tag
                            onClicked: { field.text = ""; gal.go(modelData.tag, "wallhaven", modelData.q, modelData.label); }
                        }
                    }
                }
                Column {
                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 20 }
                    spacing: 2
                    Text { text: "Sin IA, en lo posible"; color: Theme.text; font.family: Theme.font; font.pixelSize: Theme.t2 }
                    Text { width: parent.width; wrapMode: Text.WordWrap; text: "Solo fuentes con curación humana, filtro de palabras y, en Wallhaven, solo lo subido antes de septiembre de 2022. Reduce mucho la IA, no la garantiza en cero."; color: Theme.textDim; font.family: Theme.font; font.pixelSize: Theme.t1; lineHeight: 1.3 }
                }
            }

            // ---------------- gallery
            Item {
                id: gallery
                anchors { left: side.right; right: parent.right; top: parent.top; bottom: parent.bottom }
                SequentialAnimation {
                    id: fade
                    NumberAnimation { target: flick; property: "opacity"; to: 0; duration: 90 }
                    PauseAnimation { duration: 10 }
                    NumberAnimation { target: flick; property: "opacity"; to: 1; duration: 240; easing.type: Easing.OutCubic }
                }
                Flickable {
                    id: flick
                    anchors.fill: parent
                    contentWidth: width; contentHeight: gcol.height + 96
                    clip: true; boundsBehavior: Flickable.StopAtBounds
                    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                    onContentYChanged: if (contentY + height > contentHeight - 700 && !gal.loading && gal.more && gal.items.length > 0) gal.load(gal.page + 1)
                    Column {
                        id: gcol
                        x: Theme.pageX; y: 40; width: flick.width - Theme.pageX * 2; spacing: 32
                        Item {
                            width: parent.width; height: ttl.height
                            Rectangle {
                                id: fbtn
                                anchors { right: parent.right; verticalCenter: ttl.verticalCenter }
                                height: 40; width: fl.implicitWidth + 64; radius: 20
                                color: gal.filtersOpen || gal.activeFilters > 0 ? Theme.surfaceHi : Theme.surface
                                border.width: 1; border.color: gal.activeFilters > 0 ? Theme.accent : Theme.line
                                Behavior on color { ColorAnimation { duration: 160 } }
                                Accessible.role: Accessible.Button; Accessible.name: "Filtros"
                                Icon { x: 14; anchors.verticalCenter: parent.verticalCenter; name: "tune"; font.pixelSize: 20 }
                                Text { id: fl; x: 44; anchors.verticalCenter: parent.verticalCenter; text: "Filtros"; color: Theme.text; font.family: Theme.font; font.pixelSize: Theme.t2; font.weight: Font.Medium }
                                Rectangle {
                                    visible: gal.activeFilters > 0
                                    anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                                    width: 20; height: 20; radius: 10; color: Theme.accentFill
                                    Text { anchors.centerIn: parent; text: gal.activeFilters; color: Theme.accentText; font.family: Theme.font; font.pixelSize: Theme.t1; font.features: ({ "tnum": 1 }) }
                                }
                                scale: fma.pressed ? 0.97 : 1
                                Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
                                MouseArea { id: fma; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: gal.filtersOpen = !gal.filtersOpen }
                            }
                            Text { id: ttl; width: parent.width - fbtn.width - 16; elide: Text.ElideRight; text: gal.title; color: Theme.text; font.family: Theme.fontDisplay; font.pixelSize: Theme.t5; font.weight: Theme.titleWeight; font.letterSpacing: Theme.titleTrack }
                        }
                        Row {
                            id: grid
                            spacing: 16
                            Repeater {
                                model: gal.columns
                                delegate: Column {
                                    required property var modelData
                                    required property int index
                                    width: (gcol.width - 16 * (gal.cols - 1)) / gal.cols
                                    spacing: 16
                                    Repeater {
                                        model: modelData
                                        delegate: Shot {
                                            required property var modelData
                                            required property int index
                                            width: parent.width
                                            wp: modelData
                                            saving: gal.saving[modelData.key] === undefined ? -2 : gal.saving[modelData.key]
                                            enterDelay: gal.page <= 1 && index < 3 ? index * 60 : -1
                                            onOpened: t => gal.open(modelData, t)
                                            onSave: gal.save(modelData)
                                        }
                                    }
                                }
                            }
                        }
                        // skeleton while the first answer comes
                        Row {
                            visible: gal.loading && gal.items.length === 0
                            spacing: 16
                            Repeater {
                                model: gal.cols
                                delegate: Column {
                                    required property int index
                                    width: (gcol.width - 16 * (gal.cols - 1)) / gal.cols; spacing: 16
                                    Skeleton { width: parent.width; height: width * (index % 2 ? 0.75 : 0.56); radius: 20 }
                                    Skeleton { width: parent.width; height: width * (index % 2 ? 0.56 : 0.9); radius: 20 }
                                }
                            }
                        }
                        Skeleton { visible: gal.loading && gal.items.length > 0; width: parent.width; height: 120; radius: 20 }
                        Text {
                            visible: !gal.loading && gal.items.length === 0
                            width: parent.width; horizontalAlignment: Text.AlignHCenter; topPadding: 80
                            text: gal.source === "nasa" ? "La NASA no responde ahora mismo. Prueba en unos minutos." : "No hay resultados."
                            color: Theme.textDim; font.family: Theme.font; font.pixelSize: Theme.t3
                        }
                    }
                }

                // ---------------- filters drawer
                Item {
                    id: drawer
                    width: 344; height: parent.height
                    x: gal.filtersOpen ? parent.width - width : parent.width
                    visible: x < parent.width
                    Behavior on x { NumberAnimation { duration: 380; easing.type: Easing.OutExpo } }
                    Rectangle { anchors.fill: parent; color: Theme.mac ? "#262628" : "#12121a"
                        Rectangle { anchors { left: parent.left; top: parent.top; bottom: parent.bottom } width: 1; color: Theme.line } }
                    MouseArea { anchors.fill: parent }
                    Text { x: 24; y: 22; text: "Filtros"; color: Theme.text; font.family: Theme.fontDisplay; font.pixelSize: Theme.t4; font.weight: Theme.titleWeight }
                    Row {
                        anchors { right: parent.right; rightMargin: 20; top: parent.top; topMargin: 22 }
                        spacing: 4
                        Rectangle {
                            visible: gal.activeFilters > 0
                            width: rt.implicitWidth + 20; height: 32; radius: 16; color: "transparent"
                            Accessible.role: Accessible.Button; Accessible.name: "Restablecer filtros"
                            Text { id: rt; anchors.centerIn: parent; text: "Restablecer"; color: Theme.accent; font.family: Theme.font; font.pixelSize: Theme.t2 }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: gal.resetFilters() }
                        }
                        Item {
                            width: 32; height: 32
                            Accessible.role: Accessible.Button; Accessible.name: "Cerrar filtros"
                            Icon { anchors.centerIn: parent; name: "close"; color: Theme.textDim; font.pixelSize: 18 }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: gal.filtersOpen = false }
                        }
                    }
                    Flickable {
                        anchors { fill: parent; topMargin: 72 }
                        contentWidth: width; contentHeight: fcol.height + 40
                        clip: true; boundsBehavior: Flickable.StopAtBounds
                        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                        Column {
                            id: fcol
                            x: 24; width: parent.width - 48; spacing: 28
                            component Label: Text { color: Theme.textDim; font.family: Theme.font; font.pixelSize: Theme.t2 }
                            Column {
                                width: parent.width; spacing: 10
                                Label { text: "Color" }
                                Flow {
                                    width: parent.width; spacing: 8
                                    Repeater {
                                        model: ["660000","990000","cc0000","cc3333","ea4c88","993399","663399","333399","0066cc","0099cc","66cccc","77cc33","669900","336600","666600","999900","cccc33","ffff00","ffcc33","ff9900","ff6600","cc6633","996633","663300","000000","999999","cccccc","ffffff","424153"]
                                        delegate: Rectangle {
                                            required property string modelData
                                            width: 28; height: 28; radius: 14; color: "#" + modelData
                                            border.width: gal.filters.colors === modelData ? 3 : 1
                                            border.color: gal.filters.colors === modelData ? Theme.text : Qt.rgba(1, 1, 1, 0.20)
                                            scale: cma.containsMouse ? 1.08 : 1
                                            Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                                            Accessible.role: Accessible.RadioButton; Accessible.name: "Color " + modelData
                                            MouseArea { id: cma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                onClicked: gal.setFilter("colors", gal.filters.colors === modelData ? "" : modelData) }
                                        }
                                    }
                                }
                                Label { visible: gal.filters.colors !== ""; font.pixelSize: Theme.t1; width: parent.width; wrapMode: Text.WordWrap; text: "El color solo existe en Wallhaven: se ocultan las otras fuentes." }
                            }
                            Column {
                                width: parent.width; spacing: 10
                                Label { text: "Tamaño mínimo" }
                                Chips { width: parent.width; current: gal.filters.min; onPicked: v => gal.setFilter("min", v)
                                    options: [{ label: "Full HD", value: "" }, { label: "2K", value: "2560x1440" }, { label: "4K", value: "3840x2160" }, { label: "5K", value: "5120x2880" }, { label: "8K", value: "7680x4320" }] }
                            }
                            Column {
                                width: parent.width; spacing: 10
                                Label { text: "Proporción" }
                                Chips { width: parent.width; current: gal.filters.ratio; onPicked: v => gal.setFilter("ratio", v)
                                    options: [{ label: "Cualquiera", value: "" }, { label: "16:9", value: "16x9" }, { label: "16:10", value: "16x10" }, { label: "21:9", value: "21x9" }, { label: "32:9", value: "32x9" }, { label: "4:3", value: "4x3" }, { label: "Vertical", value: "9x16" }] }
                            }
                            Column {
                                width: parent.width; spacing: 10
                                Label { text: "Calidad" }
                                Chips { width: parent.width; current: gal.filters.minfav; onPicked: v => gal.setFilter("minfav", v)
                                    options: [{ label: "Todas", value: 0 }, { label: "50+ favoritos", value: 50 }, { label: "200+", value: 200 }, { label: "500+", value: 500 }] }
                                Label { font.pixelSize: Theme.t1; width: parent.width; wrapMode: Text.WordWrap; visible: gal.filters.minfav > 0; text: "Cuenta los favoritos de Wallhaven: otras fuentes se ocultan." }
                            }
                            Column {
                                width: parent.width; spacing: 10
                                Label { text: "Orden (Wallhaven)" }
                                Chips { width: parent.width; current: gal.filters.sort; onPicked: v => gal.setFilter("sort", v)
                                    options: [{ label: "Más valorados", value: "" }, { label: "Más vistos", value: "views" }, { label: "Top del año", value: "toplist" }, { label: "Aleatorio", value: "random" }, { label: "Más recientes", value: "date_added" }] }
                            }
                            Column {
                                width: parent.width; spacing: 10
                                Label { text: "Formato" }
                                Chips { width: parent.width; current: gal.filters.ext; onPicked: v => gal.setFilter("ext", v)
                                    options: [{ label: "Todos", value: "" }, { label: "JPG", value: "jpg" }, { label: "PNG (sin pérdida)", value: "png" }] }
                            }
                            Column {
                                width: parent.width; spacing: 10
                                Label { text: "Contenido de Wallhaven" }
                                Chips {
                                    width: parent.width; multi: true; current: gal.filters.cats
                                    onPicked: v => {
                                        const c = gal.filters.cats.slice(); const i = c.indexOf(v);
                                        if (i >= 0) { if (c.length > 1) c.splice(i, 1); } else c.push(v);
                                        gal.setFilter("cats", c);
                                    }
                                    options: [{ label: "General", value: "100" }, { label: "Anime", value: "010" }, { label: "Personas", value: "001" }]
                                }
                                Label { font.pixelSize: Theme.t1; width: parent.width; wrapMode: Text.WordWrap; text: "Siempre solo contenido apto para todo público." }
                            }
                        }
                    }
                }
            }

            // ---------------- detail
            Item {
                id: detailLayer
                anchors { left: side.right; right: parent.right; top: parent.top; bottom: parent.bottom }
                visible: opacity > 0
                opacity: gal.detailOpen ? 1 : 0
                property real p: 0
                Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                NumberAnimation { id: detailAnim; target: detailLayer; property: "p"; from: 0; to: 1; duration: 420; easing.type: Easing.OutExpo }
                Rectangle { anchors.fill: parent; color: Theme.mac ? "#1e1e1e" : "#0b0b0f" }
                MouseArea { anchors.fill: parent }

                Item {
                    id: back
                    x: 24; y: 22; width: 40; height: 40; z: 5
                    Rectangle { anchors.fill: parent; radius: 20; color: Qt.rgba(0.05, 0.05, 0.07, 0.72); border.width: 1; border.color: Theme.line }
                    Icon { anchors.centerIn: parent; name: "arrow_back"; font.pixelSize: 20 }
                    Accessible.role: Accessible.Button; Accessible.name: "Volver"
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: gal.detailOpen = false }
                }
                // the picture grows from its tile: shared element
                Item {
                    id: hero
                    readonly property real q: detailLayer.p
                    readonly property real tx: 40
                    readonly property real ty: 84
                    readonly property real tw: detailLayer.width - 80
                    readonly property real th: detailLayer.height - 84 - 168
                    x: gal.dFrom.x + (tx - gal.dFrom.x) * q
                    y: gal.dFrom.y + (ty - gal.dFrom.y) * q
                    width: gal.dFrom.width + (tw - gal.dFrom.width) * q
                    height: gal.dFrom.height + (th - gal.dFrom.height) * q
                    Item { id: hmask; anchors.fill: parent; visible: false; layer.enabled: true
                        Rectangle { anchors.fill: parent; radius: 20 + 8 * hero.q; color: "#fff" } }
                    Item {
                        anchors.fill: parent
                        layer.enabled: true
                        layer.effect: MultiEffect { maskEnabled: true; maskSource: hmask; maskThresholdMin: 0.5; maskSpreadAtMin: 1.0 }
                        Rectangle { anchors.fill: parent; color: Theme.surface }
                        Image { anchors.fill: parent; source: gal.detail ? gal.detail.thumb : ""; fillMode: Image.PreserveAspectCrop; sourceSize.width: 520 }
                        Image {
                            id: prev
                            anchors.fill: parent; source: gal.detail ? gal.detail.preview : ""; asynchronous: true
                            fillMode: Image.PreserveAspectCrop; sourceSize.width: 1600
                            opacity: status === Image.Ready ? 1 : 0
                            Behavior on opacity { NumberAnimation { duration: Theme.slow } }
                        }
                    }
                    Rectangle { anchors.fill: parent; radius: 20 + 8 * hero.q; color: "transparent"; border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.12) }
                }
                // info bar
                Item {
                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 40 }
                    height: 128
                    opacity: detailLayer.p
                    Column {
                        anchors { left: parent.left; right: dbtn.left; rightMargin: 24; verticalCenter: parent.verticalCenter }
                        spacing: 6
                        Text { width: parent.width; elide: Text.ElideRight; text: gal.detail ? gal.detail.title : ""; color: Theme.text; font.family: Theme.fontDisplay; font.pixelSize: Theme.t4; font.weight: Theme.titleWeight }
                        Text { width: parent.width; elide: Text.ElideRight; color: Theme.textDim; font.family: Theme.font; font.pixelSize: Theme.t2
                            text: gal.detail ? (gal.detail.author + (gal.detail.w > 0 ? "  ·  " + gal.detail.w + "×" + gal.detail.h : "") + "  ·  " + gal.detail.license) : "" }
                        Row {
                            spacing: 6
                            Repeater {
                                model: gal.detail && gal.detail.tags ? gal.detail.tags.slice(0, 6) : []
                                delegate: Rectangle { required property string modelData; height: 24; width: tg.implicitWidth + 20; radius: 12; color: Theme.surfaceHi
                                    Text { id: tg; anchors.centerIn: parent; text: modelData; color: Theme.textDim; font.family: Theme.font; font.pixelSize: Theme.t1 } }
                            }
                            Repeater {
                                model: gal.detail && gal.detail.colors ? gal.detail.colors : []
                                delegate: Rectangle { required property string modelData; width: 24; height: 24; radius: 12; color: "#" + modelData; border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.18) }
                            }
                        }
                        Text { visible: gal.detail && gal.detail.flagged === true; text: "Este wallpaper trae etiquetas de IA: mejor no lo uses."; color: Theme.danger; font.family: Theme.font; font.pixelSize: Theme.t2 }
                    }
                    Rectangle {
                        id: dbtn
                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                        width: 140; height: 44; radius: 22
                        readonly property real pr: gal.detail && gal.saving[gal.detail.key] !== undefined ? gal.saving[gal.detail.key] : -2
                        color: gal.detail && gal.detail.saved ? Theme.surfaceHi : Theme.accentFill
                        Behavior on color { ColorAnimation { duration: 200 } }
                        Accessible.role: Accessible.Button; Accessible.name: "Guardar wallpaper"
                        Text { anchors.centerIn: parent; color: gal.detail && gal.detail.saved ? Theme.text : Theme.accentText; font.family: Theme.font; font.pixelSize: Theme.t2; font.weight: Font.DemiBold; font.features: ({ "tnum": 1 })
                            text: gal.detail && gal.detail.saved ? "Guardado" : dbtn.pr > -2 ? (dbtn.pr < 0 ? "Guardando…" : Math.round(dbtn.pr) + " %") : "Guardar" }
                        scale: dArea.pressed ? 0.97 : 1
                        Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
                        MouseArea { id: dArea; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: gal.save(gal.detail) }
                    }
                }
            }

            // ---------------- toast
            Rectangle {
                anchors { horizontalCenter: gallery.horizontalCenter; bottom: parent.bottom; bottomMargin: 24 }
                height: 40; width: tt.implicitWidth + 48; radius: 20
                color: Theme.mac ? "#2b2b2d" : "#1b1b22"; border.width: 1; border.color: Theme.line
                opacity: gal.toast ? 1 : 0; visible: opacity > 0
                Behavior on opacity { NumberAnimation { duration: 180 } }
                Icon { x: 14; anchors.verticalCenter: parent.verticalCenter; name: gal.toastOk ? "check_circle" : "error"; color: gal.toastOk ? Theme.ok : Theme.danger; font.pixelSize: 18 }
                Text { id: tt; x: 40; anchors.verticalCenter: parent.verticalCenter; text: gal.toast; color: Theme.text; font.family: Theme.font; font.pixelSize: Theme.t2 }
            }
        }
    }
}
