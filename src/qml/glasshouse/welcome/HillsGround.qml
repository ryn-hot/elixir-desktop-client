import QtQuick
import QtQuick.Shapes
import ".."

// The ground behind the Welcome card: cool, quiet hills under a blue sky, drawn from shapes (no
// picture file: nothing can be fetched before a sign-in). Over them a gradient that settles the
// picture so the card is the only thing asking for attention, and the brand's blue glow behind
// the card. A port of the approved drawing's ground, the "hills" scene only. It is still and
// takes no press; its shapes are worked out once for each size of the window.
//
//   glowX, glowY, glowRadius   where the glow sits (by default behind the card, a third down)
Item {
    id: root
    objectName: "welcomeGround"
    property real glowX: width / 2
    property real glowY: height * 330 / 900
    property real glowRadius: 520

    // The approved drawing's scene: its hue, and the seed its title gave.
    readonly property real hue: 0.60
    readonly property int key: 39647         // the lab's hash of the drawing's title, "Winter Almanac"
    readonly property var scene: build(Math.round(width), Math.round(height))

    function build(w, h) {
        var out = { sky: ["#000000", "#000000", "#000000"], sun: null, hills: [] }
        if (w < 2 || h < 2) return out
        var m = Math.min(w, h), tall = h > w * 1.15
        var wide = w > h * 2.4 && w > 700
        var TAU = 6.28318
        var hue = root.hue, key = root.key

        function R(i) { var x = Math.sin(key * 12.9898 + i * 78.233) * 43758.5453; return x - Math.floor(x) }
        function C(dh, s, l) { return Qt.hsla((hue + dh + 2) % 1, s, l, 1) }
        function f(v) { return (Math.round(v * 10) / 10).toString() }
        function waveY(x, y, amp, fr, ph) {
            var u = (x + 1) / (w + 2)
            return y - amp * (0.5 + 0.34 * Math.sin(TAU * (u * fr + ph)) + 0.16 * Math.sin(TAU * (u * fr * 2.3 + ph * 1.7)))
        }
        function wave(y, amp, fr, ph) {   // rolling ground, closed to the bottom edge
            var n = w > 600 ? 80 : w > 200 ? 40 : 22, d = "M-1 " + f(h + 2)
            for (var i = 0; i <= n; i++) { var x = -1 + (w + 2) * i / n; d += " L" + f(x) + " " + f(waveY(x, y, amp, fr, ph)) }
            return d + " L" + f(w + 1) + " " + f(h + 2) + " Z"
        }

        var br = R(2)
        out.sky = [C(0.05, 0.55, 0.20 + 0.10 * br), C(-0.02, 0.62, 0.42 + 0.08 * br), C(-0.09, 0.80, 0.68)]
        // A quiet scene has no sun, only its light, in the sky's own hue (the cool sign-in sky).
        out.sun = { x: w * (0.22 + 0.56 * R(1)), y: h * (tall ? 0.27 : 0.30), r: m * 0.95,
                    c: Qt.hsla((hue + 0.955) % 1, 0.85, 0.66, 0.35) }
        var n = 4, y0 = h * (tall ? 0.52 : 0.50), step = (h - y0) / n
        for (var i = 0; i < n; i++) {
            var yy = y0 + step * i + step * 0.55, amp = m * (0.22 - 0.035 * i)
            var fr = 0.7 + 0.5 * R(10 + i) + (wide ? 1.2 : 0), ph = R(20 + i)
            out.hills.push({ d: wave(yy, amp, fr, ph), y1: yy - amp, y2: yy + step,
                             c: C(0.015 * i, 0.50 + 0.03 * i, 0.46 - 0.115 * i),
                             c2: C(0.015 * i + 0.02, 0.55, 0.36 - 0.10 * i) })
        }
        return out
    }

    Item {
        id: picture
        anchors.fill: parent
        clip: true
        // On a graphics card the whole ground is kept as one picture, drawn again only when the
        // window changes size.
        layer.enabled: GraphicsInfo.api !== GraphicsInfo.Software

        Rectangle { anchors.fill: parent; color: Tokens.base }
        Rectangle { anchors.fill: parent; color: root.scene.sky[2] }
        Rectangle {   // the sky
            width: parent.width; height: Math.max(1, Math.ceil(parent.height * 0.78))
            gradient: Gradient {
                GradientStop { position: 0.0; color: root.scene.sky[0] }
                GradientStop { position: 0.42; color: root.scene.sky[1] }
                GradientStop { position: 1.0; color: root.scene.sky[2] }
            }
        }
        Glow {   // the sun's light, with no sun
            objectName: "welcomeGroundSun"
            visible: root.scene.sun !== null
            cx: root.scene.sun ? root.scene.sun.x : 0
            cy: root.scene.sun ? root.scene.sun.y : 0
            radius: root.scene.sun ? Math.max(1, root.scene.sun.r) : 1
            color: root.scene.sun ? root.scene.sun.c : "transparent"
        }
        Repeater {
            model: root.scene.hills
            Shape {
                width: root.width; height: root.height
                Component.onCompleted: if (Shape.CurveRenderer !== undefined) preferredRendererType = Shape.CurveRenderer
                ShapePath {
                    strokeColor: "transparent"; strokeWidth: 0
                    fillGradient: LinearGradient {
                        x1: 0; y1: modelData.y1; x2: 0; y2: modelData.y2
                        GradientStop { position: 0.0; color: modelData.c }
                        GradientStop { position: 1.0; color: modelData.c2 }
                    }
                    PathSvg { path: modelData.d }
                }
            }
        }
        Shape {   // vignette: darker corners pull the eye to the middle
            width: root.width; height: root.height
            Component.onCompleted: if (Shape.CurveRenderer !== undefined) preferredRendererType = Shape.CurveRenderer
            ShapePath {
                strokeColor: "transparent"; strokeWidth: 0
                fillGradient: RadialGradient {
                    centerX: root.width / 2; centerY: root.height * 0.45
                    focalX: root.width / 2; focalY: root.height * 0.45
                    centerRadius: Math.max(1, Math.sqrt(root.width * root.width + root.height * root.height) * 0.62)
                    GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, 0.0) }
                    GradientStop { position: 0.55; color: Qt.rgba(0, 0, 0, 0.0) }
                    GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.44) }
                }
                startX: 0; startY: 0
                PathLine { x: root.width; y: 0 }
                PathLine { x: root.width; y: root.height }
                PathLine { x: 0; y: root.height }
                PathLine { x: 0; y: 0 }
            }
        }
        Rectangle {   // settle the picture so the card is the only thing asking for attention
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.rgba(0.03, 0.04, 0.07, 0.50) }
                GradientStop { position: 0.45; color: Qt.rgba(0.03, 0.04, 0.07, 0.22) }
                GradientStop { position: 1.0; color: Qt.rgba(0.03, 0.04, 0.07, 0.62) }
            }
        }
        Glow {   // the brand's light behind the card
            objectName: "welcomeGroundGlow"
            cx: root.glowX; cy: root.glowY; radius: root.glowRadius
            color: Qt.rgba(Tokens.brandGlow.r, Tokens.brandGlow.g, Tokens.brandGlow.b, 0.20)
        }
    }
}
