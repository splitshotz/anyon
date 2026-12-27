import QtQuick
import QtQuick.Controls.Basic

// A scroll bar that lies over the content and fades when nothing moves
ScrollBar {
    id: root
    padding: 3
    minimumSize: 0.08
    contentItem: Rectangle {
        implicitWidth: root.hovered || root.pressed ? 9 : 7
        radius: width / 2
        color: Theme.ink(root.pressed ? 0.55 : 0.38)
        opacity: root.size < 1 && (root.active || root.hovered) ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 200 } }
    }
}
