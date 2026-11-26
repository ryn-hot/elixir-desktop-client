import QtQuick
import QtQuick.Shapes

// Activity spinner: a faint ring with a bright arc travelling round it. Reads as "working"
// even in a still picture, and matches the progress ring.
Item {
    id: root
    property real size: 16
    property color color: "white"
    property bool running: true
    property real angle: 20                // where the arc starts, in degrees; animated while running
    readonly property real thickness: Math.max(1.7, size * 0.15)
    implicitWidth: size; implicitHeight: size
    width: size; height: size
    Shape {
        anchors.fill: parent
        // smooth curves where Qt has them (6.6 and newer)
        Component.onCompleted: if (Shape.CurveRenderer !== undefined) preferredRendererType = Shape.CurveRenderer
        ShapePath {
            strokeColor: Qt.rgba(root.color.r, root.color.g, root.color.b, root.color.a * 0.26)
            strokeWidth: root.thickness; fillColor: "transparent"; capStyle: ShapePath.FlatCap
            PathAngleArc {
                centerX: root.size / 2; centerY: root.size / 2
                radiusX: (root.size - root.thickness) / 2; radiusY: (root.size - root.thickness) / 2
                startAngle: 0; sweepAngle: 360
            }
        }
        ShapePath {
            strokeColor: root.color; strokeWidth: root.thickness; fillColor: "transparent"; capStyle: ShapePath.RoundCap
            PathAngleArc {
                centerX: root.size / 2; centerY: root.size / 2
                radiusX: (root.size - root.thickness) / 2; radiusY: (root.size - root.thickness) / 2
                startAngle: root.angle; sweepAngle: 105
            }
        }
    }
    NumberAnimation on angle { running: root.running && root.visible; from: -90; to: 270; duration: 800; loops: Animation.Infinite }
}
