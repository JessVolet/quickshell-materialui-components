import Quickshell
import Quickshell.Io
import QtQuick
import ".."

pragma Singleton

Item {
    id: root

    property string themePath: Quickshell.env("HOME") + "/.config/quickshell/colors.json"

    FileView {
        path: root.themePath
        watchChanges: true
        blockLoading: true
        onFileChanged: reload()

        JsonAdapter {
            id: jsonColors

            property string accent:        "#8ab4f8"
            property string accentDim:     "#283b5b"
            property string accentOnDim:   "#c0d8ff"
            property string bgBase:        "#1f1f23"
            property string bgSurface:     "#2b2d30"
            property string bgElevated:    "#3c4043"
            property string bgHover:       "#4a4e52"
            property string textPrimary:   "#e8eaed"
            property string textSecondary: "#9aa0a6"
            property string danger:        "#f28b82"
            property string success:       "#81c995"
            property string outline:       "#6b7280"
        }
    }

    readonly property color accent:        Theme.accentColor === "matugen" ? jsonColors.accent : Theme.accentColor
    readonly property color accentDim:     Theme.colorMode === "light" ? Qt.lighter(root.accent, 1.65) : Qt.darker(root.accent, 2.7)
    readonly property color accentOnDim:   Theme.colorMode === "light" ? "#17243b" : "#dbe8ff"
    readonly property color bgBase:        Theme.colorMode === "light" ? "#f4f6fc" : jsonColors.bgBase
    readonly property color bgSurface:     Theme.colorMode === "light" ? "#e4eaf5" : jsonColors.bgSurface
    readonly property color bgElevated:    Theme.colorMode === "light" ? "#d5e0f1" : jsonColors.bgElevated
    readonly property color bgHover:       Theme.colorMode === "light" ? "#c4d4ee" : jsonColors.bgHover
    readonly property color textPrimary:   Theme.colorMode === "light" ? "#182333" : jsonColors.textPrimary
    readonly property color textSecondary: Theme.colorMode === "light" ? "#526178" : jsonColors.textSecondary
    readonly property color danger:        jsonColors.danger
    readonly property color success:       jsonColors.success
    readonly property color outline:       jsonColors.outline

    readonly property string fontMain: "SF Pro Rounded"
    readonly property string fontIcon: "JetBrainsMono Nerd Font"

    readonly property int radiusSmall:  8
    readonly property int radiusMedium: 16
    readonly property int radiusLarge:  24
    readonly property int radiusPill:   999
}
