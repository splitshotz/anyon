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
    readonly property string status: app.problem ? (app.archs.includes("arm64") ? "Needs Apple Silicon" : "Too Old for Anyon")
        : phase === "preparing" ? "Setting Up…" : phase === "starting" ? (app.no_window ? "Running, No Window" : "Starting…")
        : phase === "running" ? "Running" : phase === "stopping" ? "Closing…"
        : app.failure ? (app.failure.title.includes("start") ? "Didn't Start" : "Stopped Working") : ""

    Accessible.role: Accessible.Button
    Accessible.name: app.name + (status ? ", " + status : "")
    Accessible.focusable: true
    Accessible.focused: selected && GridView.view?.activeFocus
    Accessible.onPressAction: opened()

    Rectangle {
        anchors.fill: parent; anchors.margins: 4
        radius: 18
        color: press.pressed ? Theme.pressed : hover.hovered || root.selected && root.keyboard ? Theme.hover : "transparent"
        border.width: root.selected && root.keyboard ? 3 : 0
        border.color: Theme.accent
    }
    HoverHandler { id: hover }
    MouseArea {
        id: press
        anchors.fill: parent; anchors.margins: 4
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: e => e.button === Qt.RightButton ? root.menuWanted(more) : root.opened()
    }
    AppIcon {
        id: icon
        app: root.app
        anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 14 }
        implicitWidth: 80; implicitHeight: 80
        opacity: root.app.problem ? 0.4 : root.busy ? 0.55 : 1
        scale: press.pressed && press.pressedButtons & Qt.LeftButton ? 0.96 : 1
        Behavior on opacity { NumberAnimation { duration: 120 } }
        Behavior on scale { NumberAnimation { duration: 80 } }
    }
    Words {
        id: name
        anchors { left: parent.left; right: parent.right; top: icon.bottom; topMargin: 6; leftMargin: 12; rightMargin: 12 }
        text: root.app.name
        elide: Text.ElideRight
        horizontalAlignment: Text.AlignHCenter
    }
    Row {
        anchors { top: name.bottom; topMargin: 2; horizontalCenter: parent.horizontalCenter }
        height: 20
        spacing: 5
        Spinner { visible: root.busy; width: 12; height: 12; anchors.verticalCenter: parent.verticalCenter }
        Rectangle {
            visible: root.phase === "running"
            width: 6; height: 6; radius: 3
            color: "#28c840"
            anchors.verticalCenter: parent.verticalCenter
        }
        Words {
            visible: !root.limited // no room for both, and the dot says it too
            text: root.status
            color: !root.up && root.app.failure && root.phase !== "stopping" ? Theme.dangerText : Theme.faint
            font.pixelSize: Theme.small
            anchors.verticalCenter: parent.verticalCenter
        }
        SmallLink { visible: root.up; text: "Stop"; onClicked: root.stopWanted() }
        SmallLink { visible: root.phase === "stopped" && !root.app.problem && !!root.app.failure; text: "Why?"; onClicked: root.whyWanted() }
        SmallLink { visible: root.limited; text: "Limits"; onClicked: root.missingWanted() }
    }
    GlyphButton {
        id: more
        anchors { right: parent.right; top: parent.top; margins: 8 }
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
        implicitHeight: 20
        leftPadding: 8; rightPadding: 8
        contentItem: Words { text: link.text; font.pixelSize: Theme.small; weight: Font.Medium; color: Theme.accentText; verticalAlignment: Text.AlignVCenter }
        background: Rectangle { radius: 10; color: link.down ? Theme.buttonPressed : link.hovered ? Theme.pressed : Theme.button }
    }
}
