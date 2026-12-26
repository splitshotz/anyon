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
    opacity: enabled ? 1 : 0.6
    contentItem: RowLayout {
        id: row
        spacing: 24
        ColumnLayout {
            spacing: 4
            Text { text: root.text; color: Theme.text; font.pixelSize: Theme.body; font.weight: Font.Medium; Layout.fillWidth: true; wrapMode: Text.Wrap }
            Text { text: root.note; color: Theme.faint; font.pixelSize: 13; lineHeight: 1.25; Layout.fillWidth: true; wrapMode: Text.Wrap }
        }
        Rectangle {
            Layout.alignment: Qt.AlignTop
            implicitWidth: 42; implicitHeight: 24; radius: 12
            color: root.checked ? Theme.accent : "transparent"
            border.width: root.checked ? 0 : 1.5
            border.color: Theme.outline
            Rectangle {
                width: root.checked ? 18 : 14; height: width; radius: width / 2
                x: root.checked ? 21 : 5
                anchors.verticalCenter: parent.verticalCenter
                color: root.checked ? Theme.accentInk : Theme.outline
                Behavior on x { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
            }
            Rectangle { anchors.fill: parent; anchors.margins: -4; radius: 16; color: "transparent"; border.width: 2; border.color: Theme.accent; visible: root.visualFocus }
        }
    }
}
