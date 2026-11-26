import QtQuick
import QtQuick.Shapes

// One episode. The mark on the left always says where you are with it: a green tick is
// watched, a blue ring is part-way, an empty ring is not watched, a dashed ring is not in the
// library yet. The part-way episode gets a blue edge and a faint wash, and one bar that says how
// far in you are next to the time left.
//
// The row shows what it is given and never changes itself: the mark is a button that asks
// (`markPressed`) and changes when the server's answer comes back. A press on the row plays the
// episode, or does the row's one action when it is not in the library. The mark, the play
// button, the action button and the "…" each take their own press, so the row does not also act.
// The row is one Tab stop; its buttons are not, so a season is not dozens of Tab presses.
// Return or Enter does what a press does, Space presses the mark, M opens the "…" menu, and Up
// and Down go to the row above and below (`above` and `below`, which the list sets).
//
// A season holds many rows, so each builds only the parts its state shows: the spinners, the
// progress bar, the dashed ring, the action button, the problem line and its "Try again" are
// built when they are to be seen. A part that is not built takes no room, as when it was hidden.
Item {
    id: root
    // what the season store gives for each row
    property int number: 0
    property string title: ""
    property string subWords: ""           // "47 min"
    property string description: ""        // what the episode is about, cut to one line here
    property url stillUrl
    // "watched" | "progress" | "unwatched" | "missing". It stands in for Item's own `state`,
    // which this row does not use.
    property string state: "unwatched"
    property real progress: 0
    property string percentWords: ""       // "42%"
    property string leftWords: ""          // "23 min left"
    property string trailingWords: ""      // "Watched", "45 min", "Not in your library yet", "Searching…"
    property string tone: ""               // the trailing words' colour: good | attention | bad | busy | quiet
    property string action: ""             // "" | get | search-again | try-again | review | progress | allow
    property string actionWords: ""
    property bool canPlay: false
    property bool hidden: false
    property string label: ""              // "S2 · E4  The Night Market"
    // how it sits in the list
    property bool last: false              // no line under the last row
    property bool dimmed: false            // another season is on its way
    property Item above: null              // where Up goes: the row above, or null at the top
    property Item below: null              // where Down goes: the row below, or null at the end
    // which request is out: that control shows a spinner and takes no presses
    property bool markBusy: false
    property bool playBusy: false
    property bool actionBusy: false
    property string problem: ""            // what went wrong, said in red under the title
    property bool canRetry: false
    property var menu: []                  // the "…" menu: { id, text, destructive }

    signal markPressed()
    signal playPressed()
    signal actionPressed()
    signal menuPicked(string id)
    signal retryPressed()

    readonly property string mode: state === "watched" || state === "progress" || state === "missing" ? state : "unwatched"
    readonly property bool hasMark: mode !== "missing"
    readonly property string markWords: mode === "watched" ? "Mark as not watched" : "Mark as watched"
    readonly property bool hovered: hover.hovered
    readonly property bool pressed: tap.pressed
    // The row, or one of its controls, has the keyboard.
    readonly property bool keyboardHere: activeFocus || markButton.activeFocus
                                         || (playSlot.item !== null && playSlot.item.hasKeyboard)
                                         || (actionSlot.item !== null && actionSlot.item.activeFocus)
                                         || (problemSlot.item !== null && problemSlot.item.retryHasKeyboard)
                                         || more.hasKeyboard
    readonly property bool showMore: menu !== null && menu !== undefined && menu.length > 0
    readonly property real band: 58        // the height of the row without a problem line
    // The line under the title: the running time, unless the trailing words already say it (an
    // unwatched row), then what the episode is about.
    readonly property bool trailShowsTime: mode === "unwatched" && trailingText.text !== "" && trailingText.text === subWords
    readonly property string lineWords: [trailShowsTime ? "" : subWords, description]
                                        .filter(function(w) { return w !== "" }).join(" · ")

    function pressRow() {
        if (mode === "missing") {
            if (action !== "" && !actionBusy) actionPressed()
        } else if (canPlay && !playBusy) {
            playPressed()
        }
    }
    function pressMark() {
        if (hasMark && !markBusy) markPressed()
    }

    implicitWidth: 800
    implicitHeight: problem !== "" ? band + 24 : band
    opacity: dimmed ? 0.45 : 1
    Behavior on opacity { NumberAnimation { duration: Tokens.dState; easing.type: Tokens.ease } }

    activeFocusOnTab: true
    Accessible.role: Accessible.ListItem
    Accessible.name: (label !== "" ? label : title) + ", " + (mode === "progress" ? [percentWords, leftWords].filter(function(w) { return w !== "" }).join(", ") : trailingWords)
    Accessible.description: problem
    Accessible.onPressAction: pressRow()
    Keys.onReturnPressed: pressRow()
    Keys.onEnterPressed: pressRow()
    Keys.onSpacePressed: pressMark()
    Keys.onUpPressed: function(event) {
        // At the end of the list the key goes on to what holds the list.
        event.accepted = root.above !== null
        if (root.above !== null) root.above.forceActiveFocus(Qt.TabFocusReason)
    }
    Keys.onDownPressed: function(event) {
        // At the end of the list the key goes on to what holds the list.
        event.accepted = root.below !== null
        if (root.below !== null) root.below.forceActiveFocus(Qt.TabFocusReason)
    }
    Keys.onPressed: function(event) {
        if (event.key === Qt.Key_M && root.showMore) {
            more.openMenu(root)
            event.accepted = true
        }
    }

    Loader {   // part-way: faint blue wash from the left
        active: root.mode === "progress"
        anchors.fill: parent
        sourceComponent: Rectangle {
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: Qt.rgba(0.04, 0.52, 1.0, 0.15) }
                GradientStop { position: 0.5; color: Qt.rgba(0.04, 0.52, 1.0, 0.045) }
                GradientStop { position: 1.0; color: Qt.rgba(0.04, 0.52, 1.0, 0.02) }
            }
        }
    }
    Rectangle {   // hover and press
        anchors.fill: parent; anchors.leftMargin: 6; anchors.rightMargin: 6; anchors.topMargin: 3; anchors.bottomMargin: 3
        radius: Tokens.rControl
        color: root.pressed ? Qt.rgba(1, 1, 1, 0.09) : root.hovered ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(1, 1, 1, 0.0)
        Behavior on color { ColorAnimation { duration: Tokens.dHover; easing.type: Tokens.ease } }
    }
    Loader {   // keyboard focus ring
        active: root.activeFocus
        anchors.fill: parent; anchors.leftMargin: 4; anchors.rightMargin: 4; anchors.topMargin: 1; anchors.bottomMargin: 1
        sourceComponent: Rectangle {
            objectName: "episodeFocusRing"
            radius: Tokens.rControl + 2
            color: "transparent"; border.width: 2; border.color: Qt.rgba(0.04, 0.52, 1.0, 0.6)
        }
    }
    Loader {   // part-way: blue edge mark
        active: root.mode === "progress"
        x: 1; y: 9
        sourceComponent: Rectangle {
            objectName: "episodeEdge"
            width: 3; height: root.band - 18; radius: 1.5; color: Tokens.accent
        }
    }
    Rectangle {
        visible: !root.last
        x: 180; width: parent.width - 180 - 18; height: 1; anchors.bottom: parent.bottom; color: Tokens.hairline
    }

    // ── the mark: a button of its own ──
    Item {
        id: markButton
        objectName: "episodeMark"
        x: 16; y: Math.round((root.band - height) / 2); width: 30; height: 30
        visible: root.hasMark
        activeFocusOnTab: false            // the row's Space presses it
        Accessible.role: Accessible.Button
        Accessible.name: root.markWords
        Accessible.description: root.label
        Accessible.onPressAction: root.pressMark()
        Keys.onReturnPressed: root.pressMark()
        Keys.onEnterPressed: root.pressMark()
        Keys.onSpacePressed: root.pressMark()
        Rectangle {   // a soft disc on hover; the mark itself only changes when the server answers
            anchors.fill: parent; radius: width / 2
            color: markHover.hovered && !root.markBusy ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(1, 1, 1, 0.0)
            Behavior on color { ColorAnimation { duration: Tokens.dHover; easing.type: Tokens.ease } }
        }
        Rectangle {
            visible: markButton.activeFocus
            anchors.fill: parent; anchors.margins: -1; radius: width / 2
            color: "transparent"; border.width: 2; border.color: Qt.rgba(0.04, 0.52, 1.0, 0.7)
        }
        Item {
            anchors.centerIn: parent; width: 22; height: 22
            Loader {
                active: root.mode === "watched" && !root.markBusy
                anchors.fill: parent
                sourceComponent: Rectangle {
                    objectName: "episodeMarkWatched"
                    radius: 11; color: Tokens.green
                    Icon { anchors.centerIn: parent; name: "check"; size: 14; strokeWidth: 3.0; color: "#04260E" }
                }
            }
            Loader {
                active: root.mode === "progress" && !root.markBusy
                sourceComponent: ProgressRing {
                    objectName: "episodeMarkProgress"
                    size: 22; thickness: 3.2; value: root.progress; trackColor: Qt.rgba(1, 1, 1, 0.24)
                }
            }
            Rectangle {
                objectName: "episodeMarkUnwatched"
                visible: root.mode === "unwatched" && !root.markBusy
                anchors.fill: parent; radius: 11; color: "transparent"; border.width: 1.6; border.color: Qt.rgba(1, 1, 1, 0.36)
            }
            Loader {
                active: root.markBusy
                anchors.centerIn: parent
                sourceComponent: Spinner {
                    objectName: "episodeMarkBusy"
                    size: 16; color: Tokens.text2
                }
            }
        }
        HoverHandler { id: markHover; cursorShape: root.markBusy ? Qt.ArrowCursor : Qt.PointingHandCursor }
        // Always on, even while busy, so that a press on a busy mark is not taken by the row.
        TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: root.pressMark() }
    }
    Loader {   // not in the library yet: a dashed ring, not a button
        active: root.mode === "missing"
        x: 20; y: Math.round((root.band - 22) / 2)
        sourceComponent: Shape {
            objectName: "episodeMarkMissing"
            width: 22; height: 22
            Component.onCompleted: if (Shape.CurveRenderer !== undefined) preferredRendererType = Shape.CurveRenderer
            ShapePath {
                strokeColor: Qt.rgba(1, 1, 1, 0.32); strokeWidth: 1.6; fillColor: "transparent"
                strokeStyle: ShapePath.DashLine; dashPattern: [2, 2.2]; capStyle: ShapePath.FlatCap
                PathAngleArc { centerX: 11; centerY: 11; radiusX: 10.2; radiusY: 10.2; startAngle: 0; sweepAngle: 360 }
            }
        }
    }
    Txt {
        objectName: "episodeNumber"
        x: 50; y: Math.round((root.band - height) / 2); width: 24; horizontalAlignment: Text.AlignHCenter
        text: root.number > 0 ? String(root.number) : ""; font.pixelSize: Tokens.fsBody; font.weight: Font.Medium
        elide: Text.ElideNone
        color: root.mode === "progress" ? Tokens.text : Tokens.text3
    }
    // ── still ──
    Item {
        x: 84; y: Math.round((root.band - height) / 2); width: 80; height: 45
        Art {
            objectName: "episodeStill"
            anchors.fill: parent; radius: 6
            source: root.stillUrl; title: root.title; decodeWidth: 160
            opacity: root.mode === "missing" ? 0.20 : root.mode === "watched" ? 0.60 : 1
        }
        Rectangle { anchors.fill: parent; radius: 6; color: "transparent"; border.width: 1; border.color: Qt.rgba(1, 1, 1, root.mode === "missing" ? 0.16 : 0.13) }
        Loader {
            active: root.mode === "missing"
            anchors.centerIn: parent
            sourceComponent: Icon { name: "download"; size: 16; color: Qt.rgba(1, 1, 1, 0.60) }
        }
    }
    // ── words: cut short before the trailing part, never drawn over it ──
    Column {
        id: words
        x: 180; y: Math.round((root.band - height) / 2); spacing: 3
        width: Math.max(0, trail.x - 180 - 20)
        Txt {
            objectName: "episodeTitle"
            width: parent.width
            text: root.title; font.pixelSize: Tokens.fsBody
            font.weight: root.mode === "progress" ? Font.DemiBold : Font.Medium
            color: root.mode === "missing" ? Tokens.text3 : root.mode === "watched" ? Tokens.text2 : Tokens.text
        }
        Txt {
            objectName: "episodeSub"
            visible: text !== ""
            width: parent.width
            text: root.lineWords; font.pixelSize: Tokens.fsSmall
            maximumLineCount: 1
            color: root.mode === "missing" ? Tokens.text4 : Tokens.text3
        }
    }
    // ── what went wrong with this row, and Try again when trying again is safe ──
    // "Try again" is a Tab stop. Pressed from the keyboard, it clears the problem at once; the
    // line and its button are then only hidden while the button keeps the keyboard, so the
    // keyboard stays in the row (its keys still work) and is still on the button if the try
    // fails again. Taking the button away would throw the keyboard out of the row.
    Loader {
        id: problemSlot
        property bool held: false          // "Try again" has the keyboard
        active: root.problem !== "" || held
        visible: root.problem !== ""
        x: 180; y: root.band - 6
        sourceComponent: Item {
            objectName: "episodeProblemLine"
            readonly property bool retryHasKeyboard: retrySlot.item !== null && retrySlot.item.activeFocus
            height: 26
            width: Math.max(0, root.width - 180 - 18)
            Txt {
                id: problemText
                objectName: "episodeProblem"
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, parent.width - (retrySlot.item !== null && retrySlot.visible ? retrySlot.item.width + 10 : 0))
                text: root.problem; font.pixelSize: Tokens.fsSmall; color: Tokens.redText
            }
            Loader {
                id: retrySlot
                active: root.canRetry || problemSlot.held
                visible: root.canRetry
                x: Math.ceil(problemText.width) + 10; anchors.verticalCenter: parent.verticalCenter
                sourceComponent: Btn {
                    objectName: "episodeTryAgain"
                    size: "small"; variant: "quiet"; text: "Try again"
                    onActiveFocusChanged: problemSlot.held = activeFocus
                    onClicked: root.retryPressed()
                }
            }
        }
    }
    // ── trailing: what state it is in, in words and numbers, and the one thing you can do ──
    Row {
        id: trail
        objectName: "episodeTrailing"
        anchors.right: moreSlot.left; anchors.rightMargin: 6
        y: Math.round((root.band - height) / 2)
        spacing: 14
        Loader {   // part-way: the bar, then how far in as a number, then how long is left
            active: root.mode === "progress"
            visible: active
            anchors.verticalCenter: parent.verticalCenter
            sourceComponent: Row {
                spacing: 14                    // the trailing row's own spacing
                ProgressBar {
                    objectName: "episodeBar"
                    anchors.verticalCenter: parent.verticalCenter
                    width: 168; height: 5; value: root.progress; trackColor: Qt.rgba(1, 1, 1, 0.20)
                }
                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 7
                    Txt { objectName: "episodePercent"; text: root.percentWords; font.pixelSize: Tokens.fsControl; font.weight: Font.DemiBold; color: Tokens.accentInk; elide: Text.ElideNone }
                    Txt { visible: root.percentWords !== "" && root.leftWords !== ""; text: "·"; font.pixelSize: Tokens.fsControl; color: Tokens.text3; elide: Text.ElideNone }
                    Txt { objectName: "episodeLeft"; text: root.leftWords; font.pixelSize: Tokens.fsControl; font.weight: Font.DemiBold; elide: Text.ElideNone }
                }
            }
        }
        Row {
            visible: root.mode !== "progress" && trailingText.text !== ""
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6
            Loader {
                active: root.tone === "busy"
                visible: active
                anchors.verticalCenter: parent.verticalCenter
                sourceComponent: Spinner { size: 12; color: Tokens.text2 }
            }
            Txt {
                id: trailingText
                objectName: "episodeTrailingWords"
                anchors.verticalCenter: parent.verticalCenter
                text: root.trailingWords !== "" ? root.trailingWords
                    : root.mode === "watched" ? "Watched" : root.mode === "missing" ? "Not in your library yet" : ""
                font.pixelSize: Tokens.fsControl; elide: Text.ElideNone
                color: root.tone === "good" ? Tokens.green : root.tone === "attention" ? Tokens.orange : root.tone === "bad" ? Tokens.redText
                     : root.mode === "missing" ? Tokens.text3 : Tokens.text2
            }
        }
        // Built while it is shown, and kept while its request is out.
        Loader {
            id: actionSlot
            readonly property bool wanted: root.mode === "missing" && root.action !== ""
            active: wanted || root.actionBusy
            visible: wanted
            anchors.verticalCenter: parent.verticalCenter
            sourceComponent: Btn {
                objectName: "episodeAction"
                size: "small"; text: root.actionWords
                icon: root.action === "get" ? "download" : root.action === "search-again" || root.action === "try-again" ? "refresh" : ""
                busy: root.actionBusy
                activeFocusOnTab: false        // the row's Return presses it
                Accessible.description: root.label
                onClicked: if (!root.actionBusy) root.actionPressed()
            }
        }
        Loader {
            id: playSlot
            readonly property bool wanted: root.mode !== "missing" && root.canPlay
            active: wanted || root.playBusy
            visible: wanted
            anchors.verticalCenter: parent.verticalCenter
            sourceComponent: Item {
                readonly property bool hasKeyboard: playButton.activeFocus
                width: 28; height: 28
                IconBtn {
                    id: playButton
                    objectName: "episodePlay"
                    anchors.fill: parent
                    icon: "play"; size: 28; iconSize: 14; tabStop: false   // the row's Return presses it
                    label: "Play"
                    Accessible.description: root.label
                    variant: root.mode === "progress" ? "filled" : "quiet"
                    // While busy the button keeps its press, so the row under it does not play too.
                    color: root.playBusy ? "transparent" : root.mode === "progress" ? Tokens.text : Tokens.text2
                    onClicked: if (!root.playBusy) root.playPressed()
                }
                Loader {
                    active: root.playBusy
                    anchors.centerIn: parent
                    sourceComponent: Spinner {
                        objectName: "episodePlayBusy"
                        size: 14; color: Tokens.text2
                    }
                }
            }
        }
    }
    // ── the "…" menu: shown while the pointer is over the row or the keyboard is in it ──
    // Its slot is kept on every row, with a menu or not, so that the trailing parts line up.
    Item {
        id: moreSlot
        anchors.right: parent.right; anchors.rightMargin: 12
        y: Math.round((root.band - height) / 2)
        width: 28; height: 28
        MoreMenu {
            id: more
            objectName: "episodeMore"
            anchors.fill: parent
            visible: root.showMore && (root.hovered || root.keyboardHere || menuShowing)
            items: root.showMore ? root.menu : []
            tabStop: false                 // the row's M opens it
            label: root.label !== "" ? "More for " + root.label : "More"
            onPicked: function(id) { root.menuPicked(id) }
        }
    }

    HoverHandler { id: hover }
    TapHandler { id: tap; gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: root.pressRow() }
}
