import QtQuick
import QtQuick.Shapes

// One soft radial pool of colour. Used to build the ambient wash that glows through the glass.
Shape {
    id: root
    property color color: "white"
    property real radius: 300
    property real cx: 0
    property real cy: 0
    x: cx - radius; y: cy - radius
    width: radius * 2; height: radius * 2
    Component.onCompleted: if (Shape.CurveRenderer !== undefined) preferredRendererType = Shape.CurveRenderer   // smooth curves, from Qt 6.6
    ShapePath {
        strokeColor: "transparent"; strokeWidth: 0
        fillGradient: RadialGradient {
            centerX: root.radius; centerY: root.radius; centerRadius: root.radius
            focalX: root.radius; focalY: root.radius
            GradientStop { position: 0.0; color: root.color }
            GradientStop { position: 0.35; color: Qt.rgba(root.color.r, root.color.g, root.color.b, root.color.a * 0.62) }
            GradientStop { position: 0.7; color: Qt.rgba(root.color.r, root.color.g, root.color.b, root.color.a * 0.18) }
            GradientStop { position: 1.0; color: Qt.rgba(root.color.r, root.color.g, root.color.b, 0) }
        }
        startX: 0; startY: 0
        PathLine { x: root.width; y: 0 }
        PathLine { x: root.width; y: root.height }
        PathLine { x: 0; y: root.height }
        PathLine { x: 0; y: 0 }
    }
}
