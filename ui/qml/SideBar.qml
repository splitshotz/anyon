import QtQuick
import QtQuick.Controls.Basic

// The floating side bar: which apps to list, and what is being added.
Item {
    id: root
    property Backdrop behind
    property real mirror
    property string scope
    signal chosen(string scope)
    signal hideWanted()
    Accessible.role: Accessible.PageTabList
    Accessible.name: "Library"

    Glass { anchors.fill: parent; behind: root.behind; radius: 18; large: true; fill: 0.95; mirror: root.mirror }
    MouseArea { anchors.fill: parent } // nothing below takes a click through the glass
    GlyphButton {
        id: hideButton
        anchors { right: parent.right; top: parent.top; margins: 8 }
        text: "Hide Sidebar"
        ink: Theme.faint
        glyph: "M3.5 3h9A1.5 1.5 0 0 1 14 4.5v7a1.5 1.5 0 0 1-1.5 1.5h-9A1.5 1.5 0 0 1 2 11.5v-7A1.5 1.5 0 0 1 3.5 3zM6.3 3v10"
        onClicked: root.hideWanted()
    }
    Column {
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 10; topMargin: 8 }
        Words { x: 9; height: hideButton.height + 4; text: "Library"; color: Theme.faint; weight: Font.DemiBold; verticalAlignment: Text.AlignVCenter; bottomPadding: 4 }
        Entry { scope: ""; text: "All Apps"; count: Backend.apps.total; glyph: "M3.2 2.5h2.6a.7.7 0 0 1 .7.7v2.6a.7.7 0 0 1-.7.7H3.2a.7.7 0 0 1-.7-.7V3.2a.7.7 0 0 1 .7-.7zM10.2 2.5h2.6a.7.7 0 0 1 .7.7v2.6a.7.7 0 0 1-.7.7h-2.6a.7.7 0 0 1-.7-.7V3.2a.7.7 0 0 1 .7-.7zM3.2 9.5h2.6a.7.7 0 0 1 .7.7v2.6a.7.7 0 0 1-.7.7H3.2a.7.7 0 0 1-.7-.7v-2.6a.7.7 0 0 1 .7-.7zM10.2 9.5h2.6a.7.7 0 0 1 .7.7v2.6a.7.7 0 0 1-.7.7h-2.6a.7.7 0 0 1-.7-.7v-2.6a.7.7 0 0 1 .7-.7z" }
        Entry { scope: "open"; text: "Open Now"; count: Backend.apps.open; glyph: "M8 2a6 6 0 1 0 0 12A6 6 0 1 0 8 2zM6.7 5.6v4.8L10.6 8z" }
        Entry { scope: "trouble"; text: "Needs Attention"; count: Backend.apps.trouble; glyph: "M8 2.4L14.3 13.2H1.7zM8 6.4v3.2M8 11.4v.1" }
    }

    component Entry: AbstractButton {
        id: entry
        property string scope
        property int count
        property string glyph
        readonly property bool current: root.scope === scope
        width: parent.width
        height: 30
        Accessible.role: Accessible.PageTab
        Accessible.name: text + ", " + count
        Accessible.selected: current
        onClicked: root.chosen(scope)
        Keys.onReturnPressed: click()
        contentItem: Item {
            Glyph { x: 9; width: 16; height: 16; anchors.verticalCenter: parent.verticalCenter; path: entry.glyph; color: Theme.accentText }
            Words { x: 33; anchors.verticalCenter: parent.verticalCenter; text: entry.text; color: entry.current ? Theme.accentText : Theme.text; weight: entry.current ? Font.DemiBold : Font.Normal }
            Words { anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter } visible: entry.count; text: entry.count; color: Theme.faint; font.pixelSize: Theme.small }
        }
        background: Rectangle {
            radius: 8
            color: entry.current || entry.down ? Theme.ink(0.09) : "transparent"
            border.width: entry.visualFocus ? 3 : 0; border.color: Theme.accent
        }
    }
}
