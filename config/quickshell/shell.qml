import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import Quickshell.Services.Mpris

Scope {
    id: root
    property var pal: ({
        primary: "#89b4fa",
        onPrimary: "#0a0e17",
        surface: "#db0c111b",
        surfaceContainer: "#b8182234",
        onSurface: "#e2eaf8",
        onSurfaceMuted: "#8ca0c0",
        outline: "#5889b4fa"
    })

    PwObjectTracker { objects: [ Pipewire.defaultAudioSink ] }
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var player: Mpris.players.values.length > 0 ? Mpris.players.values[0] : null

    IpcHandler {
        target: "shell"
        function openLauncher() { launcher.menuMode = "launcher" }
        function openEmoji() { launcher.menuMode = "emoji" }
        function openClip() { launcher.menuMode = "clip" }
        function openWallpaper() { wp.open = true }
        function openScreenshot() { launcher.menuMode = "screenshot" }
        function openShotDir() { launcher.menuMode = "shot_dir" }
        function quickShot() { launcher.quickShot() }
        function openPower() { launcher.menuMode = "power" }
        function openControl() { cc.open = true }
        function lockScreen() { lock.locked = true }
        function triggerOsd() { osd.trigger() }
        function showOsd() { osd.trigger() }
        function volUp() {
            if (root.sink && root.sink.audio) {
                root.sink.audio.muted = false
                root.sink.audio.volume = Math.min(1.0, root.sink.audio.volume + 0.05)
            }
            osd.trigger()
        }
        function volDown() {
            if (root.sink && root.sink.audio) {
                root.sink.audio.volume = Math.max(0.0, root.sink.audio.volume - 0.05)
            }
            osd.trigger()
        }
        function volMute() {
            if (root.sink && root.sink.audio) {
                root.sink.audio.muted = !root.sink.audio.muted
            }
            osd.trigger()
        }
        function mediaPlayPause() { if (root.player) root.player.togglePlaying() }
        function mediaNext() { if (root.player) root.player.next() }
        function mediaPrev() { if (root.player) root.player.previous() }
        function notify(title: string, body: string, img: string) { notif.show(title, body, img) }
    }

    Wallpaper {
        id: wp
        onCloseRequested: wp.open = false
        onPaletteUpdated: (newPal) => { root.pal = newPal; Quickshell.execDetached(["bash", (Quickshell.env("HOME") || "/tmp") + "/.config/quickshell/scripts/apply-theme", newPal.primary.toString(), newPal.surface.toString().replace(/^#[0-9a-f]{2}/, "#"), newPal.surfaceContainer.toString().replace(/^#[0-9a-f]{2}/, "#"), newPal.onSurface.toString()]) }
    }

    TopBar {
        id: topBar
        dndActive: cc.dnd
        notif: notif
        accentColor: root.pal.primary
        glassColor: root.pal.surface
        onOpenPower: { launcher.menuMode = "power" }
        onOpenControl: cc.open = !cc.open
    }

    ControlCenter {
        id: cc
        accentColor: root.pal.primary
        glassColor: root.pal.surface
        onCloseRequested: cc.open = false
    }

    Osd {
        id: osd
        accentColor: root.pal.primary
        glassColor: root.pal.surface
    }

    Notifications { id: notif }
    LauncherPopup {
        id: launcher
        notifTarget: notif
        shotTarget: shot
        onCloseRequested: launcher.menuMode = "none"
    }
    Screenshot {
        id: shot
        notifTarget: notif
        onCaptured: launcher.menuMode = "shot_confirm"
        onShotClosed: shot.active = false
    }
    LockScreen { id: lock }
}
