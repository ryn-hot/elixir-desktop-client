import QtQuick
import QtQuick.Shapes

// The Elixir mark: a drop of blue glass. Drawn in code, no image needed.
//
//   BrandMark { size: 24 }                                sidebar size
//   BrandMark { size: 84 }                                hero size: a bead of glass, with light pooled beneath it
//   BrandMark { size: 16 }                                the smallest
//   BrandMark { size: 20; mono: true; color: "white" }    one flat colour
//
// `size` is the height of the drop itself, from its point to the foot of the bowl. A 16 px
// mark is a drop 16 px tall. The drop is about 0.71 as wide as it is tall and stands in a
// square item of `size`. centreX, inkX, inkWidth and bowlCenterY say where the drop is inside
// the item, so a parent can align to the drop itself. trueWidth is 0.711 x size on every
// screen: use it to place things beside the drop that must not move from screen to screen.
//
// Two drawings, one drop:
//   32 px and up   the bead of glass, built from shapes: a fine bright rim that fades towards
//                  the foot, a soft highlight set inside the upper left of the bowl, light
//                  gathered low on the far side and a darker band where the glass turns under
//                  at the foot. From 48 px light pools beneath the drop (`glow`).
//   under 32 px    the same bead, cut for its size the way a type designer cuts a small size,
//                  and painted straight onto the pixels of the screen. See "The small drop".
//
// The highlight is soft at every size: no hard white streak, no sparkle.
//
// The outline is the one teardrop the product has always used: a point, two sides that swell
// without ever turning inwards, a round bowl.
Item {
    id: root
    property real size: 32                  // height of the drop
    property bool mono: false               // one flat colour, no glass
    property color color: Tokens.text       // the colour used when mono
    property bool rich: size >= 32          // the large drawing (shapes). false: the small drop, painted
    property bool simple: size < 24         // true under 24 px. Kept for callers that read it: nothing is drawn differently at 24 any more
    property bool glow: size >= 48          // light pooled beneath the drop (large drawing only)
    property real glowStrength: 1.0
    // the light is fullest on a large drop and eases off as the drop gets smaller
    readonly property real glowLevel: glowStrength * Math.max(0.72, Math.min(1.0, size / 104))
    // Small drop only. false: the centre line runs down a column of pixels, the drop is an odd
    // number of pixels wide and its point is one pixel. true: the centre line runs between two
    // columns, the drop is an even number of pixels wide and its point is two pixels. Use true
    // when the drop must stand exactly in the middle of something an even number of pixels
    // wide (the app icon tile).
    property bool between: false

    width: size; height: size
    implicitWidth: size; implicitHeight: size

    // ── Geometry ───────────────────────────────────────────────────────────────
    // The outline is kept on the 24-unit icon grid it was first drawn on, where it runs from
    // 2.2 to 21.6. That span is scaled to fill the height of the item exactly.
    readonly property real gCx: 12
    readonly property real gCy: 14.7        // centre of the round bowl
    readonly property real gR: 6.9          // bowl radius
    readonly property real gTip: 2.2        // y of the point
    readonly property real gShoulder: 7.8   // how far below the point the side turns vertical
    readonly property real gTipK: 1.509     // 1 / sin(half the tip angle): keeps an inset parallel at the point
    readonly property real gSpan: gCy + gR - gTip       // 19.4: the height of the drop on the grid
    readonly property real u: size / gSpan              // one grid unit, in pixels

    // Where the drop is inside the item. The large drop stands in the middle of the item and is
    // 0.711 x size wide. The small drop is fitted to the pixels (see below), so its centre line
    // is up to half a pixel right of the middle and its width moves in steps of two pixels.
    readonly property real nudge: rich ? 0 : fitCentre - size / 2
    readonly property real centreX: size / 2 + nudge            // the centre line of the drop
    readonly property real inkWidth: rich ? gR * 2 * u : fitR * 2
    readonly property real trueWidth: gR * 2 * u                // 0.711 x size: the width of the outline before it is fitted. The same on every screen
    readonly property real inkX: centreX - inkWidth / 2
    readonly property real inkTop: 0
    readonly property real inkBottom: rich ? size : fitHeight
    readonly property real inkHeight: rich ? size : fitHeight
    readonly property real bowlCenterY: rich ? (gCy - gTip) * u : fitHeight - idealR     // 0.644 x size
    readonly property real balanceY: (12.9 - gTip) * u          // 0.552 x size: where the eye puts the middle of the drop

    function n(v) { return (Math.round(v * 100) / 100).toString() }

    // Outline of the drop, pulled in by `d` grid units all the way round. Pixels, in `art`.
    function drop(d) {
        var r = (gR - d) * u, cx = gCx * u, cy = gCy * u
        var ty = (gTip + d * gTipK) * u
        var sy = ty + gShoulder * (gR - d) / gR * u
        return "M" + n(cx) + " " + n(ty)
             + " C" + n(cx) + " " + n(ty) + " " + n(cx - r) + " " + n(sy) + " " + n(cx - r) + " " + n(cy)
             + " A" + n(r) + " " + n(r) + " 0 0 0 " + n(cx + r) + " " + n(cy)
             + " C" + n(cx + r) + " " + n(sy) + " " + n(cx) + " " + n(ty) + " " + n(cx) + " " + n(ty) + " Z"
    }
    // The same outline drawn the other way round, so that with drop() it cuts a hole: a ring.
    function dropBack(d) {
        var r = (gR - d) * u, cx = gCx * u, cy = gCy * u
        var ty = (gTip + d * gTipK) * u
        var sy = ty + gShoulder * (gR - d) / gR * u
        return "M" + n(cx) + " " + n(ty)
             + " C" + n(cx) + " " + n(ty) + " " + n(cx + r) + " " + n(sy) + " " + n(cx + r) + " " + n(cy)
             + " A" + n(r) + " " + n(r) + " 0 0 1 " + n(cx - r) + " " + n(cy)
             + " C" + n(cx - r) + " " + n(sy) + " " + n(cx) + " " + n(ty) + " " + n(cx) + " " + n(ty) + " Z"
    }
    // A point on the left-hand contour of the drop inset by d. p 0..1 runs down the side from the
    // point to the widest part; p above 1 carries on round the bowl (p 2 = the very bottom).
    function contour(d, p) {
        var r = gR - d, ty = gTip + d * gTipK, sy = ty + gShoulder * r / gR
        if (p <= 1) {
            var t = p, m = 1 - t
            var a = m * m * m + 3 * m * m * t, b = 3 * m * t * t, c = t * t * t
            return [gCx * a + (gCx - r) * (b + c), ty * a + sy * b + gCy * c]
        }
        var ang = Math.PI - (p - 1) * Math.PI / 2
        return [gCx + r * Math.cos(ang), gCy + r * Math.sin(ang)]
    }
    // A point on the bowl, inset by d. deg 0 = right, 90 = bottom, 180 = left.
    function bowlPoint(d, deg) {
        var a = deg * Math.PI / 180
        return [gCx + (gR - d) * Math.cos(a), gCy + (gR - d) * Math.sin(a)]
    }
    function smooth(pts) {   // cubic segments through the points (Catmull-Rom), without the first move
        var s = ""
        for (var i = 0; i < pts.length - 1; i++) {
            var p0 = pts[Math.max(0, i - 1)], p1 = pts[i], p2 = pts[i + 1], p3 = pts[Math.min(pts.length - 1, i + 2)]
            s += " C" + n((p1[0] + (p2[0] - p0[0]) / 6) * u) + " " + n((p1[1] + (p2[1] - p0[1]) / 6) * u)
               + " " + n((p2[0] - (p3[0] - p1[0]) / 6) * u) + " " + n((p2[1] - (p3[1] - p1[1]) / 6) * u)
               + " " + n(p2[0] * u) + " " + n(p2[1] * u)
        }
        return s
    }
    // A crescent lying against a run of points: pointed at both ends, `w` grid units at its
    // thickest, swelling towards the middle of the drop. `skew` below 1 moves the thickest
    // part towards the start.
    function crescent(edge, w, skew) {
        var k = edge.length - 1, inner = []
        for (var i = 1; i < k; i++) {
            var a = edge[i - 1], b = edge[i + 1]
            var dx = b[0] - a[0], dy = b[1] - a[1], len = Math.sqrt(dx * dx + dy * dy) || 1
            var s = Math.pow(i / k, skew)
            var t = w * Math.pow(Math.sin(Math.PI * s), 0.85)
            inner.push([edge[i][0] + dy / len * t, edge[i][1] - dx / len * t])
        }
        var back = [edge[k]]
        for (var j = inner.length - 1; j >= 0; j--) back.push(inner[j])
        back.push(edge[0])
        return "M" + n(edge[0][0] * u) + " " + n(edge[0][1] * u) + smooth(edge) + smooth(back) + " Z"
    }
    function arc(d, from, to, steps) {   // points along the bowl, clockwise on screen when from > to
        var out = []
        for (var i = 0; i <= steps; i++) out.push(bowlPoint(d, from + (to - from) * i / steps))
        return out
    }

    readonly property string outline: drop(0)
    // The soft highlight is a ring of light on a wide circle that touches the outline on the lit
    // shoulder (at hlAt down the left side) and stands clear of it everywhere else, so the
    // light is strongest there and feathers away towards the point and round the bowl.
    readonly property real hlAt: 0.78
    readonly property real hlR: 40
    readonly property var hlCentre: {
        var p = contour(0, hlAt), a = contour(0, hlAt - 0.01), b = contour(0, hlAt + 0.01)
        var dx = b[0] - a[0], dy = b[1] - a[1], len = Math.sqrt(dx * dx + dy * dy)
        return [p[0] + dy / len * hlR, p[1] - dx / len * hlR]
    }
    function hlStop(inside) { return (hlR - inside) / hlR }     // gradient position, `inside` grid units in from the circle

    // ── The bead of glass (32 px and up) ───────────────────────────────────────
    // rim: one pixel wide, a little more on a very large drop and a little less on a small one
    readonly property real fineRim: (size >= 48 ? Math.max(1.0, size / 132) : 0.8) / u
    readonly property string rimRing: drop(0) + " " + dropBack(fineRim)
    // a glint where the light leaves the glass, on the rim at the lower right
    readonly property string glint: crescent(arc(0, 78, 6, 16), fineRim * 1.5, 1.0)
    // the lower half of the bowl: where the darker band at the foot is allowed to fall
    readonly property string foot: "M" + n((gCx - gR) * u) + " " + n(gCy * u)
                                 + " A" + n(gR * u) + " " + n(gR * u) + " 0 0 0 " + n((gCx + gR) * u) + " " + n(gCy * u) + " Z"
    // light pooled beneath the drop: a low, wide ellipse centred just under the foot of the bowl
    readonly property real poolRx: inkWidth * 0.82
    readonly property real poolRy: poolRx * 0.36
    readonly property real poolY: (gCy + gR + 0.2) * u           // in `art`

    // A soft-edged ellipse of light: a round fade, flattened and turned. It has no outline of
    // its own, so it can lie inside the glass without reading as a sticker.
    component Sheen: Shape {
        id: sh
        property real cx: 0                 // centre, pixels
        property real cy: 0
        property real across: 10            // radius across (before turning: horizontal)
        property real along: 10             // radius along (before turning: vertical)
        property real turn: 0               // degrees, clockwise
        property color tint: "white"
        property real peak: 0.4             // opacity at its heart
        property real pull: 0               // moves the heart towards the lit side, 0..1
        property bool diffuse: false        // a looser fade, for light seen through the glass
        // where the fade has fallen to what: a held heart and a short feather, or one long fade
        readonly property var fade: diffuse ? [0.20, 0.82, 0.42, 0.52, 0.64, 0.24, 0.84, 0.07]
                                            : [0.30, 0.94, 0.52, 0.70, 0.70, 0.36, 0.86, 0.10]
        x: cx - across; y: cy - across
        width: across * 2; height: across * 2
        Component.onCompleted: if (Shape.CurveRenderer !== undefined) preferredRendererType = Shape.CurveRenderer   // smooth curves, from Qt 6.6
        transform: [
            Scale { origin.x: sh.across; origin.y: sh.across; yScale: sh.along / sh.across },
            Rotation { origin.x: sh.across; origin.y: sh.across; angle: sh.turn }
        ]
        ShapePath {
            strokeColor: "transparent"; strokeWidth: 0
            fillGradient: RadialGradient {
                centerX: sh.across; centerY: sh.across; centerRadius: sh.across
                focalX: sh.across * (1 - sh.pull); focalY: sh.across * (1 - sh.pull * 0.6)
                GradientStop { position: 0.0; color: Qt.rgba(sh.tint.r, sh.tint.g, sh.tint.b, sh.peak) }
                GradientStop { position: sh.fade[0]; color: Qt.rgba(sh.tint.r, sh.tint.g, sh.tint.b, sh.peak * sh.fade[1]) }
                GradientStop { position: sh.fade[2]; color: Qt.rgba(sh.tint.r, sh.tint.g, sh.tint.b, sh.peak * sh.fade[3]) }
                GradientStop { position: sh.fade[4]; color: Qt.rgba(sh.tint.r, sh.tint.g, sh.tint.b, sh.peak * sh.fade[5]) }
                GradientStop { position: sh.fade[6]; color: Qt.rgba(sh.tint.r, sh.tint.g, sh.tint.b, sh.peak * sh.fade[7]) }
                GradientStop { position: 1.0; color: Qt.rgba(sh.tint.r, sh.tint.g, sh.tint.b, 0) }
            }
            startX: 0; startY: 0
            PathLine { x: sh.width; y: 0 }
            PathLine { x: sh.width; y: sh.height }
            PathLine { x: 0; y: sh.height }
            PathLine { x: 0; y: 0 }
        }
    }

    Item {
        id: art
        x: root.centreX - root.gCx * root.u
        y: -root.gTip * root.u
        width: 24 * root.u; height: 24 * root.u

        // ── One flat colour ────────────────────────────────────────────────────
        Shape {
            visible: root.mono && root.rich
            anchors.fill: parent
            Component.onCompleted: if (Shape.CurveRenderer !== undefined) preferredRendererType = Shape.CurveRenderer   // smooth curves, from Qt 6.6
            ShapePath {
                strokeColor: "transparent"; strokeWidth: 0; fillColor: root.color
                PathSvg { path: root.outline }
            }
        }

        // ── Light pooled beneath the drop (large sizes) ────────────────────────
        // Low and wide, so it reads as light gathered under the drop, not a haze round it.
        Glow {
            visible: !root.mono && root.glow
            cx: root.gCx * root.u; cy: root.poolY - root.poolRy + root.poolRx
            radius: root.poolRx
            transform: Scale { yScale: root.poolRy / root.poolRx }
            color: Qt.rgba(Tokens.brandGlow.r, Tokens.brandGlow.g, Tokens.brandGlow.b, 0.34 * root.glowLevel)
        }
        Glow {   // brighter at its heart, right under the bowl
            visible: !root.mono && root.glow
            cx: root.gCx * root.u; cy: root.poolY - root.poolRy * 0.5 + root.poolRx * 0.52
            radius: root.poolRx * 0.52
            transform: Scale { yScale: root.poolRy * 0.5 / (root.poolRx * 0.52) }
            color: Qt.rgba(Tokens.brandTop.r, Tokens.brandTop.g, Tokens.brandTop.b, 0.22 * root.glowLevel)
        }

        // ── 32 px and up: the bead of glass ────────────────────────────────────
        Shape {
            visible: !root.mono && root.rich
            anchors.fill: parent
            Component.onCompleted: if (Shape.CurveRenderer !== undefined) preferredRendererType = Shape.CurveRenderer   // smooth curves, from Qt 6.6

            // body: lighter and a touch towards cyan at the top, deep at the bottom
            ShapePath {
                strokeColor: "transparent"; strokeWidth: 0
                fillGradient: LinearGradient {
                    x1: 0; y1: root.gTip * root.u; x2: 0; y2: (root.gCy + root.gR) * root.u
                    GradientStop { position: 0.0; color: Tokens.brandTop }
                    GradientStop { position: 0.30; color: "#379FFF" }
                    GradientStop { position: 0.58; color: Tokens.brand }
                    GradientStop { position: 1.0; color: Tokens.brandBottom }
                }
                PathSvg { path: root.outline }
            }
            // depth: the glass thickens towards the bottom of the bowl
            ShapePath {
                strokeColor: "transparent"; strokeWidth: 0
                fillGradient: RadialGradient {
                    centerX: root.gCx * root.u; centerY: 9.0 * root.u; centerRadius: 12.7 * root.u
                    focalX: centerX; focalY: centerY
                    GradientStop { position: 0.0; color: Qt.rgba(0.02, 0.12, 0.46, 0.0) }
                    GradientStop { position: 0.58; color: Qt.rgba(0.02, 0.12, 0.46, 0.0) }
                    GradientStop { position: 1.0; color: Qt.rgba(0.02, 0.10, 0.42, 0.40) }
                }
                PathSvg { path: root.outline }
            }
            // the darker band where the glass turns under: just inside the lower edge, deepest
            // a little to the left of the foot and gone by the widest part of the bowl. (A fade
            // on a circle that touches the bowl there and stands inside it everywhere else.)
            ShapePath {
                strokeColor: "transparent"; strokeWidth: 0
                fillGradient: RadialGradient {
                    centerX: (root.gCx + 0.55) * root.u; centerY: (root.gCy - 2.4) * root.u; centerRadius: 9.36 * root.u
                    focalX: centerX; focalY: centerY
                    GradientStop { position: 0.0; color: Qt.rgba(0.01, 0.07, 0.34, 0.0) }
                    GradientStop { position: 0.83; color: Qt.rgba(0.01, 0.07, 0.34, 0.0) }
                    GradientStop { position: 0.92; color: Qt.rgba(0.01, 0.07, 0.34, 0.22) }
                    GradientStop { position: 1.0; color: Qt.rgba(0.01, 0.06, 0.30, 0.56) }
                }
                PathSvg { path: root.foot }
            }
            // light let in at the lit edge and feathered into the glass, behind the rim
            ShapePath {
                strokeColor: "transparent"; strokeWidth: 0
                fillGradient: RadialGradient {
                    centerX: root.hlCentre[0] * root.u; centerY: root.hlCentre[1] * root.u; centerRadius: root.hlR * root.u
                    focalX: centerX; focalY: centerY
                    GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.0) }
                    GradientStop { position: root.hlStop(2.2); color: Qt.rgba(1, 1, 1, 0.0) }
                    GradientStop { position: root.hlStop(0.9); color: Qt.rgba(1, 1, 1, 0.09) }
                    GradientStop { position: 1.0; color: Qt.rgba(1, 1, 1, 0.20) }
                }
                PathSvg { path: root.outline }
            }
        }
        // light carried through the glass and gathered low on the far side, lying along the
        // inside of the bowl
        Sheen {
            visible: !root.mono && root.rich
            cx: (root.gCx + 2.05) * root.u; cy: (root.gCy + 2.25) * root.u
            across: 3.0 * root.u; along: 5.3 * root.u; turn: 47
            tint: Qt.rgba(0.50, 0.87, 1.0, 1); peak: 0.64; diffuse: true
        }
        // the highlight: soft, about a quarter of the width of the drop, set inside the upper
        // left of the bowl and leaning with the shoulder
        Sheen {
            visible: !root.mono && root.rich
            cx: (root.gCx - 3.15) * root.u; cy: (root.gCy - 2.25) * root.u
            across: 2.3 * root.u; along: 4.4 * root.u; turn: 20
            peak: 0.47; pull: 0.16
        }

        // the rim, drawn last so it stays one crisp line
        Shape {
            visible: !root.mono && root.rich
            anchors.fill: parent
            Component.onCompleted: if (Shape.CurveRenderer !== undefined) preferredRendererType = Shape.CurveRenderer   // smooth curves, from Qt 6.6
            // bright where the light arrives, fading away towards the foot
            ShapePath {
                strokeColor: "transparent"; strokeWidth: 0
                fillGradient: LinearGradient {
                    x1: 8 * root.u; y1: root.gTip * root.u
                    x2: 13 * root.u; y2: (root.gCy + root.gR) * root.u
                    GradientStop { position: 0.0; color: Qt.rgba(Tokens.brandRim.r, Tokens.brandRim.g, Tokens.brandRim.b, 0.86) }
                    GradientStop { position: 0.30; color: Qt.rgba(Tokens.brandRim.r, Tokens.brandRim.g, Tokens.brandRim.b, 0.74) }
                    GradientStop { position: 0.57; color: Qt.rgba(Tokens.brandRim.r, Tokens.brandRim.g, Tokens.brandRim.b, 0.46) }
                    GradientStop { position: 0.80; color: Qt.rgba(Tokens.brandRim.r, Tokens.brandRim.g, Tokens.brandRim.b, 0.16) }
                    GradientStop { position: 1.0; color: Qt.rgba(Tokens.brandRim.r, Tokens.brandRim.g, Tokens.brandRim.b, 0.05) }
                }
                PathSvg { path: root.rimRing }
            }
            // and a glint where it leaves, low on the far side
            ShapePath {
                strokeColor: "transparent"; strokeWidth: 0
                fillColor: Qt.rgba(Tokens.brandRim.r, Tokens.brandRim.g, Tokens.brandRim.b, 0.40)
                PathSvg { path: root.glint }
            }
        }
    }

    // ── The small drop (under 32 px) ───────────────────────────────────────────
    // One drawing for every size under 32 px. Each part of it is a smooth function of `size`,
    // and at 32 px each takes the value the large drawing uses, so the two meet.
    //
    // As the drop gets smaller
    //   - the shoulders are a touch fuller and the point a touch blunter
    //   - the bright edge stays one pixel wide, so it is relatively thicker; it is a light blue,
    //     not the near-white of the large drop, and like the large drop's it fades away towards
    //     the foot, so it never reads as an outline
    //   - the highlight sits a little nearer the centre line (blue shows between it and the
    //     edge), stands a little more upright, and is a touch stronger
    //   - the light gathered low on the far side fades away (gone at 15 px)
    //   - the lights that fall on one side of the edge only fade away: at 26 px and under the
    //     edge is lit the same on both sides, so nothing makes the drop look as if it leans
    //
    // Fitted to the pixels of the screen, at whole sizes
    //   - the centre line runs down a column of pixels, so the point is one pixel (see `between`
    //     for the other case)
    //   - the drop is an odd number of pixels wide, the nearest to 0.711 x size, so both sides
    //     of the bowl end on pixel edges. Only the widest part of the bowl is moved to get
    //     there: the point and the foot stay where the true outline has them, and the
    //     shoulders give a little the other way, so drops in a run of sizes look evenly full
    //     although the width moves in steps of two
    //   - the point is at the top edge of the item and the foot on a pixel edge
    //   - the highlight is centred on a pixel or between two
    // The pixel is the screen's own, so the drop is fitted afresh at 1x, 1.25x, 1.5x and 2x.
    // A size that is not a whole number keeps its true height and width, so a drop can grow
    // smoothly; only its centre line is fitted.
    //
    // It is painted, not built from shapes. The shape renderer softens every edge over one
    // layout pixel; the painter fills exactly, so an edge that lands on a pixel is one clean
    // edge and the left half of the drop is the mirror image of the right. The painting is laid
    // on whole screen pixels wherever the item is put, as text is, so a parent may place the
    // drop between pixels without blurring it. Faded, it fades as one piece.
    //
    // Two things to know when using it:
    //   - give it a whole size. BrandLockup rounds the size it passes on.
    //   - do not put it inside an item that is scaled or turned: there it is drawn as it comes,
    //     and goes soft. To animate a small drop, move it or fade it.
    // The pixels the small drop is fitted to: those of the screen it is on. Leave this alone in
    // the app. Set it only to show what another screen would draw: pixelRatio 1 paints exactly
    // the pixels of an ordinary 1x screen whatever screen this one is, so a picture taken of it
    // at one texel for each layout pixel (ShaderEffectSource, textureSize = the size in layout
    // pixels) can be enlarged and judged. The brand sheet does that. Has no effect from 32 px.
    property real pixelRatio: Screen.devicePixelRatio
    readonly property real dpr: pixelRatio > 0 ? pixelRatio : 1
    readonly property real px: 1 / dpr                          // one screen pixel, in layout pixels
    // how much coarser (below 1) or finer the painting is than the screen: 1 unless pixelRatio was set
    readonly property real screenRatio: Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1
    readonly property real paintScale: dpr / screenRatio
    readonly property bool fitted: Math.abs(size - Math.round(size)) < 0.001       // a whole size

    readonly property real opt: Math.max(0, Math.min(1, (size - 14) / 18))          // optical size: 0 at 14 px and under, 1 at 32
    function mix(small, large) { return small + (large - small) * opt }
    function ramp(from, to) {               // 0 up to `from` px, 1 from `to` px, eased between
        var v = Math.max(0, Math.min(1, (size - from) / (to - from)))
        return v * v * (3 - 2 * v)
    }
    readonly property real late: ramp(26, 32)                   // the one-sided lights of the large drawing
    // how few pixels there are to draw with: 1 when the drop is 18 screen pixels tall or less, 0 from 26
    readonly property real coarse: { var v = Math.max(0, Math.min(1, (size * dpr - 18) / 8)); return 1 - v * v * (3 - 2 * v) }

    // The true outline at this size: the bowl radius, and where each side turns vertical (a
    // little higher on a small drop: fuller shoulders, a blunter point).
    readonly property real idealR: gR * u
    readonly property real shoulder: gShoulder * u * mix(0.9, 1)
    readonly property real tipK: Math.sqrt(idealR * idealR + shoulder * shoulder) / idealR     // as gTipK, for this point
    readonly property real ub: idealR / gR                      // one grid unit
    // The fit: height, half-width at the widest part, centre line.
    readonly property real fitHeight: fitted ? Math.round(size / px) * px : size
    readonly property real fitR: {
        if (!fitted) return idealR
        var w = 2 * idealR / px             // the true width, in screen pixels
        return (between ? Math.max(1, Math.round(w / 2)) : Math.round((w - 1) / 2) + 0.5) * px
    }
    readonly property real fitCentre: (between ? Math.round(size / 2 / px) : Math.floor(size / 2 / px + 0.001) + 0.5) * px
    // Between two columns the point would be two half-lit pixels. It is lifted half a pixel and
    // cut off level with the top of the item, which makes it two firm ones.
    readonly property real tipLift: fitted && between ? px / 2 : 0
    // How far a point of the true outline is moved sideways by the fit. x is how far the point
    // is from the centre line, r how far the widest part is. The widest part moves the whole
    // way to the pixel edge; the move dies away quickly towards the centre line, so the point
    // and the foot do not move at all. A third of what that takes from (or adds to) the weight
    // of the drop is given back at the shoulders. Any more and a narrow drop turns boxy.
    function fit(x, r) { var s = x / r, s2 = s * s; return (fitR - idealR) * (s2 * s2 - 0.3 * 4 * s2 * (1 - s2)) }

    // Outline of the small drop, pulled in by d all the way round, as a run of points: from the
    // point down the left side, round the bowl to the foot, and back up the right side. The
    // right half is the left half mirrored, point for point.
    function smallDrop(d) {
        var r = idealR - d, cx = centreX, cy = bowlCenterY
        var ty = d * tipK - tipLift, sy = d * tipK + shoulder * r / idealR
        var half = [], i, p, m, x
        for (i = 0; i <= 28; i++) {                 // the side: a cubic from the point to the widest part
            p = i / 28; m = 1 - p
            x = r * (3 * m * p * p + p * p * p)
            half.push([cx - x - fit(x, r),
                       ty * (m * m * m + 3 * m * m * p) + sy * 3 * m * p * p + cy * p * p * p])
        }
        for (i = 1; i < 32; i++) {                  // the bowl, down to the foot
            p = (Math.PI / 2) * i / 32
            x = r * Math.cos(p)
            half.push([cx - x - fit(x, r), cy + r * Math.sin(p)])
        }
        var pts = half.slice()
        pts.push([cx, cy + r])
        for (i = half.length - 1; i > 0; i--) pts.push([2 * cx - half[i][0], half[i][1]])
        return pts
    }
    function trace(ctx, pts) {
        ctx.moveTo(pts[0][0], pts[0][1])
        for (var i = 1; i < pts.length; i++) ctx.lineTo(pts[i][0], pts[i][1])
        ctx.closePath()
    }
    // A point on the left-hand side of the true outline, p 0..1 from the point to the widest part.
    function side(p) {
        var m = 1 - p
        return [centreX - idealR * (3 * m * p * p + p * p * p), shoulder * 3 * m * p * p + bowlCenterY * p * p * p]
    }
    function ink(c, a) {
        return "rgba(" + Math.round(c.r * 255) + "," + Math.round(c.g * 255) + "," + Math.round(c.b * 255) + "," + a + ")"
    }
    function snap(v) { return fitted ? Math.round(v * 2 / px) * px / 2 : v }           // to a pixel edge or centre

    // The bright edge. One layout pixel wide, thinning to 0.8 px at 32 (as in the large drawing);
    // on a very small drop no more than 4.5% of its height, so that on a sharp screen it is not
    // a heavy outline; and never less than one screen pixel. At 1x that is one pixel at every size.
    // It is a light blue at every size under 32 px. (The near-white of the large drop, one pixel
    // wide, would eat the point and the upper edge on a white page.)
    readonly property real rimWidth: Math.max(px, Math.min(1 - 0.2 * ramp(28, 32), 0.045 * size))
    readonly property color rimTint: "#9CD2FF"

    // Light gathered low on the far side: full strength from 22 px, gone at 15 px.
    readonly property real poolLevel: ramp(15, 22)

    // The highlight, inside the upper left of the bowl. Its centre is put on a pixel edge or a
    // pixel centre.
    readonly property real hlX: snap(idealR * mix(0.40, 0.4565))        // left of the centre line
    readonly property real hlY: snap(idealR * mix(0.326, 0.3261))       // above the middle of the bowl
    readonly property real hlAcross: 2.3 * ub * mix(1.06, 1)
    readonly property real hlAlong: 4.4 * ub
    readonly property real hlTurn: 10 + 10 * ramp(14, 22)
    readonly property real hlPeak: mix(0.60, 0.47)

    // A soft-edged ellipse of light: a round fade, flattened and turned. No edge of its own.
    function sheen(ctx, cx, cy, across, along, turn, tint, peak, pull, diffuse) {
        var f = diffuse ? [0.20, 0.82, 0.42, 0.52, 0.64, 0.24, 0.84, 0.07]
                        : [0.30, 0.94, 0.52, 0.70, 0.70, 0.36, 0.86, 0.10]
        ctx.save()
        ctx.translate(cx, cy)
        ctx.rotate(turn * Math.PI / 180)
        ctx.scale(1, along / across)
        var g = ctx.createRadialGradient(-across * pull, -across * pull * 0.6, 0, 0, 0, across)
        g.addColorStop(0, ink(tint, peak))
        for (var i = 0; i < 8; i += 2) g.addColorStop(f[i], ink(tint, peak * f[i + 1]))
        g.addColorStop(1, ink(tint, 0))
        ctx.fillStyle = g
        ctx.fillRect(-across, -across, across * 2, across * 2)
        ctx.restore()
    }

    function paintSmall(ctx) {
        var h = fitHeight, cx = centreX, cy = bowlCenterY, r = idealR, g
        var x0 = -2, y0 = -2, w = size + 4, hh = h + 4          // a box that covers the drop
        if (tipLift > 0) {                          // nothing above the top of the item
            ctx.beginPath(); ctx.rect(x0, 0, w, hh); ctx.clip()
        }
        ctx.beginPath()
        trace(ctx, smallDrop(0))
        if (mono) {
            ctx.fillStyle = ink(color, color.a)
            ctx.fill()
            return
        }
        // body: lighter and a touch towards cyan at the top, deep at the bottom
        g = ctx.createLinearGradient(0, 0, 0, h)
        g.addColorStop(0, ink(Tokens.brandTop, 1))
        g.addColorStop(0.30, "#379FFF")
        g.addColorStop(0.58, ink(Tokens.brand, 1))
        g.addColorStop(1, ink(Tokens.brandBottom, 1))
        ctx.fillStyle = g
        ctx.fill()

        // Everything after this is light in the glass: it falls only where the body already is,
        // so the outline stays exactly the outline of the body.
        ctx.globalCompositeOperation = "source-atop"

        // depth: the glass thickens towards the bottom of the bowl
        g = ctx.createRadialGradient(cx, 6.8 * u, 0, cx, 6.8 * u, 12.7 * u)
        g.addColorStop(0, "rgba(5,31,117,0)")
        g.addColorStop(0.58, "rgba(5,31,117,0)")
        g.addColorStop(1, "rgba(5,26,107,0.40)")
        ctx.fillStyle = g
        ctx.fillRect(x0, y0, w, hh)

        // the darker band where the glass turns under, just inside the lower edge
        var bx = cx + 0.55 * ub * late, by = cy - 2.4 * ub
        var br = r + Math.sqrt(Math.pow(0.55 * late, 2) + 5.76) * ub
        g = ctx.createRadialGradient(bx, by, 0, bx, by, br)
        g.addColorStop(0, "rgba(3,18,87,0)")
        g.addColorStop(0.83, "rgba(3,18,87,0)")
        g.addColorStop(0.92, "rgba(3,18,87,0.22)")
        g.addColorStop(1, "rgba(3,15,77,0.56)")
        ctx.fillStyle = g
        ctx.fillRect(x0, cy, w, h + 2 - cy)

        // light let in at the lit edge and feathered into the glass (towards 32 px only)
        if (late > 0) {
            var hr = 40 * u, p = side(0.78), a = side(0.77), b = side(0.79)
            var dx = b[0] - a[0], dy = b[1] - a[1], len = Math.sqrt(dx * dx + dy * dy)
            var hx = p[0] + dy / len * hr, hy = p[1] - dx / len * hr
            g = ctx.createRadialGradient(hx, hy, 0, hx, hy, hr)
            g.addColorStop(0, "rgba(255,255,255,0)")
            g.addColorStop((hr - 2.2 * u) / hr, "rgba(255,255,255,0)")
            g.addColorStop((hr - 0.9 * u) / hr, "rgba(255,255,255," + 0.09 * late + ")")
            g.addColorStop(1, "rgba(255,255,255," + 0.20 * late + ")")
            ctx.fillStyle = g
            ctx.fillRect(x0, y0, w, hh)
        }

        // light carried through the glass and gathered low on the far side
        if (poolLevel > 0)
            sheen(ctx, cx + 2.05 * ub, cy + 2.25 * ub, 3.0 * ub, 5.3 * ub, 47, Qt.rgba(0.50, 0.87, 1.0, 1), 0.64 * poolLevel, 0, true)
        // the highlight: soft, set inside the upper left of the bowl
        sheen(ctx, cx - hlX, cy - hlY, hlAcross, hlAlong, hlTurn, Qt.rgba(1, 1, 1, 1), hlPeak, 0.16, false)

        // The bright edge: everything outside the inner outline, which on the body is a rim.
        // Brightest at the point and fading away towards the foot, as on the large drop. Where
        // there are few pixels it is a third weaker on the slopes between the point and the
        // shoulders, where one pixel of light would show as a stair.
        ctx.beginPath()
        ctx.moveTo(x0, y0); ctx.lineTo(x0 + w, y0); ctx.lineTo(x0 + w, y0 + hh); ctx.lineTo(x0, y0 + hh); ctx.closePath()
        trace(ctx, smallDrop(rimWidth))
        var top = mix(0.90, 0.86), calm = 1 - 0.33 * coarse
        g = ctx.createLinearGradient(cx - 4 * ub * late, 0, cx + 1 * ub * late, h)
        g.addColorStop(0, ink(rimTint, top))
        g.addColorStop(Math.min(0.10, 0.9 * px / h), ink(rimTint, top))
        g.addColorStop(Math.min(0.20, 1.9 * px / h), ink(rimTint, mix(0.87, 0.82) * calm))
        g.addColorStop(0.30, ink(rimTint, mix(0.80, 0.74) * calm))
        g.addColorStop(0.45, ink(rimTint, mix(0.66, 0.59) * (1 - 0.2 * coarse)))
        g.addColorStop(0.57, ink(rimTint, mix(0.52, 0.46)))
        g.addColorStop(0.80, ink(rimTint, 0.16))
        g.addColorStop(1, ink(rimTint, 0.05))
        ctx.fillStyle = g
        ctx.fill()

        // a glint where the light leaves, low on the far side (towards 32 px only)
        if (late > 0) {
            var k = 16, gw = rimWidth * 1.5, e, th
            ctx.beginPath()
            for (var i = 0; i <= k; i++) {
                e = (78 - 72 * i / k) * Math.PI / 180
                if (i === 0) ctx.moveTo(cx + r * Math.cos(e), cy + r * Math.sin(e))
                else ctx.lineTo(cx + r * Math.cos(e), cy + r * Math.sin(e))
            }
            for (i = k - 1; i > 0; i--) {
                e = (78 - 72 * i / k) * Math.PI / 180
                th = gw * Math.pow(Math.sin(Math.PI * i / k), 0.85)
                ctx.lineTo(cx + (r - th) * Math.cos(e), cy + (r - th) * Math.sin(e))
            }
            ctx.closePath()
            ctx.fillStyle = ink(rimTint, 0.40 * late * late)
            ctx.fill()
        }
    }

    // Where the painting lies. A painting that sits between screen pixels is smeared when it is
    // put on the screen. So the paper is moved, by less than half a screen pixel, onto whole
    // screen pixels, and moved again whenever this item or anything it sits in moves.
    property real shiftX: 0                 // set by settle(), not from outside
    property real shiftY: 0
    property var route: []                  // this item and everything it sits in
    function settle() {
        if (rich) return
        var o = root.mapToItem(null, 0, 0), e = root.mapToItem(null, 1, 0), f = root.mapToItem(null, 0, 1)
        var straight = Math.abs(e.x - o.x - 1) < 0.001 && Math.abs(e.y - o.y) < 0.001
                    && Math.abs(f.x - o.x) < 0.001 && Math.abs(f.y - o.y - 1) < 0.001      // not scaled or turned
        shiftX = straight ? Math.round(o.x * dpr) / dpr - o.x : 0
        shiftY = straight ? Math.round(o.y * dpr) / dpr - o.y : 0
    }
    function settleSoon() { Qt.callLater(root.settle) }
    function unfollow() {
        for (var i = 0; i < route.length; i++) {
            try { route[i].xChanged.disconnect(root.settleSoon); route[i].yChanged.disconnect(root.settleSoon) } catch (err) {}
        }
        route = []
    }
    function follow() {
        unfollow()
        if (rich) return
        var r = []
        for (var p = root; p; p = p.parent) {
            p.xChanged.connect(root.settleSoon); p.yChanged.connect(root.settleSoon)
            r.push(p)
        }
        route = r
        settle()
    }
    Component.onCompleted: follow()
    Component.onDestruction: unfollow()
    onParentChanged: follow()
    onRichChanged: follow()
    onDprChanged: settle()

    Loader {
        active: !root.rich
        sourceComponent: Canvas {
            id: paper
            renderTarget: Canvas.Image          // painted with exact edges, then laid on the screen as a picture
            renderStrategy: Canvas.Immediate
            // The paper starts one screen pixel above and to the left of the item. Its side is a
            // whole number of layout pixels that is also a whole number of screen pixels (at
            // 1.25x, a multiple of 4): only then is the picture made exactly as big as the paper.
            // (When pixelRatio was set, the picture has one pixel for each pixel of that other
            // screen: the paper is made smaller or larger by paintScale so that the picture comes
            // out that size, painted to that scale, and then stretched back over the item.)
            readonly property int side: {
                var need = Math.ceil(Math.ceil(root.size + 3 * root.px) * root.paintScale - 0.001), n
                for (n = need; n < need + 40; n++)
                    if (Math.abs(n * root.screenRatio - Math.round(n * root.screenRatio)) < 0.001) return n
                return need
            }
            // everything the painting depends on: a change to any of it paints the drop again
            readonly property var inputs: [root.size, root.mono, root.color, root.dpr, root.screenRatio, root.between,
                                           Tokens.brand, Tokens.brandTop, Tokens.brandBottom]
            onInputsChanged: requestPaint()
            x: root.shiftX - root.px; y: root.shiftY - root.px
            width: side; height: side
            smooth: root.paintScale === 1       // another screen's pixels are shown as they are, not smoothed
            transform: Scale { xScale: 1 / root.paintScale; yScale: 1 / root.paintScale }
            onPaint: {
                var ctx = getContext("2d")
                ctx.reset()
                ctx.clearRect(0, 0, width, height)
                if (root.paintScale !== 1) ctx.scale(root.paintScale, root.paintScale)
                ctx.translate(root.px, root.px)
                root.paintSmall(ctx)
            }
        }
    }
}
