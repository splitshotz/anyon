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
    color: Theme.window // the frame and the buttons to close it are the desktop's own

    property string settingsFor
    // The side bar makes room for itself in a wide window and lies over the apps in a narrow one
    readonly property bool roomy: width >= 700
    property var sideChoice: undefined
    readonly property bool side: Backend.ready && !empty && (sideChoice ?? roomy)
    property real left: side && roomy ? sideBar.width + 16 : 0
    Behavior on left { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
    onRoomyChanged: sideChoice = undefined
    readonly property bool asking: menu.visible || problem.visible || stopSheet.visible || removeSheet.visible || newButUseless.visible
    readonly property bool empty: Backend.ready && Backend.apps.total === 0

    function name(id) { return Backend.apps.byId(id).name ?? "" }
    function open(app) {
        if (app.problem) problem.say(app.name + " Can't Run Here", app.problem, "")
        else if (app.phase === "stopped") Backend.open(app.id)
    }
    function why(id) {
        const app = Backend.apps.byId(id)
        if (app.failure) problem.sayFor(id, app.failure.title, app.failure.message, false)
    }
    function missing(app) {
        problem.sayFor(app.id, app.name + " Runs with Limits", "Anyon doesn't have these parts of macOS yet: " + app.missing.join(", ")
            + ". What needs them in " + app.name + " doesn't work, and using it can close the app.", false)
    }
    function showLog(id) { problem.sayFor(id, "Log of " + name(id), "What the app printed the last time it was open.", true) }
    function settings(id) { settingsFor = id; settingsPage.show(id); back.forceActiveFocus() }
    function leaveSettings(save) { if (save) settingsPage.save(); settingsFor = ""; grid.forceActiveFocus() }
    function list(scope) {
        if (settingsFor) leaveSettings(true)
        Backend.apps.scope = scope
        if (!roomy) sideChoice = undefined
    }
    function select(id) {
        Backend.apps.scope = ""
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
    Shortcut { sequences: ["Escape", StandardKey.Back]; enabled: win.settingsFor && !win.asking; onActivated: win.leaveSettings(true) }
    Shortcut { sequences: [StandardKey.Close]; onActivated: win.close() }
    Shortcut { sequences: [StandardKey.Quit]; onActivated: win.close() }

    // --- all that glass can lie on
    Item {
        id: stage
        anchors.fill: parent

        Item {
            id: page
            anchors.fill: parent
            Rectangle { anchors.fill: parent; color: Theme.window }

            GridView {
                id: grid
                anchors { fill: parent; leftMargin: win.left + 14; rightMargin: 14 }
                topMargin: 62; bottomMargin: 84
                visible: !win.empty && !win.settingsFor
                focus: true
                model: Backend.apps
                readonly property int columns: Math.max(2, Math.floor(width / 136))
                cellWidth: Math.floor(width / columns)
                cellHeight: 152
                keyNavigationEnabled: true
                // the selected app stays clear of the tool bar
                preferredHighlightBegin: topMargin; preferredHighlightEnd: Math.max(topMargin, height - 24)
                highlightRangeMode: GridView.ApplyRange
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: Scroller { parent: page; anchors { top: parent.top; right: parent.right; bottom: parent.bottom; topMargin: 58; bottomMargin: 20 } visible: grid.visible }
                Accessible.role: Accessible.List
                Accessible.name: "Apps"
                header: Item {
                    width: grid.width
                    height: noEngine.visible ? noEngine.height + 12 : 0
                    Rectangle {
                        id: noEngine
                        visible: Backend.ready && !Backend.engine
                        anchors { left: parent.left; right: parent.right; margins: 6 }
                        height: engineText.height + 24
                        radius: Theme.corners; color: Theme.card
                        Glyph { id: sign; x: 14; anchors.verticalCenter: parent.verticalCenter; color: Theme.warning; path: "M8 2.4L14.3 13.2H1.7zM8 6.4v3.2M8 11.4v.1" }
                        Words {
                            id: engineText
                            anchors { left: sign.right; right: parent.right; margins: 12; verticalCenter: parent.verticalCenter }
                            text: "Apps can't open yet: Anyon's engine is missing. Install Anyon again to get it back."
                            wrapMode: Text.Wrap
                        }
                    }
                }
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
            }
            Words {
                visible: grid.visible && Backend.ready && grid.count === 0
                x: win.left + (parent.width - win.left - width) / 2
                anchors.verticalCenter: parent.verticalCenter
                text: Backend.apps.filter ? "No app is called “" + Backend.apps.filter + "”." : Backend.apps.scope === "open" ? "No app is open." : "Nothing needs your attention."
                color: Theme.faint
            }
            EmptyState {
                anchors.fill: parent
                visible: win.empty
                onChooseFile: chooseFile.open()
                onChooseFolder: chooseFolder.open()
            }
            SettingsPage {
                id: settingsPage
                anchors { fill: parent; leftMargin: win.left }
                visible: win.settingsFor
                onGone: win.leaveSettings(false)
                onRemoveWanted: removeSheet.ask(app)
                onLogWanted: win.showLog(appId)
            }
        }
        Backdrop { id: behindBars; source: page }

        ShaderEffect {
            visible: !win.empty && GraphicsInfo.api !== GraphicsInfo.Software
            width: parent.width; height: 76
            readonly property var soft: behindBars.soft
            readonly property real share: height / page.height
            readonly property color base: Theme.window
            fragmentShader: "shaders/edge.frag.qsb"
        }
        Rectangle { visible: !win.empty && GraphicsInfo.api === GraphicsInfo.Software; width: parent.width; height: 58; color: Theme.window }

        // The empty part of the bar moves the window
        Item {
            width: parent.width; height: 58
            DragHandler { target: null; onActiveChanged: if (active) win.startSystemMove() }
        }
        SideBar {
            id: sideBar
            width: 212
            y: 8; height: parent.height - 16
            x: win.side ? 8 : -width - 40
            visible: x > -width - 30
            Behavior on x { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
            behind: behindBars
            mirror: win.left
            scope: win.settingsFor ? "-" : Backend.apps.scope
            onChosen: scope => win.list(scope)
            onHideWanted: win.sideChoice = win.roomy ? false : undefined
            Item {
                width: parent.width - 44; height: 44
                DragHandler { target: null; onActiveChanged: if (active) win.startSystemMove() }
                }
        }

        RowLayout {
            id: bar
            anchors { right: parent.right; rightMargin: 12 }
            x: 0; y: 12
            width: parent.width - 12 - (win.left ? win.left + 8 : 12)
            height: 36
            spacing: 8
            visible: Backend.ready && !win.empty
            GlyphButton {
                visible: !win.side
                behind: behindBars
                text: "Show Sidebar"
                glyph: "M3.5 3h9A1.5 1.5 0 0 1 14 4.5v7a1.5 1.5 0 0 1-1.5 1.5h-9A1.5 1.5 0 0 1 2 11.5v-7A1.5 1.5 0 0 1 3.5 3zM6.3 3v10"
                onClicked: win.sideChoice = true
            }
            GlyphButton {
                id: back
                visible: win.settingsFor
                behind: behindBars
                text: "Back"
                glyph: "M10 3L5 8l5 5"
                onClicked: win.leaveSettings(true)
            }
            Words {
                Layout.leftMargin: 6
                Layout.fillWidth: true
                text: win.settingsFor ? "Settings" : ({ "": "All Apps", open: "Open Now", trouble: "Needs Attention" })[Backend.apps.scope]
                font.pixelSize: Theme.title
                weight: Font.Bold
                elide: Text.ElideRight
                Accessible.role: Accessible.Heading
            }
            FindField {
                id: search
                visible: !win.settingsFor
                Layout.preferredWidth: Math.min(200, win.width - 280)
                behind: behindBars
                onTextChanged: Backend.apps.filter = text
                Keys.onEscapePressed: { text = ""; grid.forceActiveFocus() }
                Keys.onDownPressed: grid.forceActiveFocus()
                Keys.onReturnPressed: if (grid.count === 1) win.open(grid.currentItem.app); else grid.forceActiveFocus()
            }
            GlyphButton { visible: !win.settingsFor; behind: behindBars; text: "Add App…"; glyph: "M8 3v10M3 8h10"; onClicked: chooseFile.open() }
        }

        // --- installing
        Glass {
            visible: Backend.installing
            x: win.left + (parent.width - win.left - width) / 2
            anchors { bottom: parent.bottom; bottomMargin: 18 }
            width: Math.min(400, parent.width - win.left - 32); height: 54
            behind: behindBars; large: true; fill: 0.85 // dense: it lies over the names of the apps
            RowLayout {
                anchors { fill: parent; leftMargin: 20; rightMargin: 13 }
                spacing: 12
                Spinner { implicitWidth: 18; implicitHeight: 18; thickness: 2.2 }
                ColumnLayout {
                    spacing: 1
                    Words { Layout.fillWidth: true; text: Backend.installing; elide: Text.ElideMiddle; weight: Font.Medium }
                    Words { Layout.fillWidth: true; text: Backend.step + (Backend.waiting ? "… " + Backend.waiting + " more after this" : "…"); elide: Text.ElideRight; color: Theme.faint; font.pixelSize: Theme.small }
                }
                PushButton { text: "Cancel"; onClicked: Backend.cancelInstall() }
            }
        }
        Glass {
            id: toast
            function show(text) { words.text = text; opacity = 1; gone.restart() }
            x: win.left + (parent.width - win.left - width) / 2
            anchors { bottom: parent.bottom; bottomMargin: 20 }
            width: words.width + 36; height: 38
            behind: behindBars; large: true; fill: 0.85
            opacity: 0
            presence: opacity
            visible: opacity > 0 && !Backend.installing
            Accessible.role: Accessible.AlertMessage
            Accessible.name: words.text
            Behavior on opacity { NumberAnimation { duration: 180 } }
            Timer { id: gone; interval: 4000; onTriggered: toast.opacity = 0 }
            Words { id: words; anchors.centerIn: parent; weight: Font.Medium }
        }
    }
    Backdrop { id: behindSheets; source: stage; live: win.asking }


    // --- menus and questions
    AppMenu {
        id: menu
        behind: behindSheets
        property var app: ({})
        readonly property bool up: ["running", "starting", "preparing"].includes(app.phase)
        readonly property bool limited: !!app.missing?.length
        function show(a, near) { app = a; popup(near, 0, near.height) }
        MenuEntry { text: menu.up ? "Stop" : "Open"; glyph: menu.up ? "M8 2a6 6 0 1 0 0 12A6 6 0 1 0 8 2zM6 6h4v4H6z" : "M9 3h4v4M13 3L7.5 8.5M6.5 4H4.2A1.2 1.2 0 0 0 3 5.2v6.6A1.2 1.2 0 0 0 4.2 13h6.6a1.2 1.2 0 0 0 1.2-1.2V9.5"; enabled: menu.app.phase !== "stopping"; onTriggered: menu.up ? stopSheet.ask(menu.app) : win.open(menu.app) }
        MenuEntry { text: "Settings…"; glyph: "M2.5 5h6M12 5h1.5M10.2 3.2a1.8 1.8 0 1 0 0 3.6a1.8 1.8 0 1 0 0-3.6M2.5 11H4M7.5 11h6M5.8 9.2a1.8 1.8 0 1 0 0 3.6a1.8 1.8 0 1 0 0-3.6"; onTriggered: win.settings(menu.app.id) }
        MenuEntry { text: "What Doesn't Work"; glyph: "M8 2.4L14.3 13.2H1.7zM8 6.4v3.2M8 11.4v.1"; visible: menu.limited; height: menu.limited ? implicitHeight : 0; onTriggered: win.missing(menu.app) }
        MenuEntry { text: "Show Log"; glyph: "M4.2 2h7.6A1.2 1.2 0 0 1 13 3.2v9.6a1.2 1.2 0 0 1-1.2 1.2H4.2A1.2 1.2 0 0 1 3 12.8V3.2A1.2 1.2 0 0 1 4.2 2zM5.8 5.5h4.4M5.8 8h4.4M5.8 10.5h2.4"; onTriggered: win.showLog(menu.app.id) }
        MenuSeparator { topPadding: 5; bottomPadding: 5; leftPadding: 10; rightPadding: 10; contentItem: Rectangle { implicitHeight: 1; color: Theme.line } background: null }
        MenuEntry { text: "Remove…"; glyph: "M2.8 4.2h10.4M6 4.2V2.8h4v1.4M4 4.2l.7 9h6.6l.7-9"; danger: true; onTriggered: removeSheet.ask(menu.app) }
    }
    ProblemSheet { id: problem; behind: behindSheets }
    Sheet {
        id: stopSheet
        behind: behindSheets
        property string appId
        app: Backend.apps.byId(appId)
        function ask(app) { appId = app.id; title = "Stop " + app.name + "?"; message = "It closes at once. Anything you haven't saved is lost."; open(); stopYes.forceActiveFocus() }
        buttons: [
            PushButton { Layout.fillWidth: true; text: "Cancel"; onClicked: stopSheet.close() },
            PushButton { id: stopYes; Layout.fillWidth: true; text: "Stop"; primary: true; onClicked: { Backend.stop(stopSheet.appId); stopSheet.close() } }
        ]
    }
    Sheet {
        id: removeSheet
        behind: behindSheets
        wide: 340
        property string appId
        app: Backend.apps.byId(appId)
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
            text: "Also Delete Its Data"
            note: "Settings, sign-ins and everything it stored for itself. This can't be undone. Files in your own folders, such as Documents, always stay."
        }
        buttons: [
            PushButton { id: keep; Layout.fillWidth: true; text: "Cancel"; onClicked: removeSheet.close() },
            PushButton {
                Layout.fillWidth: true
                text: dataToo.checked ? "Remove All" : "Remove App"
                primary: true
                danger: dataToo.checked
                onClicked: { Backend.remove(removeSheet.appId, dataToo.checked); removeSheet.close() }
            }
        ]
    }
    Sheet {
        id: newButUseless
        behind: behindSheets
        property string appId
        app: Backend.apps.byId(appId)
        function ask(id, name, trouble) { appId = id; title = name + " Can't Run Here"; message = trouble; open(); drop.forceActiveFocus() }
        buttons: [
            PushButton { Layout.fillWidth: true; text: "Keep It Anyway"; onClicked: newButUseless.close() },
            PushButton { id: drop; Layout.fillWidth: true; text: "Remove It"; primary: true; onClicked: { Backend.remove(newButUseless.appId, false); newButUseless.close() } }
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
        Rectangle { anchors.fill: parent; anchors.margins: 12; radius: 18; color: "transparent"; border.width: 3; border.color: Theme.accent }
        ColumnLayout {
            anchors.centerIn: parent
            spacing: 14
            Glyph { path: "M8 2v8.5M4.5 7.2L8 10.7l3.5-3.5M2.5 13.5h11"; color: Theme.accent; implicitWidth: 48; implicitHeight: 48; Layout.alignment: Qt.AlignHCenter }
            Words { text: "Drop to Add"; font.pixelSize: 22; weight: Font.Bold }
        }
    }
}
