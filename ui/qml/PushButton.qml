import QtQuick
import QtQuick.Controls.Basic

Button {
    id: root
    property bool primary: false
    property bool danger: false
    property bool large: false
    readonly property color ink: primary ? Theme.accentInk : danger ? Theme.dangerText : Theme.text
    readonly property color plain: primary ? (danger ? Theme.danger : Theme.accent) : Theme.button
    font.family: Theme.family
    font.pixelSize: Theme.body
    padding: 0
    leftPadding: large ? 20 : 14
    rightPadding: leftPadding
    implicitHeight: large ? 36 : 28
    opacity: enabled ? 1 : 0.5
    Accessible.name: text
    Keys.onReturnPressed: click()
    Keys.onEnterPressed: click()
    contentItem: Words { text: root.text; weight: Font.Medium; color: root.ink; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter; elide: Text.ElideRight }
    background: Rectangle {
        radius: height / 2
        color: !root.down ? root.plain : root.primary ? Qt.tint(root.plain, Theme.ink(0.2)) : Theme.buttonPressed
        Rectangle {
            anchors.fill: parent; anchors.margins: -3
            radius: height / 2
            color: "transparent"
            border.width: 3; border.color: Theme.accent; opacity: 0.6
            visible: root.visualFocus
        }
    }
}
