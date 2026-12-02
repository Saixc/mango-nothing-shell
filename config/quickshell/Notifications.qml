import QtQuick
import Quickshell
import Quickshell.Services.Notifications
import Quickshell.Io

Scope {
    id: notifScope
    property bool hasNotif: false
    property string titleText: ""
    property string bodyText: ""
    property string imgSrc: ""

    function show(title, body, img) {
        titleText = title || "Notification"
        bodyText = body || ""
        if (img && img !== "") {
            let base = img.startsWith("file://") ? img : "file://" + img
            imgSrc = base + "?t=" + Date.now()
        } else {
            imgSrc = ""
        }
        hasNotif = true
        hideTimer.restart()
    }

    function dismiss() {
        hideTimer.stop()
        hasNotif = false
    }

    Process {
        id: latestShotProc
        command: ["sh", "-c", "ls -t $HOME/Pictures/Screenshots/*.png $HOME/Pictures/*.png 2>/dev/null | head -n 1"]
        stdout: StdioCollector {
            onStreamFinished: {
                let p = this.text.trim()
                if (p !== "" && notifScope.imgSrc === "") {
                    notifScope.imgSrc = "file://" + p
                }
            }
        }
    }

    NotificationServer {
        bodySupported: true
        imageSupported: true
        onNotification: (n) => {
            n.tracked = true
            notifScope.titleText = n.summary || "Notification"
            notifScope.bodyText = n.body || ""
            let rawImg = (n.image || "").trim()
            if (rawImg === "") {
                let m = (n.body || "").match(/(\/[^\s"']+\.(?:png|jpg|jpeg|webp))/i)
if (m) rawImg = m[1]
}
if (rawImg === "" && n.appIcon && n.appIcon.startsWith("/")) {
rawImg = n.appIcon
}
if (rawImg.startsWith("file://")) {
notifScope.imgSrc = rawImg
} else if (rawImg.startsWith("/")) {
notifScope.imgSrc = "file://" + rawImg
} else {
notifScope.imgSrc = ""
if (/screenshot/i.test(notifScope.titleText + " " + notifScope.bodyText)) {
latestShotProc.running = true
}
}
notifScope.hasNotif = true
hideTimer.restart()
}
}

Timer {
id: hideTimer
interval: 4500
onTriggered: notifScope.hasNotif = false
}
}
