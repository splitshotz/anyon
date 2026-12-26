import QtQuick

// The app's own icon, or its first letter on a quiet colour of its own when the bundle has no icon we can read.
Item {
    id: root
    required property var app
    implicitWidth: 88
    implicitHeight: 88
    Accessible.ignored: true
    readonly property bool usable: (app?.icon ?? "") !== "" && picture.status !== Image.Error
    Image {
        id: picture
        anchors.fill: parent
        // the version makes an updated app show its new icon
        source: root.app?.icon ? "file://" + encodeURI(root.app.icon).replace(/#/g, "%23").replace(/\?/g, "%3F") + "#" + root.app.version : ""
        sourceSize: Qt.size(width * Screen.devicePixelRatio, height * Screen.devicePixelRatio)
        fillMode: Image.PreserveAspectFit
        asynchronous: true
        cache: false
        smooth: true
        mipmap: true
    }
    Rectangle {
        visible: !root.usable
        // Mac icons leave this much air around their own shape
        width: Math.round(root.width * 0.82); height: width
        radius: width * 0.225
        anchors.centerIn: parent
        readonly property real hue: {
            let h = 7
            for (const c of root.app?.id ?? "") h = (h * 31 + c.charCodeAt(0)) % 360
            return h / 360
        }
        color: Theme.dark ? Qt.hsla(hue, 0.22, 0.32, 1) : Qt.hsla(hue, 0.30, 0.84, 1)
        Text {
            anchors.centerIn: parent
            text: Array.from(root.app?.name ?? "?")[0]?.toUpperCase() ?? "?"
            font.pixelSize: parent.width * 0.48
            font.weight: Font.DemiBold
            color: Theme.dark ? Qt.hsla(parent.hue, 0.35, 0.86, 1) : Qt.hsla(parent.hue, 0.45, 0.26, 1)
        }
    }
}
