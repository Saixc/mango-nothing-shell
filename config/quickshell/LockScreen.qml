import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Pam

Scope {
    id: lockRoot
    property bool locked: false
    property string passwordText: ""
    property string statusMsg: ""

    PamContext {
        id: pam
        config: "xlock"
        onResponseRequiredChanged: if (responseRequired) pam.respond(lockRoot.passwordText)
        onCompleted: (result) => {
            if (result === PamResult.Success) {
                lockRoot.locked = false
                lockRoot.passwordText = ""
                lockRoot.statusMsg = ""
            } else {
                lockRoot.passwordText = ""
                lockRoot.statusMsg = "Incorrect password"
            }
        }
    }

    WlSessionLock {
        id: sessionLock
        locked: lockRoot.locked

        WlSessionLockSurface {
            Rectangle {
                anchors.fill: parent
                color: root.pal.surface

                Column {
                    anchors.centerIn: parent
                    spacing: 18

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: Qt.formatTime(new Date(), "hh:mm")
                        color: root.pal.onSurface
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: 72
                        font.bold: true
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: Qt.formatDate(new Date(), "dddd, MMM d")
                        color: root.pal.onSurfaceMuted
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: 15
                    }

                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 240; height: 42; radius: 14
                        color: root.pal.surfaceContainer
                        border.color: root.pal.outline; border.width: 1

                        TextInput {
                            id: pwInput
                            anchors.fill: parent; anchors.margins: 10
                            horizontalAlignment: TextInput.AlignHCenter
                            verticalAlignment: TextInput.AlignVCenter
                            echoMode: TextInput.Password
                            color: root.pal.onSurface
                            font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 13
                            focus: true
                            text: lockRoot.passwordText
                            onTextEdited: lockRoot.passwordText = text
                            onAccepted: {
                                if (pam.active) return
                                lockRoot.statusMsg = "Unlocking..."
                                pam.start()
                                
                            }
                        }
                    }

                    Text {
                        visible: lockRoot.statusMsg !== ""
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: lockRoot.statusMsg
                        color: root.pal.primary
                        font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 11
                    }
                }
            }
        }
    }
}
