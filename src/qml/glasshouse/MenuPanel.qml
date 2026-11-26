import QtQuick
import QtQuick.Effects

// The glass menu a Select opens: a short list with a tick on the row that is true now.
// Up and Down move the highlight, Return or Enter picks it.
Item {
    id: root
    property Item source: null           // what to blur behind the menu
    property var options: []             // the labels
    property int index: -1               // ticked row
    property int hoveredIndex: -1        // highlighted row, by pointer or keys
    signal picked(int i)
    readonly property real widest: {
        var w = 0
        for (var i = 0; i < options.length; ++i) {
            w = Math.max(w, metrics.advanceWidth(String(options[i])))
        }
        return w
    }
    implicitWidth: Math.max(190, Math.ceil(widest) + 27 + 22)
    implicitHeight: col.implicitHeight + 10
    Keys.onUpPressed: hoveredIndex = hoveredIndex <= 0 ? options.length - 1 : hoveredIndex - 1
    Keys.onDownPressed: hoveredIndex = hoveredIndex >= options.length - 1 ? 0 : hoveredIndex + 1
    Keys.onReturnPressed: if (hoveredIndex >= 0) picked(hoveredIndex)
    Keys.onEnterPressed: if (hoveredIndex >= 0) picked(hoveredIndex)
    Keys.onSpacePressed: if (hoveredIndex >= 0) picked(hoveredIndex)

    FontMetrics { id: metrics; font.family: Tokens.fontFamily; font.pixelSize: Tokens.fsControl }
    // A press on the menu's edge or between its rows stops here.
    PressShield { anchors.fill: parent }
    Rectangle {   // shadow
        anchors.fill: parent; radius: Tokens.rCard; color: "black"
        visible: GraphicsInfo.api !== GraphicsInfo.Software      // the shadow needs the graphics card
        layer.enabled: visible
        layer.effect: MultiEffect { shadowEnabled: true; shadowColor: "black"; shadowOpacity: 0.55; shadowBlur: 1.0; blurMax: 40; shadowVerticalOffset: 10 }
        opacity: 0.9
    }
    Glass { anchors.fill: parent; source: root.source; radius: Tokens.rCard; tint: Tokens.glassPanel; downscale: 3; visible: root.source !== null }
    Rectangle { anchors.fill: parent; radius: Tokens.rCard; color: Qt.rgba(0.16, 0.165, 0.19, 0.98); visible: root.source === null; border.width: 1; border.color: Tokens.hairlineStrong }
    Column {
        id: col
        x: 5; y: 5; width: parent.width - 10
        Repeater {
            model: root.options
            Item {
                id: line
                required property int index
                required property var modelData
                readonly property bool hot: index === root.hoveredIndex
                objectName: "menuOption"
                width: col.width; height: 28
                Accessible.role: Accessible.MenuItem
                Accessible.name: String(modelData)
                Rectangle { anchors.fill: parent; radius: 6; color: lineTap.pressed ? Tokens.accentPressed : Tokens.accent; visible: line.hot }
                Icon { x: 7; anchors.verticalCenter: parent.verticalCenter; visible: line.index === root.index; name: "check"; size: 13; strokeWidth: 2.4; color: "white" }
                Txt {
                    x: 27; width: parent.width - 27 - 8; anchors.verticalCenter: parent.verticalCenter
                    text: String(line.modelData); font.pixelSize: Tokens.fsControl; color: line.hot ? "white" : Tokens.text
                }
                HoverHandler { onHoveredChanged: if (hovered) root.hoveredIndex = line.index; cursorShape: Qt.PointingHandCursor }
                // It keeps the press it took: the menu's own window would otherwise take it away again.
                TapHandler { id: lineTap; gesturePolicy: TapHandler.ReleaseWithinBounds; grabPermissions: PointerHandler.TakeOverForbidden; onTapped: root.picked(line.index) }
            }
        }
    }
}
