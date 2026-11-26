import QtQuick
import QtQuick.Shapes

// Circular progress: a faint track and a blue arc from the top, clockwise. Children are
// centred inside the ring.
Item {
    id: root
    property real value: 0                 // 0 to 1
    property real size: 22
    property real thickness: 3
    property color color: Tokens.accent
    property color trackColor: Qt.rgba(1, 1, 1, 0.16)
    default property alias content: holder.data
    readonly property real radius: (size - thickness) / 2
    implicitWidth: size; implicitHeight: size
    width: size; height: size
    Shape {
        anchors.fill: parent
        // smooth curves where Qt has them (6.6 and newer)
        Component.onCompleted: if (Shape.CurveRenderer !== undefined) preferredRendererType = Shape.CurveRenderer
        ShapePath {
            strokeColor: root.trackColor; strokeWidth: root.thickness; fillColor: "transparent"; capStyle: ShapePath.FlatCap
            PathAngleArc { centerX: root.size / 2; centerY: root.size / 2; radiusX: root.radius; radiusY: root.radius; startAngle: 0; sweepAngle: 360 }
        }
        ShapePath {
            strokeColor: root.value > 0 ? root.color : "transparent"; strokeWidth: root.thickness; fillColor: "transparent"; capStyle: ShapePath.RoundCap
            PathAngleArc {
                centerX: root.size / 2; centerY: root.size / 2; radiusX: root.radius; radiusY: root.radius
                startAngle: -90; sweepAngle: 360 * Math.min(1, Math.max(0.001, root.value))
            }
        }
    }
    Item { id: holder; anchors.centerIn: parent; width: childrenRect.width; height: childrenRect.height }
}
