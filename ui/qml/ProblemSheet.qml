import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

// What went wrong in plain words; what the computer said, for whoever wants it.
Sheet {
    id: root
    property string details
    property bool open_: false
    property bool copied: false
    property string appId
    wide: open_ && details ? 540 : 320
    app: appId ? Backend.apps.byId(appId) : null
    Behavior on width { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
    property var later: []
    onClosed: if (later.length) { const next = later.shift(); next() }
    // Several things can go wrong at once: each gets its turn
    function say(title, message, details) {
        if (visible) { later.push(() => say(title, message, details)); return }
        root.title = title; root.message = message; root.details = details; root.appId = ""; open_ = copied = false
        open()
        ok.forceActiveFocus()
    }
    function sayFor(app, title, message, unfolded) {
        if (visible) { later.push(() => sayFor(app, title, message, unfolded)); return }
        say(title, message, "")
        appId = app
        open_ = unfolded
        Backend.readLog(app)
    }
    Connections {
        target: Backend
        function onLogRead(id, text) { if (id === root.appId) root.details = text || "The app printed nothing." }
    }
    AbstractButton {
        id: fold
        visible: root.details
        Accessible.role: Accessible.Button
        Accessible.name: text
        text: root.open_ ? "Hide Details" : "Show Details"
        onClicked: root.open_ = !root.open_
        Keys.onReturnPressed: click()
        contentItem: Row {
            spacing: 6
            Glyph { path: "M5.5 3.5L10 8l-4.5 4.5"; color: Theme.faint; rotation: root.open_ ? 90 : 0; anchors.verticalCenter: parent.verticalCenter; width: 12; height: 12; Behavior on rotation { NumberAnimation { duration: 140 } } }
            Words { text: fold.text; color: Theme.faint; anchors.verticalCenter: parent.verticalCenter }
        }
        background: Rectangle { color: "transparent"; radius: 4; border.width: fold.visualFocus ? 2 : 0; border.color: Theme.accent; anchors.fill: parent; anchors.margins: -4 }
    }
    Rectangle {
        visible: root.open_ && root.details
        Layout.fillWidth: true
        Layout.preferredHeight: 220
        Layout.fillHeight: true
        color: Theme.ink(0.05)
        radius: Theme.corners
        ScrollView {
            id: scroll
            anchors.fill: parent; anchors.margins: 1
            ScrollBar.vertical: Scroller { parent: scroll; anchors { top: parent.top; right: parent.right; bottom: parent.bottom } }
            TextArea {
                readOnly: true
                selectByMouse: true
                text: root.details
                textFormat: TextEdit.PlainText
                wrapMode: TextEdit.WrapAnywhere
                color: Theme.text
                font.family: "monospace"
                font.pixelSize: 11
                padding: 10
                Accessible.name: "Details"
                background: null
                onTextChanged: Qt.callLater(() => scroll.ScrollBar.vertical.position = Math.max(0, 1 - scroll.ScrollBar.vertical.size))
            }
        }
    }
    buttons: [
        PushButton {
            visible: root.open_ && root.details
            Layout.fillWidth: true
            text: root.copied ? "Copied" : "Copy Details"
            onClicked: { Backend.copy(root.details); root.copied = true }
        },
        PushButton { id: ok; Layout.fillWidth: true; text: "OK"; primary: true; onClicked: root.close() }
    ]
}
