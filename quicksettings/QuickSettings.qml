import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import Qt.labs.folderlistmodel
import QtQuick.Dialogs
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
    property real brightness: 50
    property real volume: 50
    property url defaultWallpaper: ""
    property string statusText: "Consultando VInput…"
    property string errorText: ""
    // Override on the QuickSettings instance for another host or streaming client.
    property var monitorCommand: ["moonlight", "stream", "10.0.0.1"]

    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    visible: isOpen || closeDelay.running
    onIsOpenChanged: {
        if (isOpen) {
            closeDelay.stop()
            errorText = ""
            refresh()
            if (!vinputWatch.running) vinputWatch.running = true
        } else {
            vinputWatch.running = false
            settingsOpen = false
            powerOpen = false
            closeDelay.restart()
        }
    }
    function refresh() {
        if (!brightRead.running) brightRead.running = true
        if (!volumeRead.running) volumeRead.running = true
        if (!nightCheck.running) nightCheck.running = true
    }
    Timer { id: closeDelay; interval: 290 }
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
    Process { id: brightRead; command: ["brightnessctl", "-m"]; stdout: StdioCollector { onStreamFinished: { let a = text.trim().split(","); if (a.length > 3 && !isNaN(parseInt(a[3]))) root.brightness = parseInt(a[3]) } } }
    Process { id: volumeRead; command: ["wpctl", "get-volume", "@DEFAULT_AUDIO_SINK@"]; stdout: StdioCollector { onStreamFinished: { let m = text.match(/Volume:\s*([0-9.]+)/); if (m) root.volume = Math.round(Number(m[1]) * 100) } } }
    Process { id: nightCheck; command: ["sh", "-c", "command -v wlsunset >/dev/null || exit; if pgrep -x wlsunset >/dev/null; then echo on; else echo off; fi"]; stdout: StdioCollector { onStreamFinished: { root.nightAvailable = text.trim().length > 0; root.nightOn = text.trim() === "on" } } }

    Loader {
        active: root.isOpen && Theme.wallpaperPath === ""
        sourceComponent: Component {
            FolderListModel {
                folder: "file://" + Quickshell.env("HOME") + "/Pictures/Wallpapers"
                nameFilters: ["*.jpg", "*.jpeg", "*.png", "*.webp", "*.JPG", "*.JPEG", "*.PNG", "*.WEBP"]
                showDirs: false
                sortField: FolderListModel.Name
                onStatusChanged: if (status === FolderListModel.Ready) root.defaultWallpaper = count > 0 ? get(0, "fileUrl") : ""
                onCountChanged: if (status === FolderListModel.Ready) root.defaultWallpaper = count > 0 ? get(0, "fileUrl") : ""
            }
        }
    }
    FileDialog {
        id: wallpaperPicker
        title: "Elegir fondo de pantalla"
        currentFolder: "file://" + Quickshell.env("HOME") + "/Pictures/Wallpapers"
        nameFilters: ["Imágenes (*.png *.jpg *.jpeg *.webp)"]
        onAccepted: { Theme.wallpaperPath = selectedFile.toString(); Theme.save() }
    }
    Rectangle {
        anchors.fill: parent
        color: "#b3000000"
        opacity: root.isOpen ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 280 } }
        MouseArea { anchors.fill: parent; onClicked: root.isOpen = false }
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
                color: Qt.alpha(ColorService.bgSurface, 0.94)
                Behavior on color { ColorAnimation { duration: 240 } }
                ClippingRectangle {
                    anchors.fill: parent
                    anchors.margins: 2
                    radius: 26
                    color: ColorService.bgSurface
                    Rectangle {
                        anchors.fill: parent
                        gradient: Gradient {
                            GradientStop { position: 0; color: ColorService.bgSurface }
                            GradientStop { position: 1; color: ColorService.accentDim }
                        }
                    }
                    Image {
                        anchors.fill: parent
                        source: Theme.wallpaperPath !== "" ? Theme.wallpaperPath : root.defaultWallpaper
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        cache: true
                        sourceSize.width: Math.max(1, Math.ceil(width))
                        sourceSize.height: Math.max(1, Math.ceil(height))
                    }
                    Rectangle { anchors.fill: parent; color: "#38000000" }
                }
                MouseArea { anchors.fill: parent }
                Rectangle {
                    anchors { left: parent.left; bottom: parent.bottom; margins: 24 }
                    width: parent.width - 48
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
                        QsSlider { iconOn: "☀"; iconOff: "☀"; value: root.brightness; onSliderMoved: v => { root.brightness = Math.max(1, v); Quickshell.execDetached(["brightnessctl", "set", Math.round(root.brightness) + "%"]) } }
                        QsSlider { iconOn: "♪"; iconOff: "♪"; value: root.volume; onSliderMoved: v => { root.volume = v; Quickshell.execDetached(["wpctl", "set-volume", "@DEFAULT_AUDIO_SINK@", Math.round(v) + "%"]) } }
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
                            Pill { label: "Elegir fondo"; onClicked: wallpaperPicker.open() }
                            Pill { visible: Theme.wallpaperPath !== ""; label: "Restablecer"; onClicked: { Theme.wallpaperPath = ""; Theme.save() } }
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
                spacing: Math.max(4, Math.min(24, (parent.height - 4 * (root.buttonSize + 26)) / 5))
                Fab { anchors.horizontalCenter: parent.horizontalCenter; active: root.vinputConnected; icon: root.vinputPaused ? "link" : "link_off"; label: !root.vinputAvailable ? "Cliente no disponible" : (root.vinputPaused ? "Reanudar" : "Pausar"); enabled: root.vinputAvailable && !vinputToggle.running; onClicked: { root.errorText = ""; vinputToggle.running = true } }
                Fab { anchors.horizontalCenter: parent.horizontalCenter; icon: "desktop_windows"; label: "Monitor"; onClicked: { root.isOpen = false; Quickshell.execDetached(root.monitorCommand) } }
                Fab { id: powerButton; active: root.powerOpen; anchors.horizontalCenter: parent.horizontalCenter; icon: "power_settings_new"; label: "Power"; onClicked: { root.powerOpen = !root.powerOpen; root.settingsOpen = false } }
                Fab { id: settingsButton; active: root.settingsOpen; anchors.horizontalCenter: parent.horizontalCenter; icon: "settings"; label: "Configuraciones"; onClicked: { root.settingsOpen = !root.settingsOpen; root.powerOpen = false } }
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
