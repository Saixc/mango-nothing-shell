import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Pipewire

PanelWindow {
    id: osdWin
    anchors { bottom: true }
    margins { bottom: 56 }
    implicitWidth: 268
    implicitHeight: 54
    visible: showing
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore

    PwObjectTracker { objects: [ Pipewire.defaultAudioSink ] }
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property int volume: (sink && sink.audio) ? Math.round(sink.audio.volume * 100) : 0
    readonly property bool muted: (sink && sink.audio) ? sink.audio.muted : false

    property bool showing: false
    property color accentColor: "#ffffff"
    property color glassColor: "#b80b0b12"
    property bool initialized: false

    function trigger() { showPill() }

    function showPill() {
        showing = true
        pill.opacity = 1.0
        pill.scale = 1.0
        hideTimer.restart()
    }

    onVolumeChanged: {
        if (initialized) showPill()
        else if (sink && sink.ready) initialized = true
    }
    onMutedChanged: {
        if (initialized) showPill()
    }
    Component.onCompleted: initDelay.start()
    Timer { id: initDelay; interval: 400; onTriggered: osdWin.initialized = true }

    Timer {
        id: hideTimer
        interval: 1500
        onTriggered: {
            pill.opacity = 0.0
            pill.scale = 0.94
            closeDelay.restart()
        }
    }

    Timer {
        id: closeDelay
        interval: 200
        onTriggered: osdWin.showing = false
    }

    Rectangle {
        id: pill
        anchors.fill: parent
        radius: 16
        color: osdWin.glassColor
        border.color: "#42ffffff"
        border.width: 1
        opacity: 0.0
        scale: 0.94
        Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

        Row {
            anchors.centerIn: parent
            spacing: 12

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: (osdWin.muted || osdWin.volume <= 0) ? "\uf026" : (osdWin.volume < 50 ? "\uf027" : "\uf028")
                color: osdWin.muted ? "#f38ba8" : "#ffffff"
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: 17
            }

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 146
                height: 8
                radius: 4
                color: "#26ffffff"
                clip: true

                Rectangle {
                    height: parent.height
                    width: osdWin.muted ? 0 : Math.min(parent.width, parent.width * (Math.max(0, osdWin.volume) / 100.0))
                    radius: 4
                    color: "#ffffff"
                    Behavior on width { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }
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
