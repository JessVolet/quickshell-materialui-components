import QtQuick
import QtQuick.Layouts
import ".."
import "../services"

Rectangle {
        id: slRow
        property string iconOn: ""
        property string iconOff: ""
        property bool muted: false
        property real value: 50
        property bool hasDetail: false 
        signal sliderMoved(real v)
        signal iconClicked()
        signal detailClicked() 

        Layout.fillWidth: true
        implicitHeight: 52
        radius: 24
        color: ColorService.bgElevated
        clip: true
        Behavior on color { ColorAnimation { duration: 200 } }

        Rectangle {
            id: filledTrack
            height: parent.height
            radius: parent.radius
            width: Math.max(parent.height, Math.min(parent.width, parent.width * (slRow.value / 100.0)))
            color: slRow.muted ? ColorService.textSecondary : ColorService.accent
            Behavior on color { ColorAnimation { duration: 200 } }
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            spacing: 8

            Text {
                text: slRow.muted ? slRow.iconOff : slRow.iconOn
                font.family: Theme.fontIcon
                font.pixelSize: 18
                color: (slRow.value > 15) ? "#182333" : ColorService.textPrimary
                Behavior on color { ColorAnimation { duration: 200 } }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: slRow.iconClicked()
                }
            }

            Item {
                id: track
                Layout.fillWidth: true
                Layout.fillHeight: true

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    preventStealing: true

                    function calculateAndEmit(mouseX) {
                        let pct = Math.max(0, Math.min(100, Math.round((mouseX / track.width) * 100)));
                        slRow.sliderMoved(pct);
                    }

                    onPressed: (mouse) => calculateAndEmit(mouse.x)
                    onPositionChanged: (mouse) => {
                        if (pressed) calculateAndEmit(mouse.x);
                    }
                }
            }

            Text {
                text: Math.round(slRow.value) + "%"
                color: (slRow.value > 85) ? "#182333" : ColorService.textPrimary
                font.family: Theme.fontMain
                font.pixelSize: 12
                font.bold: true
            }

            Text {
                visible: slRow.hasDetail
                text: "❯"
                font.family: Theme.fontMain
                font.pixelSize: 11
                font.bold: true
                color: (slRow.value > 92) ? ColorService.bgBase : ColorService.textSecondary
                MouseArea {
                    anchors.fill: parent
                    anchors.margins: -6
                    cursorShape: Qt.PointingHandCursor
                    onClicked: slRow.detailClicked()
                }
            }
        }
    }
