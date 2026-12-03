import QtQuick
import QtQuick.Controls
import ".."

// One programme of Live TV in the Glasshouse look: its picture as a tile and behind the toolbar,
// its state and times, its title, second line, badges and description, and ONE thing to press,
// "Watch" (or, where it cannot play, one line that says why, with what can be done). Under it:
// "Choose a picture" when the add-on offers two or more, "About this" at the right, and folded at
// the foot "Details for fixing problems". The frame's Back is the only Back; there is no Refresh.
//
// The store reads the programme and holds what is known; the words come from LiveText; the page
// puts the parts together and opens the player. What the card knew shows at once while the
// programme is read, "Watch" waiting. A programme whose key has run out on the server says "This
// has moved on." with "Back to Live TV".
//
// What it is handed (its own names, from Live TV's card or play button, and from the player when
// the player puts this page in its own place):
//   stackView, providerId, itemKey, card (the card's plain copy), addon (the add-on's copy),
//   listStore (Live TV's store, or null), given ({ data } or { error } already read, or nothing)
// What it opens: the player, on its stack, with exactly the player's names; and, through the frame,
// the add-on's page of this copy of the add-on ("Connect <name>…"). The player calls readAgain() when it comes back here.
//
// The keyboard: the page takes it when it becomes the page on top, and gives it to the control
// that had it last, else "Watch", else the line's button, else the fold. Tab goes from "Watch" (or
// the line's button) to each picture and to the fold. The frame keeps the page when another place
// is shown and leaves the keyboard where it was: as the page goes out of sight with the keyboard on
// one of its controls, the page holds it itself and takes every key but Tab, so no key acts on a
// control nobody sees; back in sight, the control that had it has it again.
FocusScope {
    id: root
    objectName: "liveDetailsView"              // the frame lights the sidebar by it

    // ---- what opened the page ----
    property var stackView: null
    property string providerId: ""
    property string itemKey: ""
    property var card: ({})
    property var addon: ({})
    property var listStore: null
    property var given: undefined
    // What the page opens. A test may put a stand-in here.
    property var playerPage: Qt.resolvedUrl("LivePlayerPage.qml")

    // ---- what the frame reads ----
    readonly property bool seeThrough: true
    readonly property string pageTitle: "Live TV"
    readonly property real toolbarTint: 0.22
    // The programme's picture, drawn by the frame behind the toolbar.
    readonly property string backdropSource: programme.picture
    // The frame that holds this page's stack, or null (a test).
    readonly property var frame: stackView && stackView.frame !== undefined ? stackView.frame : null

    // ---- the store and the words ----
    readonly property bool windowShown: Window.visibility !== Window.Hidden && Window.visibility !== Window.Minimized
    readonly property bool active: visible && windowShown && typeof apiClient !== "undefined" && apiClient !== null
                                   && String(apiClient.authToken || "") !== ""
    readonly property alias store: programme
    readonly property alias text: liveWords
    LiveText { id: liveWords }
    ProgrammeStore {
        id: programme
        text: liveWords
        active: root.active
        providerId: root.providerId
        itemKey: root.itemKey
        card: root.card || ({})
        addon: root.addon || ({})
        listStore: root.listStore || null
    }
    Component.onCompleted: programme.start(root.given)
    Component.onDestruction: programme.cancel()

    // The player hands the page back: what it shows is read again, once.
    function readAgain() {
        return programme.readAgain()
    }

    // ---- the measures (the drawing's 32 margin, 16 in a narrow window) ----
    readonly property int margin: width < 868 ? 16 : Tokens.margin
    readonly property int contentW: Math.max(0, width - 2 * margin)
    // A body narrower than 1000 puts "About this" under the fold, full width.
    readonly property bool wide: contentW >= 1000
    readonly property int leftW: wide ? 744 : contentW

    // ---- opening ----

    // "Watch" or a picture row, once the store says it may play: the player, with exactly its names.
    function openPlayer(h) {
        if (!stackView) {
            return
        }
        var end = h.listedEnd
        stackView.push(playerPage, { stackView: stackView, providerId: h.providerId, itemKey: h.itemKey,
                                     streamOptionKey: h.streamOptionKey, title: h.title,
                                     listedEnd: typeof end === "number" && isFinite(end) ? end : null,
                                     provider: h.provider, programme: h.programme })
    }
    Connections {
        target: programme
        function onOpened(kind, handOver) {
            if (kind === "player") {
                root.openPlayer(handOver)
            }
        }
    }
    function watch() {
        if (programme.pictures.length > 0) {
            programme.watch(programme.pictures[0].key)
        }
    }
    // The line's button, by what its words say it does.
    function lineAct(action) {
        if (action === "check") {
            programme.readAgain()
        } else if (action === "connect") {
            // The add-on's page of this very copy, when the copy is known.
            var id = root.addon && root.addon.extensionId ? String(root.addon.extensionId) : ""
            var instance = root.addon && root.addon.instanceId ? String(root.addon.instanceId) : ""
            if (id !== "" && frame !== null && typeof frame.openAddon === "function") {
                if (instance !== "") {
                    frame.openAddon(id, instance)
                } else {
                    frame.openAddon(id)
                }
            }
        }
    }
    // "Back to Live TV": back to Live TV's page in this stack, else one page back.
    function backToLive() {
        if (!stackView) {
            return
        }
        var live = stackView.find(function(item) { return item.objectName === "liveView" })
        if (live !== null && live !== undefined) {
            stackView.pop(live)
        } else {
            stackView.pop()
        }
    }

    // ---- the keyboard ----
    // The control that had the keyboard last: "watch", "line", "picture:<place>", "fold" or "".
    property string focusName: ""
    function keyboardIn(item) {
        var window = root.Window ? root.Window.window : null
        for (var at = window ? window.activeFocusItem : null; at !== null && at !== undefined; at = at.parent) {
            if (at === item) {
                return true
            }
        }
        return false
    }
    // The page is really in sight: in a shown window, and it and every part above it up to the
    // window's own are visible. A page under a stack that was hidden is not, though it is the
    // page on top of that stack.
    function inSight() {
        var window = root.Window ? root.Window.window : null
        if (!window || !windowShown || !root.visible) {
            return false
        }
        for (var at = root; at !== null && at !== undefined; at = at.parent) {
            if (!at.visible) {
                return false
            }
            if (at === window.contentItem) {
                return true
            }
        }
        return false
    }
    function shownNow(item) {
        for (var at = item; at !== null && at !== undefined && at !== root; at = at.parent) {
            if (!at.visible || !at.enabled) {
                return false
            }
        }
        return item !== null && item !== undefined
    }
    function controlOf(name) {
        if (name === "watch") {
            return header.watchButton
        }
        if (name === "line") {
            return header.lineButton
        }
        if (name === "fold") {
            return fold.toggleItem
        }
        if (name.indexOf("picture:") === 0) {
            return pictureList.rowAt(Number(name.slice(8)))
        }
        if (name === "back") {
            return movedOnSlot.item ? movedOnSlot.item.buttonItem : null
        }
        return null
    }
    // The keyboard to the control that had it, else "Watch", else the line's button, else the fold
    // (or, once moved on, "Back to Live TV").
    function giveKeyboard() {
        if (!inSight()) {
            return
        }
        var names = [focusName, "watch", "line", "fold", "back"]
        for (var i = 0; i < names.length; ++i) {
            var control = names[i] !== "" ? controlOf(names[i]) : null
            if (control !== null && shownNow(control)) {
                control.forceActiveFocus()
                return
            }
        }
    }
    function noteKeyboard(item) {
        if (item === header.watchButton) {
            focusName = "watch"
        } else if (item === header.lineButton) {
            focusName = "line"
        } else if (item === fold.toggleItem) {
            focusName = "fold"
        }
    }
    // Given the keyboard with no child holding it (a control that had it was hidden): handed on.
    onActiveFocusChanged: if (activeFocus) Qt.callLater(root.handOnFromScope)
    function handOnFromScope() {
        var window = root.Window ? root.Window.window : null
        if (window && window.activeFocusItem === root) {
            giveKeyboard()
        }
    }
    // A control that had the keyboard and is no longer shown (Watch giving way to a line, a line's
    // button going): the keyboard goes on to what stands now.
    function keepKeyboard() {
        var window = root.Window ? root.Window.window : null
        var item = window ? window.activeFocusItem : null
        if (item === null || !keyboardIn(root)) {
            return
        }
        if (item === root || !shownNow(item)) {
            giveKeyboard()
        }
    }
    Connections {
        target: programme
        function onSlotChanged() { Qt.callLater(root.keepKeyboard) }
        function onStateChanged() { Qt.callLater(root.keepKeyboard) }
        function onCanWatchChanged() { Qt.callLater(root.keepKeyboard) }
        function onLineChanged() { Qt.callLater(root.keepKeyboard) }
    }
    // The page on top, when it opens and again after the player: the keyboard comes here.
    // Out of sight (the place was left while a page over this one closed) it takes nothing: an
    // item that is hidden keeps the keyboard, and a key pressed then would reach "Watch".
    StackView.onActivated: Qt.callLater(root.takeKeyboard)
    function takeKeyboard() {
        if (root.StackView.status !== StackView.Active || !inSight()) {
            return
        }
        var window = root.Window ? root.Window.window : null
        if (!keyboardIn(root) || (window && window.activeFocusItem === root)) {
            if (!root.activeFocus) {
                root.forceActiveFocus()
            }
            giveKeyboard()
        }
    }
    // Back in sight as the page on top, with the keyboard on no control that is shown (on
    // nothing, on a hidden part, or waiting on a part that holds this page, as the frame leaves
    // it): it comes here.
    onVisibleChanged: {
        if (visible) {
            Qt.callLater(root.takeKeyboardBack)
        } else {
            parkKeyboard()
        }
    }
    // Out of sight with the keyboard on a control: each control in the way lets go, up to the page,
    // which then takes every key but Tab. The control is known by its name (focusName), so the
    // keyboard goes back to it when the page is in sight again.
    function parkKeyboard() {
        var window = root.Window ? root.Window.window : null
        if (!window || !keyboardIn(root) || window.activeFocusItem === root) {
            return
        }
        if (root.StackView.view !== null && root.StackView.status !== StackView.Active) {
            return                              // covered: the page over it holds the keyboard
        }
        for (var step = 0; step < 32 && window.activeFocusItem !== root && keyboardIn(root); ++step) {
            window.activeFocusItem.focus = false
        }
    }
    Keys.onPressed: function(event) {
        if (!root.visible && event.key !== Qt.Key_Tab && event.key !== Qt.Key_Backtab) {
            event.accepted = true
        }
    }
    function takeKeyboardBack() {
        var window = root.Window ? root.Window.window : null
        var item = window ? window.activeFocusItem : null
        var waiting = item === null || item === undefined || !item.visible
        for (var at = root; !waiting && at !== null && at !== undefined; at = at.parent) {
            waiting = at === item
        }
        if (waiting || keyboardIn(root)) {
            takeKeyboard()
        }
    }
    // The keyboard moved to a part out of sight: scrolled into sight. Its control is noted.
    Connections {
        target: root !== null && root.visible && root.Window ? root.Window.window : null
        function onActiveFocusItemChanged() {
            if (root === null) {
                return
            }
            var window = root.Window ? root.Window.window : null
            var item = window ? window.activeFocusItem : null
            if (item === null || item === undefined) {
                return
            }
            root.noteKeyboard(item)
            root.reveal(item)
        }
    }
    function reveal(item) {
        var inner = flick.contentItem
        var up = item
        while (up !== null && up !== undefined && up !== inner) {
            up = up.parent
        }
        if (up !== inner) {
            return
        }
        var top = item.mapToItem(inner, 0, 0).y
        var y = flick.contentY
        if (top + item.height > y + flick.height) {
            y = top + item.height - flick.height + 16
        }
        if (top < y) {
            y = top - 16
        }
        flick.contentY = Math.max(0, Math.min(Math.max(0, flick.contentHeight - flick.height), y))
    }

    // ---- the page ----

    readonly property bool movedOn: programme.state === "movedOn"
    // "Choose a picture", the fold and "About this" wait for the answer.
    readonly property bool lowShown: programme.state === "shown" || programme.state === "failed"

    Flickable {
        id: flick
        objectName: "programmeScroller"
        anchors.fill: parent
        contentWidth: width
        contentHeight: body.y + body.height + 40
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        Item {
            id: body
            x: root.margin
            y: 24
            width: root.contentW
            height: root.movedOn ? movedOnSlot.height
                  : !root.lowShown ? header.height
                  : Math.max(low.y + low.height, about.visible ? about.y + about.height : 0)

            ProgrammeHeader {
                id: header
                visible: !root.movedOn
                width: body.width
                store: programme
                words: liveWords
                onWatchAsked: root.watch()
                onLineAsked: function(action) { root.lineAct(action) }
            }

            // Under the picture: "Choose a picture" (two or more), then the fold.
            Column {
                id: low
                visible: root.lowShown
                // Where the drawing has it, or under a header that runs long.
                y: Math.max(268, header.height + 40)
                width: root.leftW
                spacing: 0
                PictureList {
                    id: pictureList
                    objectName: "programmePictures"
                    visible: programme.canWatch && programme.pictures.length >= 2
                    width: parent.width
                    words: liveWords
                    pictures: programme.pictures
                    busyKey: programme.watchBusy
                    onChosen: function(key) { programme.watch(key) }
                    onKeyboardTaken: function(place) { root.focusName = "picture:" + place }
                }
                Item { visible: pictureList.visible; width: 1; height: visible ? 16 : 0 }
                LiveFold {
                    id: fold
                    objectName: "programmeFoldPart"
                    width: parent.width
                    words: liveWords
                    rows: programme.foldRows
                }
            }

            // "About this": at the right, or under the fold in a narrow body.
            Column {
                id: about
                objectName: "programmeAbout"
                visible: root.lowShown && programme.facts.length > 0
                x: root.wide ? root.leftW + 32 : 0
                y: root.wide ? low.y : low.y + low.height + 24
                width: root.wide ? Math.max(0, body.width - root.leftW - 32) : body.width
                spacing: 0
                Item {
                    width: parent.width; height: 32
                    SectionHeader {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width
                        small: true
                        title: liveWords.aboutWords
                    }
                }
                Item { width: 1; height: 4 }
                Group {
                    width: parent.width
                    Repeater {
                        model: programme.facts
                        Item {
                            id: fact
                            required property var modelData
                            required property int index
                            objectName: "programmeFact"
                            width: about.width
                            // One line in 40; a value that runs long takes a second line.
                            height: Math.max(40, Math.ceil(factValue.height) + 20)
                            Accessible.role: Accessible.StaticText
                            Accessible.name: String(modelData.label) + ", " + String(modelData.value)
                            Txt {
                                id: factLabel
                                objectName: "programmeFactLabel"
                                x: 18; anchors.top: factValue.top
                                width: Math.min(Math.ceil(implicitWidth), Math.round(fact.width * 0.4))
                                text: String(fact.modelData.label)
                                font.pixelSize: Tokens.fsControl; color: Tokens.text2
                            }
                            // Up to two lines, then cut; the row's name carries it whole.
                            Txt {
                                id: factValue
                                objectName: "programmeFactValue"
                                anchors.right: parent.right; anchors.rightMargin: 18; anchors.verticalCenter: parent.verticalCenter
                                width: Math.min(Math.ceil(implicitWidth), Math.max(0, fact.width - factLabel.width - 18 - 18 - 16))
                                wrapMode: Text.Wrap
                                maximumLineCount: 2
                                horizontalAlignment: Text.AlignRight
                                text: String(fact.modelData.value)
                                font.pixelSize: Tokens.fsControl; font.weight: Font.DemiBold; color: Tokens.text
                            }
                            Rectangle {
                                visible: fact.index < programme.facts.length - 1
                                x: 18; width: parent.width - 36; height: 1
                                anchors.bottom: parent.bottom
                                color: Tokens.hairline
                            }
                        }
                    }
                }
            }

            // The programme has moved on: one calm panel in the page's place.
            Loader {
                id: movedOnSlot
                active: root.movedOn
                visible: active
                width: body.width
                height: item ? item.height : 0
                sourceComponent: Item {
                    width: body.width
                    height: movedOnPanel.height
                    readonly property alias buttonItem: movedOnPanel.buttonItem
                    LivePanel {
                        id: movedOnPanel
                        objectName: "programmeMovedOn"
                        x: Math.round((parent.width - width) / 2)
                        width: Math.min(520, parent.width)
                        kind: "movedOn"
                        text: liveWords.movedOnWords
                        button: liveWords.backToLiveWords
                        buttonName: "programmeBackToLive"
                        onClicked: root.backToLive()
                    }
                }
                onLoaded: Qt.callLater(root.handOnAfterMove)
            }
        }
    }
    // Moved on while the keyboard was on the page: "Back to Live TV" takes it.
    function handOnAfterMove() {
        if (root.StackView.status === StackView.Active && inSight() && (keyboardIn(root) || !root.Window.window
                                                           || root.Window.window.activeFocusItem === null)) {
            giveKeyboard()
        }
    }
}
