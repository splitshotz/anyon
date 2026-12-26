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
            sourceSize: Qt.size(72 * Screen.devicePixelRatio, 72 * Screen.devicePixelRatio)
            Layout.preferredWidth: 72; Layout.preferredHeight: 72
            Layout.alignment: Qt.AlignHCenter
            Accessible.ignored: true
        }
        Text {
            Layout.fillWidth: true
            Layout.topMargin: 18
            text: "Add your first Mac app"
            color: Theme.text
            font.pixelSize: 24
            font.weight: Font.DemiBold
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
            Words { text: "Download the Mac version of an app from its website. If it asks, pick Intel or Universal." }
            Step { text: "2" }
            Words { text: "Drag the downloaded file into this window, or choose it below." }
            Step { text: "3" }
            Words { text: "Click the app to open it." }
        }
        PushButton {
            Layout.topMargin: 26
            Layout.alignment: Qt.AlignHCenter
            text: "Choose a file"
            primary: true
            focus: true
            onClicked: root.chooseFile()
        }
        Text {
            Layout.fillWidth: true
            Layout.topMargin: 14
            text: "Works with .dmg and .zip files, and <a href='folder'>.app folders</a>."
            textFormat: Text.StyledText
            color: Theme.faint
            linkColor: Theme.accent
            font.pixelSize: Theme.small
            horizontalAlignment: Text.AlignHCenter
            onLinkActivated: root.chooseFolder()
            HoverHandler { enabled: parent.hoveredLink; cursorShape: Qt.PointingHandCursor }
        }
    }
    component Step: Rectangle {
        property alias text: number.text
        implicitWidth: 24; implicitHeight: 24; radius: 12
        color: "transparent"
        border.width: 1; border.color: Theme.outline
        Layout.alignment: Qt.AlignTop
        Text { id: number; anchors.centerIn: parent; color: Theme.text; font.pixelSize: Theme.small; font.weight: Font.DemiBold }
    }
    component Words: Text {
        Layout.preferredWidth: Math.min(360, root.width - 90)
        color: Theme.text
        font.pixelSize: 15
        lineHeight: 1.25
        wrapMode: Text.Wrap
    }
}
