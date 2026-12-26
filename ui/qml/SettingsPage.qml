import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

FocusScope {
    id: root
    property string appId
    property var app: ({})
    signal back()
    signal removeWanted()
    signal logWanted()
    Accessible.role: Accessible.Pane
    Accessible.name: "Settings for " + (app.name ?? "")

    function refresh() {
        const now = Backend.apps.byId(appId)
        if (now.id) app = now
        else if (appId) back()
    }
    function show(id) {
        appId = id
        refresh()
        args.text = app.args
        hide.checked = app.hide_nvidia
        backButton.forceActiveFocus()
    }
    function save() {
        if (appId && (args.text !== app.args || hide.checked !== app.hide_nvidia)) Backend.save(appId, args.text, hide.checked)
    }
    Connections { target: Backend; function onStateChanged() { if (root.visible) root.refresh() } }
    Keys.onEscapePressed: { save(); back() }

    RowLayout {
        id: bar
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 16 }
        height: 36
        GlyphButton {
            id: backButton
            text: "Back"
            implicitWidth: 36; implicitHeight: 36
            glyph: "M10 3L5 8l5 5"
            onClicked: { root.save(); root.back() }
        }
    }
    Flickable {
        anchors { top: bar.bottom; left: parent.left; right: parent.right; bottom: parent.bottom; topMargin: 8 }
        contentHeight: page.height + 48
        clip: true
        ScrollBar.vertical: ScrollBar {}
        ColumnLayout {
            id: page
            width: Math.min(560, parent.width - 48)
            x: (parent.width - width) / 2
            spacing: 0
            RowLayout {
                spacing: 18
                AppIcon { app: root.app; implicitWidth: 80; implicitHeight: 80 }
                ColumnLayout {
                    spacing: 3
                    Text { text: root.app.name ?? ""; textFormat: Text.PlainText; color: Theme.text; font.pixelSize: 24; font.weight: Font.DemiBold; elide: Text.ElideRight; Layout.fillWidth: true }
                    Text { text: root.app.version ? "Version " + root.app.version : ""; textFormat: Text.PlainText; color: Theme.faint; font.pixelSize: 13 }
                }
            }
            Text {
                visible: !!root.app.problem
                Layout.fillWidth: true
                Layout.topMargin: 16
                text: root.app.problem ?? ""
                textFormat: Text.PlainText
                color: Theme.text
                font.pixelSize: Theme.body
                lineHeight: 1.25
                wrapMode: Text.Wrap
            }
            Line { Layout.topMargin: 24 }
            Text { Layout.topMargin: 20; text: "Launch options"; color: Theme.text; font.pixelSize: Theme.body; font.weight: Font.Medium }
            TextField {
                id: args
                Layout.fillWidth: true
                Layout.topMargin: 8
                implicitHeight: 36
                leftPadding: 10; rightPadding: 10
                color: Theme.text
                font.pixelSize: Theme.body
                font.family: "monospace"
                selectByMouse: true
                selectionColor: Theme.accent
                selectedTextColor: Theme.accentInk
                Accessible.name: "Launch options"
                background: Rectangle { radius: Theme.radius; color: Theme.field; border.width: args.activeFocus ? 2 : 1; border.color: args.activeFocus ? Theme.accent : Theme.outline }
                onEditingFinished: root.save()
            }
            Note { text: "Extra words given to the app when it opens. Leave this empty unless a guide tells you what to put here." }
            Line { Layout.topMargin: 20 }
            ToggleRow {
                id: hide
                Layout.fillWidth: true
                Layout.topMargin: 20
                enabled: Backend.nvidia
                text: "Hide the NVIDIA card"
                note: Backend.nvidia
                    ? "Tells the app this PC has an AMD card. Macs have had no NVIDIA cards for years, so many apps switch off graphics speed-ups when they see one. Try turning this off if the picture looks wrong."
                    : "This PC has no NVIDIA card, so there is nothing to hide."
                onToggled: root.save()
            }
            Text {
                visible: !["stopped", undefined].includes(root.app.phase)
                Layout.topMargin: 20
                text: "Changes count from the next time you open " + (root.app.name ?? "") + "."
                textFormat: Text.PlainText
                color: Theme.text; font.pixelSize: 13
            }
            Line { Layout.topMargin: 20 }
            RowLayout {
                Layout.topMargin: 20
                spacing: 10
                PushButton { text: "Show log"; onClicked: root.logWanted() }
                Item { Layout.fillWidth: true }
                PushButton { text: "Remove app…"; danger: true; onClicked: root.removeWanted() }
            }
        }
    }
    component Line: Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Theme.line }
    component Note: Text { Layout.fillWidth: true; Layout.topMargin: 8; color: Theme.faint; font.pixelSize: 13; lineHeight: 1.25; wrapMode: Text.Wrap }
}
