import QtQuick
import QtQuick.Effects

// Frosted glass. Captures the part of `source` that sits behind this item, blurs and
// saturates it, then lays a dark tint and a hairline edge on top.
// `source` must not contain this item (chrome and content are siblings).
Item {
    id: root
    property Item source: null
    property real radius: 0
    property color tint: Tokens.glassChrome
    property real saturation: 0.55
    property real brightness: 0.0
    property real downscale: 2            // capture at 1/n size: wider blur for less work
    property bool edge: true              // hairline border + top highlight
    property color edgeColor: Tokens.hairlineStrong
    // Blurring needs the graphics card. Without one (the software renderer, as in the tests) the
    // pane is the tint alone over what is behind it, which still reads.
    readonly property bool canBlur: GraphicsInfo.api !== GraphicsInfo.Software
    // Region of `source` behind the glass. Follows this item by default.
    property rect region: {
        var deps = [x, y, width, height, parent ? parent.x : 0, parent ? parent.y : 0]
        if (!source) return Qt.rect(0, 0, 1, 1)
        var p = mapToItem(source, 0, 0)
        return Qt.rect(p.x, p.y, width, height)
    }

    // Opaque fallback when there is nothing to blur.
    Rectangle { anchors.fill: parent; radius: root.radius; color: Tokens.raised; visible: !root.source }

    Loader {
        anchors.fill: parent
        active: !!root.source && root.canBlur && root.width > 0 && root.height > 0
        sourceComponent: Item {
            ShaderEffectSource {
                id: capture
                anchors.fill: parent
                visible: false
                live: true
                smooth: true
                sourceItem: root.source
                sourceRect: root.region
                textureSize: Qt.size(Math.max(1, Math.ceil(root.width / root.downscale)), Math.max(1, Math.ceil(root.height / root.downscale)))
            }
            Rectangle { id: mask; anchors.fill: parent; radius: root.radius; visible: false; layer.enabled: root.radius > 0; layer.smooth: true }
            MultiEffect {
                anchors.fill: parent
                source: capture
                autoPaddingEnabled: false
                blurEnabled: true
                blur: 1.0
                blurMax: 64
                saturation: root.saturation
                brightness: root.brightness
                maskEnabled: root.radius > 0
                maskSource: mask
                maskThresholdMin: 0.382; maskSpreadAtMin: 0.618      // maps mask alpha 0..1 straight through, keeping the soft corner
            }
        }
    }
    Rectangle { anchors.fill: parent; radius: root.radius; color: root.tint; visible: !!root.source }
    // top highlight: light catching the upper edge of the pane
    Rectangle {
        visible: root.edge && root.radius > 0
        anchors.fill: parent; radius: root.radius; color: "transparent"
        border.width: 1; border.color: root.edgeColor
    }
}
