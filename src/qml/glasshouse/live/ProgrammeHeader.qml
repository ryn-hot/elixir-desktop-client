import QtQuick
import QtQuick.Effects
import ".."

// The top of one programme's page: the programme's picture as a landscape tile at the left (the
// card a person pressed), and beside it the state and its time, the title, the second line with
// the add-on's badges, the description, and ONE thing in the action slot:
//   "Watch"                                  whenever the add-on sends a picture (on now, a
//                                            replay, a coming programme already up), but for
//                                            "Can't play now"; for later or ended the state line
//                                            then says when
//   when, in words                           later or ended with nothing to play
//                                            ("Starts today at 7:00 PM")
//   one line with its button                 nothing to play, can't play now, a failed read
//                                            (calm, "Check again" / "Try again"), or the add-on's
//                                            account (orange with "Connect <name>…" for the owner,
//                                            calm with "Ask the owner of the server." for others)
// Everything shown comes from the page's ProgrammeStore; before the first answer it is what the
// card knew, with "Watch" waiting. Nothing here moves when the answer comes: only words change.
Item {
    id: root
    property var store: null                   // the page's ProgrammeStore
    property var words: null                   // the page's LiveText
    signal watchAsked()
    signal lineAsked(string action)

    readonly property alias watchButton: watch
    readonly property alias lineButton: lineBtn
    readonly property alias lineItem: line

    readonly property int tileW: 288
    readonly property int tileH: 162
    readonly property int textX: tileW + 28
    readonly property string status: store !== null ? store.status : ""
    readonly property bool ended: status === "ended"
    readonly property string slot: store !== null ? store.slot : ""
    readonly property var lineWords: store !== null ? store.line : ({})
    readonly property bool warm: slot === "line" && lineWords.tone === "orange"
    readonly property string firstKey: store !== null && store.pictures.length > 0 ? String(store.pictures[0].key) : ""

    height: Math.max(tileH, column.y + column.height)

    // ---- the picture ----
    Item {
        id: tile
        objectName: "programmeTile"
        readonly property bool dimmed: root.ended
        width: root.tileW; height: root.tileH
        Rectangle {   // a soft shadow, as the cards have
            anchors.fill: parent; radius: Tokens.rCard; color: "black"
            visible: GraphicsInfo.api !== GraphicsInfo.Software      // the shadow needs the graphics card
            layer.enabled: visible
            layer.effect: MultiEffect {
                shadowEnabled: true; shadowColor: "black"; blurMax: 36
                shadowOpacity: 0.5; shadowBlur: 0.8; shadowVerticalOffset: 6
            }
        }
        Item {
            anchors.fill: parent
            opacity: tile.dimmed ? 0.5 : 1
            Art {
                visible: root.store !== null && root.store.picture !== ""
                anchors.fill: parent
                radius: Tokens.rCard
                source: root.store !== null ? root.store.picture : ""
                title: titleText.text
                decodeWidth: root.tileW * 2
            }
            // No picture: frosted glass with the mark of a live programme, or of a channel.
            Rectangle {
                visible: root.store === null || root.store.picture === ""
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
                        anchors.centerIn: parent
                        name: root.store !== null && root.store.itemType === "channel" ? "tv" : "live"
                        size: 26; color: Tokens.text2; strokeWidth: 1.9
                    }
                }
            }
            Rectangle {   // a soft dark foot, so the line of progress reads on any picture
                visible: root.store !== null && root.store.picture !== ""
                anchors.bottom: parent.bottom; width: parent.width; height: Math.round(parent.height * 0.40); radius: Tokens.rCard
                gradient: Gradient {
                    GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, 0.0) }
                    GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.55) }
                }
            }
        }
        Rectangle {
            anchors.fill: parent; radius: Tokens.rCard; color: "transparent"
            border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.14)
        }
        // How far through an "On now" programme: a thin line at the picture's foot.
        Item {
            objectName: "programmeProgress"
            visible: root.status === "live" && root.store !== null && root.store.progress >= 0
            x: 12; width: parent.width - 24; height: 3
            anchors.bottom: parent.bottom; anchors.bottomMargin: 10
            Rectangle { anchors.fill: parent; radius: 1.5; color: Qt.rgba(1, 1, 1, 0.28) }
            Rectangle {
                visible: root.store !== null && root.store.progress > 0
                height: parent.height; radius: 1.5; color: Tokens.accent
                width: Math.max(3, parent.width * Math.min(1, root.store !== null ? root.store.progress : 0))
            }
        }
    }

    // ---- the words and the one action ----
    Column {
        id: column
        objectName: "programmeColumn"
        x: root.textX
        width: Math.max(0, root.width - root.textX)
        spacing: 0

        // The state, with its mark, as on the card: a blue dot on now, a grey dot when it can't
        // play now, a clock for later, nothing for ended. No line for a state the server does not
        // name.
        Item {
            visible: stateText.text !== ""
            width: parent.width; height: visible ? 18 : 0
            Row {
                spacing: 7
                anchors.verticalCenter: parent.verticalCenter
                Item {
                    visible: root.status === "live" || root.status === "unavailable" || root.status === "scheduled"
                    width: 10; height: 10; anchors.verticalCenter: parent.verticalCenter
                    Rectangle {
                        visible: root.status === "live" || root.status === "unavailable"
                        anchors.centerIn: parent; width: 8; height: 8; radius: 4
                        color: root.status === "live" ? Tokens.accent : Tokens.grey
                        border.width: root.status === "live" ? 1 : 0; border.color: Qt.rgba(0.55, 0.78, 1.0, 0.7)
                    }
                    Icon { visible: root.status === "scheduled"; anchors.centerIn: parent; name: "clock"; size: 12; color: Qt.rgba(1, 1, 1, 0.78); strokeWidth: 2.2 }
                }
                Txt {
                    id: stateText
                    objectName: "programmeState"
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(Math.ceil(implicitWidth), column.width - 17)
                    text: root.store !== null ? root.store.stateLine : ""
                    font.pixelSize: Tokens.fsControl; font.weight: Font.DemiBold; color: Qt.rgba(1, 1, 1, 0.86)
                }
            }
        }
        Item { visible: stateText.text !== ""; width: 1; height: visible ? 6 : 0 }
        Txt {
            id: titleText
            objectName: "programmeTitle"
            width: parent.width
            text: root.words !== null && root.store !== null ? root.words.untitled(root.store.title) : ""
            wrapMode: Text.WordWrap; maximumLineCount: 3; elide: Text.ElideRight
            font.pixelSize: Tokens.fsTitle1; font.weight: Font.Bold; font.letterSpacing: -0.5
            color: root.ended ? Qt.rgba(1, 1, 1, 0.80) : Tokens.text
            Accessible.role: Accessible.Heading
            Accessible.name: text
        }
        Item { visible: secondLine.visible; width: 1; height: visible ? 8 : 0 }
        // The second line and the categories, then the add-on's badges.
        Flow {
            id: secondLine
            objectName: "programmeLine"
            visible: lineWords2.text !== "" || badges.shownBadges.length > 0
            width: parent.width
            spacing: 8
            Txt {
                id: lineWords2
                visible: text !== ""
                width: Math.min(Math.ceil(implicitWidth), secondLine.width)
                height: 18
                verticalAlignment: Text.AlignVCenter
                text: root.store !== null ? root.store.secondLine : ""
                font.pixelSize: Tokens.fsControl; color: Qt.rgba(1, 1, 1, 0.76)
            }
            Row {
                id: badges
                objectName: "programmeBadges"
                readonly property var shownBadges: {
                    var out = []
                    var given = root.store !== null ? root.store.badges : []
                    for (var i = 0; given && i < given.length; ++i) {
                        out.push(String(given[i]))
                    }
                    return out
                }
                visible: shownBadges.length > 0
                height: 18
                spacing: 6
                Repeater {
                    model: badges.shownBadges
                    Tag { required property var modelData; text: String(modelData) }
                }
            }
        }
        Item { visible: description.visible; width: 1; height: visible ? 12 : 0 }
        Txt {
            id: description
            objectName: "programmeDescription"
            visible: text !== ""
            width: Math.min(560, parent.width)
            text: root.store !== null ? root.store.description : ""
            wrapMode: Text.WordWrap; elide: Text.ElideNone; lineHeight: 1.35
            font.pixelSize: Tokens.fsBody; color: Qt.rgba(1, 1, 1, 0.88)
        }
        Item { visible: root.slot !== ""; width: 1; height: visible ? 24 : 0 }

        // The one action, or what is true instead.
        Item {
            id: action
            objectName: "programmeAction"
            visible: root.slot !== ""
            width: parent.width
            height: !visible ? 0 : root.slot === "line" ? line.height : 44

            Btn {
                id: watch
                objectName: "programmeWatch"
                visible: root.slot === "watch"
                anchors.verticalCenter: parent.verticalCenter
                variant: "primary"; size: "large"; icon: "play"; glow: true
                text: root.words !== null ? root.words.watchWords : "Watch"
                // Waiting while the programme is read, and while its own read before playing is out.
                busy: root.store !== null && (root.store.state === "loading"
                                              || (root.store.watchBusy !== "" && root.store.watchBusy === root.firstKey))
                onClicked: root.watchAsked()
            }
            Row {   // later, ended, nothing to play: when, in words, where "Watch" would be
                visible: root.slot === "when"
                anchors.verticalCenter: parent.verticalCenter
                spacing: 9
                Icon { anchors.verticalCenter: parent.verticalCenter; name: "clock"; size: 17; color: Qt.rgba(1, 1, 1, 0.80); strokeWidth: 2.0 }
                Txt {
                    objectName: "programmeWhen"
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(Math.ceil(implicitWidth), column.width - 26)
                    text: root.store !== null ? root.store.whenLine : ""
                    font.pixelSize: Tokens.fsHeadline; font.weight: Font.DemiBold; color: Qt.rgba(1, 1, 1, 0.90)
                }
            }
            // It can't play, the read failed, or the add-on needs its account: one line and its
            // button. Orange only when the person can do something.
            Item {
                id: line
                objectName: "programmeLine2"
                readonly property string tone: root.warm ? "orange" : "calm"
                visible: root.slot === "line"
                width: Math.min(root.warm ? 680 : 600, column.width)
                height: Math.max(60, lineText.y + lineWordsCol.implicitHeight + 12)
                Accessible.role: Accessible.StaticText
                Accessible.name: lineMain.text
                Accessible.description: lineNote.text
                Rectangle {
                    anchors.fill: parent; radius: Tokens.rGroup
                    color: root.warm ? Qt.rgba(0.10, 0.075, 0.03, 0.80) : Qt.rgba(0.06, 0.065, 0.08, 0.62)
                    border.width: 1; border.color: root.warm ? Qt.rgba(1, 0.62, 0.04, 0.34) : Tokens.groupBorder
                }
                Rectangle {
                    visible: root.warm
                    x: 18; anchors.verticalCenter: parent.verticalCenter; width: 8; height: 8; radius: 4; color: Tokens.orange
                }
                Item {
                    id: lineText
                    x: root.warm ? 36 : 16
                    y: 12
                    width: Math.max(0, (lineBtn.visible ? lineBtn.x - 16 : line.width - 16) - x)
                    height: line.height - 24
                    Column {
                        id: lineWordsCol
                        width: parent.width
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2
                        Txt {
                            id: lineMain
                            objectName: "programmeLineText"
                            width: parent.width
                            text: root.lineWords.text !== undefined ? String(root.lineWords.text) : ""
                            wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight
                            font.pixelSize: Tokens.fsBody; font.weight: Font.DemiBold
                            color: root.warm ? Tokens.orange : Tokens.text
                        }
                        Txt {
                            id: lineNote
                            objectName: "programmeLineNote"
                            visible: text !== ""
                            width: parent.width
                            text: root.lineWords.note !== undefined ? String(root.lineWords.note) : ""
                            wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight
                            font.pixelSize: Tokens.fsControl; color: Tokens.text2
                        }
                    }
                }
                Btn {
                    id: lineBtn
                    objectName: "programmeLineButton"
                    visible: root.slot === "line" && root.lineWords.button !== undefined && String(root.lineWords.button) !== ""
                    anchors.right: parent.right; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter
                    text: visible ? String(root.lineWords.button) : ""
                    variant: root.lineWords.action === "connect" ? "primary" : "secondary"
                    busy: root.lineWords.action === "check" && root.store !== null && root.store.reading
                    onClicked: root.lineAsked(String(root.lineWords.action))
                }
            }
        }
    }
}
