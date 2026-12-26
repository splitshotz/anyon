import QtQuick
import QtQuick.Controls.Basic

AbstractButton {
    id: root
    property string glyph
    property bool filled: false
    property color ink: Theme.text
    implicitWidth: 30
    implicitHeight: 30
    Accessible.role: Accessible.Button
    Accessible.name: text
    Keys.onReturnPressed: click()
    Keys.onEnterPressed: click()
    ToolTip.text: text
    ToolTip.visible: hovered && text
    ToolTip.delay: 700
    contentItem: Item { Glyph { anchors.centerIn: parent; path: root.glyph; filled: root.filled; color: root.ink } }
    background: Rectangle {
        radius: Theme.radius
        color: root.down ? Theme.pressed : root.hovered ? Theme.hover : "transparent"
        border.width: root.visualFocus ? 2 : 0
        border.color: Theme.accent
    }
}
