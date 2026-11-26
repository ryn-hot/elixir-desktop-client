import QtQuick

// The rounded shape that pictures of one size are cut to. A row or grid makes one and hands it
// to every Art in it, so a hundred posters share one mask.
Item {
    id: root
    property real radius: Tokens.rCard
    visible: false
    layer.enabled: GraphicsInfo.api !== GraphicsInfo.Software
    layer.smooth: true
    Rectangle { anchors.fill: parent; radius: root.radius; color: "black" }
}
