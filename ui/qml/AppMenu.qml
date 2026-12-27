import QtQuick
import QtQuick.Controls.Basic

Menu {
    id: root
    property Backdrop behind
    implicitWidth: 210
    padding: 5
    background: Glass { behind: root.behind; radius: 13; large: true; presence: root.opened ? 1 : 0.4; Behavior on presence { NumberAnimation { duration: 160 } } }
    exit: Transition { NumberAnimation { property: "opacity"; to: 0; duration: 140 } }
}
