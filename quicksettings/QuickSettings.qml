import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Effects
import QtQuick.Layouts
import ".."
import "../services"
import "../components"

PanelWindow {
    id: root
    required property var controller
    property bool isOpen: false
    property real reveal: 0
    Behavior on reveal { NumberAnimation { duration: 340; easing.type: Easing.OutExpo } }
    property bool animationReady: false
    Component.onCompleted: if (isOpen) prepareAnimation.restart()
    property bool settingsOpen: false
    property bool powerOpen: false
    property bool vinputAvailable: false
    property bool vinputPaused: false
    property bool vinputConnected: false
    property real buttonSize: Math.max(64, Math.min(104 * Theme.uiScale, content.width * 0.18 * 0.65, (content.height - 120) / 4 - 24))
    property bool nightAvailable: false
    property bool nightOn: false
    property bool brightnessAvailable: true
    property real brightness: 50
    property real volume: 50
    readonly property color frameColor: Qt.tint(ColorService.bgBase, Qt.alpha(ColorService.accent, 0.16))
    onFrameColorChanged: cutout.requestPaint()
    readonly property int viewportX: Math.round(content.x + 2)
    readonly property int viewportY: Math.round(content.y + 2)
    readonly property int viewportWidth: Math.max(0, Math.round(canvas.width - 4))
    readonly property int viewportHeight: Math.max(0, Math.round(canvas.height - 4))
    function viewportGeometry() {
        return JSON.stringify({ x: viewportX, y: viewportY, width: viewportWidth, height: viewportHeight, units: "logical", output: screen ? screen.name : "default" })
    }
    Connections { target: Theme; function onFrameOpacityChanged() { cutout.requestPaint() } }
    Timer { id: appearanceSave; interval: 500; onTriggered: Theme.save() }
    onViewportXChanged: cutout.requestPaint()
    onViewportYChanged: cutout.requestPaint()
    onViewportWidthChanged: { cutout.requestPaint(); if (isOpen) geometryLog.restart() }
    onViewportHeightChanged: { cutout.requestPaint(); if (isOpen) geometryLog.restart() }
    property string statusText: "Consultando VInput…"
    property string errorText: ""
    readonly property bool monitorStopping: controller.monitorStopping
    property string monitorState: "Estado desconocido"
    property bool displayConfigOpen: false
    property var displayDraft: ({})
    property bool disconnectPending: false
    property string displayConfigMessage: ""
    readonly property var fieldLabels: ({
        resolution: "Resolución y frecuencia", fps: "Cuadros por segundo", bitrate_kbps: "Bitrate (kbps)",
        codec: "Códec de vídeo", video_decoder: "Decodificador", vsync: "Sincronización vertical",
        display_mode: "Modo de pantalla", absolute_mouse: "Ratón absoluto", audio: "Audio",
        scale: "Escala", position: "Posición X Y", server_ip: "IP principal", fallback_ip: "IP alternativa",
        base_port: "Puerto de Sunshine", control_port: "Puerto de control"
    })
    readonly property var displayFields: ["resolution", "fps", "bitrate_kbps", "codec", "video_decoder", "vsync", "display_mode", "absolute_mouse", "audio", "scale", "position", "server_ip", "fallback_ip", "base_port", "control_port"]
    function loadDisplayConfig() {
        try {
            let raw = displayFile.text()
            if (!raw) throw new Error("El archivo aún no existe; ejecuta primero vinput display status")
            let obj = JSON.parse(raw)
            if (!obj || Array.isArray(obj) || typeof obj !== "object") throw new Error("Formato inválido")
            displayDraft = Object.assign({ video_decoder: "hardware", vsync: true, display_mode: "borderless", absolute_mouse: true, audio: false, control_port: 31339 }, obj)
            displayConfigMessage = ""
            displayConfigOpen = true
        } catch (e) { errorText = "No se pudo leer display.json: " + e.message }
    }
    function saveDisplayConfig() {
        try {
            displayFile.reload()
            let original = JSON.parse(displayFile.text())
            let result = Object.assign({}, original)
            for (let i = 0; i < displayFields.length; i++) {
                let key = displayFields[i], value = String(displayDraft[key] === undefined ? "" : displayDraft[key]).trim()
                if (!value && key !== "fallback_ip") throw new Error("Completa " + key)
                if (["vsync", "absolute_mouse", "audio"].includes(key)) {
                    if (value !== "true" && value !== "false") throw new Error("Usa true o false para " + key)
                    result[key] = value === "true"
                } else if (["fps", "bitrate_kbps", "base_port", "control_port"].includes(key)) {
                    if (!/^[0-9]+$/.test(value) || Number(value) < 1 || ((key === "base_port" || key === "control_port") && Number(value) > 65535)) throw new Error("Valor inválido: " + key)
                    result[key] = Number(value)
                } else if (key === "scale") {
                    if (!/^(?:[0-9]+(?:\.[0-9]+)?|\.[0-9]+)$/.test(value) || Number(value) <= 0) throw new Error("Escala inválida")
                    result[key] = Number(value)
                } else if (key === "position") {
                    if (!/^-?\d+\s+-?\d+$/.test(value)) throw new Error("Posición: usa X Y")
                    result[key] = value
                } else { result[key] = value }
            }
            displayFile.setText(JSON.stringify(result, null, 2) + "\n")
        } catch (e) { displayConfigMessage = "No se guardó: " + e.message }
    }
    function disconnectClient() {
        if (controller.stream.running) {
            disconnectPending = true
            controller.stopStream()
        } else if (vinputAvailable) {
            vinputDisconnect.running = true
        } else {
            errorText = "El socket del cliente no está disponible"
        }
    }

    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: root.settingsOpen ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    // Keep the viewport click-through while preserving input for open popovers.
    mask: Region {
        x: Math.round(content.x + canvas.width); y: 0
        width: Math.max(0, Math.ceil(root.width - x)); height: root.height
        Region { x: Math.round(content.x + 24); y: Math.round(content.y + canvas.height - 88); width: Math.ceil(statusBar.width); height: 64 }
        Region { x: Math.round(content.x + settingsPopup.x); y: Math.round(content.y + settingsPopup.y); width: root.settingsOpen ? Math.ceil(settingsPopup.width) : 0; height: root.settingsOpen ? Math.ceil(settingsPopup.height) : 0 }
        Region { x: Math.round(content.x + powerCard.x); y: Math.round(content.y + powerCard.y); width: root.powerOpen ? Math.ceil(powerCard.width) : 0; height: root.powerOpen ? Math.ceil(powerCard.height) : 0 }
        Region { x: Math.round(content.x + displayConfigPanel.x); y: Math.round(content.y + displayConfigPanel.y); width: root.settingsOpen && root.displayConfigOpen ? Math.ceil(displayConfigPanel.width) : 0; height: root.settingsOpen && root.displayConfigOpen ? Math.ceil(displayConfigPanel.height) : 0 }
    }
    visible: isOpen || closeDelay.running
    onIsOpenChanged: {
        if (isOpen) {
            animationReady = false
            prepareAnimation.restart()
            closeDelay.stop()
            errorText = controller.monitorError
            controller.monitorError = ""
            brightnessAvailable = true
            geometryLog.restart()
        } else {
            prepareAnimation.stop()
            deferredRefresh.stop()
            animationReady = false
            reveal = 0
            if (appearanceSave.running) { appearanceSave.stop(); Theme.save() }
            vinputWatch.running = false
            settingsOpen = false
            displayConfigOpen = false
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
    Timer {
        id: prepareAnimation
        interval: 80; repeat: true
        onTriggered: {
            if (!root.isOpen) { stop(); return }
            if (root.width <= 0 || root.height <= 0 || root.viewportWidth <= 0 || root.viewportHeight <= 0) return
            stop()
            cutout.requestPaint()
            root.animationReady = true
            root.reveal = 1
            deferredRefresh.restart()
        }
    }
    Timer {
        id: deferredRefresh; interval: 380
        onTriggered: if (root.isOpen) { root.refresh(); if (!vinputWatch.running) vinputWatch.running = true }
    }
    Timer { id: closeDelay; interval: 360 }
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
    FileView {
        id: displayFile
        path: Quickshell.env("HOME") + "/.config/vinput/display.json"
        blockLoading: true
        atomicWrites: false
        printErrors: false
        onSaved: { root.displayConfigMessage = "Guardado; se aplica en la próxima conexión" }
        onSaveFailed: { root.displayConfigMessage = "No se pudo guardar display.json" }
    }
    Process {
        id: serviceCheck
        command: ["systemctl", "is-active", "vinput-client.service"]
        stdout: StdioCollector { id: serviceCheckOutput }
        onExited: function(code) {
            if (code === 3 && (serviceCheckOutput.text.trim() === "inactive" || serviceCheckOutput.text.trim() === "failed")) { root.controller.keepHud = true; root.controller.hudOpen = false; clientStart.running = true }
            else root.errorText = "El servicio no está detenido o no se pudo consultar; revisa /run/vinput/client.sock"
        }
    }
    Process {
        id: clientStart
        command: ["pkexec", "systemctl", "start", "vinput-client.service"]
        stderr: StdioCollector { id: clientStartError }
        onExited: function(code) {
            root.controller.hudOpen = true
            root.controller.keepHud = false
            if (code !== 0) root.errorText = "No se pudo iniciar el cliente: " + (clientStartError.text.trim() || "autorización cancelada o servicio no disponible")
            else { root.statusText = "Conectando con VInput…"; if (root.isOpen && !vinputWatch.running) vinputWatch.running = true }
        }
    }
    Process {
        id: vinputDisconnect
        command: ["vinput", "ipc", "-sock", "/run/vinput/client.sock", "disconnect"]
        stderr: StdioCollector { id: disconnectError }
        stdout: SplitParser { onRead: data => { try { let response = JSON.parse(data); if (response.error) root.errorText = "VInput: " + response.error } catch (e) { root.errorText = "Respuesta inválida de VInput" } } }
        onExited: function(code) {
            if (code !== 0) root.errorText = "No se pudo desconectar VInput: " + (disconnectError.text.trim() || "socket no disponible")
            else if (!root.errorText) root.statusText = "Cliente VInput desconectado"
        }
    }
    function streamFinished(code, stopped) {
        if (disconnectPending) { disconnectPending = false; if (vinputAvailable) vinputDisconnect.running = true; else errorText = "Monitor detenido; socket del cliente no disponible" }
        if (code !== 0 && !stopped) { controller.hudOpen = true; errorText = "No se pudo iniciar el monitor" }
        if (isOpen && !monitorStatus.running) monitorStatus.running = true
    }
    Process {
        id: monitorStatus
        command: ["vinput", "display", "status"]
        stdout: StdioCollector { id: monitorStatusOutput }
        onExited: function(code) {
            if (code !== 0) { root.monitorState = "ASUS no disponible"; return }
            try {
                let state = JSON.parse(monitorStatusOutput.text)
                root.monitorState = (state.ready ? "Monitor listo" : (state.output_present ? "Preparando monitor" : "Monitor apagado")) + (state.sunshine_running ? " • Sunshine activo" : " • Sunshine inactivo")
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
    Process {
        id: terminalCheck
        command: ["sh", "-c", "command -v foot >/dev/null 2>&1"]
        onExited: function(code) {
            if (code !== 0) { root.errorText = "No se encontró foot. Instálalo para abrir la terminal."; return }
            // The overlay is above normal windows; hide it so foot is visible.
            root.controller.hudOpen = false
            Quickshell.execDetached(["foot"])
        }
    }
    Process { id: brightRead; command: ["sh", "-c", "command -v brightnessctl >/dev/null 2>&1 || exit 127; exec brightnessctl -m"]; onExited: function(code) { if (code === 127) root.brightnessAvailable = false }; stdout: StdioCollector { onStreamFinished: { let a = text.trim().split(","); if (a.length > 3 && !isNaN(parseInt(a[3]))) root.brightness = parseInt(a[3]) } } }
    Process { id: volumeRead; command: ["wpctl", "get-volume", "@DEFAULT_AUDIO_SINK@"]; stdout: StdioCollector { onStreamFinished: { let m = text.match(/Volume:\s*([0-9.]+)/); if (m) root.volume = Math.round(Number(m[1]) * 100) } } }
    Process { id: nightCheck; command: ["sh", "-c", "command -v wlsunset >/dev/null || exit; if pgrep -x wlsunset >/dev/null; then echo on; else echo off; fi"]; stdout: StdioCollector { onStreamFinished: { root.nightAvailable = text.trim().length > 0; root.nightOn = text.trim() === "on" } } }

    FileDialog {
        id: wallpaperPicker
        title: "Elegir fondo de pantalla"
        currentFolder: "file://" + Quickshell.env("HOME") + "/Pictures/Wallpapers"
        nameFilters: ["Imágenes (*.png *.jpg *.jpeg *.webp)"]
        onAccepted: { Theme.wallpaperPath = selectedFile.toString(); Theme.save() }
    }
    Item {
        anchors.fill: parent
        Canvas {
            id: cutout
            anchors.fill: parent
            opacity: root.reveal
            transform: Scale { origin.x: cutout.width / 2; origin.y: cutout.height / 2; xScale: 1 + (1 - root.reveal) * 0.025; yScale: xScale }
            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()
            onPaint: {
                let ctx = getContext("2d")
                ctx.reset()
                ctx.fillStyle = Qt.rgba(root.frameColor.r, root.frameColor.g, root.frameColor.b, Math.max(0, Math.min(1, Theme.frameOpacity)))
                ctx.fillRect(0, 0, width, height)
                // Paint the cutout once per geometry change; the scene graph
                // transforms the cached texture during the opening animation.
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
            opacity: root.reveal
            transform: [
                Scale { origin.x: content.width / 2; origin.y: content.height / 2; xScale: 1 + (1 - root.reveal) * 0.025; yScale: xScale }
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
                    id: statusBar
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
                    implicitWidth: root.settingsOpen ? Math.min(parent.width - 32, 460) : 104
                    implicitHeight: root.settingsOpen ? Math.min(parent.height - 32, settingsColumn.implicitHeight + 48) : 104
                    width: implicitWidth; height: implicitHeight
                    Behavior on implicitWidth { NumberAnimation { duration: 320; easing.type: Easing.OutExpo } }
                    Behavior on implicitHeight { NumberAnimation { duration: 320; easing.type: Easing.OutExpo } }
                    visible: opacity > 0
                    opacity: root.settingsOpen ? 1 : 0
                    enabled: root.settingsOpen
                    Behavior on opacity { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                    transform: [
                        Scale { origin.x: settingsPopup.width; origin.y: settingsPopup.height / 2; xScale: root.settingsOpen ? 1 : 0.85; yScale: xScale; Behavior on xScale { NumberAnimation { duration: 240; easing.type: Easing.OutBack } } },
                        Translate { x: root.settingsOpen ? 0 : 16; Behavior on x { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } } }
                    ]
                    radius: root.settingsOpen ? 28 : 32; color: root.settingsOpen ? ColorService.bgBase : ColorService.accentDim; border.width: 1; border.color: ColorService.outline
                    Behavior on radius { NumberAnimation { duration: 320; easing.type: Easing.OutExpo } }
                    Behavior on color { ColorAnimation { duration: 320 } }
                    MouseArea { anchors.fill: parent }
                    ScrollView {
                        id: settingsScroll
                        anchors.fill: parent; anchors.margins: 24
                        clip: true
                        contentWidth: availableWidth
                        ColumnLayout {
                        id: settingsColumn
                        width: settingsScroll.availableWidth
                        spacing: 12
                        RowLayout { Layout.fillWidth: true
                            Text { Layout.fillWidth: true; text: "Configuraciones"; color: ColorService.textPrimary; font.family: Theme.fontMain; font.pixelSize: 22; font.bold: true }
                            Pill { label: "Cerrar"; onClicked: root.settingsOpen = false }
                        }
                        Text { text: "CONTROLES"; color: ColorService.textSecondary; font.family: Theme.fontMain; font.pixelSize: 11; font.letterSpacing: 1.2; font.bold: true }
                        QsSlider { enabled: root.brightnessAvailable; opacity: enabled ? 1 : 0.45; iconOn: "☀"; iconOff: "☀"; value: root.brightness; onSliderMoved: v => { root.brightness = Math.max(1, v); Quickshell.execDetached(["brightnessctl", "set", Math.round(root.brightness) + "%"]) } }
                        QsSlider { iconOn: "♪"; iconOff: "♪"; value: root.volume; onSliderMoved: v => { root.volume = v; Quickshell.execDetached(["wpctl", "set-volume", "@DEFAULT_AUDIO_SINK@", Math.round(v) + "%"]) } }
                        Text { text: "MONITOR"; color: ColorService.textSecondary; font.family: Theme.fontMain; font.pixelSize: 11; font.letterSpacing: 1.2; font.bold: true }
                        Rectangle {
                            Layout.fillWidth: true; implicitHeight: monitorInfo.implicitHeight + 24; radius: 18; color: ColorService.bgElevated
                            ColumnLayout {
                                id: monitorInfo; anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 } spacing: 10
                                Text { Layout.fillWidth: true; text: monitorPair.running ? "Emparejando…" : root.monitorState; color: ColorService.textPrimary; font.family: Theme.fontMain; font.pixelSize: 13; elide: Text.ElideRight }
                                RowLayout {
                                    Layout.fillWidth: true; spacing: 8
                                    Pill { icon: "link"; enabled: !monitorPair.running && !controller.stream.running; opacity: enabled ? 1 : 0.45; label: "Emparejar"; onClicked: { root.errorText = ""; monitorPair.running = true } }
                                    Pill { icon: "tune"; label: "Pantalla"; onClicked: root.loadDisplayConfig() }
                                    Item { Layout.fillWidth: true }
                                }
                            }
                        }
                        Text { text: "APARIENCIA"; color: ColorService.textSecondary; font.family: Theme.fontMain; font.pixelSize: 11; font.letterSpacing: 1.2; font.bold: true }
                        RowLayout { Layout.fillWidth: true
                            Text { text: "Tema oscuro"; color: ColorService.textPrimary; font.family: Theme.fontMain; font.pixelSize: 13; Layout.fillWidth: true }
                            M3Switch { checked: Theme.colorMode === "dark"; onToggled: { Theme.colorMode = checked ? "light" : "dark"; Theme.save() } }
                            Item { Layout.preferredWidth: 8 }
                            Pill { label: "A−"; onClicked: { Theme.uiScale = Math.max(0.75, Math.round((Theme.uiScale - 0.1) * 10) / 10); Theme.save() } }
                            Pill { label: "A+"; onClicked: { Theme.uiScale = Math.min(1.4, Math.round((Theme.uiScale + 0.1) * 10) / 10); Theme.save() } }
                        }
                        Text { text: "Opacidad del marco  " + Math.round(Theme.frameOpacity * 100) + "%"; color: ColorService.textPrimary; font.family: Theme.fontMain; font.pixelSize: 13 }
                        QsSlider { iconOn: "◐"; iconOff: "◐"; value: Math.round(Theme.frameOpacity * 100); onSliderMoved: v => { Theme.frameOpacity = Math.max(0, Math.min(1, v / 100)); appearanceSave.restart() } }
                        RowLayout { Layout.fillWidth: true
                            Pill { icon: "image"; label: "Elegir fondo"; onClicked: wallpaperPicker.open() }
                            Pill { icon: "restart_alt"; label: "Restablecer"; onClicked: { Theme.wallpaperPath = ""; Theme.save() } }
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
                            Pill { icon: "terminal"; label: "Terminal"; enabled: !terminalCheck.running; onClicked: { root.errorText = ""; terminalCheck.running = true } }
                        }
                        }
                    }
                }
                Rectangle {
                    id: displayConfigPanel
                    anchors.fill: settingsPopup
                    visible: root.settingsOpen && root.displayConfigOpen
                    radius: 28; color: ColorService.bgBase; border.width: 1; border.color: ColorService.outline
                    MouseArea { anchors.fill: parent }
                    ColumnLayout {
                        anchors.fill: parent; anchors.margins: 20; spacing: 10
                        RowLayout {
                            Layout.fillWidth: true
                            Text { Layout.fillWidth: true; text: "Pantalla VInput"; font.family: Theme.fontMain; font.pixelSize: 20; font.bold: true; color: ColorService.textPrimary }
                            Pill { label: "Volver"; onClicked: root.displayConfigOpen = false }
                        }
                        ScrollView {
                            Layout.fillWidth: true; Layout.fillHeight: true; clip: true
                            contentWidth: availableWidth
                            ColumnLayout {
                                width: parent.width; spacing: 9
                                Text { Layout.fillWidth: true; text: "Los cambios se aplican al iniciar la próxima conexión."; wrapMode: Text.Wrap; color: ColorService.textSecondary; font.family: Theme.fontMain; font.pixelSize: 12; Layout.bottomMargin: 4 }
                                Repeater {
                                    model: root.displayFields
                                    delegate: Rectangle {
                                        id: fieldCard
                                        required property string modelData
                                        Layout.fillWidth: true
                                        implicitHeight: fieldLayout.implicitHeight + 22
                                        radius: 16
                                        color: ColorService.bgElevated
                                        ColumnLayout {
                                            id: fieldLayout
                                            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 11 }
                                            spacing: 6
                                            RowLayout {
                                                Layout.fillWidth: true
                                                Text { Layout.fillWidth: true; text: root.fieldLabels[fieldCard.modelData] || fieldCard.modelData; color: ColorService.textPrimary; font.family: Theme.fontMain; font.bold: true; font.pixelSize: 13; elide: Text.ElideRight }
                                                Text { text: fieldCard.modelData; color: ColorService.textSecondary; font.family: Theme.fontMain; font.pixelSize: 10 }
                                            }
                                            TextField {
                                                Layout.fillWidth: true; implicitHeight: 40; selectByMouse: true
                                                text: root.displayDraft[fieldCard.modelData] === undefined ? "" : String(root.displayDraft[fieldCard.modelData])
                                                color: ColorService.textPrimary; font.family: Theme.fontMain; font.pixelSize: 13
                                                placeholderText: ["vsync", "absolute_mouse", "audio"].includes(fieldCard.modelData) ? "true / false" : ""
                                                leftPadding: 12; rightPadding: 12
                                                background: Rectangle { color: ColorService.bgBase; radius: 11; border.width: parent.activeFocus ? 2 : 1; border.color: parent.activeFocus ? ColorService.accent : ColorService.outline }
                                                onTextEdited: { root.displayDraft[fieldCard.modelData] = text }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        Text { Layout.fillWidth: true; text: root.displayConfigMessage; color: ColorService.textSecondary; font.family: Theme.fontMain; font.pixelSize: 11; wrapMode: Text.Wrap }
                        Pill { label: "Guardar"; onClicked: root.saveDisplayConfig() }
                    }
                }
                Text { anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 24; bottomMargin: 100 } visible: root.errorText !== ""; text: root.errorText; wrapMode: Text.Wrap; color: ColorService.danger; font.family: Theme.fontMain }
            }
            Rectangle {
                id: powerCard
                x: canvas.width - width - 16
                y: Math.max(0, Math.min(content.height - height, powerButton.mapToItem(content, 0, powerButton.height / 2).y - height / 2))
                width: root.powerOpen ? 230 : 104
                height: root.powerOpen ? powerActions.implicitHeight + 24 : 104
                radius: root.powerOpen ? 26 : 32
                color: ColorService.bgBase
                border.width: 1; border.color: ColorService.outline
                opacity: root.powerOpen ? 1 : 0
                visible: opacity > 0
                enabled: root.powerOpen
                clip: true
                transformOrigin: Item.Right
                scale: root.powerOpen ? 1 : 0.86
                Behavior on width { NumberAnimation { duration: 280; easing.type: Easing.OutExpo } }
                Behavior on height { NumberAnimation { duration: 280; easing.type: Easing.OutExpo } }
                Behavior on opacity { NumberAnimation { duration: 200 } }
                Behavior on scale { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
                MouseArea { anchors.fill: parent }
                Column {
                    id: powerActions
                    anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: 12 }
                    spacing: 6
                    ActionRow { icon: "link_off"; label: "Desconectar VInput"; onClicked: { root.errorText = ""; root.disconnectClient(); root.powerOpen = false } }
                    ActionRow { icon: "restart_alt"; label: "Reiniciar"; onClicked: Quickshell.execDetached(["systemctl", "reboot"]) }
                    ActionRow { icon: "power_settings_new"; label: "Apagar"; onClicked: Quickshell.execDetached(["systemctl", "poweroff"]) }
                    ActionRow { icon: "bedtime"; label: "Suspender"; onClicked: Quickshell.execDetached(["systemctl", "suspend"]) }
                }
            }
            Column {
                move: Transition { NumberAnimation { properties: "y"; duration: 320; easing.type: Easing.OutExpo } }
                anchors { left: canvas.right; right: parent.right; verticalCenter: parent.verticalCenter }
                spacing: Math.max(4, Math.min(24, (parent.height - 4 * (root.buttonSize + 26) - 40) / 5))
                Fab { entryOrder: 0; anchors.horizontalCenter: parent.horizontalCenter; active: root.vinputConnected; icon: root.vinputPaused ? "link" : "link_off"; label: !root.vinputAvailable ? "Iniciar cliente" : (root.vinputPaused ? "Reanudar" : "Pausar"); enabled: !vinputToggle.running && !clientStart.running && !serviceCheck.running; onClicked: { root.errorText = ""; if (root.vinputAvailable) vinputToggle.running = true; else serviceCheck.running = true } }
                Fab { entryOrder: 1; anchors.horizontalCenter: parent.horizontalCenter; active: controller.stream.running; enabled: !root.monitorStopping && !monitorPair.running; icon: "desktop_windows"; label: root.monitorStopping ? "Cerrando…" : (controller.stream.running ? "Detener monitor" : "Monitor"); onClicked: { root.errorText = ""; if (controller.stream.running) { root.controller.stopStream() } else { root.controller.lastStreamError = ""; controller.stream.running = true; root.controller.hudOpen = false } } }
                Fab { id: powerButton; entryOrder: 2; active: root.powerOpen; anchors.horizontalCenter: parent.horizontalCenter; icon: "power_settings_new"; label: "Power"; onClicked: { root.powerOpen = !root.powerOpen; root.settingsOpen = false } }
                Fab { id: settingsButton; entryOrder: 3; active: root.settingsOpen; anchors.horizontalCenter: parent.horizontalCenter; icon: "settings"; label: "Configuraciones"; onClicked: { root.settingsOpen = !root.settingsOpen; root.powerOpen = false } }
                Pill { anchors.horizontalCenter: parent.horizontalCenter; label: "Cerrar menú"; onClicked: root.controller.hudOpen = false }
            }
        }
    }
    component Pill: Rectangle {
        id: pill
        property string label: ""
        property string icon: ""
        signal clicked()
        implicitWidth: pillContents.implicitWidth + 24; implicitHeight: 40; radius: 20
        color: pillArea.containsMouse ? ColorService.bgHover : ColorService.accentDim
        Behavior on color { ColorAnimation { duration: 160 } }
        Row {
            id: pillContents; anchors.centerIn: parent; spacing: 7
            Image { visible: pill.icon !== ""; width: visible ? 16 : 0; height: 16; anchors.verticalCenter: parent.verticalCenter; source: visible ? "../assets/icons/" + pill.icon + ".svg" : ""; sourceSize.width: 32; sourceSize.height: 32 }
            Text { text: pill.label; color: ColorService.accentOnDim; font.family: Theme.fontMain; font.pixelSize: 12; anchors.verticalCenter: parent.verticalCenter }
        }
        MouseArea { id: pillArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: pill.clicked() }
    }
    component Fab: Item {
        id: fab
        property string icon: ""
        property string label: ""
        property bool active: false
        property int entryOrder: 0
        property real entryProgress: 0
        signal clicked()
        width: Math.max(root.buttonSize, 140 * Theme.uiScale); height: root.buttonSize + 26
        opacity: entryProgress * (enabled ? 1 : 0.45)
        transform: Translate { x: 36 * (1 - fab.entryProgress) }
        Behavior on entryProgress { NumberAnimation { duration: 280; easing.type: Easing.OutExpo } }
        Timer { id: entryDelay; interval: 1 + fab.entryOrder * 35; onTriggered: if (root.animationReady) fab.entryProgress = 1 }
        Component.onCompleted: if (root.animationReady) entryDelay.restart()
        Connections { target: root; function onAnimationReadyChanged() { if (root.animationReady) entryDelay.restart(); else { entryDelay.stop(); fab.entryProgress = 0 } } }
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter; width: root.buttonSize; height: width; radius: 32 * width / 104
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
