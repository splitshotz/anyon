import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

// A question or a message in the middle of the window.
Popup {
    id: root
    property string title
    property string message
    default property alias content: inner.data
    property alias buttons: row.data
    property int wide: 440
    parent: Overlay.overlay
    anchors.centerIn: parent
    width: Math.min(wide, parent ? parent.width - 32 : wide)
    height: Math.min(implicitHeight, parent ? parent.height - 32 : implicitHeight)
    modal: true
    focus: true
    padding: 24
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    background: Rectangle { color: Theme.surface; radius: 14; border.width: 1; border.color: Theme.line }
    Overlay.modal: Rectangle { color: Theme.shade }
    enter: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 110 } }
    exit: Transition { NumberAnimation { property: "opacity"; to: 0; duration: 80 } }
    contentItem: ColumnLayout {
        spacing: 10
        Accessible.role: Accessible.Dialog
        Accessible.name: root.title + ". " + root.message
        Text {
            Layout.fillWidth: true
            text: root.title
            textFormat: Text.PlainText
            color: Theme.text
            font.pixelSize: 18
            font.weight: Font.DemiBold
            wrapMode: Text.Wrap
        }
        Text {
            Layout.fillWidth: true
            visible: text
            text: root.message
            textFormat: Text.PlainText
            color: Theme.text
            font.pixelSize: Theme.body
            lineHeight: 1.25
            wrapMode: Text.Wrap
        }
        ColumnLayout { id: inner; Layout.fillWidth: true; spacing: 10 }
        RowLayout {
            id: row
            Layout.topMargin: 8
            Layout.alignment: Qt.AlignRight
            spacing: 10
        }
    }
}
