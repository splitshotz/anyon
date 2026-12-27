import QtQuick

// A piece of Liquid Glass. It bends and blurs what `behind` shows; where nothing can be bent (no graphics card) it is a plain plate.
Item {
    id: root
    property Backdrop behind
    property real radius: height / 2
    property bool large: false
    property real fill: large ? 0.6 : 0.5
    property real presence: 1
    property real glow: 0
    property real mirror: 0
    readonly property bool bends: behind && GraphicsInfo.api !== GraphicsInfo.Software && GraphicsInfo.api !== GraphicsInfo.Unknown
    property vector4d place

    // Where the glass is in the picture changes with everything it lies in, so it is asked for with every frame
    function locate() {
        if (!behind) return
        const a = mapToItem(behind.source, 0, 0), b = mapToItem(behind.source, width, height)
        const now = Qt.vector4d(a.x, a.y, b.x - a.x, b.y - a.y)
        if (now !== place) place = now
    }
    Component.onCompleted: locate()
    Connections { target: root.Window.window; enabled: root.visible && root.bends; function onAfterAnimating() { root.locate() } }

    ShaderEffect {
        visible: root.bends
        anchors { fill: parent; margins: -margin }
        readonly property real margin: root.large ? 36 : 16
        readonly property var sharp: root.behind?.sharp ?? null
        readonly property var soft: root.behind?.soft ?? null
        readonly property var wash: root.behind?.wash ?? null
        readonly property real fill: root.fill
        readonly property vector4d place: root.place
        readonly property size size: Qt.size(root.width, root.height)
        readonly property size stage: root.behind ? Qt.size(root.behind.source.width, root.behind.source.height) : Qt.size(1, 1)
        readonly property color base: Theme.window
        readonly property real radius: root.radius
        readonly property real pixel: 1 / Screen.devicePixelRatio
        readonly property real dark: Theme.dark ? 1 : 0
        readonly property real large: root.large ? 1 : 0
        readonly property real presence: root.presence
        readonly property real glow: root.glow
        readonly property real mirror: root.mirror
        fragmentShader: "shaders/glass.frag.qsb"
    }
    Rectangle {
        visible: !root.bends
        anchors.fill: parent
        radius: root.radius
        color: Theme.plate
        border.width: 1; border.color: Theme.line
    }
}
