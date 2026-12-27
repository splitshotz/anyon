import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

AbstractButton {
    id: root
    property string note
    checkable: true
    implicitHeight: row.implicitHeight
    Accessible.role: Accessible.CheckBox
    Accessible.name: text
    Accessible.description: note
    Accessible.checked: checked
    opacity: enabled ? 1 : 0.5
    contentItem: RowLayout {
        id: row
        spacing: 16
        ColumnLayout {
            spacing: 3
            Words { text: root.text; Layout.fillWidth: true; wrapMode: Text.Wrap }
            Words { visible: text; text: root.note; color: Theme.faint; font.pixelSize: Theme.small; lineHeight: 1.2; Layout.fillWidth: true; wrapMode: Text.Wrap }
        }
        Rectangle {
            id: track
            Layout.alignment: Qt.AlignTop
            implicitWidth: 54; implicitHeight: 24; radius: 12
            color: root.checked ? Theme.accent : Theme.track
            Behavior on color { ColorAnimation { duration: 160 } }
            Rectangle {
                width: root.down ? 36 : 32; height: 20; radius: 10
                x: root.checked ? track.width - width - 2 : 2
                y: 2
                color: "white"
                Behavior on x { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                Behavior on width { NumberAnimation { duration: 120 } }
            }
            Rectangle { anchors.fill: parent; anchors.margins: -3; radius: height / 2; color: "transparent"; border.width: 3; border.color: Theme.accent; opacity: 0.6; visible: root.visualFocus }
        }
    }
}
