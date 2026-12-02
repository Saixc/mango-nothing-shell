import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Io

PanelWindow {
    id: cc
    property bool open: false
    property bool dnd: false
    signal closeRequested()

    property bool wifiOn: true
    property string wifiName: "Wi-Fi"
    property bool hotspotOn: false
    property bool btOn: false
    property bool nightLightOn: false
    property bool caffeineOn: false
    property int volPct: 100
    property int briPct: 100
    property string mediaTitle: "Not Playing"
    property string mediaArtist: ""
    property bool isPlaying: false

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

    Timer { id: openPollDelay; interval: 260; onTriggered: statePoll.running = true }
    Timer {
        interval: 2500
        running: cc.open
        repeat: true
        onTriggered: {
            if (!statePoll.running) statePoll.running = true
        }
    }

    Process {
        id: statePoll
        command: ["sh", "-c", "nmcli -t -f WIFI g; printf '|||'; nmcli -t -f ACTIVE,SSID dev wifi | grep ^yes | head -n1 | cut -d: -f2; printf '|||'; nmcli -t -f NAME con show --active | grep -x Hotspot; printf '|||'; bluetoothctl show 2>/dev/null | awk '/Powered:/{print $2}'; printf '|||'; wpctl get-volume @DEFAULT_AUDIO_SINK@ | awk '{print int($2*100)}'; printf '|||'; brightnessctl -m 2>/dev/null | cut -d, -f4 | tr -d %; printf '|||'; playerctl -a status 2>/dev/null | grep -m1 Playing || playerctl status 2>/dev/null; printf '|||'; playerctl metadata title 2>/dev/null; printf '|||'; playerctl metadata artist 2>/dev/null; printf '|||'; pgrep -x wlsunset >/dev/null && echo yes || echo no"]
        stdout: StdioCollector {
            onStreamFinished: {
                let p = this.text.split("|||")
                if (p.length >= 10) {
                    if (Date.now() > cc.toggleLockUntil) {
                        cc.wifiOn = (p[0].trim() === "enabled")
                        cc.btOn = (p[3].trim() === "yes")
                    }
                    cc.wifiName = p[1].trim() || "Wi-Fi"
                    cc.hotspotOn = (p[2].trim() === "Hotspot")
                    cc.volPct = parseInt(p[4].trim()) || 0
                    cc.briPct = parseInt(p[5].trim()) || 100
                    cc.isPlaying = (p[6].trim() === "Playing")
                    cc.mediaTitle = p[7].trim() || "Not Playing"
                    cc.mediaArtist = p[8].trim() || ""
                    cc.nightLightOn = (p[9].trim() === "yes")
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

// Morphing Control Center anchored directly beneath top-right pill
Column {
    id: col
    width: 320
    spacing: 8
    anchors.top: parent.top
    anchors.right: parent.right
    anchors.rightMargin: 12
    anchors.topMargin: cc.open ? 50 : 12
    opacity: cc.open ? 1.0 : 0.0
    scale: cc.open ? 1.0 : 0.94
    transformOrigin: Item.TopRight

    Behavior on anchors.topMargin { NumberAnimation { id: popAnim; duration: 240; easing.type: Easing.OutCubic } }
    Behavior on opacity { NumberAnimation { duration: 160 } }
    Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
Rectangle {
        width: parent.width
        height: topCardCol.implicitHeight + 24
        radius: 16
        color: "#940b0b12"
        border.color: "#44ffffff"
        border.width: 1
        MouseArea { anchors.fill: parent }
        Column {
            id: topCardCol
            anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
            anchors.margins: 12; spacing: 10
            // Top 3 Tiles: Wi-Fi, Bluetooth, Alerts
Row {
width: parent.width
spacing: 8

Rectangle {
width: (parent.width - 16) / 3
height: 66
radius: 14
color: cc.wifiOn ? "#ffffff" : "#22ffffff"
border.color: cc.activeDrawer === "wifi" ? "#89b4fa" : "transparent"
border.width: 2

MouseArea {
anchors.fill: parent
acceptedButtons: Qt.LeftButton | Qt.RightButton
cursorShape: Qt.PointingHandCursor
onClicked: (mouse) => {
if (mouse.button === Qt.RightButton) {
cc.openWifiDrawer()
} else {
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
font.family: "JetBrainsMono Nerd Font"
font.pixelSize: 16
}
Text {
anchors.horizontalCenter: parent.horizontalCenter
text: cc.hotspotOn ? "Hotspot" : (cc.wifiOn ? cc.wifiName : "Off")
color: cc.wifiOn ? "#08080c" : "#8890a8"
font.family: "JetBrainsMono Nerd Font"
font.pixelSize: 10
font.bold: true
elide: Text.ElideRight
width: 78
horizontalAlignment: Text.AlignHCenter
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
font.family: "JetBrainsMono Nerd Font"
font.pixelSize: 9
}
MouseArea {
anchors.fill: parent
cursorShape: Qt.PointingHandCursor
onClicked: cc.openWifiDrawer()
}
}
}

Rectangle {
width: (parent.width - 16) / 3
height: 66
radius: 14
color: cc.btOn ? "#ffffff" : "#22ffffff"
border.color: cc.activeDrawer === "bt" ? "#89b4fa" : "transparent"
border.width: 2

MouseArea {
anchors.fill: parent
acceptedButtons: Qt.LeftButton | Qt.RightButton
cursorShape: Qt.PointingHandCursor
onClicked: (mouse) => {
if (mouse.button === Qt.RightButton) {
cc.openBtDrawer()
} else {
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
font.family: "JetBrainsMono Nerd Font"
font.pixelSize: 16
}
Text {
anchors.horizontalCenter: parent.horizontalCenter
text: cc.btOn ? "Bluetooth" : "Off"
color: cc.btOn ? "#08080c" : "#8890a8"
font.family: "JetBrainsMono Nerd Font"
font.pixelSize: 10
font.bold: true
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
font.family: "JetBrainsMono Nerd Font"
font.pixelSize: 9
}
MouseArea {
anchors.fill: parent
cursorShape: Qt.PointingHandCursor
onClicked: cc.openBtDrawer()
}
}
}
Rectangle {
width: (parent.width - 16) / 3
height: 66
radius: 14
color: cc.dnd ? "#ffffff" : "#22ffffff"
Column {
anchors.centerIn: parent
spacing: 4
Text {
anchors.horizontalCenter: parent.horizontalCenter
text: cc.dnd ? "\uf1f6" : "\uf0f3"
color: cc.dnd ? "#08080c" : "#cdd6f4"
font.family: "JetBrainsMono Nerd Font"
font.pixelSize: 16
}
Text {
anchors.horizontalCenter: parent.horizontalCenter
text: cc.dnd ? "Silent" : "Alerts"
color: cc.dnd ? "#08080c" : "#8890a8"
font.family: "JetBrainsMono Nerd Font"
font.pixelSize: 10
font.bold: true
}
}
MouseArea {
anchors.fill: parent
cursorShape: Qt.PointingHandCursor
onClicked: cc.dnd = !cc.dnd
}
}
}
// Expandable Wi-Fi & Hotspot Drawer
Rectangle {
visible: cc.activeDrawer === "wifi"
width: parent.width
height: wifiDrawerCol.implicitHeight + 18
radius: 14
color: "#1effffff"
Column {
id: wifiDrawerCol
anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
anchors.margins: 9
spacing: 6
Row {
width: parent.width
spacing: 6
Rectangle {
width: (parent.width - 6) / 2; height: 28; radius: 8
color: cc.hotspotOn ? "#ffffff" : "#22ffffff"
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
Quickshell.execDetached(["nmcli", "con", "down", "Hotspot"])
cc.hotspotOn = false
} else {
Quickshell.execDetached(["sh", "-c", "nmcli dev wifi hotspot ifname wlp0s20f3 ssid ArchHotspot password 12345678"])
cc.hotspotOn = true
}
}
}
}
Rectangle {
width: (parent.width - 6) / 2; height: 28; radius: 8
color: "#22ffffff"
Text {
anchors.centerIn: parent
text: cc.scanning ? "Scanning..." : "\uf021 Refresh Wi-Fi"
color: "#cdd6f4"
font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10; font.bold: true
}
MouseArea {
anchors.fill: parent; cursorShape: Qt.PointingHandCursor
onClicked: { cc.scanning = true; wifiScanProc.running = true }
}
}
}
// Inline Password Box for Secured Wi-Fi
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
color: "#ffffff"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 11
echoMode: TextInput.Password
focus: cc.pendingSsid !== ""
onAccepted: {
Quickshell.execDetached(["nmcli", "dev", "wifi", "connect", cc.pendingSsid, "password", text])
cc.wifiName = cc.pendingSsid
cc.pendingSsid = ""
text = ""
}
}
Rectangle {
width: 46; height: 22; radius: 6; anchors.verticalCenter: parent.verticalCenter
color: "#ffffff"
Text { anchors.centerIn: parent; text: "Join"; color: "#08080c"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10; font.bold: true }
MouseArea {
anchors.fill: parent; cursorShape: Qt.PointingHandCursor
onClicked: {
Quickshell.execDetached(["nmcli", "dev", "wifi", "connect", cc.pendingSsid, "password", wifiPassInput.text])
cc.wifiName = cc.pendingSsid
cc.pendingSsid = ""
wifiPassInput.text = ""
}
}
}
}
}
Text {
visible: cc.wifiList.length === 0 && !cc.scanning
text: "No Wi-Fi networks found"
color: "#8890a8"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10
}
Repeater {
model: cc.wifiList
delegate: Rectangle {
width: wifiDrawerCol.width; height: 28; radius: 8
color: modelData.active ? "#ffffff" : "#1cffffff"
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
cc.pendingSsid = modelData.ssid
wifiPassInput.forceActiveFocus()
} else {
Quickshell.execDetached(["nmcli", "dev", "wifi", "connect", modelData.ssid])
cc.wifiName = modelData.ssid
}
}
}
}
}
}
}
// Expandable Bluetooth Devices Drawer
Rectangle {
visible: cc.activeDrawer === "bt"
width: parent.width
height: btDrawerCol.implicitHeight + 18
radius: 14
color: "#1effffff"
Column {
id: btDrawerCol
anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
anchors.margins: 9
spacing: 6
Rectangle {
width: parent.width; height: 28; radius: 8
color: "#22ffffff"
Text {
anchors.centerIn: parent
text: cc.scanning ? "Scanning devices..." : "\uf293 Scan Bluetooth Devices"
color: "#cdd6f4"
font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10; font.bold: true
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
color: "#8890a8"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10
}
Repeater {
model: cc.btList
delegate: Rectangle {
width: btDrawerCol.width; height: 28; radius: 8
color: modelData.connected ? "#ffffff" : "#1cffffff"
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
if (modelData.connected) {
Quickshell.execDetached(["bluetoothctl", "disconnect", modelData.mac])
} else {
Quickshell.execDetached(["sh", "-c", "bluetoothctl pair " + modelData.mac + "; bluetoothctl trust " + modelData.mac + "; bluetoothctl connect " + modelData.mac])
}
btScanProc.running = true
}
}
}
}
}
}
// Quick Utility Row: Night Light, Screenshot, Caffeine, Color Picker
Row {
width: parent.width
spacing: 8
// Night Light
Rectangle {
width: (parent.width - 24) / 4; height: 38; radius: 11
color: cc.nightLightOn ? "#ffffff" : "#1effffff"
Text {
anchors.centerIn: parent
text: "\uf186"
color: cc.nightLightOn ? "#08080c" : "#cdd6f4"
font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 14
}
MouseArea {
anchors.fill: parent; cursorShape: Qt.PointingHandCursor
onClicked: {
cc.nightLightOn = !cc.nightLightOn
Quickshell.execDetached(["sh", "-c", cc.nightLightOn ? "wlsunset -t 4200 -T 6500 &" : "pkill wlsunset"])
}
}
}
// Screenshot Area Snip
Rectangle {
width: (parent.width - 24) / 4; height: 38; radius: 11
color: "#1effffff"
Text {
anchors.centerIn: parent
text: "\uf030"
color: "#cdd6f4"
font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 14
}
MouseArea {
anchors.fill: parent; cursorShape: Qt.PointingHandCursor
onClicked: {
cc.closeRequested()
Quickshell.execDetached(["qs", "ipc", "call", "shell", "openScreenshot"])
}
}
}
// Keep Awake (Caffeine)
Rectangle {
width: (parent.width - 24) / 4; height: 38; radius: 11
color: cc.caffeineOn ? "#ffffff" : "#1effffff"
Text {
anchors.centerIn: parent
text: "\uf0f4"
color: cc.caffeineOn ? "#08080c" : "#cdd6f4"
font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 14
}
MouseArea {
anchors.fill: parent; cursorShape: Qt.PointingHandCursor
onClicked: {
cc.caffeineOn = !cc.caffeineOn
Quickshell.execDetached(["sh", "-c", cc.caffeineOn ? "systemd-inhibit --what=idle --who=Quickshell --why=Caffeine sleep infinity &" : "pkill -f 'systemd-inhibit.*Quickshell'"])
}
}
}
// Color Picker
Rectangle {
width: (parent.width - 24) / 4; height: 38; radius: 11
color: "#1effffff"
Text {
anchors.centerIn: parent
text: "\"
color: "#cdd6f4"
font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 14
}
MouseArea {
anchors.fill: parent; cursorShape: Qt.PointingHandCursor
onClicked: {
cc.closeRequested()
Quickshell.execDetached(["sh", "-c", "sleep 0.2 && qs ipc call shell openWallpaper"])
}
}
}
}
        }
    }

    // Card 2: Separated Sliders Card
    Rectangle {
        width: parent.width
        height: sliderCol.implicitHeight + 24
        radius: 16
        color: "#940b0b12"
        border.color: "#44ffffff"
        border.width: 1
        transform: Translate { y: cc.open ? 0 : -14; Behavior on y { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } } }
        MouseArea { anchors.fill: parent }
        Column {
            id: sliderCol
            anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
            anchors.margins: 12; spacing: 10
            // Volume Slider
Rectangle {
width: parent.width
height: 42
radius: 12
color: "#1cffffff"
Rectangle {
width: Math.max(36, parent.width * Math.min(100, Math.max(0, cc.volPct)) / 100)
height: parent.height
radius: 12
color: "#ffffff"
}
Text {
anchors.left: parent.left
anchors.leftMargin: 12
anchors.verticalCenter: parent.verticalCenter
text: cc.volPct === 0 ? "\uf026" : "\uf028"
color: cc.volPct > 15 ? "#08080c" : "#ffffff"
font.family: "JetBrainsMono Nerd Font"
font.pixelSize: 15
}
Text {
anchors.right: parent.right
anchors.rightMargin: 12
anchors.verticalCenter: parent.verticalCenter
text: cc.volPct + "%"
color: cc.volPct > 85 ? "#08080c" : "#cdd6f4"
font.family: "JetBrainsMono Nerd Font"
font.pixelSize: 11
font.bold: true
}
MouseArea {
anchors.fill: parent
cursorShape: Qt.PointingHandCursor
function setVol(mx) {
let pct = Math.round(Math.max(0, Math.min(100, (mx / width) * 100)))
cc.volPct = pct
Quickshell.execDetached(["wpctl", "set-volume", "@DEFAULT_AUDIO_SINK@", pct + "%"])
}
onPressed: (e) => setVol(e.x)
onPositionChanged: (e) => { if (pressed) setVol(e.x) }
}
}
// Brightness Slider
Rectangle {
width: parent.width
height: 42
radius: 12
color: "#1cffffff"
Rectangle {
width: Math.max(36, parent.width * Math.min(100, Math.max(5, cc.briPct)) / 100)
height: parent.height
radius: 12
color: "#ffffff"
}
Text {
anchors.left: parent.left
anchors.leftMargin: 12
anchors.verticalCenter: parent.verticalCenter
text: "\uf185"
color: cc.briPct > 15 ? "#08080c" : "#ffffff"
font.family: "JetBrainsMono Nerd Font"
font.pixelSize: 15
}
Text {
anchors.right: parent.right
anchors.rightMargin: 12
anchors.verticalCenter: parent.verticalCenter
text: cc.briPct + "%"
color: cc.briPct > 85 ? "#08080c" : "#cdd6f4"
font.family: "JetBrainsMono Nerd Font"
font.pixelSize: 11
font.bold: true
}
MouseArea {
anchors.fill: parent
cursorShape: Qt.PointingHandCursor
function setBri(mx) {
let pct = Math.round(Math.max(5, Math.min(100, (mx / width) * 100)))
cc.briPct = pct
Quickshell.execDetached(["brightnessctl", "set", pct + "%"])
}
onPressed: (e) => setBri(e.x)
onPositionChanged: (e) => { if (pressed) setBri(e.x) }
}
}
        }
    }

    // Card 3: Separated Media Card
    Rectangle {
        width: parent.width
        height: 62
        radius: 16
        color: "#940b0b12"
        border.color: "#44ffffff"
        border.width: 1
        transform: Translate { y: cc.open ? 0 : -26; Behavior on y { NumberAnimation { duration: 320; easing.type: Easing.OutCubic } } }
        MouseArea { anchors.fill: parent }
        // Now Playing Media Card
Rectangle {
width: parent.width
height: 54
radius: 14
color: "#1cffffff"
Row {
anchors.fill: parent
anchors.margins: 10
spacing: 10
Rectangle {
width: 34
height: 34
radius: 10
color: "#22ffffff"
anchors.verticalCenter: parent.verticalCenter
Text {
anchors.centerIn: parent
text: "\uf001"
color: "#ffffff"
font.family: "JetBrainsMono Nerd Font"
font.pixelSize: 14
}
}
Column {
anchors.verticalCenter: parent.verticalCenter
width: parent.width - 150
spacing: 2
Text {
text: cc.mediaTitle
color: "#ffffff"
font.family: "JetBrainsMono Nerd Font"
font.pixelSize: 11
font.bold: true
elide: Text.ElideRight
width: parent.width
}
Text {
visible: cc.mediaArtist !== ""
text: cc.mediaArtist
color: "#8890a8"
font.family: "JetBrainsMono Nerd Font"
font.pixelSize: 10
elide: Text.ElideRight
width: parent.width
}
}
Row {
anchors.verticalCenter: parent.verticalCenter
spacing: 10
Text {
anchors.verticalCenter: parent.verticalCenter
text: ""
color: "#cdd6f4"
font.family: "JetBrainsMono Nerd Font"
font.pixelSize: 14
MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { Quickshell.execDetached(["playerctl", "previous"]); statePoll.running = true } }
}
Text {
anchors.verticalCenter: parent.verticalCenter
text: cc.isPlaying ? "" : ""
color: "#ffffff"
font.family: "JetBrainsMono Nerd Font"
font.pixelSize: 16
MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { cc.isPlaying = !cc.isPlaying; Quickshell.execDetached(["playerctl", "play-pause"]) } }
}
Text {
anchors.verticalCenter: parent.verticalCenter
text: ""
color: "#cdd6f4"
font.family: "JetBrainsMono Nerd Font"
font.pixelSize: 14
MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { Quickshell.execDetached(["playerctl", "next"]); statePoll.running = true } }
}
}
}
}
}
}

}
