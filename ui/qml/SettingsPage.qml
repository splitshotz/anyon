import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

// The settings of one app, in groups as in System Settings. The way back is in the tool bar.
Item {
    id: root
    property string appId
    property var app: ({})
    signal gone()
    signal removeWanted()
    signal logWanted()
    Accessible.role: Accessible.Pane
    Accessible.name: "Settings for " + (app.name ?? "")

    function refresh() {
        const now = Backend.apps.byId(appId)
        if (now.id) app = now
        else if (appId) gone()
    }
    function show(id) {
        appId = id
        refresh()
        args.text = app.args
        hide.checked = app.hide_nvidia
        scroll.contentY = -scroll.topMargin
    }
    function save() {
        if (appId && (args.text !== app.args || hide.checked !== app.hide_nvidia)) Backend.save(appId, args.text, hide.checked)
    }
    Connections { target: Backend; function onStateChanged() { if (root.visible) root.refresh() } }

    Flickable {
        id: scroll
        anchors.fill: parent
        topMargin: 64; bottomMargin: 24
        contentHeight: page.height
        ScrollBar.vertical: Scroller { topPadding: 60; bottomPadding: 12 }
        ColumnLayout {
            id: page
            width: Math.min(520, parent.width - 48)
            x: (parent.width - width) / 2
            spacing: 0
            AppIcon { app: root.app; implicitWidth: 72; implicitHeight: 72; Layout.alignment: Qt.AlignHCenter }
            Words { Layout.fillWidth: true; Layout.topMargin: 6; text: root.app.name ?? ""; font.pixelSize: 17; weight: Font.Bold; elide: Text.ElideRight; horizontalAlignment: Text.AlignHCenter }
            Words { Layout.fillWidth: true; Layout.topMargin: 2; text: root.app.version ? "Version " + root.app.version : ""; color: Theme.faint; font.pixelSize: Theme.small; horizontalAlignment: Text.AlignHCenter }
            Group {
                visible: !!root.app.problem
                Layout.topMargin: 16
                Words { Layout.fillWidth: true; text: root.app.problem ?? ""; lineHeight: 1.2; wrapMode: Text.Wrap }
            }
            Group {
                Layout.topMargin: 16
                RowLayout {
                    spacing: 12
                    Words { text: "Launch Options" }
                    TextField {
                        id: args
                        Layout.fillWidth: true
                        implicitHeight: 24
                        leftPadding: 7; rightPadding: 7; topPadding: 0; bottomPadding: 0
                        verticalAlignment: TextInput.AlignVCenter
                        color: Theme.text
                        placeholderText: "None"
                        placeholderTextColor: Theme.faint
                        font.pixelSize: 12
                        font.family: "monospace"
                        selectByMouse: true
                        selectionColor: Theme.accent
                        selectedTextColor: Theme.accentInk
                        Accessible.name: "Launch Options"
                        background: Rectangle {
                            radius: 6; color: Theme.field
                            border.width: 1; border.color: Theme.line
                            Rectangle { anchors { fill: parent; margins: -3 } radius: 9; color: "transparent"; border.width: 3; border.color: Theme.accent; opacity: 0.6; visible: args.activeFocus }
                        }
                        onEditingFinished: root.save()
                    }
                }
                Line {}
                ToggleRow {
                    id: hide
                    Layout.fillWidth: true
                    enabled: Backend.nvidia
                    text: "Hide the NVIDIA Card"
                    note: Backend.nvidia
                        ? "Tells the app this PC has an AMD card. Macs have had no NVIDIA cards for years, so many apps switch off graphics speed-ups when they see one. Try turning this off if the picture looks wrong."
                        : "This PC has no NVIDIA card, so there is nothing to hide."
                    onToggled: root.save()
                }
            }
            Note { text: "Launch options are extra words given to the app when it opens. Leave them empty unless a guide tells you what to put there." }
            Note {
                visible: !["stopped", undefined].includes(root.app.phase)
                text: "Changes count from the next time you open " + (root.app.name ?? "") + "."
                color: Theme.text
            }
            RowLayout {
                Layout.topMargin: 16
                spacing: 8
                PushButton { text: "Show Log"; onClicked: root.logWanted() }
                Item { Layout.fillWidth: true }
                PushButton { text: "Remove App…"; danger: true; onClicked: root.removeWanted() }
            }
        }
    }
    component Group: Rectangle {
        default property alias rows: column.data
        Layout.fillWidth: true
        implicitHeight: column.implicitHeight + 22
        radius: Theme.corners
        color: Theme.card
        ColumnLayout { id: column; anchors { left: parent.left; right: parent.right; top: parent.top; margins: 11; leftMargin: 14; rightMargin: 14 } spacing: 10 }
    }
    component Line: Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Theme.line }
    component Note: Words { Layout.fillWidth: true; Layout.topMargin: 8; Layout.leftMargin: 14; Layout.rightMargin: 14; color: Theme.faint; font.pixelSize: Theme.small; lineHeight: 1.2; wrapMode: Text.Wrap }
}
