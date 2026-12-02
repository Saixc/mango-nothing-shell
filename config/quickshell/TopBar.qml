import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Io

PanelWindow {
    id: bar
    signal openPower()
    signal openControl()
    property bool dndActive: false

    anchors { top: true; left: true; right: true }
    implicitHeight: 88
    mask: Region { item: bar.notifActive ? dynamicIsland : topHitbox }
    Item { id: topHitbox; anchors { top: parent.top; left: parent.left; right: parent.right } height: 48 }
    color: "transparent"
    exclusiveZone: 48

    property var xdgIcons: ({})

    Process {
        id: iconIndexer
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
                bar.xdgIcons = map
                bar.tagRev++
            }
        }
    }

    function resolveAppIcon(appId) {
        if (!appId) return ""
        let low = appId.toLowerCase()
        let shortName = low.includes(".") ? low.split(".").pop() : low
        let cands = [appId, low, shortName]
        for (let i = 0; i < cands.length; i++) {
            let p = Quickshell.iconPath(cands[i], true)
            if (p !== "") return p
        }
        if (bar.xdgIcons[low]) return bar.xdgIcons[low]
        if (bar.xdgIcons[shortName]) return bar.xdgIcons[shortName]
        return ""
    }

    property string activeTag: "1"
    property double lockUntil: 0
    property string lastTagAppsJson: ""
    property var tagApps: ({})
    property int tagRev: 0
    property string activeTitle: "Desktop"
    property string sysStats: "..."
    property string clockStr: ""
    property var notif: null
    readonly property bool notifActive: (notif && !dndActive) ? notif.hasNotif : false
    readonly property string notifTitle: notif ? notif.titleText : ""
    readonly property string notifBody: notif ? notif.bodyText : ""
    readonly property string notifImage: notif ? notif.imgSrc : ""

    Timer {
        interval: 60
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            bar.clockStr = Qt.formatTime(new Date(), "hh:mm AP")
            pollProc.running = true
        }
    }

    Process {
        id: pollProc
        command: ["sh", "-c", "mmsg get all-monitors; echo CLIENTS; mmsg get all-clients; echo SPLIT; free -h | awk '/Mem:/ {print $3}'; wpctl get-volume @DEFAULT_AUDIO_SINK@ | awk '{print int($2*100)}'"]
        stdout: StdioCollector {
            onStreamFinished: {
                let raw = this.text.trim()
                let cIdx = raw.indexOf("CLIENTS")
                let idx = raw.indexOf("SPLIT")
                if (cIdx === -1 || idx === -1) return
                let jsonStr = raw.slice(0, cIdx).trim()
                let clientsStr = raw.slice(cIdx + 7, idx).trim()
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
                let lines = raw.slice(idx + 5).trim().split("\n")
                bar.sysStats = (lines.shift() || "0G") + "     " + (lines.shift() || "100%")
                let m = jsonStr.match(/"active_tags":\[([0-9]+)/)
                if (m && Date.now() > bar.lockUntil) bar.activeTag = m[1]
                let t = jsonStr.match(/"active_client":\{[^}]*"title":"([^"]*)"/)
                bar.activeTitle = t ? t[1] : "Desktop"
            }
        }
    }

    // Left Island: Tags 1-9 + Active Window Title
    Rectangle {
        anchors.left: parent.left; anchors.leftMargin: 12
        anchors.top: parent.top; anchors.topMargin: 6
        height: 40; width: leftRow.implicitWidth + 28; radius: 12
        color: "#820b0b12"; border.color: "#44ffffff"; border.width: 1
        Behavior on width { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

        Row {
            id: leftRow
            anchors.centerIn: parent
            spacing: 6

            Item {
                id: wsContainer
                width: 9 * 28 + 8 * 6
                height: 28

                Rectangle {
                    id: activePill
                    width: 28; height: 28; radius: 9
                    color: "#ffffff"
                    x: Math.max(0, Math.min(8, (parseInt(bar.activeTag) || 1) - 1)) * 34
                    Behavior on x { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
                }

                Row {
                    spacing: 6
                    Repeater {
                        model: ["1","2","3","4","5","6","7","8","9"]
                        Rectangle {
                            width: 28; height: 28; radius: 9
                            color: (bar.activeTag !== modelData && tMouse.containsMouse) ? "#26ffffff" : "transparent"
                            scale: tMouse.pressed ? 0.88 : 1.0
                            Behavior on scale { NumberAnimation { duration: 80 } }

                            property string appId: (bar.tagRev >= 0 && bar.tagApps[modelData]) ? bar.tagApps[modelData] : ""
                            property string iconSrc: appId !== "" ? bar.resolveAppIcon(appId) : ""

                            Image {
                                id: wsIcon
                                visible: wsIcon.status === Image.Ready
                                anchors.centerIn: parent
                                width: 20; height: 20
                                source: parent.iconSrc
                                smooth: true
                            }

                            Text {
                                visible: wsIcon.status !== Image.Ready
                                anchors.centerIn: parent
                                text: modelData
                                color: bar.activeTag === modelData ? "#08080c" : (parent.appId !== "" ? "#cdd6f4" : "#7f849c")
                                font.family: "JetBrainsMono Nerd Font"; font.pixelSize: parent.appId !== "" ? 14 : 12; font.bold: true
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
                                }
                            }
                        }
                    }
                }
            }

            Rectangle { width: 1; height: 14; color: "#44ffffff"; anchors.top: parent.top; anchors.topMargin: 6 }

            Text {
                text: bar.activeTitle
                color: "#cdd6f4"
                font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12; font.bold: true
                elide: Text.ElideRight
                width: 220
                anchors.top: parent.top; anchors.topMargin: 6
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: bar.openControl() }
            }
        }
    }

    // Center Dynamic Island (Sleek seamless expansion: clock slides top-right, notification expands smoothly)
    Rectangle {
        id: dynamicIsland
        anchors.top: parent.top
        anchors.topMargin: 6
        anchors.horizontalCenter: parent.horizontalCenter
        width: bar.notifActive ? 340 : (clk.implicitWidth + 28)
        height: bar.notifActive ? 64 : 40
        radius: 14
        color: "#940b0b12"
        border.color: bar.notifActive ? "#44ffffff" : "#44ffffff"
        border.width: 1
        clip: true

        Behavior on width { NumberAnimation { duration: 300; easing.type: Easing.OutBack; easing.overshoot: 1.05 } }
        Behavior on height { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
        Behavior on border.color { ColorAnimation { duration: 200 } }

        // Clock: centered when idle, slides smoothly to top-right when expanded
        Text {
            id: clk
            anchors.top: parent.top
            anchors.topMargin: bar.notifActive ? 11 : 11
            anchors.right: parent.right
            anchors.rightMargin: bar.notifActive ? 14 : (dynamicIsland.width - clk.implicitWidth) / 2
            text: bar.clockStr
            color: bar.notifActive ? "#8890a8" : "#ffffff"
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: bar.notifActive ? 11 : 13
            font.bold: true

            Behavior on anchors.rightMargin { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
            Behavior on font.pixelSize { NumberAnimation { duration: 220 } }
            Behavior on color { ColorAnimation { duration: 200 } }
        }

        // Notification content: clean icon pill + title + body (no ugly divider line)
        Row {
            anchors.fill: parent
            anchors.margins: 11
            spacing: 11
            opacity: bar.notifActive ? 1.0 : 0.0
            scale: bar.notifActive ? 1.0 : 0.9
            Behavior on opacity { NumberAnimation { duration: 200 } }
            Behavior on scale { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }

            Rectangle {
                width: 42; height: 42; radius: 10
                color: "#1effffff"
                clip: true
                anchors.verticalCenter: parent.verticalCenter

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
                    text: "  "
                    color: "#ffffff"
                    font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 16
                }
            }

            Column {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 115
                spacing: 3

                Text {
                    text: bar.notifTitle
                    color: "#ffffff"
                    font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12; font.bold: true
                    elide: Text.ElideRight; width: parent.width
                }
                Text {
                    visible: bar.notifBody !== ""
                    text: bar.notifBody
                    color: "#a6adc8"
                    font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 11
                    elide: Text.ElideRight; width: parent.width
                }
            }
        }

        MouseArea {
            anchors.fill: parent
            enabled: bar.notifActive
            cursorShape: Qt.PointingHandCursor
            onClicked: if (bar.notif) bar.notif.dismiss()
        }
    }

    // Right Island: System Stats + Power Button
    Rectangle {
        anchors.right: parent.right; anchors.rightMargin: 12
        anchors.top: parent.top; anchors.topMargin: 6
        height: 40; width: rightRow.implicitWidth + 24; radius: 12
        color: "#820b0b12"; border.color: "#44ffffff"; border.width: 1
        Behavior on width { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

        Row {
            id: rightRow
            anchors.centerIn: parent
            spacing: 10

            Item {
            width: statsTxt.implicitWidth; height: 28
            Text {
                id: statsTxt
                anchors.centerIn: parent
                text: bar.sysStats
                color: "#cdd6f4"
                font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12; font.bold: true
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: bar.openControl()
            }
        }

            Rectangle {
                width: 28; height: 28; radius: 9
                color: pMouse.containsMouse ? "#cdd6f4" : "#ffffff"
                scale: pMouse.pressed ? 0.88 : 1.0
                Behavior on color { ColorAnimation { duration: 0 } }
                Behavior on scale { NumberAnimation { duration: 100 } }

                Text {
                    anchors.centerIn: parent
                    text: "⏻"
                    color: "#08080c"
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
