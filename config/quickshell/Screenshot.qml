import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Io

PanelWindow {
    id: shotWin
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: active ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore
    visible: active

    property bool active: false
    property var notifTarget: null
    property string captureMode: "area"
    property string saveDir: "~/Pictures/Screenshots"
    property bool quickMode: false
    property bool capturingClean: false

    property real startX: 0
    property real startY: 0
    property real curX: 0
    property real curY: 0
    property bool dragging: false

    property real pendX: 0
    property real pendY: 0
    property real pendW: 0
    property real pendH: 0

    readonly property real selX: Math.min(startX, curX)
    readonly property real selY: Math.min(startY, curY)
    readonly property real selW: Math.abs(curX - startX)
    readonly property real selH: Math.abs(curY - startY)

    signal captured()
    signal shotClosed()

    function startCapture(mode, dir, isQuick) {
        captureMode = mode
        saveDir = dir
        quickMode = isQuick
        capturingClean = (mode !== "area")
        dragging = false
        startX = 0; startY = 0; curX = 0; curY = 0
        active = true
        keyScope.forceActiveFocus()
        if (mode === "full") {
            finalizeGrab(0, 0, shotWin.width, shotWin.height)
        } else if (mode === "delay") {
            delayTimer.restart()
        }
    }

    function cancel() {
        delayTimer.stop()
        cleanGrabTimer.stop()
        cleanSaveTimer.stop()
        dragging = false
        capturingClean = false
        active = false
        shotClosed()
    }

    function finalizeGrab(x, y, w, h) {
        pendX = x; pendY = y; pendW = w; pendH = h
        capturingClean = true
        cleanGrabTimer.restart()
    }

    Timer {
        id: delayTimer
        interval: 3000
        onTriggered: shotWin.finalizeGrab(0, 0, shotWin.width, shotWin.height)
    }

    Timer {
        id: cleanGrabTimer
        interval: 70
        onTriggered: {
            scInner.captureSource = null
            scInner.captureSource = Quickshell.screens[0]
            scInner.captureFrame()
            cleanSaveTimer.restart()
        }
    }

    Timer {
        id: cleanSaveTimer
        interval: 70
        onTriggered: {
            let rw = Math.max(1, Math.round(shotWin.pendW))
            let rh = Math.max(1, Math.round(shotWin.pendH))
            let rx = Math.max(0, Math.round(shotWin.pendX))
            let ry = Math.max(0, Math.round(shotWin.pendY))
            cropBox.x = -10000; cropBox.y = -10000; cropBox.width = rw; cropBox.height = rh
            scInner.x = -rx; scInner.y = -ry
            cropBox.grabToImage(function(result) {
                let tmp = "/tmp/qs_pending_shot.png"
                result.saveToFile(tmp)
                shotWin.capturingClean = false
                shotWin.active = false
                if (shotWin.quickMode) {
                    let dir = shotWin.saveDir.replace(/^~/, "$HOME")
                    let cmd = "DIR=\"" + dir + "\"; mkdir -p \"$DIR\" && OUT=\"$DIR/shot_$(date +%Y-%m-%d_%H-%M-%S).png\" && wl-copy < " + tmp + " 2>/dev/null; cp " + tmp + " \"$OUT\""
                    Quickshell.execDetached(["sh", "-c", cmd])
                    if (shotWin.notifTarget) shotWin.notifTarget.show("Screenshot Saved", "Saved & copied to " + shotWin.saveDir, tmp)
                    shotWin.shotClosed()
                } else {
                    shotWin.captured()
                }
            }, Qt.size(rw, rh))
        }
    }

    Item {
        id: cropBox
        width: 100; height: 100
        clip: true
        opacity: 1.0
        z: 0
        ScreencopyView {
            id: scInner
            width: shotWin.width
            height: shotWin.height
            captureSource: Quickshell.screens[0]
            live: shotWin.active
        }
    }

    Item {
        anchors.fill: parent
        visible: shotWin.captureMode === "area" && !shotWin.capturingClean

        Rectangle { anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right; height: shotWin.selY; color: "#77000000" }
        Rectangle { anchors.bottom: parent.bottom; anchors.left: parent.left; anchors.right: parent.right; anchors.top: selRect.bottom; color: "#77000000" }
        Rectangle { anchors.top: selRect.top; anchors.bottom: selRect.bottom; anchors.left: parent.left; width: shotWin.selX; color: "#77000000" }
        Rectangle { anchors.top: selRect.top; anchors.bottom: selRect.bottom; anchors.right: parent.right; anchors.left: selRect.right; color: "#77000000" }

        Rectangle {
            id: selRect
            x: shotWin.selX; y: shotWin.selY
            width: shotWin.selW; height: shotWin.selH
            color: "transparent"
            border.color: "#ffffff"; border.width: 2
            visible: shotWin.selW > 2 && shotWin.selH > 2
        }

        Rectangle {
            visible: !shotWin.dragging && shotWin.selW === 0
            anchors.top: parent.top; anchors.topMargin: 28; anchors.horizontalCenter: parent.horizontalCenter
            width: hintTxt.implicitWidth + 28; height: 34; radius: 10
            color: "#e6101018"; border.color: "#33ffffff"; border.width: 1
            Text { id: hintTxt; anchors.centerIn: parent; text: "Drag to select area  •  Esc to cancel"; color: "#ffffff"; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 12 }
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.CrossCursor
            onPressed: (mouse) => {
                if (mouse.button === Qt.RightButton) { shotWin.cancel(); return }
                shotWin.startX = mouse.x; shotWin.startY = mouse.y
                shotWin.curX = mouse.x; shotWin.curY = mouse.y
                shotWin.dragging = true
            }
            onPositionChanged: (mouse) => {
                if (shotWin.dragging) { shotWin.curX = mouse.x; shotWin.curY = mouse.y }
            }
            onReleased: {
                shotWin.dragging = false
                if (shotWin.selW > 4 && shotWin.selH > 4) {
                    shotWin.finalizeGrab(shotWin.selX, shotWin.selY, shotWin.selW, shotWin.selH)
                } else {
                    shotWin.cancel()
                }
            }
        }
    }

    FocusScope {
        id: keyScope
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: shotWin.cancel()
    }
}
