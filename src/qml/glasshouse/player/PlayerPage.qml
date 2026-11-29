import QtQuick
import ".."

// The video player of the Glasshouse look. A film covers the window: the picture, soft scrims,
// the top (Back, the title, "Technical details") and one floating bar. Skip and the next-episode
// card sit bottom right and stay when the controls hide. The page only puts the parts together
// and decides what shows when; the player's logic is PlayerCore's, the words are PlayerText's.
//
// The drop-in contract (the frame, its tests and the scripted runner count on it): the root is
// "playerView", it takes `stackView`, Back pops it, and Component.onDestruction ends the playback
// whatever happened. It offers none of the frame's toolbar hooks.
//
// In:  stackView, surfaceComponent (a test's surface; without one PlayerSurface.qml is loaded).
// Out: core, words, nowPlaying, automation, surface (the parts); controlsVisible, pointerHidden,
//      discShown, discWords, stallShown, menuOpen, techOpen, fullScreen, narrow, failureSentence,
//      copiedBy, skipShown, cardShown, volumeOpen, volumeTop (both the bar's word), techCrowded,
//      stateRoom (the width the state panel is centred in), nextHiddenFor (the playback whose
//      card the person hid); the page's timers (hideTimer,
//      stallTimer, clickTimer, copiedTimer) and their intervals (hideMs, stallMs, clickMs,
//      copiedMs, fadeMs), which a test moves by hand.
//
// The keyboard: with the controls hidden it is the page's, or stays on Skip or the card, which
// stay on screen; no hidden control takes a key. Every key wakes the controls. While the menu is
// open none of the page's keys acts.
Item {
    id: root
    objectName: "playerView"

    property var stackView: null
    property Component surfaceComponent: null

    // ---- the parts ----
    readonly property alias core: logic
    readonly property alias words: playerWords
    readonly property alias nowPlaying: now
    readonly property alias automation: runner
    readonly property var surface: surfaceLoader.item

    // ---- how long things take ----
    property int hideMs: 2400
    property int stallMs: 600
    property int copiedMs: 2000
    property int fadeMs: 180
    // How long a click on the picture can still become a double click, and be undone.
    property int clickMs: Qt.styleHints.mouseDoubleClickInterval

    // ---- where things stand (as M9Player draws them) ----
    readonly property bool narrow: width < 1100
    readonly property int side: narrow ? 16 : 32
    readonly property real barW: Math.max(0, Math.min(width - side * 2, 1120))
    readonly property real barX: Math.round((width - barW) / 2)
    readonly property real barY: height - 24 - 100
    readonly property real rightEdge: barX + barW
    readonly property real topY: 16
    readonly property real techY: topY + 40 + 16

    // ---- what the page is doing ----
    readonly property string busy: logic.busy
    readonly property string ended: logic.ended
    readonly property bool pictureStalled: logic.stalled
    property bool stallShown: false
    readonly property bool discShown: busy !== "" || stallShown
    readonly property string discWords: busy !== "" ? playerWords.busyWords(busy, logic.busyTarget) : ""
    // Where the bar shows the film: a seek's target while the clock has not caught up with it.
    readonly property real shownPlace: logic.shownTarget >= 0 ? logic.shownTarget : playerController.position

    // ---- the controls ----
    // The timer's word: false once the controls hide. hideDue: the timer ran out while only the
    // pointer resting on the bar or the top held them.
    property bool controlsShown: true
    property bool hideDue: false
    readonly property bool holdControls: heldByState || bar.resting || topHover.hovered
    // What holds the controls but the pointer resting on the bar or the top. The keyboard on a
    // control holds nothing.
    readonly property bool heldByState: playerController.paused || bar.held || menuOpen || techOpen
                                        || busy !== "" || ended !== "" || stallShown
    readonly property bool controlsVisible: controlsShown || holdControls
    readonly property bool pointerHidden: !controlsVisible
    readonly property bool barShown: controlsVisible && ended === ""
    property bool menuOpen: false
    property bool techOpen: false
    property var menuCameFrom: null
    property var techCameFrom: null
    // Skip and the card stand above the volume panel while it is open: the bar says when that is
    // and where the panel's top lies.
    readonly property bool volumeOpen: bar.volumeOpen
    readonly property real volumeTop: barY + bar.volumePanelTop
    readonly property bool fullScreen: root.Window.window !== null && root.Window.visibility === Window.FullScreen
    // The window the page itself put in full screen, and how it was before.
    property var madeFullScreen: null
    property int visibilityBefore: Window.Windowed

    // ---- what lies over the picture ----
    readonly property bool skipWanted: ended === "" && playerController.activeSkipLabel !== ""
    readonly property bool liveNextShown: ended === "" && playerController.upNextPromptVisible
    readonly property bool endNextShown: ended === "finished" && logic.nextOffered(logic.nextAtEnd)
    // nothing-lost-1: the playback for which the person hid a card with no countdown ("Hide").
    // The logic is told nothing; a new playback, or the end of this one, shows the card again.
    property string nextHiddenFor: ""
    readonly property bool liveNextHidden: nextHiddenFor !== "" && nextHiddenFor === playerController.sessionId
    readonly property bool cardWanted: (liveNextShown && !liveNextHidden) || endNextShown
    // Skip and the card make way while the menu is open, and for "Technical details" when it
    // would have less than its least height above them.
    readonly property bool skipShown: skipWanted && !menuOpen && !techCrowded
    readonly property bool cardShown: cardWanted && !menuOpen && !techCrowded
    property int countFrom: -1                  // where the next episode's countdown began
    // The failure's sentence, taken when the failure begins: a later poll empties the logic's text.
    property string failureSentence: ""
    property string copiedBy: ""                // "tech" or "failure": that part says "Copied"

    // Skip and the card stand above the bar's place whether the controls show or not, so that
    // nothing moves when the pointer wakes them; above the volume panel while it is open; near the
    // foot of the window once the film is over, when there is no bar.
    readonly property real restBase: ended !== "" ? height - 24 : barY - 16
    readonly property real bottomBase: ended === "" && volumeOpen ? volumeTop - 12 : restBase
    readonly property real skipTop: bottomBase - skip.height
    readonly property real cardTop: (skipWanted ? skipTop - 12 : bottomBase) - (cardLoader.item ? cardLoader.item.height : 0)
    // pp-2: where Skip and the card stand without the lift for the volume panel. The technical
    // panel's room is worked out from these, so a hover does not take them away; while lifted
    // they lie over the panel's foot.
    readonly property real restSkipTop: restBase - skip.height
    readonly property real restCardTop: (skipWanted ? restSkipTop - 12 : restBase) - (cardLoader.item ? cardLoader.item.height : 0)
    // The technical panel stops 16 above whatever lies under it at the right.
    readonly property real techBase: barShown ? barY : height - 8
    readonly property real partsTop: Math.min(techBase, skipWanted ? restSkipTop : techBase, cardWanted ? restCardTop : techBase)
    // The panel's least height, as TechPanel keeps it: its head and foot and 80 of rows, or all
    // of it when it is shorter.
    readonly property real techLeast: techLoader.item
                                      ? Math.min(techLoader.item.fullHeight, techLoader.item.headHeight + techLoader.item.footHeight + 80)
                                      : 0
    readonly property bool techCrowded: techOpen && techLeast > 0 && partsTop - 16 - techY < techLeast
    readonly property real techFloor: (techCrowded ? techBase : partsTop) - 16
    // page-v5: while stopped or hung, the info button opens the panel as usual and the state
    // panel stands in the room left of it (that panel keeps 32 inside its room on each side).
    readonly property bool stateBesideTech: techOpen && techLoader.item !== null
                                            && (ended === "stopped" || ended === "noAnswer")
    readonly property real stateRoom: stateBesideTech ? Math.max(0, techLoader.x) : width
    // The failure panel keeps 32 above and below inside its room (FailurePanel.qml), so a room
    // that begins 16 under the top's foot, less those 32, keeps it clear of the top.
    readonly property real failureMargin: techY - 32
    readonly property var failurePanel: failureLoader.item ? failureLoader.item.panel : null
    readonly property bool failureDetailsOpen: failurePanel !== null && failurePanel.detailsOpen === true

    // ---- what the controls do ----
    function wake() {
        controlsShown = true
        hideDue = false
        hideTimer.restart()
    }
    // The timer ran out. When only the pointer resting on the bar or the top (or the volume
    // panel) holds the controls, they are due to hide: the bar is told, so that the keyboard on
    // its volume button or slider does not keep its panel, and with it the controls, open for
    // good; and they hide as soon as nothing holds them.
    function hideNow() {
        if (!holdControls) {
            controlsShown = false
        } else if (!heldByState) {
            hideDue = true
        }
    }
    onHoldControlsChanged: {
        if (holdControls) {
            return
        }
        if (hideDue) {
            // A turn later: the pointer leaving the bar moves, and that move wakes them first.
            Qt.callLater(root.hideIfDue)
        } else {
            hideTimer.restart()
        }
    }
    function hideIfDue() {
        if (hideDue && !holdControls) {
            controlsShown = false
            hideDue = false
        }
    }
    // pp-1: a hold by the page's state that ends starts the timer again, also while the pointer
    // or the volume panel still holds the controls: the timer may have run out during the hold,
    // and nothing else would start it.
    onHeldByStateChanged: if (!heldByState) hideTimer.restart()
    // Hidden controls hold no keyboard: a key would press a control nobody sees.
    onControlsVisibleChanged: if (!controlsVisible) keyboardFromControls()
    onStallShownChanged: if (stallShown) wake()
    // Skip or the card going away with the keyboard leaves it to the page.
    onSkipShownChanged: if (!skipShown) Qt.callLater(root.keyboardBack)
    onCardShownChanged: if (!cardShown) Qt.callLater(root.keyboardBack)

    property real lastPointerX: -1
    property real lastPointerY: -1
    function pointerMoved(x, y) {
        // A hover the window repeats after a change under a still pointer is not a move.
        if (x === lastPointerX && y === lastPointerY) {
            return
        }
        lastPointerX = x
        lastPointerY = y
        wake()
    }

    function leave() {
        putWindowBack()
        logic.leave(root.stackView)
    }

    function step(seconds) {
        var to = shownPlace + seconds
        if (playerController.duration > 0) {
            to = Math.min(to, playerController.duration)
        }
        logic.seekTo(Math.max(0, to))
    }
    function changeVolume(by) {
        logic.setVolume(logic.volume + by)
    }
    // L1: a click on the picture plays or pauses at once; nothing while busy or over. A second
    // click within the double-click time makes a double click: what the first did is undone, so
    // the film is as it was, and the window goes full screen. A double click whose first click
    // only closed the menu does nothing more.
    property bool clickActed: false             // the click the double-click time runs for played or paused
    function clickedPicture() {
        clickActed = false
        if (ended === "" && busy === "") {
            clickActed = true
            logic.togglePause()
        }
        clickTimer.restart()
    }
    function doubleClickedPicture() {
        // Its first click was not the picture's: it only closed the menu, and so does this.
        if (!clickTimer.running) {
            return
        }
        clickTimer.stop()
        if (clickActed) {
            clickActed = false
            logic.togglePause()
        }
        toggleFullScreen()
    }

    function toggleFullScreen() {
        var window = root.Window.window
        if (!window) {
            return
        }
        if (window.visibility === Window.FullScreen) {
            leaveFullScreen()
            return
        }
        var before = window.visibility
        visibilityBefore = before === Window.Maximized ? Window.Maximized : Window.Windowed
        madeFullScreen = window
        window.visibility = Window.FullScreen
    }
    function leaveFullScreen() {
        var window = root.Window.window
        if (!window || window.visibility !== Window.FullScreen) {
            return
        }
        window.visibility = madeFullScreen === window ? visibilityBefore : Window.Windowed
        madeFullScreen = null
    }
    // Leaving the page gives the window back as it was, if the page made it full screen.
    function putWindowBack() {
        var window = madeFullScreen
        madeFullScreen = null
        if (window && window.visibility === Window.FullScreen) {
            window.visibility = visibilityBefore
        }
    }

    function inside(item) {
        for (var at = item; at; at = at.parent) {
            if (at === root) {
                return true
            }
        }
        return false
    }
    // The keyboard goes back where it was, or to the page, when what held it went away.
    function giveBack(back) {
        if (!root.visible) {
            return
        }
        var window = root.Window.window
        var at = window ? window.activeFocusItem : null
        // A Loader keeps the keyboard when the part it held goes: that is the keyboard lost.
        var lost = at === null || !inside(at) || !at.visible
                   || [surfaceLoader, stateLoader, failureLoader, cardLoader, techLoader, menuLoader].indexOf(at) >= 0
        if (!lost) {
            return
        }
        if (back && back.visible && back.enabled && inside(back)) {
            back.forceActiveFocus()
        } else {
            root.forceActiveFocus()
        }
    }
    function keyboardBack() {
        giveBack(null)
    }
    function within(item, part) {
        for (var at = item; at; at = at.parent) {
            if (at === part) {
                return true
            }
        }
        return false
    }
    // The keyboard comes back to the page from the top and the bar. Skip and the card stay on
    // screen, so they keep it until they go.
    function keyboardFromControls() {
        var window = root.Window.window
        var at = window ? window.activeFocusItem : null
        if (at && (within(at, top) || within(at, bar))) {
            root.forceActiveFocus()
        }
    }

    // One panel at a time at the right: the menu and "Technical details" take turns.
    function openMenu() {
        if (menuOpen || !logic.hasTrackChoice) {
            return
        }
        var from = root.Window.window ? root.Window.window.activeFocusItem : null
        if (techOpen) {
            techOpen = false
            // The keyboard goes back, when the menu closes, to where it was before the panel.
            if (within(from, techLoader)) {
                from = techCameFrom
            }
            techCameFrom = null
        }
        menuCameFrom = from
        menuOpen = true
    }
    function closeMenu() {
        if (!menuOpen) {
            return
        }
        menuOpen = false
        var back = menuCameFrom
        menuCameFrom = null
        giveBack(back)
    }
    // K4: while failed, "Technical details" is the failure panel's own, unfolded in place.
    function openTech() {
        if (ended === "failed") {
            if (failurePanel !== null) {
                failurePanel.detailsOpen = true
            }
            return
        }
        if (techOpen) {
            return
        }
        var from = root.Window.window ? root.Window.window.activeFocusItem : null
        if (menuOpen) {
            menuOpen = false
            if (within(from, menuLoader)) {
                from = menuCameFrom
            }
            menuCameFrom = null
            // The menu held the keyboard; it goes with the menu.
            Qt.callLater(root.keyboardBack)
        }
        techCameFrom = from
        techOpen = true
    }
    // The info button: opens or closes the panel; while failed, unfolds or folds the details.
    function technicalPressed() {
        if (ended === "failed") {
            if (failurePanel !== null) {
                failurePanel.detailsOpen = !failurePanel.detailsOpen
            }
        } else if (techOpen) {
            closeTech()
        } else {
            openTech()
        }
    }
    function closeTech() {
        if (!techOpen) {
            return
        }
        techOpen = false
        var back = techCameFrom
        techCameFrom = null
        giveBack(back)
    }

    function closeWhatIsOpen() {
        if (menuOpen) {
            closeMenu()
        } else if (techOpen) {
            closeTech()
        } else if (ended === "failed" && failureDetailsOpen) {
            // pp-4: the failure's own details, unfolded in place, fold before full screen is left.
            failurePanel.detailsOpen = false
            Qt.callLater(root.keyboardBack)
        } else if (fullScreen) {
            leaveFullScreen()
        }
    }
    function keyPressed(event) {
        // Every key shows the controls, the ones the page does not act on too: Tab, left to
        // the window, then reaches them.
        wake()
        // While the menu is open its keys are its own: none of the page's acts, Escape closes.
        if (menuOpen) {
            event.accepted = true
            if (event.key === Qt.Key_Escape) {
                closeMenu()
            }
            return
        }
        if (event.modifiers & (Qt.ControlModifier | Qt.MetaModifier | Qt.AltModifier)) {
            return
        }
        if (event.key === Qt.Key_Escape) {
            event.accepted = true
            closeWhatIsOpen()
            return
        }
        // While failed or ended only the panels' own buttons and Escape act.
        if (ended !== "") {
            return
        }
        switch (event.key) {
        case Qt.Key_Space: logic.togglePause(); break
        case Qt.Key_Left: step(-10); break
        case Qt.Key_Right: step(10); break
        case Qt.Key_Up: changeVolume(5); break
        case Qt.Key_Down: changeVolume(-5); break
        case Qt.Key_M: logic.toggleMute(); break
        case Qt.Key_F: toggleFullScreen(); break
        default: return
        }
        event.accepted = true
    }
    Keys.onPressed: function(event) { root.keyPressed(event) }

    // "Copy": the whole of "Technical details" as one text, through a hidden text box. The next
    // episode kept at the end is given, so that why it is next is still there at "Finished".
    function copyTechnical(by) {
        copier.text = playerWords.technicalText(logic.nextAtEnd)
        copier.selectAll()
        copier.copy()
        copier.deselect()
        copier.text = ""
        copiedBy = by
        copiedTimer.restart()
    }

    function noteCountdown() {
        var left = playerController.upNextCountdownRemaining
        if (!playerController.upNextPromptVisible || left < 0) {
            countFrom = -1
        } else if (countFrom < 0 || left > countFrom) {
            countFrom = left
        }
    }

    function retakeFailure() {
        if (ended === "failed") {
            failureSentence = playerWords.failureSentence()
        }
    }
    onEndedChanged: {
        if (ended === "failed") {
            failureSentence = playerWords.failureSentence()
            // The logic finishes setting a failure within the turn it began in.
            Qt.callLater(root.retakeFailure)
        }
        if (ended !== "") {
            closeMenu()
        }
        // The panel at the right would lie over the failure or the state panel.
        if (ended === "failed" || ended === "stopped" || ended === "noAnswer") {
            closeTech()
        }
        Qt.callLater(root.keyboardBack)
    }
    onPictureStalledChanged: {
        if (pictureStalled) {
            stallTimer.restart()
        } else {
            stallTimer.stop()
            stallShown = false
        }
    }
    onVisibleChanged: if (visible) Qt.callLater(root.keyboardBack)

    readonly property Timer hideTimer: Timer {
        interval: root.hideMs
        onTriggered: root.hideNow()
    }
    // A short stall does not flash the disc.
    readonly property Timer stallTimer: Timer {
        interval: root.stallMs
        onTriggered: root.stallShown = root.pictureStalled
    }
    // Runs from a click on the picture for the double-click time: a second click in it is a
    // double click, which undoes the first.
    readonly property Timer clickTimer: Timer {
        interval: root.clickMs
        onTriggered: root.clickActed = false
    }
    readonly property Timer copiedTimer: Timer {
        interval: root.copiedMs
        onTriggered: root.copiedBy = ""
    }

    Component.onCompleted: {
        if (surfaceComponent !== null) {
            surfaceLoader.sourceComponent = surfaceComponent
        } else {
            surfaceLoader.source = Qt.resolvedUrl("PlayerSurface.qml")
        }
        noteCountdown()
        // The page is made after a start that failed too, to show why.
        if (ended === "failed") {
            failureSentence = playerWords.failureSentence()
        }
        wake()
        Qt.callLater(root.keyboardBack)
    }
    Component.onDestruction: {
        putWindowBack()
        playerController.endSession()
    }

    // ---- the logic and the words ----
    PlayerText { id: playerWords }
    PlayerCore {
        id: logic
        mpv: surfaceLoader.item
        playerText: playerWords
    }
    NowPlaying { id: now; stackView: root.stackView }
    PlayerAutomation { id: runner; core: logic; stackView: root.stackView }

    Connections {
        target: logic
        function onControlsWanted() { root.wake() }
        function onHasTrackChoiceChanged() { if (!logic.hasTrackChoice) root.closeMenu() }
    }
    Connections {
        target: playerController
        function onUpNextChanged() { root.noteCountdown() }
    }

    // ---- the picture ----
    Rectangle { anchors.fill: parent; color: "black" }
    Loader {
        id: surfaceLoader
        anchors.fill: parent
    }
    Rectangle {
        objectName: "playerDim"
        anchors.fill: parent
        color: "black"
        opacity: root.ended === "failed" || root.ended === "noAnswer" ? 1
               : root.ended === "stopped" ? 0.6
               : root.ended === "finished" ? 0.55
               : root.discShown ? 0.35 : 0
    }
    // A click on the picture plays or pauses; a double click is full screen. A MouseArea, not a
    // TapHandler: the double click is the system's own, as the window reports it.
    MouseArea {
        objectName: "playerPicture"
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton
        onPressed: root.wake()
        onClicked: root.clickedPicture()
        onDoubleClicked: root.doubleClickedPicture()
    }
    HoverHandler {
        id: pageHover
        objectName: "playerPointer"
        cursorShape: root.pointerHidden ? Qt.BlankCursor : Qt.ArrowCursor
        onPointChanged: if (hovered) root.pointerMoved(point.position.x, point.position.y)
    }

    // ---- the scrims, the top and the bar: shown and hidden together ----
    Item {
        id: controlsLayer
        anchors.fill: parent
        opacity: root.controlsVisible ? 1 : 0
        // Shown at once when they wake, before the fade has begun, so that Tab can reach them.
        visible: root.controlsVisible || opacity > 0
        Behavior on opacity { enabled: root.fadeMs > 0; NumberAnimation { duration: root.fadeMs } }
        Rectangle {
            width: parent.width; height: 150
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, 0.55) }
                GradientStop { position: 0.55; color: Qt.rgba(0, 0, 0, 0.24) }
                GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.0) }
            }
        }
        Rectangle {
            anchors.bottom: parent.bottom; width: parent.width; height: 260
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, 0.0) }
                GradientStop { position: 0.5; color: Qt.rgba(0, 0, 0, 0.26) }
                GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.58) }
            }
        }
    }

    // ---- busy, in words; and what shows when nothing plays ----
    BusyDisc {
        id: disc
        visible: root.discShown
        anchors.centerIn: parent
        anchors.verticalCenterOffset: root.discWords !== "" ? 0 : -10
        text: root.discWords
    }
    Loader {
        id: stateLoader
        anchors.fill: parent
        active: root.ended === "finished" || root.ended === "stopped" || root.ended === "noAnswer"
        sourceComponent: Item {
            id: stateHolder
            readonly property var said: playerWords.stateWords(root.ended)
            // The room the panel is centred in: the window, or what lies left of "Technical
            // details" while it is open beside "Playback stopped" or "No answer".
            Item {
                width: root.stateRoom
                height: parent.height
                StatePanel {
                    id: statePanel
                    anchors.centerIn: parent
                    // The plain "Finished" stands a little above the middle, as drawn.
                    anchors.verticalCenterOffset: statePanel.plain ? (root.cardShown ? -40 : -20) : 0
                    title: stateHolder.said.title
                    sentence: stateHolder.said.sentence
                    // No "Try again" while the start that hung is still out with no playback held.
                    againText: root.ended !== "noAnswer" || logic.noAnswerRetry ? stateHolder.said.again : ""
                    backText: stateHolder.said.back !== "" ? stateHolder.said.back : "Back"
                    onAgainRequested: logic.tryAgainAfterNoAnswer()
                    onBackRequested: root.leave()
                }
            }
        }
    }
    // Its room ends under the top's foot and as far above the window's foot, so the panel stays
    // centred and clear of the title.
    Loader {
        id: failureLoader
        x: 0; y: root.failureMargin
        width: root.width; height: Math.max(0, root.height - root.failureMargin * 2)
        active: root.ended === "failed"
        sourceComponent: Item {
            readonly property alias panel: failurePart
            FailurePanel {
                id: failurePart
                anchors.centerIn: parent
                sentence: root.failureSentence
                retryFromText: playerWords.retryFromWords(playerController.position)
                lowerOffered: playerController.lowerQualityRetryAvailable
                rows: playerWords.technicalRows(logic.nextAtEnd)
                copied: root.copiedBy === "failure"
                onRetryRequested: logic.tryAgain()
                onRetryFromRequested: logic.tryAgainFrom()
                onLowerRequested: logic.tryLowerQuality()
                onCloseRequested: root.leave()
                onCopyRequested: root.copyTechnical("failure")
            }
        }
    }

    // ---- the top and the bar ----
    // V5: drawn above "Technical details", so that the open volume panel lies over it. Everything
    // after them but that panel is raised once more (z 2), so it stays drawn above them as before.
    Item {
        z: 1
        anchors.fill: parent
        opacity: controlsLayer.opacity
        visible: controlsLayer.visible
        PlayerTop {
            id: top
            y: root.topY; width: parent.width
            narrow: root.narrow
            title: now.title
            line: now.line
            technicalOpen: root.techOpen || (root.ended === "failed" && root.failureDetailsOpen)
            onBackRequested: root.leave()
            onTechnicalRequested: root.technicalPressed()
            HoverHandler { id: topHover }
        }
        PlayerBar {
            id: bar
            visible: root.ended === ""
            x: root.barX; y: root.barY; width: root.barW
            narrow: root.narrow
            position: playerController.position
            duration: playerController.duration
            paused: playerController.paused
            // K2: not offered while the page is busy with anything: the picture is not there
            // yet, or the page paused it itself.
            pauseOffered: root.busy === ""
            // The timer's word, not what shows: the keyboard on the bar must not hold them.
            controlsShown: root.controlsShown && !root.hideDue
            target: logic.shownTarget
            volume: logic.volume
            muted: logic.muted
            showTracks: logic.hasTrackChoice
            fullScreen: root.fullScreen
            tracksOpen: root.menuOpen
            clockText: playerWords.clockWords(root.shownPlace, playerController.duration)
            timeWords: function(seconds) { return playerWords.clock(seconds) }
            onPlayPauseRequested: { root.wake(); logic.togglePause() }
            onSeekRequested: function(seconds) { root.wake(); logic.seekTo(seconds) }
            onStepRequested: function(seconds) { root.wake(); root.step(seconds) }
            // A key the bar's own controls take wakes the controls, as every key does.
            onVolumeMoved: function(value) { root.wake(); logic.setVolume(value) }
            onMuteToggled: { root.wake(); logic.toggleMute() }
            onTracksRequested: root.menuOpen ? root.closeMenu() : root.openMenu()
            onFullScreenRequested: { root.wake(); root.toggleFullScreen() }
        }
    }

    // While the bar shows, the notice stands above the band where the scrubber shows the time
    // under the pointer (28 tall, 8 above the bar). It speaks only of a playback still going.
    SeekNotice {
        z: 2
        x: root.barX
        y: (root.barShown ? root.barY - 8 - 28 - 8 : root.height - 8 - 16) - height
        text: root.ended === "" && logic.refusedSeekTarget >= 0 ? playerWords.seekNoticeWords(logic.refusedSeekTarget) : ""
    }

    // ---- Skip and the next episode: they stay when the controls hide ----
    SkipButton {
        id: skip
        z: 2
        visible: root.skipShown
        x: root.rightEdge - width
        y: root.skipTop
        text: playerWords.skipWords()
        onPressed: { root.wake(); logic.skipActiveSegment() }
    }
    // Built while there is a next episode to show, and shown when nothing needs its place.
    Loader {
        id: cardLoader
        z: 2
        active: root.cardWanted
        visible: root.cardShown
        x: root.rightEdge - width
        y: root.cardTop
        sourceComponent: NextCard {
            width: root.narrow ? 320 : 360
            readonly property bool atEnd: !root.liveNextShown
            title: atEnd ? playerWords.nextTitle(logic.nextAtEnd) : playerWords.nextTitle()
            line: atEnd ? playerWords.nextLine(logic.nextAtEnd) : playerWords.nextLine()
            status: atEnd ? playerWords.nextWords(logic.nextAtEnd, logic.preferencesAtEnd) : playerWords.nextWords()
            art: now.nextArt
            countdown: atEnd ? -1 : playerController.upNextCountdownRemaining
            countdownFrom: atEnd ? -1 : root.countFrom
            // While a countdown runs the second button cancels it; with none it hides the card
            // for the rest of this playback (nothing-lost-1). The card at the end has none.
            readonly property bool countdownRuns: playerController.upNextCountdownRemaining >= 0
            showCancel: !atEnd
            cancelText: countdownRuns ? "Cancel" : "Hide"
            onPlayRequested: atEnd ? logic.playNextAfterEnd() : logic.playNextNow()
            onCancelRequested: {
                if (countdownRuns) {
                    logic.cancelNext()
                } else {
                    root.nextHiddenFor = playerController.sessionId
                }
            }
        }
    }

    // ---- "Technical details", at the right; under the top and the bar (V5) ----
    Loader {
        id: techLoader
        active: root.techOpen
        x: root.width - root.side - width
        y: root.techY
        sourceComponent: TechPanel {
            width: root.narrow ? 320 : 380
            room: root.techFloor - root.techY
            rows: playerWords.technicalRows(logic.nextAtEnd)
            copied: root.copiedBy === "tech"
            onCopyRequested: root.copyTechnical("tech")
            onCloseRequested: root.closeTech()
        }
    }

    // ---- "Audio and subtitles", above the tracks button; a press outside closes it ----
    PressShield {
        objectName: "playerMenuOutside"
        z: 2
        anchors.fill: parent
        visible: root.menuOpen
        onPressed: { root.wake(); root.closeMenu() }
    }
    Loader {
        id: menuLoader
        z: 2
        active: root.menuOpen
        x: root.rightEdge - width
        y: root.barY - 10 - height
        sourceComponent: TrackMenu {
            narrow: root.narrow
            // It ends 10 above the bar and, at most, 16 under the top's foot; longer lists scroll.
            maxHeight: root.barY - 10 - root.techY
            audioModel: logic.audioTracks
            subtitleModel: logic.subtitleTracks
            audioIndex: logic.audioIndex
            subtitleIndex: logic.subtitleIndex
            showAudio: logic.audioTracks.count > 2
            onAudioChosen: function(index) { logic.chooseAudio(index) }
            onSubtitleChosen: function(index) { logic.chooseSubtitle(index) }
            onCloseRequested: root.closeMenu()
        }
    }

    TextEdit {
        id: copier
        visible: false
        textFormat: TextEdit.PlainText
    }
}
