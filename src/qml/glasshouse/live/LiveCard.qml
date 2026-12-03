import QtQuick
import QtQuick.Effects
import ".."

// One programme or channel on Live TV: a 16 by 9 picture with its state as a small glass pill at
// the top left, a line of progress for a programme on now, and under it the title, the add-on's
// second line and a line of time with the add-on's badges.
//
// Its size and the places of its parts never change with its state: only the pill's word, the
// line of progress, the play button and the words change, so a card read again in place does
// not jump. A programme on now has a round play button in the middle of its picture, drawn
// while the pointer or the keyboard is on the card, and as a busy disc once pressed.
//
// A click anywhere on the card but its play button, Return or Space on the card, opens the
// programme's page (`opened`); the play button, by click, Return or Space, plays (`played`).
// The fields are a row of the Live TV store, as the grid's model hands them in.
Item {
    id: root

    // ---- the row ----
    required property string key
    required property string itemType
    required property string title
    required property string subtitle
    required property string status
    required property string stateWord
    required property string time
    required property real progress
    required property string picture
    required property var badges
    required property string addonName
    required property bool canPlay
    required property bool playBusy

    // ---- set by the page ----
    property var words: null               // the page's LiveText
    property real cardW: 370
    property bool otherPlaying: false      // another card's play button is busy
    property Item mask: null               // the rounded shape the grid's pictures share
    // The width every card's picture is decoded at, in pixels: one fixed size, sharp on a card of
    // up to 384 points on a screen of double density (a card is about 370 points wide in a window
    // 1440 wide), and about 1.3 MB a card held. It never follows the card's width, so a card whose
    // page is widened or narrowed (the player covers the whole window, a resize) keeps the
    // picture it has and asks the server for nothing.
    readonly property int pictureWidth: 768
    readonly property alias playButton: play

    signal opened()
    signal played()
    // The keyboard came to the card (onPlay false) or to its play button (onPlay true).
    signal keyboardTaken(bool onPlay)

    readonly property string shownTitle: words !== null ? words.untitled(title) : title
    readonly property real picH: Math.round(cardW * 9 / 16)
    readonly property bool onNow: status === "live"
    readonly property bool ended: status === "ended"
    readonly property bool hovered: hover.hovered
    readonly property bool keyboardOn: activeFocus || play.activeFocus
    readonly property bool ringShown: keyboardOn
    // The title and the second line are painted within their widths.
    readonly property bool contentFits: titleText.paintedWidth <= titleText.width + 0.5
                                        && subtitleText.paintedWidth <= subtitleText.width + 0.5

    objectName: "liveCard:" + key
    width: cardW
    height: picH + 72
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: shownTitle
    Accessible.description: words !== null ? words.cardDescription(stateWord, time) : ""
    Accessible.onPressAction: opened()
    Keys.onReturnPressed: function(event) { root.keyPress(event, false) }
    Keys.onEnterPressed: function(event) { root.keyPress(event, false) }
    Keys.onSpacePressed: function(event) { root.keyPress(event, false) }
    onActiveFocusChanged: if (activeFocus) keyboardTaken(false)
    // The play button goes (the programme cannot be played any more) while it has the keyboard:
    // the card takes it, so it stays ringed and Return opens the programme.
    onCanPlayChanged: if (!canPlay && play.activeFocus) root.forceActiveFocus()

    // Return, Enter and Space press once; a held key's repeats press nothing more.
    function keyPress(event, onPlay) {
        event.accepted = true
        if (event.isAutoRepeat) {
            return
        }
        if (onPlay) {
            if (play.enabled && !playBusy) {
                played()
            }
        } else {
            opened()
        }
    }

    HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
    TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: root.opened() }

    // ---- the picture ----
    Item {
        id: pic
        width: root.cardW; height: root.picH

        Rectangle {
            objectName: "liveCardRing"
            visible: root.ringShown
            anchors.fill: parent; anchors.margins: -5; radius: Tokens.rCard + 5
            color: "transparent"; border.width: 3; border.color: Tokens.accent
        }
        Rectangle {   // a soft shadow, as the kit's cards
            anchors.fill: parent; radius: Tokens.rCard; color: "black"
            visible: GraphicsInfo.api !== GraphicsInfo.Software      // the shadow needs the graphics card
            layer.enabled: visible
            layer.effect: MultiEffect {
                shadowEnabled: true; shadowColor: "black"; blurMax: 36
                shadowOpacity: root.hovered ? 0.55 : 0.38; shadowBlur: 0.8; shadowVerticalOffset: 6
            }
        }
        Item {
            objectName: "liveCardPicture"
            anchors.fill: parent
            opacity: root.ended ? 0.5 : 1
            Art {
                visible: root.picture !== ""
                anchors.fill: parent
                radius: Tokens.rCard
                mask: root.mask
                source: root.picture
                title: root.shownTitle
                decodeWidth: root.pictureWidth
            }
            // No picture: frosted glass with the mark of a live programme, or of a channel.
            Rectangle {
                objectName: "liveCardNoImage"
                visible: root.picture === ""
                anchors.fill: parent; radius: Tokens.rCard
                Accessible.role: Accessible.Graphic
                Accessible.name: root.words !== null ? root.words.noImageWords : "No image"
                gradient: Gradient {
                    GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.15) }
                    GradientStop { position: 1.0; color: Qt.rgba(1, 1, 1, 0.07) }
                }
                Rectangle {
                    anchors.centerIn: parent; width: 56; height: 56; radius: 16
                    color: Qt.rgba(1, 1, 1, 0.08); border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.12)
                    Icon {
                        objectName: "liveCardNoImageMark"
                        anchors.centerIn: parent
                        name: root.itemType === "channel" ? "tv" : "live"
                        size: 26; color: Tokens.text2; strokeWidth: 1.9
                    }
                }
            }
            Rectangle {   // a soft dark foot, so the line of progress reads on any picture
                visible: root.picture !== ""
                anchors.bottom: parent.bottom; width: parent.width; height: Math.round(parent.height * 0.40); radius: Tokens.rCard
                gradient: Gradient {
                    GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, 0.0) }
                    GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.55) }
                }
            }
            Rectangle {   // a touch brighter under the pointer
                anchors.fill: parent; radius: Tokens.rCard
                color: Qt.rgba(1, 1, 1, root.hovered ? 0.07 : 0)
            }
        }
        Rectangle {
            anchors.fill: parent; radius: Tokens.rCard; color: "transparent"
            border.width: 1; border.color: Qt.rgba(1, 1, 1, root.hovered ? 0.28 : 0.13)
        }

        // The state: one small glass pill, top left.
        Rectangle {
            objectName: "liveCardPill"
            visible: root.stateWord !== ""
            x: 10; y: 10
            height: 24; radius: 12
            width: pillRow.implicitWidth + 20
            color: Qt.rgba(0.055, 0.06, 0.08, 0.66)
            border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.16)
            Row {
                id: pillRow
                anchors.centerIn: parent; spacing: 6
                Item {
                    visible: root.status === "live" || root.status === "unavailable" || root.status === "scheduled"
                    width: 10; height: 10; anchors.verticalCenter: parent.verticalCenter
                    Rectangle {   // on now: the look's blue; can't play now: grey
                        visible: root.status === "live" || root.status === "unavailable"
                        anchors.centerIn: parent; width: 8; height: 8; radius: 4
                        color: root.status === "live" ? Tokens.accent : Tokens.grey
                        border.width: root.status === "live" ? 1 : 0; border.color: Qt.rgba(0.55, 0.78, 1.0, 0.7)
                    }
                    Icon { visible: root.status === "scheduled"; anchors.centerIn: parent; name: "clock"; size: 11; color: Tokens.text2; strokeWidth: 2.2 }
                }
                Txt {
                    objectName: "liveCardPillWord"
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.stateWord; elide: Text.ElideNone
                    font.pixelSize: Tokens.fsSmall; font.weight: Font.DemiBold
                    color: root.status === "live" ? "white" : Qt.rgba(1, 1, 1, 0.84)
                }
            }
        }

        // How far through: a thin line at the picture's foot.
        Item {
            objectName: "liveCardProgress"
            visible: root.canPlay && root.progress >= 0
            x: 12; width: parent.width - 24; height: 3
            anchors.bottom: parent.bottom; anchors.bottomMargin: 10
            Rectangle { anchors.fill: parent; radius: 1.5; color: Qt.rgba(1, 1, 1, 0.28) }
            Rectangle {
                visible: root.progress > 0
                height: parent.height; radius: 1.5; color: Tokens.accent
                width: Math.max(3, parent.width * Math.min(1, root.progress))
            }
        }

        // Play. It is there (and in the Tab chain) on every card that can play, and drawn while the
        // pointer or the keyboard is on the card, or once pressed: the busy disc until the player
        // covers the window. Its press is its own, so a click on it never also opens the page.
        Item {
            id: play
            objectName: "liveCardPlay"
            readonly property bool drawn: root.canPlay && (root.hovered || root.keyboardOn || root.playBusy)
            visible: root.canPlay
            enabled: !root.otherPlaying
            anchors.centerIn: parent
            width: 48; height: 48
            // Always true: a hidden button is passed over by Tab, and Qt refuses to turn this off
            // while the button has the keyboard.
            activeFocusOnTab: true
            Accessible.role: Accessible.Button
            Accessible.name: root.words !== null ? root.words.playName(root.title) : "Play " + root.title
            Accessible.onPressAction: if (enabled && !root.playBusy) root.played()
            Keys.onReturnPressed: function(event) { root.keyPress(event, true) }
            Keys.onEnterPressed: function(event) { root.keyPress(event, true) }
            Keys.onSpacePressed: function(event) { root.keyPress(event, true) }
            onActiveFocusChanged: if (activeFocus) root.keyboardTaken(true)
            Item {
                anchors.fill: parent
                visible: play.drawn
                opacity: play.enabled ? 1 : 0.4
                Rectangle {
                    visible: !root.playBusy
                    anchors.fill: parent; radius: 24; color: Qt.rgba(1, 1, 1, 0.94)
                    border.width: play.activeFocus ? 3 : 0; border.color: Tokens.accent
                    Icon { anchors.centerIn: parent; anchors.horizontalCenterOffset: 2; name: "play"; size: 22; color: Tokens.base }
                }
                Rectangle {
                    objectName: "liveCardPlayBusy"
                    visible: root.playBusy
                    anchors.fill: parent; radius: 24
                    color: Qt.rgba(0.07, 0.075, 0.095, 0.80)
                    border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.16)
                    Spinner { anchors.centerIn: parent; size: 22; color: "white"; running: parent.visible }
                }
            }
            TapHandler {
                enabled: play.enabled && root.canPlay
                gesturePolicy: TapHandler.ReleaseWithinBounds
                onTapped: if (!root.playBusy) root.played()
            }
        }
    }

    // ---- the words under it ----
    Txt {
        id: titleText
        objectName: "liveCardTitle"
        y: root.picH + 10; width: root.cardW
        text: root.shownTitle
        font.pixelSize: Tokens.fsHeadline; font.weight: Font.DemiBold
        color: root.ended ? Tokens.text2 : Tokens.text
    }
    Txt {
        id: subtitleText
        objectName: "liveCardSubtitle"
        y: root.picH + 32; width: root.cardW
        text: root.subtitle
        font.pixelSize: Tokens.fsSmall; color: Tokens.text2
    }
    Item {
        y: root.picH + 50; width: root.cardW; height: 18
        Txt {
            objectName: "liveCardTime"
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(0, Math.min(Math.ceil(implicitWidth), root.cardW - (tags.width > 0 ? tags.width + 6 : 0)))
            text: root.words !== null ? root.words.cardFoot(root.time, root.addonName) : root.time
            font.pixelSize: Tokens.fsSmall; color: Tokens.text3
        }
        // The add-on's badges as it sent them, three at most, 6 after the line of time when it has words.
        Row {
            id: tags
            objectName: "liveCardBadges"
            readonly property var shownBadges: {
                var out = []
                var given = root.badges
                for (var i = 0; given && i < given.length && out.length < 3; ++i) {
                    out.push(String(given[i]))
                }
                return out
            }
            readonly property string foot: root.words !== null ? root.words.cardFoot(root.time, root.addonName) : root.time
            x: Math.min(foot !== "" ? Math.ceil(timeWidth.advanceWidth(foot)) + 6 : 0, root.cardW - width)
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6
            Repeater {
                model: tags.shownBadges
                Tag { required property var modelData; text: String(modelData); opacity: 0.8 }
            }
        }
        FontMetrics { id: timeWidth; font.family: Tokens.fontFamily; font.pixelSize: Tokens.fsSmall }
    }
}
