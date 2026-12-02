import QtQuick
import Quickshell
import Quickshell.Io

ShellRoot {
    id: root
    property string activeMenu: "none"

    IpcHandler {
        target: "shell"
        function openLauncher() { root.toggle("launcher") }
        function openEmoji() { root.toggle("emoji") }
        function openClip() { root.toggle("clip") }
        function openPower() { root.toggle("power") }
        function openControl() { root.toggle("control") }
        function openWallpaper() { root.toggle("wallpaper") }
        function openScreenshot() { root.toggle("screenshot") }
        function openShotConfirm() { root.activeMenu = "shot_confirm" }
        function openShotDir() { root.activeMenu = "shot_dir" }
        function quickShot() { launcherModule.quickShot() }
        function notify(title, body, img) { notifModule.show(title, body, img || "") }
        function showOsd() { osdModule.trigger() }
    }

    function toggle(mode) {
        activeMenu = (activeMenu === mode) ? "none" : mode
    }

    Wallpaper { id: wpModule; open: root.activeMenu === "wallpaper"; onCloseRequested: if (root.activeMenu === "wallpaper") root.activeMenu = "none" }
    Notifications { id: notifModule }
    Osd { id: osdModule }
    Screenshot {
        id: shotModule
        notifTarget: notifModule
        onCaptured: root.activeMenu = "shot_confirm"
    }
    TopBar {
        notif: notifModule
        dndActive: ccModule.dnd
        onOpenPower: root.toggle("power")
        onOpenControl: root.toggle("control")
    }
    ControlCenter {
        id: ccModule
        open: root.activeMenu === "control"
        onCloseRequested: if (root.activeMenu === "control") root.activeMenu = "none"
    }
    LauncherPopup {
        shotTarget: shotModule
        notifTarget: notifModule
        id: launcherModule
        menuMode: (root.activeMenu !== "control" && root.activeMenu !== "wallpaper") ? root.activeMenu : "none"
        onCloseRequested: root.activeMenu = "none"
    }
}
