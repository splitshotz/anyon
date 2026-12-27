import QtQuick
import QtQuick.Layouts

Item {
    id: root
    signal chooseFile()
    signal chooseFolder()
    ColumnLayout {
        anchors.centerIn: parent
        width: Math.min(440, parent.width - 48)
        spacing: 0
        Image {
            source: "anyon.svg"
            sourceSize: Qt.size(88 * Screen.devicePixelRatio, 88 * Screen.devicePixelRatio)
            Layout.preferredWidth: 88; Layout.preferredHeight: 88
            Layout.alignment: Qt.AlignHCenter
            Accessible.ignored: true
        }
        Words {
            Layout.fillWidth: true
            Layout.topMargin: 14
            text: "Add Your First Mac App"
            font.pixelSize: 22
            weight: Font.Bold
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
        }
        GridLayout {
            Layout.topMargin: 22
            Layout.alignment: Qt.AlignHCenter
            columns: 2
            columnSpacing: 12
            rowSpacing: 12
            Step { text: "1" }
            Line { text: "Download the Mac version of an app from its website. If it asks, pick Intel or Universal." }
            Step { text: "2" }
            Line { text: "Drag the downloaded file into this window, or choose it below." }
            Step { text: "3" }
            Line { text: "Click the app to open it." }
        }
        PushButton {
            Layout.topMargin: 26
            Layout.alignment: Qt.AlignHCenter
            text: "Choose a File…"
            primary: true
            large: true
            focus: true
            onClicked: root.chooseFile()
        }
        Words {
            Layout.fillWidth: true
            Layout.topMargin: 12
            text: "Works with .dmg and .zip files, and <a href='folder'>.app folders</a>."
            textFormat: Text.StyledText
            color: Theme.faint
            linkColor: Theme.accentText
            font.pixelSize: Theme.small
            horizontalAlignment: Text.AlignHCenter
            onLinkActivated: root.chooseFolder()
            HoverHandler { enabled: parent.hoveredLink; cursorShape: Qt.PointingHandCursor }
        }
    }
    component Step: Rectangle {
        property alias text: number.text
        implicitWidth: 22; implicitHeight: 22; radius: 11
        color: Theme.accent
        Layout.alignment: Qt.AlignTop
        Words { id: number; anchors.centerIn: parent; color: Theme.accentInk; font.pixelSize: 12; weight: Font.DemiBold }
    }
    component Line: Words {
        Layout.preferredWidth: Math.min(340, root.width - 90)
        Layout.topMargin: 3
        lineHeight: 1.2
        wrapMode: Text.Wrap
    }
}
