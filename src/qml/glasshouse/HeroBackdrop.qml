import QtQuick

// Full-width artwork behind a featured title. The picture stays sharp; only the glass that
// sits over it is frosted. It melts into the page at the bottom, and a scrim on the reading
// side keeps text legible on any picture. With no picture it draws nothing at all.
Item {
    id: root
    property url source
    property real fadeStart: 0.62          // where the bottom fade begins (0..1 of the height)
    property real fadeEnd: 1.0             // where the picture has gone completely; below this is plain page
    property real scrim: 0.66              // darkness of the reading-side scrim
    property real scrimEnd: 0.74           // where the scrim has gone (0..1 of the width)
    property real scrimFrom: 0             // where the reading side begins, in points from the left
    readonly property bool ready: picture.status === Image.Ready
    readonly property color into: Tokens.base
    readonly property color ink: Qt.rgba(0.025, 0.03, 0.045, 1)

    Image {
        id: picture
        anchors.fill: parent
        source: root.source
        asynchronous: true
        fillMode: Image.PreserveAspectCrop
        verticalAlignment: Image.AlignTop
        sourceSize.width: 2560                 // one fixed size: a window resize never fetches it again
        opacity: root.ready ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Tokens.dPage; easing.type: Tokens.ease } }
    }
    Item {
        anchors.fill: parent
        opacity: picture.opacity
        Rectangle {   // reading-side scrim, left to right
            x: root.scrimFrom; width: parent.width - x; height: parent.height
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: Qt.rgba(root.ink.r, root.ink.g, root.ink.b, root.scrim * 0.80) }
                GradientStop { position: 0.19; color: Qt.rgba(root.ink.r, root.ink.g, root.ink.b, root.scrim) }
                GradientStop { position: 0.40; color: Qt.rgba(root.ink.r, root.ink.g, root.ink.b, root.scrim * 0.78) }
                GradientStop { position: 0.58; color: Qt.rgba(root.ink.r, root.ink.g, root.ink.b, root.scrim * 0.30) }
                GradientStop { position: root.scrimEnd; color: Qt.rgba(root.ink.r, root.ink.g, root.ink.b, 0.0) }
                GradientStop { position: 1.0; color: Qt.rgba(root.ink.r, root.ink.g, root.ink.b, 0.0) }
            }
        }
        Rectangle {   // the strip left of the reading side, under the sidebar's glass
            width: root.scrimFrom; height: parent.height
            color: Qt.rgba(root.ink.r, root.ink.g, root.ink.b, root.scrim * 0.80)
        }
        Rectangle {   // eased fade into the page colour, finished by fadeEnd so the picture has a clear bottom
            id: fade
            readonly property real span: Math.max(0.01, Math.min(1, root.fadeEnd) - root.fadeStart)
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.rgba(root.into.r, root.into.g, root.into.b, 0.0) }
                GradientStop { position: root.fadeStart; color: Qt.rgba(root.into.r, root.into.g, root.into.b, 0.0) }
                GradientStop { position: root.fadeStart + fade.span * 0.35; color: Qt.rgba(root.into.r, root.into.g, root.into.b, 0.30) }
                GradientStop { position: root.fadeStart + fade.span * 0.70; color: Qt.rgba(root.into.r, root.into.g, root.into.b, 0.78) }
                GradientStop { position: root.fadeStart + fade.span * 0.90; color: Qt.rgba(root.into.r, root.into.g, root.into.b, 0.97) }
                GradientStop { position: root.fadeStart + fade.span * 0.999; color: root.into }
                GradientStop { position: 1.0; color: root.into }
            }
        }
    }
}
