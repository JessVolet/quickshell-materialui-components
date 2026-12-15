import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import Qt.labs.folderlistmodel
import "quicksettings"
import "services"

Scope {
    id: shell
    property bool hudOpen: false
    property bool monitorStopping: false
    property bool keepHud: false
    property string monitorError: ""
    property string lastStreamError: ""
    readonly property bool monitorActive: monitorStream.running
    property alias stream: monitorStream
    function showHud() { hudOpen = true }
    function hideHud() { hudOpen = false }
    function toggleHud() { hudOpen = !hudOpen }
    function stopStream() { if (monitorStream.running) { monitorStopping = true; monitorStream.signal(15) } }
    Process {
        id: monitorStream
        command: ["vinput", "display", "connect"]
        stderr: SplitParser { onRead: data => { if (data.trim()) shell.lastStreamError = data.trim().slice(-500) } }
        onExited: function(code) {
            let stopped = shell.monitorStopping
            shell.monitorStopping = false
            if (hud.item) hud.item.streamFinished(code, stopped)
            else if (code !== 0 && !stopped) {
                shell.monitorError = "No se pudo iniciar el monitor: " + (shell.lastStreamError || "revisa la conexión con ASUS")
                shell.hudOpen = true
            }
        }
    }
    Timer { id: unloadDelay; interval: 400 }
    onHudOpenChanged: {
        if (hudOpen) unloadDelay.stop()
        else unloadDelay.restart()
    }
    LazyLoader {
        id: hud
        activeAsync: shell.hudOpen || unloadDelay.running || shell.keepHud
        QuickSettings { controller: shell; isOpen: shell.hudOpen }
    }
    LazyLoader {
        active: !shell.monitorActive
        PanelWindow {
            id: background
            anchors { top: true; bottom: true; left: true; right: true }
            WlrLayershell.layer: WlrLayer.Background
            exclusionMode: ExclusionMode.Ignore
            mask: Region { }
            color: ColorService.bgBase
            FolderListModel {
                id: wallpapers
                folder: "file://" + Quickshell.env("HOME") + "/Pictures/Wallpapers"
                nameFilters: ["*.jpg", "*.jpeg", "*.png", "*.webp", "*.JPG", "*.JPEG", "*.PNG", "*.WEBP"]
                showDirs: false
                sortField: FolderListModel.Name
            }
            Rectangle {
                anchors.fill: parent
                gradient: Gradient {
                    GradientStop { position: 0; color: Qt.tint(ColorService.bgBase, Qt.alpha(ColorService.accent, 0.12)) }
                    GradientStop { position: 1; color: Qt.tint(ColorService.bgSurface, Qt.alpha(ColorService.accent, 0.28)) }
                }
                Image {
                    anchors.fill: parent
                    source: Theme.wallpaperPath !== "" ? Theme.wallpaperPath : (wallpapers.status === FolderListModel.Ready && wallpapers.count > 0 ? wallpapers.get(0, "fileUrl") : "")
                    asynchronous: true
                    cache: true
                    fillMode: Image.PreserveAspectCrop
                    sourceSize.width: Math.max(1, Math.ceil(width))
                    sourceSize.height: Math.max(1, Math.ceil(height))
                }
            }
        }
    }
    IpcHandler {
        target: "quicksettings"
        function open() { shell.showHud() }
        function close() { shell.hideHud() }
        function toggle() { shell.toggleHud() }
        function viewport(): string { return hud.item ? hud.item.viewportGeometry() : '{"error":"HUD cerrado"}' }
    }
}
