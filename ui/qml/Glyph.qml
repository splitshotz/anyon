import QtQuick
import QtQuick.Shapes

// A small line drawing on a 16 x 16 grid, sharp at every scale.
Item {
    id: root
    property string path
    property color color: Theme.text
    property bool filled: false
    implicitWidth: 16
    implicitHeight: 16
    Accessible.ignored: true
    Shape {
        width: 16; height: 16
        anchors.centerIn: parent
        scale: root.width / 16
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: root.filled ? "transparent" : root.color
            fillColor: root.filled ? root.color : "transparent"
            strokeWidth: 1.6
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            PathSvg { path: root.path }
        }
    }
}
