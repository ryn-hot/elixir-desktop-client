import QtQuick
import QtQuick.Controls
import QtTest
import Elixir 1.0
import Elixir.Testing 1.0
import "../../src/qml/glasshouse" as Glasshouse
import "../../src/qml/components" as Classic
import "../../src/qml/views" as Views
import "../../src/qml/glasshouse/welcome" as Welcome
import "support" as Support

// The Glasshouse frame: where each sidebar entry leads, that pages are kept when you leave them,
// that sign-in, setup and both players take the whole window, and that the sign-in, playback
// and badge rules of the classic frame still hold. Most tests use small stand-in pages; the last
// ones put the real Home screen and the real library model inside the frame.
TestCase {
    id: testCase
    name: "GlasshouseFrame"
    when: windowShown

    LibraryModel { id: libraryModel }

    QtObject {
        id: apiClient
        property string authToken: "token"
        property bool hasRefreshToken: false
        property bool refreshInFlight: false
        // True after a renewal of the kept sign-in got no answer: the kept sign-in is still held.
        property bool signInKeptUnanswered: false
        property string baseUrl: "http://192.168.1.20:44301"
        property string activeProfileName: ""
        property var networkProtectionStatus: ({})
        property var mediaAcquisitionItems: []
        property var acquisitionReviewReleases: []
        property int libraryFetches: 0
        property int acquisitionFetches: 0
        property int reviewFetches: 0
        signal mediaAcquisitionChanged()
        signal acquisitionReviewChanged()
        signal playbackStarted(var info)
        signal playbackFailed(var error)
        signal authExpired(string message)
        signal sessionRestored()
        signal loginSucceeded()
        signal serverToldOfSignOut(bool told, string problem)
        signal scanCompleted()
        signal libraryReceived(var items)
        signal requestFailed(string endpoint, string error)
        // what the frame's keeper of episode names listens for
        signal requestFinished(double ticket, bool ok, var result)
        signal episodeNamesReceived(string seasonId, var episodes)
        function fetchLibrary() { libraryFetches += 1; askedUnsigned() }
        property int nameFetches: 0
        function fetchEpisodeNames(seasonId) { nameFetches += 1; askedUnsigned() }
        // Asks for the library or for episode names made with nobody signed in. Such an ask goes
        // to the server with no sign-in, and the server refuses it. With refuseUnsigned on, the
        // refusal comes back a moment later as the client read every refusal before it was
        // corrected: as the server's sign-out. The real client no longer does that (a refusal of a
        // request that carried no sign-in is now only that request's failure), but this stand-in
        // keeps the old reading on purpose, so that these tests go on holding the frame's own
        // order: an unsigned ask they let through would show here as a note on the sign-in card.
        property int unsignedAsks: 0
        property bool refuseUnsigned: false
        function askedUnsigned() {
            if (authToken !== "") {
                return
            }
            unsignedAsks += 1
            if (refuseUnsigned && !refusal.running) {
                refusal.start()
            }
        }
        property Timer refusal: Timer {
            interval: 20
            onTriggered: apiClient.authExpired("This device was signed out.")
        }
        property int lastLimit: 0
        function fetchMediaAcquisition(limit) { acquisitionFetches += 1; lastLimit = limit === undefined ? 12 : limit }
        // What the rebuilt Downloads page reads and calls besides.
        property var mediaAcquisitionStatus: ({})
        property int protectionFetches: 0
        signal networkProtectionChanged()
        function fetchNetworkProtectionStatus() { protectionFetches += 1 }
        property double lastTicket: 0
        function beginRequestTicket() { lastTicket += 1; return lastTicket }
        function endRequestTicket(ticket) {}
        function fetchAcquisitionReleases(state, subscription, limit) { reviewFetches += 1 }
        function accessTokenNearExpiry(seconds) { return false }
        property int refreshes: 0
        // As the real client: one refresh at a time, over when the token is back.
        function refreshAuth() { refreshes += 1; refreshInFlight = true }
        // As the real client with nobody signed in: log-out sends nothing, drops what is under
        // way (a renewal among it) and forgets the stored sign-in.
        property int dropped: 0
        function logout() {
            if (authToken === "") {
                dropped += 1
                refreshInFlight = false
                hasRefreshToken = false
            }
        }
        onAuthTokenChanged: if (authToken !== "") refreshInFlight = false
        function runScan(forceMetadata) {}
        function startPlayback(mediaId, fileId) {}
        function startEpisodePlayback(mediaId, episodeId) {}

        // Who is signed in, as the client tells it: by default the person who runs the server,
        // so the first start is the first page after a gate.
        property string homeRole: "owner"
        property string activeProfileType: "account"
        property string activeProfileId: "profile-1"
        property var capabilities: ["settings_manage", "extensions_manage", "server_admin"]
        signal sessionStateChanged()
        signal profileSelected(string profileId)

        // What the frame's install store reads and calls. Every call is counted; nothing answers
        // by itself: a test ends a ticket with requestFinished.
        property bool marketplaceInstallationLoading: false
        property string marketplaceInstallationNotice: ""
        property var marketplaceInstallation: null
        property var marketplaceInstallationLastGood: null
        property var marketplaceInstallTargets: null
        property bool marketplaceInstallationHasOriginalStart: false
        property var marketplaceSearchResults: []
        property var extensionsInstalled: []
        property var extensionsStatusItems: []
        signal marketplaceInstallationViewChanged()     // marketplaceInstallationChanged is the property's own
        property int targetFetches: 0
        property int installReads: 0
        function fetchMarketplaceInstallTargets(extensionId, after) { targetFetches += 1 }
        function fetchMarketplaceDirectInstallTargets(after) { targetFetches += 1 }
        function fetchCurrentMarketplaceInstallation() { installReads += 1 }
        function pollMarketplaceInstallation() { installReads += 1 }
        // An add-on from a list, which needs no owner: counted, never answered by itself.
        property int sourceInstalls: 0
        function installExtensionSource(url, path) { sourceInstalls += 1 }
    }
    QtObject {
        id: sessionManager
        property int authCleared: 0
        property int controlPlaneCleared: 0
        function clearAuth() { authCleared += 1; apiClient.authToken = "" }
        function clearControlPlaneAuth() { controlPlaneCleared += 1 }
    }
    QtObject {
        id: controlPlaneClient
        signal authExpired(string message)
    }
    QtObject {
        id: playerController
        property int begun: 0
        property int ended: 0
        function beginPlayback(info) { begun += 1 }
        function endSession() { ended += 1 }
    }
    QtObject { id: liveCatalogModel }
    QtObject {
        id: livePlayerController
        property int routeExits: 0          // the times a player said the person left
        function routeExited() { routeExits += 1 }
    }

    Window {
        id: testWindow
        width: 1280
        height: 720
        visible: true

        Item {
            id: host
            anchors.fill: parent
        }
    }

    // A stand-in page: it holds what a classic page is handed and can do what one does.
    component Page: Item {
        property StackView stackView: null
        property string sectionFilter: "all"
        property string notice: ""
        property string noticeKind: ""
        property var liveModel: null
        property var client: null
        property var playerController: null
        property string serverBaseUrl: ""
        property var openLiveRequested: null
        property string extensionId: ""     // what an add-on's page is handed
        property string note: ""            // a test writes here, then checks the page was kept
        property string lastSearch: ""
        function setSearchQuery(text) { lastSearch = text }
        property int presses: 0             // clicks that reached the page
        TapHandler { onTapped: parent.presses += 1 }
        // What a page that can be read again offers the toolbar's refresh button.
        property bool refreshShown: false
        property bool refreshBusy: false
        property string refreshLabel: ""
        property int refreshes: 0
        function refreshNow() { refreshes += 1 }
    }
    Component { id: connectPage; Page { objectName: "connectView" } }
    Component { id: setupPage; Page { objectName: "marketplaceSetupView" } }
    Component { id: libraryPage; Page { objectName: "homeView" } }
    Component { id: livePage; Page { objectName: "liveView" } }
    Component { id: findPage; Page { objectName: "findMediaView" } }
    Component { id: downloadsPage; Page { objectName: "acquisitionView" } }
    Component { id: addonsPage; Page { objectName: "extensionsView" } }
    Component { id: settingsPage; Page { objectName: "settingsView" } }
    // The rebuilt Settings page, by its name and by what it tells the frame about its search.
    Component {
        id: rebuiltSettingsPage
        Page {
            objectName: "settingsPage"
            readonly property string searchPlaceholder: "Search settings"
            readonly property string searchQuery: lastSearch
            // The rows asked for, each with what was true at that moment.
            property var rowsOpened: []
            function openRow(rowName) {
                rowsOpened = rowsOpened.concat([{ row: rowName, depth: stackView ? stackView.depth : -1,
                                                  shown: stackView ? stackView.visible : false }])
                return testCase.rowAnswer
            }
            // The keeper of Live TV set-up's notes the page owns and hands to set-up.
            readonly property QtObject liveSetupKeeper: QtObject { objectName: "liveSetupKeeperStandIn" }
            // The times the page came into sight: a page that comes into sight reads.
            property int shownTimes: 0
            onVisibleChanged: if (visible) shownTimes += 1
        }
    }
    // Live TV set-up, by its name and by what the frame hands it and asks of it.
    Component {
        id: liveSetupStandIn
        Page {
            id: setup
            objectName: "liveSetupPage"
            property string group: ""
            property var keeper: null
            // The groups asked for, and for each whether the page was in sight at that moment.
            property var shown: []
            property var inSightAtShow: []
            function inSight() {
                for (var item = setup; item !== null; item = item.parent) {
                    if (!item.visible) {
                        return false
                    }
                }
                return setup.Window.window !== null
            }
            function showGroup(g) {
                shown = shown.concat([g])
                inSightAtShow = inSightAtShow.concat([inSight()])
            }
        }
    }
    // What the stand-in Settings page answers when a row is asked for: false, as the real page
    // answers for a row in a group the person may not see.
    property bool rowAnswer: true
    // The add-on store's page, by its name and its store.
    Component {
        id: storePage
        Page {
            objectName: "communityMarketplaceView"
            property var filter: null
            readonly property QtObject store: QtObject {}
        }
    }
    Component { id: playerPage; Page { objectName: "playerView" } }
    Component { id: livePlayerPage; Page { objectName: "livePlayerView" } }
    // Live TV as the rebuilt page offers itself to the toolbar: it can be read again.
    Component {
        id: refreshingLivePage
        Page { objectName: "liveView"; refreshShown: true; refreshLabel: "Refresh Live streams" }
    }
    // One programme's page, by its name.
    Component { id: programmePage; Page { objectName: "liveDetailsView" } }
    // Live TV as the rebuilt page hands the keyboard back when it becomes the page on top again:
    // a moment later, and only while it is really in sight (every item up to the window shown).
    Component {
        id: carefulLivePage
        Page {
            id: careful
            objectName: "liveView"
            property int takes: 0
            function inSight() {
                for (var item = careful; item !== null; item = item.parent) {
                    if (!item.visible) {
                        return false
                    }
                }
                return careful.Window.window !== null
            }
            function takeKeyboard() {
                if (inSight()) {
                    takes += 1
                    careful.forceActiveFocus()
                }
            }
            StackView.onActivated: Qt.callLater(careful.takeKeyboard)
        }
    }
    // A Live page that takes the keyboard back whenever it becomes the page on top, in sight or
    // not, at once and again a moment later.
    Component {
        id: blindLivePage
        Page {
            id: blind
            objectName: "liveView"
            function takeKeyboard() { blind.forceActiveFocus() }
            StackView.onActivated: {
                blind.forceActiveFocus()
                Qt.callLater(blind.takeKeyboard)
            }
        }
    }
    // The Live player, as it tells the Live connection that the person left: once, when the
    // page goes.
    Component {
        id: leavingLivePlayerPage
        Page {
            objectName: "livePlayerView"
            Component.onDestruction: livePlayerController.routeExited()
        }
    }
    Component { id: detailsPage; Page { objectName: "detailsView" } }
    Component { id: reviewPage; Page { objectName: "acquisitionReviewView" } }
    Component { id: advancedPage; Page { objectName: "advancedExtensionsView" } }
    Component { id: controlPage; Page { objectName: "extensionControlView" } }
    // An add-on's page that says which copy of the add-on it was opened for, as the real one does.
    Component {
        id: copyAddonPage
        Page {
            objectName: "extensionControlView"
            property var stackView: null
            property string extensionId: ""
            property string instanceId: ""
            property string note: ""
        }
    }
    Component { id: marketplacePage; Page { objectName: "communityMarketplaceView" } }

    // Stand-ins for the two Add-ons pages that count what the real ones read: each reads the
    // status once each time it comes into sight (in sight and signed in), the first time
    // included. The change of `active` can come before the page is complete, so a sighting is
    // counted once, whichever comes first.
    property int listReads: 0
    property int addonReads: 0
    Component {
        id: countedListPage
        Page {
            objectName: "extensionsView"
            readonly property bool active: visible && apiClient.authToken !== ""
            property bool inSight: false
            function sight() {
                if (active && !inSight) {
                    testCase.listReads += 1
                }
                inSight = active
            }
            onActiveChanged: sight()
            Component.onCompleted: sight()
        }
    }
    Component {
        id: countedAddonPage
        Page {
            objectName: "extensionControlView"
            readonly property bool active: visible && apiClient.authToken !== ""
            property bool inSight: false
            function sight() {
                if (active && !inSight) {
                    testCase.addonReads += 1
                }
                inSight = active
            }
            onActiveChanged: sight()
            Component.onCompleted: sight()
        }
    }

    readonly property var standIns: ({
        "connect": connectPage, "setup": setupPage, "library": libraryPage, "live": livePage,
        "find_media": findPage, "acquisition": downloadsPage, "extensions": addonsPage,
        "settings": settingsPage, "player": playerPage, "addon": controlPage, "store": storePage,
        "liveSetup": liveSetupStandIn
    })

    Component {
        id: frameComponent
        Glasshouse.Frame { anchors.fill: parent }
    }

    SignalSpy { id: lookSpy; signalName: "lookRequested" }
    SignalSpy { id: newLookSpy; signalName: "newLookRequested" }
    Component { id: classicSidebar; Classic.Sidebar { height: 700 } }

    function init() {
        apiClient.authToken = "token"
        apiClient.hasRefreshToken = false
        apiClient.refreshInFlight = false
        apiClient.signInKeptUnanswered = false
        apiClient.baseUrl = "http://192.168.1.20:44301"
        apiClient.activeProfileName = ""
        apiClient.networkProtectionStatus = ({})
        apiClient.mediaAcquisitionItems = []
        apiClient.acquisitionReviewReleases = []
        apiClient.libraryFetches = 0
        apiClient.nameFetches = 0
        apiClient.unsignedAsks = 0
        apiClient.refuseUnsigned = false
        apiClient.acquisitionFetches = 0
        apiClient.lastLimit = 0
        apiClient.mediaAcquisitionStatus = ({})
        apiClient.protectionFetches = 0
        apiClient.reviewFetches = 0
        apiClient.refreshes = 0
        sessionManager.authCleared = 0
        sessionManager.controlPlaneCleared = 0
        playerController.begun = 0
        playerController.ended = 0
        livePlayerController.routeExits = 0
        apiClient.homeRole = "owner"
        apiClient.activeProfileType = "account"
        apiClient.activeProfileId = "profile-1"
        apiClient.capabilities = ["settings_manage", "extensions_manage", "server_admin"]
        apiClient.marketplaceInstallationLoading = false
        apiClient.marketplaceInstallationNotice = ""
        apiClient.marketplaceInstallation = null
        apiClient.marketplaceInstallationLastGood = null
        apiClient.marketplaceInstallTargets = null
        apiClient.targetFetches = 0
        apiClient.installReads = 0
        apiClient.sourceInstalls = 0
        apiClient.marketplaceInstallationHasOriginalStart = false
        rowAnswer = true
        libraryModel.searchQuery = ""
        libraryModel.setItems([])
    }

    function makeFrame(pages) {
        var frame = createTemporaryObject(frameComponent, host, { pageSources: pages || standIns })
        verify(frame !== null)
        lookSpy.target = frame
        lookSpy.clear()
        return frame
    }

    // A frame past the first-run setup page, on Home, as after the setup check has passed.
    function frameOnHome() {
        var frame = makeFrame()
        compare(frame.topName, "marketplaceSetupView")
        frame.navigationStack.replace(libraryPage, { stackView: frame.navigationStack, sectionFilter: "all" }, StackView.Immediate)
        compare(frame.topName, "homeView")
        return frame
    }

    function child(frame, name) {
        var found = findChild(frame, name)
        verify(found !== null, "nothing called " + name)
        return found
    }

    function settle(frame) {
        tryVerify(function() { return frame.navigationStack !== null && !frame.navigationStack.busy })
    }

    function test_signed_out_starts_on_the_sign_in_page_alone() {
        apiClient.authToken = ""
        var frame = makeFrame()
        compare(frame.topName, "connectView")
        verify(frame.covered)
        verify(!child(frame, "glasshouseSidebar").visible)
        verify(!child(frame, "glasshouseToolbar").visible)
        compare(child(frame, "glasshousePages").x, 0)
        compare(child(frame, "glasshousePages").width, frame.width)
        verify(!frame.polling)                       // nothing is polled on the sign-in page
    }

    function test_signed_in_starts_with_the_setup_check_then_home() {
        var frame = makeFrame()
        compare(frame.topName, "marketplaceSetupView")
        verify(frame.covered)                        // the setup page takes the whole window, as before
        verify(frame.polling)
        frame.navigationStack.replace(libraryPage, { stackView: frame.navigationStack, sectionFilter: "all" }, StackView.Immediate)
        verify(!frame.covered)
        verify(child(frame, "glasshouseSidebar").visible)
        verify(child(frame, "glasshouseToolbar").visible)
        compare(frame.lit, "home")
        compare(child(frame, "glasshouseTitle").text, "Home")
        compare(child(frame, "glasshousePages").x, Glasshouse.Tokens.sidebarW)
        compare(child(frame, "glasshousePages").y, Glasshouse.Tokens.toolbarH)
    }

    function test_every_entry_opens_its_page_data() {
        return [
            { tag: "movies", row: "navigation_movies", page: "homeView", section: "movies", title: "Movies", word: "Movies" },
            { tag: "tv shows", row: "navigation_series", page: "homeView", section: "series", title: "TV Shows", word: "TV Shows" },
            { tag: "anime", row: "navigation_anime", page: "homeView", section: "anime", title: "Anime", word: "Anime" },
            { tag: "live", row: "navigation_live", page: "liveView", section: "", title: "Live TV", word: "Live TV" },
            { tag: "find", row: "navigation_find_media", page: "findMediaView", section: "", title: "Find & Add", word: "Find & Add" },
            { tag: "downloads", row: "navigation_acquisition", page: "acquisitionView", section: "", title: "Downloads", word: "Downloads" },
            { tag: "add-ons", row: "navigation_extensions", page: "extensionsView", section: "", title: "Add-ons", word: "Add-ons" },
            { tag: "settings", row: "navigation_settings", page: "settingsView", section: "", title: "Settings", word: "Settings" }
        ]
    }

    function test_every_entry_opens_its_page(data) {
        var frame = frameOnHome()
        var row = child(frame, data.row)
        compare(row.label, data.word)
        verify(!row.selected)
        mouseClick(row)
        settle(frame)
        compare(frame.topName, data.page)
        if (data.section !== "") {
            compare(frame.topItem.sectionFilter, data.section)
        }
        verify(frame.topItem.stackView === frame.navigationStack, "the page was not handed its own stack")
        verify(row.selected)
        verify(!child(frame, "navigation_home").selected)
        compare(child(frame, "glasshouseTitle").text, data.title)
        verify(!frame.covered)
    }

    function test_the_logo_goes_home() {
        var frame = frameOnHome()
        frame.open("settings")
        settle(frame)
        mouseClick(child(frame, "glasshouseBrand"))
        settle(frame)
        compare(frame.topName, "homeView")
        compare(frame.lit, "home")
    }

    function test_a_page_is_kept_when_you_go_elsewhere_and_come_back() {
        var frame = frameOnHome()
        var home = frame.topItem
        home.note = "scrolled half way down"
        frame.open("settings")
        settle(frame)
        var settings = frame.topItem
        settings.note = "a field half filled in"
        var settingsStack = frame.navigationStack
        settingsStack.push(detailsPage, { stackView: settingsStack })     // a page opened from Settings
        settle(frame)

        frame.open("home")
        settle(frame)
        verify(frame.topItem === home, "Home was built again")
        compare(home.note, "scrolled half way down")
        verify(!settingsStack.visible)               // a hidden page really is hidden, so its own timers stop

        frame.open("settings")
        settle(frame)
        verify(frame.navigationStack === settingsStack)
        compare(frame.topName, "detailsView")        // still on the page that was open there
        frame.navigationStack.pop()
        settle(frame)
        verify(frame.topItem === settings, "Settings was built again")
        compare(settings.note, "a field half filled in")
    }

    function test_clicking_where_you_are_goes_back_to_its_first_page() {
        var frame = frameOnHome()
        frame.open("movies")
        settle(frame)
        var films = frame.topItem
        frame.navigationStack.push(detailsPage, { stackView: frame.navigationStack })
        settle(frame)
        compare(frame.topName, "detailsView")
        compare(frame.lit, "movies")                 // a film's page keeps Movies lit
        var fetches = apiClient.libraryFetches

        mouseClick(child(frame, "navigation_movies"))
        settle(frame)
        verify(frame.topItem === films, "the films page was built again instead of returned to")
        compare(apiClient.libraryFetches, fetches + 1)   // and the library is asked for, as a click always did

        // On the first page already: a library page is built afresh, as every click did before.
        mouseClick(child(frame, "navigation_movies"))
        settle(frame)
        compare(frame.topName, "homeView")
        verify(frame.topItem !== films)
        compare(frame.topItem.sectionFilter, "movies")

        // Any other page is left alone, as before.
        frame.open("settings")
        settle(frame)
        var settings = frame.topItem
        mouseClick(child(frame, "navigation_settings"))
        settle(frame)
        verify(frame.topItem === settings)
    }

    function test_coming_back_to_a_library_page_asks_for_the_library_again() {
        var frame = frameOnHome()
        compare(apiClient.libraryFetches, 0)
        frame.open("settings")
        settle(frame)
        compare(apiClient.libraryFetches, 0)
        frame.open("home")
        settle(frame)
        compare(apiClient.libraryFetches, 1)         // the page is kept; its rows update in place
        frame.open("movies")                         // first visit: the page asks by itself when it is made
        settle(frame)
        compare(apiClient.libraryFetches, 1)
    }

    function test_back_on_a_first_page_returns_to_where_you_came_from() {
        var frame = frameOnHome()
        var back = child(frame, "glasshouseBack")
        verify(!back.enabled)                        // nowhere to go back to from Home
        frame.open("movies")
        settle(frame)
        var films = frame.topItem
        frame.open("settings")
        settle(frame)
        var settings = frame.topItem
        verify(back.enabled)

        // The page's own Back button pops its stack, as in the classic frame.
        frame.navigationStack.pop()
        tryCompare(frame, "current", "movies")
        settle(frame)
        verify(frame.topItem === films)

        // Settings is made anew the next time; the toolbar's Back does the same.
        frame.open("settings")
        settle(frame)
        verify(frame.topItem !== settings)
        mouseClick(back)
        tryCompare(frame, "current", "movies")

        // Back inside a destination closes the page on top.
        frame.navigationStack.push(detailsPage, { stackView: frame.navigationStack })
        settle(frame)
        verify(back.enabled)
        mouseClick(back)
        settle(frame)
        verify(frame.topItem === films)
        verify(!back.enabled)
    }

    function test_a_film_takes_the_whole_window_and_gives_it_back() {
        var frame = frameOnHome()
        frame.open("movies")
        settle(frame)
        var films = frame.topItem
        apiClient.playbackStarted({ session_id: "s1", mode: "direct" })
        tryCompare(frame, "topName", "playerView")
        settle(frame)
        compare(playerController.begun, 1)
        verify(frame.covered)
        verify(!child(frame, "glasshouseSidebar").visible)   // no glass over video
        verify(!child(frame, "glasshouseToolbar").visible)
        compare(child(frame, "glasshousePages").x, 0)
        compare(child(frame, "glasshousePages").height, frame.height)
        verify(frame.topItem.stackView === frame.navigationStack)
        var depth = frame.navigationStack.depth

        apiClient.playbackStarted({ session_id: "s2", mode: "direct" })   // a second start does not stack a second player
        wait(50)
        compare(frame.navigationStack.depth, depth)
        compare(playerController.begun, 2)

        frame.navigationStack.pop()                  // the player's own Back
        settle(frame)
        verify(frame.topItem === films)
        verify(!frame.covered)
        verify(child(frame, "glasshouseSidebar").visible)

        apiClient.playbackFailed({ message: "no stream" })   // a failed start opens the player too, to show why
        tryCompare(frame, "topName", "playerView")
        compare(playerController.begun, 2)
    }

    function test_the_live_player_takes_the_whole_window() {
        var frame = frameOnHome()
        frame.openLive()
        settle(frame)
        compare(frame.topName, "liveView")
        frame.navigationStack.push(livePlayerPage, { stackView: frame.navigationStack })
        settle(frame)
        verify(frame.covered)
        compare(frame.lit, "live")
        frame.navigationStack.pop()
        settle(frame)
        verify(!frame.covered)
    }

    function test_a_lost_session_leaves_only_the_sign_in_page() {
        var frame = frameOnHome()
        frame.open("settings")
        settle(frame)
        frame.open("movies")
        settle(frame)
        compare(Object.keys(frame.stacks).length, 3)

        apiClient.authExpired("Your session ended.")
        tryCompare(frame, "topName", "connectView")
        compare(frame.topItem.notice, "Your session ended.")
        compare(playerController.ended, 1)
        compare(sessionManager.authCleared, 1)
        compare(Object.keys(frame.stacks).length, 1)   // nothing of the old account is left behind
        compare(frame.current, "home")
        verify(frame.covered)
        var signIn = frame.topItem
        wait(50)
        verify(frame.topItem === signIn, "the sign-in page was built twice")

        // Signing in: the sign-in page clears its stack and opens the setup check, as it always has.
        apiClient.authToken = "new-token"
        frame.navigationStack.clear()
        frame.navigationStack.push(setupPage, { stackView: frame.navigationStack })
        settle(frame)
        compare(frame.topName, "marketplaceSetupView")
        compare(apiClient.acquisitionFetches, 1)     // a new token loads the badge's data

        apiClient.authToken = ""
        apiClient.authExpired("")
        tryCompare(frame, "topName", "connectView")
        compare(frame.topItem.notice, "Session expired. Please sign in again.")
    }

    function test_signing_out_from_a_page_resets_everything() {
        var frame = frameOnHome()
        frame.open("settings")
        settle(frame)
        // What Settings does when another server is chosen: sign out, then put the sign-in page
        // on the stack it holds.
        sessionManager.clearAuth()
        frame.navigationStack.clear()
        frame.navigationStack.push(connectPage, { stackView: frame.navigationStack })
        tryCompare(frame, "current", "home")
        tryCompare(frame, "topName", "connectView")
        compare(Object.keys(frame.stacks).length, 1)
        verify(frame.covered)
    }

    function test_signed_out_inside_settings_you_stay_until_you_leave() {
        var frame = frameOnHome()
        frame.open("find_media")
        settle(frame)
        frame.open("settings")
        settle(frame)
        var settings = frame.topItem
        // Typing a new server address in Settings signs you out at the first letter.
        apiClient.authToken = ""
        wait(50)
        verify(frame.topItem === settings, "Settings was closed under the person's hands")
        compare(Object.keys(frame.stacks).length, 3)
        verify(!frame.polling)
        compare(frame.acquisitionUnreadCount, 0)

        mouseClick(child(frame, "navigation_settings"))      // already there: stay
        wait(50)
        verify(frame.topItem === settings)

        mouseClick(child(frame, "navigation_find_media"))    // leaving: nothing of the old sign-in is kept
        tryCompare(frame, "topName", "connectView")
        compare(frame.current, "home")
        compare(Object.keys(frame.stacks).length, 1)
        var signIn = frame.topItem
        wait(50)
        verify(frame.topItem === signIn, "the sign-in page was built twice")
    }

    function test_signed_out_inside_settings_its_back_button_leads_to_sign_in() {
        var frame = frameOnHome()
        frame.open("settings")
        settle(frame)
        apiClient.authToken = ""
        wait(50)
        compare(frame.topName, "settingsView")
        frame.navigationStack.pop()                          // the page's own Back
        tryCompare(frame, "topName", "connectView")
        compare(frame.current, "home")
        compare(Object.keys(frame.stacks).length, 1)
    }

    function test_signed_out_inside_settings_its_own_pages_still_open() {
        var frame = frameOnHome()
        frame.open("settings")
        settle(frame)
        var stack = frame.navigationStack
        apiClient.authToken = ""
        stack.push(advancedPage, { stackView: stack })       // a page Settings opens over itself
        settle(frame)
        wait(50)
        compare(frame.topName, "advancedExtensionsView")     // still in Settings: nothing is thrown away yet
        compare(Object.keys(frame.stacks).length, 2)
        stack.pop()
        settle(frame)
        compare(frame.topName, "settingsView")
        mouseClick(child(frame, "navigation_live"))          // leaving
        tryCompare(frame, "topName", "connectView")
        compare(Object.keys(frame.stacks).length, 1)
    }

    function test_signed_in_on_another_server_inside_settings_starts_from_the_setup_check() {
        var frame = frameOnHome()
        frame.open("find_media")
        settle(frame)
        frame.open("settings")
        settle(frame)
        apiClient.authToken = ""
        apiClient.baseUrl = "http://192.168.1.99:44301"      // another server's address, typed in Settings
        apiClient.authToken = "token-there"                  // the app held a sign-in for it
        wait(50)
        compare(frame.topName, "settingsView")
        compare(Object.keys(frame.stacks).length, 3)
        mouseClick(child(frame, "navigation_home"))          // the pages kept are the other server's
        tryCompare(frame, "topName", "marketplaceSetupView")
        compare(Object.keys(frame.stacks).length, 1)
    }

    // The address is changed and put back: the app still holds its sign-in for that server and
    // gets it back by itself. The pages are still good, and a click made meanwhile is carried out.
    function test_a_stored_sign_in_coming_back_keeps_the_pages() {
        var frame = frameOnHome()
        frame.open("find_media")
        settle(frame)
        var find = frame.topItem
        frame.open("settings")
        settle(frame)
        var settings = frame.topItem
        apiClient.authToken = ""
        apiClient.hasRefreshToken = true
        mouseClick(child(frame, "navigation_find_media"))    // not yet signed in again: asked for, not thrown out
        wait(50)
        verify(frame.topItem === settings)
        compare(apiClient.refreshes, 1)
        compare(Object.keys(frame.stacks).length, 3)

        apiClient.authToken = "token-again"                  // the stored sign-in came back
        settle(frame)
        compare(frame.current, "find_media")                 // the click is carried out now
        verify(frame.topItem === find, "the kept page was thrown away although nothing changed")
        compare(Object.keys(frame.stacks).length, 3)
        verify(!frame.resetWaiting)

        // The same with Settings' own Back in between: back where you came from, then signed in.
        frame.open("settings")
        settle(frame)
        apiClient.authToken = ""
        frame.navigationStack.pop()
        tryCompare(frame, "current", "find_media")
        wait(50)
        verify(frame.topItem === find)
        compare(apiClient.refreshes, 2)
        verify(!frame.polling)
        apiClient.authToken = "token-once-more"
        verify(frame.topItem === find)
        verify(frame.polling)

        // And when the stored sign-in does not come back: the sign-in page, alone.
        frame.open("settings")
        settle(frame)
        apiClient.authToken = ""
        mouseClick(child(frame, "navigation_live"))
        wait(50)
        compare(frame.topName, "settingsView")
        apiClient.hasRefreshToken = false
        apiClient.authExpired("")
        tryCompare(frame, "topName", "connectView")
        compare(Object.keys(frame.stacks).length, 1)
        verify(!frame.resetWaiting)
        compare(frame.openWhenSignedIn, "")
    }

    function test_a_restored_session_runs_the_setup_check_again() {
        var frame = makeFrame()
        var setup = frame.topItem
        apiClient.sessionRestored()
        verify(frame.topItem === setup)              // already on it: left alone
        compare(apiClient.acquisitionFetches, 1)
        frame.navigationStack.replace(libraryPage, { stackView: frame.navigationStack }, StackView.Immediate)
        frame.open("settings")
        settle(frame)
        apiClient.sessionRestored()
        tryCompare(frame, "topName", "marketplaceSetupView")
        compare(Object.keys(frame.stacks).length, 1)
    }

    function test_a_registry_sign_in_running_out_goes_home_and_keeps_the_pages() {
        var frame = frameOnHome()
        var home = frame.topItem
        frame.open("settings")
        settle(frame)
        var settings = frame.topItem
        controlPlaneClient.authExpired("")
        settle(frame)
        compare(sessionManager.controlPlaneCleared, 1)
        compare(frame.authNotice, "Control plane session expired.")
        compare(frame.current, "home")
        verify(frame.topItem === home)
        frame.open("settings")
        settle(frame)
        verify(frame.topItem === settings, "the page you were on was thrown away")
    }

    function test_the_downloads_badge_counts_what_you_have_not_seen() {
        var frame = frameOnHome()
        var row = child(frame, "navigation_acquisition")
        apiClient.mediaAcquisitionItems = [{ intentId: "a" }, { id: "b" }, { title: "C", stage: "queued" }]
        apiClient.acquisitionReviewReleases = [{ id: "r1" }]
        apiClient.mediaAcquisitionChanged()
        compare(frame.acquisitionUnreadCount, 4)
        compare(row.badge, 4)
        var badgeText = findChild(row, "navBadge")
        verify(badgeText !== null)
        compare(badgeText.text, "4")
        frame.acquisitionUnreadCount = 120
        compare(badgeText.text, "99+")               // capped as the classic sidebar caps it
        frame.acquisitionUnreadCount = 4

        var fetches = apiClient.acquisitionFetches
        mouseClick(row)
        settle(frame)
        compare(frame.topName, "acquisitionView")
        compare(frame.acquisitionUnreadCount, 0)     // opening Downloads marks everything seen
        compare(row.badge, 0)
        // The page asks for what it shows when it comes into sight; the frame asks nothing itself.
        compare(apiClient.acquisitionFetches, fetches)
        compare(apiClient.reviewFetches, 0)

        apiClient.mediaAcquisitionItems = [{ intentId: "a" }, { id: "b" }, { id: "d" }]
        apiClient.mediaAcquisitionChanged()
        compare(frame.acquisitionUnreadCount, 0)     // still looking at them

        frame.open("home")
        settle(frame)
        apiClient.mediaAcquisitionItems = [{ intentId: "a" }, { id: "b" }, { id: "d" }, { id: "e" }]
        apiClient.acquisitionReviewChanged()
        compare(frame.acquisitionUnreadCount, 2)     // one new item and the review row

        apiClient.authToken = ""
        compare(frame.acquisitionUnreadCount, 0)
    }

    // The client keeps its last downloads list across a sign-out, so the frame says when a list
    // has been heard in THIS sign-in: a page takes what the client holds only then.
    function test_the_frame_says_when_downloads_were_heard_in_this_sign_in() {
        var frame = frameOnHome()
        compare(frame.downloadsHeard, false, "nothing heard yet")
        apiClient.mediaAcquisitionItems = [{ intentId: "a" }]
        apiClient.mediaAcquisitionChanged()
        compare(frame.downloadsHeard, true)
        apiClient.authToken = "renewed"                      // a renewed sign-in is the same sign-in
        compare(frame.downloadsHeard, true)
        apiClient.authToken = ""
        compare(frame.downloadsHeard, false, "signed out: what the client holds is the last sign-in's")
        apiClient.mediaAcquisitionChanged()                  // a late word while signed out counts for nothing
        compare(frame.downloadsHeard, false)
        apiClient.authToken = "token-again"
        compare(frame.downloadsHeard, false, "signed in again: still the old list until a new one is heard")
        apiClient.mediaAcquisitionItems = [{ intentId: "b" }]
        apiClient.mediaAcquisitionChanged()
        compare(frame.downloadsHeard, true)
    }

    // The regular look at the downloads asks for 12, enough for the badge, and for 50 while the
    // Downloads page is on top, which shows that many.
    function test_the_regular_look_asks_for_as_many_as_the_page_on_top_shows() {
        var frame = frameOnHome()
        compare(frame.acquisitionLimit, 12)
        tryVerify(function() { return apiClient.lastLimit === 12 }, 15000)   // the real 4-second look, with room on a busy machine
        frame.openAcquisition()
        settle(frame)
        compare(frame.topName, "acquisitionView")
        compare(frame.acquisitionLimit, 50)
        apiClient.lastLimit = 0
        tryVerify(function() { return apiClient.lastLimit === 50 }, 15000)
        // A page opened over Downloads shows no list: back to 12.
        frame.navigationStack.push(detailsPage, { stackView: frame.navigationStack })
        settle(frame)
        compare(frame.acquisitionLimit, 12)
        frame.navigationStack.pop()
        settle(frame)
        compare(frame.acquisitionLimit, 50)
        frame.open("home")
        settle(frame)
        compare(frame.acquisitionLimit, 12)
        // A downloads page opened from a title's page counts too.
        frame.navigationStack.push(downloadsPage, { stackView: frame.navigationStack })
        settle(frame)
        compare(frame.acquisitionLimit, 50)
        // Find & Add says where each result stands from the same list, so it gets 50 too.
        frame.open("home")
        settle(frame)
        compare(frame.acquisitionLimit, 12)
        frame.open("find_media")
        settle(frame)
        compare(frame.topName, "findMediaView")
        compare(frame.acquisitionLimit, 50)
    }

    // A classic page a stack still holds opens the pages the stack names: its "Review" opens
    // the rebuilt review page in this look, and a title opens the rebuilt title page.
    function test_a_stack_names_the_rebuilt_pages_for_the_classic_ones_it_holds() {
        var frame = frameOnHome()
        frame.open("find_media")
        settle(frame)
        var stack = frame.navigationStack
        verify(String(stack.reviewPage).indexOf("glasshouse/downloads/ReviewPage.qml") >= 0, String(stack.reviewPage))
        verify(String(stack.detailsPage).indexOf("glasshouse/details/DetailsPage.qml") >= 0, String(stack.detailsPage))
    }

    function test_open_acquisition_asks_for_nothing_itself() {
        var frame = frameOnHome()
        var fetches = apiClient.acquisitionFetches
        var reviews = apiClient.reviewFetches
        frame.openAcquisition()
        settle(frame)
        compare(frame.topName, "acquisitionView")
        compare(apiClient.acquisitionFetches, fetches)
        compare(apiClient.reviewFetches, reviews)
    }

    // The Downloads entry opens the rebuilt page, at the path the frame names for it, and the
    // page fits the frame: its title, its search, and the look that asks for 50 while it is on
    // top; the page asks for its list itself as it comes into sight.
    function test_the_downloads_entry_opens_the_rebuilt_page() {
        var frame = makeFrame(Object.assign({}, standIns, { acquisition: "downloads/DownloadsPage.qml" }))
        frame.navigationStack.replace(libraryPage, { stackView: frame.navigationStack, sectionFilter: "all" }, StackView.Immediate)
        compare(frame.topName, "homeView")
        var fetches = apiClient.acquisitionFetches
        mouseClick(child(frame, "navigation_acquisition"))
        settle(frame)
        compare(frame.topName, "acquisitionView")
        verify(frame.topItem.store !== undefined, "not the rebuilt page")
        verify(frame.topItem.stackView === frame.navigationStack)
        compare(child(frame, "glasshouseTitle").text, "Downloads")
        compare(frame.acquisitionLimit, 50)
        compare(apiClient.acquisitionFetches, fetches + 1)
        compare(apiClient.lastLimit, 50)
        compare(apiClient.reviewFetches, 0)          // the waiting list is the frame's to keep fresh, not the page's
        var search = child(frame, "glasshouseSearch")
        verify(search.visible)
        frame.topItem.setSearchQuery("ember")
        compare(search.text, "ember")
    }

    function test_a_downloads_page_opened_from_another_page_lights_downloads() {
        var frame = frameOnHome()
        frame.open("movies")
        settle(frame)
        var stack = frame.navigationStack
        stack.push(downloadsPage, { stackView: stack })      // "show this film's download"
        settle(frame)
        compare(frame.lit, "acquisition")
        compare(frame.current, "movies")
        verify(child(frame, "navigation_acquisition").selected)
        mouseClick(child(frame, "navigation_acquisition"))   // already on a downloads page: stay, as before
        settle(frame)
        verify(frame.navigationStack === stack)
        compare(frame.topName, "acquisitionView")
        mouseClick(child(frame, "navigation_movies"))        // Movies goes back to the films
        settle(frame)
        compare(frame.topName, "homeView")
    }

    function test_an_entry_still_opens_its_own_page_from_a_related_page_elsewhere_data() {
        return [
            { tag: "advanced add-on settings, opened from Settings", from: "settings", page: advancedPage,
              row: "navigation_extensions", to: "extensions", top: "extensionsView" },
            { tag: "an add-on's controls, opened from Find & Add", from: "find_media", page: controlPage,
              row: "navigation_extensions", to: "extensions", top: "extensionsView" },
            { tag: "the marketplace the first-run setup opens on Home", from: "home", page: marketplacePage,
              row: "navigation_extensions", to: "extensions", top: "extensionsView" },
            { tag: "a release review, opened from Find & Add", from: "find_media", page: reviewPage,
              row: "navigation_acquisition", to: "acquisition", top: "acquisitionView" },
            { tag: "a live player page reached from Downloads", from: "acquisition", page: livePlayerPage,
              row: "", to: "live", top: "liveView" }
        ]
    }

    // The entry is lit by the kind of page on top, but only its own page counts as "already
    // there". From a related page in another destination a click still goes to the entry's page.
    function test_an_entry_still_opens_its_own_page_from_a_related_page_elsewhere(data) {
        var frame = frameOnHome()
        if (data.from !== "home") {
            frame.open(data.from)
            settle(frame)
        }
        var stack = frame.navigationStack
        stack.push(data.page, { stackView: stack })
        settle(frame)
        var related = frame.topItem
        compare(frame.lit, data.to)
        if (data.row !== "") {
            mouseClick(child(frame, data.row))
        } else {
            frame.open(data.to)                              // a full-window page hides the sidebar
        }
        settle(frame)
        compare(frame.current, data.to)
        compare(frame.topName, data.top)
        verify(frame.navigationStack !== stack)
        if (data.to !== "live") {
            frame.open(data.from)                            // and the page you were on is kept
            settle(frame)
            verify(frame.topItem === related)
        }
    }

    function test_a_video_does_not_play_on_in_a_destination_you_left() {
        var frame = frameOnHome()
        frame.openLive()
        settle(frame)
        var live = frame.navigationStack
        live.push(livePlayerPage, { stackView: live })
        settle(frame)
        live.push(controlPage, { stackView: live })          // the provider's page, opened over the stream
        settle(frame)
        verify(!frame.covered)                               // the sidebar is back, with the stream under this page
        compare(live.depth, 4)
        mouseClick(child(frame, "navigation_settings"))
        settle(frame)
        compare(frame.current, "settings")
        compare(live.depth, 2)                               // the player and the page over it are closed
        compare(String(live.currentItem.objectName), "liveView")

        // A film playing when the registry sign-in runs out: going Home closes it too.
        frame.open("movies")
        settle(frame)
        var films = frame.navigationStack
        apiClient.playbackStarted({ session_id: "s1", mode: "direct" })
        tryCompare(frame, "topName", "playerView")
        settle(frame)
        controlPlaneClient.authExpired("")
        settle(frame)
        compare(frame.current, "home")
        compare(films.depth, 1)
        compare(String(films.currentItem.objectName), "homeView")
    }

    function test_add_ons_can_open_live() {
        var frame = frameOnHome()
        frame.open("extensions")
        settle(frame)
        verify(typeof frame.topItem.openLiveRequested === "function")
        frame.topItem.openLiveRequested()
        settle(frame)
        compare(frame.current, "live")
        compare(frame.topName, "liveView")
        verify(frame.topItem.stackView === frame.navigationStack)
    }

    // Live TV is the rebuilt page, handed its own stack and nothing else: it reads the Live
    // connection itself.
    function test_live_tv_is_the_rebuilt_one() {
        var frame = frameOnHome()
        compare(frame.defaultPageSources.live, "live/LivePage.qml")
        mouseClick(child(frame, "navigation_live"))
        settle(frame)
        compare(frame.topName, "liveView")
        compare(frame.navigationStack.depth, 2)              // over the place's empty base page
        verify(frame.topItem.stackView === frame.navigationStack)
        verify(frame.topItem.liveModel === null, "the page was handed the classic model")
        verify(frame.topItem.client === null, "the page was handed the client")
        verify(frame.topItem.playerController === null, "the page was handed the player")
        compare(frame.topItem.serverBaseUrl, "")
    }

    // Opened from the sidebar or from a page, Live TV takes the keyboard: keys typed next would
    // otherwise go to the page left behind, out of sight.
    function test_live_tv_takes_the_keyboard_when_opened() {
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        var frame = frameOnHome()
        var home = frame.topItem
        home.forceActiveFocus()
        tryCompare(testWindow, "activeFocusItem", home)
        mouseClick(child(frame, "navigation_live"))
        settle(frame)
        compare(frame.topName, "liveView")
        tryCompare(testWindow, "activeFocusItem", frame.topItem)

        // Again through Add-ons' "Open live TV", with Live TV kept from before.
        frame.open("extensions")
        settle(frame)
        frame.topItem.forceActiveFocus()
        tryCompare(testWindow, "activeFocusItem", frame.topItem)
        frame.topItem.openLiveRequested()
        settle(frame)
        compare(frame.topName, "liveView")
        tryCompare(testWindow, "activeFocusItem", frame.topItem)

        // A second click while in the place brings back its first page, with the keyboard.
        frame.navigationStack.push(detailsPage, { stackView: frame.navigationStack }, StackView.Immediate)
        frame.topItem.forceActiveFocus()
        mouseClick(child(frame, "navigation_live"))
        settle(frame)
        compare(frame.topName, "liveView")
        tryCompare(testWindow, "activeFocusItem", frame.topItem)
    }

    // True when the item lies inside the stack.
    function within(item, stack) {
        for (var at = item; at !== null && at !== undefined; at = at.parent) {
            if (at === stack) {
                return true
            }
        }
        return false
    }

    // Left with one programme's page on top and opened again, from the sidebar or from Add-ons'
    // "Open live TV": that page gets the keyboard, not the page of the place just left.
    function test_back_to_live_tv_with_a_programme_on_top_gives_that_page_the_keyboard() {
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        var frame = frameOnHome()
        frame.openLive()
        settle(frame)
        frame.navigationStack.push(programmePage, { stackView: frame.navigationStack }, StackView.Immediate)
        var programme = frame.topItem
        compare(programme.objectName, "liveDetailsView")
        programme.forceActiveFocus()
        tryCompare(testWindow, "activeFocusItem", programme)

        frame.open("find_media")
        settle(frame)
        var find = frame.topItem
        find.forceActiveFocus()
        tryCompare(testWindow, "activeFocusItem", find)
        mouseClick(child(frame, "navigation_live"))
        settle(frame)
        compare(frame.topName, "liveDetailsView")
        verify(frame.topItem === programme, "the programme's page was not kept")
        tryCompare(testWindow, "activeFocusItem", programme)

        // Again through Add-ons' "Open live TV".
        frame.open("extensions")
        settle(frame)
        frame.topItem.forceActiveFocus()
        tryCompare(testWindow, "activeFocusItem", frame.topItem)
        frame.topItem.openLiveRequested()
        settle(frame)
        compare(frame.topName, "liveDetailsView")
        tryCompare(testWindow, "activeFocusItem", programme)
    }

    // An add-on's page pushed over the Live player (to connect its account), and the person goes
    // elsewhere from the sidebar. The player is closed, which makes Live TV the page on top of its
    // hidden place again; a Live page that hands the keyboard back only while in sight leaves it
    // alone, and the keyboard does not end in the hidden place.
    function test_leaving_live_from_an_add_on_page_over_the_player_leaves_no_keyboard_behind() {
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        var frame = makeFrame(Object.assign({}, standIns, { live: carefulLivePage }))
        frame.navigationStack.replace(libraryPage, { stackView: frame.navigationStack, sectionFilter: "all" }, StackView.Immediate)
        frame.openLive()
        settle(frame)
        var live = frame.topItem
        var liveStack = frame.navigationStack
        tryCompare(testWindow, "activeFocusItem", live)
        var takesBefore = live.takes
        liveStack.push(livePlayerPage, { stackView: liveStack }, StackView.Immediate)
        liveStack.push(controlPage, { stackView: liveStack, extensionId: "sample.live" }, StackView.Immediate)
        frame.topItem.forceActiveFocus()
        tryCompare(testWindow, "activeFocusItem", frame.topItem)

        mouseClick(child(frame, "navigation_home"))
        settle(frame)
        compare(frame.current, "home")
        compare(liveStack.currentItem, live)                 // the player was closed
        verify(!liveStack.visible)
        wait(50)
        compare(live.takes, takesBefore, "the hidden Live page took the keyboard")
        verify(!within(testWindow.activeFocusItem, liveStack), "the keyboard stayed in the hidden Live place")
        compare(testWindow.activeFocusItem, frame, "the keyboard did not wait on the frame")
    }

    // The same road with a Live page that takes the keyboard back blindly, at once and a moment
    // later: the frame closes the player only once Live TV is out of sight, and hands the keyboard
    // on from a place it hides, so the keyboard still does not end in the hidden place.
    function test_leaving_live_over_the_player_keeps_the_keyboard_out_of_sight_whatever_the_page_does() {
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        var frame = makeFrame(Object.assign({}, standIns, { live: blindLivePage }))
        frame.navigationStack.replace(libraryPage, { stackView: frame.navigationStack, sectionFilter: "all" }, StackView.Immediate)
        frame.openLive()
        settle(frame)
        var live = frame.topItem
        var liveStack = frame.navigationStack
        liveStack.push(livePlayerPage, { stackView: liveStack }, StackView.Immediate)
        liveStack.push(controlPage, { stackView: liveStack, extensionId: "sample.live" }, StackView.Immediate)
        frame.topItem.forceActiveFocus()
        tryCompare(testWindow, "activeFocusItem", frame.topItem)

        mouseClick(child(frame, "navigation_find_media"))
        settle(frame)
        compare(frame.current, "find_media")
        compare(liveStack.currentItem, live)
        wait(50)
        verify(!within(testWindow.activeFocusItem, liveStack), "the keyboard stayed in the hidden Live place")
        compare(testWindow.activeFocusItem, frame, "the keyboard did not wait on the frame")
    }

    // Signed out with the Live player open: every page is thrown away, and the player tells the
    // Live connection once that the person left.
    function test_a_sign_out_with_the_live_player_open_ends_its_playback_once() {
        var frame = frameOnHome()
        frame.openLive()
        settle(frame)
        frame.navigationStack.push(leavingLivePlayerPage, { stackView: frame.navigationStack }, StackView.Immediate)
        compare(frame.topName, "livePlayerView")
        compare(livePlayerController.routeExits, 0)
        apiClient.authToken = ""
        apiClient.authExpired("")
        tryCompare(frame, "topName", "connectView")
        tryCompare(livePlayerController, "routeExits", 1)
        wait(50)
        compare(livePlayerController.routeExits, 1)
    }

    // The toolbar's refresh button with a page that names it with nothing, and a press that comes
    // when the page no longer offers a refresh.
    function test_the_toolbar_refresh_speaks_refresh_without_a_name_and_asks_only_when_offered() {
        var frame = makeFrame(Object.assign({}, standIns, { live: refreshingLivePage }))
        frame.navigationStack.replace(libraryPage, { stackView: frame.navigationStack, sectionFilter: "all" }, StackView.Immediate)
        frame.openLive()
        settle(frame)
        var page = frame.topItem
        var button = child(frame, "liveRefreshButton")
        page.refreshLabel = ""
        compare(button.label, "Refresh")
        compare(button.Accessible.name, "Refresh")
        button.clicked()
        compare(page.refreshes, 1)
        page.refreshShown = false
        button.clicked()
        compare(page.refreshes, 1, "a page that no longer offers a refresh was asked to read again")
    }

    // The toolbar's refresh button is the page's: shown when the page on top offers it, named by
    // it, pressing it reads the page again, and a spinner takes its place while the page reads.
    function test_the_toolbar_refresh_follows_the_page() {
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        var frame = makeFrame(Object.assign({}, standIns, { live: refreshingLivePage }))
        frame.navigationStack.replace(libraryPage, { stackView: frame.navigationStack, sectionFilter: "all" }, StackView.Immediate)
        var slot = child(frame, "liveRefreshSlot")
        var button = child(frame, "liveRefreshButton")
        var busy = child(frame, "liveRefreshBusy")
        verify(!slot.visible, "a page without refreshShown got the button")

        mouseClick(child(frame, "navigation_live"))
        settle(frame)
        var page = frame.topItem
        compare(page.objectName, "liveView")
        verify(slot.visible)
        verify(button.visible)
        verify(!busy.visible)
        compare(button.width, 32)
        compare(button.icon, "refresh")
        compare(button.label, "Refresh Live streams")
        compare(button.Accessible.name, "Refresh Live streams")
        waitForRendering(frame)
        mouseClick(button)
        compare(page.refreshes, 1)

        // While the page reads, the spinner, and nothing to press.
        page.refreshBusy = true
        verify(slot.visible)
        verify(!button.visible)
        verify(busy.visible)
        page.refreshBusy = false
        verify(button.visible)

        // Tab reaches it from the page.
        var probe = Qt.createQmlObject("import QtQuick; Item { width: 1; height: 1; activeFocusOnTab: true }", page)
        probe.forceActiveFocus()
        tryCompare(probe, "activeFocus", true)
        for (var i = 0; i < 6 && !button.activeFocus; ++i) {
            keyClick(Qt.Key_Tab)
        }
        verify(button.activeFocus, "Tab did not reach the refresh button")
        keyClick(Qt.Key_Space)
        compare(page.refreshes, 2)
        probe.destroy()

        // A page that stops offering it loses the button, and so does another place.
        page.refreshShown = false
        verify(!slot.visible)
        page.refreshShown = true
        verify(slot.visible)
        frame.open("find_media")
        settle(frame)
        verify(!slot.visible)
    }

    // ---- Add-ons and one add-on's page ----

    function test_the_add_ons_place_is_the_rebuilt_one() {
        var frame = makeFrame()
        compare(frame.defaultPageSources.extensions, "addons/AddonsPage.qml")
        compare(frame.defaultPageSources.addon, "addons/AddonPage.qml")
        // The other pages are where they were.
        compare(frame.defaultPageSources.live, "live/LivePage.qml")
        compare(frame.defaultPageSources.acquisition, "downloads/DownloadsPage.qml")
        compare(frame.defaultPageSources.settings, "settings/SettingsPage.qml")
        // The two pages are not read ahead.
        compare(frame.pagesToWarm.length, 7)
    }

    // The Add-ons stack seen from outside: the object names of its pages, bottom to top.
    function addOnsPages(frame) {
        var stack = frame.stacks["extensions"]
        var names = []
        for (var i = 0; stack && i < stack.depth; ++i) {
            var page = stack.get(i, StackView.DontLoad)
            names.push(page ? String(page.objectName) : "")
        }
        return names.join(",")
    }

    // Asked for from Downloads ("Open the add-on…"): the Add-ons place opens with the list first
    // and the add-on's page over it; Back leads to the list, then to Downloads as it was left.
    function test_an_add_on_opens_in_the_add_ons_place_from_elsewhere() {
        var frame = frameOnHome()
        frame.openAcquisition()
        settle(frame)
        var downloads = frame.navigationStack
        var list = frame.topItem
        list.note = "scrolled to the failed one"
        downloads.push(detailsPage, { stackView: downloads })        // a page opened over Downloads
        settle(frame)
        var over = frame.topItem
        compare(downloads.depth, 3)

        frame.openAddon("elixir.modules.debrid")
        settle(frame)
        compare(frame.current, "extensions")
        var stack = frame.navigationStack
        verify(stack === frame.stacks["extensions"])
        compare(stack.depth, 3)
        compare(addOnsPages(frame), "destinationBase,extensionsView,extensionControlView")
        compare(frame.topName, "extensionControlView")
        compare(frame.topItem.extensionId, "elixir.modules.debrid")
        verify(frame.topItem.stackView === stack, "the add-on's page was not handed its own stack")
        compare(frame.lit, "extensions")
        verify(child(frame, "navigation_extensions").selected)
        verify(!child(frame, "navigation_acquisition").selected)
        compare(child(frame, "glasshouseTitle").text, "Add-ons")
        // Downloads is left exactly as it was.
        verify(!downloads.visible)
        compare(downloads.depth, 3)
        verify(downloads.currentItem === over)

        var back = child(frame, "glasshouseBack")
        verify(back.enabled)
        mouseClick(back)
        settle(frame)
        compare(frame.current, "extensions")
        compare(frame.topName, "extensionsView")                     // the list of add-ons
        mouseClick(back)
        tryCompare(frame, "current", "acquisition")
        settle(frame)
        verify(frame.stacks["extensions"] === undefined, "the Add-ons place was kept after its Back")
        verify(frame.navigationStack === downloads)
        verify(frame.topItem === over)
        downloads.pop()
        settle(frame)
        verify(frame.topItem === list)
        compare(list.note, "scrolled to the failed one")
    }

    function test_an_add_on_opened_over_another_leaves_the_list_under_it_data() {
        return [
            { tag: "another add-on's page", page: controlPage, extensionId: "elixir.modules.nzbget" },
            { tag: "the page for fixing problems", page: advancedPage, extensionId: "" },
            { tag: "the classic list of what can be installed", page: addonsPage, extensionId: "" },
            { tag: "a part's page over its set's", page: controlPage, extensionId: "elixir.modules.debrid", deeper: true }
        ]
    }

    // The Add-ons place was kept with something over the list. An add-on asked for from Home
    // goes straight over the list: Back never leads to a page left there earlier.
    function test_an_add_on_opened_over_another_leaves_the_list_under_it(data) {
        var frame = frameOnHome()
        frame.open("extensions")
        settle(frame)
        var stack = frame.navigationStack
        var first = frame.topItem
        stack.push(data.page, { stackView: stack, extensionId: data.extensionId })
        settle(frame)
        if (data.deeper === true) {
            stack.push(controlPage, { stackView: stack, extensionId: "stack.98a1d7b3.radarr" })
            settle(frame)
        }
        frame.open("home")
        settle(frame)
        compare(frame.current, "home")

        frame.openAddon("elixir.modules.debrid")
        settle(frame)
        compare(frame.current, "extensions")
        verify(frame.navigationStack === stack, "the Add-ons place was built again")
        compare(stack.depth, 3)
        verify(stack.get(1, StackView.DontLoad) === first, "the list was built again")
        compare(frame.topName, "extensionControlView")
        compare(frame.topItem.extensionId, "elixir.modules.debrid")
        mouseClick(child(frame, "glasshouseBack"))
        settle(frame)
        verify(frame.topItem === first)
    }

    // The same add-on asked for again: its page is shown as it was left, not built again.
    function test_the_same_add_on_already_open_is_shown_as_it_was() {
        var frame = frameOnHome()
        frame.open("find_media")
        settle(frame)
        frame.openAddon("elixir.modules.debrid")
        settle(frame)
        var page = frame.topItem
        page.note = "a key half typed"
        frame.open("find_media")
        settle(frame)
        compare(frame.current, "find_media")

        frame.openAddon(" elixir.modules.debrid ")
        settle(frame)
        compare(frame.current, "extensions")
        verify(frame.topItem === page, "the add-on's page was built again")
        compare(page.note, "a key half typed")
        compare(frame.navigationStack.depth, 3)

        // And while it is in sight, the same: nothing moves.
        frame.openAddon("elixir.modules.debrid")
        settle(frame)
        verify(frame.topItem === page)
        compare(frame.navigationStack.depth, 3)
    }

    // Inside the Add-ons place: from the list, the add-on's page goes over it; another add-on
    // asked for while one is shown takes its place over the list.
    function test_an_add_on_opened_inside_the_add_ons_place_replaces_the_one_shown() {
        var frame = frameOnHome()
        frame.open("extensions")
        settle(frame)
        var stack = frame.navigationStack
        var first = frame.topItem
        frame.openAddon("elixir.modules.qbittorrent")
        settle(frame)
        compare(stack.depth, 3)
        compare(frame.topItem.extensionId, "elixir.modules.qbittorrent")
        var shown = frame.topItem

        frame.openAddon("elixir.modules.nzbget")
        settle(frame)
        verify(frame.navigationStack === stack)
        compare(stack.depth, 3)
        verify(stack.get(1, StackView.DontLoad) === first)
        verify(frame.topItem !== shown)
        compare(frame.topItem.extensionId, "elixir.modules.nzbget")
        frame.navigationStack.pop()
        settle(frame)
        verify(frame.topItem === first)
    }

    // Signed out, an add-on asked for does what the Add-ons entry does: the sign-in page, or
    // the wait for a kept sign-in, which then opens Add-ons.
    function test_an_add_on_asked_for_while_signed_out_shows_the_sign_in_page() {
        var frame = frameOnHome()
        frame.open("settings")
        settle(frame)
        var settings = frame.topItem
        apiClient.authToken = ""
        apiClient.hasRefreshToken = true
        frame.openAddon("elixir.modules.debrid")
        wait(50)
        verify(frame.topItem === settings)
        compare(apiClient.refreshes, 1)
        compare(frame.openWhenSignedIn, "extensions")
        apiClient.authToken = "token-again"
        settle(frame)
        compare(frame.current, "extensions")
        compare(frame.topName, "extensionsView")
        compare(frame.navigationStack.depth, 2)

        // With nothing kept to wait for: the sign-in page, alone.
        frame.open("settings")
        settle(frame)
        apiClient.authToken = ""
        apiClient.hasRefreshToken = false
        frame.openAddon("elixir.modules.debrid")
        tryCompare(frame, "topName", "connectView")
        compare(frame.current, "home")
        compare(Object.keys(frame.stacks).length, 1)
    }

    function frameWithCopies() {
        var frame = makeFrame(Object.assign({}, standIns, { "addon": copyAddonPage }))
        frame.navigationStack.replace(libraryPage, { stackView: frame.navigationStack, sectionFilter: "all" }, StackView.Immediate)
        return frame
    }

    // Asked for with the copy of the add-on (Live TV's "Connect…"): the add-on's page is opened
    // for that copy; asked for without one, the page has none, as before.
    function test_an_add_on_opened_for_one_copy_is_handed_that_copy() {
        var frame = frameWithCopies()
        frame.open("find_media")
        settle(frame)
        frame.openAddon("elixir.live.iptv", " copy-two ")
        settle(frame)
        compare(frame.current, "extensions")
        compare(frame.navigationStack.depth, 3)
        compare(frame.topName, "extensionControlView")
        compare(frame.topItem.extensionId, "elixir.live.iptv")
        compare(frame.topItem.instanceId, "copy-two")

        frame.open("find_media")
        settle(frame)
        frame.openAddon("elixir.modules.debrid")
        settle(frame)
        compare(frame.topItem.extensionId, "elixir.modules.debrid")
        compare(frame.topItem.instanceId, "")
    }

    // The same add-on open for one copy: asked for another copy, its page takes the place of the
    // one shown, out of sight or in sight; asked for the same copy, or with no copy said, the page
    // is shown as it was left.
    function test_another_copy_of_the_add_on_open_replaces_the_page() {
        var frame = frameWithCopies()
        frame.open("find_media")
        settle(frame)
        frame.openAddon("elixir.live.iptv", "copy-one")
        settle(frame)
        var stack = frame.navigationStack
        var list = stack.get(1, StackView.DontLoad)
        var first = frame.topItem
        first.note = "a key half typed"

        frame.open("find_media")
        settle(frame)
        frame.openAddon("elixir.live.iptv", "copy-one")
        settle(frame)
        verify(frame.topItem === first, "the same copy's page was built again")
        compare(first.note, "a key half typed")

        frame.open("find_media")
        settle(frame)
        frame.openAddon("elixir.live.iptv")
        settle(frame)
        verify(frame.topItem === first, "with no copy said, the open page was built again")

        frame.open("find_media")
        settle(frame)
        frame.openAddon("elixir.live.iptv", "copy-two")
        settle(frame)
        compare(frame.current, "extensions")
        verify(frame.navigationStack === stack)
        compare(stack.depth, 3)
        verify(stack.get(1, StackView.DontLoad) === list)
        verify(frame.topItem !== first, "the other copy's page was not opened")
        compare(frame.topItem.instanceId, "copy-two")
        var second = frame.topItem

        // In sight: the other copy takes its place over the list too.
        frame.openAddon("elixir.live.iptv", "copy-one")
        settle(frame)
        compare(stack.depth, 3)
        verify(stack.get(1, StackView.DontLoad) === list)
        verify(frame.topItem !== second)
        compare(frame.topItem.instanceId, "copy-one")
        stack.pop()
        settle(frame)
        verify(frame.topItem === list)
    }

    function test_an_add_on_without_an_id_opens_nothing() {
        var frame = frameOnHome()
        var home = frame.topItem
        frame.openAddon("")
        frame.openAddon("   ")
        frame.openAddon(undefined)
        frame.openAddon(null)
        settle(frame)
        compare(frame.current, "home")
        verify(frame.topItem === home)
        verify(frame.stacks["extensions"] === undefined)
    }

    function test_an_add_on_opened_reads_the_status_once_data() {
        return [
            { tag: "from elsewhere, the Add-ons place not yet made", made: false, shown: "", inside: false,
              reads: 1, backReads: 1 },
            { tag: "from elsewhere, the list on top", made: true, shown: "", inside: false,
              reads: 1, backReads: 1 },
            { tag: "from elsewhere, another add-on open", made: true, shown: "elixir.modules.nzbget", inside: false,
              reads: 1, backReads: 1 },
            { tag: "inside, another add-on open", made: true, shown: "elixir.modules.nzbget", inside: true,
              reads: 1, backReads: 1 },
            // The same add-on's page brought back from elsewhere reads as it comes into sight;
            // the list under it reads nothing.
            { tag: "from elsewhere, the same add-on open", made: true, shown: "elixir.modules.debrid", inside: false,
              reads: 1, backReads: 1, same: true },
            { tag: "inside, the same add-on open", made: true, shown: "elixir.modules.debrid", inside: true,
              reads: 0, backReads: 1, same: true }
        ]
    }

    // Opening an add-on reads the status once, by the add-on's page: the list under it never
    // comes into sight on the way, not even for an instant. Back to the list reads once more.
    function test_an_add_on_opened_reads_the_status_once(data) {
        var pages = Object.assign({}, standIns, { "extensions": countedListPage, "addon": countedAddonPage })
        var frame = makeFrame(pages)
        frame.navigationStack.replace(libraryPage, { stackView: frame.navigationStack, sectionFilter: "all" }, StackView.Immediate)
        if (data.made) {
            frame.open("extensions")
            settle(frame)
            if (data.shown !== "") {
                frame.openAddon(data.shown)
                settle(frame)
            }
        }
        if (!data.inside) {
            frame.open("find_media")
            settle(frame)
        }
        var before = data.same ? frame.stacks["extensions"].currentItem : null
        var cameFrom = frame.cameFrom.slice()
        listReads = 0
        addonReads = 0

        frame.openAddon("elixir.modules.debrid")
        compare(listReads, 0, "the list read the status in the same turn")
        settle(frame)
        compare(listReads, 0, "the list came into sight on the way")
        compare(addonReads, data.reads)
        compare(frame.current, "extensions")
        compare(frame.navigationStack.depth, 3)
        compare(addOnsPages(frame), "destinationBase,extensionsView,extensionControlView")
        compare(frame.topItem.extensionId, "elixir.modules.debrid")
        if (data.same) {
            verify(frame.topItem === before, "the add-on's page was built again")
        }
        compare(frame.lit, "extensions")
        verify(child(frame, "navigation_extensions").selected)
        compare(child(frame, "glasshouseTitle").text, "Add-ons")
        if (data.inside) {
            compare(frame.cameFrom, cameFrom)
        } else {
            compare(frame.cameFrom, cameFrom.concat(["find_media"]))
        }

        // Back: the list comes into sight and reads once.
        listReads = 0
        var back = child(frame, "glasshouseBack")
        mouseClick(back)
        settle(frame)
        compare(frame.topName, "extensionsView")
        compare(listReads, data.backReads)
        compare(frame.lit, "extensions")
        compare(child(frame, "glasshouseTitle").text, "Add-ons")
        mouseClick(back)
        tryCompare(frame, "current", data.inside ? "home" : "find_media")
        settle(frame)
        verify(frame.stacks["extensions"] === undefined)
    }

    function test_the_foot_of_the_sidebar_says_only_what_is_known() {
        var frame = frameOnHome()
        compare(child(frame, "glasshousePersonName").text, "Signed in")
        compare(child(frame, "glasshouseServer").text, "192.168.1.20:44301")
        verify(!child(frame, "glasshouseProtection").visible)   // nothing is claimed until the server has said

        apiClient.activeProfileName = "Sam Okafor"
        compare(child(frame, "glasshousePersonName").text, "Sam Okafor")
        compare(frame.sidebarItem.initials("Sam Okafor"), "SO")
        compare(frame.sidebarItem.initials("sam"), "S")
        compare(frame.sidebarItem.initials("  "), "")
        compare(frame.sidebarItem.initials("\uD83D\uDE00 Sam"), "\uD83D\uDE00S")   // a name that begins with an emoji
        compare(frame.sidebarItem.initials("Sam (Admin)"), "SA")                      // brackets are not initials
        compare(frame.sidebarItem.initials("\u00DFam Okafor"), "SO")                  // one capital each, whatever the letter
        compare(frame.sidebarItem.initials("( )"), "")

        var states = {
            "protected": "Downloads are protected", "direct": "Downloads are not protected",
            "externally_managed": "Protection is set up outside Elixir", "blocked": "Downloads are blocked"
        }
        for (var state in states) {
            apiClient.networkProtectionStatus = { state: state }
            verify(child(frame, "glasshouseProtection").visible)
            compare(child(frame, "glasshouseProtectionText").text, states[state])
            verify(!child(frame, "glasshouseProtectionText").truncated, states[state] + " is cut short")
            verify(child(frame, "glasshouseProtection").height >= child(frame, "glasshouseProtectionText").contentHeight)
        }
        apiClient.networkProtectionStatus = { state: "unknown" }
        verify(!child(frame, "glasshouseProtection").visible)

        apiClient.baseUrl = "https://media.example.org/elixir/"
        compare(child(frame, "glasshouseServer").text, "media.example.org")
    }

    function test_the_way_back_to_the_classic_look_is_one_click() {
        var frame = frameOnHome()
        mouseClick(child(frame, "navigation_classic_look"))
        compare(lookSpy.count, 1)
        compare(lookSpy.signalArguments[0][0], false)
    }

    function test_the_classic_sidebar_offers_the_new_look() {
        var bar = createTemporaryObject(classicSidebar, host)
        verify(bar !== null)
        newLookSpy.target = bar
        newLookSpy.clear()
        waitForRendering(bar)
        mouseClick(child(bar, "navigation_new_look"))
        compare(newLookSpy.count, 1)
    }

    function risen(frame, toast) {
        tryVerify(function() { return Math.abs(toast.y - (frame.height - toast.height - 28)) < 1 && toast.opacity === 1 })
    }

    function test_toasts_rise_and_can_carry_an_action() {
        var frame = frameOnHome()
        verify(!frame.toastHost.showing)
        frame.toast("Saved", "Subtitles are on")
        verify(frame.toastHost.showing)
        compare(frame.toastHost.text, "Saved")
        var toast = child(frame, "glasshouseToast")
        verify(Qt.colorEqual(toast.ink, "#04260E"))          // a dark tick on green
        frame.toastHost.dismiss()
        verify(!frame.toastHost.showing)

        var undone = 0
        frame.toast("Removed", "The Long Tide", { action: "Undo", onAction: function() { undone += 1 } })
        compare(toast.action, "Undo")
        risen(frame, toast)
        mouseClick(child(toast, "toastAction"))              // a real click on the word
        compare(undone, 1)
        verify(!frame.toastHost.showing)

        // Arriving from the classic look says so, with the way back.
        frame.announceLook = true
        verify(frame.toastHost.showing)
        compare(frame.toastHost.text, "This is the new look")
        verify(Qt.colorEqual(toast.ink, "#FFFFFF"))          // white on blue, not the tick's dark green
        risen(frame, toast)
        mouseClick(child(toast, "toastAction"))
        compare(lookSpy.count, 1)
        compare(lookSpy.signalArguments[0][0], false)

        // A click or a turn of the wheel on the toast is the toast's, not the page's under it.
        frame.toast("Saved", "Subtitles are on")
        risen(frame, toast)
        var page = frame.topItem
        var at = child(toast, "toastText").mapToItem(testWindow.contentItem, 4, 4)
        compare(page.presses, 0)
        mouseClick(testWindow, at.x, at.y)
        mouseWheel(testWindow, at.x, at.y, 0, -120)
        compare(page.presses, 0)
        frame.toastHost.dismiss()
        tryCompare(toast, "visible", false)
        mouseClick(testWindow, at.x, at.y)                   // with the toast gone the same click reaches the page
        compare(page.presses, 1)

        // Words too long for the window are cut, and the toast stays inside it: at the usual
        // width and on a narrow window.
        var lengthy = new Array(40).join("a very long title ")
        frame.anchors.fill = undefined
        var widths = [1280, 520]
        for (var i = 0; i < widths.length; ++i) {
            frame.width = widths[i]
            frame.toast("Removed from your library", lengthy, { action: "Undo" })
            waitForRendering(frame)
            verify(toast.width <= frame.width - 64, "the toast is wider than its room at " + widths[i])
            verify(child(toast, "toastDetail").truncated)
            var action = child(toast, "toastAction")
            var right = action.mapToItem(frame, action.width, 0).x
            var left = toast.mapToItem(frame, 0, 0).x
            verify(left >= 32 - 1 && right <= frame.width - 32 + 1, "the toast leaves the window at " + widths[i])
            frame.toastHost.dismiss()
        }
    }

    function test_a_short_window_scrolls_the_places_and_keeps_the_foot() {
        var frame = frameOnHome()
        var list = child(frame, "glasshouseNavList")
        verify(!list.interactive)                            // at the usual size everything fits
        frame.anchors.fill = undefined
        frame.height = 420
        waitForRendering(frame)
        verify(list.interactive)
        verify(list.clip)
        var listBottom = list.mapToItem(frame, 0, list.height).y
        var settingsTop = child(frame, "navigation_settings").mapToItem(frame, 0, 0).y
        verify(listBottom <= settingsTop, "the places run into Settings")
        var before = list.height
        apiClient.networkProtectionStatus = { state: "externally_managed" }   // the foot grows by a line
        waitForRendering(frame)
        verify(list.height < before)
        listBottom = list.mapToItem(frame, 0, list.height).y
        settingsTop = child(frame, "navigation_settings").mapToItem(frame, 0, 0).y
        verify(listBottom <= settingsTop, "the places run into Settings when the foot grows")
        list.contentY = list.contentHeight - list.height
        waitForRendering(frame)
        mouseClick(child(frame, "navigation_extensions"))    // the last place can be scrolled to and used
        settle(frame)
        compare(frame.current, "extensions")
    }

    function test_the_window_title_bar_strip_is_kept_clear() {
        var frame = frameOnHome()
        compare(frame.topInset, 0)
        var brandY = child(frame, "glasshouseBrand").y
        frame.titleBarInset = 32                     // the frame runs under a Mac title bar
        compare(frame.topInset, 32)
        verify(child(frame, "glasshouseBrand").y >= 32 + 16, "the logo sits under the window buttons")
        verify(child(frame, "glasshouseBrand").y > brandY)
        apiClient.playbackStarted({})
        tryCompare(frame, "topName", "playerView")
        compare(child(frame, "glasshousePages").y, 32)   // a full-window page starts below the window buttons
    }

    function test_the_strip_under_the_window_buttons_is_black_while_a_film_plays() {
        var frame = frameOnHome()
        frame.titleBarInset = 32
        var strip = child(frame, "glasshouseTitleStrip")
        verify(!strip.visible)                       // the frame's wash over the pages
        apiClient.playbackStarted({ session_id: "s1", mode: "direct" })
        tryCompare(frame, "topName", "playerView")
        settle(frame)
        verify(strip.visible)
        compare(strip.y, 0)
        compare(strip.height, 32)
        compare(strip.width, frame.width)
        compare(String(strip.color), "#000000")
        compare(child(frame, "glasshousePages").y, 32)   // the film starts under it
        // It holds nothing that takes a press, so the window is moved by it as before.
        compare(strip.children.length, 0)
        verify(frame.childAt(frame.width / 2, 16) !== child(frame, "glasshousePages"))
        frame.navigationStack.pop()
        settle(frame)
        verify(!strip.visible)
        // Also over the live player; not over the sign-in page, which takes the whole window too.
        frame.openLive()
        settle(frame)
        frame.navigationStack.push(livePlayerPage, { stackView: frame.navigationStack })
        settle(frame)
        verify(frame.covered)
        verify(strip.visible)
        apiClient.authToken = ""
        apiClient.authExpired("")
        tryCompare(frame, "topName", "connectView")
        verify(!strip.visible)
    }

    // ---- what the pages say about what they start ----

    function test_the_note_of_a_press_is_kept_as_a_plain_copy() {
        var frame = frameOnHome()
        compare(Object.keys(frame.playing).length, 0)
        var note = { mediaId: "m1", title: "Quiet Orbit", year: 2022, kind: "movie", art: "qrc:/icons/play.svg",
                     episodeId: "", line: "", lines: { "e1": "S1 · E1 · Pilot" } }
        frame.notePlaying(note)
        note.title = "Changed"
        note.lines.e1 = "Changed"
        compare(frame.playing.title, "Quiet Orbit")
        compare(frame.playing.lines.e1, "S1 · E1 · Pilot")
        compare(frame.playing.year, 2022)
        frame.notePlaying(undefined)
        compare(Object.keys(frame.playing).length, 0)
        // showPlayer and the start do not touch it.
        frame.notePlaying({ mediaId: "m2", title: "The Long Tide" })
        apiClient.playbackStarted({ session_id: "s1", mode: "direct" })
        tryCompare(frame, "topName", "playerView")
        compare(frame.playing.title, "The Long Tide")
    }

    // Each note is stamped, newer than any a playback has used, so the player can tell a note
    // left for this start from one an earlier start already played with.
    function test_each_note_is_stamped_newer_than_the_last_used() {
        var frame = frameOnHome()
        compare(frame.playingUsed, 0)
        frame.notePlaying({ mediaId: "m1", title: "Quiet Orbit" })
        var first = frame.playing.stamp
        verify(first > frame.playingUsed)
        frame.playingUsed = first
        frame.notePlaying({ mediaId: "m2", title: "The Long Tide" })
        verify(frame.playing.stamp > first)
        verify(frame.playing.stamp > frame.playingUsed)
        frame.notePlaying(undefined)
        compare(Object.keys(frame.playing).length, 0)
    }

    function test_a_sign_out_forgets_the_note() {
        var frame = frameOnHome()
        frame.notePlaying({ mediaId: "m1", title: "Quiet Orbit" })
        sessionManager.clearAuth()
        compare(Object.keys(frame.playing).length, 0)
        tryCompare(frame, "topName", "connectView")

        // Another server, with every page thrown away: the same.
        apiClient.authToken = "token"
        frame.notePlaying({ mediaId: "m1", title: "Quiet Orbit" })
        frame.openInitialHome()
        compare(Object.keys(frame.playing).length, 0)
    }

    function test_the_rebuilt_home_tells_the_frame_what_it_starts() {
        libraryModel.setItems(serverItems(10))
        var pages = Object.assign({}, standIns)
        pages["library"] = "HomePage.qml"
        var frame = makeFrame(pages)
        frame.navigationStack.replace(frame.pageSource("library"), { stackView: frame.navigationStack, sectionFilter: "all" }, StackView.Immediate)
        compare(frame.topName, "homeView")
        waitForRendering(frame)
        var play = child(frame.topItem, "heroPlay")
        mouseClick(play)
        var row = libraryModel.get(0)
        compare(frame.playing.mediaId, "item-0")
        compare(frame.playing.title, "Title 0")
        compare(frame.playing.year, 2000)
        compare(frame.playing.kind, "movie")
        compare(frame.playing.art, row.backdrop)
        compare(frame.playing.episodeId, "")
        compare(frame.playing.line, "")
        compare(Object.keys(frame.playing.lines).length, 0)
    }

    // ---- with the real Home screen and the real library ----

    function pad(number) { return (number < 10 ? "0" : "") + number }

    function serverItems(count) {
        var kinds = ["movie", "movie", "series", "movie", "anime"]
        var items = []
        for (var i = 0; i < count; ++i) {
            items.push({
                id: "item-" + i, type: kinds[i % 5], title: "Title " + i, year: 2000 + (i % 20),
                updated_at: "2026-11-20T23:" + pad(59 - i) + ":00Z", runtime_seconds: 6000,
                poster_url: "qrc:/icons/play.svg", backdrop_url: "qrc:/icons/play.svg"
            })
        }
        return items
    }

    function find(item, wanted) {
        if (!item) return null
        if (wanted(item)) return item
        var groups = [item.children]
        if (item.contentItem && item.contentItem !== item) groups.push(item.contentItem.children)
        for (var g = 0; g < groups.length; ++g) {
            for (var i = 0; i < groups[g].length; ++i) {
                var found = find(groups[g][i], wanted)
                if (found) return found
            }
        }
        return null
    }

    Component { id: realHome; Views.HomeView {} }

    function frameWithRealHome() {
        libraryModel.setItems(serverItems(40))
        var pages = Object.assign({}, standIns)
        pages["library"] = realHome
        var frame = makeFrame(pages)
        frame.navigationStack.replace(realHome, { stackView: frame.navigationStack, sectionFilter: "all" }, StackView.Immediate)
        waitForRendering(frame)
        return frame
    }

    function test_the_real_home_keeps_its_place_across_the_sidebar() {
        var frame = frameWithRealHome()
        var home = frame.topItem
        var page = find(home, function(it) { return it !== home && it.flickableDirection !== undefined && it.itemAtIndex === undefined })
        verify(page !== null)
        tryVerify(function() { return page.contentHeight > page.height + 300 })
        page.contentY = 280
        waitForRendering(frame)

        mouseClick(child(frame, "navigation_settings"))
        settle(frame)
        compare(frame.topName, "settingsView")
        var fetches = apiClient.libraryFetches
        mouseClick(child(frame, "navigation_home"))
        settle(frame)

        verify(frame.topItem === home, "Home was built again by a sidebar click")
        compare(page.contentY, 280)                  // where it was left
        compare(child(frame, "glasshouseTitle").text, "Home")

        // The click asked for the library again. When it arrives, with one film renamed, the
        // kept page takes it in place.
        compare(apiClient.libraryFetches, fetches + 1)
        var again = serverItems(40)
        again[3].title = "Renamed"
        libraryModel.setItems(again)
        waitForRendering(frame)
        verify(frame.topItem === home)
        compare(page.contentY, 280)
    }

    function withRebuiltSettings() {
        var pages = Object.assign({}, standIns, { "settings": rebuiltSettingsPage })
        var frame = makeFrame(pages)
        frame.navigationStack.replace(libraryPage, { stackView: frame.navigationStack, sectionFilter: "all" }, StackView.Immediate)
        compare(frame.topName, "homeView")
        return frame
    }

    function test_a_page_with_a_search_of_its_own_gets_the_toolbar_field() {
        libraryModel.searchQuery = "title 1"
        var frame = withRebuiltSettings()
        var search = child(frame, "glasshouseSearch")
        compare(search.placeholder, "Search your library")
        compare(search.text, "title 1")
        frame.open("settings")
        settle(frame)
        compare(frame.topName, "settingsPage")
        compare(frame.lit, "settings")                       // the rebuilt page lights the Settings entry too
        verify(search.visible)
        compare(search.placeholder, "Search settings")
        compare(search.text, "")                             // the library's search is not the page's
        var input = find(search, function(it) { return it.cursorPosition !== undefined && it.echoMode !== undefined })
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        input.forceActiveFocus()
        tryCompare(input, "activeFocus", true)
        keyClick(Qt.Key_V); keyClick(Qt.Key_P); keyClick(Qt.Key_N)
        compare(frame.topItem.lastSearch, "vpn")             // what is typed goes to the page
        compare(libraryModel.searchQuery, "title 1")         // and not to the library
        frame.topItem.lastSearch = ""                        // the page ends its search (a match was opened)
        compare(search.text, "")
        // back in the library, the field is the library's again, with the search it had
        mouseClick(child(frame, "navigation_home"))
        settle(frame)
        compare(search.placeholder, "Search your library")
        compare(search.text, "title 1")
        libraryModel.searchQuery = ""
    }

    function test_a_page_without_a_search_gets_no_field() {
        var frame = withRebuiltSettings()
        frame.open("live")
        settle(frame)
        verify(!child(frame, "glasshouseSearch").visible)
    }

    function test_signed_out_inside_the_rebuilt_settings_goes_to_sign_in_at_once() {
        var frame = withRebuiltSettings()
        frame.open("settings")
        settle(frame)
        compare(frame.topName, "settingsPage")
        // The rebuilt page asks before it changes server or signs out, so nothing is left to wait
        // for: the pages go at once, as from anywhere else.
        apiClient.authToken = ""
        tryCompare(frame, "topName", "connectView")
        compare(frame.current, "home")
        compare(Object.keys(frame.stacks).length, 1)
        verify(!frame.resetWaiting)
    }

    // ---- the rebuilt Home kept in its place while the frame throws its pages away ----

    // A library whose Continue watching row holds a series and an anime, each stopped in an
    // episode of a season of its own, so a Home in sight asks the frame's keeper for two seasons.
    function libraryInProgress() {
        var items = serverItems(10)
        var stopped = [{ at: 2, episode: "ep-24", season: "season-2" }, { at: 4, episode: "ep-31", season: "season-3" }]
        for (var i = 0; i < stopped.length; ++i) {
            var item = items[stopped[i].at]
            item.progress = 0.5
            item.playback_state = {
                resume_seconds: 1380, duration_seconds: 2760, watched: false,
                last_played_at: "2026-11-20 2" + i + ":00:00",
                item_type: "episode", item_id: stopped[i].episode, season_id: stopped[i].season
            }
        }
        return items
    }

    // A frame on the rebuilt Home, its list in and the names of both seasons known. `settings`
    // is the Settings page it opens: the rebuilt one unless a test names another.
    function frameWithRebuiltHome(settings) {
        libraryModel.setItems(libraryInProgress())
        var pages = Object.assign({}, standIns, { "library": "HomePage.qml", "settings": settings || rebuiltSettingsPage })
        var frame = makeFrame(pages)
        frame.navigationStack.replace(frame.pageSource("library"), { stackView: frame.navigationStack, sectionFilter: "all" }, StackView.Immediate)
        compare(frame.topName, "homeView")
        var home = frame.topItem
        verify(home.names === frame.episodeNames)
        verify(home.fetchTicket !== 0)
        apiClient.requestFinished(home.fetchTicket, true, { ok: true, cancelled: false, failures: [] })
        waitForRendering(frame)
        tryCompare(apiClient, "nameFetches", 2)             // its cards asked the frame's keeper, one season each
        var tickets = frame.episodeNames.tickets
        for (var ticket in tickets) {
            var season = tickets[ticket]
            apiClient.episodeNamesReceived(season, [{ id: season === "season-2" ? "ep-24" : "ep-31", season: 2, episode: 4, absolute: 0, title: "Low Tide" }])
            apiClient.requestFinished(Number(ticket), true, { ok: true, cancelled: false, failures: [] })
        }
        verify(frame.episodeNames.settled("ep-24"))
        verify(frame.episodeNames.settled("ep-31"))
        return frame
    }

    // Lets every timer of no length and every call put off to a later turn run.
    function letItRun() {
        wait(60)
    }

    // "Sign out" in the rebuilt Settings, with Home kept behind it: once the sign-in is gone the
    // frame asks nothing (no library, no episode names) and the sign-in page has no note. The
    // client is stood in as it read a refusal before: an unsigned ask would come back as the
    // server's sign-out, and the card would say "You were signed out".
    function test_a_sign_out_from_the_rebuilt_settings_asks_nothing_of_the_kept_home() {
        var frame = frameWithRebuiltHome()
        var home = frame.topItem
        frame.open("settings")
        settle(frame)
        compare(frame.topName, "settingsPage")
        verify(!home.visible)
        letItRun()
        // The kept Home's place, watched by itself: whatever the pages inside it do or do not
        // ask, the frame must never bring that place back into sight once the sign-in is gone.
        var place = frame.stacks["home"]
        verify(place !== undefined && !place.visible)
        var shownUnsigned = []
        place.visibleChanged.connect(function() {
            if (place.visible && apiClient.authToken === "") {
                shownUnsigned.push("shown with current " + frame.current)
            }
        })
        var library = apiClient.libraryFetches
        var names = apiClient.nameFetches
        apiClient.refuseUnsigned = true
        apiClient.authToken = ""                            // the client forgets the sign-in at once
        tryCompare(frame, "topName", "connectView")
        letItRun()
        compare(shownUnsigned, [], "the kept Home's place was shown again with nobody signed in")
        compare(apiClient.unsignedAsks, 0, "something was asked with nobody signed in")
        compare(apiClient.libraryFetches, library)
        compare(apiClient.nameFetches, names)
        compare(frame.authNoticeKind, "")
        compare(frame.topItem.notice, "")
        compare(frame.topItem.noticeKind, "")
        compare(Object.keys(frame.stacks).length, 1)
        verify(!frame.episodeNames.known("ep-24"))          // nothing of the old sign-in is kept
    }

    // The server ended the sign-in while Settings was open over the kept Home: the note is the
    // server's, said once, and the old Home asks nothing as its pages go.
    function test_a_sign_in_the_server_ended_asks_nothing_of_the_kept_home() {
        var frame = frameWithRebuiltHome()
        frame.open("settings")
        settle(frame)
        letItRun()
        var library = apiClient.libraryFetches
        var names = apiClient.nameFetches
        apiClient.refuseUnsigned = true
        apiClient.authToken = ""                            // as the client does: forgets, then says why
        apiClient.authExpired("Your session ended.")
        tryCompare(frame, "topName", "connectView")
        var signIn = frame.topItem
        letItRun()
        compare(apiClient.unsignedAsks, 0, "something was asked with nobody signed in")
        compare(apiClient.libraryFetches, library)
        compare(apiClient.nameFetches, names)
        verify(frame.topItem === signIn, "the sign-in page was built twice")
        compare(frame.topItem.notice, "Your session ended.")
        compare(frame.topItem.noticeKind, "signedOut")
        compare(sessionManager.authCleared, 1)
    }

    // Another server chosen in the rebuilt Settings, whose kept sign-in comes back: that server's
    // pages from the start. The old Home, of the server left, asks nothing of the new sign-in.
    function test_a_sign_in_that_comes_back_elsewhere_asks_nothing_of_the_old_home() {
        var frame = frameWithRebuiltHome()
        frame.open("settings")
        settle(frame)
        letItRun()
        apiClient.hasRefreshToken = true
        apiClient.baseUrl = "http://192.168.1.99:44301"
        apiClient.authToken = ""
        tryCompare(apiClient, "refreshes", 1)
        verify(frame.resetWaiting)
        var library = apiClient.libraryFetches
        var names = apiClient.nameFetches
        apiClient.authToken = "token-there"                 // the kept sign-in came back
        tryCompare(frame, "topName", "marketplaceSetupView")
        letItRun()
        compare(apiClient.libraryFetches, library, "the old Home asked for the library")
        compare(apiClient.nameFetches, names, "the old Home asked for episode names")
        compare(apiClient.unsignedAsks, 0)
        compare(Object.keys(frame.stacks).length, 1)
        apiClient.hasRefreshToken = false
        apiClient.baseUrl = "http://192.168.1.20:44301"
    }

    // A session restored while Settings is open over the kept Home: the setup check again, and
    // the old Home asks nothing as it goes.
    function test_a_restored_session_asks_nothing_of_the_old_home() {
        var frame = frameWithRebuiltHome()
        frame.open("settings")
        settle(frame)
        letItRun()
        var library = apiClient.libraryFetches
        var names = apiClient.nameFetches
        apiClient.sessionRestored()
        tryCompare(frame, "topName", "marketplaceSetupView")
        letItRun()
        compare(apiClient.libraryFetches, library, "the old Home asked for the library")
        compare(apiClient.nameFetches, names, "the old Home asked for episode names")
        compare(Object.keys(frame.stacks).length, 1)
    }

    // Signed out inside the classic Settings page: the pages go when the person leaves it. The
    // old Home asks nothing then either.
    function test_leaving_the_classic_settings_signed_out_asks_nothing_of_the_kept_home() {
        var frame = frameWithRebuiltHome(settingsPage)
        frame.open("settings")
        settle(frame)
        compare(frame.topName, "settingsView")
        letItRun()
        apiClient.refuseUnsigned = true
        apiClient.authToken = ""
        letItRun()
        mouseClick(child(frame, "navigation_live"))         // leaving
        tryCompare(frame, "topName", "connectView")
        letItRun()
        compare(apiClient.unsignedAsks, 0, "something was asked with nobody signed in")
        compare(frame.topItem.noticeKind, "")
        compare(Object.keys(frame.stacks).length, 1)
    }

    // ---- what stays, with the rebuilt Home kept ----

    // A kept Home asks for the library again when it is shown after a title's page or after
    // another place, inside its own ticket.
    function test_the_kept_rebuilt_home_asks_again_when_shown() {
        var frame = frameWithRebuiltHome()
        var home = frame.topItem
        var library = apiClient.libraryFetches
        frame.navigationStack.push(detailsPage, { stackView: frame.navigationStack }, StackView.Immediate)
        verify(!home.visible)
        frame.navigationStack.pop(StackView.Immediate)
        tryVerify(function() { return home.visible })
        compare(apiClient.libraryFetches, library + 1)      // back from a title's page
        apiClient.requestFinished(home.fetchTicket, true, { ok: true, cancelled: false, failures: [] })
        frame.open("settings")
        settle(frame)
        verify(!home.visible)
        frame.open("home")
        tryVerify(function() { return frame.topItem === home && home.visible })
        compare(apiClient.libraryFetches, library + 2)      // back from another place
        verify(home.fetchTicket !== 0)
        apiClient.requestFinished(home.fetchTicket, true, { ok: true, cancelled: false, failures: [] })
    }

    // Signed out inside the classic Settings page, the person stays there until leaving it.
    function test_signed_out_inside_the_classic_settings_over_the_rebuilt_home_you_stay() {
        var frame = frameWithRebuiltHome(settingsPage)
        frame.open("settings")
        settle(frame)
        var settings = frame.topItem
        apiClient.authToken = ""
        letItRun()
        verify(frame.topItem === settings, "Settings was closed under the person's hands")
        compare(Object.keys(frame.stacks).length, 2)
        verify(frame.resetWaiting)
        mouseClick(child(frame, "navigation_home"))         // leaving
        tryCompare(frame, "topName", "connectView")
        compare(Object.keys(frame.stacks).length, 1)
    }

    // A change of server from the rebuilt Settings, with a sign-in kept for that server, still
    // signs in there, with the rebuilt Home kept behind it.
    function test_a_change_of_server_with_a_kept_sign_in_over_the_rebuilt_home_still_signs_in() {
        var frame = frameWithRebuiltHome()
        frame.open("settings")
        settle(frame)
        apiClient.hasRefreshToken = true
        apiClient.baseUrl = "http://192.168.1.99:44301"
        apiClient.authToken = ""
        tryCompare(apiClient, "refreshes", 1)               // the kept sign-in is asked for
        compare(frame.topName, "settingsPage")              // and no sign-in page meanwhile
        apiClient.authToken = "token-there"
        tryCompare(frame, "topName", "marketplaceSetupView")
        compare(Object.keys(frame.stacks).length, 1)
        compare(frame.pagesServer, "http://192.168.1.99:44301")
        verify(!frame.resetWaiting)
        apiClient.hasRefreshToken = false
        apiClient.baseUrl = "http://192.168.1.20:44301"
    }

    function test_switching_to_a_server_with_a_stored_sign_in_goes_straight_to_its_pages() {
        var frame = withRebuiltSettings()
        frame.open("find_media")
        settle(frame)
        frame.open("settings")
        settle(frame)
        // "Connect…" in the rebuilt Settings: another server, for which the app holds a sign-in
        apiClient.hasRefreshToken = true
        apiClient.refreshes = 0
        apiClient.baseUrl = "http://192.168.1.99:44301"
        apiClient.authToken = ""
        tryCompare(apiClient, "refreshes", 1)                // the stored sign-in is asked for
        compare(frame.topName, "settingsPage")               // and no sign-in page is put up meanwhile
        verify(frame.resetWaiting)
        apiClient.authToken = "token-there"                  // it came back
        tryCompare(frame, "topName", "marketplaceSetupView") // that server's pages, from the start
        compare(Object.keys(frame.stacks).length, 1)
        verify(!frame.resetWaiting)
        compare(frame.pagesServer, "http://192.168.1.99:44301")
        apiClient.hasRefreshToken = false
        apiClient.baseUrl = "http://192.168.1.20:44301"
    }

    function test_switching_to_a_server_whose_stored_sign_in_has_run_out_ends_on_the_sign_in_page() {
        var frame = withRebuiltSettings()
        frame.open("settings")
        settle(frame)
        apiClient.hasRefreshToken = true
        apiClient.refreshes = 0
        apiClient.baseUrl = "http://192.168.1.99:44301"
        apiClient.authToken = ""
        tryCompare(apiClient, "refreshes", 1)
        apiClient.hasRefreshToken = false
        apiClient.refreshInFlight = false
        apiClient.authExpired("")                            // the stored sign-in was refused
        tryCompare(frame, "topName", "connectView")
        compare(Object.keys(frame.stacks).length, 1)
        verify(!frame.resetWaiting)
        apiClient.baseUrl = "http://192.168.1.20:44301"
    }

    // The wait for a stored sign-in has its own end. When it ends with nothing under way and
    // nothing kept unanswered, the stored sign-in is given up.
    function test_a_stored_sign_in_that_never_comes_ends_on_the_sign_in_page() {
        var frame = withRebuiltSettings()
        frame.storedSignInWait = 120
        frame.open("settings")
        settle(frame)
        apiClient.hasRefreshToken = true
        apiClient.refreshes = 0
        apiClient.baseUrl = "http://192.168.1.99:44301"
        apiClient.authToken = ""
        tryCompare(apiClient, "refreshes", 1)
        verify(frame.resetWaiting)
        compare(frame.topName, "settingsPage")
        apiClient.refreshInFlight = false                    // the renewal is no longer out, and kept nothing
        apiClient.dropped = 0
        tryCompare(frame, "topName", "connectView", 2000)    // nothing came: the sign-in page after all
        verify(!frame.resetWaiting)
        compare(Object.keys(frame.stacks).length, 1)
        // The stored sign-in is dropped, so nothing of it can come later and replace a sign-in
        // that someone makes by hand on the sign-in page meanwhile.
        compare(apiClient.dropped, 1)
        verify(!apiClient.refreshInFlight)
        apiClient.authToken = "by-hand"
        compare(frame.pagesServer, "http://192.168.1.99:44301")
        compare(apiClient.authToken, "by-hand")
        apiClient.baseUrl = "http://192.168.1.20:44301"
    }

    // A renewal that got no answer keeps the sign-in (the client says so). The wait still ends,
    // but the frame does not sign that server out: the sign-in page says the server isn't
    // answering, and the half-minute check brings the person in when it is back.
    function test_a_stored_sign_in_that_got_no_answer_is_kept_when_the_wait_ends() {
        var frame = withRebuiltSettings()
        frame.storedSignInWait = 120
        frame.open("settings")
        settle(frame)
        apiClient.hasRefreshToken = true
        apiClient.refreshes = 0
        apiClient.baseUrl = "http://192.168.1.99:44301"
        apiClient.authToken = ""
        tryCompare(apiClient, "refreshes", 1)
        verify(frame.resetWaiting)
        apiClient.refreshInFlight = false                    // the renewal ended without an answer
        apiClient.signInKeptUnanswered = true
        apiClient.dropped = 0
        tryCompare(frame, "topName", "connectView", 2000)
        verify(!frame.resetWaiting)
        compare(Object.keys(frame.stacks).length, 1)
        compare(apiClient.dropped, 0, "the kept sign-in was thrown away")
        verify(apiClient.hasRefreshToken)
        compare(frame.topItem.notice, "")
        compare(frame.topItem.noticeKind, "")
        frame.maintainAuth()                                 // the half-minute check asks again
        compare(apiClient.refreshes, 2)
        apiClient.signInKeptUnanswered = false               // the server is back
        apiClient.authToken = "token-there"
        apiClient.sessionRestored()
        tryCompare(frame, "topName", "marketplaceSetupView")
        compare(Object.keys(frame.stacks).length, 1)
        compare(frame.pagesServer, "http://192.168.1.99:44301")
        apiClient.hasRefreshToken = false
        apiClient.baseUrl = "http://192.168.1.20:44301"
    }

    // R-1. The wait ends while the renewal is still out (a server that says nothing; the
    // client's own limit for a renewal is longer than this wait): the stored sign-in is not thrown
    // away. The sign-in page shows, and shows its own wait for that renewal.
    function test_a_stored_sign_in_still_on_its_way_when_the_wait_ends_is_kept() {
        var frame = withRebuiltSettings()
        frame.open("settings")
        settle(frame)
        apiClient.hasRefreshToken = true
        apiClient.refreshes = 0
        apiClient.baseUrl = "http://192.168.1.99:44301"
        apiClient.authToken = ""
        tryCompare(apiClient, "refreshes", 1)
        verify(frame.resetWaiting)
        verify(apiClient.refreshInFlight)                    // the renewal is out, and stays out
        var waitTimer = child(frame, "storedSignInTimer")
        verify(waitTimer.running)
        apiClient.dropped = 0
        waitTimer.stop()
        waitTimer.triggered()                                // the wait ends
        compare(frame.topName, "connectView")
        verify(!frame.resetWaiting)
        compare(Object.keys(frame.stacks).length, 1)
        compare(apiClient.dropped, 0, "the renewal still out was dropped and the kept sign-in thrown away")
        verify(apiClient.refreshInFlight)
        verify(apiClient.hasRefreshToken)
        compare(frame.topItem.noticeKind, "")
        // It comes back: the sign-in page's own road from here (the frame clears nothing more).
        apiClient.authToken = "token-there"
        compare(frame.pagesServer, "http://192.168.1.99:44301")
        apiClient.hasRefreshToken = false
        apiClient.baseUrl = "http://192.168.1.20:44301"
    }

    // R-2. The half-minute check asks for no renewal while the sign-in page has a press of its
    // own under way: two sign-ins never race. A sign-in page without a store is not busy.
    Component {
        id: busyConnectPage
        Page {
            objectName: "connectView"
            readonly property QtObject store: QtObject { property string busy: "signin" }
        }
    }
    function test_the_half_minute_check_waits_for_a_press_on_the_sign_in_page() {
        apiClient.authToken = ""
        apiClient.hasRefreshToken = true
        apiClient.signInKeptUnanswered = true
        var frame = makeFrame(Object.assign({}, standIns, { connect: busyConnectPage }))
        compare(frame.topName, "connectView")
        var poll = child(frame, "authExpiryPoll")
        verify(poll.running)
        apiClient.refreshes = 0
        poll.triggered()
        compare(apiClient.refreshes, 0, "a renewal was asked for under a press")
        frame.topItem.store.busy = "create"
        poll.triggered()
        compare(apiClient.refreshes, 0)
        frame.topItem.store.busy = ""                        // the press is over
        poll.triggered()
        compare(apiClient.refreshes, 1)
        apiClient.refreshInFlight = false
        // The plain stand-in has no store: not busy.
        var plain = makeFrame()
        compare(plain.topName, "connectView")
        apiClient.refreshes = 0
        child(plain, "authExpiryPoll").triggered()
        compare(apiClient.refreshes, 1)
        apiClient.refreshInFlight = false
        apiClient.hasRefreshToken = false
    }

    // ---- the Welcome page ----

    function test_the_sign_in_page_is_the_welcome_page() {
        var frame = makeFrame()
        compare(frame.defaultPageSources.connect, "welcome/WelcomePage.qml")
        compare(frame.defaultPageSources.player, "player/PlayerPage.qml")
        var warmed = frame.pagesToWarm.map(function(url) { return String(url) })
        verify(warmed.some(function(url) { return url.endsWith("/glasshouse/welcome/WelcomePage.qml") }),
               "the Welcome page is not read ahead")
    }

    function test_the_sign_in_page_is_told_the_kind_of_its_notice() {
        apiClient.authToken = ""
        var frame = makeFrame()
        compare(frame.topItem.notice, "")                    // a start with nothing kept: no notice
        compare(frame.topItem.noticeKind, "")
        // Signed in by hand; the page opens the setup check.
        apiClient.authToken = "by-hand"
        frame.navigationStack.clear()
        frame.navigationStack.push(setupPage, { stackView: frame.navigationStack })
        settle(frame)
        // The server ends the sign-in, in the client's order: the key goes first, then the word.
        apiClient.authToken = ""
        apiClient.authExpired("invalid or expired token")
        tryCompare(frame, "topName", "connectView")
        compare(frame.topItem.notice, "invalid or expired token")
        compare(frame.topItem.noticeKind, "signedOut")
        // R-4. The online account's sign-in running out while the sign-in page shows: the page is
        // handed the notice in place, not built again, so nothing on it is lost.
        var page = frame.topItem
        page.note = "typed"
        controlPlaneClient.authExpired("")
        compare(sessionManager.controlPlaneCleared, 1)
        compare(frame.authNotice, "Control plane session expired.")
        compare(frame.authNoticeKind, "online")
        settle(frame)
        verify(frame.topItem === page, "the sign-in page was built again")
        compare(page.note, "typed")
        compare(page.notice, "Control plane session expired.")
        compare(page.noticeKind, "online")
        compare(Object.keys(frame.stacks).length, 1)
        // And in the stand-ins' order, the word first and the frame clearing the key itself.
        apiClient.authToken = "again"
        frame.navigationStack.clear()
        frame.navigationStack.push(setupPage, { stackView: frame.navigationStack })
        settle(frame)
        apiClient.authExpired("")
        tryCompare(frame, "topName", "connectView")
        compare(frame.topItem.notice, "Session expired. Please sign in again.")
        compare(frame.topItem.noticeKind, "signedOut")
    }

    // A2-8. The online account's note handed in place is cleared first and then set, so the
    // page hears it also when the same note comes a second time.
    Component {
        id: countingConnectPage
        Page {
            objectName: "connectView"
            property string notice: ""
            property string noticeKind: ""
            property var handed: []
            property var kindsHanded: []
            onNoticeChanged: handed = handed.concat([notice])
            onNoticeKindChanged: kindsHanded = kindsHanded.concat([noticeKind])
        }
    }
    function test_the_same_online_note_handed_twice_is_heard_twice() {
        apiClient.authToken = ""
        var frame = makeFrame(Object.assign({}, standIns, { connect: countingConnectPage }))
        compare(frame.topName, "connectView")
        var page = frame.topItem
        controlPlaneClient.authExpired("")
        compare(page.notice, "Control plane session expired.")
        compare(page.noticeKind, "online")
        var once = page.handed.filter(function(one) { return one === "Control plane session expired." }).length
        var kindOnce = page.kindsHanded.filter(function(one) { return one === "online" }).length
        compare(once, 1)
        compare(kindOnce, 1)
        controlPlaneClient.authExpired("")
        settle(frame)
        verify(frame.topItem === page, "the sign-in page was built again")
        compare(page.handed.filter(function(one) { return one === "Control plane session expired." }).length, 2,
                "the same note a second time is not heard")
        compare(page.kindsHanded.filter(function(one) { return one === "online" }).length, 2)
        compare(page.notice, "Control plane session expired.")
        compare(page.noticeKind, "online")
    }

    function test_a_notice_goes_at_a_sign_in_that_worked() {
        var frame = frameOnHome()
        apiClient.authExpired("Your session ended.")
        tryCompare(frame, "topName", "connectView")
        compare(frame.topItem.noticeKind, "signedOut")
        apiClient.authToken = "by-hand"                      // signed in by hand on the sign-in page
        compare(frame.authNotice, "")
        compare(frame.authNoticeKind, "")
        frame.navigationStack.clear()
        frame.navigationStack.push(setupPage, { stackView: frame.navigationStack })
        settle(frame)
        frame.navigationStack.replace(libraryPage, { stackView: frame.navigationStack, sectionFilter: "all" }, StackView.Immediate)
        compare(frame.topName, "homeView")
        sessionManager.clearAuth()                           // "Sign out…" later: the old notice does not come back
        tryCompare(frame, "topName", "connectView")
        compare(frame.topItem.notice, "")
        compare(frame.topItem.noticeKind, "")
    }

    function test_an_online_account_notice_from_while_signed_in_does_not_come_back() {
        var frame = frameOnHome()
        controlPlaneClient.authExpired("")
        compare(frame.authNoticeKind, "online")
        sessionManager.clearAuth()                           // "Sign out…" some time later
        tryCompare(frame, "topName", "connectView")
        compare(frame.topItem.notice, "")
        compare(frame.topItem.noticeKind, "")
    }

    // The page draws its own ground under the window's buttons and the frame draws nothing over
    // it there. Over the sign-in page a strip lies above the pages there, only to move the
    // window: its DragHandler takes no press for itself, so a press in the strip still reaches
    // what lies beneath (the hills; the card keeps clear of the strip).
    function test_the_welcome_page_runs_under_the_window_buttons() {
        apiClient.authToken = ""
        var frame = makeFrame()
        frame.titleBarInset = 32
        var pages = child(frame, "glasshousePages")
        compare(pages.y, 0)
        compare(pages.height, frame.height)
        verify(!child(frame, "glasshouseTitleStrip").visible)
        var drag = child(frame, "glasshouseTitleDrag")
        verify(drag.visible)
        compare(drag.y, 0)
        compare(drag.height, 32)
        compare(drag.width, frame.width)
        compare(drag.children.length, 0)                     // it holds no item: nothing drawn
        verify(frame.children.indexOf(drag) > frame.children.indexOf(pages), "the strip is not above the pages")
        waitForRendering(frame)
        var image = grabImage(frame)
        compare(String(image.pixel(100, 16)), String(image.pixel(100, 400)),
                "the frame draws something over the page in the strip")
        // A press in the strip is not kept from the page.
        var page = frame.topItem
        compare(page.presses, 0)
        mouseClick(testWindow, frame.width / 2, 16)
        compare(page.presses, 1)

        // Over the other pages that take the whole window (here a film) the pages start below the
        // strip, and no drag strip is there.
        apiClient.authToken = "by-hand"
        frame.navigationStack.clear()
        frame.navigationStack.push(playerPage, { stackView: frame.navigationStack })
        settle(frame)
        compare(frame.topName, "playerView")
        compare(pages.y, 32)
        verify(!drag.visible)
        // Off the Mac (no title bar over the frame) there is no strip at all.
        apiClient.authToken = ""
        apiClient.authExpired("")
        tryCompare(frame, "topName", "connectView")
        verify(drag.visible)
        frame.titleBarInset = 0
        verify(!drag.visible)
    }

    // The real Welcome page in the frame, on the Welcome stand-ins (the frame's own stand-in
    // client lacks the calls the page makes): it takes what the frame hands it, and after the
    // server ends a sign-in the page built again is told the kind of the notice and says its
    // own words for it. No warning of any kind.
    property var welcomeClient: null
    property var welcomeSession: null
    property var welcomeDiscovery: null
    property var welcomeOnline: null
    Component { id: welcomeClientMaker; Support.WelcomeClient { signal requestFinished(double ticket, bool ok, var result) } }
    Component { id: welcomeSessionMaker; Support.WelcomeSession {} }
    Component { id: welcomeDiscoveryMaker; Support.WelcomeDiscovery {} }
    Component { id: welcomeOnlineMaker; Support.WelcomeOnline {} }
    Component {
        id: realWelcomePage
        Welcome.WelcomePage {
            api: testCase.welcomeClient
            session: testCase.welcomeSession
            discovery: testCase.welcomeDiscovery
            online: testCase.welcomeOnline
            // The first page the store opens after a sign-in on a stack with no frame, by its name.
            // In the frame the frame decides it, so this is never pushed here: a test that sees it
            // knows the store went past the frame.
            Component.onCompleted: store.setupPage = testCase.setupStandIn
        }
    }
    readonly property url setupStandIn: "data:text/plain;charset=utf-8,import QtQuick%3B Item { objectName: 'marketplaceSetupView'%3B property var stackView: null }"
    // In the app the frame and the page read one client. Here the frame reads this test's own
    // stand-in and the page the Welcome one, so what the frame hears of a sign-in and of a
    // renewal is passed on, in the app's order: made before the page, the frame hears first.
    // The renewal's state is copied as it is when the mirror begins.
    property bool mirrored: false
    onMirroredChanged: if (mirrored) mirrorRenewal()
    function mirrorRenewal() {
        apiClient.refreshInFlight = testCase.welcomeClient.refreshInFlight === true
        apiClient.signInKeptUnanswered = testCase.welcomeClient.signInKeptUnanswered === true
        apiClient.hasRefreshToken = testCase.welcomeClient.hasRefreshToken === true
    }
    Connections {
        target: testCase.mirrored ? testCase.welcomeClient : null
        function onAuthTokenChanged() { apiClient.authToken = String(testCase.welcomeClient.authToken || "") }
        function onSessionRestored() { apiClient.sessionRestored() }
        function onRefreshInFlightChanged() { apiClient.refreshInFlight = testCase.welcomeClient.refreshInFlight === true }
        function onSignInKeptUnansweredChanged() { apiClient.signInKeptUnanswered = testCase.welcomeClient.signInKeptUnanswered === true }
        function onHasRefreshTokenChanged() { apiClient.hasRefreshToken = testCase.welcomeClient.hasRefreshToken === true }
        function onAuthExpired(message) { apiClient.authExpired(message) }
    }
    function standWelcome(options, before) {
        welcomeClient = createTemporaryObject(welcomeClientMaker, testCase)
        welcomeSession = createTemporaryObject(welcomeSessionMaker, testCase)
        welcomeDiscovery = createTemporaryObject(welcomeDiscoveryMaker, testCase)
        welcomeOnline = createTemporaryObject(welcomeOnlineMaker, testCase)
        welcomeClient.session = welcomeSession
        welcomeOnline.session = welcomeSession
        welcomeSession.client = welcomeClient
        welcomeSession.online = welcomeOnline
        welcomeSession.discovery = welcomeDiscovery
        welcomeSession.setUp(options)
        if (before) {
            before()
        }
    }
    function leaveWelcome(frame) {
        mirrored = false
        // The page goes before the stand-ins it reads.
        frame.destroy()
        wait(0)
        welcomeClient = null
        welcomeSession = null
        welcomeDiscovery = null
        welcomeOnline = null
    }
    function cardShows(page) {
        tryVerify(function() { return page.card.liveFace !== null && !page.card.changing }, 3000, "the card shows its face")
    }
    function textInputOf(field) {
        var found = null
        function walk(item) {
            if (found !== null) return
            if (item !== field && item.cursorPosition !== undefined && item.echoMode !== undefined) { found = item; return }
            for (var i = 0; i < item.children.length; ++i) walk(item.children[i])
        }
        walk(field)
        verify(found !== null, "the field's text input")
        return found
    }
    // Counts the first-run pages put on top from now on.
    function countSetups(frame) {
        var counter = { setups: 0 }
        frame.topNameChanged.connect(function() {
            if (frame.topName === "marketplaceSetupView") counter.setups += 1
        })
        return counter
    }
    function test_the_real_welcome_page_in_the_frame() {
        failOnWarning(/./)
        welcomeClient = createTemporaryObject(welcomeClientMaker, testCase)
        welcomeSession = createTemporaryObject(welcomeSessionMaker, testCase)
        welcomeDiscovery = createTemporaryObject(welcomeDiscoveryMaker, testCase)
        welcomeOnline = createTemporaryObject(welcomeOnlineMaker, testCase)
        welcomeClient.session = welcomeSession
        welcomeOnline.session = welcomeSession
        welcomeSession.client = welcomeClient
        welcomeSession.online = welcomeOnline
        welcomeSession.discovery = welcomeDiscovery
        welcomeSession.setUp({ baseUrl: "http://192.0.2.10:44301", email: "sam@example.test" })
        apiClient.authToken = ""
        var frame = makeFrame(Object.assign({}, standIns, { connect: realWelcomePage }))
        compare(frame.topName, "connectView")
        var page = frame.topItem
        compare(page.objectName, "connectView")
        verify(page.stackView === frame.navigationStack)
        compare(page.notice, "")
        compare(page.noticeKind, "")
        compare(page.topInset, frame.topInset)
        tryVerify(function() { return page.card.liveFace !== null && !page.card.changing }, 3000, "the card shows its face")
        compare(page.card.liveFace.objectName, "signInFace")
        verify(findChild(page, "connectSignIn") !== null)
        // The server ends a sign-in: the frame builds the page again, with the notice and its kind.
        apiClient.authExpired("invalid or expired token")
        tryVerify(function() { return frame.topItem !== page && frame.topName === "connectView" })
        page = frame.topItem
        compare(page.notice, "invalid or expired token")
        compare(page.noticeKind, "signedOut")
        tryVerify(function() { return page.card.liveFace !== null && !page.card.changing }, 3000)
        compare(page.card.noticeWords, "You were signed out. Sign in again to carry on.")
        verify(findChild(page, "welcomeNotice").visible)
        // The page goes before the stand-ins it reads.
        frame.destroy()
        wait(0)
        welcomeClient = null
        welcomeSession = null
        welcomeDiscovery = null
        welcomeOnline = null
    }

    // T-6. The real page in the real frame, signed in by hand to the end: today's three calls
    // once (the library asked for, the stack cleared, the first-run page pushed), the frame's
    // notice cleared, one first-run page.
    function test_the_real_welcome_page_signs_in_by_hand_in_the_frame() {
        failOnWarning(/./)
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        standWelcome({ baseUrl: "http://192.0.2.10:44301", email: "sam@example.test" })
        apiClient.authToken = ""
        mirrored = true
        var frame = makeFrame(Object.assign({}, standIns, { connect: realWelcomePage }))
        apiClient.authExpired("invalid or expired token")         // the server had ended the last one
        compare(frame.authNoticeKind, "signedOut")
        var page = frame.topItem
        compare(page.noticeKind, "signedOut")
        cardShows(page)
        var counter = countSetups(frame)
        var input = textInputOf(findChild(page, "connectAccountPassword"))
        page.card.reveal(input)
        waitForRendering(page)
        mouseClick(input)
        verify(input.activeFocus, "the password field has the keyboard")
        keyClick("l"); keyClick("a"); keyClick("m"); keyClick("p")
        keyClick(Qt.Key_Return)
        compare(page.store.busy, "signin")
        var out = welcomeClient.outstanding("signIn")
        compare(out.length, 1)
        verify(welcomeClient.signInWorks(out[0]))
        welcomeClient.deliver()
        compare(apiClient.authToken !== "", true)
        compare(frame.authNotice, "")
        compare(frame.authNoticeKind, "")
        var moment = findChild(page, "signedInMoment")
        verify(moment !== null)
        tryCompare(moment, "running", true)
        compare(frame.topName, "connectView", "\"Signed in\" for a moment first")
        moment.stop()
        moment.triggered()
        settle(frame)
        compare(frame.topName, "marketplaceSetupView")
        verify(frame.topItem.note !== undefined, "the frame's own first page, not the Welcome store's setupPage")
        compare(frame.navigationStack.depth, 1)
        compare(Object.keys(frame.stacks).length, 1)
        compare(counter.setups, 1)
        compare(welcomeClient.called("fetchLibrary"), 1)
        compare(welcomeClient.called("logout"), 0)
        compare(frame.authNotice, "")
        compare(frame.authNoticeKind, "")
        leaveWelcome(frame)
    }

    // T-6. A kept sign-in brought back while the card shows: the frame opens the app, once, and
    // the page does not open it a second time.
    function test_the_real_welcome_page_with_a_kept_sign_in_brought_back_in_the_frame() {
        failOnWarning(/./)
        standWelcome({ baseUrl: "http://192.0.2.10:44301", email: "sam@example.test", kept: ["http://192.0.2.10:44301"] },
                     function() { welcomeClient.restoreSession() })          // as the app does at its start
        apiClient.authToken = ""
        mirrored = true
        var frame = makeFrame(Object.assign({}, standIns, { connect: realWelcomePage }))
        var page = frame.topItem
        compare(page.objectName, "connectView")
        cardShows(page)
        compare(page.store.restoring, true)
        var counter = countSetups(frame)
        verify(welcomeClient.restoreWorks())
        welcomeClient.deliver()
        settle(frame)
        compare(frame.topName, "marketplaceSetupView")
        verify(frame.topItem.note !== undefined, "the frame's own first-run page")
        compare(counter.setups, 1)
        compare(frame.navigationStack.depth, 1)
        compare(Object.keys(frame.stacks).length, 1)
        // Every late turn of the page's own (its look for a sign-in comes a turn later) has run.
        wait(50)
        compare(counter.setups, 1)
        compare(welcomeClient.called("fetchLibrary"), 0, "the page opened the app a second time")
        compare(frame.topName, "marketplaceSetupView")
        leaveWelcome(frame)
    }

    // R-4. The online account's sign-in runs out while the real page shows: the page is handed
    // the notice in place and says its words for it; what was typed stays, and the page asks
    // nothing again.
    function test_the_real_welcome_page_is_handed_the_online_notice_in_place() {
        failOnWarning(/./)
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        standWelcome({ baseUrl: "http://192.0.2.10:44301", email: "sam@example.test" })
        apiClient.authToken = ""
        var frame = makeFrame(Object.assign({}, standIns, { connect: realWelcomePage }))
        var page = frame.topItem
        cardShows(page)
        var input = textInputOf(findChild(page, "connectAccountPassword"))
        page.card.reveal(input)
        waitForRendering(page)
        mouseClick(input)
        verify(input.activeFocus)
        keyClick("l"); keyClick("a"); keyClick("m"); keyClick("p")
        var asked = welcomeClient.calls.length
        var looked = welcomeDiscovery.calls.length
        controlPlaneClient.authExpired("")
        compare(frame.authNoticeKind, "online")
        settle(frame)
        verify(frame.topItem === page, "the sign-in page was built again")
        compare(page.noticeKind, "online")
        cardShows(page)
        compare(page.card.noticeWords, page.text.noticeWords("online"))
        verify(page.card.noticeWords !== "")
        compare(input.text.length, 4, "what was typed is lost")
        compare(welcomeClient.calls.length, asked, "the page asked again")
        compare(welcomeDiscovery.calls.length, looked, "the page looked again")
        leaveWelcome(frame)
    }

    // C2-6. A press held on the real page under a renewal of the kept sign-in, and the server
    // refuses that renewal: the frame builds the sign-in page again with its signed-out note.
    // Nothing is sent from the page that goes, also not a turn or two later, and one sign-in
    // page is left, with the note.
    function test_the_real_welcome_page_drops_a_held_press_when_the_renewal_is_refused() {
        failOnWarning(/./)
        standWelcome({ baseUrl: "http://192.0.2.10:44301", email: "sam@example.test", kept: ["http://192.0.2.10:44301"] },
                     function() { welcomeClient.restoreSession() })          // as the app does at its start
        apiClient.authToken = ""
        mirrored = true
        compare(apiClient.refreshInFlight, true, "the renewal's state reaches the frame")
        compare(apiClient.hasRefreshToken, true)
        var frame = makeFrame(Object.assign({}, standIns, { connect: realWelcomePage }))
        var page = frame.topItem
        compare(page.objectName, "connectView")
        cardShows(page)
        verify(welcomeClient.restoreUnanswered())
        compare(apiClient.signInKeptUnanswered, true)
        compare(page.store.noticeShown, "keptUnanswered")
        welcomeClient.refreshAuth()                                           // the frame's half-minute check
        compare(apiClient.refreshInFlight, true)
        page.store.typePassword("correct horse")
        page.store.signIn()
        compare(page.store.busy, "signin", "the press is held")
        compare(welcomeClient.called("signIn"), 0)
        verify(welcomeClient.restoreRefused())
        compare(apiClient.hasRefreshToken, false)
        tryVerify(function() { return frame.topItem !== page && frame.topName === "connectView" }, 3000,
                  "the sign-in page is built again")
        wait(0)
        wait(0)
        compare(welcomeClient.called("signIn"), 0, "nothing sent from the page that went")
        var fresh = frame.topItem
        compare(fresh.noticeKind, "signedOut")
        compare(fresh.store.busy, "")
        compare(frame.navigationStack.depth, 1)
        compare(Object.keys(frame.stacks).length, 1)
        cardShows(fresh)
        compare(fresh.card.noticeWords, "You were signed out. Sign in again to carry on.")
        compare(welcomeClient.called("signIn"), 0)
        leaveWelcome(frame)
    }

    function test_a_press_in_the_sidebar_while_a_stored_sign_in_is_waited_for_goes_to_the_sign_in_page() {
        var frame = withRebuiltSettings()
        frame.storedSignInWait = 60000
        frame.open("settings")
        settle(frame)
        apiClient.hasRefreshToken = true
        apiClient.refreshes = 0
        apiClient.baseUrl = "http://192.168.1.99:44301"
        apiClient.authToken = ""
        tryCompare(apiClient, "refreshes", 1)
        verify(frame.resetWaiting)
        frame.open("find_media")                             // the old server's pages are not what is wanted
        tryCompare(frame, "topName", "connectView")
        verify(!frame.resetWaiting)
        compare(frame.openWhenSignedIn, "")
        apiClient.hasRefreshToken = false
        apiClient.refreshInFlight = false
        apiClient.baseUrl = "http://192.168.1.20:44301"
    }

    // "Sign out…" tells the server in the background. The frame outlives the page that asked, so
    // it is the frame that says so when the server could not be told.
    function test_a_sign_out_the_server_could_not_be_told_of_is_said() {
        var frame = withRebuiltSettings()
        apiClient.serverToldOfSignOut(true, "")
        verify(!frame.toastHost.showing)                     // told: nothing to say
        apiClient.serverToldOfSignOut(false, "The server did not answer in time.")
        verify(frame.toastHost.showing)
        compare(frame.toastHost.text, "Signed out on this computer")
        compare(child(frame, "toastDetail").text, "The server could not be told, so that sign-in still works there until it runs out.")
        frame.toastHost.dismiss()
    }

    // The biggest pages are read and compiled in the background a moment after sign-in, so
    // that opening one for the first time does not hold the window. Nothing is built from them.
    function test_the_big_pages_are_read_in_the_background_after_sign_in() {
        var frame = frameOnHome()
        compare(frame.warmedPages.length, 0)                 // not at once: the app starts first
        tryVerify(function() { return frame.warmedPages.length === 7 }, 4000)   // a title, Settings, Downloads, review, Find & Add, the player, Welcome
        for (var i = 0; i < frame.warmedPages.length; ++i) {
            var page = frame.warmedPages[i]
            tryVerify(function() { return page.status !== Component.Loading }, 8000)
            compare(page.status, Component.Ready, page.errorString())
        }
        compare(Object.keys(frame.stacks).length, 1)         // no page was made
    }

    function test_clicking_settings_inside_the_rebuilt_settings_stays() {
        var frame = withRebuiltSettings()
        frame.open("settings")
        settle(frame)
        var page = frame.topItem
        page.note = "kept"
        mouseClick(child(frame, "navigation_settings"))
        settle(frame)
        verify(frame.topItem === page)
        compare(frame.topItem.note, "kept")
        // a page it opened over itself is closed by the click, as in every other place
        frame.navigationStack.push(advancedPage, { stackView: frame.navigationStack })
        settle(frame)
        mouseClick(child(frame, "navigation_settings"))
        settle(frame)
        verify(frame.topItem === page)
    }

    function test_the_search_field_starts_with_the_search_in_force() {
        libraryModel.searchQuery = "title 1"         // a search already in force when the frame is built
        var frame = frameWithRealHome()
        compare(child(frame, "glasshouseSearch").text, "title 1")
        verify(frame.topItem.searchActive)
    }

    function test_the_toolbar_search_searches_the_library() {
        var frame = frameWithRealHome()
        var search = child(frame, "glasshouseSearch")
        verify(search.visible)
        var input = find(search, function(it) { return it.cursorPosition !== undefined && it.echoMode !== undefined })
        verify(input !== null)
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        // Tab reaches it from the page, as it reached the classic box.
        var probe = Qt.createQmlObject("import QtQuick; Item { width: 1; height: 1; activeFocusOnTab: true }", frame.topItem)
        probe.forceActiveFocus()
        tryCompare(probe, "activeFocus", true)
        keyClick(Qt.Key_Tab)
        tryCompare(input, "activeFocus", true)
        probe.destroy()
        keyClick(Qt.Key_T); keyClick(Qt.Key_I); keyClick(Qt.Key_T)
        compare(libraryModel.searchQuery, "tit")
        verify(frame.topItem.searchActive)

        // The search is the library's, not the field's: changed from elsewhere, the field follows.
        libraryModel.searchQuery = "title 1"
        compare(search.text, "title 1")

        // The same search is in force on the other library pages, and the field says so.
        mouseClick(child(frame, "navigation_movies"))
        settle(frame)
        compare(frame.topName, "homeView")
        verify(frame.topItem.searchActive)
        compare(search.text, "title 1")

        mouseClick(child(frame, "fieldClear"))       // the x empties it
        compare(libraryModel.searchQuery, "")
        compare(search.text, "")

        // The search field is for the library pages only.
        mouseClick(child(frame, "navigation_settings"))
        settle(frame)
        verify(!search.visible)
    }

    // ---- the add-on store ----

    // Asked for from another place: the Add-ons place opens with the list first and the store
    // over it, the list never in sight on the way; Back leads to the list, then to where the
    // person was, as it was left.
    function test_the_store_opens_in_the_add_ons_place_from_elsewhere_and_never_shows_the_list() {
        var pages = Object.assign({}, standIns, { "extensions": countedListPage })
        var frame = makeFrame(pages)
        frame.navigationStack.replace(libraryPage, { stackView: frame.navigationStack, sectionFilter: "all" }, StackView.Immediate)
        frame.open("find_media")
        settle(frame)
        var find = frame.topItem
        listReads = 0

        frame.openStore({ kind: "connector", capability: "indexer.registry", label: "Indexer connectors", extra: "not handed" })
        compare(listReads, 0, "the list read in the same turn")
        settle(frame)
        compare(listReads, 0, "the list came into sight on the way")
        compare(frame.current, "extensions")
        compare(frame.navigationStack.depth, 3)
        compare(addOnsPages(frame), "destinationBase,extensionsView,communityMarketplaceView")
        var store = frame.topItem
        verify(store.stackView === frame.navigationStack, "the store was not handed its own stack")
        compare(JSON.stringify(store.filter), JSON.stringify({ kind: "connector", capability: "indexer.registry", label: "Indexer connectors" }))
        compare(frame.lit, "extensions")
        verify(child(frame, "navigation_extensions").selected)

        var back = child(frame, "glasshouseBack")
        mouseClick(back)
        settle(frame)
        compare(frame.topName, "extensionsView")
        compare(listReads, 1)
        mouseClick(back)
        tryCompare(frame, "current", "find_media")
        settle(frame)
        verify(frame.topItem === find)
        verify(frame.stacks["extensions"] === undefined)
    }

    // A filter is handed as plain strings, and no filter is the empty one.
    function test_the_store_is_handed_a_plain_filter() {
        var frame = frameOnHome()
        frame.openStore()
        settle(frame)
        compare(JSON.stringify(frame.topItem.filter), JSON.stringify({ kind: "", capability: "", label: "" }))
        frame.open("home")
        settle(frame)
        frame.openStore({ kind: 7, capability: null, label: undefined })
        settle(frame)
        compare(JSON.stringify(frame.topItem.filter), JSON.stringify({ kind: "7", capability: "", label: "" }))
    }

    // The store already over the list and asked for again without a filter: shown as it was left,
    // not built again, from elsewhere and in sight alike.
    function test_the_store_already_open_is_shown_as_it_was() {
        var frame = frameOnHome()
        frame.openStore({})
        settle(frame)
        var store = frame.topItem
        store.note = "scrolled to the third group"
        frame.open("find_media")
        settle(frame)

        frame.openStore()
        settle(frame)
        compare(frame.current, "extensions")
        verify(frame.topItem === store, "the store was built again")
        compare(store.note, "scrolled to the third group")
        compare(frame.navigationStack.depth, 3)

        frame.openStore({ label: "only a label" })
        settle(frame)
        verify(frame.topItem === store)
        compare(frame.navigationStack.depth, 3)
    }

    // With a filter the store shown is replaced in one step, over the same list; from elsewhere
    // with a page left over the store, the place is taken back to its list first.
    function test_the_store_with_a_filter_replaces_the_one_shown() {
        var frame = frameOnHome()
        frame.open("extensions")
        settle(frame)
        var stack = frame.navigationStack
        var list = frame.topItem
        frame.openStore()
        settle(frame)
        var first = frame.topItem
        compare(stack.depth, 3)

        frame.openStore({ kind: "connector", capability: "indexer.registry", label: "Indexer connectors" })
        settle(frame)
        verify(frame.navigationStack === stack)
        compare(stack.depth, 3)
        verify(stack.get(1, StackView.DontLoad) === list, "the list was built again")
        verify(frame.topItem !== first)
        compare(frame.topItem.filter.kind, "connector")

        // An add-on's page over the store, the person elsewhere, a store of another kind asked for.
        stack.push(controlPage, { stackView: stack, extensionId: "elixir.modules.debrid" })
        settle(frame)
        compare(stack.depth, 4)
        frame.open("home")
        settle(frame)
        frame.openStore({ kind: "provider" })
        settle(frame)
        compare(frame.current, "extensions")
        compare(addOnsPages(frame), "destinationBase,extensionsView,communityMarketplaceView")
        verify(stack.get(1, StackView.DontLoad) === list)
        compare(frame.topItem.filter.kind, "provider")
        mouseClick(child(frame, "glasshouseBack"))
        settle(frame)
        verify(frame.topItem === list)
    }

    // Signed out, the store asked for does what the Add-ons entry does: the sign-in page, or the
    // wait for a kept sign-in, which then opens Add-ons.
    function test_the_store_asked_for_while_signed_out_shows_the_sign_in_page() {
        var frame = frameOnHome()
        frame.open("settings")
        settle(frame)
        var settings = frame.topItem
        apiClient.authToken = ""
        apiClient.hasRefreshToken = true
        frame.openStore({ kind: "connector" })
        wait(50)
        verify(frame.topItem === settings)
        compare(apiClient.refreshes, 1)
        compare(frame.openWhenSignedIn, "extensions")
        apiClient.authToken = "token-again"
        settle(frame)
        compare(frame.current, "extensions")
        compare(frame.topName, "extensionsView")

        frame.open("settings")
        settle(frame)
        apiClient.authToken = ""
        apiClient.hasRefreshToken = false
        frame.openStore()
        tryCompare(frame, "topName", "connectView")
        compare(frame.current, "home")
        compare(Object.keys(frame.stacks).length, 1)
    }

    // The frame alone tells the install store that the store's page is in sight, from what is
    // on top; the store's page binds nothing.
    function test_the_frame_tells_the_install_store_when_the_store_is_in_sight() {
        var frame = frameOnHome()
        var installs = frame.installs
        verify(installs !== null && installs !== undefined)
        var seen = []
        installs.storeInSightChanged.connect(function() { seen.push(installs.storeInSight) })
        verify(!installs.storeInSight)                       // Home

        frame.openStore()
        settle(frame)
        verify(installs.storeInSight)
        frame.open("find_media")
        settle(frame)
        verify(!installs.storeInSight)
        frame.open("extensions")
        settle(frame)
        verify(installs.storeInSight)

        var stack = frame.navigationStack
        stack.push(controlPage, { stackView: stack, extensionId: "elixir.modules.debrid" })
        settle(frame)
        verify(!installs.storeInSight)                       // an add-on's page over it
        stack.pop()
        settle(frame)
        verify(installs.storeInSight)                        // Back to it

        // One store replaced by another: never false while a store is on top.
        seen = []
        frame.openStore({ kind: "connector" })
        settle(frame)
        verify(installs.storeInSight)
        compare(seen.indexOf(false), -1, "the store was said out of sight while one was on top")

        // Two stores on the stack, one under an add-on's page: only what is on top counts.
        stack.push(controlPage, { stackView: stack, extensionId: "elixir.modules.debrid" })
        settle(frame)
        verify(!installs.storeInSight)
        stack.push(storePage, { stackView: stack, filter: { kind: "", capability: "", label: "" } })
        settle(frame)
        verify(installs.storeInSight)
        stack.pop()
        settle(frame)
        verify(!installs.storeInSight)
        stack.pop()
        settle(frame)
        verify(installs.storeInSight)
        stack.pop()                                          // the store itself goes: the list
        settle(frame)
        compare(frame.topName, "extensionsView")
        verify(!installs.storeInSight)

        // A page by the store's name without a store is not the store.
        stack.push(marketplacePage, { stackView: stack })
        settle(frame)
        verify(!installs.storeInSight)
    }

    // ---- installing ----

    readonly property var subtitleRequest: ({ kind: "store", extensionId: "sample.subtitle-finder", releaseId: "release-1",
                                              name: "Subtitle Finder", publisher: "Sample Works", version: "1.2.0",
                                              downloadUrl: "", packagePath: "", previewId: "" })
    function installSheetOf(frame) {
        var slot = child(frame, "installSheetSlot")
        return slot.item
    }
    // Ends the newest ticket the store waits for, as failed.
    function failLastTicket() {
        var ticket = apiClient.lastTicket
        apiClient.requestFinished(ticket, false, { ticket: ticket, ok: false,
            failures: [{ endpoint: "/api/v1/marketplace/install", message: "The server could not be reached.", followUp: false }] })
    }

    function test_open_install_opens_the_sheet_once() {
        var frame = frameOnHome()
        verify(installSheetOf(frame) === null, "the sheet was built before it was wanted")
        verify(frame.openInstall(subtitleRequest))
        var sheet = installSheetOf(frame)
        verify(sheet !== null)
        compare(String(sheet.objectName), "installSheet")
        tryCompare(sheet, "opened", true)
        verify(frame.installs.sheetOpen)
        compare(frame.installs.kind, "store")
        compare(frame.installs.name, "Subtitle Finder")
        compare(apiClient.targetFetches, 1)
        var shows = 0
        sheet.aboutToShow.connect(function() { shows += 1 })
        verify(frame.openInstall(subtitleRequest))           // pressed again: the same sheet, nothing new sent
        verify(installSheetOf(frame) === sheet)
        compare(shows, 0)
        compare(apiClient.targetFetches, 1)
    }

    function test_open_install_while_one_runs_shows_the_running_one() {
        var frame = frameOnHome()
        verify(frame.openInstall(subtitleRequest))
        var sheet = installSheetOf(frame)
        tryCompare(sheet, "opened", true)
        failLastTicket()
        // The client still holds a start it sent and never confirmed, so the install stays.
        apiClient.marketplaceInstallationHasOriginalStart = true
        sheet.close()
        tryCompare(sheet, "opened", false)
        verify(frame.installs.unfinished, "the install is not under way any more: " + frame.installs.state)

        var other = Object.assign({}, subtitleRequest, { extensionId: "sample.other", name: "Other Thing" })
        verify(frame.openInstall(other))
        tryCompare(sheet, "opened", true)
        compare(frame.installs.name, "Subtitle Finder")      // the running one
        compare(frame.installs.notice, frame.installs.words.oneAtATime)
        compare(apiClient.targetFetches, 1)
    }

    function test_see_install_reads_once() {
        var frame = frameOnHome()
        verify(!frame.seeInstall(), "nothing to see")
        verify(installSheetOf(frame) === null)
        compare(apiClient.installReads, 0)

        verify(frame.openInstall(subtitleRequest))
        var sheet = installSheetOf(frame)
        tryCompare(sheet, "opened", true)
        failLastTicket()
        // The client still holds a start it sent and never confirmed, so the install stays.
        apiClient.marketplaceInstallationHasOriginalStart = true
        sheet.close()
        tryCompare(sheet, "opened", false)
        apiClient.installReads = 0

        verify(frame.seeInstall())
        tryCompare(sheet, "opened", true)
        compare(apiClient.installReads, 1)
        wait(50)
        compare(apiClient.installReads, 1)
    }

    function test_open_install_for_a_refused_person_opens_no_sheet() {
        apiClient.homeRole = "member"
        var frame = makeFrame()
        compare(frame.topName, "homeView")
        var refusals = []
        frame.installs.refused.connect(function(kind) { refusals.push(kind) })
        verify(!frame.openInstall(subtitleRequest))
        compare(refusals, ["owner"])
        var sheet = installSheetOf(frame)
        verify(sheet === null || !sheet.visible, "a sheet opened for someone refused")
        compare(apiClient.targetFetches, 0)
    }

    // A store row pressed by someone the install store refuses, while an add-on from a list (which
    // needs no owner) is still being installed: no sheet, though an install is unfinished.
    function test_a_store_press_refused_while_a_list_install_runs_opens_no_sheet() {
        apiClient.homeRole = "member"
        var frame = makeFrame()
        compare(frame.topName, "homeView")
        verify(frame.openInstall({ kind: "list", extensionId: "sample.list", name: "List Thing",
                                   downloadUrl: "https://example.invalid/x.zip" }))
        compare(apiClient.sourceInstalls, 1)
        var sheet = installSheetOf(frame)
        tryCompare(sheet, "opened", true)
        sheet.close()
        tryCompare(sheet, "visible", false)
        verify(frame.installs.unfinished, "the list install is still under way: " + frame.installs.state)
        var refusals = []
        frame.installs.refused.connect(function(kind) { refusals.push(kind) })
        verify(!frame.openInstall(subtitleRequest), "the refused press opened the sheet on the list install")
        compare(refusals, ["owner"])
        verify(!installSheetOf(frame).visible, "a sheet opened for someone refused")
        compare(frame.installs.kind, "list")
        compare(apiClient.targetFetches, 0)
    }

    // The sheet is centred on the frame's own layer, which fills the frame; the sheet itself is
    // drawn in the window's overlay.
    function test_install_sheet_is_centred_on_the_frames_layer() {
        var frame = frameOnHome()
        var layer = child(frame, "installSheets")
        compare(layer.width, frame.width)
        compare(layer.height, frame.height)
        compare(layer.x, 0)
        compare(layer.y, 0)
        verify(frame.openInstall(subtitleRequest))
        var sheet = installSheetOf(frame)
        verify(sheet.parent === layer)
        tryCompare(sheet, "opened", true)
        compare(Math.round(sheet.x + sheet.width / 2), Math.round(layer.width / 2))
    }

    // Throwing every page away starts the install store anew, after every old place is hidden.
    function test_reset_all_starts_the_install_store_anew() {
        var frame = frameOnHome()
        var home = frame.navigationStack
        verify(frame.openInstall(subtitleRequest))
        var sheet = installSheetOf(frame)
        tryCompare(sheet, "opened", true)
        var homeShownAtForget = []
        frame.installs.forgetTyped.connect(function() { homeShownAtForget.push(home.visible) })

        frame.resetAll(true)
        verify(homeShownAtForget.length >= 1, "the install store was not started anew")
        compare(homeShownAtForget[0], false, "the store was started anew before the old places were hidden")
        compare(frame.installs.kind, "")
        compare(frame.installs.state, "idle")
        verify(!frame.installs.sheetOpen)
        tryCompare(sheet, "opened", false)
    }

    // The real order of a restore after a renewal that got no answer: the sign-in goes first, and
    // the install is forgotten then, by the install store itself; the sign-in comes back and the
    // restore follows, which changes nothing more about the install, and the person who runs the
    // server gets the first start.
    function test_a_restore_after_an_unanswered_renewal_forgets_the_install_at_the_sign_in_loss() {
        var frame = frameOnHome()
        verify(frame.openInstall(subtitleRequest))
        var sheet = installSheetOf(frame)
        tryCompare(sheet, "opened", true)
        var forgotten = []
        frame.installs.forgetTyped.connect(function() { forgotten.push(apiClient.authToken === "" ? "signed out" : "signed in") })

        apiClient.hasRefreshToken = true
        apiClient.signInKeptUnanswered = true
        apiClient.authToken = ""
        compare(forgotten.length >= 1 ? forgotten[0] : "", "signed out", "the install was not forgotten at the sign-in's loss")
        compare(frame.installs.kind, "")
        compare(frame.installs.state, "idle")
        verify(!frame.installs.sheetOpen)
        // The sheet is taken away with the sign-in; the one shown is gone, not only closed.
        tryVerify(function() { return installSheetOf(frame) === null }, 1000, "the sheet was kept at the sign-in's loss")

        apiClient.signInKeptUnanswered = false
        apiClient.authToken = "token"
        apiClient.sessionRestored()
        tryCompare(frame, "topName", "marketplaceSetupView")
        compare(frame.installs.kind, "")
        compare(frame.installs.state, "idle")
        verify(!frame.installs.sheetOpen)
        var after = installSheetOf(frame)
        verify(after === null || (!after.visible && !after.opened), "the sheet came back")
        compare(apiClient.targetFetches, 1, "nothing was asked for again")
        apiClient.hasRefreshToken = false
    }

    // Whether anything of an install sheet is drawn in the window's overlay.
    function sheetDrawn() {
        var overlay = host.Overlay.overlay
        return find(overlay, function(it) {
            return it.visible === true && (String(it.objectName) === "installSheet" || String(it.objectName) === "sheetTitle")
        }) !== null
    }

    // What the window's overlay draws now: each visible child that can be seen, with its opacity.
    // A popup's dimmed layer is a child of the overlay of its own, beside the popup.
    function overlayDrawn() {
        var overlay = host.Overlay.overlay
        var drawn = []
        for (var i = 0; i < overlay.children.length; ++i) {
            var it = overlay.children[i]
            if (it.visible && it.opacity > 0) {
                drawn.push(String(it) + " opacity " + it.opacity)
            }
        }
        return drawn
    }
    // Every request the install store can send, added up, as the stand-in counts them.
    function installRequests() {
        return apiClient.lastTicket + apiClient.targetFetches + apiClient.installReads + apiClient.sourceInstalls
    }

    // A sign-out with the install sheet open takes the sheet away at once, with no fade over the
    // sign-in page and nothing of the install it showed. Checked before any wait: a wait would
    // delete the sheet whether it was hidden or not.
    function test_a_sign_out_takes_the_install_sheet_away_at_once() {
        var frame = frameOnHome()
        compare(overlayDrawn(), [], "the overlay drew something before the sheet")
        verify(frame.openInstall(subtitleRequest))
        var sheet = installSheetOf(frame)
        tryCompare(sheet, "opened", true)
        verify(sheetDrawn())
        verify(overlayDrawn().length > 0)

        apiClient.authToken = ""
        verify(!child(frame, "installSheetSlot").active, "the sheet is still there after the sign-out")
        verify(!sheet.visible, "the sheet is still visible after the sign-out")
        verify(!sheet.opened, "the sheet is still open after the sign-out")
        compare(overlayDrawn(), [], "the overlay still draws the sheet or its dimmed layer")
        verify(!sheetDrawn(), "something of the sheet is drawn at the sign-out")
        wait(0)
        verify(installSheetOf(frame) === null, "the sheet was kept")
        verify(!sheetDrawn(), "something of the sheet is still drawn")
        compare(frame.installs.state, "idle")
        verify(!frame.installs.sheetOpen)
        tryCompare(frame, "topName", "connectView")
        verify(!sheetDrawn(), "something of the sheet is drawn over the sign-in page")
    }

    // A change of profile takes the sheet away at once too, and the page on top takes the
    // keyboard the sheet held.
    function test_a_change_of_profile_takes_the_install_sheet_away_at_once() {
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        var frame = frameOnHome()
        frame.topItem.forceActiveFocus()
        tryCompare(testWindow, "activeFocusItem", frame.topItem)
        verify(frame.openInstall(subtitleRequest))
        var sheet = installSheetOf(frame)
        tryCompare(sheet, "opened", true)
        verify(testWindow.activeFocusItem !== frame.topItem, "the sheet did not take the keyboard")

        apiClient.activeProfileId = "profile-2"
        apiClient.profileSelected("profile-2")
        verify(!child(frame, "installSheetSlot").active, "the sheet is still there after the change of profile")
        verify(!sheet.visible, "the sheet is still visible after the change of profile")
        compare(overlayDrawn(), [], "the overlay still draws the sheet or its dimmed layer")
        verify(!sheetDrawn(), "something of the sheet is drawn at the change of profile")
        wait(0)
        verify(installSheetOf(frame) === null, "the sheet was kept")
        verify(!sheetDrawn(), "something of the sheet is still drawn")
        compare(frame.topName, "homeView")
        tryCompare(testWindow, "activeFocusItem", frame.topItem)
        verify(!frame.installs.sheetOpen)
    }

    // After a sign-out the next install's sheet shows that install from its first moment, never
    // the name or the publisher of the one before.
    function test_after_a_sign_out_the_next_install_sheet_shows_only_its_own_install() {
        var frame = frameOnHome()
        verify(frame.openInstall(subtitleRequest))
        tryCompare(installSheetOf(frame), "opened", true)
        apiClient.authToken = ""
        tryCompare(frame, "topName", "connectView")
        apiClient.authToken = "token"

        // Every title and subtitle the sheet shows from here on.
        var shown = []
        function watch(sheet) {
            shown.push(String(sheet.title) + " / " + String(sheet.subtitle))
            sheet.titleChanged.connect(function() { shown.push(String(sheet.title) + " / " + String(sheet.subtitle)) })
            sheet.subtitleChanged.connect(function() { shown.push(String(sheet.title) + " / " + String(sheet.subtitle)) })
        }
        var slot = child(frame, "installSheetSlot")
        if (installSheetOf(frame) !== null) {
            watch(installSheetOf(frame))
        }
        slot.loaded.connect(function() { watch(slot.item) })

        var other = Object.assign({}, subtitleRequest, { extensionId: "sample.other-thing", name: "Other Thing",
                                                         publisher: "Other Works" })
        verify(frame.openInstall(other))
        var sheet = installSheetOf(frame)
        tryCompare(sheet, "opened", true)
        var words = frame.installs.words
        compare(sheet.title, words.installFor("Other Thing"))
        compare(sheet.subtitle, words.byWords("Other Works"))
        for (var i = 0; i < shown.length; ++i) {
            verify(shown[i].indexOf("Subtitle Finder") < 0 && shown[i].indexOf("Sample Works") < 0,
                   "the sheet showed the install before: " + shown[i])
        }
    }

    // A close by the person is the sheet's own: the same sheet fades out and is used again.
    function test_a_close_by_the_person_keeps_the_same_sheet_and_its_fade() {
        var frame = frameOnHome()
        verify(frame.openInstall(subtitleRequest))
        var sheet = installSheetOf(frame)
        tryCompare(sheet, "opened", true)
        sheet.close()
        verify(sheet.visible, "the sheet went without its fade")
        tryCompare(sheet, "visible", false)
        verify(child(frame, "installSheetSlot").active)
        verify(installSheetOf(frame) === sheet)
        verify(frame.openInstall(subtitleRequest))
        verify(installSheetOf(frame) === sheet, "a new sheet was made")
        tryCompare(sheet, "opened", true)
    }

    // A sign-out with the sheet open: the sign-in page's field takes the keyboard, and the frame
    // leaves it there.
    function test_a_sign_out_with_the_sheet_open_leaves_the_sign_in_field_the_keyboard() {
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        var frame = makeFrame(Object.assign({}, standIns, { connect: focusedConnectPage }))
        frame.navigationStack.replace(libraryPage, { stackView: frame.navigationStack, sectionFilter: "all" }, StackView.Immediate)
        compare(frame.topName, "homeView")
        verify(frame.openInstall(subtitleRequest))
        tryCompare(installSheetOf(frame), "opened", true)

        apiClient.authToken = ""
        tryCompare(frame, "topName", "connectView")
        var field = frame.topItem.field
        tryCompare(testWindow, "activeFocusItem", field)
        wait(50)
        compare(testWindow.activeFocusItem, field, "the field lost the keyboard")
    }

    function test_a_sign_out_with_the_sheet_open_sends_nothing_and_forgets_the_install_data() {
        return [
            { tag: "an install just opened", unconfirmed: false },
            { tag: "a start the client never confirmed", unconfirmed: true }
        ]
    }
    // The sheet's own closing at a sign-out lets the install go without a request, and the store
    // then forgets the install as it does at every sign-out.
    function test_a_sign_out_with_the_sheet_open_sends_nothing_and_forgets_the_install(data) {
        var frame = frameOnHome()
        verify(frame.openInstall(subtitleRequest))
        var sheet = installSheetOf(frame)
        tryCompare(sheet, "opened", true)
        if (data.unconfirmed) {
            failLastTicket()
            apiClient.marketplaceInstallationHasOriginalStart = true
        }
        var sent = installRequests()
        var forgotten = 0
        frame.installs.forgetTyped.connect(function() { forgotten += 1 })

        apiClient.authToken = ""
        verify(!sheet.visible, "the sheet is still visible after the sign-out")
        compare(installRequests(), sent, "a request went out at the sign-out")
        verify(forgotten >= 1, "the install was not forgotten")
        compare(frame.installs.kind, "")
        compare(frame.installs.state, "idle")
        verify(!frame.installs.sheetOpen)
        tryCompare(frame, "topName", "connectView")
        wait(50)
        compare(installRequests(), sent, "a request went out after the sign-out")
        compare(frame.installs.kind, "")
        compare(frame.installs.state, "idle")
        compare(frame.installs.name, "")
        verify(!frame.installs.sheetOpen)
        verify(!frame.installs.unfinished)
        apiClient.marketplaceInstallationHasOriginalStart = false
    }

    // A key typed in the sheet is emptied at the sign-out, while the sheet still lives. The frame's
    // stand-in client cannot bring the install to its key step, so the key part here is a stand-in
    // too: what the sheet empties when it closes.
    function test_a_key_typed_in_the_sheet_is_emptied_at_the_sign_out() {
        var frame = frameOnHome()
        verify(frame.openInstall(subtitleRequest))
        var sheet = installSheetOf(frame)
        tryCompare(sheet, "opened", true)
        var keys = Qt.createQmlObject("import QtQml; QtObject { property string typed: \"typed-before-the-sign-out\"; "
                                      + "property int emptied: 0; function emptyAll() { typed = \"\"; emptied += 1 } }",
                                      testCase)
        sheet.keysPart = keys

        apiClient.authToken = ""
        compare(keys.typed, "", "the typed key was kept at the sign-out")
        verify(keys.emptied >= 1)
        verify(!sheet.visible)
        wait(0)
        verify(installSheetOf(frame) === null, "the sheet was kept")
        compare(keys.typed, "")
        keys.destroy()
    }

    // The question before an install is stopped, open at the sign-out, goes with the sheet at
    // once, and nothing it asks about is sent.
    function test_the_stop_question_open_at_the_sign_out_goes_with_the_sheet() {
        var frame = frameOnHome()
        compare(overlayDrawn(), [], "the overlay drew something before the sheet")
        verify(frame.openInstall(subtitleRequest))
        var sheet = installSheetOf(frame)
        tryCompare(sheet, "opened", true)
        sheet.askStop()
        var question = sheet.question
        tryCompare(question, "opened", true)
        compare(question.title, frame.installs.words.stopQuestion.title)
        var sent = installRequests()

        apiClient.authToken = ""
        verify(!question.visible, "the question is still visible after the sign-out")
        verify(!sheet.visible, "the sheet is still visible after the sign-out")
        compare(overlayDrawn(), [], "the overlay still draws the question, the sheet or a dimmed layer")
        compare(installRequests(), sent, "a request went out at the sign-out")
        wait(0)
        verify(installSheetOf(frame) === null, "the sheet was kept")
        compare(overlayDrawn(), [])
        tryCompare(frame, "topName", "connectView")
        compare(installRequests(), sent, "a request went out after the sign-out")
        compare(frame.installs.state, "idle")
    }

    // A sheet that was opened and closed again is let go at a change of profile and nothing else
    // is done: a field of another popup keeps the keyboard.
    function test_a_change_of_profile_leaves_another_popups_field_the_keyboard() {
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        var frame = frameOnHome()
        verify(frame.openInstall(subtitleRequest))
        var sheet = installSheetOf(frame)
        tryCompare(sheet, "opened", true)
        sheet.close()
        tryCompare(sheet, "visible", false)
        verify(child(frame, "installSheetSlot").active)

        var other = createTemporaryObject(otherPopup, host)
        other.open()
        tryCompare(other, "opened", true)
        other.field.forceActiveFocus()
        tryCompare(testWindow, "activeFocusItem", other.field)

        apiClient.activeProfileId = "profile-2"
        apiClient.profileSelected("profile-2")
        verify(!child(frame, "installSheetSlot").active, "the closed sheet was kept")
        compare(testWindow.activeFocusItem, other.field, "the field lost the keyboard at once")
        wait(50)
        compare(testWindow.activeFocusItem, other.field, "the field lost the keyboard")
        other.close()
    }
    Component {
        id: otherPopup
        Popup {
            property alias field: otherField
            modal: false
            focus: true
            width: 120; height: 40
            TextInput { id: otherField; objectName: "otherField"; anchors.fill: parent }
        }
    }

    // "Open it" in the sheet opens the add-on's page through the frame.
    function test_open_it_in_the_sheet_opens_the_add_ons_page() {
        var frame = frameOnHome()
        frame.installs.openAddonAsked("elixir.modules.debrid")
        settle(frame)
        compare(frame.current, "extensions")
        compare(frame.topName, "extensionControlView")
        compare(frame.topItem.extensionId, "elixir.modules.debrid")
    }

    // ---- the first start and the road to a row of Settings ----

    function test_someone_who_does_not_run_the_server_never_sees_the_first_start_data() {
        return [
            { tag: "a member", role: "member", type: "account", rights: ["settings_manage", "extensions_manage", "server_admin"] },
            { tag: "an admin", role: "admin", type: "account", rights: ["settings_manage", "extensions_manage", "server_admin"] },
            { tag: "a managed profile of the owner", role: "owner", type: "managed", rights: ["settings_manage", "extensions_manage", "server_admin"] },
            { tag: "the owner without every right", role: "owner", type: "account", rights: ["settings_manage", "extensions_manage"] },
            { tag: "nobody known yet", role: "", type: "", rights: [] }
        ]
    }
    function test_someone_who_does_not_run_the_server_never_sees_the_first_start(data) {
        apiClient.homeRole = data.role
        apiClient.activeProfileType = data.type
        apiClient.capabilities = data.rights
        var frame = makeFrame()
        compare(frame.topName, "homeView")
        compare(frame.topItem.sectionFilter, "all")
        var setups = countSetups(frame)
        apiClient.sessionRestored()                          // a gate again
        settle(frame)
        compare(frame.topName, "homeView")
        frame.resetAll(true)
        settle(frame)
        compare(frame.topName, "homeView")
        compare(setups.setups, 0)
        verify(!frame.covered)
    }

    function test_the_first_start_is_the_new_card() {
        var frame = makeFrame()
        compare(frame.defaultPageSources.setup, "addons/FirstStartPage.qml")
        compare(frame.defaultPageSources.store, "addons/StorePage.qml")
        compare(frame.topName, "marketplaceSetupView")       // the owner, after a gate
        verify(frame.firstStartWanted())
        apiClient.capabilities = ["settings_manage", "server_admin"]
        verify(!frame.firstStartWanted())
    }

    // The first start runs from the window's very top, under the window's own buttons, as the
    // sign-in page does, and the strip there still moves the window.
    function test_the_first_start_takes_the_whole_window_from_the_top() {
        var frame = makeFrame()
        frame.titleBarInset = 32
        compare(frame.topName, "marketplaceSetupView")
        verify(frame.covered)
        var pages = child(frame, "glasshousePages")
        compare(pages.x, 0)
        compare(pages.y, 0)
        compare(pages.height, frame.height)
        verify(child(frame, "glasshouseTitleDrag").visible)
        verify(!child(frame, "glasshouseSidebar").visible)
        verify(!child(frame, "glasshouseToolbar").visible)
        frame.navigationStack.replace(libraryPage, { stackView: frame.navigationStack, sectionFilter: "all" }, StackView.Immediate)
        compare(pages.y, Glasshouse.Tokens.toolbarH)
        verify(!child(frame, "glasshouseTitleDrag").visible)
    }

    function test_open_settings_at_a_row_opens_settings_with_that_row() {
        var frame = withRebuiltSettings()
        // From Home: Settings comes into sight, and its page opens the row once.
        verify(frame.openSettingsAt("sources.store"))
        settle(frame)
        compare(frame.current, "settings")
        var page = frame.topItem
        compare(page.rowsOpened.length, 1)
        compare(page.rowsOpened[0].row, "sources.store")
        verify(page.rowsOpened[0].shown, "the row was asked for before Settings was in sight")

        // Settings deep and out of sight: back to its first page while hidden, then shown.
        var stack = frame.navigationStack
        stack.push(countedDeepPage, { stackView: stack })
        settle(frame)
        var deep = frame.topItem
        frame.open("home")
        settle(frame)
        deep.shownTimes = 0
        verify(frame.openSettingsAt("sources.store"))
        settle(frame)
        compare(deep.shownTimes, 0, "the page over Settings came into sight on the way")
        verify(frame.topItem === page)
        compare(page.rowsOpened.length, 2)
        compare(page.rowsOpened[1].depth, 2)

        // Settings in sight with a page over it: its own Back to the first page, then the row.
        stack.push(advancedPage, { stackView: stack })
        settle(frame)
        verify(frame.openSettingsAt("sources.store"))
        settle(frame)
        verify(frame.topItem === page)
        compare(page.rowsOpened.length, 3)

        // A group the person may not see: Settings opens, and the answer is false. (A row the
        // person may not see in a group they can see still answers true: its group opens.)
        rowAnswer = false
        frame.open("home")
        settle(frame)
        verify(!frame.openSettingsAt("sources.store"))
        settle(frame)
        compare(frame.current, "settings")
        compare(page.rowsOpened.length, 4)

        // Signed out: the sign-in page, and false.
        frame.open("home")
        settle(frame)
        apiClient.authToken = ""
        verify(!frame.openSettingsAt("sources.store"))
        tryCompare(frame, "topName", "connectView")
    }
    // After the road to a row the keyboard is on the Settings page itself, never on the page
    // left behind, which is out of sight: typed keys would go nowhere the person can see.
    function test_open_settings_at_a_row_gives_the_settings_page_the_keyboard() {
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        var frame = withRebuiltSettings()
        var home = frame.topItem
        home.forceActiveFocus()
        tryCompare(testWindow, "activeFocusItem", home)
        verify(frame.openSettingsAt("sources.store"))
        settle(frame)
        var page = frame.topItem
        compare(page.objectName, "settingsPage")
        verify(!home.visible)
        tryCompare(testWindow, "activeFocusItem", page)          // the Settings page holds the keyboard

        // From Settings' own page over it, and for a row in a group the person may not see.
        frame.navigationStack.push(advancedPage, { stackView: frame.navigationStack })
        settle(frame)
        frame.topItem.forceActiveFocus()
        tryCompare(testWindow, "activeFocusItem", frame.topItem)
        verify(frame.openSettingsAt("sources.store"))
        settle(frame)
        tryCompare(testWindow, "activeFocusItem", page)
        frame.open("home")
        settle(frame)
        frame.topItem.forceActiveFocus()
        tryCompare(testWindow, "activeFocusItem", frame.topItem)
        rowAnswer = false
        verify(!frame.openSettingsAt("sources.store"))
        settle(frame)
        tryCompare(testWindow, "activeFocusItem", page)
    }
    Component {
        id: countedDeepPage
        Page {
            objectName: "advancedExtensionsView"
            property int shownTimes: 0
            onVisibleChanged: if (visible) shownTimes += 1
        }
    }

    // After a sign-in the frame decides the first page: the first start for the person who runs
    // the server, the library for everyone else, who never sees the first start. The real
    // Welcome page in the frame, signed in by hand. (A stack with no frame keeps the Welcome
    // store's own first page: tst_GlasshouseWelcomeStore holds that.)
    function test_after_a_sign_in_the_frame_decides_the_first_page_data() {
        return [
            { tag: "the person who runs the server", role: "owner", top: "marketplaceSetupView", setups: 1 },
            { tag: "anyone else", role: "member", top: "homeView", setups: 0 }
        ]
    }
    function test_after_a_sign_in_the_frame_decides_the_first_page(data) {
        failOnWarning(/./)
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        apiClient.homeRole = data.role
        standWelcome({ baseUrl: "http://192.0.2.10:44301", email: "sam@example.test" })
        apiClient.authToken = ""
        mirrored = true
        var frame = makeFrame(Object.assign({}, standIns, { connect: realWelcomePage }))
        var page = frame.topItem
        compare(page.objectName, "connectView")
        cardShows(page)
        var counter = countSetups(frame)
        var input = textInputOf(findChild(page, "connectAccountPassword"))
        page.card.reveal(input)
        waitForRendering(page)
        mouseClick(input)
        verify(input.activeFocus, "the password field has the keyboard")
        keyClick("l"); keyClick("a"); keyClick("m"); keyClick("p")
        keyClick(Qt.Key_Return)
        var out = welcomeClient.outstanding("signIn")
        compare(out.length, 1)
        verify(welcomeClient.signInWorks(out[0]))
        welcomeClient.deliver()
        var moment = findChild(page, "signedInMoment")
        tryCompare(moment, "running", true)
        moment.stop()
        moment.triggered()
        settle(frame)
        compare(frame.topName, data.top)
        compare(frame.navigationStack.depth, 1)
        compare(counter.setups, data.setups)
        if (data.top === "homeView") {
            compare(frame.topItem.sectionFilter, "all")
            verify(!frame.covered)
        } else {
            verify(frame.topItem.note !== undefined, "the frame's own first page")
        }
        compare(welcomeClient.called("fetchLibrary"), 1)
        leaveWelcome(frame)
    }

    // ---- the keyboard on Home ----

    // A sign-in page and a first start that take the keyboard themselves, as the real ones do: a
    // field inside each.
    Component {
        id: focusedConnectPage
        Page {
            objectName: "connectView"
            property alias field: connectField
            Item { id: connectField; objectName: "connectField"; width: 10; height: 10 }
            // A turn after it is made, as the real pages' fields do, once the stack has put
            // the page in place.
            function takeKeyboard() { connectField.forceActiveFocus() }
            Component.onCompleted: Qt.callLater(takeKeyboard)
        }
    }
    Component {
        id: focusedSetupPage
        Page {
            objectName: "marketplaceSetupView"
            property alias field: setupField
            Item { id: setupField; objectName: "setupField"; width: 10; height: 10 }
            // A turn after it is made, as the real pages' fields do, once the stack has put
            // the page in place.
            function takeKeyboard() { setupField.forceActiveFocus() }
            Component.onCompleted: Qt.callLater(takeKeyboard)
        }
    }

    function test_someone_who_does_not_run_the_server_starts_with_home_holding_the_keyboard_data() {
        return [
            { tag: "a member", role: "member", type: "account", rights: ["settings_manage", "extensions_manage", "server_admin"] },
            { tag: "an admin", role: "admin", type: "account", rights: ["settings_manage", "extensions_manage", "server_admin"] },
            { tag: "a managed profile of the owner", role: "owner", type: "managed", rights: ["settings_manage", "extensions_manage", "server_admin"] },
            { tag: "the owner without every right", role: "owner", type: "account", rights: ["settings_manage", "extensions_manage"] }
        ]
    }
    // Home's page itself holds the keyboard from the start, so keys reach it before any click;
    // no control on it is ringed.
    function test_someone_who_does_not_run_the_server_starts_with_home_holding_the_keyboard(data) {
        apiClient.homeRole = data.role
        apiClient.activeProfileType = data.type
        apiClient.capabilities = data.rights
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        var frame = makeFrame()
        compare(frame.topName, "homeView")
        tryCompare(testWindow, "activeFocusItem", frame.topItem)
        wait(50)
        verify(testWindow.activeFocusItem === frame.topItem, "the keyboard moved off Home's page")
    }

    // A kept sign-in brought back at the start: the new Home holds the keyboard, also once the
    // sign-in page that held it is gone.
    function test_a_restored_session_for_someone_not_the_owner_gives_home_the_keyboard() {
        apiClient.homeRole = "admin"
        apiClient.authToken = ""
        apiClient.hasRefreshToken = true
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        var frame = makeFrame(Object.assign({}, standIns, { connect: focusedConnectPage }))
        compare(frame.topName, "connectView")
        tryCompare(testWindow, "activeFocusItem", frame.topItem.field)
        apiClient.authToken = "token"
        apiClient.sessionRestored()
        settle(frame)
        compare(frame.topName, "homeView")
        tryCompare(testWindow, "activeFocusItem", frame.topItem)
        wait(50)
        verify(testWindow.activeFocusItem === frame.topItem, "the keyboard moved off Home's page")
        apiClient.hasRefreshToken = false
    }

    // Every page thrown away and Home made again: the new Home's page holds the keyboard, not
    // anything of the old one.
    function test_a_reset_for_someone_not_the_owner_gives_the_new_home_the_keyboard() {
        apiClient.homeRole = "admin"
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        var frame = makeFrame()
        var old = frame.topItem
        var probe = Qt.createQmlObject("import QtQuick; Item { width: 1; height: 1 }", old)
        probe.forceActiveFocus()
        tryCompare(testWindow, "activeFocusItem", probe)
        frame.resetAll(true)
        settle(frame)
        compare(frame.topName, "homeView")
        verify(frame.topItem !== old)
        tryCompare(testWindow, "activeFocusItem", frame.topItem)
        wait(50)
        verify(testWindow.activeFocusItem === frame.topItem, "the keyboard moved off the new Home's page")
    }

    // The first start and the sign-in page take the keyboard themselves; the frame never moves it
    // from them to the page.
    function test_the_frame_leaves_the_first_start_and_the_sign_in_page_their_own_keyboard() {
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        var frame = makeFrame(Object.assign({}, standIns, { setup: focusedSetupPage }))
        compare(frame.topName, "marketplaceSetupView")
        tryCompare(testWindow, "activeFocusItem", frame.topItem.field)
        wait(50)
        verify(testWindow.activeFocusItem === frame.topItem.field, "the first start's field lost the keyboard")
        frame.destroy()
        wait(0)

        apiClient.authToken = ""
        var signedOut = makeFrame(Object.assign({}, standIns, { connect: focusedConnectPage }))
        compare(signedOut.topName, "connectView")
        tryCompare(testWindow, "activeFocusItem", signedOut.topItem.field)
        signedOut.resetAll(false)
        compare(signedOut.topName, "connectView")
        tryCompare(testWindow, "activeFocusItem", signedOut.topItem.field)
        wait(50)
        verify(testWindow.activeFocusItem === signedOut.topItem.field, "the sign-in field lost the keyboard")
    }

    // Signed in by hand on the sign-in page, as its store does it: the library pushed into the
    // stack that held the field gets the keyboard.
    function test_a_sign_in_by_hand_as_someone_not_the_owner_gives_home_the_keyboard() {
        apiClient.homeRole = "admin"
        apiClient.authToken = ""
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        var frame = makeFrame(Object.assign({}, standIns, { connect: focusedConnectPage }))
        compare(frame.topName, "connectView")
        tryCompare(testWindow, "activeFocusItem", frame.topItem.field)
        apiClient.authToken = "token"
        var stack = frame.navigationStack
        stack.clear()
        var first = frame.firstPage("home", stack, true)
        stack.push(first.source, first.properties)
        settle(frame)
        compare(frame.topName, "homeView")
        tryCompare(testWindow, "activeFocusItem", frame.topItem)
    }

    // A click on Home while on its first page builds the page again; the keyboard stays in the
    // toolbar's search where the person put it.
    function test_a_click_on_home_keeps_the_keyboard_in_the_search() {
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        var frame = frameOnHome()
        var search = child(frame, "glasshouseSearch")
        verify(search.visible)
        var input = find(search, function(it) { return it.cursorPosition !== undefined && it.echoMode !== undefined })
        verify(input !== null)
        input.forceActiveFocus()
        tryCompare(input, "activeFocus", true)
        var before = frame.topItem
        frame.open("home")
        compare(frame.topName, "homeView")
        verify(frame.topItem !== before, "Home's page was not built again")
        wait(50)
        verify(input.activeFocus, "the search lost the keyboard")
    }

    // ---- the keyboard and a change of place ----
    //
    // A place out of sight is only hidden, and a hidden item keeps the keyboard: keys typed next
    // would act on a page nobody sees. The frame takes the keyboard out of every place that is not
    // in sight, and when a place comes into sight again it gives the keyboard back to the control
    // it took it from.

    // The stack of pages that holds the keyboard now, or null when none does.
    function stackWithKeyboard(frame) {
        var pages = child(frame, "glasshousePages")
        for (var at = testWindow.activeFocusItem; at !== null && at !== undefined; at = at.parent) {
            if (at.parent === pages) {
                return at
            }
        }
        return null
    }
    // True when no stack but the place in sight holds the keyboard.
    function keyboardOnlyInSight(frame) {
        var holder = stackWithKeyboard(frame)
        return holder === null || holder === frame.stacks[frame.current]
    }
    // A control in a page that can hold the keyboard.
    function probeIn(page) {
        return Qt.createQmlObject("import QtQuick; Item { width: 1; height: 1 }", page)
    }

    // A press in the sidebar takes no keyboard itself: the frame takes it out of the place left,
    // and it waits on the frame.
    function test_a_press_in_the_sidebar_takes_the_keyboard_out_of_the_place_left() {
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        var frame = frameOnHome()
        var home = frame.navigationStack
        var probe = probeIn(frame.topItem)
        probe.forceActiveFocus()
        tryCompare(testWindow, "activeFocusItem", probe)

        mouseClick(child(frame, "navigation_settings"))
        compare(frame.current, "settings")
        verify(!within(testWindow.activeFocusItem, home), "the keyboard stayed in the place left")
        settle(frame)
        wait(50)
        verify(!within(testWindow.activeFocusItem, home), "the keyboard went back into the place left")
        compare(testWindow.activeFocusItem, frame, "the keyboard did not wait on the frame")
    }

    function test_every_road_that_changes_the_place_takes_the_keyboard_out_data() {
        return [
            { tag: "open", from: "home", to: "find_media" },
            { tag: "showLibrarySection", from: "home", to: "movies" },
            { tag: "openAcquisition", from: "home", to: "acquisition" },
            { tag: "openLibraryList", from: "home", to: "series" },
            { tag: "openAddon from out of sight", from: "home", to: "extensions" },
            { tag: "openStore from out of sight", from: "home", to: "extensions" },
            { tag: "the online sign-in running out in Settings", from: "settings", to: "home" },
            { tag: "openLive with an add-on's page on top of Live", from: "home", to: "live" }
        ]
    }
    // Every road that changes the place leaves the keyboard in no place but the one in sight: at
    // once, and a moment later.
    function test_every_road_that_changes_the_place_takes_the_keyboard_out(data) {
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        var frame = frameOnHome()
        if (data.to === "series") {
            // A page over the list, so that the road brings the hidden place back to its list.
            frame.open("series")
            settle(frame)
            frame.navigationStack.push(detailsPage, { stackView: frame.navigationStack }, StackView.Immediate)
            frame.open("home")
            settle(frame)
        }
        if (data.to === "live") {
            frame.open("live")
            settle(frame)
            frame.navigationStack.push(controlPage, { stackView: frame.navigationStack, extensionId: "sample.live" }, StackView.Immediate)
            frame.open("home")
            settle(frame)
        }
        if (data.from !== frame.current) {
            frame.open(data.from)
            settle(frame)
        }
        var left = frame.navigationStack
        var probe = probeIn(frame.topItem)
        probe.forceActiveFocus()
        tryCompare(testWindow, "activeFocusItem", probe)

        if (data.tag === "open") {
            frame.open("find_media")
        } else if (data.tag === "showLibrarySection") {
            frame.showLibrarySection("movies")
        } else if (data.tag === "openAcquisition") {
            frame.openAcquisition()
        } else if (data.tag === "openLibraryList") {
            frame.openLibraryList("series")
        } else if (data.tag === "openAddon from out of sight") {
            frame.openAddon("sample.x")
        } else if (data.tag === "openStore from out of sight") {
            frame.openStore({})
        } else if (data.tag === "the online sign-in running out in Settings") {
            controlPlaneClient.authExpired("")
        } else {
            compare(frame.stacks["live"].currentItem.objectName, "extensionControlView")
            frame.openLive()
        }
        compare(frame.current, data.to)
        verify(!within(testWindow.activeFocusItem, left), "the keyboard stayed in the place left")
        verify(keyboardOnlyInSight(frame), "a place out of sight holds the keyboard")
        settle(frame)
        wait(50)
        verify(!within(testWindow.activeFocusItem, left), "the keyboard went back into the place left")
        verify(keyboardOnlyInSight(frame), "a place out of sight holds the keyboard a moment later")
    }

    // Letters typed after leaving a place go into no field of it.
    function test_a_field_in_a_place_left_takes_no_letters() {
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        var frame = frameOnHome()
        var field = Qt.createQmlObject("import QtQuick; TextInput { width: 100; height: 20 }", frame.topItem)
        field.forceActiveFocus()
        tryCompare(field, "activeFocus", true)
        mouseClick(child(frame, "navigation_acquisition"))
        settle(frame)
        compare(frame.current, "acquisition")
        keyClick("a")
        keyClick(Qt.Key_Return)
        compare(field.text, "", "letters went into a field out of sight")
    }

    // A Home page that takes the keyboard itself a moment after it is put out of sight, as a page
    // does that hears an answer late.
    Component {
        id: lateLibraryPage
        Page {
            id: late
            objectName: "homeView"
            property int takes: 0
            Timer {
                id: lateTake
                interval: 100
                onTriggered: {
                    late.takes += 1
                    late.forceActiveFocus()
                }
            }
            onVisibleChanged: if (!visible) lateTake.restart()
        }
    }
    // A page out of sight that takes the keyboard late, after the change of place is over, does not
    // keep it.
    function test_a_page_out_of_sight_that_takes_the_keyboard_late_does_not_keep_it() {
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        var frame = makeFrame(Object.assign({}, standIns, { library: lateLibraryPage }))
        frame.navigationStack.replace(lateLibraryPage, { stackView: frame.navigationStack, sectionFilter: "all" }, StackView.Immediate)
        var home = frame.navigationStack
        var page = frame.topItem
        mouseClick(child(frame, "navigation_settings"))
        settle(frame)
        compare(frame.current, "settings")
        tryCompare(page, "takes", 1)
        verify(!within(testWindow.activeFocusItem, home), "the page out of sight kept the keyboard it took late")
        wait(50)
        verify(!within(testWindow.activeFocusItem, home), "the page out of sight holds the keyboard a moment later")
    }

    // A Home page with a menu that gives the keyboard back to its button when it closes, without
    // asking whether the button is in sight.
    Component {
        id: menuLibraryPage
        Page {
            id: withMenu
            objectName: "homeView"
            property alias button: menuButton
            property alias menu: menu
            Item { id: menuButton; width: 20; height: 20; activeFocusOnTab: true }
            Popup {
                id: menu
                modal: false
                focus: true
                width: 80; height: 40
                onClosed: menuButton.forceActiveFocus()
            }
        }
    }
    // A menu open in a place that goes out of sight, closed afterwards: its button does not get
    // the keyboard back there.
    function test_a_menu_closing_in_a_place_left_does_not_put_the_keyboard_back_there() {
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        var frame = makeFrame(Object.assign({}, standIns, { library: menuLibraryPage }))
        frame.navigationStack.replace(menuLibraryPage, { stackView: frame.navigationStack, sectionFilter: "all" }, StackView.Immediate)
        var home = frame.navigationStack
        var page = frame.topItem
        page.button.forceActiveFocus()
        tryCompare(testWindow, "activeFocusItem", page.button)
        page.menu.open()
        tryCompare(page.menu, "opened", true)
        verify(!within(testWindow.activeFocusItem, home), "the menu did not take the keyboard")

        frame.open("settings")
        compare(frame.current, "settings")
        page.menu.close()
        tryCompare(page.menu, "visible", false)
        verify(!within(testWindow.activeFocusItem, home), "the closing menu put the keyboard back into the place left")
        wait(50)
        verify(!within(testWindow.activeFocusItem, home), "the keyboard is in the place left a moment later")
    }

    // Back from a place's first page closes the place: the keyboard leaves it at once, and the
    // place gone back to has its control's keyboard again.
    function test_back_from_a_first_page_takes_the_keyboard_out_of_the_place_closed() {
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        var frame = frameOnHome()
        frame.open("movies")
        settle(frame)
        var films = frame.topItem
        var filmsProbe = probeIn(films)
        filmsProbe.forceActiveFocus()
        tryCompare(testWindow, "activeFocusItem", filmsProbe)
        frame.open("settings")
        settle(frame)
        var closed = frame.navigationStack
        var settingsProbe = probeIn(frame.topItem)
        settingsProbe.forceActiveFocus()
        tryCompare(testWindow, "activeFocusItem", settingsProbe)

        // Where the keyboard is the moment the place changes, after the frame's own handling.
        var heldInClosed = null
        frame.currentChanged.connect(function() {
            if (heldInClosed === null) {
                heldInClosed = within(testWindow.activeFocusItem, closed)
            }
        })
        frame.navigationStack.pop()
        tryCompare(frame, "current", "movies")
        compare(heldInClosed, false, "the place closed held the keyboard when the place changed")
        verify(!within(testWindow.activeFocusItem, closed), "the keyboard stayed in the place closed")
        tryCompare(testWindow, "activeFocusItem", filmsProbe)
    }

    // A second window, to put the test window behind.
    Component {
        id: otherWindow
        Window { width: 200; height: 120; visible: true; transientParent: null }
    }
    // The window put behind another and brought back to the front: the place left while it was
    // behind does not get the keyboard back.
    function test_the_window_coming_back_to_the_front_gives_a_place_left_no_keyboard() {
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        var frame = frameOnHome()
        var home = frame.navigationStack
        var probe = probeIn(frame.topItem)
        probe.forceActiveFocus()
        tryCompare(testWindow, "activeFocusItem", probe)
        var other = createTemporaryObject(otherWindow, null)
        other.requestActivate()
        tryCompare(testWindow, "active", false)

        frame.open("settings")
        settle(frame)
        wait(50)
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        verify(!within(testWindow.activeFocusItem, home), "the place left got the keyboard back with the window")
        wait(50)
        verify(!within(testWindow.activeFocusItem, home), "the place left holds the keyboard a moment later")
    }

    // A Home page with controls of the kinds that show where the keyboard is: the kit's button,
    // whose ring shows while it holds the keyboard, and controls that show a ring only when Tab
    // brought the keyboard (visualFocus, read from focusReason).
    Component {
        id: ringLibraryPage
        Page {
            objectName: "homeView"
            property alias start: ringStart
            property alias button: ringButton
            property alias tabbed: ringTabbed
            property alias clicked: ringClicked
            Item { id: ringStart; width: 10; height: 10; activeFocusOnTab: true }
            Glasshouse.Btn { id: ringButton; y: 20; text: "Play" }
            Control { id: ringTabbed; y: 60; width: 20; height: 20; focusPolicy: Qt.StrongFocus }
            Control { id: ringClicked; y: 90; width: 20; height: 20; focusPolicy: Qt.StrongFocus }
        }
    }
    function ringOf(button) {
        return find(button, function(it) { return it.border !== undefined && it.border.width === 3 })
    }
    // Tab from the page's first stop until the control holds the keyboard.
    function tabTo(page, control) {
        page.start.forceActiveFocus(Qt.TabFocusReason)
        tryCompare(page.start, "activeFocus", true)
        for (var i = 0; i < 8 && !control.activeFocus; ++i) {
            keyClick(Qt.Key_Tab)
        }
        verify(control.activeFocus, "Tab did not reach the control")
    }
    // Out of a place and back: the control that held the keyboard holds it again, the way it held
    // it. A ring that Tab had placed is there again, and a control that held the keyboard without
    // Tab gets no ring.
    function test_coming_back_gives_the_control_its_keyboard_again_as_it_held_it() {
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        var frame = makeFrame(Object.assign({}, standIns, { library: ringLibraryPage }))
        frame.navigationStack.replace(ringLibraryPage, { stackView: frame.navigationStack, sectionFilter: "all" }, StackView.Immediate)
        var home = frame.navigationStack
        var page = frame.topItem

        // Tab placed the ring on a control.
        tabTo(page, page.tabbed)
        verify(page.tabbed.visualFocus, "Tab placed no ring")
        mouseClick(child(frame, "navigation_settings"))
        settle(frame)
        verify(!within(testWindow.activeFocusItem, home), "the keyboard stayed in the place left")
        verify(!page.tabbed.activeFocus)
        mouseClick(child(frame, "navigation_home"))
        settle(frame)
        tryCompare(testWindow, "activeFocusItem", page.tabbed)
        verify(page.tabbed.visualFocus, "the ring Tab had placed is not there again")

        // The kit's button, reached by Tab: its ring goes with the place and comes back with it.
        tabTo(page, page.button)
        var ring = ringOf(page.button)
        verify(ring !== null)
        verify(ring.visible, "the button showed no ring")
        mouseClick(child(frame, "navigation_settings"))
        settle(frame)
        verify(!within(testWindow.activeFocusItem, home), "the keyboard stayed in the place left")
        mouseClick(child(frame, "navigation_home"))
        settle(frame)
        tryCompare(testWindow, "activeFocusItem", page.button)
        verify(ring.visible, "the button's ring is not there again")

        // A control that got the keyboard from a click: back again, and no ring.
        page.clicked.forceActiveFocus(Qt.MouseFocusReason)
        tryCompare(testWindow, "activeFocusItem", page.clicked)
        verify(!page.clicked.visualFocus)
        mouseClick(child(frame, "navigation_settings"))
        settle(frame)
        verify(!within(testWindow.activeFocusItem, home), "the keyboard stayed in the place left")
        mouseClick(child(frame, "navigation_home"))
        settle(frame)
        tryCompare(testWindow, "activeFocusItem", page.clicked)
        verify(!page.clicked.visualFocus, "a ring appeared that was not there")
    }

    // A control on the Add-ons list, then one add-on's page put over the list at once while the
    // place is out of sight: the stack hides the list as soon as the page is on it, so coming
    // back, the control under the page on top is given nothing. The control is hidden here and
    // not on the page on top; either check alone refuses it. The case only the check of the page
    // on top refuses (a page still sliding over the control) has a test of its own below.
    function test_coming_back_gives_nothing_to_a_control_hidden_under_a_page_put_on_top() {
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        var frame = frameOnHome()
        frame.open("extensions")
        settle(frame)
        var addOns = frame.navigationStack
        var probe = probeIn(frame.topItem)
        probe.forceActiveFocus()
        tryCompare(testWindow, "activeFocusItem", probe)
        mouseClick(child(frame, "navigation_home"))
        settle(frame)
        verify(!within(testWindow.activeFocusItem, addOns), "the keyboard stayed in the place left")

        frame.openAddon("sample.x")
        settle(frame)
        compare(frame.current, "extensions")
        compare(frame.topName, "extensionControlView")
        wait(50)
        verify(!probe.activeFocus, "the keyboard was given to the page under the page on top")
        verify(keyboardOnlyInSight(frame), "a place out of sight holds the keyboard")
    }

    // Meanwhile the person put the keyboard in the toolbar's search: coming back leaves it there.
    function test_coming_back_leaves_the_keyboard_where_the_person_put_it() {
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        var frame = frameOnHome()
        var home = frame.navigationStack
        var probe = probeIn(frame.topItem)
        probe.forceActiveFocus()
        tryCompare(testWindow, "activeFocusItem", probe)
        mouseClick(child(frame, "navigation_movies"))
        settle(frame)
        verify(!within(testWindow.activeFocusItem, home), "the keyboard stayed in the place left")

        var search = child(frame, "glasshouseSearch")
        verify(search.visible)
        var input = find(search, function(it) { return it.cursorPosition !== undefined && it.echoMode !== undefined })
        verify(input !== null)
        input.forceActiveFocus()
        tryCompare(input, "activeFocus", true)
        mouseClick(child(frame, "navigation_home"))
        settle(frame)
        compare(frame.current, "home")
        wait(50)
        verify(input.activeFocus, "the search lost the keyboard")
        verify(!probe.activeFocus)
    }

    // The install sheet holds the keyboard, and the place changes under it: the keyboard stays in
    // the sheet.
    function test_a_road_taken_while_the_install_sheet_holds_the_keyboard_leaves_it_in_the_sheet() {
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        var frame = frameOnHome()
        verify(frame.openInstall(subtitleRequest))
        var sheet = installSheetOf(frame)
        tryCompare(sheet, "opened", true)
        var overlay = host.Overlay.overlay
        tryVerify(function() { return within(testWindow.activeFocusItem, overlay) }, 1000, "the sheet did not take the keyboard")
        var held = testWindow.activeFocusItem

        frame.open("settings")
        compare(frame.current, "settings")
        compare(testWindow.activeFocusItem, held, "the change of place took the keyboard from the sheet")
        wait(50)
        compare(testWindow.activeFocusItem, held, "the sheet lost the keyboard a moment later")

        frame.installs.openAddonAsked("sample.x")
        compare(frame.current, "extensions")
        compare(testWindow.activeFocusItem, held, "the road to an add-on took the keyboard from the sheet")
        wait(50)
        compare(testWindow.activeFocusItem, held, "the sheet lost the keyboard a moment later")
        sheet.close()
        tryCompare(sheet, "visible", false)
    }

    // A Home page that takes the keyboard back at every turn of the event loop, in sight or not,
    // and counts the times it tried, the times it held the keyboard and the keys that reach it.
    Component {
        id: stubbornLibraryPage
        Page {
            id: stubborn
            objectName: "homeView"
            property bool taking: false
            property int grabs: 0
            property int held: 0
            property int keys: 0
            Keys.onPressed: function(event) {
                stubborn.keys += 1
                event.accepted = true
            }
            onActiveFocusChanged: if (activeFocus) held += 1
            Timer {
                interval: 1
                repeat: true
                running: stubborn.taking
                onTriggered: {
                    stubborn.grabs += 1
                    stubborn.forceActiveFocus()
                }
            }
        }
    }
    // A page out of sight that takes the keyboard back at every turn: no key typed reaches it, the
    // window goes on answering, and the trade between the page and the frame does not grow. What
    // happens is counted and said.
    function test_a_stubborn_page_out_of_sight_gets_no_key() {
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        var frame = makeFrame(Object.assign({}, standIns, { library: stubbornLibraryPage }))
        frame.navigationStack.replace(stubbornLibraryPage, { stackView: frame.navigationStack, sectionFilter: "all" }, StackView.Immediate)
        var home = frame.navigationStack
        var page = frame.topItem
        page.forceActiveFocus()
        tryCompare(testWindow, "activeFocusItem", page)
        page.taking = true

        mouseClick(child(frame, "navigation_settings"))
        settle(frame)
        compare(frame.current, "settings")
        var heldBefore = page.held
        for (var i = 0; i < 10; ++i) {
            keyClick(Qt.Key_Space)
            keyClick("a")
            keyClick(Qt.Key_Return)
            wait(10)
            verify(!within(testWindow.activeFocusItem, home), "the page out of sight held the keyboard between turns")
        }
        compare(page.keys, 0, "a key reached the page out of sight")
        verify(page.grabs > 0, "the page did not try to take the keyboard back")

        // The trade, counted over two equal spans.
        var tries = page.grabs
        var held = page.held
        var began = Date.now()
        wait(100)
        var firstTries = page.grabs - tries
        var firstHeld = page.held - held
        var firstTook = Date.now() - began
        tries = page.grabs
        held = page.held
        began = Date.now()
        wait(100)
        var secondTries = page.grabs - tries
        var secondHeld = page.held - held
        var secondTook = Date.now() - began
        console.info("a page out of sight that takes the keyboard back at every turn: " + firstTries + " and "
                     + secondTries + " tries in two spans of 100 ms (which took " + firstTook + " and "
                     + secondTook + " ms); the page saw itself hold the keyboard " + firstHeld + " and "
                     + secondHeld + " times then, " + (page.held - heldBefore) + " times in all since it was put out of sight")
        verify(firstTook < 1000 && secondTook < 1000, "the window stopped answering")
        verify(secondTries <= firstTries * 2 + 20, "the trade grows")
        verify(!within(testWindow.activeFocusItem, home), "the page out of sight holds the keyboard")
        compare(page.keys, 0, "a key reached the page out of sight")
        page.taking = false
    }

    // ---- the keyboard and a change of place: the harder roads ----

    // The control the keyboard was taken from is gone when its place comes back: nothing is
    // given, nothing is touched, and the keyboard waits on the frame.
    function test_a_control_gone_while_its_place_was_out_of_sight_is_given_nothing() {
        failOnWarning(/./)
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        var frame = frameOnHome()
        var home = frame.navigationStack
        var probe = probeIn(frame.topItem)
        probe.forceActiveFocus()
        tryCompare(testWindow, "activeFocusItem", probe)
        mouseClick(child(frame, "navigation_settings"))
        settle(frame)
        verify(home.keyboardTakenFrom === probe, "the frame did not remember the control")
        probe.destroy()
        wait(0)
        verify(home.keyboardTakenFrom === null, "the frame still holds a control that is gone")
        mouseClick(child(frame, "navigation_home"))
        settle(frame)
        wait(50)
        compare(testWindow.activeFocusItem, frame, "the keyboard did not wait on the frame")
    }

    // A page put over the place while it is out of sight and taken off again before it comes
    // back: the control is on the page on top again, so it gets the keyboard back.
    function test_a_page_pushed_and_popped_out_of_sight_leaves_the_control_its_keyboard() {
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        var frame = frameOnHome()
        var home = frame.navigationStack
        var page = frame.topItem
        var probe = probeIn(page)
        probe.forceActiveFocus()
        tryCompare(testWindow, "activeFocusItem", probe)
        mouseClick(child(frame, "navigation_settings"))
        settle(frame)
        home.push(detailsPage, { stackView: home }, StackView.Immediate)
        verify(keyboardOnlyInSight(frame), "the page pushed out of sight took the keyboard")
        home.pop(StackView.Immediate)
        compare(home.currentItem, page)
        verify(keyboardOnlyInSight(frame), "the page popped out of sight took the keyboard")
        mouseClick(child(frame, "navigation_home"))
        settle(frame)
        tryCompare(testWindow, "activeFocusItem", probe)
    }

    // Two places left one after the other, and come back to in the other order: each gets its own
    // control back.
    function test_two_places_left_in_a_row_each_get_their_own_control_back() {
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        var frame = frameOnHome()
        var homeProbe = probeIn(frame.topItem)
        homeProbe.forceActiveFocus()
        tryCompare(testWindow, "activeFocusItem", homeProbe)
        mouseClick(child(frame, "navigation_movies"))
        settle(frame)
        var filmsProbe = probeIn(frame.topItem)
        filmsProbe.forceActiveFocus()
        tryCompare(testWindow, "activeFocusItem", filmsProbe)
        mouseClick(child(frame, "navigation_settings"))
        settle(frame)
        compare(testWindow.activeFocusItem, frame)
        mouseClick(child(frame, "navigation_movies"))
        settle(frame)
        tryCompare(testWindow, "activeFocusItem", filmsProbe)
        mouseClick(child(frame, "navigation_home"))
        settle(frame)
        tryCompare(testWindow, "activeFocusItem", homeProbe)
        mouseClick(child(frame, "navigation_movies"))
        settle(frame)
        tryCompare(testWindow, "activeFocusItem", filmsProbe)
    }

    // Away and back within one turn: the control gets its keyboard back.
    function test_away_and_back_at_once_gives_the_control_its_keyboard_again() {
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        var frame = frameOnHome()
        var probe = probeIn(frame.topItem)
        probe.forceActiveFocus()
        tryCompare(testWindow, "activeFocusItem", probe)
        frame.open("settings")
        frame.open("home")
        compare(frame.current, "home")
        tryCompare(testWindow, "activeFocusItem", probe)
        wait(50)
        compare(testWindow.activeFocusItem, probe)
    }

    // A place thrown away while it holds what the frame remembers (its stack popped to the
    // base while out of sight): nothing of it holds the keyboard, and nothing goes wrong.
    function test_a_place_thrown_away_while_it_holds_the_frames_memory() {
        failOnWarning(/./)
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        var frame = frameOnHome()
        frame.open("settings")
        settle(frame)
        var closed = frame.navigationStack
        var probe = probeIn(frame.topItem)
        probe.forceActiveFocus()
        tryCompare(testWindow, "activeFocusItem", probe)
        mouseClick(child(frame, "navigation_movies"))
        settle(frame)
        verify(closed.keyboardTakenFrom === probe)
        closed.pop(StackView.Immediate)
        tryVerify(function() { return frame.stacks["settings"] === undefined }, 1000, "the place was not thrown away")
        settle(frame)
        wait(50)
        verify(!within(testWindow.activeFocusItem, closed), "the place thrown away holds the keyboard")
        verify(keyboardOnlyInSight(frame), "a place out of sight holds the keyboard")
    }

    // A sign-out with the keyboard deep in a place: the sign-in page's field gets it, and keeps it.
    function test_a_sign_out_with_the_keyboard_deep_in_a_place_leaves_the_sign_in_field_it() {
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        var frame = makeFrame(Object.assign({}, standIns, { connect: focusedConnectPage }))
        frame.navigationStack.replace(libraryPage, { stackView: frame.navigationStack, sectionFilter: "all" }, StackView.Immediate)
        frame.navigationStack.push(detailsPage, { stackView: frame.navigationStack }, StackView.Immediate)
        var deepHome = probeIn(frame.topItem)
        deepHome.forceActiveFocus()
        tryCompare(testWindow, "activeFocusItem", deepHome)
        frame.open("acquisition")
        settle(frame)
        frame.navigationStack.push(reviewPage, { stackView: frame.navigationStack }, StackView.Immediate)
        var deep = probeIn(frame.topItem)
        deep.forceActiveFocus()
        tryCompare(testWindow, "activeFocusItem", deep)

        apiClient.authToken = ""
        tryCompare(frame, "topName", "connectView")
        var field = frame.topItem.field
        tryCompare(testWindow, "activeFocusItem", field)
        wait(50)
        compare(testWindow.activeFocusItem, field, "the field lost the keyboard")
    }

    // The install sheet open across a change of place, then closed: the keyboard is never left in
    // the place left at the end of a turn, and it ends in the place in sight or on the frame.
    function test_the_install_sheet_closed_after_a_change_of_place_gives_the_place_left_nothing() {
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        var frame = frameOnHome()
        var home = frame.navigationStack
        var probe = probeIn(frame.topItem)
        probe.forceActiveFocus()
        tryCompare(testWindow, "activeFocusItem", probe)
        verify(frame.openInstall(subtitleRequest))
        var sheet = installSheetOf(frame)
        tryCompare(sheet, "opened", true)
        var overlay = host.Overlay.overlay
        tryVerify(function() { return within(testWindow.activeFocusItem, overlay) }, 1000, "the sheet did not take the keyboard")

        var probeHeld = 0
        probe.activeFocusChanged.connect(function() { if (probe.activeFocus) probeHeld += 1 })
        frame.open("settings")
        compare(frame.current, "settings")
        sheet.close()
        var turns = 0
        var seenInHome = 0
        while (sheet.visible && turns < 200) {
            if (within(testWindow.activeFocusItem, home)) {
                seenInHome += 1
            }
            wait(1)
            turns += 1
        }
        verify(!sheet.visible)
        for (var i = 0; i < 20; ++i) {
            if (within(testWindow.activeFocusItem, home)) {
                seenInHome += 1
            }
            wait(5)
        }
        console.info("the install sheet closed after a change of place: the keyboard ends on "
                     + String(testWindow.activeFocusItem) + ", seen in the place left " + seenInHome
                     + " times, the control there told it held the keyboard " + probeHeld + " times")
        compare(seenInHome, 0, "the keyboard was in the place left at the end of a turn")
        verify(!within(testWindow.activeFocusItem, home), "the keyboard ended in the place left")
        verify(testWindow.activeFocusItem === frame || within(testWindow.activeFocusItem, frame.navigationStack)
               || testWindow.activeFocusItem === null || testWindow.activeFocusItem === testWindow.contentItem,
               "the keyboard ended somewhere else: " + String(testWindow.activeFocusItem))
    }

    // A Home page with the kit's pop-up button, whose menu puts the keyboard back on the button
    // when it closes.
    Component {
        id: selectLibraryPage
        Page {
            objectName: "homeView"
            property alias select: pageSelect
            Glasshouse.Select { id: pageSelect; options: ["One", "Two"]; value: "One" }
        }
    }
    // The pop-up button's menu closing after its place was left: the button does not keep the
    // keyboard out of sight.
    function test_a_select_menu_closing_in_a_place_left_puts_no_keyboard_there() {
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        var frame = makeFrame(Object.assign({}, standIns, { library: selectLibraryPage }))
        frame.navigationStack.replace(selectLibraryPage, { stackView: frame.navigationStack, sectionFilter: "all" }, StackView.Immediate)
        var home = frame.navigationStack
        var select = frame.topItem.select
        select.forceActiveFocus(Qt.TabFocusReason)
        tryCompare(testWindow, "activeFocusItem", select)
        select.openMenu()
        tryCompare(select, "open", true)
        verify(!within(testWindow.activeFocusItem, home), "the menu did not take the keyboard")

        frame.open("settings")
        select.closeMenu()
        tryCompare(select, "menuShowing", false)
        verify(!select.activeFocus, "the button holds the keyboard out of sight")
        verify(!within(testWindow.activeFocusItem, home), "the closing menu put the keyboard into the place left")
        wait(50)
        verify(!within(testWindow.activeFocusItem, home), "the keyboard is in the place left a moment later")
    }

    // The place changed while the window is behind another, and the place come back to the same
    // way: its control holds the keyboard once the window is in front again.
    function test_a_place_come_back_to_while_the_window_is_behind_gets_its_control_back() {
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        var frame = frameOnHome()
        var probe = probeIn(frame.topItem)
        probe.forceActiveFocus()
        tryCompare(testWindow, "activeFocusItem", probe)
        mouseClick(child(frame, "navigation_settings"))
        settle(frame)
        var other = createTemporaryObject(otherWindow, null)
        other.requestActivate()
        tryCompare(testWindow, "active", false)
        frame.open("home")
        settle(frame)
        wait(50)
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        tryCompare(testWindow, "activeFocusItem", probe)
    }

    // Live TV with an add-on's page on top: Live's road forces only its own pages, so the control
    // on the add-on's page gets its keyboard back from the frame.
    function test_live_tv_with_an_add_on_page_on_top_gives_its_control_back() {
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        var frame = frameOnHome()
        frame.openLive()
        settle(frame)
        frame.navigationStack.push(controlPage, { stackView: frame.navigationStack, extensionId: "sample.live" }, StackView.Immediate)
        var live = frame.navigationStack
        var probe = probeIn(frame.topItem)
        probe.forceActiveFocus()
        tryCompare(testWindow, "activeFocusItem", probe)
        mouseClick(child(frame, "navigation_home"))
        settle(frame)
        verify(!within(testWindow.activeFocusItem, live))
        mouseClick(child(frame, "navigation_live"))
        settle(frame)
        compare(frame.topName, "extensionControlView")
        tryCompare(testWindow, "activeFocusItem", probe)
    }

    // Settings opened at a row from a page: the Settings page holds the keyboard; back on the page
    // left, its control has it again; and Settings, come to again, its page.
    function test_settings_at_a_row_and_back_gives_each_place_its_own() {
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        var frame = withRebuiltSettings()
        var probe = probeIn(frame.topItem)
        probe.forceActiveFocus()
        tryCompare(testWindow, "activeFocusItem", probe)
        verify(frame.openSettingsAt("sources.store"))
        settle(frame)
        var page = frame.topItem
        tryCompare(testWindow, "activeFocusItem", page)
        wait(50)
        compare(testWindow.activeFocusItem, page, "the frame moved the keyboard off the Settings page")
        mouseClick(child(frame, "navigation_home"))
        settle(frame)
        tryCompare(testWindow, "activeFocusItem", probe)
        mouseClick(child(frame, "navigation_settings"))
        settle(frame)
        tryCompare(testWindow, "activeFocusItem", page)
    }

    // A second press on the entry of the place in sight takes nothing from it, and remembers
    // nothing.
    function test_a_second_press_on_the_place_in_sight_takes_nothing() {
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        var frame = frameOnHome()
        frame.open("settings")
        settle(frame)
        var stack = frame.navigationStack
        var probe = probeIn(frame.topItem)
        probe.forceActiveFocus()
        tryCompare(testWindow, "activeFocusItem", probe)
        mouseClick(child(frame, "navigation_settings"))
        compare(testWindow.activeFocusItem, probe, "the press took the keyboard from the place in sight")
        settle(frame)
        wait(50)
        compare(testWindow.activeFocusItem, probe, "the keyboard left the place in sight")
        verify(stack.keyboardTakenFrom === null, "the frame remembered a control of the place in sight")

        // Over the Add-ons list: the press brings the list back, and the frame takes nothing.
        frame.open("extensions")
        settle(frame)
        frame.navigationStack.push(controlPage, { stackView: frame.navigationStack, extensionId: "sample.x" }, StackView.Immediate)
        var over = probeIn(frame.topItem)
        over.forceActiveFocus()
        tryCompare(testWindow, "activeFocusItem", over)
        mouseClick(child(frame, "navigation_extensions"))
        settle(frame)
        wait(50)
        compare(frame.topName, "extensionsView")
        verify(testWindow.activeFocusItem !== frame, "the frame took the keyboard from the place in sight")
        verify(frame.navigationStack.keyboardTakenFrom === null, "the frame remembered a control of the place in sight")
    }

    // A player over the page: the page under it is in the place in sight, and the frame leaves
    // it alone.
    function test_a_page_under_a_player_is_left_alone() {
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        var frame = frameOnHome()
        var home = frame.navigationStack
        var probe = probeIn(frame.topItem)
        probe.forceActiveFocus()
        tryCompare(testWindow, "activeFocusItem", probe)
        home.push(playerPage, { stackView: home }, StackView.Immediate)
        verify(frame.covered)
        // The stack hands the player the keyboard; the frame takes nothing from the place.
        verify(within(testWindow.activeFocusItem, home), "the frame took the keyboard from the place under the player")
        wait(50)
        verify(within(testWindow.activeFocusItem, home), "the frame took the keyboard from the place under the player")
        frame.topItem.forceActiveFocus()
        tryCompare(testWindow, "activeFocusItem", frame.topItem)
        verify(home.keyboardTakenFrom === null)
        home.pop(StackView.Immediate)
        wait(50)
        verify(testWindow.activeFocusItem !== frame, "the frame took the keyboard in the place in sight")
    }

    // Live TV as the rebuilt page guards itself out of sight: hidden with the keyboard on one of
    // its controls, it holds the keyboard on itself and remembers that control and how it came
    // there; back in sight still holding it, it gives that control the keyboard again. Otherwise
    // its rule puts the keyboard on its card.
    Component {
        id: parkingLivePage
        Page {
            id: parking
            objectName: "liveView"
            property alias filterButton: parkingFilter
            property alias card: parkingCard
            Item { id: parkingFilter; width: 10; height: 10; activeFocusOnTab: true }
            Item { id: parkingCard; y: 20; width: 10; height: 10; activeFocusOnTab: true }
            function keyboardIn(item) {
                var window = parking.Window.window
                for (var at = window ? window.activeFocusItem : null; at !== null && at !== undefined; at = at.parent) {
                    if (at === item) {
                        return true
                    }
                }
                return false
            }
            function inSight() {
                for (var at = parking; at !== null; at = at.parent) {
                    if (!at.visible) {
                        return false
                    }
                }
                return parking.Window.window !== null
            }
            function keepKeyboard() {
                if (inSight() && parking.Window.window.activeFocusItem === parking) {
                    parkingCard.forceActiveFocus()
                }
            }
            onActiveFocusChanged: {
                if (activeFocus) {
                    Qt.callLater(parking.keepKeyboard)
                } else {
                    away = null
                }
            }
            property Item away: null
            property int awayReason: Qt.OtherFocusReason
            onVisibleChanged: {
                if (!visible) {
                    parkKeyboard()
                } else if (away !== null) {
                    Qt.callLater(parking.comeBack)
                }
            }
            function parkKeyboard() {
                var window = parking.Window.window
                if (!window || !keyboardIn(parking) || window.activeFocusItem === parking) {
                    return
                }
                away = window.activeFocusItem
                awayReason = Qt.OtherFocusReason
                for (var step = 0; step < 32 && window.activeFocusItem !== parking && keyboardIn(parking); ++step) {
                    window.activeFocusItem.focus = false
                }
            }
            function comeBack() {
                var item = away
                away = null
                var window = parking.Window.window
                if (!inSight() || !window || window.activeFocusItem !== parking) {
                    return
                }
                if (item !== null) {
                    item.forceActiveFocus(awayReason)
                } else {
                    keepKeyboard()
                }
            }
        }
    }
    // Live TV left from the sidebar with the keyboard on its Filter button, and opened again from
    // the sidebar: the Filter button has the keyboard again, as Live TV's own guard gives it.
    function test_live_tv_left_and_opened_again_gives_its_control_back() {
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        var frame = makeFrame(Object.assign({}, standIns, { live: parkingLivePage }))
        frame.navigationStack.replace(libraryPage, { stackView: frame.navigationStack, sectionFilter: "all" }, StackView.Immediate)
        frame.openLive()
        settle(frame)
        var page = frame.topItem
        compare(page.objectName, "liveView")
        tryCompare(testWindow, "activeFocusItem", page.card)
        page.filterButton.forceActiveFocus(Qt.TabFocusReason)
        tryCompare(testWindow, "activeFocusItem", page.filterButton)
        mouseClick(child(frame, "navigation_home"))
        settle(frame)
        wait(20)
        verify(!page.filterButton.activeFocus, "the Filter button holds the keyboard out of sight")
        mouseClick(child(frame, "navigation_live"))
        settle(frame)
        wait(50)
        compare(testWindow.activeFocusItem, page.filterButton, "the Filter button did not get the keyboard back")
    }

    // The same with one programme's page on top: the control on it has the keyboard again.
    function test_live_tv_left_from_a_programme_gives_its_control_back() {
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        var frame = frameOnHome()
        frame.openLive()
        settle(frame)
        frame.navigationStack.push(programmePage, { stackView: frame.navigationStack }, StackView.Immediate)
        var programme = frame.topItem
        var probe = probeIn(programme)
        probe.forceActiveFocus(Qt.TabFocusReason)
        tryCompare(testWindow, "activeFocusItem", probe)
        mouseClick(child(frame, "navigation_find_media"))
        settle(frame)
        verify(!probe.activeFocus)
        mouseClick(child(frame, "navigation_live"))
        settle(frame)
        compare(frame.topItem, programme)
        tryCompare(testWindow, "activeFocusItem", probe)
        wait(50)
        compare(testWindow.activeFocusItem, probe, "the programme's control lost the keyboard again")
    }

    // The frame thrown away (a change of look) while it holds the keyboard itself and remembers a
    // control of a place out of sight: nothing goes wrong, and a new frame works as before.
    function test_a_frame_thrown_away_while_it_holds_the_keyboard() {
        failOnWarning(/./)
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        var frame = frameOnHome()
        var probe = probeIn(frame.topItem)
        probe.forceActiveFocus()
        tryCompare(testWindow, "activeFocusItem", probe)
        mouseClick(child(frame, "navigation_settings"))
        settle(frame)
        compare(testWindow.activeFocusItem, frame)
        frame.destroy()
        wait(0)
        wait(20)
        var next = frameOnHome()
        var again = probeIn(next.topItem)
        again.forceActiveFocus()
        tryCompare(testWindow, "activeFocusItem", again)
        mouseClick(child(next, "navigation_settings"))
        settle(next)
        compare(testWindow.activeFocusItem, next)
        mouseClick(child(next, "navigation_home"))
        settle(next)
        tryCompare(testWindow, "activeFocusItem", again)
    }

    // A Home page that takes the keyboard back at once, inside the very change that took it away,
    // whenever it loses it. No page does this; what happens is said.
    Component {
        id: graspingLibraryPage
        Page {
            id: grasping
            objectName: "homeView"
            property bool grasp: false
            property int grabs: 0
            property int keys: 0
            Keys.onPressed: function(event) {
                grasping.keys += 1
                event.accepted = true
            }
            onActiveFocusChanged: {
                if (!activeFocus && grasp && grabs < 50) {
                    grabs += 1
                    grasping.forceActiveFocus()
                }
            }
        }
    }
    function test_a_page_that_grasps_the_keyboard_back_at_once() {
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        var frame = makeFrame(Object.assign({}, standIns, { library: graspingLibraryPage }))
        frame.navigationStack.replace(graspingLibraryPage, { stackView: frame.navigationStack, sectionFilter: "all" }, StackView.Immediate)
        var home = frame.navigationStack
        var page = frame.topItem
        page.forceActiveFocus()
        tryCompare(testWindow, "activeFocusItem", page)
        page.grasp = true
        mouseClick(child(frame, "navigation_settings"))
        settle(frame)
        wait(50)
        keyClick("a")
        console.info("a page that grasps the keyboard back at once: " + page.grabs + " grabs; the keyboard ends on "
                     + String(testWindow.activeFocusItem) + "; keys that reached it: " + page.keys)
        page.grasp = false
        // No loop: the frame does nothing while it is taking the keyboard, so the page wins once
        // at each try and the tries end.
        verify(page.grabs < 10, "the frame and the page traded the keyboard without end")
        // The page wins: the frame does not take the keyboard again while it is taking it.
        expectFailContinue("", "a page that takes the keyboard back inside the change keeps it")
        verify(!within(testWindow.activeFocusItem, home), "the page out of sight kept the keyboard")
        expectFailContinue("", "a page that takes the keyboard back inside the change keeps it")
        compare(page.keys, 0, "a key reached the page out of sight")
    }

    // ---- the keyboard and a change of place: each part of the frame's rule ----

    // A Home page whose field, when it loses the keyboard, hands it on to its row, as an editor
    // that closes when the keyboard leaves it does.
    Component {
        id: handingLibraryPage
        Page {
            id: handing
            objectName: "homeView"
            property alias field: handingField
            property alias row: handingRow
            property int handed: 0
            Item { id: handingRow; width: 20; height: 20 }
            Item {
                id: handingField
                y: 30; width: 20; height: 20
                onActiveFocusChanged: {
                    if (!activeFocus) {
                        handing.handed += 1
                        handingRow.forceActiveFocus()
                    }
                }
            }
        }
    }
    // The field hands the keyboard on inside the very take of the change of place, while the frame
    // is taking it and hears nothing: the frame's second look a moment later takes it from the row.
    // Coming back, the field the keyboard was taken from has it again.
    function test_a_control_that_hands_the_keyboard_on_as_it_loses_it_keeps_nothing_in_a_place_left() {
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        var frame = makeFrame(Object.assign({}, standIns, { library: handingLibraryPage }))
        frame.navigationStack.replace(handingLibraryPage, { stackView: frame.navigationStack, sectionFilter: "all" }, StackView.Immediate)
        var home = frame.navigationStack
        var page = frame.topItem
        page.field.forceActiveFocus()
        tryCompare(testWindow, "activeFocusItem", page.field)

        mouseClick(child(frame, "navigation_settings"))
        compare(frame.current, "settings")
        compare(page.handed, 1, "the field did not hand the keyboard on")
        settle(frame)
        wait(50)
        verify(!within(testWindow.activeFocusItem, home), "the row the keyboard was handed to holds it out of sight a moment later")
        compare(testWindow.activeFocusItem, frame, "the keyboard did not wait on the frame")

        mouseClick(child(frame, "navigation_home"))
        settle(frame)
        tryCompare(testWindow, "activeFocusItem", page.field)
    }

    // Signed in again as the person who runs the server: everything is thrown away, Home stays the
    // place, and the new first page (the first start) takes no keyboard. Right after the reset the
    // keyboard is in no stack thrown away.
    function test_a_reset_that_keeps_home_leaves_no_keyboard_in_the_old_places() {
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        var frame = frameOnHome()
        var old = frame.navigationStack
        var probe = probeIn(frame.topItem)
        probe.forceActiveFocus()
        tryCompare(testWindow, "activeFocusItem", probe)
        compare(frame.current, "home")

        frame.resetAll(true)
        compare(frame.current, "home")
        compare(frame.topName, "marketplaceSetupView")
        verify(!within(testWindow.activeFocusItem, old), "the old Home holds the keyboard right after the reset")
        verify(keyboardOnlyInSight(frame), "a place thrown away holds the keyboard")
        compare(testWindow.activeFocusItem, frame, "the keyboard did not wait on the frame")
    }

    // A Home page with two controls, the second of which takes the keyboard itself a moment after
    // the page is put out of sight.
    Component {
        id: twoControlLibraryPage
        Page {
            id: twoControls
            objectName: "homeView"
            property alias first: firstControl
            property alias late: lateControl
            property int takes: 0
            Item { id: firstControl; width: 20; height: 20 }
            Item { id: lateControl; y: 30; width: 20; height: 20 }
            Timer {
                id: lateControlTake
                interval: 100
                onTriggered: {
                    twoControls.takes += 1
                    lateControl.forceActiveFocus()
                }
            }
            onVisibleChanged: if (!visible) lateControlTake.restart()
        }
    }
    // A control holds the keyboard when its place is left, and another control of the page takes
    // it late while the place is out of sight: coming back, the control that held it at the change
    // gets it, not the late one.
    function test_coming_back_gives_the_control_held_at_the_change_not_a_late_taker() {
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        var frame = makeFrame(Object.assign({}, standIns, { library: twoControlLibraryPage }))
        frame.navigationStack.replace(twoControlLibraryPage, { stackView: frame.navigationStack, sectionFilter: "all" }, StackView.Immediate)
        var home = frame.navigationStack
        var page = frame.topItem
        page.first.forceActiveFocus()
        tryCompare(testWindow, "activeFocusItem", page.first)

        mouseClick(child(frame, "navigation_settings"))
        settle(frame)
        tryCompare(page, "takes", 1)
        verify(!within(testWindow.activeFocusItem, home), "the late control kept the keyboard out of sight")

        mouseClick(child(frame, "navigation_home"))
        settle(frame)
        tryCompare(testWindow, "activeFocusItem", page.first)
        wait(50)
        compare(testWindow.activeFocusItem, page.first, "the keyboard moved off the control held at the change")
        verify(!page.late.activeFocus, "the late control got the keyboard")
    }

    // The control the keyboard was taken from is hidden while its place is out of sight: coming
    // back, it is given nothing, and the keyboard waits on the frame.
    function test_a_control_hidden_while_its_place_was_out_of_sight_is_given_nothing() {
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        var frame = frameOnHome()
        var probe = probeIn(frame.topItem)
        probe.forceActiveFocus()
        tryCompare(testWindow, "activeFocusItem", probe)
        mouseClick(child(frame, "navigation_settings"))
        settle(frame)
        compare(testWindow.activeFocusItem, frame)

        probe.visible = false
        mouseClick(child(frame, "navigation_home"))
        settle(frame)
        wait(50)
        verify(!probe.activeFocus, "a hidden control was given the keyboard")
        compare(testWindow.activeFocusItem, frame, "the keyboard did not wait on the frame")
    }

    // The same with the control switched off meanwhile.
    function test_a_control_switched_off_while_its_place_was_out_of_sight_is_given_nothing() {
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        var frame = frameOnHome()
        var probe = probeIn(frame.topItem)
        probe.forceActiveFocus()
        tryCompare(testWindow, "activeFocusItem", probe)
        mouseClick(child(frame, "navigation_settings"))
        settle(frame)
        compare(testWindow.activeFocusItem, frame)

        probe.enabled = false
        mouseClick(child(frame, "navigation_home"))
        settle(frame)
        wait(50)
        verify(!probe.activeFocus, "a control switched off was given the keyboard")
        compare(testWindow.activeFocusItem, frame, "the keyboard did not wait on the frame")
    }

    // A page put over the control with the stack's own slide while the place is out of sight, and
    // the place come back to before the slide is over: the page under it is still shown, but it is
    // not the page on top, so its control is given nothing.
    function test_coming_back_while_a_page_still_slides_over_the_control_gives_it_nothing() {
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        var frame = frameOnHome()
        var home = frame.navigationStack
        var page = frame.topItem
        var probe = probeIn(page)
        probe.forceActiveFocus()
        tryCompare(testWindow, "activeFocusItem", probe)
        mouseClick(child(frame, "navigation_settings"))
        settle(frame)
        compare(testWindow.activeFocusItem, frame)

        home.push(detailsPage, { stackView: home })
        verify(home.busy, "the page was put on without its slide")
        frame.open("home")
        compare(frame.current, "home")
        wait(0)
        verify(home.busy && page.visible, "the slide was over before the frame gave the keyboard back")
        verify(!probe.activeFocus, "the control under the page on top was given the keyboard")
        settle(frame)
        wait(50)
        verify(!probe.activeFocus, "the control under the page on top holds the keyboard")
        compare(testWindow.activeFocusItem, frame, "the keyboard did not wait on the frame")
    }

    // Meanwhile the keyboard fell to the window's own content item, which is nobody's: coming
    // back, the control gets it again.
    function test_coming_back_with_the_keyboard_on_the_window_itself_gives_the_control_its_keyboard() {
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        var frame = frameOnHome()
        var probe = probeIn(frame.topItem)
        probe.forceActiveFocus()
        tryCompare(testWindow, "activeFocusItem", probe)
        mouseClick(child(frame, "navigation_settings"))
        settle(frame)
        compare(testWindow.activeFocusItem, frame)

        for (var i = 0; i < 16 && testWindow.activeFocusItem !== null && testWindow.activeFocusItem !== testWindow.contentItem; ++i) {
            testWindow.activeFocusItem.focus = false
        }
        compare(testWindow.activeFocusItem, testWindow.contentItem, "the keyboard is not on the window's own content item")
        frame.open("home")
        compare(frame.current, "home")
        tryCompare(testWindow, "activeFocusItem", probe)
    }

    // ---- Live TV set-up, over Settings ----

    // A place's stack seen from outside: the object names of its pages, bottom to top.
    function placePages(frame, id) {
        var stack = frame.stacks[id]
        var names = []
        for (var i = 0; stack && i < stack.depth; ++i) {
            var page = stack.get(i, StackView.DontLoad)
            names.push(page ? String(page.objectName) : "")
        }
        return names.join(",")
    }

    // Asked for from another place: the Settings place opens with its first page and set-up over
    // it, in one step, the Settings page never in sight on the way (it reads when it comes into
    // sight); set-up is shown at the group asked, in sight. Back leads to Settings, then to where
    // the person was. Then the same with Settings already made and a page left over it.
    function test_live_setup_opens_over_settings_from_elsewhere_and_never_shows_the_settings_page_read() {
        var frame = withRebuiltSettings()
        var home = frame.topItem
        verify(frame.openLiveSetup("who"))
        compare(frame.current, "settings")
        compare(placePages(frame, "settings"), "destinationBase,settingsPage,liveSetupPage")
        var stack = frame.navigationStack
        var settings = stack.get(1, StackView.DontLoad)
        var page = frame.topItem
        compare(page.objectName, "liveSetupPage")
        verify(page.stackView === stack, "set-up was not handed its own stack")
        compare(page.group, "who")
        compare(JSON.stringify(page.shown), JSON.stringify(["who"]))
        compare(JSON.stringify(page.inSightAtShow), JSON.stringify([true]))
        compare(settings.shownTimes, 0, "the Settings page came into sight on the way")
        settle(frame)
        compare(settings.shownTimes, 0, "the Settings page came into sight")
        verify(!settings.visible)
        compare(frame.lit, "settings")

        var back = child(frame, "glasshouseBack")
        mouseClick(back)
        settle(frame)
        compare(frame.topName, "settingsPage")
        verify(frame.topItem === settings, "the Settings page was built again")
        mouseClick(back)
        tryCompare(frame, "current", "home")
        settle(frame)
        verify(frame.topItem === home)

        // Settings made, a page left over it, the person elsewhere.
        frame.open("settings")
        settle(frame)
        stack = frame.navigationStack
        settings = frame.topItem
        stack.push(countedDeepPage, { stackView: stack })
        settle(frame)
        var deep = frame.topItem
        frame.open("home")
        settle(frame)
        deep.shownTimes = 0
        var before = settings.shownTimes
        verify(frame.openLiveSetup("keys"))
        compare(frame.current, "settings")
        compare(placePages(frame, "settings"), "destinationBase,settingsPage,liveSetupPage")
        verify(stack.get(1, StackView.DontLoad) === settings, "the Settings page was built again")
        compare(JSON.stringify(frame.topItem.shown), JSON.stringify(["keys"]))
        compare(JSON.stringify(frame.topItem.inSightAtShow), JSON.stringify([true]))
        settle(frame)
        compare(deep.shownTimes, 0, "the page over Settings came into sight on the way")
        compare(settings.shownTimes, before, "the Settings page came into sight on the way")
    }

    // Settings in sight at its first page: set-up slides in over it, shown at its group at once,
    // and takes the keyboard at once, so no key reaches the Settings page under it while it slides.
    function test_live_setup_in_settings_slides_over_its_first_page() {
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        var frame = withRebuiltSettings()
        frame.open("settings")
        settle(frame)
        var stack = frame.navigationStack
        var settings = frame.topItem
        var probe = probeIn(settings)
        probe.forceActiveFocus()
        tryCompare(testWindow, "activeFocusItem", probe)

        verify(frame.openLiveSetup("protect"))
        verify(stack.busy, "set-up was put on without its slide")
        var page = frame.topItem
        compare(page.objectName, "liveSetupPage")
        compare(JSON.stringify(page.shown), JSON.stringify(["protect"]))
        compare(JSON.stringify(page.inSightAtShow), JSON.stringify([true]))
        compare(testWindow.activeFocusItem, page, "the keyboard stayed under the page sliding in")
        settle(frame)
        compare(stack.depth, 3)
        verify(stack.get(1, StackView.DontLoad) === settings)
        verify(page.stackView === stack)
        wait(50)
        compare(testWindow.activeFocusItem, page)
    }

    // Set-up already over Settings: shown as it was left, at the group asked, from Settings and
    // from elsewhere alike; never built again.
    function test_live_setup_already_open_is_shown_at_the_group_asked() {
        var frame = withRebuiltSettings()
        verify(frame.openLiveSetup("sources"))
        settle(frame)
        var stack = frame.navigationStack
        var page = frame.topItem
        page.note = "scrolled to the third group"

        verify(frame.openLiveSetup("watching"))
        verify(frame.topItem === page, "set-up was built again")
        compare(stack.depth, 3)
        compare(JSON.stringify(page.shown), JSON.stringify(["sources", "watching"]))

        frame.open("home")
        settle(frame)
        verify(frame.openLiveSetup("addresses"))
        compare(frame.current, "settings")
        verify(frame.topItem === page, "set-up was built again")
        compare(page.note, "scrolled to the third group")
        compare(stack.depth, 3)
        compare(JSON.stringify(page.shown), JSON.stringify(["sources", "watching", "addresses"]))
        compare(JSON.stringify(page.inSightAtShow), JSON.stringify([true, true, true]))
        compare(page.group, "sources", "what the page was made with is not changed")
    }

    // Settings in sight with another page over it: that page is swapped for set-up in one step,
    // over the same Settings page; Back leads to that page.
    function test_live_setup_replaces_a_page_over_settings() {
        var frame = withRebuiltSettings()
        frame.open("settings")
        settle(frame)
        var stack = frame.navigationStack
        var settings = frame.topItem
        stack.push(advancedPage, { stackView: stack })
        settle(frame)
        compare(stack.depth, 3)

        verify(frame.openLiveSetup("who"))
        verify(!stack.busy, "the swap was not in one step")
        compare(placePages(frame, "settings"), "destinationBase,settingsPage,liveSetupPage")
        verify(stack.get(1, StackView.DontLoad) === settings, "the Settings page was built again")
        var page = frame.topItem
        verify(page.stackView === stack)
        compare(JSON.stringify(page.shown), JSON.stringify(["who"]))
        mouseClick(child(frame, "glasshouseBack"))
        settle(frame)
        verify(frame.topItem === settings)
    }

    // Signed out, set-up asked for does what the Settings entry does: the sign-in page, and false.
    // Signed out inside Settings with a kept sign-in still asked for, the person stays where they
    // are and nothing is put over Settings.
    function test_live_setup_asked_for_while_signed_out_shows_the_sign_in_page() {
        var frame = frameOnHome()
        frame.open("settings")
        settle(frame)
        var settings = frame.topItem
        apiClient.authToken = ""
        apiClient.hasRefreshToken = true
        verify(!frame.openLiveSetup("protect"))
        wait(50)
        verify(frame.topItem === settings)
        compare(placePages(frame, "settings").indexOf("liveSetupPage"), -1)
        apiClient.authToken = "token-again"
        settle(frame)

        frame.open("home")
        settle(frame)
        apiClient.authToken = ""
        apiClient.hasRefreshToken = false
        verify(!frame.openLiveSetup("protect"))
        tryCompare(frame, "topName", "connectView")
        compare(frame.current, "home")
        compare(Object.keys(frame.stacks).length, 1)
    }

    // After the road the keyboard is on set-up, a moment later as well; Back leads to the
    // Settings page, and a second Back to where the person was.
    function test_live_setup_takes_the_keyboard_and_back_leads_to_settings() {
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        var frame = withRebuiltSettings()
        var home = frame.topItem
        home.forceActiveFocus()
        tryCompare(testWindow, "activeFocusItem", home)
        verify(frame.openLiveSetup("protect"))
        var page = frame.topItem
        compare(testWindow.activeFocusItem, page)
        settle(frame)
        wait(50)
        compare(testWindow.activeFocusItem, page, "the frame moved the keyboard off set-up")

        var back = child(frame, "glasshouseBack")
        mouseClick(back)
        settle(frame)
        compare(frame.topName, "settingsPage")
        compare(frame.navigationStack.depth, 2)
        mouseClick(back)
        tryCompare(frame, "current", "home")
        settle(frame)
        verify(frame.topItem === home)
    }

    // The road changes the place: the keyboard is taken out of the place left at once, and set-up
    // holds it; back in the place left, its control has it again, the way it had it; and in
    // Settings again, set-up has it.
    function test_live_setup_from_another_place_leaves_no_keyboard_there() {
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        var frame = withRebuiltSettings()
        var home = frame.navigationStack
        var probe = probeIn(frame.topItem)
        probe.forceActiveFocus()
        tryCompare(testWindow, "activeFocusItem", probe)

        verify(frame.openLiveSetup("who"))
        var page = frame.topItem
        verify(!within(testWindow.activeFocusItem, home), "the keyboard stayed in the place left")
        verify(keyboardOnlyInSight(frame), "a place out of sight holds the keyboard")
        compare(testWindow.activeFocusItem, page)
        verify(home.keyboardTakenFrom === probe, "the frame did not remember the control it took the keyboard from")
        settle(frame)
        wait(50)
        verify(!within(testWindow.activeFocusItem, home), "the keyboard went back into the place left")
        compare(testWindow.activeFocusItem, page, "the frame's later calls moved the keyboard off set-up")

        mouseClick(child(frame, "navigation_home"))
        settle(frame)
        tryCompare(testWindow, "activeFocusItem", probe)
        mouseClick(child(frame, "navigation_settings"))
        settle(frame)
        compare(frame.topItem, page)
        tryCompare(testWindow, "activeFocusItem", page)
    }

    // Set-up is handed the keeper the Settings page owns, on every road: from elsewhere, over the
    // Settings page in sight, and in place of a page over it. A Settings page with no keeper
    // hands none.
    function test_live_setup_hands_the_page_the_settings_keeper() {
        failOnWarning(/./)
        var frame = withRebuiltSettings()
        verify(frame.openLiveSetup(""))
        settle(frame)
        var stack = frame.navigationStack
        var settings = stack.get(1, StackView.DontLoad)
        var keeper = settings.liveSetupKeeper
        verify(keeper !== null && keeper !== undefined)
        verify(frame.topItem.keeper === keeper, "from elsewhere")
        verify(frame.settingsKeeper(stack) === keeper)

        mouseClick(child(frame, "glasshouseBack"))
        settle(frame)
        verify(frame.openLiveSetup("who"))
        settle(frame)
        verify(frame.topItem.keeper === keeper, "over the Settings page in sight")

        mouseClick(child(frame, "glasshouseBack"))
        settle(frame)
        stack.push(advancedPage, { stackView: stack })
        settle(frame)
        verify(frame.openLiveSetup("who"))
        settle(frame)
        verify(frame.topItem.keeper === keeper, "in place of a page over Settings")

        var plain = frameOnHome()
        verify(plain.openLiveSetup("who"))
        settle(plain)
        compare(plain.topItem.objectName, "liveSetupPage")
        verify(plain.topItem.keeper === null, "a keeper from a Settings page that has none")
    }

    // A group set-up does not have opens it at its top; each of the six is handed as it is.
    function test_an_unknown_group_opens_the_top() {
        var frame = withRebuiltSettings()
        verify(frame.openLiveSetup("nonsense"))
        settle(frame)
        var page = frame.topItem
        compare(page.group, "")
        verify(frame.openLiveSetup())
        verify(frame.openLiveSetup(null))
        verify(frame.openLiveSetup("Protect"))
        verify(frame.openLiveSetup(7))
        var groups = ["sources", "who", "watching", "protect", "addresses", "keys", ""]
        for (var i = 0; i < groups.length; ++i) {
            verify(frame.openLiveSetup(groups[i]))
        }
        verify(frame.topItem === page)
        compare(JSON.stringify(page.shown),
                JSON.stringify(["", "", "", "", ""].concat(groups)))
    }
}
