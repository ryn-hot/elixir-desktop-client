import QtQuick
import QtQuick.Effects

// Says where a folder is the way a file manager does: a blue folder, its name, and what it sits
// in ("downloads  in media"), never a raw path. The full path is one hover away in a small tip,
// and a screen reader reads it whole. An empty path shows nothing.
//
//     FolderLabel { path: "/srv/media/downloads"; maxWidth: 240 }
//
// `maxWidth` keeps a long name from pushing the controls beside it away: the name is cut short
// with "…", and the tip still has it whole. In a small label the name comes first, and what it
// sits in is left out.
Item {
    id: root
    property string path: ""
    property real maxWidth: 320
    property bool hovered: hover.hovered
    property bool showPath: hovered
    // A server on Windows writes its folders with backslashes.
    readonly property var parts: path.split(/[\\/]+/).filter(function(part) { return part !== "" })
    readonly property string name: parts.length > 0 ? parts[parts.length - 1] : path
    readonly property string container: parts.length > 1 ? parts[parts.length - 2] : ""
    readonly property bool showContainer: container !== "" && width >= 180
    readonly property real naturalWidth: Math.ceil(nameMetrics.advanceWidth(name)) + (container !== "" ? Math.ceil(inMetrics.advanceWidth("in " + container)) + 8 : 0) + 17 + 8 + 20
    visible: path !== ""
    implicitHeight: visible ? 32 : 0
    implicitWidth: visible ? Math.round(Math.min(maxWidth, naturalWidth)) : 0
    width: implicitWidth; height: implicitHeight
    Accessible.role: Accessible.StaticText
    Accessible.name: "Folder " + path

    FontMetrics { id: nameMetrics; font.family: Tokens.fontFamily; font.pixelSize: Tokens.fsControl; font.weight: Font.Medium }
    FontMetrics { id: inMetrics; font.family: Tokens.fontFamily; font.pixelSize: Tokens.fsControl }

    Rectangle {
        anchors.fill: parent; radius: Tokens.rControl
        color: root.hovered ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(1, 1, 1, 0.05)
        border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.08)
        Behavior on color { ColorAnimation { duration: Tokens.dHover; easing.type: Tokens.ease } }
    }
    Icon {
        id: folderIcon
        x: 10; anchors.verticalCenter: parent.verticalCenter
        name: "folder"; filled: true; size: 17; color: "#4AA8FF"
    }
    // The folder sits in what is left after "in …"; that part is cut first only when it alone is too wide.
    Txt {
        id: nameText
        objectName: "folderName"
        x: folderIcon.x + folderIcon.width + 8; anchors.verticalCenter: parent.verticalCenter
        width: Math.max(0, Math.min(Math.ceil(nameMetrics.advanceWidth(root.name)) + 1, root.width - x - 10 - (root.showContainer ? Math.min(Math.ceil(inMetrics.advanceWidth(inText.text)) + 1, root.width * 0.4) + 8 : 0)))
        text: root.name; font.pixelSize: Tokens.fsControl; font.weight: Font.Medium
    }
    Txt {
        id: inText
        objectName: "folderContainer"
        visible: root.showContainer
        x: nameText.x + nameText.width + 8; anchors.verticalCenter: parent.verticalCenter
        width: Math.max(0, root.width - x - 10)
        text: "in " + root.container; font.pixelSize: Tokens.fsControl; color: Tokens.text3
    }
    // the small tip with the full path
    Item {
        id: tip
        objectName: "folderTip"
        z: 10
        width: Math.round(tipText.implicitWidth + 20); height: 26
        x: Math.round((root.width - width) / 2)
        y: -height - 6
        opacity: root.showPath && root.visible ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Tokens.dHover; easing.type: Tokens.ease } }
        Rectangle {   // shadow
            anchors.fill: parent; radius: 7; color: "black"
            visible: GraphicsInfo.api !== GraphicsInfo.Software      // the shadow needs the graphics card
            layer.enabled: visible
            layer.effect: MultiEffect { shadowEnabled: true; shadowColor: "black"; shadowOpacity: 0.5; shadowBlur: 0.8; blurMax: 24; shadowVerticalOffset: 6 }
            opacity: 0.9
        }
        Rectangle {
            anchors.fill: parent; radius: 7; color: "#2A2C34"
            border.width: 1; border.color: Tokens.hairlineStrong
        }
        Txt {
            id: tipText
            objectName: "folderPath"
            x: 10; anchors.verticalCenter: parent.verticalCenter
            text: root.path; font.pixelSize: Tokens.fsSmall; color: Tokens.text2; elide: Text.ElideNone
        }
    }
    HoverHandler { id: hover; enabled: root.visible }
}
