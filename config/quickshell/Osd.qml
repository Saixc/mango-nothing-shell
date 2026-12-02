import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Io

PanelWindow {
    id: osdWin
    anchors { bottom: true }
    margins { bottom: 56 }
    implicitWidth: 260
    implicitHeight: 54
    visible: showing
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore

    property bool showing: false
    property int volume: -1
    property bool muted: false
    property bool initialized: false

    function trigger() {
        volProc.forceShow = true
        volProc.running = true
    }

    function showPill() {
        showing = true
        pill.opacity = 1.0
        hideTimer.restart()
    }

    Timer {
        id: hideTimer
        interval: 1500
        onTriggered: {
            pill.opacity = 0.0
            closeDelay.restart()
        }
    }

    Timer {
        id: closeDelay
        interval: 200
        onTriggered: osdWin.showing = false
    }

    Process {
        id: volProc
        property bool forceShow: false
        command: ["wpctl", "get-volume", "@DEFAULT_AUDIO_SINK@"]
        stdout: StdioCollector {
            onStreamFinished: {
                let txt = this.text.trim()
                let m = txt.match(/Volume:\s*([0-9.]+)/)
                let newVol = m ? Math.round(parseFloat(m[1]) * 100) : osdWin.volume
                let newMute = txt.includes("[MUTED]")
                let changed = (newVol !== osdWin.volume) || (newMute !== osdWin.muted)
                osdWin.volume = newVol
                osdWin.muted = newMute
                if (osdWin.initialized && (changed || volProc.forceShow)) {
                    osdWin.showPill()
                }
                osdWin.initialized = true
                volProc.forceShow = false
            }
        }
    }

    Timer {
        interval: 250
        running: true
        repeat: true
        onTriggered: if (!volProc.running) volProc.running = true
    }

    Component.onCompleted: volProc.running = true

    Rectangle {
        id: pill
        anchors.fill: parent
        radius: 16
        color: "#e6101018"
        border.color: "#2effffff"
        border.width: 1
        opacity: 0.0
        Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

        Row {
            anchors.centerIn: parent
            spacing: 12

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: osdWin.muted || osdWin.volume <= 0 ? "  " : (osdWin.volume < 50 ? "  " : "  ")
                color: osdWin.muted ? "#f38ba8" : "#ffffff"
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: 18
            }

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 140
                height: 8
                radius: 4
                color: "#26ffffff"
                clip: true

                Rectangle {
                    height: parent.height
                    width: osdWin.muted ? 0 : Math.min(parent.width, parent.width * (Math.max(0, osdWin.volume) / 100.0))
                    radius: 4
                    color: "#ffffff"
                    Behavior on width { NumberAnimation { duration: 100; easing.type: Easing.OutCubic } }
                }
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                width: 38
                horizontalAlignment: Text.AlignRight
                text: osdWin.muted ? "MUTE" : Math.max(0, osdWin.volume) + "%"
                color: osdWin.muted ? "#f38ba8" : "#cdd6f4"
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: 11
                font.bold: true
            }
        }
    }
}
