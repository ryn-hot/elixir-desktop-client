import QtQuick
import QtQuick.Effects
import ".."

// The player's glass, under the bar, the menus, the cards and the panels. Tint only: nothing
// promises a live blur over a moving picture. A dark tint strong enough that words stay readable
// over a white frame, a faint sheen at the top, a hairline edge, and a soft shadow that lifts it
// off the picture. The shadow is drawn only where a graphics card draws it.
//
// In:  radius, strong (the stronger tint, for panels of sentences and the scrubber's time label).
Item {
    id: root
    objectName: "playerGlass"
    property real radius: Tokens.rPanel
    property bool strong: false
    // The window chrome's own tint, made stronger: no new colour.
    readonly property real strength: strong ? 0.86 : 0.76
    readonly property color tint: Qt.rgba(Tokens.glassChrome.r, Tokens.glassChrome.g, Tokens.glassChrome.b, strength)

    Rectangle {
        anchors.fill: parent; radius: root.radius; color: "black"; opacity: 0.55
        visible: GraphicsInfo.api !== GraphicsInfo.Software
        layer.enabled: visible
        layer.effect: MultiEffect { shadowEnabled: true; shadowColor: "black"; shadowOpacity: 0.6; shadowBlur: 1.0; blurMax: 36; shadowVerticalOffset: 8 }
    }
    Rectangle { anchors.fill: parent; radius: root.radius; color: root.tint }
    Rectangle {
        anchors.fill: parent; radius: root.radius
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.05) }
            GradientStop { position: 0.45; color: Qt.rgba(1, 1, 1, 0.0) }
        }
    }
    Rectangle { anchors.fill: parent; radius: root.radius; color: "transparent"; border.width: 1; border.color: Tokens.hairlineStrong }
}
