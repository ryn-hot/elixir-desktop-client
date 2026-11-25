import QtQuick
import QtQuick.Effects

// Small glass confirmation that rises from the bottom, then leaves on its own.
Item {
    id: root
    property Item source: null
    property string text: ""
    property string detail: ""
    property string icon: "check"
    property color tone: Tokens.green
    property color ink: "#04260E"           // the mark's colour on the tone: dark on green and orange, white on blue and red
    property string action: ""
    property real maxWidth: 560             // the widest the toast may be; longer words are cut with "…"
    signal acted()
    implicitHeight: 48
    implicitWidth: Math.round(row.implicitWidth + (action !== "" ? 26 : 34))
    // What the words may take once the mark, the gaps and the action have their room.
    readonly property real wordsRoom: Math.max(0, maxWidth - 34 - 32
                                               - (detail !== "" ? 10 : 0)
                                               - (action !== "" ? actionArea.width + 21 : 0))
    Rectangle {
        anchors.fill: parent; radius: 14; color: "black"; opacity: 0.9
        layer.enabled: GraphicsInfo.api !== GraphicsInfo.Software   // the shadow needs the graphics card
        layer.effect: MultiEffect { shadowEnabled: true; shadowColor: "black"; shadowOpacity: 0.55; shadowBlur: 1.0; blurMax: 44; shadowVerticalOffset: 12 }
    }
    Glass { anchors.fill: parent; source: root.source; radius: 14; tint: Tokens.glassPanel; downscale: 3 }
    // A click on the toast is for the toast, not for the page under it.
    MouseArea {
        anchors.fill: parent; acceptedButtons: Qt.AllButtons
        hoverEnabled: true; cursorShape: Qt.ArrowCursor
        onWheel: function(wheel) { wheel.accepted = true }
    }
    Row {
        id: row
        x: 14; anchors.verticalCenter: parent.verticalCenter; spacing: 10
        Rectangle {
            width: 22; height: 22; radius: 11; color: root.tone; anchors.verticalCenter: parent.verticalCenter
            Icon { anchors.centerIn: parent; name: root.icon; size: 13; strokeWidth: 2.8; color: root.ink }
        }
        Txt {
            id: words
            objectName: "toastText"
            text: root.text; font.pixelSize: Tokens.fsControl; font.weight: Font.DemiBold
            width: Math.min(Math.ceil(implicitWidth), Math.floor(root.detail !== "" ? root.wordsRoom * 0.6 : root.wordsRoom))
            anchors.verticalCenter: parent.verticalCenter
        }
        Txt {
            objectName: "toastDetail"
            visible: root.detail !== ""; text: root.detail; font.pixelSize: Tokens.fsControl; color: Tokens.text2
            width: Math.min(Math.ceil(implicitWidth), Math.max(0, Math.floor(root.wordsRoom - words.width)))
            anchors.verticalCenter: parent.verticalCenter
        }
        Rectangle { visible: root.action !== ""; width: 1; height: 18; color: Tokens.hairlineStrong; anchors.verticalCenter: parent.verticalCenter }
        Item {   // the action, with room around the word so it is easy to hit
            id: actionArea
            objectName: "toastAction"
            visible: root.action !== ""
            width: visible ? Math.ceil(actionLabel.implicitWidth) + 16 : 0; height: root.implicitHeight
            anchors.verticalCenter: parent.verticalCenter
            Txt {
                id: actionLabel
                anchors.centerIn: parent
                text: root.action; font.pixelSize: Tokens.fsControl; font.weight: Font.DemiBold; elide: Text.ElideNone
                color: actionTap.pressed ? Tokens.text : Tokens.accentText
            }
            HoverHandler { cursorShape: Qt.PointingHandCursor }
            TapHandler { id: actionTap; gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: root.acted() }
        }
    }
}
