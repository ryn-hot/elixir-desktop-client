import QtQuick
import QtQuick.Controls
import QtQuick.Window
import QtTest
import Elixir 1.0
import "../../src/qml/glasshouse" as Glasshouse
import "../../src/qml/glasshouse/addons" as Addons
import "support" as Support

// The whole Add-ons page of the Glasshouse look, on its real store, words and parts, and on the
// one stand-in client of the add-on pages, in a StackView as the frame gives it, over a page it
// can go back to. What is held: an answer changes a card's dot, word, sentence and button in
// place and builds no card anew; a press is busy on its own card's button, then done or back,
// with the reason in red on that card alone; the summary's two lines; the banner only while the
// add-on engine is unwell, with its sheet and the question before a reset; the calm panel for a
// person the server refuses and the orange one with "Check again"; what the cards and "Get more
// add-ons" open, on the page's own stack, and that nothing at the page's foot leads elsewhere;
// More's items and the question
// before a removal; two columns at a wide window and one at a narrow one; the keyboard; and the
// store told when the page comes into and goes out of sight. Every clock is triggered by hand.
TestCase {
    id: testCase
    name: "GlasshouseAddons"
    when: windowShown

    // A fresh stand-in for each test; the page and its store find it by this name.
    property var apiClient: null
    property var stack: null
    property var page: null
    property int liveOpened: 0

    Component { id: clientMaker; Support.AddonsClient {} }

    // The page's room at a window of 1440 by 900: right of the sidebar, under the toolbar.
    Window {
        id: testWindow
        width: 1208; height: 848
        visible: true
        color: "black"
        Item { id: host; anchors.fill: parent }
    }
    Component { id: stackComponent; StackView { anchors.fill: parent } }
    Component { id: baseComponent; Item { objectName: "basePage" } }
    Component { id: pageComponent; Addons.AddonsPage {} }
    // Stand-ins for what the page opens.
    Component {
        id: addonStandIn
        Item { objectName: "addonStandIn"; property StackView stackView: null; property string extensionId: "" }
    }
    Component {
        id: moreStandIn
        Item { objectName: "moreStandIn"; property StackView stackView: null; property var openLiveRequested: null; property var filter: null }
    }
    Component { id: overStandIn; Item { objectName: "overStandIn" } }

    // ---- the frame's install, as the Add-ons page sees it ----

    // A stack that carries its frame, as the frame's own stacks do.
    Component { id: framedStackComponent; StackView { anchors.fill: parent; property var frame: null } }
    // The frame's one install, as far as the page reads it: the line's words come from the words
    // file, as the install's store makes them.
    Component {
        id: installsStandIn
        QtObject {
            property QtObject words: Addons.StoreText {}
            property string state: "idle"
            property string name: ""
            property bool unfinished: false
            property bool endUnseen: false
            readonly property bool lineShown: unfinished || endUnseen
            readonly property var line: words.lineOf({ unfinished: unfinished, endUnseen: endUnseen, state: state, name: name })
            readonly property string lineWords: line.text
            readonly property string lineTone: line.tone
        }
    }
    // The frame: its install, and the one road back into the install sheet.
    Component {
        id: frameStandIn
        QtObject {
            property var installs: null
            property int seeCalls: 0
            function seeInstall() { seeCalls += 1; return true }
        }
    }

    // ---- for the one test that puts the real pages in the real frame ----

    // What the frame reads besides the client; the add-on pages read none of them.
    QtObject { id: libraryModel; property string searchQuery: "" }
    QtObject { id: sessionManager; function clearAuth() { testCase.apiClient.authToken = "" } function clearControlPlaneAuth() {} }
    QtObject { id: controlPlaneClient; signal authExpired(string message) }
    QtObject { id: playerController; function beginPlayback(info) {} function endSession() {} }
    QtObject { id: liveCatalogModel }
    QtObject { id: livePlayerController }
    // The one stand-in client, with the few things the frame itself listens to and calls.
    Component {
        id: frameClientMaker
        Support.AddonsClient {
            property bool signInKeptUnanswered: false
            signal playbackStarted(var info)
            signal playbackFailed(var error)
            signal serverToldOfSignOut(bool told, string problem)
            signal sessionRestored()
            signal episodeNamesReceived(string seasonId, var episodes)
            function accessTokenNearExpiry(seconds) { return false }
            function refreshAuth() {}
            function fetchLibrary() {}
            function fetchEpisodeNames(seasonId) {}
        }
    }
    // The frame's other places, as stand-ins that take what the frame hands a page.
    component FramePlace: Item {
        property StackView stackView: null
        property string sectionFilter: "all"
        property string notice: ""
        property string noticeKind: ""
        property var liveModel: null
        property var client: null
        property var playerController: null
        property string serverBaseUrl: ""
        property var openLiveRequested: null
    }
    Component { id: framePlaceConnect; FramePlace { objectName: "connectView" } }
    Component { id: framePlaceSetup; FramePlace { objectName: "marketplaceSetupView" } }
    Component { id: framePlaceLibrary; FramePlace { objectName: "homeView" } }
    Component { id: framePlaceOther; FramePlace { objectName: "otherPlaceView" } }
    Component { id: frameMaker; Glasshouse.Frame { anchors.fill: parent } }

    function init() {
        resize(1208, 848)
        apiClient = createTemporaryObject(clientMaker, testCase)
        liveOpened = 0
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        mouseMove(host, 1200, 840)
    }
    function cleanup() {
        if (stack !== null) {
            stack.clear(StackView.Immediate)
        }
        page = null
        stack = null
    }
    function resize(w, h) {
        testWindow.width = w
        testWindow.height = h
        tryCompare(host, "width", w)
        tryCompare(host, "height", h)
    }

    // ---- making the page ----

    function openLive() { testCase.liveOpened += 1 }
    function makePage(properties, frame) {
        stack = frame !== undefined ? createTemporaryObject(framedStackComponent, host, { frame: frame })
                                    : createTemporaryObject(stackComponent, host)
        verify(stack !== null)
        stack.push(baseComponent, {}, StackView.Immediate)
        var given = { stackView: stack, addonPage: addonStandIn, morePage: moreStandIn,
                      openLiveRequested: testCase.openLive }
        for (var key in (properties || ({}))) given[key] = properties[key]
        page = stack.push(pageComponent, given, StackView.Immediate)
        verify(page !== null)
        return page
    }
    function pass() {
        apiClient.turn()
        wait(0)
        apiClient.turn()
        wait(0)
    }
    // The page on the sample server: its status, then its catalogue.
    function shownPage(status, properties, frame) {
        makePage(properties, frame)
        verify(apiClient.statusArrives(status === undefined ? apiClient.sampleStatus() : status) !== 0)
        pass()
        compare(page.store.state, "shown")
        verify(apiClient.catalogArrives(apiClient.sampleCatalog()) !== 0)
        pass()
        waitForRendering(page)
        return page
    }
    function ids() { return apiClient.ids }
    function statusWith(changes) {
        var answer = apiClient.sampleStatus()
        for (var i = 0; i < answer.items.length; ++i) {
            var change = changes[answer.items[i].extensionId]
            if (change !== undefined) {
                for (var key in change) answer.items[i][key] = change[key]
            }
        }
        return answer
    }
    // What the client reads by itself after a press, answered, the status with `status`.
    function answerFollowUps(status) {
        function each(kind, answer) {
            while (apiClient.lastRequest(kind) !== null && apiClient.isOut(apiClient.lastRequest(kind).id)) answer()
        }
        each("instances", function() { apiClient.instancesArrive(apiClient.sampleInstances()) })
        each("catalog", function() { apiClient.catalogArrives(apiClient.sampleCatalog()) })
        each("controlSurface", function() { apiClient.surfaceArrives(apiClient.sampleSurface(apiClient.lastRequest("controlSurface").extensionId)) })
        each("runs", function() { apiClient.runsArrive([]) })
        each("desired", function() { apiClient.desiredArrive([]) })
        each("reconcile", function() { apiClient.reconcileArrives({ run: {} }) })
        each("status", function() { apiClient.statusArrives(status) })
    }
    function count(kind) {
        return apiClient.requests.filter(function(one) { return one.kind === kind }).length
    }
    function part(name, within) {
        var found = findChild(within || page, name)
        verify(found !== null, name)
        return found
    }
    function card(id) { return part("addonCard:" + id) }
    function shown(item, within) {
        if (item === null) return false
        var top = within || page
        for (var up = item; up !== null && up !== top; up = up.parent) {
            if (!up.visible) return false
        }
        return true
    }
    function shownNamed(name) {
        var found = findChild(page, name)
        return found !== null && shown(found)
    }
    // Every word drawn under `item` (texts and row titles and lines), shown or not.
    function wordsUnder(item) {
        var out = []
        function walk(one) {
            if (one === null || one === undefined) return
            for (var key of ["text", "title", "summary"]) {
                if (one[key] !== undefined && one[key] !== null && typeof one[key] === "string" && one[key] !== "") out.push(one[key])
            }
            var kids = one.children || []
            for (var i = 0; i < kids.length; ++i) walk(kids[i])
        }
        walk(item)
        return out
    }
    function at(item) {
        var p = item.mapToItem(null, 0, 0)
        return { x: Math.round(p.x), y: Math.round(p.y), w: Math.round(item.width), h: Math.round(item.height) }
    }
    // The cards as drawn, top to bottom and left to right.
    function cardsShown() {
        var grid = part("addonsGrid")
        var out = []
        for (var i = 0; i < grid.children.length; ++i) {
            var one = grid.children[i]
            if (String(one.objectName).indexOf("addonCard:") === 0 && one.visible) out.push(one)
        }
        out.sort(function(a, b) { return a.y !== b.y ? a.y - b.y : a.x - b.x })
        return out
    }
    function names() { return cardsShown().map(function(one) { return one.name }) }
    function panelOf(more) { return findChild(more.Overlay.overlay, "morePanel") }
    function options(more) {
        var out = []
        var panel = panelOf(more)
        ;(function walk(item) {
            if (item.objectName === "moreOption") out.push(item)
            for (var i = 0; i < item.children.length; ++i) walk(item.children[i])
        })(panel)
        return out
    }
    function openMore(id) {
        var more = part("addonMore:" + id)
        mouseClick(findChild(more, "moreButton"))
        tryVerify(function() { return more.open })
        return more
    }
    function pickInMore(id, words) {
        var more = openMore(id)
        var list = options(more)
        var chosen = list.filter(function(one) { return findChild(one, "moreOptionText").text === words })
        compare(chosen.length, 1, words)
        mouseClick(chosen[0])
        tryVerify(function() { return !more.menuShowing })
    }

    // ---- the cards change in place ----

    function test_a_status_answer_rebuilds_no_card() {
        shownPage()
        var all = [ids().arrStack, ids().debrid, ids().localChannels, ids().qbittorrent, ids().torrentio, ids().nzbget]
        var before = {}
        for (var i = 0; i < all.length; ++i) before[all[i]] = card(all[i])
        compare(cardsShown().length, 6)
        var debrid = before[ids().debrid]
        compare(part("addonStatus:" + ids().debrid).text, "Needs you")
        compare(part("addonAction:" + ids().debrid).text, "Start")
        var grid = part("addonsGrid")
        var children = grid.children.length
        var inserted = 0, removed = 0
        function onInserted() { inserted += 1 }
        function onRemoved() { removed += 1 }
        page.store.cards.rowsInserted.connect(onInserted)
        page.store.cards.rowsRemoved.connect(onRemoved)

        var answer = statusWith({})
        answer.items.forEach(function(item) {
            if (item.extensionId === ids().debrid) {
                item.severity = "progress"; item.statusCode = "provider_not_ready"; item.label = "Starting up"
                item.description = "This extension is still starting."
            }
            if (item.extensionId === ids().qbittorrent) {
                item.severity = "attention"; item.statusCode = "connection_issue"; item.label = "Connection issue"
                item.description = "This extension is not responding normally right now."
                item.primaryAction = "fix"; item.primaryActionLabel = "Fix"
            }
        })
        page.store.read("check")
        verify(apiClient.statusArrives(answer) !== 0)
        pass()
        waitForRendering(page)
        page.store.cards.rowsInserted.disconnect(onInserted)
        page.store.cards.rowsRemoved.disconnect(onRemoved)

        for (var j = 0; j < all.length; ++j) {
            verify(card(all[j]) === before[all[j]], all[j] + " is the same card")
        }
        compare(grid.children.length, children)
        compare(inserted, 0)
        compare(removed, 0)
        compare(part("addonStatus:" + ids().debrid).text, "Starting")
        compare(part("addonStatus:" + ids().debrid).tone, "busy")
        compare(part("addonSentence:" + ids().debrid).text, "It is still starting. This takes a moment.")
        compare(part("addonAction:" + ids().debrid).text, "Start")
        verify(!part("addonAction:" + ids().debrid).enabled)
        compare(part("addonStatus:" + ids().qbittorrent).text, "Not working")
        compare(part("addonSentence:" + ids().qbittorrent).text, "It is not responding normally.")
        compare(part("addonAction:" + ids().qbittorrent).text, "Fix")
        compare(debrid.height, 120)
        compare(part("addonsHeadline").text, "6 add-ons · 1 not working")
        compare(part("addonsDetail").text, "1 starting  ·  3 ready  ·  1 not set up")
    }

    function test_keyboard_stays_on_a_card_across_an_answer() {
        shownPage()
        var debrid = card(ids().debrid)
        debrid.forceActiveFocus()
        verify(debrid.activeFocus)
        var answer = statusWith({})
        answer.items.forEach(function(item) {
            if (item.extensionId === ids().debrid) {
                item.severity = "progress"; item.statusCode = "provider_not_ready"
                item.description = "This extension is still starting."
            }
        })
        page.store.read("check")
        verify(apiClient.statusArrives(answer) !== 0)
        pass()
        verify(card(ids().debrid) === debrid)
        verify(debrid.activeFocus)
        // The card's button had the keyboard and turned disabled: the keyboard goes to its card.
        page.store.read("check")
        verify(apiClient.statusArrives(apiClient.sampleStatus()) !== 0)
        pass()
        var button = part("addonAction:" + ids().debrid)
        verify(button.enabled)
        button.forceActiveFocus()
        page.store.read("check")
        verify(apiClient.statusArrives(answer) !== 0)
        pass()
        verify(!button.enabled)
        tryVerify(function() { return debrid.activeFocus }, 1000, "the keyboard went to the card")
    }

    // ---- the layout ----

    function test_two_columns_at_1440_and_one_at_1000() {
        shownPage()
        var grid = part("addonsGrid")
        compare(grid.columns, 2)
        var cards = cardsShown()
        compare(cards.length, 6)
        compare(names(), ["Arr Stack", "Debrid", "Local Channels", "Torrent downloader", "Torrentio", "Usenet downloader"])
        for (var i = 0; i < cards.length; ++i) {
            compare(cards[i].width, 564)
            compare(cards[i].height, 120)
        }
        compare(at(cards[1]).x - at(cards[0]).x, 564 + 16)
        compare(at(cards[2]).y - at(cards[0]).y, 120 + 16)
        compare(at(cards[0]).x, 32)

        resize(768, 668)
        waitForRendering(page)
        compare(grid.columns, 1)
        cards = cardsShown()
        compare(names(), ["Arr Stack", "Debrid", "Local Channels", "Torrent downloader", "Torrentio", "Usenet downloader"])
        for (var j = 0; j < cards.length; ++j) {
            compare(cards[j].width, 704)
            compare(cards[j].height, 120)
            compare(at(cards[j]).x, 32)
            verify(at(cards[j]).x + cards[j].width <= 768 - 32)
        }
        var scroller = part("addonsScroller")
        compare(scroller.contentWidth, scroller.width)
        // The summary's buttons stay at its right.
        var check = part("addonsCheckAgain")
        compare(at(check).x + check.width, 768 - 32)
        // Every part is reachable by scrolling down.
        verify(scroller.contentHeight > scroller.height)
    }

    // ---- what the page opens ----

    function test_a_card_opens_its_page_and_fix_opens_it_too() {
        shownPage(statusWith({ "elixir.modules.qbittorrent": { severity: "attention", statusCode: "connection_issue",
                                                               description: "This extension is not responding normally right now." } }))
        compare(stack.depth, 2)
        mouseClick(card(ids().torrentio), 120, 30)
        compare(stack.depth, 3)
        compare(stack.currentItem.objectName, "addonStandIn")
        compare(stack.currentItem.extensionId, ids().torrentio)
        verify(stack.currentItem.stackView === stack)
        stack.pop(StackView.Immediate)
        compare(stack.currentItem, page)
        // Enter on a card opens it too.
        card(ids().arrStack).forceActiveFocus()
        keyClick(Qt.Key_Return)
        compare(stack.depth, 3)
        compare(stack.currentItem.extensionId, ids().arrStack)
        stack.pop(StackView.Immediate)
        waitForRendering(page)
        // "Fix" opens the add-on's page and sends nothing.
        var sent = apiClient.requests.length
        mouseClick(part("addonAction:" + ids().qbittorrent))
        compare(stack.depth, 3)
        compare(stack.currentItem.extensionId, ids().qbittorrent)
        compare(apiClient.requests.length, sent)
    }

    function test_open_live_tv_calls_the_frames_function() {
        shownPage()
        var button = part("addonAction:" + ids().localChannels)
        compare(button.text, "Open live TV")
        compare(button.variant, "quiet")
        var sent = apiClient.requests.length
        mouseClick(button)
        compare(liveOpened, 1)
        compare(stack.depth, 2)
        compare(apiClient.requests.length, sent)
    }

    function test_get_more_pushes_the_store_and_nothing_leads_to_a_page_of_tools() {
        shownPage()
        mouseClick(part("addonsGetMore"))
        compare(stack.depth, 3)
        compare(stack.currentItem.objectName, "moreStandIn")
        verify(stack.currentItem.stackView === stack)
        compare(stack.currentItem.filter, { kind: "", capability: "", label: "" })
        verify(stack.currentItem.openLiveRequested === null, "the store takes no road to live TV")
        stack.pop(StackView.Immediate)
        waitForRendering(page)
        // No row at the foot of the page: no "Rarely needed", no "For fixing problems", and no
        // page of tools to open.
        verify(findChild(page, "addonsFixing") === null)
        verify(findChild(page, "addonsRarelyNeeded") === null)
        verify(page.fixingPage === undefined)
        verify(page.openFixing === undefined)
        var seen = wordsUnder(page)
        verify(seen.indexOf("Get more add-ons") >= 0, "the words are read: " + seen.length)
        verify(seen.indexOf("For fixing problems") < 0)
        verify(seen.indexOf("Rarely needed") < 0)
        verify(seen.indexOf("Tools for when an add-on does not work") < 0)
        // The last thing on the page is the grid of cards.
        var grid = part("addonsGrid")
        var scroller = part("addonsScroller")
        compare(scroller.contentHeight, grid.mapToItem(scroller.contentItem, 0, 0).y + grid.height + 48)
        // The real pages by default: the add-on store and the add-on's own page.
        var plain = createTemporaryObject(pageComponent, testCase, { stackView: null })
        verify(String(plain.morePage).indexOf("glasshouse/addons/StorePage.qml") > 0, String(plain.morePage))
        verify(String(plain.addonPage).indexOf("glasshouse/addons/AddonPage.qml") > 0)
        compare(plain.objectName, "extensionsView")
        compare(plain.pageTitle, "Add-ons")
        verify(plain.seeThrough)
    }

    // ---- an install under way ----

    // While the frame's install is unfinished, the summary says "Installing <name>" under the
    // headline with "See steps", which goes to the frame's seeInstall. The page reads nothing for
    // it: no request of the install goes out. Without a frame there is no line.
    function test_installing_line_shows_and_opens_the_sheet() {
        var installs = createTemporaryObject(installsStandIn, testCase)
        var frame = createTemporaryObject(frameStandIn, testCase, { installs: installs })
        shownPage(undefined, undefined, frame)
        verify(page.frame === frame)
        verify(page.installs === installs)
        var line = part("installLine")
        verify(!shown(line), "nothing installing: no line")
        compare(line.height, 0)
        var sent = apiClient.requests.length

        installs.name = "Subtitle Finder"
        installs.state = "working"
        installs.unfinished = true
        waitForRendering(page)
        verify(shown(line))
        compare(part("installLineWords").text, "Installing Subtitle Finder")
        compare(line.Accessible.name, "Installing Subtitle Finder")
        verify(shown(part("installLineSpinner")))
        // Under the headline, in the summary.
        var headline = part("addonsHeadline")
        verify(at(line).y >= at(headline).y + headline.height, "under the headline")
        verify(at(line).x >= at(headline).x)
        var open = part("installLineOpen")
        compare(open.text, "See steps")
        mouseClick(open)
        compare(frame.seeCalls, 1)
        compare(stack.depth, 2, "the page itself opens nothing")

        // A step waits for the person: the same line, its mark orange.
        installs.state = "waiting"
        compare(part("installLineWords").text, "Installing Subtitle Finder")
        compare(line.tone, "needs")
        // Installed while the sheet was closed: said once, then gone when seen.
        installs.unfinished = false
        installs.state = "installed"
        installs.endUnseen = true
        compare(part("installLineWords").text, "Subtitle Finder is installed")
        installs.endUnseen = false
        verify(!shown(line))

        compare(apiClient.requests.length, sent, "the page sends nothing for the line")
        var installKinds = apiClient.requests.filter(function(one) {
            return String(one.kind).indexOf("store") === 0 || String(one.kind).indexOf("plan") === 0 || one.kind === "install"
        })
        compare(installKinds.length, 0)
    }

    function test_without_a_frame_there_is_no_install_line() {
        shownPage()
        verify(page.frame === null)
        verify(page.installs === null)
        var line = findChild(page, "installLine")
        verify(line === null || !shown(line))
    }

    // ---- More and its questions ----

    function test_more_menu_items_per_card() {
        shownPage()
        function texts(id) { return part("addonMore:" + id).items.map(function(one) { return one.text }) }
        compare(texts(ids().qbittorrent), ["Turn off"])
        compare(texts(ids().debrid), ["Turn off"])
        compare(texts(ids().arrStack), ["Remove…"])
        compare(texts(ids().torrentio), ["Remove…"])
        compare(texts(ids().localChannels), ["Remove…"])
        compare(part("addonMore:" + ids().qbittorrent).label, "More for Torrent downloader")
        // "Turn off" sends at once, with no question.
        pickInMore(ids().qbittorrent, "Turn off")
        compare(count("disable"), 1)
        compare(apiClient.lastRequest("disable").extensionId, ids().qbittorrent)
        verify(page.questionSheet === null || !page.questionSheet.visible)
        verify(part("addonAction:" + ids().qbittorrent).busy || part("addonMore:" + ids().qbittorrent).items.length === 0)
        // Off, it offers "Turn on".
        apiClient.disableAnswers()
        answerFollowUps(statusWith({ "elixir.modules.qbittorrent": { enabled: false, severity: "disabled",
                    statusCode: "disabled", description: "This extension is installed but turned off." } }))
        pass()
        compare(texts(ids().qbittorrent), ["Turn on"])
        compare(part("addonStatus:" + ids().qbittorrent).text, "Off")
        pickInMore(ids().qbittorrent, "Turn on")
        compare(count("enable"), 1)
        verify(page.questionSheet === null || !page.questionSheet.visible)
    }

    function test_remove_asks_first_and_escape_cancels() {
        shownPage()
        pickInMore(ids().torrentio, "Remove…")
        var question = page.questionSheet
        verify(question !== null)
        tryVerify(function() { return question.opened })
        compare(question.objectName, "addonsQuestion")
        compare(question.title, "Remove Torrentio?")
        compare(question.message, "It is taken off this server with everything it set up, including its apps. Your films, shows and downloads stay.")
        compare(question.confirmText, "Remove")
        verify(question.destructive)
        keyClick(Qt.Key_Escape)
        tryVerify(function() { return !question.visible })
        compare(count("storeUninstall"), 0)
        compare(count("uninstall"), 0)
        pickInMore(ids().torrentio, "Remove…")
        tryVerify(function() { return question.opened })
        mouseClick(findChild(question.contentItem, "confirmAccept"))
        tryVerify(function() { return !question.visible })
        compare(count("storeUninstall"), 1)
        compare(apiClient.lastRequest("storeUninstall").extensionId, ids().torrentio)
        compare(part("addonStatus:" + ids().torrentio).text, "Removing")
        compare(part("addonMore:" + ids().torrentio).items.length, 0)
        // A card being removed opens nothing.
        mouseClick(card(ids().torrentio), 120, 30)
        compare(stack.depth, 2)
    }

    // ---- the keyboard after a removal ----

    function test_remove_from_the_keyboard_leaves_the_keyboard_on_its_card() {
        shownPage()
        var more = part("addonMore:" + ids().torrentio)
        var moreButton = findChild(more, "moreButton")
        // Escape at the question: the keyboard goes back to More.
        moreButton.forceActiveFocus()
        keyClick(Qt.Key_Down)
        tryVerify(function() { return more.open })
        keyClick(Qt.Key_Return)
        var question = page.questionSheet
        verify(question !== null)
        tryVerify(function() { return question.opened })
        keyClick(Qt.Key_Escape)
        tryVerify(function() { return !question.visible })
        tryVerify(function() { return moreButton.activeFocus }, 1000, "More has the keyboard again")
        compare(count("storeUninstall"), 0)
        // Yes at the question: More turns off, and the keyboard stays on the card.
        keyClick(Qt.Key_Down)
        tryVerify(function() { return more.open })
        keyClick(Qt.Key_Return)
        tryVerify(function() { return question.opened })
        keyClick(Qt.Key_Tab)
        compare(testWindow.activeFocusItem.objectName, "confirmAccept")
        keyClick(Qt.Key_Return)
        tryVerify(function() { return !question.visible })
        compare(count("storeUninstall"), 1)
        verify(!moreButton.enabled)
        tryVerify(function() { return card(ids().torrentio).activeFocus }, 1000, "the card has the keyboard")
        // The removal works and the card goes: the keyboard goes to the next card.
        apiClient.storeUninstallAnswers()
        verify(findChild(page, "addonCard:" + ids().torrentio) === null || !findChild(page, "addonCard:" + ids().torrentio).visible)
        tryVerify(function() { return card(ids().nzbget).activeFocus }, 1000, "the next card has the keyboard")
    }

    function test_remove_with_the_pointer_puts_no_ring_on_the_card() {
        shownPage()
        pickInMore(ids().torrentio, "Remove…")
        var question = page.questionSheet
        tryVerify(function() { return question.opened })
        mouseClick(findChild(question.contentItem, "confirmAccept"))
        tryVerify(function() { return !question.visible })
        compare(count("storeUninstall"), 1)
        verify(!card(ids().torrentio).activeFocus)
    }

    function test_a_card_that_goes_with_the_keyboard_hands_it_on() {
        shownPage()
        // The last card goes: the one before it takes the keyboard.
        card(ids().nzbget).forceActiveFocus()
        var without = apiClient.sampleStatus()
        without.items = without.items.filter(function(one) { return one.extensionId !== ids().nzbget })
        page.store.read("check")
        verify(apiClient.statusArrives(without) !== 0)
        pass()
        verify(findChild(page, "addonCard:" + ids().nzbget) === null)
        tryVerify(function() { return card(ids().torrentio).activeFocus }, 1000, "the card before has the keyboard")
        // A card's button had it: the next card takes it.
        part("addonAction:" + ids().debrid).forceActiveFocus()
        without.items = without.items.filter(function(one) { return one.extensionId !== ids().debrid })
        page.store.read("check")
        verify(apiClient.statusArrives(without) !== 0)
        pass()
        tryVerify(function() { return card(ids().localChannels).activeFocus }, 1000, "the next card has the keyboard")
        // A card without the keyboard goes: the keyboard stays where it is.
        without.items = without.items.filter(function(one) { return one.extensionId !== ids().arrStack })
        page.store.read("check")
        verify(apiClient.statusArrives(without) !== 0)
        pass()
        verify(card(ids().localChannels).activeFocus)
    }

    function test_the_last_card_gone_hands_the_keyboard_to_get_more() {
        shownPage({ needsAttentionCount: 0, items: [
            { extensionId: "x.plain", name: "Plain", version: "1.0.0", kind: "module", trustLevel: "community", enabled: true,
              severity: "ready", statusCode: "ready", label: "Ready", description: "1 instance configured and working normally.",
              primaryAction: "open", primaryActionLabel: "Open", canUninstall: true }] })
        card("x.plain").forceActiveFocus()
        verify(page.store.remove("x.plain"))
        apiClient.uninstallAnswers()
        verify(findChild(page, "addonCard:x.plain") === null)
        tryVerify(function() { return part("addonsGetMore").activeFocus }, 1000, "Get more add-ons has the keyboard")
    }

    function test_check_again_keeps_its_ring_while_checking() {
        shownPage()
        var check = part("addonsCheckAgain")
        check.forceActiveFocus()
        keyClick(Qt.Key_Space)
        verify(page.store.checking)
        var ring = part("addonsCheckingRing")
        verify(shown(ring))
        verify(apiClient.statusArrives(apiClient.sampleStatus()) !== 0)
        pass()
        verify(!page.store.checking)
        verify(!shown(ring))
        verify(part("addonsCheckAgain").activeFocus)
        verify(shown(part("addonsCheckAgain")))
    }

    // ---- a press on a card ----

    function test_a_press_is_busy_on_its_own_card_then_done_or_back() {
        shownPage()
        var start = part("addonAction:" + ids().debrid)
        mouseClick(start)
        compare(count("createInstance"), 1)
        verify(start.busy)
        verify(!part("addonAction:" + ids().nzbget).busy)
        // A second press while it is out sends nothing.
        mouseClick(start)
        compare(count("createInstance"), 1)
        apiClient.instanceCreated()
        answerFollowUps(statusWith({ "elixir.modules.debrid": { severity: "progress", statusCode: "instance_creation_pending",
                                                                description: "Elixir is creating the default extension instance automatically." } }))
        pass()
        verify(!start.busy)
        verify(start.done)
        compare(start.text, "Start")
        compare(part("addonStatus:" + ids().debrid).text, "Installing")

        // Another card's press fails: the reason in red on that card alone.
        page.store.read("check")
        var failing = statusWith({})
        failing.items.forEach(function(item) {
            if (item.extensionId === ids().arrStack) {
                item.severity = "attention"; item.statusCode = "stack_setup_failed"; item.label = "Setup failed"
                item.description = "Setting up this stack's apps stopped: Prowlarr did not answer."
                item.primaryAction = "retry_setup"; item.primaryActionLabel = "Retry setup"
            }
        })
        verify(apiClient.statusArrives(failing) !== 0)
        pass()
        var retry = part("addonAction:" + ids().arrStack)
        compare(retry.text, "Try again")
        mouseClick(retry)
        compare(count("retry"), 1)
        verify(retry.busy)
        apiClient.retryFails("this stack's setup is already running", undefined, { status: 409, code: "conflict" })
        answerFollowUps(failing)
        pass()
        tryVerify(function() { return !retry.busy })
        compare(part("addonSentence:" + ids().arrStack).text, "Could not start setting it up again. It is already setting up its apps.")
        verify(shown(findChild(card(ids().arrStack), "addonErrorMark")))
        var others = [ids().debrid, ids().localChannels, ids().qbittorrent, ids().torrentio, ids().nzbget]
        for (var i = 0; i < others.length; ++i) {
            verify(!shown(findChild(card(others[i]), "addonErrorMark")), others[i] + " says nothing")
        }
        // No toast: the page has none.
        compare(findChild(page, "toast"), null)
    }

    // ---- the engine ----

    function test_engine_banner_opens_the_sheet_and_reset_asks_first() {
        shownPage()
        verify(!shownNamed("addonsBanner"))
        page.store.read("check")
        verify(apiClient.statusArrives(apiClient.sampleDegradedStatus()) !== 0)
        pass()
        waitForRendering(page)
        verify(shownNamed("addonsBanner"))
        compare(part("addonsBannerText").text, "The add-on engine on your server isn't working.")
        compare(part("addonsHeadline").text, "6 add-ons · 5 paused")
        compare(part("addonsDetail").text, "1 needs you")
        // The banner sits between the summary and the cards, 20 from each.
        var banner = part("addonsBanner")
        var first = cardsShown()[0]
        compare(at(first).y - (at(banner).y + banner.height), 20)
        mouseClick(part("addonsBannerButton"))
        var sheet = page.engineSheet
        verify(sheet !== null)
        tryVerify(function() { return sheet.opened })
        compare(sheet.objectName, "addonsEngineSheet")
        compare(findChild(sheet.contentItem, "addonsEngineText").text, "The add-on engine on your server isn't working.")
        mouseClick(findChild(sheet.contentItem, "addonsEngineReset"))
        var question = page.questionSheet
        verify(question !== null)
        tryVerify(function() { return question.opened })
        compare(question.title, "Reset the add-on engine?")
        compare(question.confirmText, "Reset")
        verify(!question.destructive)
        compare(count("reset"), 0)
        mouseClick(findChild(question.contentItem, "confirmAccept"))
        tryVerify(function() { return !question.visible })
        compare(count("reset"), 1)
        verify(findChild(sheet.contentItem, "addonsEngineReset").busy)
        compare(findChild(sheet.contentItem, "addonsEngineResult").text, "Resetting the add-on engine…")
        // The engine back: the banner goes.
        apiClient.resetAnswers(apiClient.sampleReset())
        answerFollowUps(apiClient.sampleStatus())
        pass()
        tryVerify(function() { return !shownNamed("addonsBanner") })
        compare(findChild(sheet.contentItem, "addonsEngineResult").text, "The add-on engine is working again.")
        mouseClick(findChild(sheet.contentItem, "addonsEngineClose"))
        tryVerify(function() { return !sheet.visible })
    }

    // ---- the refusals ----

    function test_not_owner_shows_the_calm_panel_only() {
        makePage()
        verify(apiClient.refuseNotOwner("status") !== 0)
        pass()
        waitForRendering(page)
        compare(page.store.state, "notOwner")
        var panel = part("addonsPanel")
        verify(shown(panel))
        compare(part("addonsPanelText").text, "Add-ons are looked after by the person who runs this server.")
        verify(!shown(findChild(page, "addonsPanelButton")))
        verify(!shownNamed("addonsHeadline"))
        verify(!shownNamed("addonsGrid"))
        verify(!shownNamed("addonsGetMore"))
        compare(apiClient.requests.length, 1)
        // In the page's middle.
        var middle = at(panel).y + panel.height / 2
        verify(Math.abs(middle - (848 / 2 - 24)) <= 2, "panel middle " + middle)
        compare(at(panel).x + panel.width / 2, 32 + 1144 / 2)
    }

    function test_owner_not_told_shows_check_again() {
        makePage()
        verify(apiClient.refuseOwnerNotTold("status") !== 0)
        pass()
        waitForRendering(page)
        compare(page.store.state, "ownerNotTold")
        compare(part("addonsPanelText").text, "This server cannot tell yet who runs it.")
        compare(part("addonsPanelCode").text, "marketplace-owner-setup")
        var button = part("addonsPanelButton")
        verify(shown(button))
        compare(button.text, "Check again")
        verify(!shownNamed("addonsGrid"))
        compare(count("status"), 1)
        mouseClick(button)
        compare(count("status"), 2)
        verify(button.busy)
        mouseClick(button)
        compare(count("status"), 2)
        verify(apiClient.statusFails("Internal error.", undefined, { status: 500 }) !== 0)
        pass()
        verify(!button.busy)
        verify(shown(part("addonsPanelFailed")))
        compare(part("addonsPanelFailed").text.indexOf("Could not check."), 0)
        mouseClick(button)
        compare(count("status"), 3)
        verify(apiClient.statusArrives(apiClient.sampleStatus()) !== 0)
        pass()
        compare(page.store.state, "shown")
        verify(shownNamed("addonsGrid"))
        verify(!shownNamed("addonsPanel"))
    }

    function test_home_role_guess_shows_the_calm_panel_before_the_answer() {
        apiClient.homeRole = "viewer"
        makePage()
        waitForRendering(page)
        compare(page.store.state, "loading")
        verify(shownNamed("addonsPanel"))
        verify(!shownNamed("addonsLoad"))
        verify(apiClient.statusArrives(apiClient.sampleStatus()) !== 0)
        pass()
        verify(!shownNamed("addonsPanel"))
        verify(shownNamed("addonsGrid"))
    }

    // ---- a server with only what comes with Elixir ----

    function test_built_ins_only_shows_nothing_from_the_store() {
        var answer = apiClient.sampleStatus()
        answer.items = answer.items.filter(function(item) {
            return item.extensionId === ids().debrid || item.extensionId === ids().qbittorrent || item.extensionId === ids().nzbget
        })
        shownPage(answer)
        compare(page.store.onlyBuiltIns, true)
        compare(part("addonsHeadline").text, "3 add-ons · 1 needs you")
        compare(part("addonsDetail").text, "These come with Elixir.  1 ready  ·  1 not set up")
        var panel = part("addonsNothingFromStore")
        verify(shown(panel))
        compare(panel.width, 520)
        compare(at(panel).x + panel.width / 2, 32 + 1144 / 2)
        verify(!shown(findChild(page, "addonsGetMore")))
        var grid = part("addonsGrid")
        compare(at(panel).y - (at(grid).y + grid.height), 40)
        mouseClick(part("addonsGetAddOns"))
        compare(stack.currentItem.objectName, "moreStandIn")
    }

    // ---- loading and failing ----

    function test_the_first_read_loading_then_failed_with_try_again() {
        makePage()
        compare(count("status"), 1)
        compare(count("catalog"), 0)
        var load = part("addonsLoad")
        tryVerify(function() { return shown(load) })
        compare(findChild(load, "loadNoticeLoading").text, "Checking your add-ons…")
        verify(!shownNamed("addonsHeadline"))
        verify(apiClient.statusFails("Internal error.", undefined, { status: 500 }) !== 0)
        pass()
        compare(page.store.state, "failed")
        tryVerify(function() { return findChild(load, "loadNoticeFailed") !== null })
        verify(findChild(load, "loadNoticeFailed").text.indexOf("Could not load your add-ons.") === 0)
        var again = findChild(load, "loadNoticeAgain")
        tryVerify(function() { return shown(again) && again.width > 0 })
        waitForRendering(page)
        mouseClick(again)
        compare(count("status"), 2)
        verify(apiClient.statusArrives(apiClient.sampleStatus()) !== 0)
        pass()
        compare(page.store.state, "shown")
        verify(!shown(load))
        verify(shownNamed("addonsHeadline"))
    }

    function test_a_failed_read_says_out_of_date_once_in_the_summary() {
        shownPage()
        verify(!shownNamed("addonsStale"))
        page.store.read("check")
        verify(apiClient.statusFails("Operation canceled", undefined, { status: 0 }) !== 0)
        pass()
        verify(shownNamed("addonsStale"))
        compare(part("addonsStale").text, "May be out of date. Could not reach your server.")
        compare(cardsShown().length, 6)
        mouseClick(part("addonsCheckAgain"))
        verify(shownNamed("addonsChecking"))
        verify(apiClient.statusArrives(apiClient.sampleStatus()) !== 0)
        pass()
        verify(!shownNamed("addonsStale"))
        verify(shownNamed("addonsCheckAgain"))
    }

    // ---- in sight and out of it ----

    function test_the_store_is_told_when_the_page_comes_into_and_goes_out_of_sight() {
        shownPage()
        verify(page.store.active)
        var clock = findChild(page.store, "addonsClock")
        verify(clock.running)
        stack.push(overStandIn, {}, StackView.Immediate)
        tryVerify(function() { return !page.visible })
        verify(!page.store.active)
        verify(!clock.running)
        var before = count("status")
        clock.triggered()
        compare(count("status"), before)
        stack.pop(StackView.Immediate)
        tryVerify(function() { return page.visible })
        verify(page.store.active)
        compare(count("status"), before + 1)
        compare(apiClient.lastRequest("status") !== null, true)
        verify(clock.running)
        // Signed out: the page is not active.
        apiClient.forgetSignIn()
        verify(!page.store.active)
    }

    // ---- the keyboard ----

    function test_tab_goes_through_the_page_in_order_and_escape_does_nothing() {
        shownPage()
        // Nothing takes the keyboard when the page opens.
        verify(!page.activeFocus)
        verify(findChild(page, "addonsGetMore").activeFocus === false)
        part("addonsGetMore").forceActiveFocus()
        var order = ["addonsGetMore", "addonsCheckAgain",
                     "addonCard:" + ids().arrStack, "moreButton",
                     "addonCard:" + ids().debrid, "addonAction:" + ids().debrid, "moreButton",
                     "addonCard:" + ids().localChannels, "addonAction:" + ids().localChannels, "moreButton",
                     "addonCard:" + ids().qbittorrent, "moreButton",
                     "addonCard:" + ids().torrentio, "moreButton",
                     "addonCard:" + ids().nzbget, "addonAction:" + ids().nzbget, "moreButton"]
        for (var i = 0; i < order.length; ++i) {
            compare(testWindow.activeFocusItem.objectName, order[i], "step " + i)
            keyClick(Qt.Key_Tab)
        }
        // Nothing after the last card: Tab comes round to the start again.
        compare(testWindow.activeFocusItem.objectName, "addonsGetMore")
        // Escape on the page itself does nothing.
        card(ids().debrid).forceActiveFocus()
        keyClick(Qt.Key_Escape)
        compare(stack.depth, 2)
        verify(card(ids().debrid).activeFocus)
        // A card scrolled out of sight is scrolled into sight when Tab reaches it.
        resize(768, 400)
        waitForRendering(page)
        card(ids().nzbget).forceActiveFocus()
        var scroller = part("addonsScroller")
        var nzb = card(ids().nzbget)
        var top = nzb.mapToItem(scroller, 0, 0).y
        verify(top >= 0 && top + nzb.height <= scroller.height, "the focused card is in sight: " + top)
    }

    // ---- the page's parts by name ----

    function test_names_are_there() {
        shownPage()
        var names = ["addonsScroller", "addonsHeadline", "addonsDetail", "addonsStale", "addonsGetMore", "addonsCheckAgain",
                     "addonsLoad", "addonsGrid", "addonsSheets"]
        for (var i = 0; i < names.length; ++i) verify(findChild(page, names[i]) !== null, names[i])
        var all = [ids().arrStack, ids().debrid, ids().localChannels, ids().qbittorrent, ids().torrentio, ids().nzbget]
        for (var j = 0; j < all.length; ++j) {
            verify(findChild(page, "addonCard:" + all[j]) !== null)
            verify(findChild(page, "addonStatus:" + all[j]) !== null)
            verify(findChild(page, "addonSentence:" + all[j]) !== null)
            verify(findChild(page, "addonAction:" + all[j]) !== null, "the action is there also when hidden")
            verify(findChild(page, "addonMore:" + all[j]) !== null)
        }
        verify(findChild(page.store, "addonsClock") !== null)
        verify(findChild(page.store, "addonsEngineFollow") !== null)
        verify(findChild(page.store, "addonsPressWatch") !== null)
        verify(findChild(page.store, "addonsResetWatch") !== null)
        compare(page.objectName, "extensionsView")
        compare(stack.get(1, StackView.DontLoad), page)
    }

    // ---- the real pages in the real frame ----

    // The frame opens the real Add-ons page for "extensions" and the real add-on's page over it,
    // both on the stand-in client, and neither says a QML warning while it loads and draws.
    // The app loads the pages from its resources, so every file of the folder must be listed
    // there and compile from there too; so must the Settings files that hold the add-on store's
    // rows and the download apps' rows, which the tests otherwise load only from the sources.
    function test_the_real_pages_load_in_the_frame() {
        failOnWarning(/glasshouse\/addons\//)
        var files = ["AccountGroup", "ActionLine", "AddonCard", "AddonDetails", "AddonHeader", "AddonPage",
                     "AddonSection", "AddonStore", "AddonsBanner", "AddonsPage", "AddonsPanel",
                     "AddonsStore", "AddonsSummary", "AddonsText", "EngineSheet", "EntityRow", "FieldRow",
                     "KeyField", "KeySheet", "KeysStore", "NoticeLine", "PartRow", "PromptSheet", "ValueRow",
                     "WhatsWrong",
                     "StorePage", "StorePageStore", "StoreText", "StoreRow", "StoreStatusLine", "StoreNote",
                     "StoreAboutSheet", "StoreFileSheet",
                     "FirstStartPage", "FirstStartCard", "StoreSettingsStore", "StoreTermsSheet", "StoreVpnFileSheet",
                     "InstallLine", "InstallSheet", "InstallStore", "InstallChoice", "InstallKeys", "InstallReview",
                     "InstallSetBlock", "InstallStep", "RunningBar"]
        for (var f = 0; f < files.length; ++f) {
            var made = Qt.createComponent("qrc:/qml/glasshouse/addons/" + files[f] + ".qml")
            compare(made.status, Component.Ready, files[f] + " from the app's resources: " + made.errorString())
        }
        var settingsFiles = ["DownloadAppsStore", "PrivacyDownloadAppsPart", "PrivacyGroup", "SourcesStorePart",
                             "SourcesAddonsPart", "SourcesStore", "SourcesGroup", "SettingsIndex", "SettingsPage"]
        for (var s = 0; s < settingsFiles.length; ++s) {
            var madeHere = Qt.createComponent("qrc:/qml/glasshouse/settings/" + settingsFiles[s] + ".qml")
            compare(madeHere.status, Component.Ready,
                    "settings/" + settingsFiles[s] + " from the app's resources: " + madeHere.errorString())
        }

        apiClient = createTemporaryObject(frameClientMaker, testCase)
        var frame = createTemporaryObject(frameMaker, host, {
            pageSources: { "connect": framePlaceConnect, "setup": framePlaceSetup, "library": framePlaceLibrary,
                           "live": framePlaceOther, "find_media": framePlaceOther, "acquisition": framePlaceOther,
                           "extensions": "addons/AddonsPage.qml", "addon": "addons/AddonPage.qml",
                           "settings": framePlaceOther, "player": framePlaceOther } })
        verify(frame !== null)
        compare(frame.topName, "marketplaceSetupView")
        frame.navigationStack.replace(framePlaceLibrary, { stackView: frame.navigationStack, sectionFilter: "all" }, StackView.Immediate)
        compare(frame.topName, "homeView")

        // Add-ons: the real list, answered.
        frame.open("extensions")
        compare(frame.current, "extensions")
        var places = frame.stacks["extensions"]
        verify(places !== undefined && places !== null)
        tryVerify(function() { return !places.busy })
        compare(places.depth, 2)
        var list = places.get(1, StackView.DontLoad)
        compare(list.objectName, "extensionsView")
        verify(list.store !== undefined && list.store !== null, "the real Add-ons page, not a stand-in")
        compare(list.stackView, places)
        compare(typeof list.openLiveRequested, "function")
        verify(list.active)
        verify(apiClient.statusArrives(apiClient.sampleStatus()) !== 0)
        pass()
        compare(list.store.state, "shown")
        verify(apiClient.catalogArrives(apiClient.sampleCatalog()) !== 0)
        pass()
        waitForRendering(list)
        verify(findChild(list, "addonCard:" + ids().qbittorrent) !== null)
        compare(frame.lit, "extensions")

        // One add-on's page, over the list, answered.
        frame.openAddon(ids().qbittorrent)
        tryVerify(function() { return !places.busy })
        compare(places.depth, 3)
        var one = places.currentItem
        compare(one.objectName, "extensionControlView")
        compare(one.extensionId, ids().qbittorrent)
        compare(one.stackView, places)
        verify(one.store !== undefined && one.store !== null, "the real add-on's page, not a stand-in")
        verify(one.active)
        verify(!list.visible)
        answerFollowUps(apiClient.sampleStatus())
        while (apiClient.lastRequest("secrets") !== null && apiClient.isOut(apiClient.lastRequest("secrets").id)) {
            apiClient.secretsArrive(apiClient.sampleSecrets())
        }
        pass()
        compare(one.store.phase, "ready")
        verify(one.showPage)
        waitForRendering(one)
        verify(findChild(one, "addonHeader") !== null)
        compare(frame.lit, "extensions")

        // Back leads to the list, as it was.
        places.pop(StackView.Immediate)
        compare(places.currentItem, list)
        verify(list.visible)
        waitForRendering(list)

        // The frame goes before its client does, as in the app.
        frame.destroy()
        wait(0)
    }

    // The real frame with the real add-on pages, on the stand-in client, at the library.
    function realFrame() {
        apiClient = createTemporaryObject(frameClientMaker, testCase)
        var frame = createTemporaryObject(frameMaker, host, {
            pageSources: { "connect": framePlaceConnect, "setup": framePlaceSetup, "library": framePlaceLibrary,
                           "live": framePlaceOther, "find_media": framePlaceOther, "acquisition": framePlaceOther,
                           "extensions": "addons/AddonsPage.qml", "addon": "addons/AddonPage.qml",
                           "settings": framePlaceOther, "player": framePlaceOther } })
        verify(frame !== null)
        frame.navigationStack.replace(framePlaceLibrary, { stackView: frame.navigationStack, sectionFilter: "all" }, StackView.Immediate)
        compare(frame.topName, "homeView")
        return frame
    }
    // Every move of the frame done, and every read the pages sent answered.
    function settleFrame(frame) {
        var places = frame.stacks["extensions"]
        if (places !== undefined && places !== null) {
            tryVerify(function() { return !places.busy })
        }
        pass()
        for (var round = 0; round < 3; ++round) {
            answerFollowUps(apiClient.sampleStatus())
            while (apiClient.lastRequest("secrets") !== null && apiClient.isOut(apiClient.lastRequest("secrets").id)) {
                apiClient.secretsArrive(apiClient.sampleSecrets())
            }
            pass()
        }
    }

    function test_an_add_on_opened_in_the_real_frame_reads_the_status_once_data() {
        return [
            { tag: "from elsewhere, the Add-ons place not yet made", made: false, shown: "", inside: false, reads: 1 },
            { tag: "from elsewhere, the list on top", made: true, shown: "", inside: false, reads: 1 },
            { tag: "from elsewhere, another add-on open", made: true, shown: "elixir.modules.nzbget", inside: false, reads: 1 },
            { tag: "inside, another add-on open", made: true, shown: "elixir.modules.nzbget", inside: true, reads: 1 },
            // The same add-on's page brought back from elsewhere reads as it comes into sight.
            { tag: "from elsewhere, the same add-on open", made: true, shown: "elixir.modules.debrid", inside: false, reads: 1 },
            { tag: "inside, the same add-on open", made: true, shown: "elixir.modules.debrid", inside: true, reads: 0 }
        ]
    }

    // Opening an add-on reads the status once, by the add-on's own page: the real list never
    // comes into sight on the way and reads nothing. Back to the list reads once more.
    function test_an_add_on_opened_in_the_real_frame_reads_the_status_once(data) {
        var frame = realFrame()
        if (data.made) {
            frame.open("extensions")
            settleFrame(frame)
            if (data.shown !== "") {
                frame.openAddon(data.shown)
                settleFrame(frame)
            }
        }
        if (!data.inside) {
            frame.open("find_media")
            settleFrame(frame)
        }
        var before = count("status")
        frame.openAddon("elixir.modules.debrid")
        verify(count("status") - before <= data.reads, "no more status reads in the same turn")
        settleFrame(frame)
        compare(count("status") - before, data.reads, "status reads once settled")
        var places = frame.stacks["extensions"]
        compare(frame.current, "extensions")
        compare(places.depth, 3)
        var list = places.get(1, StackView.DontLoad)
        verify(list.store !== undefined && list.store !== null, "the real Add-ons page")
        compare(places.currentItem.objectName, "extensionControlView")
        compare(places.currentItem.extensionId, "elixir.modules.debrid")
        verify(!list.visible)

        // Back: the list comes into sight and reads once.
        before = count("status")
        places.pop(StackView.Immediate)
        settleFrame(frame)
        verify(list.visible)
        compare(count("status") - before, 1, "the list reads once on Back")

        frame.destroy()
        wait(0)
    }
}
