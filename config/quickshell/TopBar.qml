import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Services.Pipewire
import Quickshell.Services.Mpris

PanelWindow {
    id: bar
    signal openPower()
    signal openControl()
    property bool dndActive: false
    property color accentColor: "#f4f4f6"
    property color glassColor: "#bd0a0a0e"

    anchors { top: true; left: true; right: true }
    implicitHeight: 120
    mask: Region { item: (bar.notifActive || bar.mediaExpanded) ? dynamicIsland : topHitbox }
    Item { id: topHitbox; anchors { top: parent.top; left: parent.left; right: parent.right } height: 48 }
    color: "transparent"
    exclusiveZone: 48

    PwObjectTracker { objects: [ Pipewire.defaultAudioSink ] }
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property int volPct: (sink && sink.audio) ? Math.round(sink.audio.volume * 100) : 0
    readonly property bool isMuted: (sink && sink.audio) ? sink.audio.muted : false
    readonly property var activePlayer: Mpris.players.values.length > 0 ? Mpris.players.values[0] : null
    readonly property bool mediaPlaying: activePlayer ? activePlayer.isPlaying : false
    readonly property string mediaTitle: (activePlayer && activePlayer.trackTitle) ? activePlayer.trackTitle : "Not Playing"
    readonly property string mediaArtist: (activePlayer && activePlayer.trackArtist) ? activePlayer.trackArtist : ""
    readonly property string mediaArt: (activePlayer && activePlayer.trackArtUrl) ? activePlayer.trackArtUrl : ""

    property bool mediaExpanded: false
    onMediaPlayingChanged: if (!mediaPlaying) mediaExpanded = false

    property string memText: "0.0G"
    FileView {
        id: memView
        path: "/proc/meminfo"
        onLoaded: {
            let mTot = text().match(/MemTotal:\s+(\d+)/)
            let mAvail = text().match(/MemAvailable:\s+(\d+)/)
            if (mTot && mAvail) {
                let usedGb = (parseInt(mTot[1]) - parseInt(mAvail[1])) / 1048576.0
                bar.memText = usedGb.toFixed(1) + "G"
            }
        }
    }

    property string activeTag: "1"
    property double lockUntil: 0
    property string lastTagAppsJson: ""
    property var tagApps: ({})
    property int tagRev: 0
    property string activeTitle: "Desktop"
    property string clockStr: ""
    property var notif: null
    readonly property bool notifActive: (notif && !dndActive) ? notif.hasNotif : false
    readonly property string notifTitle: notif ? notif.titleText : ""
    readonly property string notifBody: notif ? notif.bodyText : ""
    readonly property string notifImage: notif ? notif.imgSrc : ""

    function resolveAppIcon(appId) {
        if (!appId) return ""
        let low = appId.toLowerCase()
        let shortName = low.includes(".") ? low.split(".").pop() : low
        let cands = [appId, low, shortName]
        for (let i = 0; i < cands.length; i++) {
            let p = Quickshell.iconPath(cands[i], true)
            if (p !== "") return p
        }
        return ""
    }

    Timer {
        interval: 1000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            bar.clockStr = Qt.formatTime(new Date(), "hh:mm AP")
            memView.reload()
        }
    }

    Timer {
        interval: 220
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: if (!wmProc.running) wmProc.running = true
    }

    Process {
        id: wmProc
        command: ["sh", "-c", "mmsg get all-monitors; echo CLIENTS; mmsg get all-clients"]
        stdout: StdioCollector {
            onStreamFinished: {
                let raw = this.text.trim()
                let cIdx = raw.indexOf("CLIENTS")
                if (cIdx === -1) return
                let jsonStr = raw.slice(0, cIdx).trim()
                let clientsStr = raw.slice(cIdx + 7).trim()
                try {
                    let cData = JSON.parse(clientsStr)
                    let map = {}
                    let list = cData.clients || cData || []
                    for (let i = 0; i < list.length; i++) {
                        let c = list[i]
                        if (c.appid && c.tags && c.tags.length > 0) {
                            let t = String(c.tags[0])
                            if (!map[t]) map[t] = c.appid.toLowerCase()
                        }
                    }
                    let snap = JSON.stringify(map)
                    if (snap !== bar.lastTagAppsJson) { bar.lastTagAppsJson = snap; bar.tagApps = map; bar.tagRev++ }
                } catch (e) {}
                let m = jsonStr.match(/"active_tags":\[([0-9]+)/)
                if (m && Date.now() > bar.lockUntil) bar.activeTag = m[1]
                let t = jsonStr.match(/"active_client":\{[^}]*"title":"([^"]*)"/)
                bar.activeTitle = t ? t[1] : "Desktop"
            }
        }
    }

    // Left Island: Workspaces + Active Window Title
    Rectangle {
        anchors.left: parent.left; anchors.leftMargin: 12
        anchors.top: parent.top; anchors.topMargin: 6
        height: 38; width: leftRow.implicitWidth + 28; radius: 14
        color: bar.glassColor; border.color: root.pal.outline; border.width: 1
        Behavior on width { SpringAnimation { spring: 3.5; damping: 0.32 } }

        // Top glass specular rim
        Rectangle {
            anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right
            anchors.leftMargin: 14; anchors.rightMargin: 14; height: 1
            color: "#32ffffff"
        }

        Row {
            id: leftRow
            anchors.centerIn: parent
            spacing: 8

            Item {
                id: wsContainer
                width: 9 * 28 + 8 * 6
                height: 28

                Rectangle {
                    id: activePill
                    width: 28; height: 28; radius: 14
                    color: bar.accentColor
                    x: Math.max(0, Math.min(8, (parseInt(bar.activeTag) || 1) - 1)) * 34
                    Behavior on x { SpringAnimation { spring: 4.2; damping: 0.34 } }
                }

                Row {
                    spacing: 6
                    Repeater {
                        model: ["1","2","3","4","5","6","7","8","9"]
                        Rectangle {
                            width: 28; height: 28; radius: 14
                            color: (bar.activeTag !== modelData && tMouse.containsMouse) ? "#1effffff" : "transparent"
                            scale: tMouse.pressed ? 0.86 : (tMouse.containsMouse ? 1.05 : 1.0)
                            Behavior on scale { SpringAnimation { spring: 5.0; damping: 0.3 } }

                            property string appId: (bar.tagRev >= 0 && bar.tagApps[modelData]) ? bar.tagApps[modelData] : ""
                            property string iconSrc: appId !== "" ? bar.resolveAppIcon(appId) : ""

                            Image {
                                id: wsIcon
                                visible: wsIcon.status === Image.Ready
                                anchors.centerIn: parent
                                width: 18; height: 18
                                source: parent.iconSrc
                                smooth: true
                            }

                            Text {
                                visible: wsIcon.status !== Image.Ready
                                anchors.centerIn: parent
                                text: modelData
                                color: bar.activeTag === modelData ? "#0b0b0e" : (parent.appId !== "" ? "#e4e4e9" : "#767682")
                                font.family: "JetBrainsMono Nerd Font"; font.pixelSize: parent.appId !== "" ? 13 : 12; font.bold: true
                            }

                            MouseArea {
                                id: tMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    bar.lockUntil = Date.now() + 280
                                    bar.activeTag = modelData
                                    Quickshell.execDetached(["mmsg", "dispatch", "view," + modelData + ",0"])
                                    if (!wmProc.running) wmProc.running = true
                                }
                            }
                        }
                    }
                }
            }

            Rectangle { width: 1; height: 14; color: "#26ffffff"; anchors.verticalCenter: parent.verticalCenter }

            Text {
                text: bar.activeTitle
                color: root.pal.onSurface
                font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12; font.bold: true
                elide: Text.ElideRight
                width: Math.max(70, Math.min(210, dynamicIsland.x - 378))
                anchors.verticalCenter: parent.verticalCenter
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: bar.openControl() }
            }
        }
    }

    // Center Dynamic Island (4-state tactile Liquid Glass hardware pill)
    Item {
        id: islandWrapper
        anchors.top: parent.top
        anchors.topMargin: 6
        anchors.horizontalCenter: parent.horizontalCenter
        width: dynamicIsland.width + 16
        height: dynamicIsland.height + 16

        // Soft physical elevation shadow
        Rectangle {
            anchors.centerIn: dynamicIsland
            anchors.verticalCenterOffset: 3
            width: dynamicIsland.width + 4
            height: dynamicIsland.height + 4
            radius: dynamicIsland.radius + 2
            color: "#55000000"
        }

        Rectangle {
            id: dynamicIsland
            anchors.top: parent.top
            anchors.horizontalCenter: parent.horizontalCenter
            readonly property int targetWidth: bar.notifActive ? 356
: (bar.mediaExpanded ? 324
: (bar.mediaPlaying ? (clk.implicitWidth + 74)
: (clk.implicitWidth + (islandHover.containsMouse ? 40 : 32))))
readonly property int targetHeight: bar.notifActive ? 68
: (bar.mediaExpanded ? 94 : 40)
width: targetWidth
height: targetHeight
radius: (bar.notifActive || bar.mediaExpanded) ? 22 : 20
color: bar.glassColor
border.color: (bar.notifActive || bar.mediaExpanded) ? "#38ffffff" : (islandHover.containsMouse ? "#32ffffff" : "#22ffffff")
border.width: 1
clip: true
scale: islandHover.pressed ? 0.96 : 1.0
Behavior on width { SpringAnimation { spring: 3.4; damping: 0.30 } }
Behavior on height { SpringAnimation { spring: 3.4; damping: 0.32 } }
Behavior on radius { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
Behavior on scale { SpringAnimation { spring: 5.0; damping: 0.35 } }
Behavior on border.color { ColorAnimation { duration: 180 } }
// Subtle optical top-edge glass highlight
Rectangle {
anchors.top: parent.top
anchors.left: parent.left
anchors.right: parent.right
anchors.leftMargin: 16
anchors.rightMargin: 16
height: 1
color: "#38ffffff"
}
// STATE 1 & 2: Compact Clock + Live Media Miniature Art & Equalizer
Item {
id: compactState
anchors.fill: parent
opacity: (!bar.notifActive && !bar.mediaExpanded) ? 1.0 : 0.0
scale: (!bar.notifActive && !bar.mediaExpanded) ? 1.0 : 0.92
visible: opacity > 0.01
Behavior on opacity { NumberAnimation { duration: 160 } }
Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
// Miniature album art thumbnail on left when media is active
Rectangle {
visible: bar.mediaPlaying
width: 24; height: 24; radius: 12
color: "#22ffffff"; clip: true
anchors.left: parent.left; anchors.leftMargin: 9
anchors.verticalCenter: parent.verticalCenter
Image {
id: miniArt
anchors.fill: parent
fillMode: Image.PreserveAspectCrop
source: bar.mediaArt
visible: bar.mediaArt !== "" && status === Image.Ready
}
Text {
anchors.centerIn: parent
visible: !miniArt.visible
text: "\uf001"
color: root.pal.onSurface
font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10
}
}
Text {
id: clk
anchors.centerIn: parent
text: bar.clockStr
color: bar.accentColor
font.family: "JetBrainsMono Nerd Font"
font.pixelSize: 13
font.bold: true
}
// Subtle organic 3-bar audio equalizer on right when playing
Row {
visible: bar.mediaPlaying
spacing: 2.5
anchors.right: parent.right; anchors.rightMargin: 12
anchors.verticalCenter: parent.verticalCenter
Repeater {
model: 3
Rectangle {
width: 2.5; radius: 1.5
color: root.pal.onSurface
anchors.verticalCenter: parent.verticalCenter
height: 6
SequentialAnimation on height {
running: bar.mediaPlaying && !bar.notifActive && !bar.mediaExpanded
loops: Animation.Infinite
PauseAnimation { duration: index * 140 }
NumberAnimation { to: 13; duration: 260; easing.type: Easing.InOutSine }
NumberAnimation { to: 5; duration: 260; easing.type: Easing.InOutSine }
}
}
}
}
}
// STATE 3: Expanded Tactile Media Deck
Item {
id: expandedMediaState
anchors.fill: parent
anchors.margins: 13
opacity: (!bar.notifActive && bar.mediaExpanded) ? 1.0 : 0.0
scale: (!bar.notifActive && bar.mediaExpanded) ? 1.0 : 0.92
visible: opacity > 0.01
Behavior on opacity { NumberAnimation { duration: 180 } }
Behavior on scale { SpringAnimation { spring: 3.8; damping: 0.34 } }
Row {
anchors.fill: parent
spacing: 12
Rectangle {
width: 66; height: 66; radius: 14
color: "#1effffff"; clip: true
anchors.verticalCenter: parent.verticalCenter
border.color: "#24ffffff"; border.width: 1
Image {
id: expArt
anchors.fill: parent
fillMode: Image.PreserveAspectCrop
source: bar.mediaArt
visible: bar.mediaArt !== "" && status === Image.Ready
}
Text {
anchors.centerIn: parent
visible: !expArt.visible
text: "\uf001"
color: bar.accentColor
font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 20
}
}
Column {
anchors.verticalCenter: parent.verticalCenter
width: parent.width - 78
spacing: 6
Column {
width: parent.width
spacing: 2
Text {
text: bar.mediaTitle
color: bar.accentColor
font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 13; font.bold: true
elide: Text.ElideRight; width: parent.width
}
Text {
text: bar.mediaArtist !== "" ? bar.mediaArtist : "Playing Media"
color: root.pal.onSurfaceMuted
font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 1
elide: Text.ElideRight; width: parent.width
}
}
Row {
spacing: 18
Text {
anchors.verticalCenter: parent.verticalCenter
text: "\uf048"
color: "#d1d1d8"
font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 14
MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: if (bar.activePlayer) bar.activePlayer.previous() }
}
Rectangle {
width: 30; height: 30; radius: 15
color: bar.accentColor
Text {
anchors.centerIn: parent
text: bar.isPlaying ? "\uf04c" : "\uf04b"
color: "#09090c"
font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12
}
MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: if (bar.activePlayer) bar.activePlayer.togglePlaying() }
}
Text {
anchors.verticalCenter: parent.verticalCenter
text: "\uf051"
color: "#d1d1d8"
font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 14
MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: if (bar.activePlayer) bar.activePlayer.next() }
}
}
}
}
}
// STATE 4: Notification Card
Item {
id: notifState
anchors.fill: parent
anchors.margins: 12
opacity: bar.notifActive ? 1.0 : 0.0
y: bar.notifActive ? 0 : -8
visible: opacity > 0.01
Behavior on opacity { NumberAnimation { duration: 180 } }
Behavior on y { SpringAnimation { spring: 4.0; damping: 0.35 } }
Row {
anchors.fill: parent
spacing: 11
Rectangle {
width: 44; height: 44; radius: 12
color: "#1effffff"; clip: true
anchors.verticalCenter: parent.verticalCenter
border.color: root.pal.outline; border.width: 1
Image {
id: nImg
anchors.fill: parent
fillMode: Image.PreserveAspectCrop
source: bar.notifImage; cache: false; asynchronous: true
visible: status === Image.Ready
}
Text {
anchors.centerIn: parent
visible: nImg.status !== Image.Ready
text: "\uf0f3"
color: bar.accentColor
font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 16
}
}
Column {
anchors.verticalCenter: parent.verticalCenter
width: parent.width - 115
spacing: 3
Text {
text: bar.notifTitle
color: bar.accentColor
font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12; font.bold: true
elide: Text.ElideRight; width: parent.width
}
Text {
visible: bar.notifBody !== ""
text: bar.notifBody
color: root.pal.onSurfaceMuted
font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 11
elide: Text.ElideRight; width: parent.width
}
}
}
Text {
anchors.top: parent.top
anchors.right: parent.right
text: bar.clockStr
color: root.pal.onSurfaceMuted
font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 10; font.bold: true
}
}
MouseArea {
id: islandHover
anchors.fill: parent
hoverEnabled: true
cursorShape: Qt.PointingHandCursor
onClicked: {
if (bar.notifActive && bar.notif) {
bar.notif.dismiss()
} else if (bar.mediaPlaying) {
bar.mediaExpanded = !bar.mediaExpanded
} else {
bar.openControl()
}
}
}
}
}
// Right Island: System Stats + Power Button
Rectangle {
anchors.right: parent.right; anchors.rightMargin: 12
anchors.top: parent.top; anchors.topMargin: 6
height: 38; width: rightRow.implicitWidth + 24; radius: 14
color: bar.glassColor; border.color: root.pal.outline; border.width: 1
Behavior on width { SpringAnimation { spring: 3.5; damping: 0.32 } }
Rectangle {
anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right
anchors.leftMargin: 14; anchors.rightMargin: 14; height: 1
color: "#32ffffff"
}
Row {
id: rightRow
anchors.centerIn: parent
spacing: 10
Item {
width: statsTxt.implicitWidth; height: 28
Text {
id: statsTxt
anchors.centerIn: parent
text: bar.memText + "  •  " + (bar.isMuted ? "MUTE" : bar.volPct + "%")
color: root.pal.onSurface
font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12; font.bold: true
}
MouseArea {
anchors.fill: parent
cursorShape: Qt.PointingHandCursor
onClicked: bar.openControl()
}
}
Rectangle {
width: 28; height: 28; radius: 14
color: pMouse.containsMouse ? "#ffffff" : "#f4f4f6"
scale: pMouse.pressed ? 0.86 : (pMouse.containsMouse ? 1.06 : 1.0)
Behavior on scale { SpringAnimation { spring: 5.0; damping: 0.3 } }
Text {
anchors.centerIn: parent
text: "⏻"
color: "#0b0b0e"
font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12; font.bold: true
}
MouseArea {
id: pMouse
anchors.fill: parent
hoverEnabled: true
cursorShape: Qt.PointingHandCursor
onClicked: bar.openPower()
}
}
}
}
}




