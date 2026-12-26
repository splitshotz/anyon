import QtQuick
import QtQuick.Controls.Basic

MenuItem {
    id: root
    property bool danger: false
    implicitHeight: 34
    leftPadding: 12; rightPadding: 12
    font.pixelSize: Theme.body
    contentItem: Text { text: root.text; font: root.font; color: root.danger ? Theme.danger : Theme.text; verticalAlignment: Text.AlignVCenter }
    background: Rectangle { x: 4; width: root.width - 8; height: root.height; radius: 6; color: root.highlighted ? Theme.hover : "transparent" }
}
