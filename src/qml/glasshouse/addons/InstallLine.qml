import QtQuick
import QtQuick.Controls
import ".."

// The one line of an install that is not finished, or that ended while its sheet was closed:
// "Installing Subtitle Finder · See steps". A mark says how it goes (turning while the server
// works, an orange dot while a step waits for the person, red when a step did not work, a green
// tick once installed), the words are the store's, and "See steps" opens the install sheet again
// through the frame. Shown only while the store says there is a line.
//
//     InstallLine { store: frame.installs; frame: frame }
//
// Without `frame`, the line finds the frame among the items that hold it (the one with seeInstall).
//
// `maxWidth` is the room the line has (its holder's width): a long name is cut so that "See steps"
// stays inside it, and the whole words show on hover (a screen reader hears them whole).
Row {
    id: root
    objectName: "installLine"
    property var store: null                 // the frame's install store
    property var frame: null                 // the frame, for seeInstall(); found by itself when not given
    property real maxWidth: -1               // the room the line has; below 0, no limit
    readonly property string tone: store !== null ? store.lineTone : ""
    readonly property string words: store !== null ? store.lineWords : ""

    visible: store !== null && store.lineShown === true && words !== ""
    spacing: 8
    height: visible ? 26 : 0
    Accessible.role: Accessible.StaticText
    Accessible.name: words

    // The frame that opens the sheet: the one handed in, else the nearest holder that can.
    function frameOf() {
        if (frame !== null && frame !== undefined && typeof frame.seeInstall === "function") {
            return frame
        }
        for (var up = root.parent; up !== null && up !== undefined; up = up.parent) {
            if (typeof up.seeInstall === "function") {
                return up
            }
        }
        return null
    }
    function seeSteps() {
        var opener = frameOf()
        return opener !== null ? opener.seeInstall() === true : false
    }

    Item {
        width: 14; height: 14
        anchors.verticalCenter: parent.verticalCenter
        visible: root.tone === "busy" || root.tone === "needs" || root.tone === "bad" || root.tone === "good"
        Spinner {
            objectName: "installLineSpinner"
            visible: root.tone === "busy"
            anchors.centerIn: parent; size: 14; color: Tokens.accentText
            running: visible
        }
        Rectangle {
            visible: root.tone === "needs"
            anchors.centerIn: parent; width: 8; height: 8; radius: 4; color: Tokens.orange
        }
        Icon {
            visible: root.tone === "bad"
            anchors.centerIn: parent; name: "warning"; size: 14; strokeWidth: 2.0; color: Tokens.redText
        }
        Icon {
            visible: root.tone === "good"
            anchors.centerIn: parent; name: "check"; size: 13; strokeWidth: 2.4; color: Tokens.green
        }
    }
    Txt {
        id: lineWords
        objectName: "installLineWords"
        anchors.verticalCenter: parent.verticalCenter
        // The room left after the mark, "See steps" and the gaps between them.
        width: root.maxWidth < 0 ? implicitWidth
                                 : Math.max(0, Math.min(implicitWidth, root.maxWidth - 14 - lineOpen.width - 2 * root.spacing))
        text: root.words
        elide: Text.ElideRight
        font.pixelSize: Tokens.fsControl; color: Tokens.text2
        HoverHandler { id: lineHover }
        ToolTip.visible: lineHover.hovered && lineWords.truncated
        ToolTip.text: lineWords.text
        ToolTip.delay: 700
    }
    Btn {
        id: lineOpen
        objectName: "installLineOpen"
        anchors.verticalCenter: parent.verticalCenter
        variant: "quiet"; size: "small"
        text: root.store !== null ? root.store.words.seeStepsWords : ""
        onClicked: root.seeSteps()
    }
}
