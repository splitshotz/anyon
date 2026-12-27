import QtQuick
import QtQuick.Controls.Basic

MenuItem {
    id: root
    property bool danger: false
    property string glyph
    readonly property color ink: highlighted && enabled ? Theme.accentInk : danger ? Theme.dangerText : Theme.text
    implicitHeight: 28
    leftPadding: 10; rightPadding: 10
    opacity: enabled ? 1 : 0.4
    font.family: Theme.family
    font.pixelSize: Theme.body
    contentItem: Item {
        Glyph { width: 15; height: 15; anchors.verticalCenter: parent.verticalCenter; path: root.glyph; color: root.ink }
        Words { x: 24; anchors.verticalCenter: parent.verticalCenter; text: root.text; color: root.ink }
    }
    background: Rectangle { radius: 8; color: root.highlighted && root.enabled ? Theme.accent : "transparent" }
}
