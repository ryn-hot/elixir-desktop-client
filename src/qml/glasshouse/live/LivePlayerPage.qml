import QtQuick
import QtQuick.Controls
import ".."
import "../player" as Player

// The Live player of the Glasshouse look. A programme covers the window: the picture, soft
// scrims, the top (Back, the programme's title and its listed end) and one floating bar ("Live",
// volume, "Audio, subtitles and picture", "Technical details", full screen; with a rewind window
// the scrubber, Pause and "Back to live"). Over the picture, one thing at a time from the store's
// view: the busy disc with what is being tried, the card for connecting again, "This programme
// has ended", or the panel for a playback that cannot go on. The page only puts the parts
// together and decides what shows when; what plays and why is the store's (LivePlayerStore), the
// words are LivePlayerText's.
//
// What Live TV and a programme hand in, by these names alone: stackView, providerId, itemKey,
// streamOptionKey, title, listedEnd (milliseconds, or null), provider ({ providerId, name,
// extensionId, instanceId, accountState }) and programme (the card's copy, handed to the
// programme's page by "Open the programme").
// A test may also set surfaceComponent (its own surface; without one LivePlayerSurface.qml is
// loaded), addonPageSource and programmePageSource.
// Out: store, words, liveText, surface; controlsVisible, pointerHidden, menuOpen, techOpen,
//      panelDetailsOpen, fullScreen, narrow; the timers (hideTimer, clickTimer, copiedTimer) and
//      their intervals (hideMs, clickMs, copiedMs, fadeMs), which a test moves by hand.
//
// Leaving: Back (the top's, and every panel's) ends the playback once and pops the page; the page
// going by any other road (the frame closing it, a sign-out) ends it too, once. Escape closes
// what is open, else leaves full screen, else does nothing: it never ends a playback. Full screen
// is given back on every road out.
//
// The keyboard: the page takes it when it opens and each time it is on top again. With the
// controls hidden it is the page's; no hidden control takes a key. Every key wakes the controls.
// While the menu is open its keys are its own.
Item {
    id: page
    objectName: "livePlayerView"

    // ---- what Live TV or a programme hands in ----
    property var stackView: null
    property string providerId: ""
    property string itemKey: ""
    property string streamOptionKey: ""
    property string title: ""
    property var listedEnd: null
    property var provider: null
    property var programme: null

    // ---- what a test may give instead ----
    property Component surfaceComponent: null
    // The add-on's own page, pushed over the player to connect its account: the frame's page
    // for an add-on when there is a frame.
    property var addonPageSource: stackView && stackView.frame && typeof stackView.frame.pageSource === "function"
                                  ? stackView.frame.pageSource("addon") : Qt.resolvedUrl("../addons/AddonPage.qml")
    property var programmePageSource: Qt.resolvedUrl("ProgrammePage.qml")

    // ---- the parts ----
    readonly property alias store: logic
    readonly property alias words: playerWords
    readonly property alias liveText: liveWords
    readonly property var surface: surfaceLoader.item

    // ---- how long things take ----
    property int hideMs: 2400
    property int copiedMs: 2000
    property int fadeMs: 180
    // How long a click on the picture can still become a double click, and be undone.
    property int clickMs: Qt.styleHints.mouseDoubleClickInterval

    // ---- where things stand ----
    readonly property bool narrow: width < 1100
    readonly property int side: narrow ? 16 : 32
    readonly property real barW: Math.max(0, Math.min(width - side * 2, 1120))
    readonly property real barX: Math.round((width - barW) / 2)
    readonly property real barH: logic.rewind ? 100 : 56
    readonly property real barY: height - 24 - barH
    readonly property real rightEdge: barX + barW
    readonly property real topY: 16
    readonly property real techY: topY + 40 + 16
    // A panel's room ends 16 under the top's foot, less the 32 the panel keeps, and as far above
    // the window's foot.
    readonly property real panelMargin: techY - 32

    // ---- what the store says to show ----
    // After leave() the store gives the view shown when it ran, so nothing here changes while the
    // page goes; the presses that leave act once (leave, openProgramme).
    readonly property string view: logic.view
    readonly property var panelViews: ["failed", "account", "stopped", "signInChanged"]
    readonly property bool panelShown: panelViews.indexOf(view) >= 0
    readonly property bool endedShown: view === "ended"
    readonly property bool recoverShown: view === "connecting"
    readonly property bool discShown: ["starting", "pickingUp", "anotherPicture", "changingPicture"].indexOf(view) >= 0
                                      || (view === "watching" && logic.stallShown)
    // The bar is left out under a panel and at the end.
    readonly property bool barWanted: !panelShown && !endedShown
    readonly property var bar: barLoader.item
    readonly property real dimOpacity: view === "failed" || view === "account" ? 0.78
                                       : view === "stopped" || view === "signInChanged" ? 0.6
                                       : view === "ended" ? 0.55
                                       : view === "starting" ? (logic.pictureSeen ? 0.35 : 1)
                                       : view === "watching" ? (logic.stallShown ? 0.35 : 0)
                                       : 0.35

    // ---- the controls ----
    // The timer's word: false once the controls hide. hideDue: the timer ran out while only the
    // pointer resting on the bar or the top held them.
    property bool controlsShown: true
    property bool hideDue: false
    readonly property bool barHeld: bar !== null && bar.held
    readonly property bool barResting: bar !== null && bar.resting
    // What holds the controls but the pointer resting on the bar or the top.
    readonly property bool heldByState: logic.paused || barHeld || menuOpen || techOpen || view !== "watching"
                                        || logic.stallShown
    readonly property bool holdControls: heldByState || barResting || topHover.hovered
    readonly property bool controlsVisible: controlsShown || holdControls
    readonly property bool pointerHidden: !controlsVisible
    property bool menuOpen: false
    property bool techOpen: false
    property var menuCameFrom: null
    property var techCameFrom: null
    // "Technical details" unfolded in the panel of a failure.
    property bool panelDetailsOpen: false
    property string copiedBy: ""                // "tech" or "panel": that part says "Copied"
    readonly property bool fullScreen: page.Window.window !== null && page.Window.visibility === Window.FullScreen
    // The window the page itself put in full screen, and how it was before.
    property var madeFullScreen: null
    property int visibilityBefore: Window.Windowed
    // The add-on's page the player pushed over itself, while it is there.
    property var accountPage: null

    function wake() {
        controlsShown = true
        hideDue = false
        hideTimer.restart()
    }
    // The timer ran out. When only the pointer resting on the bar or the top holds the controls,
    // they are due to hide, and hide as soon as nothing holds them.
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
            Qt.callLater(page.hideIfDue)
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
    // A hold that ends starts the timer again: it may have run out during the hold.
    onHeldByStateChanged: if (!heldByState) hideTimer.restart()
    // Hidden controls hold no keyboard: a key would press a control nobody sees.
    onControlsVisibleChanged: if (!controlsVisible) keyboardFromControls()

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

    // ---- leaving ----
    // Back: the playback ends, once, and the page goes.
    function leave() {
        putWindowBack()
        logic.leave()
        if (stackView && stackView.currentItem === page) {
            stackView.pop()
        }
    }
    // "Open the programme": back to the programme's own page when it lies under the player (the
    // same add-on; its key is sealed anew at every read, so it is not compared), which reads it
    // again; else the programme's page takes the player's place.
    function openProgramme() {
        if (logic.hasLeft) {
            return
        }
        putWindowBack()
        logic.leave()
        var stack = stackView
        if (!stack) {
            return
        }
        var at = page.StackView.index
        var under = at > 0 ? stack.get(at - 1, StackView.DontLoad) : null
        if (under && String(under.objectName) === "liveDetailsView" && String(under.providerId || "") === providerId) {
            stack.pop(under)
            if (typeof under.readAgain === "function") {
                under.readAgain()
            }
            return
        }
        stack.replace(page, programmePageSource, {
            stackView: stack, providerId: providerId, itemKey: itemKey, card: programme, addon: provider,
            listStore: null, given: undefined })
    }
    // The add-on's page goes over the player, on the same stack, so the player is not closed.
    function pushAccountPage(extensionId, instanceId) {
        if (!stackView || typeof stackView.push !== "function") {
            return
        }
        putWindowBack()
        accountPage = stackView.push(addonPageSource, { stackView: stackView, extensionId: extensionId,
                                                        instanceId: instanceId })
    }
    // The account is connected: the add-on's page goes again, if it is still on top.
    function closeAccountPage() {
        if (stackView && accountPage !== null && stackView.currentItem === accountPage) {
            stackView.pop(page, StackView.Immediate)
        }
        accountPage = null
    }

    // ---- full screen ----
    function toggleFullScreen() {
        var window = page.Window.window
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
        var window = page.Window.window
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

    // ---- a click on the picture ----
    // A click pauses or plays at once where the stream can pause. A second click within the
    // double-click time makes a double click: the first click's pause is undone and the window
    // goes full screen.
    property bool clickActed: false
    property bool pausedBeforeClick: false
    function clickedPicture() {
        clickActed = false
        if (logic.pausable && view === "watching") {
            clickActed = true
            pausedBeforeClick = logic.paused
            logic.togglePause()
        }
        clickTimer.restart()
    }
    function doubleClickedPicture() {
        if (!clickTimer.running) {
            return
        }
        clickTimer.stop()
        if (clickActed && surface) {
            clickActed = false
            surface.setPropertyAsync("pause", pausedBeforeClick)
        }
        toggleFullScreen()
    }

    // ---- the keyboard ----
    function inside(item, part) {
        for (var at = item; at; at = at.parent) {
            if (at === part) {
                return true
            }
        }
        return false
    }
    // The keyboard goes back where it was, or to the page, when what held it went away.
    function giveBack(back) {
        if (!page.visible) {
            return
        }
        var window = page.Window.window
        var at = window ? window.activeFocusItem : null
        // A Loader keeps the keyboard when the part it held goes: that is the keyboard lost.
        var lost = at === null || !inside(at, page) || !at.visible
                   || [surfaceLoader, barLoader, menuLoader, techLoader, panelLoader, endedLoader, recoverLoader].indexOf(at) >= 0
        if (!lost) {
            return
        }
        if (back && back.visible && back.enabled && inside(back, page)) {
            back.forceActiveFocus()
        } else {
            page.forceActiveFocus()
        }
    }
    function keyboardBack() {
        giveBack(null)
    }
    // The keyboard comes back to the page from the top and the bar when they hide.
    function keyboardFromControls() {
        var window = page.Window.window
        var at = window ? window.activeFocusItem : null
        if (at && (inside(at, top) || (bar !== null && inside(at, bar)))) {
            page.forceActiveFocus()
        }
    }

    // ---- the menu and "Technical details": one at a time at the right ----
    function openMenu() {
        if (menuOpen || !logic.hasChoice || !barWanted) {
            return
        }
        var from = page.Window.window ? page.Window.window.activeFocusItem : null
        if (techOpen) {
            techOpen = false
            if (inside(from, techLoader)) {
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
        logic.menuClosed()
        var back = menuCameFrom
        menuCameFrom = null
        giveBack(back)
    }
    function openTech() {
        if (techOpen || !barWanted) {
            return
        }
        var from = page.Window.window ? page.Window.window.activeFocusItem : null
        if (menuOpen) {
            menuOpen = false
            logic.menuClosed()
            if (inside(from, menuLoader)) {
                from = menuCameFrom
            }
            menuCameFrom = null
            // The menu held the keyboard; it goes with the menu.
            Qt.callLater(page.keyboardBack)
        }
        techCameFrom = from
        techOpen = true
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
        } else if (panelShown && panelDetailsOpen) {
            panelDetailsOpen = false
            Qt.callLater(page.keyboardBack)
        } else if (fullScreen) {
            leaveFullScreen()
        }
    }
    // The store's view changed; looked at a turn later, so the passing "idle" inside a failure is
    // never acted on. Away from the picture the menu and the panel at the right close, except
    // through the person's own change of picture, so that a refusal's note is seen; when the
    // panel was open, a failure's own details open in its place.
    function viewSettled() {
        var now = logic.view
        if (now !== "watching" && !logic.ownChangeShown) {
            var techWasOpen = techOpen
            closeMenu()
            closeTech()
            if (techWasOpen && (now === "failed" || now === "account")) {
                panelDetailsOpen = true
            }
        }
        if (panelViews.indexOf(now) < 0) {
            panelDetailsOpen = false
        }
        keyboardBack()
    }

    function keyPressed(event) {
        // Every key shows the controls, the ones the page does not act on too.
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
        // Under a panel or at the end only the panel's own buttons and Escape act.
        if (panelShown || endedShown) {
            return
        }
        switch (event.key) {
        case Qt.Key_Space: logic.togglePause(); break
        case Qt.Key_Left: logic.stepBy(-10); break
        case Qt.Key_Right: logic.stepBy(10); break
        case Qt.Key_Up: logic.setVolume(logic.volume + 5); break
        case Qt.Key_Down: logic.setVolume(logic.volume - 5); break
        case Qt.Key_M: logic.toggleMute(); break
        case Qt.Key_F: toggleFullScreen(); break
        default: return
        }
        event.accepted = true
    }
    Keys.onPressed: function(event) { page.keyPressed(event) }

    // "Copy": every line of "Technical details" as one text, through a hidden text box.
    function copyTechnical(by) {
        copier.text = logic.technicalText()
        copier.selectAll()
        copier.copy()
        copier.deselect()
        copier.text = ""
        copiedBy = by
        copiedTimer.restart()
    }

    readonly property Timer hideTimer: Timer {
        objectName: "liveHideTimer"
        interval: page.hideMs
        onTriggered: page.hideNow()
    }
    // Runs from a click on the picture for the double-click time: a second click in it is a
    // double click, which undoes the first.
    readonly property Timer clickTimer: Timer {
        objectName: "liveClickTimer"
        interval: page.clickMs
        onTriggered: page.clickActed = false
    }
    readonly property Timer copiedTimer: Timer {
        objectName: "liveCopiedTimer"
        interval: page.copiedMs
        onTriggered: page.copiedBy = ""
    }

    // The playback starts once the page and its surface are made. Ids the player cannot start
    // with, or a surface that could not be made, are said on the failure panel instead.
    function startPlayback() {
        if (providerId === "" || itemKey === "" || streamOptionKey === "") {
            logic.cannotStart("LIVE_CLIENT_INVALID_REQUEST")
            return
        }
        if (!surfaceLoader.item) {
            logic.cannotStart("LIVE_CLIENT_PLAYER_UNAVAILABLE")
            return
        }
        logic.begin()
    }
    Component.onCompleted: {
        if (surfaceComponent !== null) {
            surfaceLoader.sourceComponent = surfaceComponent
        } else {
            surfaceLoader.source = Qt.resolvedUrl("LivePlayerSurface.qml")
        }
        wake()
        startPlayback()
        Qt.callLater(page.keyboardBack)
    }
    Component.onDestruction: {
        putWindowBack()
        logic.leave()
    }
    onVisibleChanged: if (visible) Qt.callLater(page.keyboardBack)
    StackView.onActivated: {
        Qt.callLater(page.keyboardBack)
        logic.returned()
    }

    // ---- the logic and the words ----
    LiveText { id: liveWords }
    LivePlayerText { id: playerWords; liveText: liveWords }
    LivePlayerStore {
        id: logic
        text: playerWords
        surface: surfaceLoader.item
        providerId: page.providerId
        itemKey: page.itemKey
        streamOptionKey: page.streamOptionKey
        programmeTitle: page.title
        listedEnd: page.listedEnd
        provider: page.provider
        programme: page.programme
        active: page.visible
    }
    Connections {
        target: logic
        function onViewChanged() { Qt.callLater(page.viewSettled) }
        function onHasChoiceChanged() { if (!logic.hasChoice) page.closeMenu() }
        function onStallShownChanged() { if (logic.stallShown) page.wake() }
        function onAccountPageWanted(extensionId, instanceId) { page.pushAccountPage(extensionId, instanceId) }
        function onAccountConnected() { page.closeAccountPage() }
    }

    // ---- the picture ----
    Rectangle { anchors.fill: parent; color: "black" }
    Loader {
        id: surfaceLoader
        objectName: "livePlaybackSurfaceLoader"
        anchors.fill: parent
    }
    Rectangle {
        objectName: "liveDim"
        anchors.fill: parent
        color: "black"
        opacity: page.dimOpacity
    }
    // A click on the picture pauses or plays; a double click is full screen. A MouseArea, not a
    // TapHandler: the double click is the system's own, as the window reports it.
    MouseArea {
        objectName: "livePicture"
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton
        onPressed: page.wake()
        onClicked: page.clickedPicture()
        onDoubleClicked: page.doubleClickedPicture()
    }
    HoverHandler {
        objectName: "livePointer"
        cursorShape: page.pointerHidden ? Qt.BlankCursor : Qt.ArrowCursor
        onPointChanged: if (hovered) page.pointerMoved(point.position.x, point.position.y)
    }

    // ---- the scrims: shown and hidden with the controls ----
    Item {
        id: controlsLayer
        anchors.fill: parent
        opacity: page.controlsVisible ? 1 : 0
        // Shown at once when they wake, before the fade has begun, so that Tab can reach them.
        visible: page.controlsVisible || opacity > 0
        Behavior on opacity { enabled: page.fadeMs > 0; NumberAnimation { duration: page.fadeMs } }
        Rectangle {
            width: parent.width; height: 150
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, 0.55) }
                GradientStop { position: 0.55; color: Qt.rgba(0, 0, 0, 0.24) }
                GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.0) }
            }
        }
        Rectangle {
            anchors.bottom: parent.bottom; width: parent.width; height: 220
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, 0.0) }
                GradientStop { position: 0.5; color: Qt.rgba(0, 0, 0, 0.24) }
                GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.56) }
            }
        }
    }

    // ---- over the picture: one thing at a time ----
    Player.BusyDisc {
        objectName: "liveBusy"
        visible: page.discShown
        anchors.centerIn: parent
        anchors.verticalCenterOffset: text !== "" ? 0 : -10
        text: page.view === "watching" ? "" : logic.busyWords
    }
    Loader {
        id: recoverLoader
        active: page.recoverShown
        anchors.centerIn: parent
        sourceComponent: LivePlayerRecover {
            readonly property var tryNow: page.buttonOf(logic.panel, "tryNow")
            heading: logic.panel.heading
            countdown: logic.panel.sentence
            tryNowText: playerWords.tryNowWords
            stopText: playerWords.stopTryingWords
            tryNowLive: tryNow !== null && tryNow.enabled === true
            onTryNowRequested: { page.wake(); logic.tryNow() }
            onStopRequested: { page.wake(); logic.stopTrying() }
        }
    }
    Loader {
        id: endedLoader
        active: page.endedShown
        anchors.centerIn: parent
        anchors.verticalCenterOffset: -20
        sourceComponent: Player.StatePanel {
            objectName: "liveEnded"
            title: playerWords.endedWords
            backText: playerWords.backWords
            onBackRequested: page.leave()
        }
    }
    // Its room ends under the top's foot and as far above the window's foot, so the panel stays
    // centred and clear of the title.
    Loader {
        id: panelLoader
        active: page.panelShown
        x: 0; y: page.panelMargin
        width: page.width; height: Math.max(0, page.height - page.panelMargin * 2)
        sourceComponent: Item {
            LivePlayerPanel {
                anchors.centerIn: parent
                room: parent.height - 64
                tone: logic.panel.tone
                heading: logic.panel.heading
                sentence: logic.panel.sentence
                buttons: logic.panel.buttons
                showDetails: page.view === "failed" || page.view === "account"
                detailsOpen: page.panelDetailsOpen
                rows: logic.techRows
                copied: page.copiedBy === "panel"
                onButtonPressed: function(id) { page.panelPressed(id) }
                onDetailsToggleRequested: page.panelDetailsOpen = !page.panelDetailsOpen
                onCopyRequested: page.copyTechnical("panel")
            }
        }
    }
    function buttonOf(panel, id) {
        var list = panel ? panel.buttons : null
        var count = list && typeof list.length === "number" ? list.length : 0
        for (var i = 0; i < count; ++i) {
            if (list[i] && list[i].id === id) {
                return list[i]
            }
        }
        return null
    }
    function panelPressed(id) {
        if (id === "retry") {
            logic.tryAgain()
        } else if (id === "openProgramme") {
            openProgramme()
        } else if (id === "account") {
            logic.connectAccount()
        } else if (id === "back") {
            leave()
        }
    }

    // ---- the top and the bar ----
    // Drawn above "Technical details", so that the open volume panel lies over it.
    Item {
        z: 1
        anchors.fill: parent
        opacity: controlsLayer.opacity
        visible: controlsLayer.visible
        Player.PlayerTop {
            id: top
            y: page.topY; width: parent.width
            narrow: page.narrow
            showInfo: false
            title: logic.titleWords
            line: logic.endLine
            onBackRequested: page.leave()
            HoverHandler { id: topHover }
        }
        Loader {
            id: barLoader
            active: page.barWanted
            x: page.barX; y: page.barY; width: page.barW
            sourceComponent: LivePlayerBar {
                width: page.barW
                words: playerWords
                pausable: logic.pausable
                paused: logic.paused
                rewind: logic.rewind
                windowSeconds: logic.windowSeconds
                position: logic.scrubPosition
                target: logic.scrubTarget
                atLive: logic.atLive
                behindWords: logic.behindWords
                edgeWords: logic.edgeWords
                replayShown: logic.listedEnded
                volume: logic.volume
                muted: logic.muted
                showTracks: logic.hasChoice
                tracksOpen: page.menuOpen
                infoOpen: page.techOpen
                fullScreen: page.fullScreen
                // The timer's word, not what shows: the keyboard on the bar must not hold them.
                controlsShown: page.controlsShown && !page.hideDue
                onPauseRequested: { page.wake(); logic.togglePause() }
                onGoLiveRequested: { page.wake(); logic.goLive() }
                onSeekRequested: function(seconds) { page.wake(); logic.seekToWindow(seconds) }
                onStepRequested: function(seconds) { page.wake(); logic.stepBy(seconds) }
                onVolumeMoved: function(value) { page.wake(); logic.setVolume(value) }
                onMuteToggled: { page.wake(); logic.toggleMute() }
                onTracksRequested: page.menuOpen ? page.closeMenu() : page.openMenu()
                onInfoRequested: page.techOpen ? page.closeTech() : page.openTech()
                onFullScreenRequested: { page.wake(); page.toggleFullScreen() }
            }
        }
    }

    // ---- "Technical details", at the right, under the top and the bar ----
    Loader {
        id: techLoader
        active: page.techOpen
        x: page.width - page.side - width
        y: page.techY
        sourceComponent: Player.TechPanel {
            objectName: "liveTech"
            width: page.narrow ? 320 : 380
            room: page.barY - 16 - page.techY
            rows: logic.techRows
            copied: page.copiedBy === "tech"
            onCopyRequested: page.copyTechnical("tech")
            onCloseRequested: page.closeTech()
        }
    }

    // ---- "Audio, subtitles and picture", above its button; a press outside closes it ----
    PressShield {
        objectName: "liveMenuOutside"
        z: 2
        anchors.fill: parent
        visible: page.menuOpen
        onPressed: { page.wake(); page.closeMenu() }
    }
    Loader {
        id: menuLoader
        z: 2
        active: page.menuOpen
        x: item ? Math.min(page.rightEdge - item.width,
                           page.bar !== null && page.bar.tracksX >= 0 ? page.barX + page.bar.tracksX + 18 - item.width / 2
                                                                      : page.rightEdge - item.width) : 0
        y: item ? page.barY - 10 - item.height : 0
        sourceComponent: LivePlayerMenu {
            narrow: page.narrow
            // It ends 10 above the bar and, at most, 16 under the top's foot; longer lists scroll.
            maxHeight: page.barY - 10 - page.techY
            audioModel: logic.audioRows
            subtitleModel: logic.subtitleRows
            pictureModel: logic.pictureRows
            showAudio: logic.showAudio
            showSubtitles: logic.showSubtitles
            showPictures: logic.showPictures
            note: logic.pictureNote
            menuName: playerWords.menuWords
            audioHeading: playerWords.audioHeading
            subtitleHeading: playerWords.subtitlesHeading
            pictureHeading: playerWords.pictureHeading
            onAudioChosen: function(index) { logic.chooseAudio(index) }
            onSubtitleChosen: function(index) { logic.chooseSubtitle(index) }
            onPictureChosen: function(index) { logic.choosePicture(index) }
            onCloseRequested: page.closeMenu()
        }
    }

    TextEdit {
        id: copier
        visible: false
        textFormat: TextEdit.PlainText
    }
}
