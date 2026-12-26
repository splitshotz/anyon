import QtQuick
import QtQuick.Controls.Basic

Button {
    id: root
    property bool primary: false
    property bool danger: false
    property string glyph
    readonly property color ink: primary ? Theme.accentInk : danger ? Theme.danger : Theme.text
    font.pixelSize: Theme.body
    font.weight: primary ? Font.DemiBold : Font.Medium
    padding: 0
    leftPadding: glyph ? 12 : 16
    rightPadding: 16
    implicitHeight: 36
    opacity: enabled ? 1 : 0.5
    Accessible.name: text
    Keys.onReturnPressed: click()
    Keys.onEnterPressed: click()
    contentItem: Row {
        spacing: 7
        Glyph { visible: root.glyph; path: root.glyph; color: root.ink; anchors.verticalCenter: parent.verticalCenter }
        Text { text: root.text; font: root.font; color: root.ink; anchors.verticalCenter: parent.verticalCenter }
    }
    background: Rectangle {
        radius: Theme.radius
        color: root.primary && root.danger ? (root.hovered || root.down ? Qt.darker(Theme.danger, 1.12) : Theme.danger)
            : root.primary ? (root.hovered || root.down ? Theme.accentHover : Theme.accent)
            : root.down ? Theme.pressed : root.hovered ? Theme.hover : Theme.surface
        border.width: root.primary ? 0 : 1
        border.color: Theme.line
        Rectangle {
            anchors.fill: parent; anchors.margins: -3
            radius: parent.radius + 3
            color: "transparent"
            border.width: 2; border.color: Theme.accent
            visible: root.visualFocus
        }
    }
}
