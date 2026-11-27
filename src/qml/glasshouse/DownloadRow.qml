import QtQuick

// One download, on one grid shared by every row, so the pills, the bars and the buttons line up
// down the list:
//   picture · what it is · its state · words over one bar · size and speed · [button or chevron] [more]
//
// The row shows what the downloads store gives it and never changes itself. A press on the row
// (or on its chevron) says `pressed`, and the page opens or shuts it. The button and the "…"
// each take their own press, so the row does not also act. A busy control shows a spinner and
// takes no press, and a press on it does not reach the row either.
// The row is one Tab stop; its controls are not, so a long list is not dozens of Tab presses.
// Return or Enter does what a press on the row does, Space presses the row's button, M opens the
// "…" menu, and Up and Down go to the row above and below (`above` and `below`, which the page
// sets).
//
// An opened row shows its parts under it. The page builds them and puts them in the row's foot:
// whatever is declared inside a DownloadRow goes there, under the row (and under its problem
// line), stacked from the top, and its height adds to the row's while the row is open.
//
// A list holds many rows, so each builds only what its state shows: the poster or the plain
// tile, the bar, the per cent, the size and speed, the button, the chevron, the spinners, the
// problem line and its "Try again". A part that is not built takes no room.
Item {
    id: root
    // what the downloads store gives for each row
    property string title: ""
    property string subWords: ""           // what it is, made by the store from the kind, the year and the parts
    property string kind: "film"           // film | tv: the plain tile's icon
    property string posterUrl: ""          // "" when the title is not in the library
    property string pill: "other"          // see Pill
    property string pillWords: ""
    property string sentence: ""           // "6 min left", "This copy stalled."
    property string sentenceTone: ""       // "" | attention | bad
    property real progress: -1             // 0 to 1, or -1 for no bar
    property bool indeterminate: false     // a bar that moves, with no number
    property string percentWords: ""       // "46%"
    property string sizeWords: ""          // "9.1 of 14.7 GB"
    property string speedWords: ""         // "11.2 MB/s"
    property string action: ""             // the id of the row's button, or ""
    property string actionWords: ""
    property string actionKind: "primary"  // primary | secondary
    property var menu: []                  // the "…" menu: { id, text, destructive }
    property bool canOpen: false
    // how it sits in the list
    property bool open: false              // its parts are shown under it
    property bool focused: false           // the download the page was opened on: the accent edge
    property bool last: false              // no line under the last row
    property Item above: null              // where Up goes: the row above, or null at the top
    property Item below: null              // where Down goes: the row below, or null at the end
    property string busy: ""               // "" | action | menu: which control waits for its request
    property string problem: ""            // what went wrong: "Could not look for another copy."
    property string problemReason: ""      // and why, in lighter words after it
    property bool canRetry: false
    // The page's panel for an opened row goes here.
    default property alias panel: footItem.data
    readonly property Item foot: footItem

    signal pressed()
    signal actionPressed()
    signal menuPicked(string id)
    signal retryPressed()

    // The column grid, shared with the opened row's parts so that they line up with the row. It
    // holds while the row is wide enough for the widest button to leave the bar `minBar` beside
    // it (`wide`). A narrower row (a narrow window) is laid out on two lines instead: the title
    // with what it is after it and the controls at the right, then under them the pill and the
    // words over the bar, across the whole row; the size and speed go. Either way the controls
    // keep their real width and nothing runs under them.
    readonly property real band: 72        // the height of the row itself
    readonly property real problemHeight: 40
    readonly property int slot: 30
    readonly property int actionsW: slot * 2 + 6        // the chevron's slot and the "…"
    readonly property int detailW: 124
    readonly property int minBar: 120
    TextMetrics {
        id: longestWords
        font.family: Tokens.fontFamily; font.pixelSize: Tokens.fsControl; font.weight: Font.DemiBold
        text: "Look for missing episodes"   // the longest words a row's button can have
    }
    // That button as Btn sizes it: words, refresh mark and the gap after it, padding.
    readonly property int longestButton: Math.ceil(longestWords.advanceWidth) + 15 + 6 + 28
    readonly property int wideFrom: 416 + minBar + 24 + longestButton + 6 + slot + 14
    readonly property bool wide: width >= wideFrom
    readonly property int pillX: wide ? 280 : 72
    readonly property int pillW: 116
    readonly property int progX: wide ? 416 : 72 + Math.ceil(pillItem.implicitWidth) + 12
    // The bar of a row with no button, ending before the size and speed: the parts use this.
    readonly property int gridProgW: Math.max(0, width - 416 - 14 - actionsW - 24 - detailW - 24)
    readonly property int detailX: 416 + gridProgW + 24
    // Where the controls at the right begin: the button's own width, or the chevron's slot.
    readonly property real controlsX: width - 14 - slot - 6
                                      - (action !== "" ? (actionSlot.item !== null ? actionSlot.item.implicitWidth : 0) : slot)
    // The row's own bar: on the grid, and ending clear of its button; narrow, to the row's end
    // under the controls.
    readonly property int progW: wide ? Math.max(0, Math.min(gridProgW, Math.floor(controlsX - 24 - progX)))
                                      : Math.max(0, width - 18 - progX)
    readonly property int lineOne: 42      // narrow: the height of the first line

    readonly property bool hovered: hover.hovered || more.open
    readonly property bool pressing: tap.pressed
    readonly property bool showMore: menu !== null && menu !== undefined && menu.length > 0
    readonly property bool showBar: progress >= 0 || indeterminate
    readonly property bool showPercent: showBar && !indeterminate && percentWords !== ""
    readonly property bool showNumbers: wide && action === "" && (sizeWords !== "" || speedWords !== "")
    readonly property bool hasProblem: problem !== ""
    readonly property color barColor: ({ downloading: Tokens.accent, finishing: Tokens.teal, searching: Tokens.purple,
                                         needs: Tokens.orange, failed: Tokens.red })[pill] || Tokens.accent
    readonly property color wordsColor: sentenceTone === "attention" ? Tokens.orange
                                      : sentenceTone === "bad" ? Tokens.redText
                                      : pill === "downloading" ? Tokens.text : Tokens.text2
    readonly property bool strongWords: sentenceTone === "attention" || sentenceTone === "bad" || pill === "downloading"
    readonly property color iconTone: Qt.rgba(1, 1, 1, 0.82)
    // The row, or one of its controls, has the keyboard.
    readonly property bool keyboardHere: activeFocus || more.hasKeyboard
                                         || (actionSlot.item !== null && actionSlot.item.hasKeyboard)
                                         || (problemSlot.item !== null && problemSlot.item.retryHasKeyboard)

    function pressRow() { pressed() }
    function pressAction() {
        if (action !== "" && busy !== "action") actionPressed()
    }
    function openMenu() {
        if (showMore && busy !== "menu") more.openMenu(root)
    }

    implicitWidth: 1144
    implicitHeight: band + (hasProblem ? problemHeight : 0) + footItem.height

    activeFocusOnTab: true
    Accessible.role: Accessible.ListItem
    Accessible.name: [title, pillWords, sentence, percentWords].filter(function(w) { return w !== "" }).join(", ")
    Accessible.description: [problem, problemReason].filter(function(w) { return w !== "" }).join(" ")
    Accessible.onPressAction: pressRow()
    Keys.onReturnPressed: pressRow()
    Keys.onEnterPressed: pressRow()
    Keys.onSpacePressed: pressAction()
    Keys.onUpPressed: function(event) {
        // At the end of the list the key goes on to what holds the list.
        event.accepted = root.above !== null
        if (root.above !== null) root.above.forceActiveFocus(Qt.TabFocusReason)
    }
    Keys.onDownPressed: function(event) {
        event.accepted = root.below !== null
        if (root.below !== null) root.below.forceActiveFocus(Qt.TabFocusReason)
    }
    Keys.onPressed: function(event) {
        if (event.key === Qt.Key_M && root.showMore) {
            root.openMenu()
            event.accepted = true
        }
    }

    // Open: the fill runs on round the parts under the row, and stays while it is open.
    Loader {
        active: root.open
        x: 4; y: 4; width: root.width - 8; height: root.height - 8
        sourceComponent: Rectangle {
            objectName: "downloadOpenFill"
            radius: Tokens.rControl; color: Qt.rgba(1, 1, 1, 0.05)
        }
    }
    Rectangle {   // hover and press, on the row itself
        x: 4; y: 4; width: root.width - 8; height: root.band - 8; radius: Tokens.rControl
        color: root.pressing ? Qt.rgba(1, 1, 1, 0.09) : root.hovered && !root.open ? Qt.rgba(1, 1, 1, 0.05) : Qt.rgba(1, 1, 1, 0.0)
        Behavior on color { ColorAnimation { duration: Tokens.dHover; easing.type: Tokens.ease } }
    }
    Loader {   // keyboard focus ring
        active: root.activeFocus
        x: 2; y: 2; width: root.width - 4; height: root.band - 4
        sourceComponent: Rectangle {
            objectName: "downloadFocusRing"
            radius: Tokens.rControl + 2
            color: "transparent"; border.width: 2; border.color: Qt.rgba(0.04, 0.52, 1.0, 0.6)
        }
    }
    Loader {   // the download the page was opened on: the accent edge
        active: root.focused
        x: 0; y: 10
        sourceComponent: Rectangle {
            objectName: "downloadEdge"
            width: 3; height: root.band - 20; radius: 1.5; color: Tokens.accent
        }
    }
    Rectangle {
        visible: !root.last
        x: 72; width: Math.max(0, root.width - 72 - 18); height: 1; anchors.bottom: parent.bottom; color: Tokens.hairline
    }

    // ── the row itself ──
    Item {
        id: top
        width: root.width; height: root.band

        // A press on the row: below the controls, which take their own presses.
        HoverHandler { id: hover }
        TapHandler { id: tap; gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: root.pressRow() }

        // art: the library's poster, else a plain tile with a film or TV mark
        Item {
            x: 18; width: 36; height: 54; anchors.verticalCenter: parent.verticalCenter
            Loader {
                active: root.posterUrl !== ""
                anchors.fill: parent
                sourceComponent: Art {
                    objectName: "downloadPoster"
                    source: root.posterUrl; title: root.title; radius: 5; decodeWidth: 72
                }
            }
            Loader {
                active: root.posterUrl === ""
                anchors.fill: parent
                sourceComponent: Rectangle {
                    objectName: "downloadTile"
                    radius: 5
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.10) }
                        GradientStop { position: 1.0; color: Qt.rgba(1, 1, 1, 0.05) }
                    }
                    Icon {
                        objectName: "downloadTileIcon"
                        anchors.centerIn: parent; name: root.kind === "tv" ? "tv" : "film"
                        size: 18; strokeWidth: 1.8; color: Tokens.text3
                    }
                }
            }
            Rectangle { anchors.fill: parent; radius: 5; color: "transparent"; border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.14) }
        }
        // What it is: wide, the title over its sub words; narrow, one line with the title first
        // (it keeps at least half the room) and the sub words after it.
        Item {
            id: names
            x: 72
            width: root.wide ? root.pillX - 72 - 12 : Math.max(0, root.controlsX - 16 - 72)
            height: root.wide ? titleText.height + (subText.visible ? 3 + subText.height : 0) : titleText.height
            y: Math.round(((root.wide ? root.band : root.lineOne) - height) / 2)
            // Measured apart from the words shown, whose own sizes follow the width given them.
            TextMetrics { id: titleMetrics; font: titleText.font; text: root.title }
            TextMetrics { id: subMetrics; font: subText.font; text: root.subWords }
            Txt {
                id: titleText
                objectName: "downloadTitle"
                width: root.wide || !subText.visible ? parent.width
                     : Math.min(Math.ceil(titleMetrics.advanceWidth),
                                Math.max(parent.width / 2, parent.width - Math.ceil(subMetrics.advanceWidth) - 10))
                text: root.title; font.pixelSize: Tokens.fsBody; font.weight: Font.DemiBold
            }
            Txt {
                id: subText
                objectName: "downloadSub"
                visible: text !== ""
                x: root.wide ? 0 : titleText.width + 10
                y: root.wide ? titleText.height + 3 : titleText.baselineOffset - baselineOffset
                width: Math.max(0, parent.width - x)
                text: root.subWords; font.pixelSize: Tokens.fsSmall; color: Tokens.text2
            }
        }
        Pill {
            id: pillItem
            objectName: "downloadPill"
            x: root.pillX; width: root.wide ? root.pillW : implicitWidth
            y: root.wide ? Math.round((root.band - height) / 2) : 41
            kind: root.pill; text: root.pillWords
        }

        // words and a number over one bar
        Item {
            id: prog
            x: root.progX; width: root.progW; height: 34
            y: root.wide ? Math.round((root.band - height) / 2) : 40
            Txt {
                id: sentenceText
                objectName: "downloadSentence"
                y: root.showBar ? 0 : 8
                width: Math.max(0, parent.width - (percentSlot.item !== null ? percentSlot.item.implicitWidth + 16 : 0))
                text: root.sentence; font.pixelSize: Tokens.fsControl
                font.weight: root.strongWords ? Font.DemiBold : Font.Normal
                color: root.wordsColor
            }
            Loader {
                id: percentSlot
                active: root.showPercent
                anchors.right: parent.right
                y: sentenceText.y + sentenceText.baselineOffset - (item !== null ? item.baselineOffset : 0)
                sourceComponent: Txt {
                    objectName: "downloadPercent"
                    text: root.percentWords
                    font.pixelSize: Tokens.fsSmall; font.weight: Font.Medium; color: Tokens.text2; elide: Text.ElideNone
                }
            }
            Loader {
                active: root.showBar
                y: root.wide ? 26 : 22; width: parent.width; height: 4
                sourceComponent: ProgressBar {
                    id: bar
                    objectName: "downloadBar"
                    value: Math.max(0, root.progress); color: root.barColor
                    indeterminate: root.indeterminate
                    // Work with no number yet: the highlight travels along the bar.
                    NumberAnimation on sweep {
                        running: bar.indeterminate && bar.visible
                        from: 0; to: 1; duration: 1600; loops: Animation.Infinite
                    }
                }
            }
        }
        // how big and how fast, only when the server reports them, no button stands there and the
        // row is wide
        Loader {
            active: root.showNumbers
            x: root.detailX; width: root.detailW
            anchors.verticalCenter: parent.verticalCenter
            sourceComponent: Column {
                objectName: "downloadNumbers"
                spacing: 3
                Txt {
                    objectName: "downloadSize"
                    visible: root.sizeWords !== ""
                    width: parent.width; horizontalAlignment: Text.AlignRight
                    text: root.sizeWords; font.pixelSize: Tokens.fsSmall; font.weight: Font.Medium
                    color: root.pill === "downloading" ? Tokens.text : Tokens.text2
                }
                Txt {
                    objectName: "downloadSpeed"
                    visible: root.speedWords !== ""
                    width: parent.width; horizontalAlignment: Text.AlignRight
                    text: root.speedWords; font.pixelSize: Tokens.fsSmall; color: Tokens.text2
                }
            }
        }
        // [the row's one button, or the open / shut chevron] [more]
        Row {
            anchors.right: parent.right; anchors.rightMargin: 14
            y: Math.round(((root.wide ? root.band : root.lineOne) - height) / 2)
            spacing: 6
            // Built while it is shown, and kept while its request is out.
            Loader {
                id: actionSlot
                readonly property bool wanted: root.action !== ""
                active: wanted || root.busy === "action"
                visible: wanted
                anchors.verticalCenter: parent.verticalCenter
                sourceComponent: Item {
                    readonly property bool hasKeyboard: button.activeFocus
                    implicitWidth: button.implicitWidth; implicitHeight: button.implicitHeight
                    Btn {
                        id: button
                        objectName: "downloadAction"
                        anchors.fill: parent
                        text: root.actionWords
                        variant: root.actionKind === "secondary" ? "secondary" : "primary"
                        icon: root.action === "find_another_release" || root.action.indexOf("retry") === 0 ? "refresh" : ""
                        busy: root.busy === "action"
                        activeFocusOnTab: false        // the row's Space presses it
                        Accessible.description: root.title
                        onClicked: root.pressAction()
                    }
                    // A busy button lets go of its press; this takes it, so the row is not pressed instead.
                    PressShield { anchors.fill: parent; visible: root.busy === "action" }
                }
            }
            Item {
                visible: root.action === ""
                width: root.slot; height: root.slot; anchors.verticalCenter: parent.verticalCenter
                Loader {
                    active: root.canOpen
                    anchors.fill: parent
                    sourceComponent: IconBtn {
                        objectName: "downloadChevron"
                        size: root.slot
                        icon: root.open ? "chevron-up" : "chevron-down"
                        iconSize: 15; iconStroke: 2.4; color: root.iconTone
                        label: root.open ? "Show less" : "Show more"
                        Accessible.description: root.title
                        onClicked: root.pressRow()
                    }
                }
            }
            // The "…" slot is kept on every row, with a menu or not, so the rows line up.
            Item {
                width: root.slot; height: root.slot; anchors.verticalCenter: parent.verticalCenter
                MoreMenu {
                    id: more
                    objectName: "downloadMore"
                    anchors.fill: parent
                    visible: root.showMore
                    opacity: root.busy === "menu" ? 0 : 1
                    size: root.slot; iconSize: 18; color: root.iconTone
                    variant: more.open ? "filled" : "quiet"
                    items: root.showMore ? root.menu : []
                    tabStop: false             // the row's M opens it
                    label: "More for " + root.title
                    onPicked: function(id) { root.menuPicked(id) }
                }
                Loader {
                    active: root.busy === "menu"
                    anchors.fill: parent
                    sourceComponent: Item {
                        Spinner { objectName: "downloadMoreBusy"; anchors.centerIn: parent; size: 14; color: Tokens.text2 }
                        PressShield { anchors.fill: parent }
                    }
                }
            }
        }
    }

    // ── what went wrong with this row, and Try again when trying again is safe ──
    // "Try again" is a Tab stop. Pressed from the keyboard, the page clears the problem at once;
    // the line and its button are then only hidden while the button keeps the keyboard, so the
    // keyboard stays in the row (its keys still work) and is still on the button if the try
    // fails again. Taking the button away would throw the keyboard out of the row.
    Loader {
        id: problemSlot
        property bool held: false          // "Try again" has the keyboard
        active: root.hasProblem || held
        visible: root.hasProblem
        y: root.band - 6; width: root.width; height: root.problemHeight
        sourceComponent: Item {
            objectName: "downloadProblemLine"
            readonly property bool retryHasKeyboard: retrySlot.item !== null && retrySlot.item.activeFocus
            readonly property real room: (retrySlot.item !== null && retrySlot.visible ? retrySlot.x : width - 14 - root.slot - 6) - 12
            Icon {
                id: problemMark
                x: 72; anchors.verticalCenter: parent.verticalCenter
                name: "warning"; size: 14; strokeWidth: 2.2; color: Tokens.redText
            }
            Txt {
                id: problemText
                objectName: "downloadProblem"
                x: problemMark.x + problemMark.width + 8; anchors.verticalCenter: parent.verticalCenter
                width: Math.max(0, Math.min(implicitWidth, parent.room - x))
                text: root.problem; font.pixelSize: Tokens.fsControl; font.weight: Font.DemiBold; color: Tokens.redText
            }
            Txt {
                objectName: "downloadProblemReason"
                visible: text !== ""
                x: problemText.x + problemText.width + 8; anchors.verticalCenter: parent.verticalCenter
                width: Math.max(0, Math.min(implicitWidth, parent.room - x))
                text: root.problemReason; font.pixelSize: Tokens.fsControl; color: Tokens.text2
            }
            Loader {
                id: retrySlot
                active: root.canRetry || problemSlot.held
                visible: root.canRetry
                anchors.right: parent.right; anchors.rightMargin: 14 + root.slot + 6
                anchors.verticalCenter: parent.verticalCenter
                sourceComponent: Btn {
                    objectName: "downloadTryAgain"
                    size: "small"; text: "Try again"; icon: "refresh"
                    Accessible.description: root.title
                    onActiveFocusChanged: problemSlot.held = activeFocus
                    onClicked: root.retryPressed()
                }
            }
        }
    }

    // ── the opened row's parts, put here by the page ──
    // What is put here is stacked from the top, one under the other.
    Column {
        id: footItem
        objectName: "downloadFoot"
        y: root.band + (root.hasProblem ? root.problemHeight : 0)
        width: root.width
        visible: root.open
        height: root.open ? implicitHeight : 0
    }
}
