import QtQuick
import QtQuick.Controls.Basic

// The search field of a tool bar, on glass
TextField {
    id: root
    property Backdrop behind
    implicitHeight: 36
    implicitWidth: 200
    leftPadding: 34; rightPadding: clear.visible ? 30 : 14
    color: Theme.text
    placeholderText: "Search"
    placeholderTextColor: Theme.faint
    font.family: Theme.family
    font.pixelSize: Theme.body
    Accessible.name: placeholderText
    selectByMouse: true
    selectionColor: Theme.accent
    selectedTextColor: Theme.accentInk
    verticalAlignment: TextInput.AlignVCenter
    background: Glass {
        behind: root.behind
        Rectangle { anchors.fill: parent; radius: height / 2; color: "transparent"; border.width: 3; border.color: Theme.accent; opacity: root.activeFocus ? 0.6 : 0 }
        Glyph { x: 12; anchors.verticalCenter: parent.verticalCenter; width: 15; height: 15; color: Theme.faint; path: "M7 2.5a4.5 4.5 0 1 0 0 9a4.5 4.5 0 1 0 0-9zM10.5 10.5L14 14" }
    }
    GlyphButton {
        id: clear
        visible: root.text
        anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
        implicitWidth: 24; implicitHeight: 24
        focusPolicy: Qt.NoFocus
        text: "Clear"
        ink: Theme.faint
        glyph: "M4.5 4.5l7 7M11.5 4.5l-7 7"
        onClicked: root.clear()
    }
}
