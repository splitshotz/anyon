import QtQuick
import QtQuick.Controls.Basic

Item {
    id: root
    required property var app
    required property int index
    property bool selected: false
    property bool keyboard: false
    signal opened()
    signal menuWanted(Item near)
    signal stopWanted()
    signal whyWanted()
    signal missingWanted()

    readonly property string phase: app.phase
    readonly property bool busy: phase === "preparing" || phase === "starting" && !app.no_window || phase === "stopping"
    readonly property bool up: phase === "running" || phase === "starting" || phase === "preparing"
    readonly property bool limited: !busy && !app.problem && !app.failure && !!app.missing?.length
    readonly property string status: app.problem ? (app.archs.includes("arm64") ? "Needs Apple silicon" : "Too old for Anyon")
        : phase === "preparing" ? "Setting up…" : phase === "starting" ? (app.no_window ? "Running, no window" : "Starting…")
        : phase === "running" ? "Running" : phase === "stopping" ? "Closing…"
        : app.failure ? (app.failure.title.includes("start") ? "Didn't start" : "Stopped working") : ""

    Accessible.role: Accessible.Button
    Accessible.name: app.name + (status ? ", " + status : "")
    Accessible.focusable: true
    Accessible.focused: selected && GridView.view?.activeFocus
    Accessible.onPressAction: opened()

    Rectangle {
        anchors.fill: parent; anchors.margins: 4
        radius: 14
        color: press.pressed ? Theme.pressed : hover.hovered || root.selected && root.keyboard ? Theme.hover : "transparent"
        border.width: root.selected && root.keyboard ? 2 : 0
        border.color: Theme.accent
    }
    HoverHandler { id: hover }
    MouseArea {
        id: press
        anchors.fill: parent; anchors.margins: 4
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onClicked: e => e.button === Qt.RightButton ? root.menuWanted(more) : root.opened()
    }
    AppIcon {
        id: icon
        app: root.app
        anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 18 }
        opacity: root.app.problem ? 0.4 : root.busy ? 0.55 : 1
        scale: press.pressed && press.pressedButtons & Qt.LeftButton ? 0.96 : 1
        Behavior on opacity { NumberAnimation { duration: 120 } }
        Behavior on scale { NumberAnimation { duration: 80 } }
    }
    Text {
        id: name
        anchors { left: parent.left; right: parent.right; top: icon.bottom; topMargin: 8; leftMargin: 12; rightMargin: 12 }
        text: root.app.name
        textFormat: Text.PlainText
        color: Theme.text
        font.pixelSize: Theme.body
        font.weight: Font.Medium
        elide: Text.ElideRight
        horizontalAlignment: Text.AlignHCenter
    }
    Row {
        anchors { top: name.bottom; topMargin: 2; horizontalCenter: parent.horizontalCenter }
        height: 22
        spacing: 6
        Spinner { visible: root.busy; width: 12; height: 12; anchors.verticalCenter: parent.verticalCenter }
        Rectangle {
            visible: root.phase === "running"
            width: 7; height: 7; radius: 4
            color: Theme.accent
            anchors.verticalCenter: parent.verticalCenter
        }
        Text {
            visible: !root.limited // no room for both, and the dot says it too
            text: root.status
            color: !root.up && root.app.failure && root.phase !== "stopping" ? Theme.danger : Theme.faint
            font.pixelSize: Theme.small
            anchors.verticalCenter: parent.verticalCenter
        }
        SmallLink { visible: root.up; text: "Stop"; onClicked: root.stopWanted() }
        SmallLink { visible: root.phase === "stopped" && !root.app.problem && !!root.app.failure; text: "Why?"; onClicked: root.whyWanted() }
        SmallLink { visible: root.limited; text: "Limits"; onClicked: root.missingWanted() }
    }
    GlyphButton {
        id: more
        anchors { right: parent.right; top: parent.top; margins: 9 }
        opacity: hover.hovered || root.selected && root.keyboard ? 1 : 0
        text: "More"
        focusPolicy: Qt.NoFocus
        filled: true
        glyph: "M3 6.7a1.3 1.3 0 1 0 0 2.6a1.3 1.3 0 1 0 0-2.6zM8 6.7a1.3 1.3 0 1 0 0 2.6a1.3 1.3 0 1 0 0-2.6zM13 6.7a1.3 1.3 0 1 0 0 2.6a1.3 1.3 0 1 0 0-2.6z"
        onClicked: root.menuWanted(more)
    }

    component SmallLink: AbstractButton {
        id: link
        focusPolicy: Qt.NoFocus // the menu offers the same to the keyboard
        implicitHeight: 22
        leftPadding: 5; rightPadding: 5
        HoverHandler { cursorShape: Qt.PointingHandCursor }
        contentItem: Text {
            text: link.text
            font.pixelSize: Theme.small
            font.weight: Font.DemiBold
            color: Theme.accent
            verticalAlignment: Text.AlignVCenter
        }
        background: Rectangle { radius: 5; color: link.hovered ? Theme.pressed : "transparent" }
    }
}
