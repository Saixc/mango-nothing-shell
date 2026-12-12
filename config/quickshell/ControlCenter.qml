import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Services.Pipewire
import Quickshell.Services.Mpris

PanelWindow {
    id: cc
    property bool open: false
    property bool dnd: false
    property color accentColor: "#f4f4f6"
    property color glassColor: "#bd0a0a0e"
    signal closeRequested()

    // 100% Native PipeWire Audio
    PwObjectTracker { objects: [ Pipewire.defaultAudioSink ] }
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property int volPct: (sink && sink.audio) ? Math.round(sink.audio.volume * 100) : 0
    readonly property bool volMuted: (sink && sink.audio) ? sink.audio.muted : false

    // 100% Native MPRIS Media + Live Album Art
    readonly property var activePlayer: Mpris.players.values.length > 0 ? Mpris.players.values[0] : null
    readonly property bool isPlaying: activePlayer ? activePlayer.isPlaying : false
    readonly property string mediaTitle: (activePlayer && activePlayer.trackTitle) ? activePlayer.trackTitle : "Not Playing"
    readonly property string mediaArtist: (activePlayer && activePlayer.trackArtist) ? activePlayer.trackArtist : ""
    readonly property string mediaArt: (activePlayer && activePlayer.trackArtUrl) ? activePlayer.trackArtUrl : ""

    property bool wifiOn: true
    property string wifiName: "Wi-Fi"
    property bool hotspotOn: false
    property bool btOn: false
    property bool nightLightOn: false
    property bool caffeineOn: false
    property int briPct: 100

    property string activeDrawer: "none"
    property string pendingSsid: ""
    property var wifiList: []
    property var btList: []
    property bool scanning: false
    property double toggleLockUntil: 0

    visible: open || popAnim.running
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    onOpenChanged: {
        if (open) {
            openPollDelay.restart()
        } else {
            openPollDelay.stop()
            activeDrawer = "none"
            pendingSsid = ""
        }
    }

    Timer { id: openPollDelay; interval: 220; onTriggered: statePoll.running = true }
    Timer {
        interval: 2500
        running: cc.open
        repeat: true
        onTriggered: if (!statePoll.running) statePoll.running = true
    }

    // Native sysfs backlight reader/writer (no brightnessctl needed!)
    Process {
        id: statePoll
        command: ["sh", "-c", "nmcli -t -f WIFI g 2>/dev/null; printf '|||'; nmcli -t -f ACTIVE,SSID dev wifi 2>/dev/null | grep ^yes | head -n1 | cut -d: -f2; printf '|||'; nmcli -t -f NAME con show --active 2>/dev/null | grep -x MangoHotspot; printf '|||'; bluetoothctl show 2>/dev/null | awk '/Powered:/{print $2}'; printf '|||'; B=$(ls -d /sys/class/backlight/* 2>/dev/null | head -n1); if [ -n \"$B\" ]; then awk -v c=$(cat \"$B/brightness\") -v m=$(cat \"$B/max_brightness\") 'BEGIN{print int((c/m)*100)}'; else echo 100; fi; printf '|||'; pgrep -x wlsunset >/dev/null && echo yes || echo no"]
        stdout: StdioCollector {
            onStreamFinished: {
                let p = this.text.split("|||")
                if (p.length >= 6) {
                    if (Date.now() > cc.toggleLockUntil) {
                        cc.wifiOn = (p[0].trim() === "enabled")
                        cc.btOn = (p[3].trim() === "yes")
                    }
                    cc.wifiName = p[1].trim() || "Wi-Fi"
                    cc.hotspotOn = (p[2].trim() === "MangoHotspot")
                    cc.briPct = parseInt(p[4].trim()) || 100
                    cc.nightLightOn = (p[5].trim() === "yes")
                }
            }
        }
    }

    Process {
        id: wifiScanProc
        command: ["sh", "-c", "nmcli -t -f IN-USE,SSID,SIGNAL,SECURITY dev wifi list --rescan auto 2>/dev/null | awk -F: '$2 != \"\" && !seen[$2]++ {print $1 \"|\" $2 \"|\" $3 \"|\" $4}' | head -n 6"]
        stdout: StdioCollector {
            onStreamFinished: {
                cc.scanning = false
                let lines = this.text.trim().split("\n").filter(l => l.length > 0)
                cc.wifiList = lines.map(l => {
                    let parts = l.split("|")
                    return { active: parts[0] === "*", ssid: parts[1] || "", signal: parts[2] || "", sec: parts[3] || "" }
                })
            }
        }
    }

    Process {
        id: btScanProc
        command: ["sh", "-c", "bluetoothctl devices 2>/dev/null | while read -r _ mac name; do conn=$(bluetoothctl info \"$mac\" 2>/dev/null | awk '/Connected:/{print $2}'); echo \"$conn|$mac|$name\"; done"]
        stdout: StdioCollector {
            onStreamFinished: {
                cc.scanning = false
                let lines = this.text.trim().split("\n").filter(l => l.length > 0)
                cc.btList = lines.map(l => {
                    let parts = l.split("|")
                    return { connected: parts[0] === "yes", mac: parts[1] || "", name: parts[2] || "Unknown" }
                })
            }
        }
    }

    function openWifiDrawer() {
        if (activeDrawer === "wifi") { activeDrawer = "none"; pendingSsid = ""; return }
        activeDrawer = "wifi"
        scanning = true
        wifiScanProc.running = true
    }

    function openBtDrawer() {
        if (activeDrawer === "bt") { activeDrawer = "none"; return }
        activeDrawer = "bt"
        scanning = true
        btScanProc.running = true
    }

    Item { anchors.fill: parent; focus: cc.open; Keys.onEscapePressed: cc.closeRequested(); MouseArea { anchors.fill: parent; onClicked: cc.closeRequested() } }

    Column {
        id: col
        width: 324
        spacing: 8
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.rightMargin: 12
        anchors.topMargin: cc.open ? 52 : 12
        opacity: cc.open ? 1.0 : 0.0
        scale: cc.open ? 1.0 : 0.94
        transformOrigin: Item.TopRight

        Behavior on anchors.topMargin { NumberAnimation { id: popAnim; duration: 240; easing.type: Easing.OutCubic } }
        Behavior on opacity { NumberAnimation { duration: 160 } }
        Behavior on scale { SpringAnimation { spring: 3.6; damping: 0.32 } }

        // Card 1: Connectivity & Quick Utilities
        Rectangle {
            width: parent.width
            height: topCardCol.implicitHeight + 24
            radius: 16
            color: cc.glassColor
            border.color: "#3cffffff"
            border.width: 1
            MouseArea { anchors.fill: parent }
            Column {
                id: topCardCol
                anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                anchors.margins: 12; spacing: 10

                Row {
                    width: parent.width
                    spacing: 8

                    // Wi-Fi Tile
                    Rectangle {
                        width: (parent.width - 16) / 3
                        height: 66
                        radius: 14
                        color: cc.wifiOn ? cc.accentColor : "#22ffffff"
                        border.color: cc.activeDrawer === "wifi" ? "#89b4fa" : "transparent"
                        border.width: 2

                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            cursorShape: Qt.PointingHandCursor
                            onClicked: (mouse) => {
                                if (mouse.button === Qt.RightButton) cc.openWifiDrawer()
                                else {
                                    cc.toggleLockUntil = Date.now() + 2500
                                    cc.wifiOn = !cc.wifiOn
                                    Quickshell.execDetached(["sh", "-c", "rfkill unblock wifi; nmcli radio wifi " + (cc.wifiOn ? "on" : "off")])
                                }
                            }
                        }

                        Column {
                            anchors.centerIn: parent
                            spacing: 4
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: cc.wifiOn ? "\uf1eb" : "\udb81\uddaa"
                                color: cc.wifiOn ? "#08080c" : "#cdd6f4"
                                font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 16
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: cc.hotspotOn ? "Hotspot" : (cc.wifiOn ? cc.wifiName : "Off")
                                color: cc.wifiOn ? "#08080c" : "#8890a8"
                                font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10; font.bold: true
                                elide: Text.ElideRight; width: 78; horizontalAlignment: Text.AlignHCenter
                            }
                        }

                        Rectangle {
                            width: 20; height: 20; radius: 6
                            anchors.top: parent.top; anchors.right: parent.right; anchors.margins: 4
                            color: cc.wifiOn ? "#18000000" : "#22ffffff"
                            Text {
                                anchors.centerIn: parent
                                text: cc.activeDrawer === "wifi" ? "\uf078" : "\uf054"
                                color: cc.wifiOn ? "#08080c" : "#cdd6f4"
                                font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 9
                            }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: cc.openWifiDrawer() }
                        }
                    }

// Bluetooth Tile
Rectangle {
width: (parent.width - 16) / 3
height: 66
radius: 14
color: cc.btOn ? cc.accentColor : "#22ffffff"
border.color: cc.activeDrawer === "bt" ? "#89b4fa" : "transparent"
border.width: 2
MouseArea {
anchors.fill: parent
acceptedButtons: Qt.LeftButton | Qt.RightButton
cursorShape: Qt.PointingHandCursor
onClicked: (mouse) => {
if (mouse.button === Qt.RightButton) cc.openBtDrawer()
else {
cc.toggleLockUntil = Date.now() + 2500
cc.btOn = !cc.btOn
Quickshell.execDetached(["sh", "-c", "rfkill unblock bluetooth; bluetoothctl power " + (cc.btOn ? "on" : "off")])
}
}
}
Column {
anchors.centerIn: parent
spacing: 4
Text {
anchors.horizontalCenter: parent.horizontalCenter
text: cc.btOn ? "\uf293" : "\udb80\udcb2"
color: cc.btOn ? "#08080c" : "#cdd6f4"
font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 16
}
Text {
anchors.horizontalCenter: parent.horizontalCenter
text: cc.btOn ? "Bluetooth" : "Off"
color: cc.btOn ? "#08080c" : "#8890a8"
font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10; font.bold: true
}
}
Rectangle {
width: 20; height: 20; radius: 6
anchors.top: parent.top; anchors.right: parent.right; anchors.margins: 4
color: cc.btOn ? "#18000000" : "#22ffffff"
Text {
anchors.centerIn: parent
text: cc.activeDrawer === "bt" ? "\uf078" : "\uf054"
color: cc.btOn ? "#08080c" : "#cdd6f4"
font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 9
}
MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: cc.openBtDrawer() }
}
}
// DND Tile
Rectangle {
width: (parent.width - 16) / 3
height: 66
radius: 14
color: cc.dnd ? cc.accentColor : "#22ffffff"
Column {
anchors.centerIn: parent
spacing: 4
Text {
anchors.horizontalCenter: parent.horizontalCenter
text: cc.dnd ? "\uf1f6" : "\uf0f3"
color: cc.dnd ? "#08080c" : "#cdd6f4"
font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 16
}
Text {
anchors.horizontalCenter: parent.horizontalCenter
text: cc.dnd ? "Silent" : "Alerts"
color: cc.dnd ? "#08080c" : "#8890a8"
font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10; font.bold: true
}
}
MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: cc.dnd = !cc.dnd }
}
}
// Expandable Wi-Fi Drawer
Rectangle {
visible: cc.activeDrawer === "wifi"
width: parent.width
height: wifiDrawerCol.implicitHeight + 18
radius: 14
color: root.pal.surfaceContainer
Column {
id: wifiDrawerCol
anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
anchors.margins: 9; spacing: 6
Row {
width: parent.width; spacing: 6
Rectangle {
width: (parent.width - 6) / 2; height: 28; radius: 8
color: cc.hotspotOn ? cc.accentColor : "#22ffffff"
Text {
anchors.centerIn: parent
text: cc.hotspotOn ? "\uf012 Hotspot On" : "\uf012 Start Hotspot"
color: cc.hotspotOn ? "#08080c" : "#cdd6f4"
font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10; font.bold: true
}
MouseArea {
anchors.fill: parent; cursorShape: Qt.PointingHandCursor
onClicked: {
if (cc.hotspotOn) {
Quickshell.execDetached(["nmcli", "con", "down", "MangoHotspot"])
cc.hotspotOn = false
} else {
                                            Quickshell.execDetached(["sh", "-c", 'IFACE=$(nmcli -t -f DEVICE,TYPE dev | awk -F: "\$2==\"wifi\"{print \$1; exit}"); [ -n "$IFACE" ] && nmcli dev wifi hotspot ifname "$IFACE" ssid MangoHotspot password 12345678'])
cc.hotspotOn = true
}
}
}
}
Rectangle {
width: (parent.width - 6) / 2; height: 28; radius: 8
color: root.pal.surfaceContainer
Text {
anchors.centerIn: parent
text: cc.scanning ? "Scanning..." : "\uf021 Refresh Wi-Fi"
color: root.pal.onSurface
font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10; font.bold: true
}
MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { cc.scanning = true; wifiScanProc.running = true } }
}
}
Rectangle {
visible: cc.pendingSsid !== ""
width: parent.width; height: 32; radius: 8
color: "#28ffffff"
Row {
anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 6; spacing: 6
TextInput {
id: wifiPassInput
width: parent.width - 54; height: parent.height
verticalAlignment: TextInput.AlignVCenter
color: root.pal.onSurface; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 11
echoMode: TextInput.Password
focus: cc.pendingSsid !== ""
onAccepted: {
Quickshell.execDetached(["nmcli", "dev", "wifi", "connect", cc.pendingSsid, "password", text])
cc.wifiName = cc.pendingSsid; cc.pendingSsid = ""; text = ""
}
}
Rectangle {
width: 46; height: 22; radius: 6; anchors.verticalCenter: parent.verticalCenter; color: root.pal.onSurface
Text { anchors.centerIn: parent; text: "Join"; color: "#08080c"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10; font.bold: true }
MouseArea {
anchors.fill: parent; cursorShape: Qt.PointingHandCursor
onClicked: {
Quickshell.execDetached(["nmcli", "dev", "wifi", "connect", cc.pendingSsid, "password", wifiPassInput.text])
cc.wifiName = cc.pendingSsid; cc.pendingSsid = ""; wifiPassInput.text = ""
}
}
}
}
}
Text {
visible: cc.wifiList.length === 0 && !cc.scanning
text: "No Wi-Fi networks found"
color: root.pal.onSurfaceMuted; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10
}
Repeater {
model: cc.wifiList
delegate: Rectangle {
width: wifiDrawerCol.width; height: 28; radius: 8
color: modelData.active ? cc.accentColor : "#1cffffff"
Text {
anchors.left: parent.left; anchors.leftMargin: 10; anchors.verticalCenter: parent.verticalCenter
text: (modelData.active ? "\uf00c " : (modelData.sec !== "" ? "\uf023 " : "\uf1eb ")) + modelData.ssid
color: modelData.active ? "#08080c" : "#cdd6f4"
font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 11; font.bold: modelData.active
elide: Text.ElideRight; width: parent.width - 55
}
Text {
anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
text: modelData.signal + "%"
color: modelData.active ? "#08080c" : "#8890a8"
font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10
}
MouseArea {
anchors.fill: parent; cursorShape: Qt.PointingHandCursor
onClicked: {
if (modelData.sec !== "" && !modelData.active) {
cc.pendingSsid = modelData.ssid; wifiPassInput.forceActiveFocus()
} else {
Quickshell.execDetached(["nmcli", "dev", "wifi", "connect", modelData.ssid]); cc.wifiName = modelData.ssid
}
}
}
}
}
}
}
// Expandable Bluetooth Drawer
Rectangle {
visible: cc.activeDrawer === "bt"
width: parent.width
height: btDrawerCol.implicitHeight + 18
radius: 14
color: root.pal.surfaceContainer
Column {
id: btDrawerCol
anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
anchors.margins: 9; spacing: 6
Rectangle {
width: parent.width; height: 28; radius: 8; color: root.pal.surfaceContainer
Text {
anchors.centerIn: parent
text: cc.scanning ? "Scanning devices..." : "\uf293 Scan Bluetooth Devices"
color: root.pal.onSurface; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10; font.bold: true
}
MouseArea {
anchors.fill: parent; cursorShape: Qt.PointingHandCursor
onClicked: {
cc.scanning = true
Quickshell.execDetached(["sh", "-c", "rfkill unblock bluetooth; bluetoothctl power on; bluetoothctl --timeout 6 scan on"])
btScanProc.running = true
}
}
}
Text {
visible: cc.btList.length === 0 && !cc.scanning
text: "No paired/found devices yet"
color: root.pal.onSurfaceMuted; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10
}
Repeater {
model: cc.btList
delegate: Rectangle {
width: btDrawerCol.width; height: 28; radius: 8
color: modelData.connected ? cc.accentColor : "#1cffffff"
Text {
anchors.left: parent.left; anchors.leftMargin: 10; anchors.verticalCenter: parent.verticalCenter
text: (modelData.connected ? "\uf00c " : "\uf294 ") + modelData.name
color: modelData.connected ? "#08080c" : "#cdd6f4"
font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 11; font.bold: modelData.connected
elide: Text.ElideRight; width: parent.width - 75
}
Text {
anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter
text: modelData.connected ? "Connected" : "Pair"
color: modelData.connected ? "#08080c" : "#8890a8"
font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10
}
MouseArea {
anchors.fill: parent; cursorShape: Qt.PointingHandCursor
onClicked: {
if (modelData.connected) Quickshell.execDetached(["bluetoothctl", "disconnect", modelData.mac])
else Quickshell.execDetached(["sh", "-c", "bluetoothctl pair " + modelData.mac + "; bluetoothctl trust " + modelData.mac + "; bluetoothctl connect " + modelData.mac])
btScanProc.running = true
}
}
}
}
}
}
// Quick Utility Row: Night Light, Screenshot, Caffeine, Wallpaper
Row {
width: parent.width
spacing: 8
Rectangle {
width: (parent.width - 24) / 4; height: 38; radius: 11
color: cc.nightLightOn ? cc.accentColor : "#1effffff"
Text { anchors.centerIn: parent; text: "\uf186"; color: cc.nightLightOn ? "#08080c" : "#cdd6f4"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 14 }
MouseArea {
anchors.fill: parent; cursorShape: Qt.PointingHandCursor
onClicked: { cc.nightLightOn = !cc.nightLightOn; Quickshell.execDetached(["sh", "-c", cc.nightLightOn ? "wlsunset -t 4200 -T 6500 &" : "pkill wlsunset"]) }
}
}
Rectangle {
width: (parent.width - 24) / 4; height: 38; radius: 11; color: root.pal.surfaceContainer
Text { anchors.centerIn: parent; text: "\uf030"; color: root.pal.onSurface; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 14 }
MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { cc.closeRequested(); Quickshell.execDetached(["qs", "ipc", "call", "shell", "openScreenshot"]) } }
}
Rectangle {
width: (parent.width - 24) / 4; height: 38; radius: 11
color: cc.caffeineOn ? cc.accentColor : "#1effffff"
Text { anchors.centerIn: parent; text: "\uf0f4"; color: cc.caffeineOn ? "#08080c" : "#cdd6f4"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 14 }
MouseArea {
anchors.fill: parent; cursorShape: Qt.PointingHandCursor
onClicked: { cc.caffeineOn = !cc.caffeineOn; Quickshell.execDetached(["sh", "-c", cc.caffeineOn ? "systemd-inhibit --what=idle --who=Quickshell --why=Caffeine sleep infinity &" : "pkill -f 'systemd-inhibit.*Quickshell'"]) }
}
}
Rectangle {
width: (parent.width - 24) / 4; height: 38; radius: 11; color: root.pal.surfaceContainer
Text { anchors.centerIn: parent; text: "\uf03e"; color: root.pal.onSurface; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 14 }
MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { cc.closeRequested(); Quickshell.execDetached(["sh", "-c", "sleep 0.2 && qs ipc call shell openWallpaper"]) } }
}
}
}
}
// Card 2: Native PipeWire Volume & Sysfs Brightness Sliders
Rectangle {
width: parent.width
height: sliderCol.implicitHeight + 24
radius: 16
color: cc.glassColor
border.color: "#3cffffff"
border.width: 1
transform: Translate { y: cc.open ? 0 : -14; Behavior on y { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } } }
MouseArea { anchors.fill: parent }
Column {
id: sliderCol
anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
anchors.margins: 12; spacing: 10
// 100% Native PipeWire Volume Slider
Rectangle {
width: parent.width; height: 42; radius: 12; color: root.pal.surfaceContainer
Rectangle {
width: cc.volMuted ? 36 : Math.max(36, parent.width * Math.min(100, Math.max(0, cc.volPct)) / 100)
height: parent.height; radius: 12; color: cc.accentColor
}
Text {
anchors.left: parent.left; anchors.leftMargin: 12; anchors.verticalCenter: parent.verticalCenter
text: (cc.volMuted || cc.volPct === 0) ? "\uf026" : "\uf028"
color: (!cc.volMuted && cc.volPct > 15) ? "#08080c" : "#ffffff"
font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 15
}
Text {
anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter
text: cc.volMuted ? "MUTE" : cc.volPct + "%"
color: (!cc.volMuted && cc.volPct > 85) ? "#08080c" : "#cdd6f4"
font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 11; font.bold: true
}
MouseArea {
anchors.fill: parent; cursorShape: Qt.PointingHandCursor
function setVol(mx) {
if (cc.sink && cc.sink.audio) {
cc.sink.audio.muted = false
cc.sink.audio.volume = Math.max(0, Math.min(1, mx / width))
}
}
onPressed: (e) => setVol(e.x)
onPositionChanged: (e) => { if (pressed) setVol(e.x) }
}
}
// Native sysfs Backlight Slider (no brightnessctl dependency!)
Rectangle {
width: parent.width; height: 42; radius: 12; color: root.pal.surfaceContainer
Rectangle {
width: Math.max(36, parent.width * Math.min(100, Math.max(5, cc.briPct)) / 100)
height: parent.height; radius: 12; color: cc.accentColor
}
Text {
anchors.left: parent.left; anchors.leftMargin: 12; anchors.verticalCenter: parent.verticalCenter
text: "\uf185"
color: cc.briPct > 15 ? "#08080c" : "#ffffff"
font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 15
}
Text {
anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter
text: cc.briPct + "%"
color: cc.briPct > 85 ? "#08080c" : "#cdd6f4"
font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 11; font.bold: true
}
MouseArea {
anchors.fill: parent; cursorShape: Qt.PointingHandCursor
function setBri(mx) {
let pct = Math.round(Math.max(5, Math.min(100, (mx / width) * 100)))
cc.briPct = pct
0
}
onPressed: (e) => setBri(e.x)
onPositionChanged: (e) => { if (pressed) setBri(e.x) }
}
}
}
}
// Card 3: 100% Native MPRIS Media Card with Live Album Cover Art
Rectangle {
width: parent.width
height: 68
radius: 16
color: cc.glassColor
border.color: "#3cffffff"
border.width: 1
transform: Translate { y: cc.open ? 0 : -26; Behavior on y { NumberAnimation { duration: 320; easing.type: Easing.OutCubic } } }
MouseArea { anchors.fill: parent }
Row {
anchors.fill: parent
anchors.margins: 12
spacing: 11
Rectangle {
width: 44; height: 44; radius: 11
color: root.pal.surfaceContainer; clip: true
anchors.verticalCenter: parent.verticalCenter
Image {
id: artImg
anchors.fill: parent
fillMode: Image.PreserveAspectCrop
source: cc.mediaArt
visible: cc.mediaArt !== "" && status === Image.Ready
asynchronous: true
}
Text {
anchors.centerIn: parent
visible: !artImg.visible
text: "\uf001"
color: root.pal.onSurface
font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 15
}
}
Column {
anchors.verticalCenter: parent.verticalCenter
width: parent.width - 146
spacing: 3
Text {
text: cc.mediaTitle
color: root.pal.onSurface
font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12; font.bold: true
elide: Text.ElideRight; width: parent.width
}
Text {
visible: cc.mediaArtist !== ""
text: cc.mediaArtist
color: root.pal.onSurfaceMuted
font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10
elide: Text.ElideRight; width: parent.width
}
}
Row {
anchors.verticalCenter: parent.verticalCenter
spacing: 11
Text {
anchors.verticalCenter: parent.verticalCenter
text: "\uf048"
color: (cc.activePlayer && cc.activePlayer.canGoPrevious) ? "#cdd6f4" : "#585b70"
font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 14
MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: if (cc.activePlayer) cc.activePlayer.previous() }
}
Text {
anchors.verticalCenter: parent.verticalCenter
text: cc.isPlaying ? "\uf04c" : "\uf04b"
color: root.pal.onSurface
font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 16
MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: if (cc.activePlayer) cc.activePlayer.togglePlaying() }
}
Text {
anchors.verticalCenter: parent.verticalCenter
text: "\uf051"
color: (cc.activePlayer && cc.activePlayer.canGoNext) ? "#cdd6f4" : "#585b70"
font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 14
MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: if (cc.activePlayer) cc.activePlayer.next() }
}
}
}
}
}
}

