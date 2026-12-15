import QtQuick
import ".."
import "../services"

Rectangle {
        id: action
        property string icon: ""
        property string label: ""
        signal clicked()
        width: parent.width; height: 44; radius: 14
        color: actionMouse.containsMouse ? ColorService.bgHover : ColorService.bgElevated
        Behavior on color { ColorAnimation { duration: 140 } }
        Row {
            anchors { left: parent.left; verticalCenter: parent.verticalCenter; leftMargin: 12 } spacing: 12
            Image { width: 20; height: 20; source: "../assets/icons/" + action.icon + ".svg"; sourceSize.width: 40; sourceSize.height: 40 }
            Text { text: action.label; color: ColorService.textPrimary; font.family: Theme.fontMain; font.pixelSize: 13; anchors.verticalCenter: parent.verticalCenter }
        }
        MouseArea { id: actionMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: action.clicked() }
    }

