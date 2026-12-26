import QtQuick
import QtQuick.Shapes

Item {
    id: root
    property color color: Theme.accent
    property real thickness: 2
    implicitWidth: 16
    implicitHeight: 16
    Accessible.ignored: true
    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: root.color
            strokeWidth: root.thickness
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            PathAngleArc {
                centerX: root.width / 2; centerY: root.height / 2
                radiusX: (root.width - root.thickness) / 2; radiusY: radiusX
                startAngle: 0; sweepAngle: 270
            }
        }
        RotationAnimator on rotation { from: 0; to: 360; duration: 900; loops: Animation.Infinite; running: root.visible }
    }
}
