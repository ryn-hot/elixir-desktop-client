import QtQuick
import QtQuick.Controls
import Elixir 1.0
import "addons"

// The Glasshouse frame: frosted sidebar and toolbar around the app's pages, and toasts at the
// bottom edge. It is the new look's counterpart of ClassicFrame.qml, and main.qml loads one or
// the other.
//
// Home, the library pages, Settings, a title's page, Downloads, the review page, Find & Add, the
// player, the sign-in page, Add-ons, one add-on's page, the add-on store, the first start, Live TV,
// one programme and the Live player are rebuilt for this look; the rest are still classic. What differs is how you move between them:
//
//   Each sidebar destination has its own page stack, made when it is first opened and kept.
//   Going somewhere else and coming back finds the page as you left it. The classic frame has
//   one stack, and its Home, Movies, TV Shows and Anime entries throw every page away.
//
//   Clicking the destination you are already in goes back to its first page. For the four
//   library pages a click on the first page builds it again, as every click did before.
//
//   The sign-in page, the first start and both video players take the whole window. Sidebar and
//   toolbar are hidden then, so glass is never drawn over video. The sign-in page (the Welcome
//   card) and the first start also run under the window's own buttons and draw their own ground
//   there.
//
//   The first start (three choices about the add-on store) is made only for the person who runs
//   the server; everyone else gets the library as the first page, so nobody else ever sees it.
//
//   One install of an add-on at a time belongs to the frame, not to a page: its store and its
//   sheet live here, so an install goes on whichever page the person moves to.
//
//   Signing out, or losing the session, throws every stack away. No page of one account is
//   left for the next. (The classic Settings page signs the person out at the first letter
//   typed into its server address, so signed out from inside that page the stacks are thrown
//   away when the person leaves it, and not at all if the app signs them in again on the same
//   server by itself. The rebuilt Settings page asks before it changes server, and needs none
//   of that.)
//
//   A video never goes on playing in a destination that is not showing.
//
// The sign-in, playback, badge and polling rules below are the classic frame's, carried over
// with "the current page" read as "the page on top of the destination that is showing".
Item {
    id: root
    objectName: "glasshouseFrame"

    // ---- what main.qml, the tests and the tours use: the same names as the classic frame ----
    readonly property var navigationStack: currentStack
    readonly property alias sidebarItem: sidebar
    readonly property alias toastHost: toasts
    signal lookRequested(bool glasshouse)
    property real titleBarInset: 0              // set by main.qml: how much of the frame's top the window's title bar covers
    property bool announceLook: false           // set by main.qml when the person has just switched to this look
    onAnnounceLookChanged: if (announceLook) announce()

    // ---- state the classic frame keeps too ----
    property string authNotice: ""
    // What the notice is about, for the sign-in page, which says it in its own words: "signedOut"
    // when the server ended the sign-in, "online" when the online account's ran out, "" for none.
    property string authNoticeKind: ""
    property int acquisitionUnreadCount: 0
    property var seenAcquisitionIds: ({})

    // ---- destinations ----
    readonly property var sections: ({ "home": "all", "movies": "movies", "series": "series", "anime": "anime" })
    readonly property var labels: ({
        "home": "Home", "movies": "Movies", "series": "TV Shows", "anime": "Anime", "live": "Live TV",
        "find_media": "Find & Add", "acquisition": "Downloads", "extensions": "Add-ons", "settings": "Settings"
    })
    property string current: "home"
    property var cameFrom: []                   // destinations left on the way here, the latest last
    property var stacks: ({})                   // destination -> its page stack, for those opened so far
    readonly property StackView currentStack: stacks[current] || null
    readonly property Item topItem: currentStack ? currentStack.currentItem : null
    readonly property string topName: topItem ? String(topItem.objectName) : ""
    // Pages that take the whole window.
    readonly property bool covered: topName === "connectView" || topName === "marketplaceSetupView"
                                    || topName === "livePlayerView" || topName === "playerView"
    // The sidebar entry to light: by the kind of page on top, as in the classic frame, and
    // otherwise the destination you are in.
    readonly property string lit: {
        var name = topName
        if (name === "homeView") {
            var section = topItem.sectionFilter
            return section === "movies" || section === "series" || section === "anime" ? section : "home"
        }
        if (name === "settingsView" || name === "settingsPage") return "settings"
        if (name === "findMediaView") return "find_media"
        if (name === "liveView" || name === "liveDetailsView" || name === "livePlayerView") return "live"
        if (name === "acquisitionView" || name === "acquisitionReviewView") return "acquisition"
        if (name === "communityMarketplaceView" || name === "extensionsView"
                || name === "advancedExtensionsView" || name === "extensionControlView") return "extensions"
        return current
    }
    readonly property int topInset: Math.round(titleBarInset)
    // The page each entry opens, by object name. A click on an entry whose own page is already
    // on top does nothing, wherever that page was opened from: the classic frame's rule.
    readonly property var ownPage: ({
        "live": "liveView", "find_media": "findMediaView", "acquisition": "acquisitionView",
        "extensions": "extensionsView", "settings": "settingsPage"
    })
    // Signed out while in the classic Settings page. The pages are thrown away when the person
    // leaves it, not under their hands: typing a new server address there signs them out at the
    // first letter. The classic frame leaves them in Settings as well.
    property bool resetWaiting: false
    // The server the kept pages were built for, to tell "signed in again where I was" from
    // "signed in somewhere else".
    property string pagesServer: ""
    // The destination asked for while a stored sign-in was still on its way back.
    property string openWhenSignedIn: ""
    // How long a stored sign-in for a newly chosen server is waited for before the sign-in page
    // is shown after all. The client gives each request of a renewal 20 seconds, so the renewal
    // may still be out when this wait ends.
    property int storedSignInWait: 8000
    Timer {
        id: storedSignInTimer
        objectName: "storedSignInTimer"
        interval: Math.max(1, root.storedSignInWait)
        onTriggered: {
            if (root.resetWaiting && apiClient.authToken === "" && !root.inSettings()) {
                root.resetWaiting = false
                if (!apiClient.refreshInFlight && !apiClient.signInKeptUnanswered) {
                    // Nothing is under way and nothing is kept unanswered: the stored sign-in is
                    // given up, and the person signs in on the sign-in page. The client's log-out
                    // (which sends nothing when nobody is signed in) makes sure nothing of it can
                    // come later and put it over a sign-in made by hand, perhaps by another person.
                    apiClient.logout()
                }
                // Otherwise the renewal is still out, or the server did not answer it and the
                // client keeps that sign-in. A log-out here would throw the kept sign-in away.
                // The sign-in page shows its own wait for a renewal still out, or its calm line
                // for one left unanswered; the client's own limit ends a renewal still out as
                // unanswered, and the half-minute check brings the person in when the server is
                // back.
                root.resetIfSignedOut()
            }
        }
    }
    onTopNameChanged: checkWaiting()
    // A change of place moves no keyboard by itself: the place left is only hidden, and a hidden
    // item keeps the keyboard. So it is taken out at once, and once more a moment later for a
    // control that takes it back once while the frame is taking it (one that hands the keyboard on
    // as it loses it): the watch below does not act then. A page that took it back every time
    // would still keep it; no page does. The place now in sight gets back what was taken from it.
    onCurrentChanged: {
        checkWaiting()
        keyboardOutOfHiddenPlaces()
        Qt.callLater(root.keyboardOutOfHiddenPlaces)
        Qt.callLater(root.keyboardBackInPlace)
    }
    // Whatever takes the keyboard later in a place out of sight (an answer, a timer, a menu that
    // closes and gives it back to its button, the window coming back to the front) loses it again
    // at once.
    Window.onActiveFocusItemChanged: keyboardOutOfHiddenPlaces()

    // The pages, by what they are. A test may put stand-ins in pageSources.
    readonly property var defaultPageSources: ({
        "connect": "welcome/WelcomePage.qml",
        "setup": "addons/FirstStartPage.qml",
        "library": "HomePage.qml",
        "live": "live/LivePage.qml",
        "find_media": "find/FindPage.qml",
        "acquisition": "downloads/DownloadsPage.qml",
        "extensions": "addons/AddonsPage.qml",
        "addon": "addons/AddonPage.qml",
        "store": "addons/StorePage.qml",
        "settings": "settings/SettingsPage.qml",
        "player": "player/PlayerPage.qml",
        "liveSetup": "live/LiveSetupPage.qml"
    })
    property var pageSources: defaultPageSources
    function pageSource(kind) {
        var source = pageSources[kind]
        return typeof source === "string" ? Qt.resolvedUrl(source) : source
    }
    // True while the two acquisition polls run: signed in, and not on the sign-in page.
    readonly property bool polling: acquisitionPoll.running

    function isLibrary(id) { return sections[id] !== undefined }

    // True when the client takes the signed-in person for the one who runs the server, the same
    // test the client makes before it asks for the add-on store's settings. The rights are read
    // by length and index, as any list from the client.
    function firstStartWanted() {
        var rights = apiClient.capabilities
        var count = rights ? Number(rights.length || 0) : 0
        var held = ({})
        for (var i = 0; i < count; ++i) {
            held[String(rights[i])] = true
        }
        return String(apiClient.authToken || "") !== ""
            && String(apiClient.homeRole || "") === "owner"
            && String(apiClient.activeProfileType || "") === "account"
            && held["settings_manage"] === true && held["extensions_manage"] === true
            && held["server_admin"] === true
    }

    // The first page of a destination. `gate` asks for Home to begin with the first start, as it
    // does at start and after signing in; only the person who runs the server gets it, everyone
    // else the library at once.
    function firstPage(id, stack, gate) {
        if (id === "home" && apiClient.authToken === "") {
            return { source: pageSource("connect"), properties: {
                stackView: stack, notice: root.authNotice, noticeKind: root.authNoticeKind } }
        }
        if (id === "home" && gate && firstStartWanted()) {
            return { source: pageSource("setup"), properties: { stackView: stack } }
        }
        if (isLibrary(id)) {
            return { source: pageSource("library"), properties: { stackView: stack, sectionFilter: sections[id] } }
        }
        if (id === "extensions") {
            return { source: pageSource("extensions"), properties: { stackView: stack, openLiveRequested: root.openLive } }
        }
        return { source: pageSource(id), properties: { stackView: stack } }
    }

    function seed(stack, id, gate) {
        var page = firstPage(id, stack, gate)
        stack.push(page.source, page.properties, StackView.Immediate)
        stack.seeded = true
    }

    // The stack of a destination, made on first use.
    function ensureStack(id, gate) {
        if (stacks[id]) {
            return stacks[id]
        }
        var stack = stackComponent.createObject(pages, {
            destination: id, hasBase: !isLibrary(id), frame: root, libraryPage: pageSource("library")
        })
        var all = Object.assign({}, stacks)
        all[id] = stack
        stacks = all
        seed(stack, id, gate === true)
        return stack
    }

    // What the page that pressed Play said about what it started, for the player's title: the
    // server's answer names no title. { mediaId, title, year, kind, art, episodeId, line, lines }.
    // A plain copy, so that nothing the page changes later reaches it.
    property var playing: ({})
    // Each note gets a stamp newer than the last; the player writes into playingUsed the stamp of
    // the note a playback began after, so a later failed start does not show an old note.
    property int playingStamp: 0
    property int playingUsed: 0
    function notePlaying(note) {
        if (!note) {
            playing = ({})
            return
        }
        var kept = JSON.parse(JSON.stringify(note))
        playingStamp += 1
        kept.stamp = playingStamp
        playing = kept
    }

    // Throws every page away and starts again at Home: the sign-in page when signed out.
    //
    // Every old place is hidden first. Each is shown by `destination === current`, so setting
    // current to "home" while the old Home still stood would show it again for an instant, and a
    // page shown again asks for what it shows: with the sign-in just gone, or under a new one.
    // Hiding a place ends that binding, so none of them comes back into sight.
    // The install under way is forgotten next, what was typed in its sheet first, and its sheet
    // closes. The keeper of episode names forgets after that, so nothing asked meanwhile is kept.
    function resetAll(gate) {
        var old = stacks
        for (var id in old) {
            old[id].visible = false
        }
        installStore.startAnew()
        playing = ({})
        resetWaiting = false
        openWhenSignedIn = ""
        pagesServer = String(apiClient.baseUrl || "")
        stacks = ({})
        cameFrom = []
        current = "home"
        // Often Home before as well, so no change of place is told: the old places, hidden and not
        // yet deleted, must not keep the keyboard.
        keyboardOutOfHiddenPlaces()
        for (var gone in old) {
            old[gone].destroy()
        }
        episodeNames.forget()
        ensureStack("home", gate === true)
        giveHomeTheKeyboard()
    }

    // Home's library page, made as the place's first page at the start or after a reset, holds
    // the keyboard itself, so keys reach it before any click. No control on it is ringed. The
    // sign-in page and the first start take the keyboard themselves and are left alone.
    function giveHomeTheKeyboard() {
        var stack = stacks["home"]
        var page = stack ? stack.currentItem : null
        if (current === "home" && page !== null && String(page.objectName) === "homeView") {
            page.forceActiveFocus()
        }
    }

    // Signed out from anywhere (a Settings button, a server change, a lost session): one
    // sign-in page, and nothing else left.
    function resetIfSignedOut() {
        if (apiClient.authToken !== "") {
            return
        }
        var onlySignIn = topName === "connectView" && current === "home" && Object.keys(stacks).length === 1
        if (!onlySignIn) {
            resetAll(false)
        }
    }

    // Signed out from anywhere but the classic Settings page. Usually that means the sign-in
    // page. The one other case: the rebuilt Settings page switched to another server, and the
    // app still holds a sign-in for that one. Then the stored sign-in is asked for, and its
    // answer settles it: that server's pages from the start, or the sign-in page if it has run
    // out. Showing the sign-in page at once would leave the person looking at it while the app
    // signed them in behind it.
    function afterSignOut() {
        if (apiClient.authToken !== "") {
            return
        }
        if (String(apiClient.baseUrl || "") !== pagesServer && apiClient.hasRefreshToken && topName !== "connectView") {
            resetWaiting = true
            maintainAuth()
            // The page left on screen belongs to the server just left and shows nothing now, so
            // the wait is said, and it has an end.
            toast("Signing in to the server you chose…", "", ({}))
            storedSignInTimer.restart()
            return
        }
        resetIfSignedOut()
    }

    // True while the classic Settings page, or a page it opened over itself, is showing.
    function inSettings() {
        var stack = currentStack
        if (!stack) {
            return false
        }
        for (var i = 0; i < stack.depth; ++i) {
            var page = stack.get(i, StackView.DontLoad)
            if (page && String(page.objectName) === "settingsView") {
                return true
            }
        }
        return false
    }

    function checkWaiting() {
        if (resetWaiting && !inSettings()) {
            Qt.callLater(resetAfterSettings)
        }
    }

    // The reset that waited for the person to leave Settings.
    function resetAfterSettings() {
        if (!resetWaiting || inSettings()) {
            return
        }
        if (apiClient.authToken !== "") {
            signedInAgain()
        } else if (apiClient.hasRefreshToken && topName !== "connectView") {
            // The app still holds a sign-in for this server (the person put the address back).
            // Ask for it now and keep waiting: its answer settles this, either way.
            maintainAuth()
        } else {
            resetWaiting = false
            resetIfSignedOut()
        }
    }

    // Signed in again while the reset waited, without the sign-in page. On the server the pages
    // were built for they are still good, and a click made meanwhile is carried out. On another
    // server everything starts again from the setup check, as after a restored session.
    function signedInAgain() {
        resetWaiting = false
        var wanted = openWhenSignedIn
        openWhenSignedIn = ""
        if (String(apiClient.baseUrl || "") !== pagesServer) {
            resetAll(true)
        } else if (wanted !== "") {
            open(wanted)
        }
    }

    // Asked to go somewhere while signed out. There is only the sign-in page to go to, unless a
    // stored sign-in can still bring the person back: then it is asked for, and they go where
    // they wanted when it has.
    function whenSignedOut(id) {
        if (resetWaiting && apiClient.hasRefreshToken && String(apiClient.baseUrl || "") === pagesServer) {
            openWhenSignedIn = id
            maintainAuth()
        } else {
            // Nothing to wait for, or the wait is for another server, whose pages do not exist
            // yet: the sign-in page, at once.
            storedSignInTimer.stop()
            resetAll(false)
        }
    }

    // A video must not go on playing in a destination that is no longer showing. If the stack
    // holds a player, with or without a page opened over it, the stack is taken back to the
    // page the player was opened from. Closing the player's page ends its session. True when a
    // player was closed.
    function closePlayers(stack) {
        if (!stack) {
            return false
        }
        for (var i = 1; i < stack.depth; ++i) {
            var page = stack.get(i, StackView.DontLoad)
            var name = page ? String(page.objectName) : ""
            if (name === "playerView" || name === "livePlayerView") {
                stack.pop(stack.get(i - 1, StackView.DontLoad), StackView.Immediate)
                return true
            }
        }
        return false
    }

    // Keys typed into a place out of sight would act on a page nobody sees: a download asked for,
    // a setting written, a film started. When the keyboard is in a stack of pages that is not the
    // place in sight, the frame takes it. Any stack but the one in sight counts, a stack thrown
    // away and not yet deleted too. The place in sight is read from `stacks` itself, not from
    // `currentStack` or a stack's `visible`, whose bindings may not have run yet. Nothing is
    // shown or ringed instead: the keyboard waits on the frame until a page or a click takes it.
    //
    // Left alone: a sheet, a menu or a question (drawn in the window's overlay, never in a
    // stack), the sidebar, the toolbar and the toasts, and a page covered by a player (it is in
    // the place in sight).
    //
    // The stack remembers the first control the frame takes the keyboard from while the place is
    // out of sight, and how that control had got it; later takes leave it as it is. That is the
    // control that held the keyboard at the change of place. When the keyboard was elsewhere at
    // the change (the toolbar's search, a menu, a window behind another), it is a control of the
    // hidden page that takes the keyboard later: the page's own choice of where it belongs.
    property bool takingKeyboard: false
    function keyboardOutOfHiddenPlaces() {
        if (takingKeyboard) {
            return
        }
        var at = root.Window.activeFocusItem
        var stack = null
        for (var item = at; item; item = item.parent) {
            if (item.parent === pages) {
                stack = item
                break
            }
        }
        if (stack === null || stack === stacks[current]) {
            return
        }
        takingKeyboard = true
        if (stack.keyboardTakenFrom === null) {
            stack.keyboardTakenHow = typeof at.focusReason === "number" ? at.focusReason : Qt.OtherFocusReason
            stack.keyboardTakenFrom = at
        }
        root.forceActiveFocus()
        takingKeyboard = false
    }

    // A place in sight again, a moment after the change (or at once, from Live TV's road): the
    // control the frame took the keyboard from gets it back, the way it had it, so a ring that
    // Tab had placed is there again and no new ring appears. Only when nobody took the keyboard
    // meanwhile (the page itself, Live TV's or Settings' road, a click): nobody means the keyboard
    // is on the frame, on the window itself or nowhere. And only when the control is still shown,
    // switched on and on the page on top: it may have been hidden or switched off, and a page may
    // have been put over it (still sliding in, so the page under it is still shown) or taken
    // away, while the place was out of sight. Otherwise the keyboard waits on the frame. True
    // when the control got the keyboard back.
    function keyboardBackInPlace() {
        var stack = stacks[current]
        if (!stack) {
            return false
        }
        var item = stack.keyboardTakenFrom
        var how = stack.keyboardTakenHow
        stack.keyboardTakenFrom = null
        stack.keyboardTakenHow = Qt.OtherFocusReason
        var window = root.Window.window
        var at = root.Window.activeFocusItem
        if (item === null || (at !== null && at !== root && !(window && at === window.contentItem))) {
            return false
        }
        var onTop = false
        for (var up = item; up; up = up.parent) {
            if (up === stack.currentItem) {
                onTop = true
                break
            }
        }
        if (onTop && item.visible && item.enabled) {
            item.forceActiveFocus(how)
            return true
        }
        return false
    }

    // A destination's first page was closed with its own Back button: return to where the
    // person came from. The destination is built again the next time it is opened.
    function leave(id) {
        var stack = stacks[id]
        if (!stack) {
            return
        }
        var all = Object.assign({}, stacks)
        delete all[id]
        var from = cameFrom.slice()
        var back = "home"
        while (from.length > 0) {
            var candidate = from.pop()
            if (candidate !== id && all[candidate]) {
                back = candidate
                break
            }
        }
        cameFrom = from
        stacks = all
        current = back
        stack.visible = false
        stack.destroy()
        ensureStack(back)
    }

    // Opens a destination, from the sidebar, a page or a tool.
    function open(id) {
        if (apiClient.authToken === "" && id !== current) {
            whenSignedOut(id)
            return
        }
        var fresh = false
        if (id === current && currentStack) {
            var firstDepth = isLibrary(id) ? 1 : 2
            if (currentStack.depth > firstDepth) {
                currentStack.pop(currentStack.get(firstDepth - 1))
            } else if (isLibrary(id)) {
                currentStack.clear()
                seed(currentStack, id, false)
                fresh = true
            }
        } else if (!isLibrary(id) && (topName === ownPage[id] || (id === "settings" && topName === "settingsView"))) {
            // This entry's own page is already on top, opened from where you are (the downloads
            // list opened from a film's page). Stay, as the classic frame does.
        } else {
            // A player closed here makes the page under it the one on top, and the stack hands
            // that page the keyboard; the change of place then takes it out, as from any page.
            closePlayers(currentStack)
            var from = cameFrom.slice()
            from.push(current)
            cameFrom = from
            fresh = !stacks[id]
            current = id
            ensureStack(id)
        }
        if (isLibrary(id) && !fresh) {
            // A click on a library entry has always asked for the library again. The page is
            // kept now, and its rows update in place. A page that asks for itself whenever it is
            // shown again is left to: it then knows which answer is its own.
            if (topItem === null || typeof topItem.refresh !== "function") {
                apiClient.fetchLibrary()
            }
        }
    }

    // ---- the classic frame's own functions, by the same names ----
    function showLibrarySection(section) {
        var id = section === "all" ? "home" : section
        if (apiClient.authToken === "") {
            whenSignedOut(id)
            return
        }
        open(id)
    }

    function goHome() {
        showLibrarySection("all")
    }

    // A page's "See all" for a kind: that entry, at its list, whatever was last open over it.
    function openLibraryList(section) {
        var id = section === "all" ? "home" : section
        // Back to the list first, while the entry is still out of sight: the list then asks for
        // the library itself when it is shown, and the frame has nothing to ask for.
        var stack = stacks[id]
        if (id !== current && stack && stack.depth > 1 && apiClient.authToken !== "") {
            stack.pop(stack.get(0, StackView.DontLoad), StackView.Immediate)
        }
        showLibrarySection(section)
    }

    function openInitialHome() {
        if (topName === "marketplaceSetupView") return
        resetAll(true)
    }

    // Live TV takes the keyboard when it is opened, from the sidebar or from a page: keys typed
    // next would otherwise go to the page left behind, which is out of sight. The page on top
    // gets it: Live TV itself, or one programme's page when the person left from there. A page
    // that becomes visible again is not told so by its stack, so the frame hands it over. When
    // the frame took the keyboard from a control of that page on the way out, that control gets
    // it back first, the way it had it: the page's own rule would put it on a card instead of the
    // control the person left (its Filter button, say). The page is handed it only otherwise.
    function openLive() {
        open("live")
        var stack = stacks["live"]
        var page = stack ? stack.currentItem : null
        var name = page !== null ? String(page.objectName) : ""
        if (current === "live" && (name === "liveView" || name === "liveDetailsView") && !keyboardBackInPlace()) {
            page.forceActiveFocus()
        }
    }

    // True while the sign-in page has a press of its own under way (a page without a store has
    // none): no renewal is asked for then, so that it never races a sign-in made by hand.
    function signInPageBusy() {
        if (topName !== "connectView" || topItem === null) {
            return false
        }
        var store = topItem.store
        return store !== undefined && store !== null && String(store.busy || "") !== ""
    }

    function maintainAuth() {
        if (apiClient.hasRefreshToken
                && !apiClient.refreshInFlight
                && !signInPageBusy()
                && (apiClient.authToken === "" || apiClient.accessTokenNearExpiry(60))) {
            apiClient.refreshAuth()
        }
    }

    function acquisitionItemId(item) {
        if (!item) {
            return ""
        }
        var directId = String(item.intentId || item.id || "")
        if (directId !== "") {
            return directId
        }
        return String(item.title || "") + "|" + String(item.stage || "")
    }

    function markCurrentAcquisitionSeen() {
        var items = apiClient.mediaAcquisitionItems || []
        var seen = seenAcquisitionIds || ({})
        for (var i = 0; i < items.length; ++i) {
            var id = acquisitionItemId(items[i])
            if (id !== "") {
                seen[id] = true
            }
        }
        seenAcquisitionIds = seen
        acquisitionUnreadCount = 0
    }

    function refreshAcquisitionUnread() {
        if (topName === "acquisitionView" || topName === "acquisitionReviewView") {
            markCurrentAcquisitionSeen()
            return
        }
        var items = apiClient.mediaAcquisitionItems || []
        var reviewRows = apiClient.acquisitionReviewReleases || []
        var seen = seenAcquisitionIds || ({})
        var unread = reviewRows.length
        for (var i = 0; i < items.length; ++i) {
            var id = acquisitionItemId(items[i])
            if (id !== "" && !seen[id]) {
                unread += 1
            }
        }
        acquisitionUnreadCount = unread
    }

    // The Downloads page asks for what it shows when it comes into sight, so nothing is asked
    // here.
    function openAcquisition() {
        open("acquisition")
        markCurrentAcquisitionSeen()
    }

    // One add-on's page, opened in the Add-ons place wherever it was asked for: the list first, the
    // add-on's page over it, so Back leads to the list and a second Back to where the person was.
    // Pages inside the Add-ons place may push on their own stack instead. The copy of the add-on,
    // when one is said (an add-on that can be set up more than once, as a Live TV source), is
    // handed to the add-on's page; without one the page opens as it always has.
    function openAddon(extensionId, instanceId) {
        var id = String(extensionId === undefined || extensionId === null ? "" : extensionId).trim()
        if (id === "") {
            return
        }
        var copy = String(instanceId === undefined || instanceId === null ? "" : instanceId).trim()
        if (apiClient.authToken === "") {
            open("extensions")              // the sign-in page, or the wait for a kept sign-in
            return
        }
        var kept = stacks["extensions"]
        var top = kept ? kept.currentItem : null
        if (kept && kept.depth === 3 && top !== null && String(top.objectName) === "extensionControlView"
                && String(top.extensionId) === id
                && (copy === "" || String(top.instanceId === undefined ? "" : top.instanceId) === copy)) {
            // That add-on's page (that copy's, when one is said) is already over the list: show
            // it as it was left.
            if (current !== "extensions") {
                open("extensions")
            }
            return
        }
        var properties = { stackView: null, extensionId: id }
        if (copy !== "") {
            properties.instanceId = copy
        }
        if (current === "extensions" && kept) {
            // In sight. Pages over the list are swapped for the add-on's page in one step, so the
            // list never comes on top on the way and reads nothing; over the list itself the page
            // slides in as any page does.
            properties.stackView = kept
            if (kept.depth > 2) {
                kept.replace(kept.get(2, StackView.DontLoad), pageSource("addon"), properties, StackView.Immediate)
            } else {
                kept.push(pageSource("addon"), properties)
            }
            return
        }
        if (topName === ownPage["extensions"]) {
            // The list of add-ons is on top here, opened from this place: open() stays, so nothing
            // is put out of sight either.
            return
        }
        // Out of sight. The place is made, or brought back to its list, and the add-on's page is
        // put over the list while the place is still hidden; only then does it come into sight.
        // The list is never shown on the way, so only the add-on's page reads.
        var stack = ensureStack("extensions")
        properties.stackView = stack
        if (stack.depth > 2) {
            stack.pop(stack.get(1, StackView.DontLoad), StackView.Immediate)
        }
        stack.push(pageSource("addon"), properties, StackView.Immediate)
        open("extensions")
    }

    // The add-on store, opened in the Add-ons place wherever it was asked for: the list first, the
    // store over it, so Back leads to the list. A filter, when given, says which of the server's
    // own add-ons to show first. Pages inside the Add-ons place push the store on their own stack
    // instead.
    function openStore(filter) {
        var f = filter || ({})
        var plain = { kind: said(f.kind), capability: said(f.capability), label: said(f.label) }
        if (apiClient.authToken === "") {
            open("extensions")              // the sign-in page, or the wait for a kept sign-in
            return
        }
        var kept = stacks["extensions"]
        var top = kept ? kept.currentItem : null
        if (kept && kept.depth === 3 && top !== null && String(top.objectName) === "communityMarketplaceView"
                && top.store !== undefined && plain.kind === "" && plain.capability === "") {
            // The store is already over the list: show it as it was left.
            if (current !== "extensions") {
                open("extensions")
            }
            return
        }
        var properties = { stackView: null, filter: plain }
        if (current === "extensions" && kept) {
            // In sight. Pages over the list are swapped for the store in one step, so the list never
            // comes on top on the way and reads nothing; over the list itself the store slides in.
            properties.stackView = kept
            if (kept.depth > 2) {
                kept.replace(kept.get(2, StackView.DontLoad), pageSource("store"), properties, StackView.Immediate)
            } else {
                kept.push(pageSource("store"), properties)
            }
            return
        }
        if (topName === ownPage["extensions"] && currentStack) {
            // The list of add-ons is on top here, opened from this place: open() would stay, so
            // the store goes over that list, on this stack.
            properties.stackView = currentStack
            currentStack.push(pageSource("store"), properties)
            return
        }
        // Out of sight. The place is made, or brought back to its list, and the store is put over
        // the list while the place is still hidden; only then does it come into sight.
        var stack = ensureStack("extensions")
        properties.stackView = stack
        if (stack.depth > 2) {
            stack.pop(stack.get(1, StackView.DontLoad), StackView.Immediate)
        }
        stack.push(pageSource("store"), properties, StackView.Immediate)
        open("extensions")
    }
    function said(value) {
        return value === undefined || value === null ? "" : String(value)
    }

    // Live TV set-up, in the Settings place over its first page, at one of its groups ("sources",
    // "who", "watching", "protect", "addresses", "keys", or "" for the top; any other word is the
    // top). The page already there is shown at that group; otherwise it is pushed over the
    // Settings page, in one step when the place is out of sight, so the Settings page never comes
    // into sight on the way and reads nothing. Back leads to Settings, and from there to where the
    // person was. Afterwards the keyboard is on the page itself, as openSettingsAt leaves it on
    // the Settings page: keys typed next would otherwise go to the page left behind. True when the
    // page was opened; signed out it is the Settings entry's road, and false.
    function openLiveSetup(group) {
        var wanted = said(group)
        if (["", "sources", "who", "watching", "protect", "addresses", "keys"].indexOf(wanted) < 0) {
            wanted = ""
        }
        if (apiClient.authToken === "") {
            open("settings")                // the sign-in page, or the wait for a kept sign-in
            return false
        }
        var kept = stacks["settings"]
        var top = kept ? kept.currentItem : null
        var page = null
        if (kept && kept.depth === 3 && top !== null && String(top.objectName) === "liveSetupPage") {
            // Already over Settings: shown as it was left, at the group asked.
            if (current !== "settings") {
                open("settings")
            }
            page = top
        } else if (current === "settings" && kept) {
            // In sight. A page over Settings is swapped for this one in one step; over Settings
            // itself it slides in as any page does, and is in sight while it slides.
            var here = { stackView: kept, group: wanted, keeper: settingsKeeper(kept) }
            if (kept.depth > 2) {
                kept.replace(kept.get(2, StackView.DontLoad), pageSource("liveSetup"), here, StackView.Immediate)
            } else {
                kept.push(pageSource("liveSetup"), here)
            }
            page = kept.currentItem
        } else {
            // Out of sight. The place is made, or brought back to its first page, and the page is
            // put over it while the place is still hidden; only then does it come into sight.
            var stack = ensureStack("settings")
            if (stack.depth > 2) {
                stack.pop(stack.get(1, StackView.DontLoad), StackView.Immediate)
            }
            stack.push(pageSource("liveSetup"), { stackView: stack, group: wanted, keeper: settingsKeeper(stack) },
                       StackView.Immediate)
            open("settings")
            page = stack.currentItem
        }
        if (page === null) {
            return false
        }
        if (typeof page.showGroup === "function") {
            page.showGroup(wanted)
        }
        page.forceActiveFocus()
        return true
    }
    // The keeper of Live TV set-up's notes that the Settings page owns, handed to set-up; none
    // when the Settings page has none.
    function settingsKeeper(stack) {
        var page = stack ? stack.get(1, StackView.DontLoad) : null
        return page && page.liveSetupKeeper !== undefined ? page.liveSetupKeeper : null
    }

    // Settings, at one of its rows: the place is brought back to its first page while out of
    // sight, then shown, and the row's group opens with the row brought into sight and lit for a
    // moment. Back leads to where the person was. True when the row's group was opened; a row
    // the person may not see is looked for and never shown. Afterwards the keyboard is on the
    // Settings page itself: the page left behind is out of sight, and keys typed there would go
    // nowhere the person can see.
    function openSettingsAt(rowName) {
        if (apiClient.authToken === "") {
            open("settings")                // the sign-in page, or the wait for a kept sign-in
            return false
        }
        var stack = stacks["settings"]
        if (stack && current !== "settings" && stack.depth > 2) {
            stack.pop(stack.get(1, StackView.DontLoad), StackView.Immediate)
        }
        open("settings")
        var opened = false
        var page = topItem
        if (page !== null && typeof page.openRow === "function") {
            opened = page.openRow(said(rowName)) === true
        }
        if (page !== null) {
            page.forceActiveFocus()
        }
        return opened
    }

    // Opens the install sheet for what was pressed: a row of the add-on store, a developer's file,
    // an add-on or a set from a list. While another install is under way the sheet shows that
    // one. A person the install store refuses gets no sheet. True when the sheet opened.
    function openInstall(request) {
        var before = installRefusals
        var begun = installStore.begin(request)
        if (installRefusals !== before) {
            return false
        }
        if (!begun && !installStore.unfinished) {
            return false
        }
        return showInstallSheet()
    }
    // Opens the sheet again on the install under way, for "See steps". True when it opened.
    function seeInstall() {
        if (installStore.kind === "") {
            return false
        }
        installStore.reopen()
        return showInstallSheet()
    }
    // The sheet is built the first time it is wanted, and kept.
    function showInstallSheet() {
        installSheetSlot.active = true
        var sheet = installSheetSlot.item
        if (sheet === null) {
            return false
        }
        sheet.open()
        return true
    }
    // A sign-out, a change of server or a change of profile: the install sheet goes at once, with
    // nothing of the install it showed, and is made again, empty, the next time it is wanted.
    // Every other close is the sheet's own, with its fade.
    function dropInstallSheet() {
        if (!installSheetSlot.active) {
            return
        }
        var sheet = installSheetSlot.item
        // A sheet already closed holds nothing and shows nothing: it is let go, and the keyboard is
        // left where it is.
        if (sheet === null || !sheet.visible) {
            installSheetSlot.active = false
            return
        }
        // The sheet is modal, so a control in the window's overlay that holds the keyboard now is
        // the sheet's own (or its question's). It is deleted only after the next turn, and holds
        // the keyboard until then.
        var window = root.Window.window
        var at = window ? window.activeFocusItem : null
        var inSheet = null
        for (var up = at; up !== null && up !== undefined; up = up.parent) {
            if (up === Overlay.overlay) {
                inSheet = at
                break
            }
        }
        keyboardInDroppedSheet = inSheet
        // Turning the Loader off deletes the sheet only a turn later, and a popup is not hidden
        // by it until then. So the sheet is closed first, with no fade, it and its question:
        // both are hidden at once with their dimmed layers, and the sheet's own closing empties
        // the typed keys and takes its question down while it still lives.
        if (sheet.question) {
            sheet.question.exit = null
        }
        sheet.exit = null
        sheet.close()
        installSheetSlot.active = false
        Qt.callLater(root.keyboardAfterSheet)
    }
    // Where the keyboard was in the sheet when the sheet went; empty once that control is deleted.
    property Item keyboardInDroppedSheet: null
    // The sheet that held the keyboard is gone: the page on top takes it, as after the sheet's own
    // close, but only when nobody holds it. A control of the dropped sheet not yet deleted is
    // nobody.
    function keyboardAfterSheet() {
        var window = root.Window.window
        var at = window ? window.activeFocusItem : null
        var leftInSheet = keyboardInDroppedSheet
        keyboardInDroppedSheet = null
        if (at !== null && at !== window.contentItem && at !== Overlay.overlay && at !== leftInSheet) {
            return
        }
        if (topItem !== null && topItem.visible) {
            topItem.forceActiveFocus()
        }
    }

    function showPlayer() {
        if (currentStack && topName !== "playerView") {
            currentStack.push(pageSource("player"), { stackView: currentStack })
        }
    }

    // The part of the server's address worth showing: its name or number, without "http://".
    function serverLabel(address) {
        var text = String(address || "")
        var start = text.indexOf("://")
        text = start >= 0 ? text.slice(start + 3) : text
        var end = text.indexOf("/")
        return end >= 0 ? text.slice(0, end) : text
    }

    function toast(text, detail, options) {
        toasts.show(text, detail, options)
    }

    function announce() {
        toasts.show("This is the new look", "", {
            tone: "info", action: "Go back",
            onAction: function() { root.lookRequested(false) }
        })
    }

    Component.onCompleted: {
        pagesServer = String(apiClient.baseUrl || "")
        ensureStack("home", apiClient.authToken !== "")
        giveHomeTheKeyboard()
    }

    // ---- behind everything: the window's colour and the ambient wash the glass frosts ----
    Item {
        id: behind
        anchors.fill: parent
        Rectangle { anchors.fill: parent; color: Tokens.base }
        // The picture of the page's featured title, when the page on top has one. It lies
        // behind the glass, so the sidebar and toolbar frost it, under the wash, and moves with the page. The
        // page only says which picture and how far it has scrolled; when the page goes, the
        // picture it had fades out where it was.
        HeroBackdrop {
            id: pageBackdrop
            objectName: "glasshouseBackdrop"
            readonly property bool wanted: !root.covered && root.topItem !== null
                                           && root.topItem.backdropSource !== undefined
                                           && String(root.topItem.backdropSource) !== ""
            property string shown: ""
            property real shift: 0
            // Each value stands by itself: whatever order Qt re-reads things in, a page that has
            // no picture leaves the last one in place.
            Binding {
                target: pageBackdrop; property: "shown"; when: pageBackdrop.wanted; restoreMode: Binding.RestoreNone
                value: root.topItem !== null && root.topItem.backdropSource !== undefined && String(root.topItem.backdropSource) !== ""
                       ? String(root.topItem.backdropSource) : pageBackdrop.shown
            }
            Binding {
                target: pageBackdrop; property: "shift"; when: pageBackdrop.wanted; restoreMode: Binding.RestoreNone
                value: root.topItem !== null && root.topItem.backdropShift !== undefined ? root.topItem.backdropShift : pageBackdrop.shift
            }
            source: shown
            width: behind.width; height: 430
            y: -Math.round(shift)
            fadeStart: 0.64; fadeEnd: 0.84
            opacity: wanted ? 1 : 0
            visible: opacity > 0 && y > -height
            Behavior on opacity { NumberAnimation { duration: 130 } }
        }
        // pools of colour, mostly behind the sidebar
        Glow { cx: 70; cy: 120; radius: 430; color: Qt.hsla(0.54, 0.80, 0.56, 0.34) }
        Glow { cx: 20; cy: behind.height * 0.62; radius: 400; color: Qt.hsla(0.62, 0.75, 0.50, 0.28) }
        Glow { cx: 140; cy: behind.height; radius: 440; color: Qt.hsla(0.68, 0.72, 0.52, 0.32) }
        Glow { cx: behind.width - 60; cy: behind.height + 80; radius: 620; color: Qt.hsla(0.65, 0.70, 0.45, 0.09) }
        // Over a film or live TV the strip under the window's buttons is black, as the picture's
        // edge is.
        // The sign-in page draws its own ground there, so nothing of the frame shows.
        // It takes no press, so the window is moved by it as before.
        Rectangle {
            objectName: "glasshouseTitleStrip"
            width: behind.width
            height: root.topInset
            color: "black"
            visible: (root.topName === "playerView" || root.topName === "livePlayerView") && height > 0
        }
    }

    // ---- the pages: right of the sidebar and below the toolbar, or the whole window ----
    Item {
        id: pages
        objectName: "glasshousePages"
        clip: true                              // what a page scrolls out of sight takes no clicks under the glass
        x: root.covered ? 0 : Tokens.sidebarW
        // The sign-in page and the first start run from the window's very top, under the window's
        // buttons; the other pages that take the whole window start below them.
        y: !root.covered ? Tokens.toolbarH
           : (root.topName === "connectView" || root.topName === "marketplaceSetupView") ? 0 : root.topInset
        width: parent.width - x
        height: parent.height - y
    }

    // Over the sign-in page and the first start the strip under the window's buttons moves the
    // window, as the empty part of the toolbar does. It draws nothing, and it lies above the pages
    // only for its drag: the DragHandler takes no press for itself, so a press in the strip still
    // reaches what lies beneath (the page's hills; the card keeps clear of the strip). Off the Mac
    // it has no height.
    Item {
        objectName: "glasshouseTitleDrag"
        width: parent.width
        height: root.topInset
        visible: (root.topName === "connectView" || root.topName === "marketplaceSetupView") && height > 0
        DragHandler { target: null; onActiveChanged: if (active && root.Window.window) root.Window.window.startSystemMove() }
    }

    Component {
        id: stackComponent
        DestinationStack {
            anchors.fill: parent
            visible: destination === root.current
            onEmptied: {
                var id = destination
                Qt.callLater(function() { root.leave(id) })
            }
        }
    }

    Toolbar {
        id: toolbar
        objectName: "glasshouseToolbar"
        visible: !root.covered
        x: Tokens.sidebarW
        width: parent.width - x
        source: behind
        title: root.topItem !== null && root.topItem.pageTitle ? root.topItem.pageTitle : (root.labels[root.lit] || "")
        // over a featured picture the bar is clearer, so the picture reads through the frost
        tintOpacity: root.topItem !== null && root.topItem.toolbarTint !== undefined ? root.topItem.toolbarTint : 0.50
        canGoBack: root.currentStack !== null && root.currentStack.depth > 1 && !root.currentStack.busy
        // The library pages search the library. Another page that has a search of its own says so
        // with `searchPlaceholder`, keeps what was typed in `searchQuery` and takes it through
        // `setSearchQuery`.
        readonly property bool pageSearches: root.topItem !== null && root.topName !== "homeView"
                                             && root.topItem.searchPlaceholder !== undefined
                                             && typeof root.topItem.setSearchQuery === "function"
        searchVisible: root.topName === "homeView" || pageSearches
        searchPlaceholder: pageSearches ? String(root.topItem.searchPlaceholder) : "Search your library"
        searchText: pageSearches ? String(root.topItem.searchQuery || "") : root.topName === "homeView" ? libraryModel.searchQuery : ""
        // A page that can be read again says so with refreshShown, and the frame puts its one
        // refresh button at the toolbar's right; while the page reads, a spinner takes its place.
        readonly property bool pageRefreshes: root.topItem !== null && root.topItem.refreshShown === true
                                              && typeof root.topItem.refreshNow === "function"
        items: [
            Item {
                objectName: "liveRefreshSlot"
                visible: toolbar.pageRefreshes
                width: 32; height: 32
                IconBtn {
                    objectName: "liveRefreshButton"
                    anchors.fill: parent
                    size: 32; variant: "filled"; icon: "refresh"; iconSize: 15
                    tabStop: true
                    label: root.topItem !== null && typeof root.topItem.refreshLabel === "string"
                           && root.topItem.refreshLabel !== "" ? root.topItem.refreshLabel : "Refresh"
                    visible: !(root.topItem !== null && root.topItem.refreshBusy === true)
                    onClicked: {
                        if (toolbar.pageRefreshes) {
                            root.topItem.refreshNow()
                        }
                    }
                }
                Rectangle {
                    objectName: "liveRefreshBusy"
                    visible: root.topItem !== null && root.topItem.refreshBusy === true
                    anchors.fill: parent; radius: Tokens.rControl
                    color: Tokens.fill; border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.08)
                    Spinner { anchors.centerIn: parent; size: 15; color: Tokens.text }
                }
            }
        ]
        onBack: root.currentStack.pop()
        onSearchEdited: function(text) {
            if ((root.topName === "homeView" || pageSearches) && typeof root.topItem.setSearchQuery === "function") {
                root.topItem.setSearchQuery(text)
            }
        }
        onDragStarted: if (root.Window.window) root.Window.window.startSystemMove()
    }

    Sidebar {
        id: sidebar
        objectName: "glasshouseSidebar"
        visible: !root.covered
        source: behind
        topInset: root.topInset
        current: root.lit
        downloadsBadge: root.acquisitionUnreadCount
        personName: String(apiClient.activeProfileName || "")
        serverLabel: root.serverLabel(apiClient.baseUrl)
        protectionState: String((apiClient.networkProtectionStatus || ({})).state || "")
        onHomeRequested: root.goHome()
        onMoviesRequested: root.showLibrarySection("movies")
        onSeriesRequested: root.showLibrarySection("series")
        onAnimeRequested: root.showLibrarySection("anime")
        onLiveRequested: root.openLive()
        onFindMediaRequested: root.open("find_media")
        onAcquisitionRequested: root.openAcquisition()
        onExtensionsRequested: root.open("extensions")
        onSettingsRequested: root.open("settings")
        onClassicLookRequested: root.lookRequested(false)
        onDragStarted: if (root.Window.window) root.Window.window.startSystemMove()
    }

    // One keeper of episode names for every page, so a page built again knows them at once.
    property alias episodeNames: episodeNames
    EpisodeNames { id: episodeNames }
    ToastHost {
        id: toasts
        source: behind
    }

    // ---- the one install at a time: its steps, wherever the person is ----
    readonly property alias installs: installStore
    InstallStore {
        id: installStore
        words: installText
        // True while the add-on store's page is the page in sight, so the install is checked at
        // the store's pace. Told from what is on top, here only; the store's page binds nothing.
        storeInSight: root.topItem !== null && root.topName === "communityMarketplaceView"
                      && root.topItem.store !== undefined
    }
    StoreText { id: installText }
    // How many times the install store refused the person, so that openInstall knows its own
    // press was refused.
    property int installRefusals: 0
    Connections {
        target: installStore
        function onRefused(kind) { root.installRefusals += 1 }
        // "Open it" in the sheet: the add-on's page, as any road to it.
        function onOpenAddonAsked(extensionId) { root.openAddon(extensionId) }
    }
    // The install sheet is centred on this layer, which fills the frame; the sheet itself is drawn
    // in the window's overlay, over every page.
    Item {
        id: installLayer
        objectName: "installSheets"
        anchors.fill: parent
        Loader {
            id: installSheetSlot
            objectName: "installSheetSlot"
            active: false
            sourceComponent: InstallSheet { parent: installLayer; store: installStore; frame: root }
        }
    }

    // ---- the classic frame's handlers ----
    Connections {
        target: apiClient
        function onAuthTokenChanged() {
            if (apiClient.authToken !== "") {
                storedSignInTimer.stop()
                apiClient.fetchMediaAcquisition()
                apiClient.fetchAcquisitionReleases("review_required", "", 50)
                if (!root.resetWaiting) {
                    // signed in on the sign-in page, which may have chosen another server: what
                    // the page said about the last sign-out is over
                    root.pagesServer = String(apiClient.baseUrl || "")
                    root.authNotice = ""
                    root.authNoticeKind = ""
                } else if (!root.inSettings() || String(apiClient.baseUrl || "") === root.pagesServer) {
                    root.signedInAgain()
                }
            } else {
                // First, so that nothing of the install is drawn over what comes next.
                root.dropInstallSheet()
                // A notice from while signed in (the online account's) is old by the next
                // sign-out. A notice about this sign-out is set after this, by onAuthExpired.
                root.authNotice = ""
                root.authNoticeKind = ""
                root.downloadsHeard = false
                root.playing = ({})
                root.seenAcquisitionIds = ({})
                root.acquisitionUnreadCount = 0
                if (root.inSettings()) {
                    root.resetWaiting = true
                } else {
                    // Later: the page that signed out may still be in the middle of its own steps.
                    Qt.callLater(root.afterSignOut)
                }
            }
        }
        function onMediaAcquisitionChanged() {
            if (apiClient.authToken !== "") {
                root.downloadsHeard = true
            }
            root.refreshAcquisitionUnread()
        }
        function onAcquisitionReviewChanged() {
            root.refreshAcquisitionUnread()
        }
        function onPlaybackStarted(info) {
            Qt.callLater(function() {
                console.log("playbackStarted", "session=" + String(info.session_id || ""), "mode=" + String(info.mode || ""))
                playerController.beginPlayback(info)
                root.showPlayer()
            })
        }
        function onPlaybackFailed(error) {
            Qt.callLater(function() {
                root.showPlayer()
            })
        }
        // "Sign out…" forgets the sign-in at once and tells the server in the background. If the
        // server could not be told, that sign-in still works there, and the person should know.
        function onServerToldOfSignOut(told, problem) {
            if (!told) {
                root.toast("Signed out on this computer",
                           "The server could not be told, so that sign-in still works there until it runs out.",
                           { tone: "warn" })
            }
        }
        function onAuthExpired(message) {
            root.resetWaiting = false           // the stored sign-in did not come back either
            storedSignInTimer.stop()
            root.openWhenSignedIn = ""
            playerController.endSession()
            sessionManager.clearAuth()
            root.seenAcquisitionIds = ({})
            root.acquisitionUnreadCount = 0
            // After the sign-in is cleared, which forgets any older notice.
            root.authNotice = message !== "" ? message : "Session expired. Please sign in again."
            root.authNoticeKind = "signedOut"
            root.goHome()
        }
        // Another profile of the account: the sign-in changes without a sign-out, and the install
        // sheet goes as at one.
        function onProfileSelected(profileId) {
            root.dropInstallSheet()
        }
        function onSessionRestored() {
            root.authNotice = ""
            root.authNoticeKind = ""
            apiClient.fetchMediaAcquisition()
            apiClient.fetchAcquisitionReleases("review_required", "", 50)
            root.openInitialHome()
        }
    }

    // True once the client has told of a downloads list in this sign-in. The client keeps its
    // last list across a sign-out and a change of server, so a page made or shown just after a
    // new sign-in must not take what the client holds until this is true.
    property bool downloadsHeard: false

    // The regular look at the downloads. It keeps the badge fresh with the server's default 12;
    // while the Downloads page is on top it asks for as many as that page shows.
    readonly property int acquisitionLimit: topName === "acquisitionView" || topName === "findMediaView" ? 50 : 12
    Timer {
        id: acquisitionPoll
        interval: 4000
        repeat: true
        running: apiClient.authToken !== "" && root.topItem !== null && root.topName !== "connectView"
        onTriggered: apiClient.fetchMediaAcquisition(root.acquisitionLimit)
    }

    Timer {
        id: acquisitionReviewPoll
        interval: 15000
        repeat: true
        running: apiClient.authToken !== "" && root.topItem !== null && root.topName !== "connectView"
        onTriggered: apiClient.fetchAcquisitionReleases("review_required", "", 50)
    }

    // The biggest pages of the new look are read and compiled in the background a moment after
    // the person is signed in, so that the first opening of a title, of Settings, of Downloads,
    // of the review page, of Find & Add, of the player or of the sign-in page after a sign-out
    // does not hold the window while their files are read.
    // Nothing is built from them here: a page is still made only when it is opened.
    property var warmedPages: []
    property var pagesToWarm: [Qt.resolvedUrl("details/DetailsPage.qml"), Qt.resolvedUrl("settings/SettingsPage.qml"), Qt.resolvedUrl("downloads/DownloadsPage.qml"), Qt.resolvedUrl("downloads/ReviewPage.qml"), Qt.resolvedUrl("find/FindPage.qml"), Qt.resolvedUrl("player/PlayerPage.qml"), Qt.resolvedUrl("welcome/WelcomePage.qml")]
    Timer {
        id: warmPages
        interval: 1200
        running: apiClient.authToken !== "" && root.warmedPages.length === 0 && root.topName !== "connectView"
        onTriggered: {
            var kept = []
            for (var i = 0; i < root.pagesToWarm.length; ++i) {
                kept.push(Qt.createComponent(root.pagesToWarm[i], Component.Asynchronous))
            }
            root.warmedPages = kept
        }
    }

    Timer {
        id: authExpiryPoll
        objectName: "authExpiryPoll"
        interval: 30000
        repeat: true
        running: apiClient.hasRefreshToken
        onTriggered: root.maintainAuth()
    }

    Connections {
        target: controlPlaneClient
        function onAuthExpired(message) {
            root.authNotice = message !== "" ? message : "Control plane session expired."
            root.authNoticeKind = "online"
            sessionManager.clearControlPlaneAuth()
            if (apiClient.authToken === "" && root.topName === "connectView") {
                // The sign-in page is showing: it is handed the notice in place. Going home would
                // build it again (whenSignedOut's resetAll), losing what was typed there and
                // starting its requests again. Cleared first, so that the page hears also the
                // same note handed a second time.
                root.topItem.notice = ""
                root.topItem.noticeKind = ""
                root.topItem.notice = root.authNotice
                root.topItem.noticeKind = root.authNoticeKind
                return
            }
            // An unrelated registry login expiring is not a decision to skip
            // the local owner's initial marketplace setup.
            if (apiClient.authToken === "" || root.topName !== "marketplaceSetupView") root.goHome()
        }
    }
}
