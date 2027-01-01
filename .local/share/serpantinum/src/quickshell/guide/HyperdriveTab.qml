import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import "../"
import "../reusables"
import "../reusables/guide"
import "../reusables/buttons"

// Astrax > Hyperdrive: game mode. Everything is read and written through scripts/astrax-hyperdrive.py.
Item {
    id: hyperTabRoot
    required property var rootObj
    required property int tabIndex
    anchors.fill: parent
    visible: rootObj.currentTab === tabIndex
    opacity: visible ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

    readonly property string cmd: Quickshell.env("HOME") + "/scripts/astrax-hyperdrive.py"
    property var st: ({ auto: false, manual: false, active: false, game: "", stop_dock: true, effects: true,
                        performance: true, vram: true, vramAvailable: false })

    function refresh() { if (!statusProc.running) statusProc.running = true; }
    function apply(args, key, val) {
        const s = JSON.parse(JSON.stringify(st));
        s[key] = val;
        st = s;
        Quickshell.execDetached([cmd].concat(args));
    }
    function statusText() {
        if (st.active) return st.game !== "" ? "Engaged: " + st.game + "." : "Engaged.";
        if (st.auto) return "Waiting for a game.";
        return "Frees video memory and effects while you play, then puts everything back.";
    }

    Component.onCompleted: refresh()
    onVisibleChanged: if (visible) refresh()
    Timer { interval: 2000; repeat: true; running: hyperTabRoot.visible; onTriggered: hyperTabRoot.refresh() }
    Process {
        id: statusProc
        command: [hyperTabRoot.cmd, "status"]
        stdout: StdioCollector {
            onStreamFinished: { try { hyperTabRoot.st = JSON.parse(this.text.trim()); } catch (e) {} }
        }
    }

    Flickable {
        anchors.fill: parent; anchors.margins: rootObj.s(8)
        contentHeight: settingsCol.implicitHeight + 12
        clip: true; boundsBehavior: Flickable.StopAtBounds
        ColumnLayout {
            id: settingsCol
            width: parent.width
            spacing: rootObj.s(6)

            SettingsBlob {
                SettingsRow {
                    rootObj: hyperTabRoot.rootObj
                    settingId: "hyperdrive_on"; searchKeywords: "astrax hyperdrive game mode performance turn on"
                    icon: "󰓅"; title: "Astrax Hyperdrive"; titleBold: true
                    description: hyperTabRoot.statusText()
                    wrapText: true
                    Toggle {
                        Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                        checked: hyperTabRoot.st.manual === true
                        accentColor: ThemeBackend.mauve; baseColor: ThemeBackend.surface1
                        handleColor: ThemeBackend.crust; handleOffColor: ThemeBackend.text
                        onToggled: function(c) { hyperTabRoot.apply([c ? "on" : "off"], "manual", c); }
                    }
                }
                SettingsRow {
                    rootObj: hyperTabRoot.rootObj
                    settingId: "hyperdrive_auto"; searchKeywords: "hyperdrive automatic game detect steam minecraft"
                    icon: "󰁨"; title: "Automatic"
                    description: "Engages when Steam or Minecraft starts a game, and lets go after you close it."
                    wrapText: true
                    Toggle {
                        Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                        checked: hyperTabRoot.st.auto === true
                        accentColor: ThemeBackend.mauve; baseColor: ThemeBackend.surface1
                        handleColor: ThemeBackend.crust; handleOffColor: ThemeBackend.text
                        onToggled: function(c) { hyperTabRoot.apply(["auto", c ? "on" : "off"], "auto", c); }
                    }
                }
            }

            SettingsBlob {
                Repeater {
                    model: [
                        {key: "stop_dock", icon: "󰀻", title: "Close the Dock", desc: "Frees video memory. The Dock comes back afterwards."},
                        {key: "effects", icon: "󰂵", title: "Turn off effects", desc: "Blur, shadows and animations."},
                        {key: "performance", icon: "󰓅", title: "Performance power profile", desc: "Needs power-profiles-daemon."},
                        {key: "vram", icon: "󰍛", title: "Game gets video memory first", desc: "Experimental. Needs the dmemcg-booster package."}
                    ]
                    delegate: SettingsRow {
                        required property var modelData
                        rootObj: hyperTabRoot.rootObj
                        settingId: "hyperdrive_" + modelData.key; searchKeywords: "hyperdrive " + modelData.title
                        icon: modelData.icon; title: modelData.title
                        description: modelData.key === "vram" && hyperTabRoot.st.vramAvailable !== true
                            ? "Not available: install dmemcg-booster, then log in again." : modelData.desc
                        wrapText: true
                        Toggle {
                            Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                            checked: hyperTabRoot.st[modelData.key] === true
                            accentColor: ThemeBackend.mauve; baseColor: ThemeBackend.surface1
                            handleColor: ThemeBackend.crust; handleOffColor: ThemeBackend.text
                            onToggled: function(c) { hyperTabRoot.apply(["set", modelData.key, c ? "true" : "false"], modelData.key, c); }
                        }
                    }
                }
            }
        }
    }
}
