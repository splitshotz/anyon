import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

// A question or a message in the middle of the window: an alert of macOS, on glass.
Popup {
    id: root
    property string title
    property string message
    property var app: null // whose icon to show; Anyon's own without one
    default property alias content: inner.data
    property alias buttons: row.data
    property int wide: 300
    property Backdrop behind
    parent: Overlay.overlay
    anchors.centerIn: parent
    width: Math.min(wide, parent ? parent.width - 32 : wide)
    height: Math.min(implicitHeight, parent ? parent.height - 32 : implicitHeight)
    modal: true
    focus: true
    padding: 18
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    background: Glass { behind: root.behind; radius: 26; large: true; presence: root.opened ? 1 : 0.4; Behavior on presence { NumberAnimation { duration: 220 } } }
    Overlay.modal: Rectangle { color: Theme.shade }
    enter: Transition {
        NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 120 }
        NumberAnimation { property: "scale"; from: 1.08; to: 1; duration: 220; easing.type: Easing.OutCubic }
    }
    exit: Transition { NumberAnimation { property: "opacity"; to: 0; duration: 100 } }
    contentItem: ColumnLayout {
        spacing: 6
        Accessible.role: Accessible.Dialog
        Accessible.name: root.title + ". " + root.message
        AppIcon { visible: !!root.app?.id; app: root.app ?? {}; implicitWidth: 56; implicitHeight: 56; Layout.leftMargin: -3 }
        Image {
            visible: !root.app?.id
            source: "anyon.svg"
            sourceSize: Qt.size(56 * Screen.devicePixelRatio, 56 * Screen.devicePixelRatio)
            Layout.preferredWidth: 56; Layout.preferredHeight: 56
            Accessible.ignored: true
        }
        Words { Layout.fillWidth: true; Layout.topMargin: 4; text: root.title; weight: Font.Bold; wrapMode: Text.Wrap }
        Words { Layout.fillWidth: true; visible: text; text: root.message; lineHeight: 1.15; wrapMode: Text.Wrap }
        ColumnLayout { id: inner; Layout.fillWidth: true; spacing: 8 }
        RowLayout { id: row; Layout.fillWidth: true; Layout.topMargin: 10; spacing: 8; uniformCellSizes: true }
    }
}
