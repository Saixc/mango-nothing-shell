import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Io

Scope {
    id: wpRoot
    property bool open: false
    signal closeRequested()
    signal paletteUpdated(var pal)

    readonly property string homeDir: Quickshell.env("HOME") || "/tmp"
    property string folderPath: homeDir + "/Pictures"
    property string currentWallpaper: ""
    property int fillMode: Image.PreserveAspectCrop
    property var wpList: []
    readonly property string statePath: homeDir + "/.config/quickshell/wallpaper.json"

    Component.onCompleted: scanProc.running = true
    onFolderPathChanged: scanProc.running = true

    function normalizeFolder(raw) {
        let s = raw.trim()
        if (s === "") return wpRoot.homeDir + "/Pictures"
        if (s.startsWith("~/")) s = wpRoot.homeDir + "/" + s.slice(2)
        return s.replace(/^file:\/\//, "").replace(/\/+$/, "")
    }

    function extractColors(u) {
        if (!u) return
        colorSampler.pendingUrl = u
        colorSampler.loadImage(u)
    }

    FileView {
        id: stateView
        path: wpRoot.statePath
        printErrors: false
        onLoaded: {
            let raw = text().trim()
            if (!raw) return
            try {
                let d = JSON.parse(raw)
                if (d.folderPath) wpRoot.folderPath = wpRoot.normalizeFolder(d.folderPath)
                if (d.fillMode !== undefined) wpRoot.fillMode = d.fillMode
                if (d.currentWallpaper) {
                    wpRoot.currentWallpaper = d.currentWallpaper
                    bgFront.source = d.currentWallpaper
                    bgFront.opacity = 1.0
                    wpRoot.extractColors(d.currentWallpaper)
                }
            } catch (e) {}
        }
    }

    function saveState() {
        Quickshell.execDetached(["mkdir", "-p", wpRoot.homeDir + "/.config/quickshell"])
        stateView.setText(JSON.stringify({
            folderPath: folderPath,
            currentWallpaper: currentWallpaper,
            fillMode: fillMode
        }, null, 2))
    }

    function setWallpaper(u) {
        if (!u) return
        if (bgFront.opacity > 0.5) { bgBack.source = u; bgFront.opacity = 0.0 }
        else { bgFront.source = u; bgFront.opacity = 1.0 }
        currentWallpaper = u
        extractColors(u)
        saveState()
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
        Image { id: bgBack; anchors.fill: parent; fillMode: wpRoot.fillMode; asynchronous: true; onStatusChanged: if (status === Image.Ready && bgFront.opacity < 0.5) colorSampler.requestPaint() }
        Image { id: bgFront; anchors.fill: parent; fillMode: wpRoot.fillMode; asynchronous: true; onStatusChanged: if (status === Image.Ready) colorSampler.requestPaint(); Behavior on opacity { NumberAnimation { duration: 400 } } }

        Canvas {
            id: colorSampler
            width: 24; height: 24
            opacity: 0.001
            property string pendingUrl: ""
            onImageLoaded: requestPaint()
            onPaint: {
                let activeImg = bgFront; if (activeImg.status !== Image.Ready) return
                let ctx = getContext("2d")
                ctx.clearRect(0, 0, 24, 24)
                ctx.drawImage(activeImg, 0, 0, 24, 24)
                let data = ctx.getImageData(0, 0, 24, 24).data
                let bestR = 137, bestG = 180, bestB = 250, bestScore = -1, totalSat = 0, pxCount = 0
                for (let i = 0; i < data.length; i += 4) {
                    let r = data[i], g = data[i + 1], b = data[i + 2]
                    let maxC = Math.max(r, g, b), minC = Math.min(r, g, b)
                    let sat = maxC === 0 ? 0 : (maxC - minC) / maxC
                    let lum = (0.299 * r + 0.587 * g + 0.114 * b) / 255.0
                    totalSat += sat; pxCount++; totalSat += sat; pxCount++; let score = sat * 2.6 + (1.0 - Math.abs(lum - 0.50))
                    if (lum > 0.12 && lum < 0.90 && score > bestScore) {
                        bestScore = score; bestR = r; bestG = g; bestB = b
                    }
                }
                // Convert dominant RGB to HSL to synthesize full Material You tonal palette
                let r1 = bestR / 255.0, g1 = bestG / 255.0, b1 = bestB / 255.0
                let max = Math.max(r1, g1, b1), min = Math.min(r1, g1, b1)
                let h = 0, s = 0, l = (max + min) / 2.0
                if (max !== min) {
                    let d = max - min
                    s = l > 0.5 ? d / (2.0 - max - min) : d / (max + min)
                    if (max === r1) h = ((g1 - b1) / d + (g1 < b1 ? 6 : 0)) / 6.0
                    else if (max === g1) h = ((b1 - r1) / d + 2) / 6.0
                    else h = ((r1 - g1) / d + 4) / 6.0
                }
                let isMono = (pxCount > 0 && (totalSat / pxCount) < 0.08); let primarySat = isMono ? 0.0 : Math.max(0.45, Math.min(0.88, s))
                let surfSat = isMono ? 0.0 : Math.min(0.42, s * 0.55)
                wpRoot.paletteUpdated({
                    primary: Qt.hsla(h, primarySat, 0.68, 1.0),
                    onPrimary: Qt.hsla(h, isMono ? 0.0 : 0.35, 0.08, 1.0),
                    surface: Qt.hsla(h, surfSat, 0.08, 0.86),
                    surfaceContainer: Qt.hsla(h, surfSat, 0.16, 0.72),
                    onSurface: Qt.hsla(h, isMono ? 0.0 : 0.25, 0.93, 1.0),
                    onSurfaceMuted: Qt.hsla(h, isMono ? 0.0 : 0.22, 0.68, 1.0),
                    outline: Qt.hsla(h, primarySat, 0.65, 0.36)
                })
            }
        }
    }

    PanelWindow {
        visible: wpRoot.open || pa.running
        anchors { top: true; bottom: true; left: true; right: true }
        color: "transparent"; WlrLayershell.layer: WlrLayer.Top; WlrLayershell.exclusionMode: ExclusionMode.Ignore
        WlrLayershell.keyboardFocus: wpRoot.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        Item { id: escItem; anchors.fill: parent; focus: wpRoot.open; Keys.onEscapePressed: wpRoot.closeRequested(); MouseArea { anchors.fill: parent; onClicked: wpRoot.closeRequested() } }
        onVisibleChanged: if (wpRoot.open) escItem.forceActiveFocus()

        Rectangle {
            width: 680; height: 250; radius: 16; color: root.pal.surface; border.color: root.pal.outline; border.width: 1
            anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom
            anchors.bottomMargin: wpRoot.open ? 24 : -260; opacity: wpRoot.open ? 1 : 0
            Behavior on anchors.bottomMargin { SpringAnimation { id: pa; spring: 3.4; damping: 0.32 } }
            Behavior on opacity { NumberAnimation { duration: 180 } }
            MouseArea { anchors.fill: parent }

            Column {
                anchors.fill: parent; anchors.margins: 14; spacing: 10
                Row {
                    width: parent.width; height: 32; spacing: 8
                    Rectangle {
                        width: parent.width - 130; height: 32; radius: 10; color: root.pal.surfaceContainer; border.color: root.pal.outline; border.width: 1
                        TextInput {
                            id: pi; anchors.fill: parent; anchors.margins: 8; verticalAlignment: TextInput.AlignVCenter
                            color: root.pal.onSurface; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 11; clip: true
                            text: wpRoot.folderPath.replace("file://", "")
                            onTextEdited: { let n = wpRoot.normalizeFolder(text); if (n !== wpRoot.folderPath) wpRoot.folderPath = n }
                            onAccepted: { wpRoot.folderPath = wpRoot.normalizeFolder(text); scanProc.running = true; wpRoot.saveState(); escItem.forceActiveFocus() }
                            Keys.onEscapePressed: wpRoot.closeRequested()
                        }
                    }
                    Rectangle {
                        width: 56; height: 32; radius: 10; color: root.pal.surfaceContainer
                        Text { anchors.centerIn: parent; text: "Pics"; color: root.pal.onSurface; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10; font.bold: true }
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                let pics = wpRoot.homeDir + "/Pictures"
                                wpRoot.folderPath = pics; pi.text = pics; wpRoot.saveState()
                            }
                        }
                    }
                    Rectangle {
                        width: 56; height: 32; radius: 10; color: root.pal.surfaceContainer
                        Text { anchors.centerIn: parent; text: wpRoot.fillMode === Image.PreserveAspectCrop ? "Fill" : "Fit"; color: root.pal.onSurface; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10; font.bold: true }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { wpRoot.fillMode = (wpRoot.fillMode === Image.PreserveAspectCrop) ? Image.PreserveAspectFit : Image.PreserveAspectCrop; wpRoot.saveState() } }
                    }
                }
                Flickable {
                    width: parent.width; height: 176; contentWidth: wpRow.implicitWidth; clip: true
                    Row {
                        id: wpRow; spacing: 10
                        Repeater {
                            model: wpRoot.wpList
                            delegate: Rectangle {
width: 240; height: 168; radius: 12; color: root.pal.surfaceContainer; clip: true
border.color: (wpRoot.currentWallpaper == modelData.fileUrl) ? root.pal.primary : root.pal.outline; border.width: 2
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
