import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Wayland
import Quickshell.Io

PanelWindow {
    id: win
    property string menuMode: "none"
    property var notifTarget: null
    property var shotTarget: null
    signal closeRequested()
    property var xdgIcons: ({})

    Process {
        id: launcherIconIndexer
        running: true
        command: ["sh", "-c", "find /usr/share/icons /usr/share/pixmaps ~/.local/share/icons -type f 2>/dev/null | grep -E \"/(apps|scalable|48x48|64x64|128x128|256x256|pixmaps)/.*\\.(svg|png)$\" | awk -F/ '{f=$NF; sub(/\\.(svg|png)$/, \"\", f); k=tolower(f); if(!(k in seen) || $0 ~ /\\.svg$/){seen[k]=$0}} END{for(k in seen) print k \"|||\" seen[k]}'; awk -F= 'FNR==1{if(ic){if(fn)print \"DESK|||\"tolower(fn)\"|||\"tolower(ic); if(wm)print \"DESK|||\"tolower(wm)\"|||\"tolower(ic); if(ex)print \"DESK|||\"tolower(ex)\"|||\"tolower(ic)} fn=FILENAME; sub(/.*\\//,\"\",fn); sub(/\\.desktop$/,\"\",fn); ic=wm=ex=\"\"} /^Icon=/{if(!ic)ic=$2} /^StartupWMClass=/{if(!wm)wm=$2} /^Exec=/{if(!ex){ex=$2; sub(/ .*/,\"\",ex); sub(/.*\\//,\"\",ex)}} END{if(ic){if(fn)print \"DESK|||\"tolower(fn)\"|||\"tolower(ic); if(wm)print \"DESK|||\"tolower(wm)\"|||\"tolower(ic); if(ex)print \"DESK|||\"tolower(ex)\"|||\"tolower(ic)}}' /usr/share/applications/*.desktop ~/.local/share/applications/*.desktop 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: {
                let map = {}
                let lines = this.text.split(String.fromCharCode(10))
                for (let i = 0; i < lines.length; i++) {
                    let p = lines[i].split("|||")
                    if (p.length === 2 && p[0] && p[1]) map[p[0]] = "file://" + p[1]
                }
                win.xdgIcons = map
            }
        }
    }

    function resolveIcon(ic) {
        if (!ic) return ""
        if (ic.startsWith("/")) return "file://" + ic
        let q = Quickshell.iconPath(ic, true)
        if (q !== "") return q
        let low = ic.toLowerCase()
        if (win.xdgIcons[low]) return win.xdgIcons[low]
        let shortName = low.includes(".") ? low.split(".").pop() : low
        if (win.xdgIcons[shortName]) return win.xdgIcons[shortName]
        return ""
    }

    property var allItems: []
    property var filteredItems: []
    property var cachedEmojis: []
    property var clipHistory: []
    readonly property string liveClipboard: Quickshell.clipboardText
    onLiveClipboardChanged: {
        let t = liveClipboard
        if (!t || t.trim().length === 0) return
        let next = clipHistory.filter(x => x.raw !== t)
        next.unshift({ label: t.replace(/\s+/g, " ").trim(), raw: t })
        if (next.length > 100) next = next.slice(0, 100)
        clipHistory = next
    }
    property string shotSaveDir: "~/Pictures/Screenshots"

    function saveShotPrefs() {
        let data = JSON.stringify({ dir: shotSaveDir })
        Quickshell.execDetached(["sh", "-c", "printf \x27%s\x27 \"$1\" > $HOME/.config/quickshell/shot_prefs.json", "sh", data])
    }

    Process {
        id: shotPrefsLoader
        running: true
        command: ["sh", "-c", "cat $HOME/.config/quickshell/shot_prefs.json 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    let d = JSON.parse(this.text.trim())
                    if (typeof d.dir === "string" && d.dir !== "") win.shotSaveDir = d.dir
                } catch (e) {}
            }
        }
    }

    function rebuildShotMenu() {
        let items = [
            { label: "    Area Screenshot", act: "area" },
            { label: "    Full Screen Screenshot", act: "full" },
            { label: "    Delayed Full Screen (3s)", act: "delay" },
            { label: "    Open Save Folder", act: "open_dir" },
            { label: "    Save Folder: " + shotSaveDir, act: "set_dir" }
        ]
        allItems = items; filteredItems = items
    }

    function rebuildShotDirMenu() {
        let presets = [
            "~/Pictures/Screenshots",
            "~/Pictures",
            "~/Desktop",
            "~/Downloads"
        ]
        let typed = searchBox.text.trim()
        let items = []
        if (typed !== "") {
            items.push({ label: "    Use Custom Path: " + typed, act: "pick_dir", dir: typed })
        }
        for (let i = 0; i < presets.length; i++) {
            items.push({ label: "    " + presets[i], act: "pick_dir", dir: presets[i] })
        }
        allItems = items; filteredItems = items
        list.currentIndex = 0
    }

    function quickShot() {
        if (shotTarget) shotTarget.startCapture("area", shotSaveDir, true)
    }

    visible: menuMode !== "none" || slideAnim.running
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: menuMode !== "none" ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    onMenuModeChanged: {
        if (menuMode === "none") return
        searchBox.text = ""
        if (menuMode === "launcher") appLoader.running = true
        else if (menuMode === "emoji") {
            if (cachedEmojis.length > 0) { allItems = cachedEmojis; filteredItems = cachedEmojis }
            else emojiLoader.running = true
        } else if (menuMode === "clip") clipLoader.running = true
        else if (menuMode === "screenshot") {
            rebuildShotMenu()
        } else if (menuMode === "shot_dir") {
            rebuildShotDirMenu()
        } else if (menuMode === "shot_confirm") {
            let items = [
                { label: "    Confirm: Copy to Clipboard", act: "confirm_copy" },
                { label: "    Confirm: Save to " + shotSaveDir, act: "confirm_save" },
                { label: "    Confirm: Copy & Save Both", act: "confirm_both" },
                { label: "    Discard Screenshot", act: "confirm_discard" }
            ]
            allItems = items; filteredItems = items
        } else if (menuMode === "power") {
            let items = [
                { label: "    Logout (Exit MangoWC)", act: "logout" },
                { label: "    Reboot System", act: "reboot" },
                { label: "    Shutdown System", act: "shutdown" }
            ]
            allItems = items; filteredItems = items
        }
        list.currentIndex = 0
        searchBox.forceActiveFocus()
    }

    function applyFilter(q) {
        if (menuMode === "shot_dir") { rebuildShotDirMenu(); return }
        let s = q.toLowerCase().trim()
        filteredItems = (s === "") ? allItems : allItems.filter(i => i.label.toLowerCase().includes(s))
        list.currentIndex = 0
    }

    function runSelection(item) {
        if (!item) return
        let mode = menuMode
        if (mode === "screenshot" && item.act === "open_dir") {
            let dir = shotSaveDir.replace(/^~/, "$HOME")
            closeRequested()
            Quickshell.execDetached(["sh", "-c", "mkdir -p \"$1\" && xdg-open \"$1\"", "sh", dir])
            return
        }
        if (mode === "screenshot" && item.act === "set_dir") {
            Quickshell.execDetached(["qs", "ipc", "call", "shell", "openShotDir"])
            return
        }
        if (mode === "shot_dir" && item.act === "pick_dir") {
            shotSaveDir = item.dir
            saveShotPrefs()
            Quickshell.execDetached(["qs", "ipc", "call", "shell", "openScreenshot"])
            return
        }
        closeRequested()
        if (mode === "launcher") Quickshell.execDetached(["sh", "-c", "nohup " + item.cmd + " >/dev/null 2>&1 &"])
        else if (mode === "emoji") {
            let e = item.label.split(" ")[0]
                    Quickshell.clipboardText = e
        } else if (mode === "clip") {
            Quickshell.clipboardText = item.raw
        } else if (mode === "screenshot") {
            if (shotTarget) {
                let act = item.act
                let dir = shotSaveDir
                shotStartTimer.pendingAct = act; shotStartTimer.pendingDir = dir; shotStartTimer.restart()
            }
        } else if (mode === "shot_confirm") {
            let tmp = "/tmp/qs_pending_shot.png"
            let dir = shotSaveDir.replace(/^~/, "$HOME")
            let mkdirCmd = "DIR=\"" + dir + "\"; mkdir -p \"$DIR\" && "
            let mvCmd = "OUT=\"$DIR/shot_$(date +%Y-%m-%d_%H-%M-%S).png\"; mv " + tmp + " \"$OUT\""
            if (item.act === "confirm_copy") {
                if (win.notifTarget) win.notifTarget.show("Screenshot", "Copied to clipboard", tmp)
                Quickshell.execDetached(["sh", "-c", "wl-copy < " + tmp + " && sleep 0.4 && rm -f " + tmp])
            } else if (item.act === "confirm_save") {
                if (win.notifTarget) win.notifTarget.show("Screenshot Saved", "Saved to " + shotSaveDir, tmp)
                Quickshell.execDetached(["sh", "-c", "sleep 0.3 && " + mkdirCmd + mvCmd])
            } else if (item.act === "confirm_both") {
                if (win.notifTarget) win.notifTarget.show("Screenshot Saved", "Copied & saved to " + shotSaveDir, tmp)
                Quickshell.execDetached(["sh", "-c", "sleep 0.3 && " + mkdirCmd + "wl-copy < " + tmp + " && " + mvCmd])
            } else if (item.act === "confirm_discard") {
                Quickshell.execDetached(["sh", "-c", "rm -f " + tmp])
            }
        } else if (mode === "power") {
            if (item.act === "logout") Quickshell.execDetached(["killall", "mango"])
            else if (item.act === "reboot") Quickshell.execDetached(["systemctl", "reboot"])
            else if (item.act === "shutdown") Quickshell.execDetached(["systemctl", "poweroff"])
        }
    }

    Timer {
        id: shotStartTimer
        interval: 260
        property string pendingAct: "area"
        property string pendingDir: "~/Pictures/Screenshots"
        onTriggered: if (win.shotTarget) win.shotTarget.startCapture(pendingAct, pendingDir, false)
    }

    Process {
        id: appLoader
        command: ["sh", (Quickshell.env("HOME") || "/tmp") + "/.config/quickshell/scripts/list-apps"]
        stdout: StdioCollector {
            onStreamFinished: {
                let apps = this.text.split("\n").filter(l => l.includes("|||")).map(l => {
                    let p = l.split("|||")
                    return { label: p[0], cmd: p[1].replace(/%[fFuUdDnNickvm]/g, "").trim(), icon: p[2] || "" }
                })
                apps.sort((a, b) => a.label.localeCompare(b.label))
                win.allItems = apps; win.filteredItems = apps
            }
        }
    }

    Process {
        id: emojiLoader
        command: ["sh", "-c", "cat $HOME/.config/quickshell/scripts/emojis.txt"]
        stdout: StdioCollector {
            onStreamFinished: {
                let d = this.text.split("\n").filter(l => l.trim().length > 0).map(l => ({ label: l }))
                win.cachedEmojis = d; win.allItems = d; win.filteredItems = d
            }
        }
    }

    QtObject {
        id: clipLoader
        property bool running: false
        onRunningChanged: {
            if (running) {
                win.allItems = win.clipHistory
                win.filteredItems = win.clipHistory
                running = false
            }
        }
    }

    MouseArea { anchors.fill: parent; onClicked: win.closeRequested() }
    WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: (e) => { if (e.angleDelta.y > 0) list.decrementCurrentIndex(); else if (e.angleDelta.y < 0) list.incrementCurrentIndex() }
    }

    Rectangle {
        width: 500; height: 320; radius: 16
        color: root.pal.surface; border.color: root.pal.outline; border.width: 1
        anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom
        anchors.bottomMargin: win.menuMode !== "none" ? 16 : -340
        opacity: win.menuMode !== "none" ? 1.0 : 0.0
        Behavior on anchors.bottomMargin { NumberAnimation { id: slideAnim; duration: 220; easing.type: Easing.OutCubic } }
        Behavior on opacity { NumberAnimation { duration: 180 } }
        MouseArea { anchors.fill: parent }

        Column {
            anchors.fill: parent; anchors.margins: 16; spacing: 10
            Rectangle {
                width: parent.width; height: 38; radius: 9; color: "#1affffff"
                Text {
                    anchors.verticalCenter: parent.verticalCenter; anchors.left: parent.left; anchors.leftMargin: 12
                    text: win.menuMode === "launcher" ? "Search apps..." : win.menuMode === "emoji" ? "Search emojis..." : win.menuMode === "clip" ? "Search clipboard..." : win.menuMode === "screenshot" ? "Screenshot..." : win.menuMode === "shot_confirm" ? "Confirm Screenshot..." : win.menuMode === "shot_dir" ? "Type or pick save folder..." : "Power Menu..."
                    color: "#7f849c"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 13
                    visible: searchBox.text === ""
                }
                TextInput {
                    id: searchBox; anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
                    verticalAlignment: TextInput.AlignVCenter; color: "#ffffff"; clip: true
                    font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 13
                    onTextChanged: win.applyFilter(text)
                    onAccepted: win.runSelection(win.filteredItems[list.currentIndex])
                    Keys.onEscapePressed: win.closeRequested()
                    Keys.onUpPressed: list.decrementCurrentIndex()
                    Keys.onDownPressed: list.incrementCurrentIndex()
                    Keys.onReturnPressed: win.runSelection(win.filteredItems[list.currentIndex])
                    Keys.onEnterPressed: win.runSelection(win.filteredItems[list.currentIndex])
                }
            }
            ListView {
                id: list; width: parent.width; height: parent.height - 48; clip: true
                model: win.filteredItems; currentIndex: 0; highlightMoveDuration: 80; interactive: false
                delegate: Rectangle {
                    id: rowRoot
                    width: list.width; height: 34; radius: 8
                    color: rowRoot.ListView.isCurrentItem ? "#ffffff" : "transparent"
                    Behavior on color { ColorAnimation { duration: 100 } }
                    Image {
                        id: rowIcon
                        property string resolvedSrc: win.menuMode === "launcher" ? win.resolveIcon(modelData.icon) : ""

    visible: resolvedSrc !== "" && status === Image.Ready
                        anchors.verticalCenter: parent.verticalCenter; anchors.left: parent.left; anchors.leftMargin: 10
                        width: 18; height: 18
                        source: resolvedSrc
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: rowIcon.visible ? rowIcon.right : parent.left
                        anchors.leftMargin: rowIcon.visible ? 10 : 12
                        anchors.right: parent.right; anchors.rightMargin: 12
                        elide: Text.ElideRight; text: modelData.label
                        color: rowRoot.ListView.isCurrentItem ? "#08080c" : "#cdd6f4"
                        font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 13; font.bold: rowRoot.ListView.isCurrentItem
                    }
                    MouseArea {
                        anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onEntered: list.currentIndex = index
                        onClicked: win.runSelection(win.filteredItems[index])
                    }
                }
            }
        }
    }
}




