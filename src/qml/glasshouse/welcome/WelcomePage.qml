import QtQuick
import QtQuick.Controls
import ".."

// The Welcome page of the Glasshouse look: the sign-in page. The drawn hills fill the whole page,
// under the window's own buttons too; the glass card sits over them, clear of that strip. The page
// only puts the parts together: the logic is WelcomeStore's, every word is WelcomeText's, and the
// card and its faces draw what the store says.
//
// The drop-in contract (the frame, its tests and the tools count on it): the root is
// "connectView", and it takes `stackView`, `notice` and `noticeKind` as the frame hands them.
// `notice` may be the server's own text and is never shown; the card says its own words for
// `noticeKind` ("signedOut", "online" or "").
//
// In:  stackView, notice, noticeKind; the app's objects are read by their context names
//      (apiClient, sessionManager, serverDiscovery, controlPlaneClient) into api, session,
//      discovery and online, which a test may hand in instead.
// Out: store, text, card, ground (the parts); topInset (the strip under the window's buttons,
//      read from the frame through the stack).
//
// Signed in, the page opens the app as the classic screen did (store.opened(): fetchLibrary, then the
// stack cleared and the first-run page pushed), after "Signed in" for a moment. That holds for a
// sign-in that appears by itself while the card shows (a renewal by the frame's half-minute
// check, a late answer); a sign-in brought back with sessionRestored is the frame's to open.
Item {
    id: page
    objectName: "connectView"

    property var stackView: null
    property string notice: ""
    property string noticeKind: ""

    // Not `apiClient: apiClient` in the store below: there the name is the store's own property.
    property var api: apiClient
    property var session: sessionManager
    property var discovery: serverDiscovery
    property var online: controlPlaneClient

    readonly property alias store: logic
    readonly property alias text: words
    readonly property alias card: theCard
    readonly property alias ground: hills

    // The window's buttons cover this much of the page's top (0 off the Mac). The hills run under
    // them; the card keeps clear of them.
    readonly property real topInset: stackView && stackView.frame ? Number(stackView.frame.topInset || 0) : 0

    // True once the store has started: the card is handed the store only then, so that its first
    // face reads what the store started with (the order in which the parts complete is not fixed).
    property bool ready: false
    // The frame opens the app for this sign-in (sessionRestored).
    property bool frameOpens: false

    HillsGround { id: hills; anchors.fill: parent }

    WelcomeText { id: words }
    WelcomeStore {
        id: logic
        apiClient: page.api
        sessionManager: page.session
        serverDiscovery: page.discovery
        controlPlaneClient: page.online
        text: words
        stackView: page.stackView
        notice: page.notice
        noticeKind: page.noticeKind
    }

    // The room the card may use: the page below the window's buttons.
    Item {
        id: room
        y: page.topInset
        width: page.width
        height: Math.max(0, page.height - page.topInset)
        WelcomeCard {
            id: theCard
            store: page.ready ? logic : null
            text: words
            ground: hills
            // centred on the window, as drawn, but never under its buttons
            y: Math.max(edgeGap, Math.round((page.height - height) / 2) - 6 - page.topInset)
        }
    }

    // ---- a sign-in that appears by itself ----
    // Looked at a turn after the client's signals, so that the store has taken them first and a
    // sessionRestored told in the same turn is known.
    function lookForSignIn() {
        if (!api || String(api.authToken || "") === "" || api.refreshInFlight === true || frameOpens) {
            return
        }
        // A press of the card's own, under way or given up, takes its own road (S4, S5).
        if (logic.busy !== "" || logic.done !== "" || Object.keys(logic.gaveUp).length > 0) {
            return
        }
        logic.signedIn("signin")
    }
    Connections {
        target: page.api
        function onAuthTokenChanged() { Qt.callLater(page.lookForSignIn) }
        function onRefreshInFlightChanged() { Qt.callLater(page.lookForSignIn) }
        function onSessionRestored() { page.frameOpens = true }
    }

    // ---- the page going ----
    // Nothing secret stays and nothing goes on running: the store's timers and Settings' store's.
    function stopTimers(owner) {
        var all = owner && owner.resources ? owner.resources : []
        for (var i = 0; i < all.length; ++i) {
            var one = all[i]
            if (one && one.interval !== undefined && one.running !== undefined && typeof one.stop === "function") {
                one.stop()
            }
        }
    }
    function leave() {
        stopTimers(logic)
        stopTimers(logic.serverStore)
        logic.leave()
    }
    StackView.onRemoved: leave()

    // The store is started before the card is handed it, in this order and at once: the fields
    // are there as soon as the page is (the frame's tools look for them then).
    Component.onCompleted: {
        logic.start()
        ready = true
    }
}
