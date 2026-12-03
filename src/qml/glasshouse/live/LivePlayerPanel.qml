import QtQuick
import QtQuick.Controls
import ".."
import "../player" as Player

// The Live player's panel for a playback that cannot go on, in the middle of the window, on the
// stronger player glass so it reads over the last picture and over black alike. One heading, the
// sentence a person can read, then the choices; for a failure and an add-on that needs its
// account, "Technical details" folded under a hairline, for whoever looks after the server.
// Unfolded, the rows open in place and scroll inside the panel: it never grows past its room.
//
//   tone          "red" (a failure: the warning sign), "orange" (the person can connect the
//                 add-on's account: the person sign) or "" (calm, no sign)
//   heading       the first line
//   sentence      the line under it ("" for none)
//   buttons       [{ id, text, primary, enabled }], in order, the first the one obvious thing
//                 to do. Ids: retry ("Try again"), openProgramme, account ("Connect <name>…"),
//                 back. Back alone is the primary button with the chevron.
//   showDetails   whether "Technical details" is offered under the choices
//   detailsOpen   whether it is unfolded: the page holds it (Escape folds it, a failure that
//                 came while the technical panel was open unfolds it)
//   rows          the technical rows, [{ label, value, code }], read by index and length
//   copied        the page sets it for two seconds after a copy: "Copy" says "Copied"
//   room          the most height the panel may take (by default its parent's)
// Signals: buttonPressed(id), detailsToggleRequested(), copyRequested().
//
// The keyboard starts on the first button, so Return does the obvious thing; its ring shows only
// once a key was used on the panel.
Item {
    id: root
    objectName: "livePlayerPanel"
    property string tone: ""
    property string heading: ""
    property string sentence: ""
    property var buttons: []
    property bool showDetails: false
    property bool detailsOpen: false
    property var rows: []
    property bool copied: false
    property real room: parent ? parent.height : 720
    property bool showFocus: false
    signal buttonPressed(string id)
    signal detailsToggleRequested()
    signal copyRequested()

    readonly property bool unfolded: showDetails && detailsOpen
    readonly property color toneColor: tone === "orange" ? Tokens.orange : Tokens.red
    // Everything but the unfolded rows, which get what the room leaves (never less than a few
    // lines) and scroll inside it.
    readonly property real rest: 24 + body.implicitHeight + (unfolded ? 8 + 12 + 32 : 0) + 24
    readonly property real rowsRoom: Math.max(80, room - rest)
    readonly property real rowsHeight: unfolded ? Math.min(rowColumn.implicitHeight, rowsRoom) : 0

    width: Math.min(showDetails ? 520 : 400, parent ? parent.width - 64 : 520)
    height: rest + rowsHeight
    Accessible.role: Accessible.AlertMessage
    Accessible.name: sentence !== "" ? heading + " " + sentence : heading

    // The button of an id, as the page hands it, or null when it is not offered.
    function entry(id) {
        var list = buttons
        var count = list && typeof list.length === "number" ? list.length : 0
        for (var i = 0; i < count; ++i) {
            if (list[i] && String(list[i].id) === id) {
                return list[i]
            }
        }
        return null
    }
    readonly property int buttonCount: buttons && typeof buttons.length === "number" ? buttons.length : 0
    readonly property var buttonItems: [retryButton, programmeButton, accountButton, backButton]

    function focusFirst() {
        if (!visible) {
            return
        }
        for (var i = 0; i < buttonItems.length; ++i) {
            if (buttonItems[i].visible) {
                buttonItems[i].forceActiveFocus()
                return
            }
        }
    }
    Component.onCompleted: Qt.callLater(root.focusFirst)
    onVisibleChanged: if (visible) Qt.callLater(root.focusFirst)
    onButtonsChanged: {
        // A button that went away with the keyboard gives it to the first one there is.
        for (var i = 0; i < buttonItems.length; ++i) {
            if (buttonItems[i].activeFocus && !buttonItems[i].visible) {
                Qt.callLater(root.focusFirst)
                return
            }
        }
    }
    // A key on a button shows where the keyboard is from then on. Return, Enter and Space are
    // the button's own and press it at once.
    function keyUsed(event) {
        showFocus = true
        event.accepted = false
    }

    // A press on the panel stops here, so it does not also reach the picture under it.
    PressShield { anchors.fill: parent }
    Player.PlayerGlass { anchors.fill: parent; radius: Tokens.rPanel; strong: true }

    component Choice: Btn {
        id: choice
        property string choiceId: ""
        readonly property var given: root.entry(choiceId)
        visible: given !== null
        text: given !== null ? String(given.text) : ""
        enabled: given === null || given.enabled !== false
        variant: given !== null && given.primary === true ? "primary" : "secondary"
        icon: choiceId === "back" && root.buttonCount === 1 ? "chevron-left" : ""
        focused: activeFocus && root.showFocus
        Keys.onPressed: function(event) { root.keyUsed(event) }
        onClicked: root.buttonPressed(choiceId)
    }

    Column {
        id: body
        x: 24; y: 24; width: root.width - 48
        spacing: 0
        Row {
            spacing: 12
            Rectangle {
                objectName: "livePlayerPanelSign"
                readonly property string tone: root.tone
                visible: root.tone !== ""
                width: 32; height: 32; radius: 9
                anchors.verticalCenter: parent.verticalCenter
                color: Qt.rgba(root.toneColor.r, root.toneColor.g, root.toneColor.b, 0.20)
                Icon {
                    anchors.centerIn: parent
                    name: root.tone === "orange" ? "user" : "warning"; size: 17; color: root.toneColor
                }
            }
            Txt {
                objectName: "livePlayerPanelHeading"
                anchors.verticalCenter: parent.verticalCenter
                width: body.width - (root.tone !== "" ? 44 : 0)
                text: root.heading; font.pixelSize: Tokens.fsTitle3; font.weight: Font.Bold
                wrapMode: Text.WordWrap; elide: Text.ElideNone
            }
        }
        Item { visible: root.sentence !== ""; width: 1; height: 10 }
        Txt {
            objectName: "livePlayerFailureMessage"
            visible: root.sentence !== ""
            width: body.width
            text: root.sentence; font.pixelSize: Tokens.fsBody; color: Tokens.text2
            wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.2
        }
        Item { width: 1; height: 22 }
        Flow {
            width: body.width
            spacing: 8
            Choice { id: retryButton; objectName: "livePlayerRetry"; choiceId: "retry" }
            Choice { id: programmeButton; objectName: "livePlayerReloadEvent"; choiceId: "openProgramme" }
            Choice { id: accountButton; objectName: "livePlayerAccount"; choiceId: "account" }
            Choice { id: backButton; objectName: "livePlayerPanelBack"; choiceId: "back" }
        }
        Item { visible: root.showDetails; width: 1; height: 20 }
        Rectangle { visible: root.showDetails; width: body.width; height: 1; color: Tokens.hairline }
        Item { visible: root.showDetails; width: 1; height: 6 }
        // The folded disclosure: a 32 px row, the whole of it presses.
        Item {
            id: fold
            objectName: "livePlayerPanelDetails"
            visible: root.showDetails
            width: body.width; height: 32
            activeFocusOnTab: visible
            Accessible.role: Accessible.Button
            Accessible.name: "Technical details"
            Accessible.description: root.detailsOpen ? "Shown" : "Folded"
            Accessible.onPressAction: root.detailsToggleRequested()
            Keys.onReturnPressed: root.detailsToggleRequested()
            Keys.onEnterPressed: root.detailsToggleRequested()
            Keys.onSpacePressed: root.detailsToggleRequested()
            Rectangle {
                x: -8; width: parent.width + 16; height: parent.height; radius: Tokens.rControl
                color: foldTap.pressed ? Tokens.fillPressed : foldHover.hovered ? Tokens.fillSubtle : "transparent"
            }
            Rectangle {
                visible: fold.activeFocus
                x: -8; width: parent.width + 16; height: parent.height; radius: Tokens.rControl
                color: "transparent"; border.width: 2
                border.color: Qt.rgba(Tokens.accent.r, Tokens.accent.g, Tokens.accent.b, 0.6)
            }
            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8
                Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    name: root.detailsOpen ? "chevron-down" : "chevron-right"; size: 14; color: Tokens.text2; strokeWidth: 2.2
                }
                Txt {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Technical details"; font.pixelSize: Tokens.fsControl; font.weight: Font.DemiBold
                    color: Tokens.text2; elide: Text.ElideNone
                }
            }
            HoverHandler { id: foldHover; cursorShape: Qt.PointingHandCursor }
            TapHandler { id: foldTap; gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: root.detailsToggleRequested() }
        }
    }

    // The unfolded rows, built only while unfolded, scrolling inside the panel when long.
    Player.TechPanel.KeyScroller {
        id: scroller
        objectName: "livePlayerPanelRows"
        visible: root.unfolded
        x: 24; y: 24 + body.implicitHeight + 8
        width: root.width - 48; height: root.rowsHeight
        contentWidth: width; contentHeight: rowColumn.implicitHeight
        Accessible.name: "Technical details"
        Column {
            id: rowColumn
            width: scroller.width - 14
            Repeater {
                model: root.unfolded ? root.rows : []
                Player.TechPanel.TechRow { width: rowColumn.width; all: root.rows }
            }
        }
        ScrollBar.vertical: ScrollBar {
            visible: scroller.scrolls
            policy: scroller.scrolls ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff
            width: 12; padding: 4
            contentItem: Rectangle {
                implicitWidth: 5; radius: 2.5
                color: Qt.rgba(1, 1, 1, parent && parent.pressed ? 0.5 : 0.3)
            }
            background: Item {}
        }
    }
    Player.TechPanel.KeyRing { around: scroller }
    Row {
        visible: root.unfolded
        x: 24; y: scroller.y + scroller.height + 12
        width: root.width - 48; height: 32
        spacing: 12
        Btn {
            id: copyButton
            objectName: "livePlayerPanelCopy"
            text: root.copied ? "Copied" : "Copy"
            sizeFor: "Copied"
            done: root.copied
            variant: "secondary"
            onClicked: root.copyRequested()
        }
        Txt {
            anchors.verticalCenter: parent.verticalCenter
            width: root.width - 48 - copyButton.width - 12
            text: "Copies every line, to send to whoever runs the server."
            font.pixelSize: Tokens.fsSmall; color: Tokens.text2
            wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.15
        }
    }
}
