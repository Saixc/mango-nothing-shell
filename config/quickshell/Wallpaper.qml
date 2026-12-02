import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Io

Scope {
id: wpRoot
property bool open: false
signal closeRequested()
property string folderPath: "/tmp"
property string currentWallpaper: ""
property int fillMode: Image.PreserveAspectCrop
property var wpList: []
readonly property string stateFile: "file:///home/saixc/.config/quickshell/wallpaper.json"
Component.onCompleted: { loadState(); scanProc.running = true }
onFolderPathChanged: scanProc.running = true
function normalizeFolder(raw) {
let s = raw.trim()
if (s === "") return "/tmp"
if (s.startsWith("~/")) s = "/home/saixc/" + s.slice(2)
return s.replace(/^file:\/\//, "").replace(/\/+$/, "")
}
function saveState() {
let x = new XMLHttpRequest(); x.open("PUT", stateFile)
x.send(JSON.stringify({ folderPath: folderPath, currentWallpaper: currentWallpaper, fillMode: fillMode }))
}
function loadState() {
let x = new XMLHttpRequest(); x.open("GET", stateFile)
x.onreadystatechange = function() {
if (x.readyState === 4 && x.responseText) {
try {
let d = JSON.parse(x.responseText)
if (d.folderPath) folderPath = normalizeFolder(d.folderPath)
if (d.currentWallpaper) currentWallpaper = d.currentWallpaper
if (d.fillMode !== undefined) fillMode = d.fillMode
} catch (e) {}
}
}
x.send()
}
function setWallpaper(u) {
if (!u) return
if (bgFront.opacity > 0.5) { bgBack.source = u; bgFront.opacity = 0.0 }
else { bgFront.source = u; bgFront.opacity = 1.0 }
currentWallpaper = u; saveState()
}
onCurrentWallpaperChanged: {
if (currentWallpaper !== "" && bgFront.source == "" && bgBack.source == "") { bgFront.source = currentWallpaper; bgFront.opacity = 1.0 }
}
Process {
        id: scanProc
        command: ["find", wpRoot.folderPath, "-maxdepth", "4", "-type", "f", "(", "-iname", "*.png", "-o", "-iname", "*.jpg", "-o", "-iname", "*.jpeg", "-o", "-iname", "*.webp", ")"]
        stdout: StdioCollector {
            onStreamFinished: {
                let lines = this.text.trim().split(String.fromCharCode(10)).map(l => l.trim()).filter(l => l.length > 0).sort()
                wpRoot.wpList = lines.map(l => ({ fileUrl: "file://" + l }))
            }
        }
    }
    PanelWindow {
anchors { top: true; bottom: true; left: true; right: true }
color: "#08080c"; WlrLayershell.layer: WlrLayer.Background; WlrLayershell.exclusionMode: ExclusionMode.Ignore
Image { id: bgBack; anchors.fill: parent; fillMode: wpRoot.fillMode; asynchronous: true }
Image { id: bgFront; anchors.fill: parent; fillMode: wpRoot.fillMode; asynchronous: true; Behavior on opacity { NumberAnimation { duration: 400 } } }
}
PanelWindow {
visible: wpRoot.open || pa.running
anchors { top: true; bottom: true; left: true; right: true }
color: "transparent"; WlrLayershell.layer: WlrLayer.Overlay; WlrLayershell.exclusionMode: ExclusionMode.Ignore
WlrLayershell.keyboardFocus: wpRoot.open ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
Item { id: escItem; anchors.fill: parent; focus: wpRoot.open; Keys.onEscapePressed: wpRoot.closeRequested(); MouseArea { anchors.fill: parent; onClicked: wpRoot.closeRequested() } }
        onVisibleChanged: if (wpRoot.open) escItem.forceActiveFocus()
Rectangle {
width: 680; height: 250; radius: 18; color: "#990b0b12"; border.color: "#4dffffff"; border.width: 1
anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom
anchors.bottomMargin: wpRoot.open ? 24 : -260; opacity: wpRoot.open ? 1 : 0
Behavior on anchors.bottomMargin { NumberAnimation { id: pa; duration: 240; easing.type: Easing.OutCubic } }
MouseArea { anchors.fill: parent }
Column {
anchors.fill: parent; anchors.margins: 14; spacing: 10
Row {
width: parent.width; height: 32; spacing: 8
Rectangle {
width: parent.width - 130; height: 32; radius: 10; color: "#22ffffff"; border.color: "#44ffffff"; border.width: 1
TextInput {
id: pi; anchors.fill: parent; anchors.margins: 8; verticalAlignment: TextInput.AlignVCenter
color: "#ffffff"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 11; clip: true
text: wpRoot.folderPath.replace("file://", "")
onTextEdited: { let n = wpRoot.normalizeFolder(text); if (n !== wpRoot.folderPath) wpRoot.folderPath = n }
                        onAccepted: { wpRoot.folderPath = wpRoot.normalizeFolder(text); scanProc.running = true; wpRoot.saveState(); escItem.forceActiveFocus() }
                        Keys.onEscapePressed: wpRoot.closeRequested()
}
}
Rectangle {
width: 56; height: 32; radius: 10; color: "#22ffffff"
Text { anchors.centerIn: parent; text: "Pics"; color: "#ffffff"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10; font.bold: true }
MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { wpRoot.folderPath = "file:///tmp"; pi.text = "/tmp"; wpRoot.saveState() } }
}
Rectangle {
width: 56; height: 32; radius: 10; color: "#22ffffff"
Text { anchors.centerIn: parent; text: wpRoot.fillMode === Image.PreserveAspectCrop ? "Fill" : "Fit"; color: "#ffffff"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10; font.bold: true }
MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { wpRoot.fillMode = (wpRoot.fillMode === Image.PreserveAspectCrop) ? Image.PreserveAspectFit : Image.PreserveAspectCrop; wpRoot.saveState() } }
}
}
Flickable {
width: parent.width; height: 176; contentWidth: wpRow.implicitWidth; clip: true
Row { id: wpRow; spacing: 10
Repeater { model: wpRoot.wpList
delegate: Rectangle {
width: 240; height: 168; radius: 12; color: "#1cffffff"; clip: true
border.color: (wpRoot.currentWallpaper == modelData.fileUrl) ? "#ffffff" : "#26ffffff"; border.width: 2
Image { anchors.fill: parent; anchors.margins: 2; source: modelData.fileUrl; fillMode: Image.PreserveAspectCrop; asynchronous: true; sourceSize.width: 480; sourceSize.height: 336 }
MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: wpRoot.setWallpaper(modelData.fileUrl.toString()) }
}
}
}
}
}
}
}


}
