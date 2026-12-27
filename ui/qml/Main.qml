import QtCore
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Dialogs
import QtQuick.Layouts

ApplicationWindow {
    id: win
    width: 940; height: 640
    minimumWidth: 420; minimumHeight: 420
    visible: true
    title: "Anyon"
    color: Theme.window

    property string settingsFor
    readonly property bool empty: Backend.ready && Backend.apps.total === 0

    function name(id) { return Backend.apps.byId(id).name ?? "" }
    function open(app) {
        if (app.problem) problem.say(app.name + " can't run here", app.problem, "")
        else if (app.phase === "stopped") Backend.open(app.id)
    }
    function why(id) {
        const app = Backend.apps.byId(id)
        if (app.failure) problem.sayFor(id, app.failure.title, app.failure.message, false)
    }
    function missing(app) {
        problem.sayFor(app.id, app.name + " runs with limits", "Anyon doesn't have these parts of macOS yet: " + app.missing.join(", ")
            + ". What needs them in " + app.name + " doesn't work, and using it can close the app.", false)
    }
    function showLog(id) { problem.sayFor(id, "Log of " + name(id), "What the app printed the last time it was open.", true) }
    function settings(id) { settingsFor = id; settingsPage.show(id) }
    function leaveSettings() { settingsFor = ""; grid.forceActiveFocus() }
    function select(id) {
        Backend.apps.filter = ""
        search.text = ""
        grid.currentIndex = Backend.apps.rowOf(id)
        grid.positionViewAtIndex(grid.currentIndex, GridView.Contain)
    }

    Component.onCompleted: Backend.start()
    Connections {
        target: Backend
        function onFailed(title, message, details) { problem.say(title, message, details) }
        function onAppFailed(id) { win.why(id) }
        function onInstalled(id, name, trouble) {
            if (trouble) newButUseless.ask(id, name, trouble)
            else toast.show(name + " is ready.")
            Qt.callLater(win.select, id)
        }
        function onShow(id) { win.select(id); win.why(id) }
        function onRaise() { win.show(); win.raise(); win.requestActivate() }
    }
    Shortcut { sequences: [StandardKey.Open]; onActivated: chooseFile.open() }
    Shortcut { sequence: "Ctrl+Shift+O"; onActivated: chooseFolder.open() }
    Shortcut { sequences: [StandardKey.Find]; enabled: search.visible; onActivated: search.forceActiveFocus() }
    Shortcut { sequences: [StandardKey.Quit]; onActivated: win.close() }

    // --- the library
    Item {
        anchors.fill: parent
        visible: !win.settingsFor
        RowLayout {
            id: header
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 16; leftMargin: 24 }
            height: 36
            spacing: 10
            Text { text: "Apps"; visible: !win.empty; color: Theme.text; font.pixelSize: Theme.title; font.weight: Font.DemiBold; Accessible.role: Accessible.Heading }
            Item { Layout.fillWidth: true }
            TextField {
                id: search
                visible: Backend.apps.total > 8
                Layout.preferredWidth: 200
                implicitHeight: 36
                leftPadding: 32
                color: Theme.text
                placeholderText: "Find an app"
                placeholderTextColor: Theme.faint
                font.pixelSize: Theme.body
                Accessible.name: placeholderText
                selectByMouse: true
                selectionColor: Theme.accent
                selectedTextColor: Theme.accentInk
                onTextChanged: Backend.apps.filter = text
                Keys.onEscapePressed: { text = ""; grid.forceActiveFocus() }
                Keys.onDownPressed: grid.forceActiveFocus()
                Keys.onReturnPressed: if (grid.count === 1) win.open(grid.currentItem.app); else grid.forceActiveFocus()
                background: Rectangle {
                    radius: Theme.radius; color: Theme.field
                    border.width: search.activeFocus ? 2 : 1; border.color: search.activeFocus ? Theme.accent : Theme.line
                    Glyph { x: 10; anchors.verticalCenter: parent.verticalCenter; width: 14; height: 14; color: Theme.faint; path: "M7 2.5a4.5 4.5 0 1 0 0 9a4.5 4.5 0 1 0 0-9zM10.5 10.5L14 14" }
                }
            }
            PushButton { id: add; visible: Backend.ready && !win.empty; text: "Add app"; primary: true; glyph: "M8 3v10M3 8h10"; onClicked: chooseFile.open() }
        }
        Rectangle {
            id: noEngine
            visible: Backend.ready && !Backend.engine
            anchors { left: parent.left; right: parent.right; top: header.bottom; margins: 16; leftMargin: 24 }
            height: visible ? engineText.height + 24 : 0
            radius: Theme.radius; color: Theme.surface; border.width: 1; border.color: Theme.danger
            Text {
                id: engineText
                anchors { left: parent.left; right: parent.right; margins: 14; verticalCenter: parent.verticalCenter }
                text: "Apps can't open yet: Anyon's engine is missing. Install Anyon again to get it back."
                color: Theme.text; font.pixelSize: Theme.body; wrapMode: Text.Wrap
            }
        }
        GridView {
            id: grid
            anchors { left: parent.left; right: parent.right; top: noEngine.visible ? noEngine.bottom : header.bottom; bottom: parent.bottom; margins: 12; topMargin: 8 }
            bottomMargin: 80
            visible: !win.empty
            clip: true
            focus: true
            model: Backend.apps
            readonly property int columns: Math.max(2, Math.floor(width / 152))
            cellWidth: Math.floor(width / columns)
            cellHeight: 176
            keyNavigationEnabled: true
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar {}
            Accessible.role: Accessible.List
            Accessible.name: "Apps"
            delegate: AppTile {
                width: grid.cellWidth
                height: grid.cellHeight
                selected: GridView.isCurrentItem
                keyboard: Backend.keyboard && grid.activeFocus
                onOpened: { grid.currentIndex = index; up ? menu.show(app, this) : win.open(app) }
                onMenuWanted: near => { grid.currentIndex = index; menu.show(app, near) }
                onStopWanted: stopSheet.ask(app)
                onWhyWanted: win.why(app.id)
                onMissingWanted: win.missing(app)
            }
            Keys.onPressed: e => {
                const app = currentItem?.app
                if (!app) return
                if ([Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(e.key)) { currentItem.opened(); e.accepted = true }
                else if (e.key === Qt.Key_Menu || e.key === Qt.Key_F10 && e.modifiers & Qt.ShiftModifier) { menu.show(app, currentItem); e.accepted = true }
                else if (e.key === Qt.Key_Delete) { removeSheet.ask(app); e.accepted = true }
                else if (search.visible && e.text > " " && e.text !== "\x7f" && !(e.modifiers & (Qt.ControlModifier | Qt.AltModifier))) { search.text += e.text; search.forceActiveFocus(); e.accepted = true }
            }
            Text {
                visible: grid.count === 0 && Backend.apps.filter
                anchors.centerIn: parent
                text: "No app is called “" + Backend.apps.filter + "”."
                textFormat: Text.PlainText
                color: Theme.faint; font.pixelSize: Theme.body
            }
        }
        EmptyState {
            anchors.fill: parent
            visible: win.empty
            onChooseFile: chooseFile.open()
            onChooseFolder: chooseFolder.open()
        }
    }

    SettingsPage {
        id: settingsPage
        anchors.fill: parent
        visible: win.settingsFor
        onBack: win.leaveSettings()
        onRemoveWanted: removeSheet.ask(app)
        onLogWanted: win.showLog(appId)
    }

    // --- installing
    Rectangle {
        visible: Backend.installing
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 20 }
        width: Math.min(440, win.width - 32); height: 56
        radius: 14
        color: Theme.surface
        border.width: 1; border.color: Theme.line
        RowLayout {
            anchors { fill: parent; leftMargin: 18; rightMargin: 12 }
            spacing: 14
            Spinner { implicitWidth: 20; implicitHeight: 20; thickness: 2.5 }
            ColumnLayout {
                spacing: 1
                Text { Layout.fillWidth: true; text: Backend.installing; textFormat: Text.PlainText; elide: Text.ElideMiddle; color: Theme.text; font.pixelSize: Theme.body; font.weight: Font.Medium }
                Text { Layout.fillWidth: true; text: Backend.step + (Backend.waiting ? "… " + Backend.waiting + " more after this" : "…"); textFormat: Text.PlainText; elide: Text.ElideRight; color: Theme.faint; font.pixelSize: Theme.small }
            }
            PushButton { text: "Cancel"; onClicked: Backend.cancelInstall() }
        }
    }
    Rectangle {
        id: toast
        function show(text) { words.text = text; opacity = 1; gone.restart() }
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 24 }
        width: words.width + 40; height: 44
        radius: 12
        color: Theme.text
        opacity: 0
        visible: opacity > 0 && !Backend.installing
        Accessible.role: Accessible.AlertMessage
        Accessible.name: words.text
        Behavior on opacity { NumberAnimation { duration: 150 } }
        Timer { id: gone; interval: 4000; onTriggered: toast.opacity = 0 }
        Text { id: words; anchors.centerIn: parent; textFormat: Text.PlainText; color: Theme.window; font.pixelSize: Theme.body; font.weight: Font.Medium }
    }

    // --- menus and questions
    AppMenu {
        id: menu
        property var app: ({})
        readonly property bool up: ["running", "starting", "preparing"].includes(app.phase)
        readonly property bool limited: !!app.missing?.length
        function show(a, near) { app = a; popup(near, 0, near.height) }
        MenuEntry { text: menu.up ? "Stop" : "Open"; enabled: menu.app.phase !== "stopping"; onTriggered: menu.up ? stopSheet.ask(menu.app) : win.open(menu.app) }
        MenuEntry { text: "Settings"; onTriggered: win.settings(menu.app.id) }
        MenuEntry { text: "What doesn't work"; visible: menu.limited; height: menu.limited ? implicitHeight : 0; onTriggered: win.missing(menu.app) }
        MenuEntry { text: "Show log"; onTriggered: win.showLog(menu.app.id) }
        MenuEntry { text: "Remove…"; danger: true; onTriggered: removeSheet.ask(menu.app) }
    }
    ProblemSheet { id: problem }
    Sheet {
        id: stopSheet
        property string appId
        function ask(app) { appId = app.id; title = "Stop " + app.name + "?"; message = "It closes at once. Anything you haven't saved is lost."; open(); stopYes.forceActiveFocus() }
        buttons: [
            PushButton { text: "Cancel"; onClicked: stopSheet.close() },
            PushButton { id: stopYes; text: "Stop"; primary: true; onClicked: { Backend.stop(stopSheet.appId); stopSheet.close() } }
        ]
    }
    Sheet {
        id: removeSheet
        property string appId
        property bool isOpen
        message: (isOpen ? "It is open and will be closed. " : "") + (dataToo.checked ? "The app and its data are deleted for good."
            : "Its data is kept, so you can add it again later and carry on.")
        function ask(app) {
            appId = app.id
            isOpen = app.phase !== "stopped"
            title = "Remove " + app.name + "?"
            dataToo.checked = false
            open()
            keep.forceActiveFocus()
        }
        ToggleRow {
            id: dataToo
            Layout.fillWidth: true
            Layout.topMargin: 6
            text: "Also delete its data"
            note: "Settings, sign-ins and everything it stored for itself. This can't be undone. Files in your own folders, such as Documents, always stay."
        }
        buttons: [
            PushButton { id: keep; text: "Cancel"; onClicked: removeSheet.close() },
            PushButton {
                text: dataToo.checked ? "Remove app and data" : "Remove app"
                primary: true
                danger: dataToo.checked
                onClicked: { Backend.remove(removeSheet.appId, dataToo.checked); removeSheet.close() }
            }
        ]
    }
    Sheet {
        id: newButUseless
        property string appId
        function ask(id, name, trouble) { appId = id; title = name + " can't run here"; message = trouble; open(); drop.forceActiveFocus() }
        buttons: [
            PushButton { text: "Keep it anyway"; onClicked: newButUseless.close() },
            PushButton { id: drop; text: "Remove it"; primary: true; onClicked: { Backend.remove(newButUseless.appId, false); newButUseless.close() } }
        ]
    }

    // --- adding
    FileDialog {
        id: chooseFile
        title: "Choose a Mac app"
        fileMode: FileDialog.OpenFiles
        currentFolder: StandardPaths.writableLocation(StandardPaths.DownloadLocation)
        nameFilters: ["Mac apps (*.dmg *.zip)", "All files (*)"]
        onAccepted: Backend.install(selectedFiles)
    }
    FolderDialog {
        id: chooseFolder
        title: "Choose an .app folder"
        currentFolder: chooseFile.currentFolder
        onAccepted: Backend.install([selectedFolder])
    }
    DropArea {
        id: dropArea
        anchors.fill: parent
        onEntered: d => { d.accepted = d.hasUrls }
        onDropped: d => { if (d.hasUrls) { d.accept(Qt.CopyAction); Backend.install(d.urls) } }
    }
    Rectangle {
        anchors.fill: parent
        visible: dropArea.containsDrag
        color: Theme.window
        Rectangle { anchors.fill: parent; anchors.margins: 12; radius: 16; color: "transparent"; border.width: 3; border.color: Theme.accent }
        ColumnLayout {
            anchors.centerIn: parent
            spacing: 14
            Glyph { path: "M8 2v8.5M4.5 7.2L8 10.7l3.5-3.5M2.5 13.5h11"; color: Theme.accent; implicitWidth: 48; implicitHeight: 48; Layout.alignment: Qt.AlignHCenter }
            Text { text: "Drop to add"; color: Theme.text; font.pixelSize: 22; font.weight: Font.DemiBold }
        }
    }
}
