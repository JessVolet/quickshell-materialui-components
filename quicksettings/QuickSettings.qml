import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import ".."
import "../services"
import "../components"

PanelWindow {
    id: root
    property bool isOpen: false
    property bool settingsOpen: false
    property bool powerOpen: false
    property bool vinputAvailable: false
    property bool vinputPaused: false
    property bool vinputConnected: false
    property real buttonSize: Math.max(64, Math.min(112 * Theme.uiScale, content.width * 0.18 * 0.65, (content.height - 120) / 4 - 24))
    property bool nightAvailable: false
    property bool nightOn: false
    property bool brightnessAvailable: true
    property real brightness: 50
    property real volume: 50
    readonly property int viewportX: Math.round(content.x + 2)
    readonly property int viewportY: Math.round(content.y + 2)
    readonly property int viewportWidth: Math.max(0, Math.round(canvas.width - 4))
    readonly property int viewportHeight: Math.max(0, Math.round(canvas.height - 4))
    function viewportGeometry() {
        return JSON.stringify({ x: viewportX, y: viewportY, width: viewportWidth, height: viewportHeight, units: "logical", output: screen ? screen.name : "default" })
    }
    onViewportXChanged: cutout.requestPaint()
    onViewportYChanged: cutout.requestPaint()
    onViewportWidthChanged: { cutout.requestPaint(); if (isOpen) geometryLog.restart() }
    onViewportHeightChanged: { cutout.requestPaint(); if (isOpen) geometryLog.restart() }
    property string statusText: "Consultando VInput…"
    property string errorText: ""
    property bool monitorStopping: false
    property string monitorState: "Estado desconocido"

    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    // Keep the viewport click-through while preserving input for open popovers.
    mask: Region {
        x: 0; y: 0; width: root.width; height: root.height
        Region {
            intersection: Intersection.Subtract
            x: root.viewportX + 26; y: root.viewportY + 26
            width: (!root.settingsOpen && !root.powerOpen) ? Math.max(0, root.viewportWidth - 52) : 0
            height: (!root.settingsOpen && !root.powerOpen) ? Math.max(0, root.viewportHeight - 52) : 0
        }
    }
    visible: isOpen || closeDelay.running
    onIsOpenChanged: {
        if (isOpen) {
            closeDelay.stop()
            errorText = ""
            brightnessAvailable = true
            refresh()
            geometryLog.restart()
            if (!vinputWatch.running) vinputWatch.running = true
        } else {
            vinputWatch.running = false
            settingsOpen = false
            powerOpen = false
            closeDelay.restart()
        }
    }
    function refresh() {
        if (brightnessAvailable && !brightRead.running) brightRead.running = true
        if (!volumeRead.running) volumeRead.running = true
        if (!nightCheck.running) nightCheck.running = true
        if (!monitorStatus.running) monitorStatus.running = true
    }
    Timer { id: closeDelay; interval: 290 }
    Timer { id: geometryLog; interval: 150; onTriggered: if (root.isOpen && root.viewportWidth > 0 && root.viewportHeight > 0) console.info("Viewport (logical): " + root.viewportGeometry()) }
    Timer { interval: 5000; repeat: true; running: root.isOpen; onTriggered: root.refresh() }
    function applyVinputState(data) {
        let state
        try { state = JSON.parse(data) } catch (e) {
            errorText = "Respuesta inválida del cliente VInput"
            return
        }
        if (state.error) { errorText = "VInput: " + state.error; return }
        if (state.role !== "client" || typeof state.paused !== "boolean" || typeof state.link !== "string") {
            errorText = "Respuesta inesperada del cliente VInput"
            return
        }
        vinputAvailable = true
        vinputPaused = state.paused
        vinputConnected = !state.paused && (state.touchpad === "CONNECTED" || state.keyboard === "CONNECTED")
        if (state.paused || state.link === "PAUSED") {
            statusText = "Pausado / Modo local"
        } else if (vinputConnected) {
            let link = state.link === "USB" ? "USB" : (state.link === "Wi-Fi/LAN" ? "Wi-Fi/LAN" : state.link)
            statusText = "Conectado [" + link + "]" + (state.link === "USB" && state.usb_ip ? " • " + state.usb_ip : "")
        } else {
            statusText = "Desconectado / Modo local"
        }
    }
    Process {
        id: vinputWatch
        command: ["vinput", "ipc", "-sock", "/run/vinput/client.sock", "watch"]
        stdout: SplitParser { onRead: data => root.applyVinputState(data) }
        onExited: function(code) {
            root.vinputAvailable = false
            root.vinputConnected = false
            if (root.isOpen) root.statusText = "Cliente VInput no disponible"
        }
    }
    Timer {
        interval: 5000
        repeat: true
        running: root.isOpen && !vinputWatch.running
        onTriggered: if (root.isOpen && !vinputWatch.running) vinputWatch.running = true
    }
    Process {
        id: vinputToggle
        command: ["vinput", "ipc", "-sock", "/run/vinput/client.sock", "toggle"]
        stdout: SplitParser { onRead: data => root.applyVinputState(data) }
        stderr: StdioCollector { id: toggleError }
        onExited: function(code) {
            if (code !== 0) root.errorText = "No se pudo cambiar VInput: " + (toggleError.text.trim() || "socket no disponible")
        }
    }
    Process {
        id: monitorStream
        command: ["vinput", "display", "connect"]
        stderr: StdioCollector { id: monitorError }
        onExited: function(code) {
            let stopped = root.monitorStopping
            root.monitorStopping = false
            if (code !== 0 && !stopped) {
                root.isOpen = true
                root.errorText = "No se pudo iniciar el monitor: " + (monitorError.text.trim() || "revisa la conexión con ASUS")
            }
            if (root.isOpen && !monitorStatus.running) monitorStatus.running = true
        }
    }
    Process {
        id: monitorStatus
        command: ["vinput", "display", "status"]
        stdout: StdioCollector { id: monitorStatusOutput }
        onExited: function(code) {
            if (code !== 0) { root.monitorState = "ASUS no disponible"; return }
            try {
                let state = JSON.parse(monitorStatusOutput.text)
                root.monitorState = state.ready ? "Monitor listo" : (state.output_present ? "Preparando monitor" : "Monitor apagado")
            } catch (e) { root.monitorState = "Estado del monitor no disponible" }
        }
    }
    Process {
        id: monitorPair
        command: ["vinput", "display", "pair"]
        stderr: StdioCollector { id: pairError }
        onExited: function(code) {
            root.errorText = code === 0 ? "Emparejamiento completado" : "No se pudo emparejar: " + (pairError.text.trim() || "revisa la conexión con ASUS")
            if (root.isOpen && !monitorStatus.running) monitorStatus.running = true
        }
    }
    Process { id: brightRead; command: ["sh", "-c", "command -v brightnessctl >/dev/null 2>&1 || exit 127; exec brightnessctl -m"]; onExited: function(code) { if (code === 127) root.brightnessAvailable = false }; stdout: StdioCollector { onStreamFinished: { let a = text.trim().split(","); if (a.length > 3 && !isNaN(parseInt(a[3]))) root.brightness = parseInt(a[3]) } } }
    Process { id: volumeRead; command: ["wpctl", "get-volume", "@DEFAULT_AUDIO_SINK@"]; stdout: StdioCollector { onStreamFinished: { let m = text.match(/Volume:\s*([0-9.]+)/); if (m) root.volume = Math.round(Number(m[1]) * 100) } } }
    Process { id: nightCheck; command: ["sh", "-c", "command -v wlsunset >/dev/null || exit; if pgrep -x wlsunset >/dev/null; then echo on; else echo off; fi"]; stdout: StdioCollector { onStreamFinished: { root.nightAvailable = text.trim().length > 0; root.nightOn = text.trim() === "on" } } }

    Item {
        anchors.fill: parent
        Canvas {
            id: cutout
            anchors.fill: parent
            opacity: root.isOpen ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 280 } }
            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()
            onPaint: {
                let ctx = getContext("2d")
                ctx.reset()
                ctx.fillStyle = "#101218"
                ctx.fillRect(0, 0, width, height)
                let x = root.viewportX, y = root.viewportY
                let w = root.viewportWidth, h = root.viewportHeight
                let r = Math.min(26, w / 2, h / 2)
                ctx.globalCompositeOperation = "destination-out"
                ctx.beginPath()
                ctx.moveTo(x + r, y)
                ctx.lineTo(x + w - r, y)
                ctx.quadraticCurveTo(x + w, y, x + w, y + r)
                ctx.lineTo(x + w, y + h - r)
                ctx.quadraticCurveTo(x + w, y + h, x + w - r, y + h)
                ctx.lineTo(x + r, y + h)
                ctx.quadraticCurveTo(x, y + h, x, y + h - r)
                ctx.lineTo(x, y + r)
                ctx.quadraticCurveTo(x, y, x + r, y)
                ctx.closePath()
                ctx.fill()
                ctx.globalCompositeOperation = "source-over"
            }
        }
        Item {
            id: content
            anchors.fill: parent
            anchors.margins: 24 * Theme.uiScale
            opacity: root.isOpen ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 280; easing.type: Easing.OutExpo } }
            transform: [
                Scale { origin.x: content.width / 2; origin.y: content.height / 2; xScale: root.isOpen ? 1 : 0.94; yScale: xScale; Behavior on xScale { NumberAnimation { duration: 280; easing.type: Easing.OutExpo } } },
                Translate { y: root.isOpen ? 0 : 18; Behavior on y { NumberAnimation { duration: 280; easing.type: Easing.OutExpo } } }
            ]
            Rectangle {
                id: canvas
                anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                width: parent.width * 0.82
                radius: 28
                border.width: 2
                border.color: Qt.alpha(ColorService.accent, 0.75)
                color: "transparent"
                Rectangle {
                    anchors { left: parent.left; bottom: parent.bottom; margins: 24 }
                    width: Math.min(statusLabel.implicitWidth + 56, parent.width - 48)
                    height: 64; radius: 20; color: ColorService.bgBase
                    Rectangle { anchors { left: parent.left; verticalCenter: parent.verticalCenter; leftMargin: 12 } width: Math.min(statusLabel.implicitWidth + 32, parent.width - 24); height: 42; radius: 21; color: ColorService.bgElevated
                        Text { id: statusLabel; anchors.fill: parent; anchors.leftMargin: 16; anchors.rightMargin: 16; verticalAlignment: Text.AlignVCenter; elide: Text.ElideRight; text: root.statusText; color: ColorService.textPrimary; font.family: Theme.fontMain; font.pixelSize: 14 }
                    }
                }
                Rectangle {
                    id: settingsPopup
                    x: parent.width - width - 20
                    y: Math.max(16, Math.min(parent.height - height - 16, settingsButton.mapToItem(canvas, 0, settingsButton.height / 2).y - height / 2))
                    width: Math.min(parent.width - 32, 460); height: Math.min(parent.height - 32, settingsColumn.implicitHeight + 48)
                    visible: opacity > 0
                    opacity: root.settingsOpen ? 1 : 0
                    enabled: root.settingsOpen
                    Behavior on opacity { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                    transform: [
                        Scale { origin.x: settingsPopup.width; origin.y: settingsPopup.height / 2; xScale: root.settingsOpen ? 1 : 0.85; yScale: xScale; Behavior on xScale { NumberAnimation { duration: 240; easing.type: Easing.OutBack } } },
                        Translate { x: root.settingsOpen ? 0 : 16; Behavior on x { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } } }
                    ]
                    radius: 28; color: ColorService.bgBase; border.width: 1; border.color: ColorService.outline
                    MouseArea { anchors.fill: parent }
                    ColumnLayout {
                        id: settingsColumn
                        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 24 }
                        spacing: 12
                        RowLayout { Layout.fillWidth: true
                            Text { Layout.fillWidth: true; text: "Configuraciones"; color: ColorService.textPrimary; font.family: Theme.fontMain; font.pixelSize: 22; font.bold: true }
                            Pill { label: "Cerrar"; onClicked: root.settingsOpen = false }
                        }
                        Text { text: "CONTROLES"; color: ColorService.textSecondary; font.family: Theme.fontMain; font.pixelSize: 11; font.letterSpacing: 1.2; font.bold: true }
                        QsSlider { enabled: root.brightnessAvailable; opacity: enabled ? 1 : 0.45; iconOn: "☀"; iconOff: "☀"; value: root.brightness; onSliderMoved: v => { root.brightness = Math.max(1, v); Quickshell.execDetached(["brightnessctl", "set", Math.round(root.brightness) + "%"]) } }
                        QsSlider { iconOn: "♪"; iconOff: "♪"; value: root.volume; onSliderMoved: v => { root.volume = v; Quickshell.execDetached(["wpctl", "set-volume", "@DEFAULT_AUDIO_SINK@", Math.round(v) + "%"]) } }
                        RowLayout { Layout.fillWidth: true
                            Text { Layout.fillWidth: true; text: monitorPair.running ? "Emparejando…" : root.monitorState; color: ColorService.textSecondary; font.family: Theme.fontMain; font.pixelSize: 12 }
                            Pill { enabled: !monitorPair.running && !monitorStream.running; opacity: enabled ? 1 : 0.45; label: "Emparejar monitor"; onClicked: { root.errorText = ""; monitorPair.running = true } }
                        }
                        Text { text: "APARIENCIA"; color: ColorService.textSecondary; font.family: Theme.fontMain; font.pixelSize: 11; font.letterSpacing: 1.2; font.bold: true }
                        RowLayout { Layout.fillWidth: true
                            Text { text: "Tema oscuro"; color: ColorService.textPrimary; font.family: Theme.fontMain; font.pixelSize: 13; Layout.fillWidth: true }
                            M3Switch { checked: Theme.colorMode === "dark"; onToggled: { Theme.colorMode = checked ? "light" : "dark"; Theme.save() } }
                            Item { Layout.preferredWidth: 8 }
                            Pill { label: "A−"; onClicked: { Theme.uiScale = Math.max(0.75, Math.round((Theme.uiScale - 0.1) * 10) / 10); Theme.save() } }
                            Pill { label: "A+"; onClicked: { Theme.uiScale = Math.min(1.4, Math.round((Theme.uiScale + 0.1) * 10) / 10); Theme.save() } }
                        }
                        RowLayout { Layout.fillWidth: true
                            Text { text: "Color"; color: ColorService.textPrimary; font.family: Theme.fontMain }
                            Repeater {
                                model: ["matugen", "#9abfff", "#c6b8ff", "#91d5ba", "#ffb59d"]
                                delegate: Rectangle {
                                    required property string modelData
                                    width: 34; height: 34; radius: 17
                                    color: modelData === "matugen" ? ColorService.accent : modelData
                                    border.width: Theme.accentColor === modelData ? 3 : 0; border.color: ColorService.textPrimary
                                    Text { anchors.centerIn: parent; text: Theme.accentColor === parent.modelData ? "✓" : ""; color: "#192334"; font.bold: true }
                                    MouseArea { anchors.fill: parent; onClicked: { Theme.accentColor = parent.modelData; Theme.save() } }
                                }
                            }
                        }
                        RowLayout { Layout.fillWidth: true
                            Text { visible: root.nightAvailable; text: "Luz nocturna"; color: ColorService.textPrimary; font.family: Theme.fontMain; font.pixelSize: 13 }
                            M3Switch { visible: root.nightAvailable; checked: root.nightOn; onToggled: { if (root.nightOn) Quickshell.execDetached(["pkill", "-x", "wlsunset"]); else Quickshell.execDetached(["wlsunset", "-t", "4500", "-T", "6500"]); root.nightOn = !root.nightOn } }
                            Item { Layout.fillWidth: true }
                            Pill { label: "Terminal"; onClicked: Quickshell.execDetached(["foot"]) }
                        }
                    }
                }
                Rectangle {
                    id: powerPopup
                    x: parent.width - width - 20
                    y: Math.max(16, Math.min(parent.height - height - 16, powerButton.mapToItem(canvas, 0, powerButton.height / 2).y - height / 2))
                    visible: opacity > 0
                    enabled: root.powerOpen
                    opacity: root.powerOpen ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                    transform: [
                        Scale { origin.x: powerPopup.width; origin.y: powerPopup.height / 2; xScale: root.powerOpen ? 1 : 0.85; yScale: xScale; Behavior on xScale { NumberAnimation { duration: 240; easing.type: Easing.OutBack } } },
                        Translate { x: root.powerOpen ? 0 : 16; Behavior on x { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } } }
                    ]
                    width: powerRow.implicitWidth + 24; height: 62; radius: 24; color: ColorService.bgBase; border.color: ColorService.outline; border.width: 1
                    RowLayout { id: powerRow; anchors.centerIn: parent; spacing: 8
                        Pill { label: "Restart"; onClicked: Quickshell.execDetached(["systemctl", "reboot"]) }
                        Pill { label: "Power off"; onClicked: Quickshell.execDetached(["systemctl", "poweroff"]) }
                        Pill { label: "Suspend"; onClicked: Quickshell.execDetached(["systemctl", "suspend"]) }
                    }
                }
                Text { anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 24; bottomMargin: 100 } visible: root.errorText !== ""; text: root.errorText; wrapMode: Text.Wrap; color: ColorService.danger; font.family: Theme.fontMain }
            }
            Column {
                anchors { left: canvas.right; right: parent.right; verticalCenter: parent.verticalCenter }
                spacing: Math.max(4, Math.min(24, (parent.height - 4 * (root.buttonSize + 26) - 40) / 5))
                Fab { anchors.horizontalCenter: parent.horizontalCenter; active: root.vinputConnected; icon: root.vinputPaused ? "link" : "link_off"; label: !root.vinputAvailable ? "Cliente no disponible" : (root.vinputPaused ? "Reanudar" : "Pausar"); enabled: root.vinputAvailable && !vinputToggle.running; onClicked: { root.errorText = ""; vinputToggle.running = true } }
                Fab { anchors.horizontalCenter: parent.horizontalCenter; active: monitorStream.running; enabled: !root.monitorStopping && !monitorPair.running; icon: "desktop_windows"; label: root.monitorStopping ? "Cerrando…" : (monitorStream.running ? "Detener monitor" : "Monitor"); onClicked: { root.errorText = ""; if (monitorStream.running) { root.monitorStopping = true; monitorStream.signal(15) } else { monitorStream.running = true; root.isOpen = false } } }
                Fab { id: powerButton; active: root.powerOpen; anchors.horizontalCenter: parent.horizontalCenter; icon: "power_settings_new"; label: "Power"; onClicked: { root.powerOpen = !root.powerOpen; root.settingsOpen = false } }
                Fab { id: settingsButton; active: root.settingsOpen; anchors.horizontalCenter: parent.horizontalCenter; icon: "settings"; label: "Configuraciones"; onClicked: { root.settingsOpen = !root.settingsOpen; root.powerOpen = false } }
                Pill { anchors.horizontalCenter: parent.horizontalCenter; label: "Cerrar menú"; onClicked: root.isOpen = false }
            }
        }
    }
    component Pill: Rectangle {
        property string label: ""
        signal clicked()
        implicitWidth: pillText.implicitWidth + 24; implicitHeight: 40; radius: 20; color: pillArea.containsMouse ? ColorService.bgHover : ColorService.accentDim
        Behavior on color { ColorAnimation { duration: 160 } }
        Text { id: pillText; anchors.centerIn: parent; text: parent.label; color: ColorService.accentOnDim; font.family: Theme.fontMain; font.pixelSize: 12 }
        MouseArea { id: pillArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: parent.clicked() }
    }
    component Fab: Item {
        id: fab
        property string icon: ""
        property string label: ""
        property bool active: false
        signal clicked()
        width: Math.max(root.buttonSize, 140 * Theme.uiScale); height: root.buttonSize + 26; opacity: enabled ? 1 : 0.45
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter; width: root.buttonSize; height: width; radius: width * 0.34
            color: fab.active ? ColorService.accent : (fabMouse.containsMouse ? ColorService.bgHover : ColorService.accentDim)
            border.width: 2; border.color: ColorService.accent
            scale: fabMouse.pressed ? 0.94 : (fabMouse.containsMouse ? 1.06 : 1)
            Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
            Behavior on color { ColorAnimation { duration: 140 } }
            Image { id: fabIcon; anchors.centerIn: parent; width: 38 * root.buttonSize / 112; height: width; source: "../assets/icons/" + fab.icon + ".svg"; sourceSize.width: 64; sourceSize.height: 64; visible: false }
            MultiEffect { anchors.fill: fabIcon; source: fabIcon; colorization: 1.0; colorizationColor: fab.active ? "#17243b" : ColorService.accent }
            MouseArea { id: fabMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: fab.clicked() }
        }
        Text { anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom } text: fab.label; color: "#e6e9f2"; font.family: Theme.fontMain; font.pixelSize: 12 * Theme.uiScale }
    }
}
