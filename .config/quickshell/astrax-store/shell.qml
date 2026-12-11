//@ pragma AppId com.astrax.store
import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import Quickshell
import Quickshell.Io

// Astrax Store: one store for Astrax and iShell (ASTRAX_STORE_THEME=ishell|astrax).
// Catalog and installs come from scripts/astrax-store.py (pacman + Flatpak + AUR); this file is only the UI.
//
//   qs -p ~/.config/quickshell/astrax-store/shell.qml --no-duplicate
ShellRoot {
    id: store

    readonly property string py: Quickshell.env("ASTRAX_STORE_PY") || (Quickshell.env("HOME") + "/scripts/astrax-store.py")

    // ---- navigation / data
    property string page: "discover"          // discover | cat | search | installed | updates
    property string shownPage: "discover"
    property string catKey: ""
    property string catLabel: ""
    property string query: ""
    property var items: []
    property bool loading: false
    property var featured: []
    property var cats: []
    property var sections: []
    property var updatesList: []
    property bool updatesLoaded: false
    property bool includeAur: false
    property string aurError: ""

    // key -> { progress } while an install / removal runs
    property var busyMap: ({})
    property var queue: []
    property string toast: ""
    property bool toastOk: true

    // detail + dialogs
    property var detail: null
    property bool detailOpen: false
    property int pickIdx: 0
    property var dialog: null                 // { title, body, ok, danger, action }

    function stateOf(a) { return busyMap[a.key] ? "busy" : (a.installed ? "installed" : "idle"); }
    function progressOf(a) { return busyMap[a.key] ? busyMap[a.key].progress : -1; }

    component Job: Process {
        id: j
        signal done(var data)
        stdout: StdioCollector {
            onStreamFinished: { let d = null; try { d = JSON.parse(text); } catch (e) {} j.done(d); }
        }
        function run(args) { running = false; command = ["python3", "-I", store.py].concat(args); running = true; }
    }

    Job { id: homeJob; onDone: d => { if (d) { store.featured = d.featured; store.sections = d.sections; } } }
    Job { id: catsJob; onDone: d => { if (d) store.cats = d; } }
    Job {
        id: listJob
        onDone: d => { store.items = d || []; store.loading = false; }
    }
    Job {
        id: aurJob
        onDone: d => {
            if (d && d.error !== undefined) { store.aurError = "AUR sin conexión"; return; }
            store.aurError = "";
            if (d) store.items = store.items.concat(d);
        }
    }
    Job {
        id: updJob
        onDone: d => { store.updatesList = d || []; store.updatesLoaded = true; store.loading = false; }
    }
    Job {
        id: detailJob
        onDone: d => { if (d && d.key) store.detail = d; }
    }

    function refreshDiscover() { homeJob.run(["home"]); }
    function refreshList() {
        if (page === "search") {
            if (query.trim().length < 1) { items = []; return; }
            loading = true;
            listJob.run(["query", "--q", query.trim(), "--limit", "80"]);
            if (includeAur && query.trim().length >= 2) aurJob.run(["aur", query.trim()]);
        } else if (page === "cat") {
            loading = true;
            listJob.run(["query", "--cat", catKey, "--limit", "120"]);
        } else if (page === "installed") {
            loading = true;
            listJob.run(["query", "--installed", "--limit", "200"]);
        } else if (page === "updates") {
            loading = true;
            updJob.run(["updates"]);
        }
    }
    function go(p, key, label) {
        if (detailOpen) closeDetail();
        catKey = key || ""; catLabel = label || "";     // before `page`: the query reads them
        if (p !== "search") query = "";
        page = p;
        if (p !== "discover") refreshList();
        fade.restart();
    }
    function openDetail(a, iconItem) {
        const r = iconItem.mapToItem(detailLayer, 0, 0);
        dFrom = Qt.rect(r.x, r.y, iconItem.width, iconItem.height);
        detail = a; pickIdx = 0;
        detailJob.run(["app", a.key.indexOf("aur:") === 0 ? a.key : a.key]);
        detailOpen = true;
        detailAnim.restart();
    }
    function closeDetail() { detailOpen = false; }
    property rect dFrom: Qt.rect(0, 0, 64, 64)

    // ---- actions
    function srcOf(a, idx) { return a.sources[Math.min(idx === undefined ? 0 : idx, a.sources.length - 1)]; }
    function askGet(a, idx) {
        const s = srcOf(a, idx);
        if (s.kind === "aur") {
            dialog = { title: "Instalar desde el AUR", body: "«" + a.name + "» viene del AUR: es código de la comunidad que se compila en tu equipo y nadie lo ha revisado por ti. Mira el PKGBUILD si no lo conoces.", ok: "Instalar de todos modos", danger: false, action: () => enqueue("install", a, s) };
            return;
        }
        enqueue("install", a, s);
    }
    function askRemove(a) {
        const s = a.installed === "flatpak" ? a.sources.find(x => x.kind === "flatpak") : (a.sources.find(x => x.kind === a.installed) || a.sources[0]);
        dialog = { title: "Desinstalar " + a.name, body: "Se quitará de este equipo. Tus datos personales no se borran.", ok: "Desinstalar", danger: true, action: () => enqueue("remove", a, s) };
    }
    function enqueue(verb, a, s) {
        if (busyMap[a.key]) return;
        const m = Object.assign({}, busyMap); m[a.key] = { progress: -1 }; busyMap = m;
        queue = queue.concat([{ verb: verb, key: a.key, name: a.name, kind: s.kind, ref: s.ref }]);
        pump();
    }
    property var current: null
    function pump() {
        if (act.running || queue.length === 0) return;
        current = queue[0]; queue = queue.slice(1);
        act.command = ["python3", "-I", py, current.verb, current.kind, current.ref];
        act.running = true;
    }
    Process {
        id: act
        stdout: SplitParser {
            onRead: line => {
                let m; try { m = JSON.parse(line); } catch (e) { return; }
                if (!store.current) return;
                if (m.type === "progress") {
                    const b = Object.assign({}, store.busyMap); b[store.current.key] = { progress: m.value }; store.busyMap = b;
                } else if (m.type === "done") {
                    const b = Object.assign({}, store.busyMap); delete b[store.current.key]; store.busyMap = b;
                    const rem = store.current.verb === "remove";
                    store.say(m.ok ? (rem ? store.current.name + " desinstalada" : store.current.name + " instalada") : (rem ? "No se pudo desinstalar " : "No se pudo instalar ") + store.current.name, m.ok);
                    store.afterAction();
                }
            }
        }
        onExited: {
            if (store.current && store.busyMap[store.current.key]) {
                const b = Object.assign({}, store.busyMap); delete b[store.current.key]; store.busyMap = b;
                store.say("Se canceló o falló: " + store.current.name, false);
            }
            store.current = null; store.pump();
        }
    }
    function afterAction() {
        if (page === "discover") refreshDiscover(); else refreshList();
        if (detailOpen && detail) detailJob.run(["app", detail.key]);
    }
    function launch(a) {
        const s = a.sources.find(x => x.kind === a.installed) || a.sources[0];
        Quickshell.execDetached(["python3", "-I", py, "open", s.kind === "aur" ? "pacman" : s.kind, s.ref]);
    }
    function upgrade(kind) {
        const a = { key: "upgrade:" + kind, name: kind === "pacman" ? "el sistema" : "Flatpak" };
        enqueue("upgrade", a, { kind: kind, ref: "x" });
    }
    function say(text, ok) { toast = text; toastOk = ok; toastTimer.restart(); }
    Timer { id: toastTimer; interval: 3600; onTriggered: store.toast = "" }

    Timer { id: searchDebounce; interval: 240; onTriggered: { const was = store.page !== "search"; store.page = "search"; store.refreshList(); if (was) fade.restart(); } }
    Timer { id: busyIdle; interval: 4000; running: true; repeat: true }

    Process {
        id: rule
        command: ["hyprctl", "eval", "hl.window_rule({ match = { class = \"^(com.astrax.store)$\" }, float = true, center = true, size = { 1120, 720 } })"]
    }
    Component.onCompleted: {
        if (Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") && !Quickshell.env("ASTRAX_STORE_SHOT")) rule.running = true;
        Quickshell.execDetached(["python3", "-I", py, "index"]);
        catsJob.run(["categories"]);
        refreshDiscover();
    }
    

    // upgrade jobs reuse the install runner: verb "upgrade" takes only the kind
    // (the helper above passes ref "x", ignored by the backend)

    // ---- window
    FloatingWindow {
        id: win
        title: "Astrax Store"
        visible: true
        implicitWidth: 1120; implicitHeight: 720
        color: Theme.mac ? "#1e1e1e" : "transparent"

        Item {
            id: root
            anchors.fill: parent
            focus: true
            // harness: ASTRAX_STORE_SHOT=<png> [ASTRAX_STORE_PAGE=discover|cat|installed|updates|search:<q>|detail] saves the window and quits
            Timer {
                interval: parseInt(Quickshell.env("ASTRAX_STORE_DELAY") || "4500"); running: !!Quickshell.env("ASTRAX_STORE_SHOT")
                onTriggered: {
                    const p = Quickshell.env("ASTRAX_STORE_PAGE") || "discover";
                    if (p.indexOf("cat:") === 0) { const k = p.slice(4); store.go("cat", k, store.labelOf(k)); }
                    else if (p === "installed" || p === "updates") store.go(p);
                    else if (p.indexOf("search:") === 0) { field.text = p.slice(7); }
                    else if (p === "detail" && store.featured.length) store.openDetail(store.featured[0], bigTile);
                    shotGrab.start();
                }
            }
            Timer { id: shotGrab; interval: parseInt(Quickshell.env("ASTRAX_STORE_DELAY2") || "3500"); onTriggered: root.grabToImage(r => { r.saveToFile(Quickshell.env("ASTRAX_STORE_SHOT")); Qt.quit(); }) }
            Keys.onEscapePressed: { if (store.dialog) store.dialog = null; else if (store.detailOpen) store.closeDetail(); }

            Rectangle { anchors.fill: parent; color: Theme.window }

            // ---------------- sidebar
            Rectangle {
                id: side
                width: 236; anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                color: Theme.sidebar
                Rectangle { anchors { right: parent.right; top: parent.top; bottom: parent.bottom } width: 1; color: Theme.line }

                Row {
                    id: brand
                    x: 20; y: 20; spacing: 10
                    Image { source: "assets/appstore.svg"; width: 28; height: 28; sourceSize: Qt.size(56, 56); smooth: true; mipmap: true; anchors.verticalCenter: parent.verticalCenter }
                    Text { anchors.verticalCenter: parent.verticalCenter; text: Theme.mac ? "App Store" : "Astrax Store"; color: Theme.text; font.family: Theme.fontDisplay; font.pixelSize: Theme.t3 + 2; font.weight: Theme.titleWeight; font.letterSpacing: -0.2 }
                }
                Rectangle {
                    id: search
                    anchors { left: parent.left; right: parent.right; top: parent.top; margins: 16; topMargin: 68 }
                    height: 40; radius: Theme.controlRadius + 2
                    color: Theme.surface
                    border.width: field.activeFocus ? 2 : 1
                    border.color: field.activeFocus ? Theme.accent : Theme.line
                    Behavior on border.color { ColorAnimation { duration: 140 } }
                    Icon { x: 12; anchors.verticalCenter: parent.verticalCenter; name: "search"; color: Theme.textDim; font.pixelSize: 18 }
                    TextInput {
                        id: field
                        anchors { left: parent.left; leftMargin: 40; right: clr.left; rightMargin: 4; verticalCenter: parent.verticalCenter }
                        color: Theme.text; selectionColor: Theme.accent
                        font.family: Theme.font; font.pixelSize: Theme.t2
                        clip: true
                        Accessible.name: "Buscar apps"
                        onTextChanged: {
                            store.query = text;
                            if (text.trim().length > 0) searchDebounce.restart();
                            else if (store.page === "search") store.go("discover");
                        }
                        Text { visible: !field.text && !field.activeFocus; anchors.verticalCenter: parent.verticalCenter; text: "Buscar apps"; color: Theme.textDim; font: field.font }
                    }
                    Item {
                        id: clr
                        width: 32; height: 32; anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter }
                        opacity: field.text ? 1 : 0; visible: opacity > 0
                        Behavior on opacity { NumberAnimation { duration: 120 } }
                        Icon { anchors.centerIn: parent; name: "close"; color: Theme.textDim; font.pixelSize: 16 }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { field.text = ""; field.forceActiveFocus(); } }
                        Accessible.role: Accessible.Button; Accessible.name: "Borrar búsqueda"
                    }
                }

                // shared pill: slides to the active entry
                Rectangle {
                        id: pill
                        x: 12; width: nav.width; height: 36; radius: Theme.controlRadius
                        color: Theme.surfaceHi; border.width: 1; border.color: Theme.line
                        y: nav.y + (function() {
                            if (store.page === "discover") return 0;
                            if (store.page === "installed") return 38;
                            if (store.page === "updates") return 76;
                            if (store.page === "cat") { const i = store.cats.findIndex(c => c.key === store.catKey); return 152 + Math.max(0, i) * 38; }
                            return 0;
                        })()
                        visible: store.page !== "search"
                        Behavior on y { NumberAnimation { duration: 280; easing.type: Easing.OutExpo } }
                    }
                Column {
                    id: nav
                    anchors { left: parent.left; right: parent.right; top: search.bottom; topMargin: 12; margins: 12 }
                    spacing: 2
                    SideItem { id: nDisc; property string tag: "discover"; width: nav.width; icon: "storefront"; label: "Descubrir"; active: store.page === "discover"; onClicked: { field.text = ""; store.go("discover"); } }
                    SideItem { id: nInst; property string tag: "installed"; width: nav.width; icon: "download_done"; label: "Instaladas"; active: store.page === "installed"; onClicked: { field.text = ""; store.go("installed"); } }
                    SideItem { id: nUpd; property string tag: "updates"; width: nav.width; icon: "system_update_alt"; label: "Actualizaciones"; badge: store.updatesLoaded ? store.updatesList.length : 0; active: store.page === "updates"; onClicked: { field.text = ""; store.go("updates"); } }
                    Item { width: nav.width; height: 36
                        Text { x: 10; anchors.bottom: parent.bottom; anchors.bottomMargin: 4; text: "Categorías"; color: Theme.textDim; font.family: Theme.font; font.pixelSize: Theme.t1 }
                    }
                    Repeater {
                        model: store.cats
                        delegate: SideItem {
                            required property var modelData
                            property string tag: "cat:" + modelData.key
                            width: nav.width
                            icon: ({ game: "sports_esports", dev: "terminal", media: "movie", graphics: "palette", net: "public", office: "description", science: "science", util: "build" })[modelData.key] || "apps"
                            label: modelData.label
                            active: store.page === "cat" && store.catKey === modelData.key
                            onClicked: { field.text = ""; store.go("cat", modelData.key, modelData.label); }
                        }
                    }
                }
                // AUR switch
                Item {
                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 16 }
                    height: 56
                    Column {
                        anchors { left: parent.left; right: sw.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                        Text { text: "Incluir el AUR"; color: Theme.text; font.family: Theme.font; font.pixelSize: Theme.t2 }
                        Text { text: "Comunidad, sin revisar"; color: Theme.textDim; font.family: Theme.font; font.pixelSize: Theme.t1 }
                    }
                    Rectangle {
                        id: sw
                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                        width: 44; height: 26; radius: 13
                        color: store.includeAur ? Theme.accentFill : Theme.surfaceHi
                        Behavior on color { ColorAnimation { duration: 160 } }
                        Rectangle {
                            width: 20; height: 20; radius: 10; y: 3; color: "#ffffff"
                            x: store.includeAur ? 21 : 3
                            Behavior on x { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                        }
                        Accessible.role: Accessible.CheckBox; Accessible.name: "Incluir el AUR"; Accessible.checked: store.includeAur
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { store.includeAur = !store.includeAur; if (store.page === "search") store.refreshList(); } }
                    }
                }
            }

            // ---------------- content
            Item {
                id: content
                anchors { left: side.right; right: parent.right; top: parent.top; bottom: parent.bottom }

                SequentialAnimation {
                    id: fade
                    NumberAnimation { target: pageHost; property: "opacity"; to: 0; duration: 90 }
                    ScriptAction { script: store.shownPage = store.page }
                    NumberAnimation { target: pageHost; property: "opacity"; to: 1; duration: 220; easing.type: Easing.OutCubic }
                }

                Item {
                    id: pageHost
                    anchors.fill: parent

                    // ---- discover
                    Flickable {
                        id: discover
                        anchors.fill: parent
                        visible: store.shownPage === "discover"
                        contentWidth: width; contentHeight: dcol.height + 96
                        clip: true; boundsBehavior: Flickable.StopAtBounds
                        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                        Column {
                            id: dcol
                            x: Theme.pageX; y: 40; width: discover.width - Theme.pageX * 2; spacing: 48
                            Text { text: "Descubre"; color: Theme.text; font.family: Theme.fontDisplay; font.pixelSize: Theme.t5; font.weight: Theme.titleWeight; font.letterSpacing: Theme.titleTrack }
                            // bento: one large tile, two small ones
                            Item {
                                width: parent.width; height: 420
                                Skeleton { anchors.fill: parent; radius: Theme.tileRadius; visible: store.featured.length === 0 }
                                Tile {
                                    id: bigTile
                                    visible: store.featured.length > 0
                                    width: parent.width * 0.64 - 8; height: parent.height
                                    large: true
                                    app: store.featured.length > 0 ? store.featured[0] : ({})
                                    shot: store.featured.length > 0 ? store.featuredShot(0) : ""
                                    btnState: store.featured.length > 0 ? store.stateOf(store.featured[0]) : "idle"
                                    btnProgress: store.featured.length > 0 ? store.progressOf(store.featured[0]) : -1
                                    onOpened: it => store.openDetail(store.featured[0], it)
                                    onAcquire: store.askGet(store.featured[0])
                                    onOpenApp: store.launch(store.featured[0])
                                }
                                Column {
                                    x: bigTile.width + 16; width: parent.width - x; height: parent.height; spacing: 16
                                    Repeater {
                                        model: Math.min(2, Math.max(0, store.featured.length - 1))
                                        delegate: Tile {
                                            required property int index
                                            width: parent.width; height: (parent.height - 16) / 2
                                            app: store.featured[index + 1]
                                            shot: store.featuredShot(index + 1)
                                            btnState: store.stateOf(store.featured[index + 1])
                                            btnProgress: store.progressOf(store.featured[index + 1])
                                            onOpened: it => store.openDetail(store.featured[index + 1], it)
                                            onAcquire: store.askGet(store.featured[index + 1])
                                            onOpenApp: store.launch(store.featured[index + 1])
                                        }
                                    }
                                }
                            }
                            Repeater {
                                model: store.sections
                                delegate: Column {
                                    required property var modelData
                                    width: dcol.width; spacing: 8
                                    Item {
                                        width: parent.width; height: 32
                                        Text { text: ({ game: "Para jugar", dev: "Para programar", media: "Música y video", graphics: "Diseño y fotos", net: "En internet", office: "Para trabajar", science: "Ciencia y estudio", util: "Utilidades" })[modelData.key] || modelData.label; anchors.verticalCenter: parent.verticalCenter; color: Theme.text; font.family: Theme.fontDisplay; font.pixelSize: Theme.t4; font.weight: Theme.titleWeight; font.letterSpacing: Theme.titleTrack / 2 }
                                        Text {
                                            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                            text: "Ver todo"; color: Theme.accent; font.family: Theme.font; font.pixelSize: Theme.t2
                                            MouseArea { anchors.fill: parent; anchors.margins: -8; cursorShape: Qt.PointingHandCursor; onClicked: store.go("cat", modelData.key, store.labelOf(modelData.key)) }
                                        }
                                    }
                                    Grid {
                                        columns: 2; columnSpacing: 16; rowSpacing: 0
                                        width: parent.width
                                        Repeater {
                                            model: modelData.apps
                                            delegate: Item {
                                                required property var modelData
                                                required property int index
                                                width: (dcol.width - 16) / 2; height: Theme.rowH + 24
                                                Skeleton { anchors.fill: parent; anchors.margins: 6; visible: typeof modelData === "number" }
                                                Loader {
                                                    anchors.fill: parent
                                                    active: typeof modelData === "object"
                                                    sourceComponent: AppRow {
                                                        enterDelay: Math.min(index, 7) * 45
                                                        app: modelData
                                                        btnState: store.stateOf(modelData); btnProgress: store.progressOf(modelData)
                                                        onOpened: it => store.openDetail(modelData, it)
                                                        onAcquire: store.askGet(modelData)
                                                        onOpenApp: store.launch(modelData)
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // ---- list pages (category, search, installed)
                    Item {
                        id: listPage
                        anchors.fill: parent
                        visible: store.shownPage === "cat" || store.shownPage === "search" || store.shownPage === "installed"
                        Text {
                            id: lh
                            x: Theme.pageX; y: 40
                            text: store.shownPage === "search" ? "Resultados para «" + store.query.trim() + "»" : store.shownPage === "installed" ? "Instaladas" : store.catLabel
                            color: Theme.text; font.family: Theme.fontDisplay; font.pixelSize: Theme.t5; font.weight: Theme.titleWeight; font.letterSpacing: Theme.titleTrack
                            elide: Text.ElideRight; width: listPage.width - 64
                        }
                        Text {
                            anchors { left: lh.left; top: lh.bottom; topMargin: 4 }
                            visible: !store.loading
                            text: store.items.length + (store.items.length === 1 ? " app" : " apps") + (store.aurError ? "  ·  " + store.aurError : "")
                            color: Theme.textDim; font.family: Theme.font; font.pixelSize: Theme.t2
                        }
                        GridView {
                            id: grid
                            anchors { left: parent.left; right: parent.right; top: parent.top; bottom: parent.bottom; topMargin: 120; leftMargin: 44; rightMargin: 44 }
                            cellWidth: width / 2; cellHeight: Theme.rowH + 24
                            clip: true; boundsBehavior: Flickable.StopAtBounds
                            model: store.loading ? 0 : store.items
                            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                            delegate: Item {
                                required property var modelData
                                required property int index
                                width: grid.cellWidth; height: grid.cellHeight
                                AppRow {
                                    anchors { fill: parent; margins: 4 }
                                    enterDelay: index < 14 ? index * 35 : -1
                                    app: modelData
                                    btnState: store.stateOf(modelData); btnProgress: store.progressOf(modelData)
                                    onOpened: it => store.openDetail(modelData, it)
                                    onAcquire: store.askGet(modelData)
                                    onOpenApp: store.launch(modelData)
                                }
                            }
                        }
                        // skeleton while the first answer is on its way
                        Grid {
                            visible: store.loading
                            anchors { left: parent.left; top: parent.top; topMargin: 120; leftMargin: 48 }
                            columns: 2; columnSpacing: 8; rowSpacing: 8
                            Repeater { model: 10; delegate: Skeleton { width: (listPage.width - 104) / 2; height: Theme.rowH + 12; radius: Theme.controlRadius + 4 } }
                        }
                        Column {
                            visible: !store.loading && store.items.length === 0
                            anchors.centerIn: parent; spacing: 8
                            Icon { anchors.horizontalCenter: parent.horizontalCenter; name: store.shownPage === "installed" ? "inventory_2" : "search_off"; color: Theme.textDim; font.pixelSize: 40 }
                            Text { anchors.horizontalCenter: parent.horizontalCenter; color: Theme.text; font.family: Theme.font; font.pixelSize: Theme.t3
                                text: store.shownPage === "search" ? "Nada con ese nombre" : store.shownPage === "installed" ? "Aún no hay apps de tienda instaladas" : "Sin apps en esta categoría" }
                            Text { anchors.horizontalCenter: parent.horizontalCenter; color: Theme.textDim; font.family: Theme.font; font.pixelSize: Theme.t2
                                visible: store.shownPage === "search"; text: store.includeAur ? "Prueba con otro nombre o una palabra del resumen." : "Activa «Incluir el AUR» para buscar también ahí." }
                        }
                    }

                    // ---- updates
                    Item {
                        anchors.fill: parent
                        visible: store.shownPage === "updates"
                        Text { x: Theme.pageX; y: 40; text: "Actualizaciones"; color: Theme.text; font.family: Theme.fontDisplay; font.pixelSize: Theme.t5; font.weight: Theme.titleWeight; font.letterSpacing: Theme.titleTrack }
                        Row {
                            anchors { right: parent.right; rightMargin: 48; top: parent.top; topMargin: 48 }
                            spacing: 8
                            GetButton { big: true; idleText: "Sistema"; visible: store.updatesList.some(u => u.kind === "pacman"); state: store.busyMap["upgrade:pacman"] ? "busy" : "idle"; progress: store.busyMap["upgrade:pacman"] ? store.busyMap["upgrade:pacman"].progress : -1
                                onAcquire: store.dialog = { title: "Actualizar el sistema", body: "Arch no admite actualizaciones sueltas: se actualiza todo el sistema a la vez. Pide tu contraseña y puede tardar unos minutos.", ok: "Actualizar", danger: false, action: () => store.upgrade("pacman") } }
                            GetButton { big: true; idleText: "Flatpak"; visible: store.updatesList.some(u => u.kind === "flatpak"); state: store.busyMap["upgrade:flatpak"] ? "busy" : "idle"; progress: store.busyMap["upgrade:flatpak"] ? store.busyMap["upgrade:flatpak"].progress : -1
                                onAcquire: store.upgrade("flatpak") }
                        }
                        ListView {
                            anchors { fill: parent; topMargin: 120; leftMargin: 48; rightMargin: 48 }
                            clip: true; boundsBehavior: Flickable.StopAtBounds; spacing: 2
                            model: store.loading ? 0 : store.updatesList
                            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                            delegate: Item {
                                required property var modelData
                                width: ListView.view.width; height: 48
                                Text { x: 8; anchors.verticalCenter: parent.verticalCenter; width: parent.width * 0.5; elide: Text.ElideRight; text: modelData.ref; color: Theme.text; font.family: Theme.font; font.pixelSize: Theme.t2 }
                                Text { anchors { right: kindTag.left; rightMargin: 16; verticalCenter: parent.verticalCenter } text: (modelData.from ? modelData.from + "  →  " : "") + modelData.to; color: Theme.textDim; font.family: Theme.font; font.pixelSize: Theme.t2; font.features: ({ "tnum": 1 }) }
                                Rectangle { id: kindTag; anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter } width: kt.implicitWidth + 16; height: 22; radius: 11; color: Theme.surfaceHi
                                    Text { id: kt; anchors.centerIn: parent; text: modelData.kind === "pacman" ? "Arch" : "Flatpak"; color: Theme.textDim; font.family: Theme.font; font.pixelSize: Theme.t1 } }
                                Rectangle { anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 1; color: Theme.line }
                            }
                        }
                        Grid {
                            visible: store.loading
                            anchors { left: parent.left; top: parent.top; topMargin: 120; leftMargin: 48 }
                            columns: 1; rowSpacing: 8
                            Repeater { model: 6; delegate: Skeleton { width: pageHost.width - 96; height: 40; radius: Theme.controlRadius } }
                        }
                        Column {
                            visible: !store.loading && store.updatesLoaded && store.updatesList.length === 0
                            anchors.centerIn: parent; spacing: 8
                            Icon { anchors.horizontalCenter: parent.horizontalCenter; name: "check_circle"; color: Theme.ok; font.pixelSize: 40 }
                            Text { anchors.horizontalCenter: parent.horizontalCenter; color: Theme.text; font.family: Theme.font; font.pixelSize: Theme.t3; text: "Todo está al día" }
                        }
                    }
                }
            }

            // ---------------- detail (the icon travels from the card to the hero: shared element)
            Item {
                id: detailLayer
                anchors { left: side.right; right: parent.right; top: parent.top; bottom: parent.bottom }
                visible: opacity > 0
                opacity: 0
                property real p: 0
                Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                Connections { target: store; function onDetailOpenChanged() { detailLayer.opacity = store.detailOpen ? 1 : 0; } }

                Rectangle { anchors.fill: parent; color: Theme.mac ? "#1e1e1e" : "#101015" }
                MouseArea { anchors.fill: parent }   // swallow clicks

                NumberAnimation { id: detailAnim; target: detailLayer; property: "p"; from: 0; to: 1; duration: 380; easing.type: Easing.OutExpo }

                // back
                Item {
                    id: back
                    x: 24; y: 22; width: 40; height: 40
                    Rectangle { anchors.fill: parent; radius: 20; color: Theme.surfaceHi; opacity: bArea.containsMouse ? 1 : 0.6; Behavior on opacity { NumberAnimation { duration: 140 } } }
                    Icon { anchors.centerIn: parent; name: "arrow_back"; font.pixelSize: 20 }
                    Accessible.role: Accessible.Button; Accessible.name: "Volver"
                    MouseArea { id: bArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: store.closeDetail() }
                }

                Flickable {
                    id: dflick
                    anchors { fill: parent; topMargin: 76 }
                    contentWidth: width; contentHeight: dbody.height + 48
                    clip: true; boundsBehavior: Flickable.StopAtBounds
                    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                    Column {
                        id: dbody
                        x: 40; width: dflick.width - 80; spacing: 24
                        opacity: detailLayer.p
                        Item {
                            width: parent.width; height: 120
                            Item { id: iconSlot; width: 112; height: 112 }
                            Column {
                                anchors { left: iconSlot.right; leftMargin: 24; right: dbtn.left; rightMargin: 16; verticalCenter: iconSlot.verticalCenter }
                                spacing: 4
                                Text { width: parent.width; elide: Text.ElideRight; text: store.detail ? store.detail.name : ""; color: Theme.text; font.family: Theme.fontDisplay; font.pixelSize: Theme.t5; font.weight: Theme.titleWeight; font.letterSpacing: Theme.titleTrack }
                                Text { width: parent.width; elide: Text.ElideRight; text: store.detail ? store.detail.summary : ""; color: Theme.textDim; font.family: Theme.font; font.pixelSize: Theme.t3 }
                                Text { visible: !!(store.detail && store.detail.dev); text: store.detail ? store.detail.dev : ""; color: Theme.accent; font.family: Theme.font; font.pixelSize: Theme.t2 }
                            }
                            GetButton {
                                id: dbtn
                                big: true
                                anchors { right: parent.right; verticalCenter: iconSlot.verticalCenter }
                                state: store.detail ? store.stateOf(store.detail) : "idle"; progress: store.detail ? store.progressOf(store.detail) : -1
                                onAcquire: store.askGet(store.detail, store.pickIdx)
                                onOpen: store.launch(store.detail)
                            }
                        }
                        // facts + source picker
                        Row {
                            spacing: 8
                            Repeater {
                                model: store.detail ? store.detail.sources : []
                                delegate: Rectangle {
                                    required property var modelData
                                    required property int index
                                    height: 32; width: st.implicitWidth + 28; radius: 16
                                    color: store.pickIdx === index ? Theme.accentFill : Theme.surfaceHi
                                    Behavior on color { ColorAnimation { duration: 160 } }
                                    Text { id: st; anchors.centerIn: parent; text: modelData.kind === "pacman" ? "Arch" : modelData.kind === "flatpak" ? "Flatpak" : "AUR"; color: store.pickIdx === index ? Theme.accentText : Theme.text; font.family: Theme.font; font.pixelSize: Theme.t2; font.weight: Font.Medium }
                                    Accessible.role: Accessible.RadioButton; Accessible.name: "Instalar desde " + st.text
                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: store.pickIdx = index }
                                }
                            }
                            Repeater {
                                model: store.detail ? [store.detail.version ? "v" + store.detail.version : "", store.detail.license ? store.detail.license.split("=")[0].replace("LicenseRef-", "") : ""].filter(x => x) : []
                                delegate: Rectangle {
                                    required property string modelData
                                    height: 32; width: ft.implicitWidth + 28; radius: 16; color: "transparent"; border.width: 1; border.color: Theme.line
                                    Text { id: ft; anchors.centerIn: parent; text: modelData; color: Theme.textDim; font.family: Theme.font; font.pixelSize: Theme.t2 }
                                }
                            }
                        }
                        // screenshots
                        ListView {
                            id: shots
                            width: parent.width; height: model.length > 0 ? 300 : 0
                            visible: model.length > 0
                            orientation: ListView.Horizontal; spacing: 12; clip: true
                            boundsBehavior: Flickable.StopAtBounds
                            model: store.detail && store.detail.shots ? store.detail.shots : []
                            delegate: Item {
                                id: shotItem
                                required property string modelData
                                height: shots.height; width: Math.max(220, Math.min(540, simg.implicitWidth * (shots.height / Math.max(1, simg.implicitHeight))))
                                Item { id: smask; anchors.fill: parent; visible: false; layer.enabled: true
                                    Rectangle { anchors.fill: parent; radius: Theme.tileRadius - 8; color: "#fff" } }
                                Item {
                                    anchors.fill: parent
                                    layer.enabled: true
                                    layer.effect: MultiEffect { maskEnabled: true; maskSource: smask; maskThresholdMin: 0.5; maskSpreadAtMin: 1.0 }
                                    Rectangle { anchors.fill: parent; color: Theme.surface }
                                    Skeleton { anchors.fill: parent; radius: 0; visible: simg.status !== Image.Ready }
                                    Image { id: simg; anchors.fill: parent; source: shotItem.modelData; asynchronous: true; fillMode: Image.PreserveAspectCrop; sourceSize.height: 600
                                        opacity: status === Image.Ready ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Theme.slow } } }
                                }
                                Rectangle { anchors.fill: parent; radius: Theme.tileRadius - 8; color: "transparent"; border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.10) }
                            }
                        }
                        Text {
                            width: parent.width; wrapMode: Text.WordWrap; lineHeight: 1.35
                            visible: text !== ""
                            text: store.detail && store.detail.desc ? store.detail.desc : ""
                            color: Theme.text; font.family: Theme.font; font.pixelSize: Theme.t3
                        }
                        Row {
                            spacing: 8
                            visible: !!(store.detail && store.detail.home)
                            Text {
                                text: store.detail && store.detail.home ? store.detail.home : ""; color: Theme.accent; font.family: Theme.font; font.pixelSize: Theme.t2
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Qt.openUrlExternally(store.detail.home) }
                            }
                        }
                        Item {
                            width: parent.width; height: 44
                            visible: !!(store.detail && store.detail.installed)
                            Rectangle {
                                width: ut.implicitWidth + 32; height: 36; radius: 18; color: "transparent"; border.width: 1; border.color: Theme.danger
                                Text { id: ut; anchors.centerIn: parent; text: "Desinstalar"; color: Theme.danger; font.family: Theme.font; font.pixelSize: Theme.t2; font.weight: Font.Medium }
                                Accessible.role: Accessible.Button; Accessible.name: "Desinstalar"
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: store.askRemove(store.detail) }
                            }
                        }
                    }
                }

                // the traveling icon
                AppIcon {
                    id: heroIcon
                    readonly property real q: detailLayer.p
                    x: store.dFrom.x + (40 - store.dFrom.x) * q
                    y: store.dFrom.y + (76 + 4 - store.dFrom.y - dflick.contentY) * q
                    size: store.dFrom.width + (112 - store.dFrom.width) * q
                    source: store.detail ? store.detail.icon : ""; stock: store.detail ? store.detail.stock : ""; label: store.detail ? store.detail.name : ""
                    visible: store.detailOpen || detailLayer.opacity > 0
                }
            }

            // ---------------- dialog
            Item {
                anchors.fill: parent
                visible: opacity > 0
                opacity: store.dialog ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 160 } }
                Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.5) }
                MouseArea { anchors.fill: parent; onClicked: store.dialog = null }
                Rectangle {
                    anchors.centerIn: parent
                    width: 400; height: dcol2.height + 48
                    radius: Theme.tileRadius; color: Theme.mac ? "#2b2b2d" : "#1b1b22"
                    border.width: 1; border.color: Theme.line
                    scale: store.dialog ? 1 : 0.96
                    Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                    MouseArea { anchors.fill: parent }
                    Column {
                        id: dcol2
                        x: 24; y: 24; width: parent.width - 48; spacing: 12
                        Text { width: parent.width; wrapMode: Text.WordWrap; text: store.dialog ? store.dialog.title : ""; color: Theme.text; font.family: Theme.fontDisplay; font.pixelSize: Theme.t4; font.weight: Font.DemiBold }
                        Text { width: parent.width; wrapMode: Text.WordWrap; lineHeight: 1.3; text: store.dialog ? store.dialog.body : ""; color: Theme.textDim; font.family: Theme.font; font.pixelSize: Theme.t2 }
                        Item { width: 1; height: 4 }
                        Row {
                            anchors.right: parent.right; spacing: 8
                            Rectangle {
                                width: ct.implicitWidth + 32; height: 36; radius: 18; color: Theme.surfaceHi
                                Text { id: ct; anchors.centerIn: parent; text: "Cancelar"; color: Theme.text; font.family: Theme.font; font.pixelSize: Theme.t2 }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: store.dialog = null }
                            }
                            Rectangle {
                                width: ot.implicitWidth + 32; height: 36; radius: 18; color: store.dialog && store.dialog.danger ? Theme.danger : Theme.accentFill
                                Text { id: ot; anchors.centerIn: parent; text: store.dialog ? store.dialog.ok : ""; color: Theme.accentText; font.family: Theme.font; font.pixelSize: Theme.t2; font.weight: Font.DemiBold }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { const a = store.dialog.action; store.dialog = null; a(); } }
                            }
                        }
                    }
                }
            }

            // ---------------- toast
            Rectangle {
                anchors { horizontalCenter: content.horizontalCenter; bottom: parent.bottom; bottomMargin: 24 }
                height: 40; width: tt.implicitWidth + 48; radius: 20
                color: Theme.mac ? "#2b2b2d" : "#1b1b22"; border.width: 1; border.color: Theme.line
                opacity: store.toast ? 1 : 0; visible: opacity > 0
                y: store.toast ? 0 : 8
                Behavior on opacity { NumberAnimation { duration: 180 } }
                Icon { x: 14; anchors.verticalCenter: parent.verticalCenter; name: store.toastOk ? "check_circle" : "error"; color: store.toastOk ? Theme.ok : Theme.danger; font.pixelSize: 18 }
                Text { id: tt; x: 40; anchors.verticalCenter: parent.verticalCenter; text: store.toast; color: Theme.text; font.family: Theme.font; font.pixelSize: Theme.t2 }
            }
        }
    }

    function labelOf(key) { const c = cats.find(x => x.key === key); return c ? c.label : ""; }
    function featuredShot(i) {
        const a = featured[i];
        return a && a.shot ? a.shot : "";
    }
}
