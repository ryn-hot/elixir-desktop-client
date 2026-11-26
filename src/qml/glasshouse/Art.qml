import QtQuick
import QtQuick.Effects

// A real picture in a rounded frame: a poster, a still, a backdrop. Until the picture has
// arrived, and when there is none, a quiet plate with the title's first letter stands in, so a
// row never shows a hole or changes size. The picture is decoded at the size it is shown.
Item {
    id: root
    property url source
    property string title: ""               // for the stand-in letter
    property real radius: Tokens.rCard
    property int fillMode: Image.PreserveAspectCrop
    property int verticalAlignment: Image.AlignVCenter
    // The width the picture is decoded at, in pixels. One fixed size for each kind of card, so a
    // window resize never decodes or fetches a picture again. 0 keeps the picture's own size.
    property int decodeWidth: 0
    // One rounded mask shared by every picture of the same size in a row or grid. Without one,
    // or without a graphics card, the picture is drawn with square corners under the frame.
    property Item mask: null
    readonly property bool ready: picture.status === Image.Ready
    readonly property bool rounded: mask !== null && radius > 0 && GraphicsInfo.api !== GraphicsInfo.Software

    Rectangle {
        anchors.fill: parent; radius: root.radius
        color: Tokens.raised
        visible: !root.ready
        Txt {
            anchors.centerIn: parent
            visible: picture.status !== Image.Loading
            text: root.title.trim().length > 0 ? String.fromCodePoint(root.title.trim().codePointAt(0)).toUpperCase() : ""
            font.pixelSize: Math.max(18, Math.round(Math.min(root.width, root.height) * 0.28))
            font.weight: Font.DemiBold; color: Tokens.text3
        }
    }
    Image {
        id: picture
        anchors.fill: parent
        source: root.source
        asynchronous: true
        fillMode: root.fillMode
        verticalAlignment: root.verticalAlignment
        sourceSize.width: root.decodeWidth
        visible: root.ready && !root.rounded
    }
    Loader {
        anchors.fill: parent
        active: root.rounded && root.ready
        sourceComponent: MultiEffect {
            source: picture
            maskEnabled: true
            maskSource: root.mask
            maskThresholdMin: 0.382; maskSpreadAtMin: 0.618   // the mask's own soft edge, as Glass has it: smooth corners
        }
    }
}
