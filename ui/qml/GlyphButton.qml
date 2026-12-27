import QtQuick
import QtQuick.Controls.Basic

// A round button with a drawing. In a tool bar it is made of glass and swells when pressed.
AbstractButton {
    id: root
    property string glyph
    property bool filled: false
    property color ink: Theme.text
    property Backdrop behind
    implicitWidth: behind ? 36 : 28
    implicitHeight: implicitWidth
    scale: behind && down ? 1.12 : 1
    Behavior on scale { SpringAnimation { spring: 5; damping: 0.28; epsilon: 0.002 } }
    Accessible.role: Accessible.Button
    Accessible.name: text
    Keys.onReturnPressed: click()
    Keys.onEnterPressed: click()
    ToolTip {
        id: tip
        text: root.text
        visible: root.hovered && text && !root.down
        delay: 900
        padding: 6; leftPadding: 9; rightPadding: 9
        contentItem: Words { text: tip.text; font.pixelSize: Theme.small }
        background: Rectangle { radius: 7; color: Theme.plate; border.width: 1; border.color: Theme.line }
    }
    contentItem: Item { Glyph { anchors.centerIn: parent; path: root.glyph; filled: root.filled; color: root.ink; opacity: root.enabled ? 1 : 0.4 } }
    background: Item {
        Loader {
            anchors.fill: parent
            active: root.behind
            sourceComponent: Glass { behind: root.behind; glow: root.down ? 1 : root.hovered ? 0.35 : 0; Behavior on glow { NumberAnimation { duration: 120 } } }
        }
        Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: root.behind ? "transparent" : root.down ? Theme.pressed : root.hovered ? Theme.hover : "transparent"
            border.width: root.visualFocus ? 3 : 0
            border.color: Theme.accent
        }
    }
}
