import Quickshell
import Quickshell.Io
import "quicksettings"

Scope {
    QuickSettings { id: panel }
    IpcHandler {
        target: "quicksettings"
        function open() { panel.isOpen = true }
        function close() { panel.isOpen = false }
        function toggle() { panel.isOpen = !panel.isOpen }
        function viewport(): string { return panel.viewportGeometry() }
    }
}
