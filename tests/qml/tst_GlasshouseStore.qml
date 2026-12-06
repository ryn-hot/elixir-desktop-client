import QtQuick
import QtQuick.Controls
import QtQuick.Window
import QtTest
import Elixir 1.0
import "../../src/qml/glasshouse" as Glass
import "../../src/qml/glasshouse/addons" as Addons
import "support" as Support

// The add-on store's page of the Glasshouse look, on its real store, words and parts, and on the
// one stand-in client of the add-on pages, in a StackView as the frame gives it, over a page it
// can go back to. The frame itself is a small stand-in that holds the install's store (a stand-in
// with the names the page reads) and notes what the page asks of it: an install, its steps, a row
// of Settings. What is held: an answer changes rows in place and builds none anew; the search
// field takes the keyboard when the store can be searched and the page takes it otherwise, with
// no button ringed; one column of 800 with the note beside it in a wide window, one column with
// the note under it in a narrow one; an installed row opens its add-on's page and any other row
// "About this add-on"; every install goes to the frame as a plain request; the status line and
// its button; the panels in place of everything; the developer's file sheet; the keyboard when a
// row goes; the order of Tab; the filter. Every clock is triggered by hand.
TestCase {
    id: testCase
    name: "GlasshouseStore"
    when: windowShown

    // A fresh stand-in for each test; the page and its store find it by this name.
    property var apiClient: null
    property var stack: null
    property var page: null
    property var frame: null
    property var installs: null
    // The store's clock, moved on by hand.
    property double clock: Date.parse("2026-11-30T12:00:00Z")

    Component { id: clientMaker; Support.AddonsClient {} }

    // The page's room at a window of 1440 by 900: right of the sidebar, under the toolbar.
    Window {
        id: testWindow
        width: 1208; height: 848
        visible: true
        color: "black"
        Item { id: host; anchors.fill: parent }
    }
    // The frame hands every page its stack, and the stack knows its frame.
    Component { id: stackComponent; StackView { anchors.fill: parent; property var frame: null } }
    Component { id: baseComponent; Item { objectName: "basePage" } }
    Component { id: pageComponent; Addons.StorePage {} }
    // A plain sheet of the look in place of the frame's install sheet.
    Component {
        id: standInSheetMaker
        Glass.Sheet {
            objectName: "standInInstallSheet"
            title: "Install"
            Item { width: 10; height: 10 }
        }
    }
    Component {
        id: addonStandIn
        Item { objectName: "addonStandIn"; property StackView stackView: null; property string extensionId: "" }
    }
    // The frame, as the page uses it: its install store and three roads, each noted.
    Component {
        id: frameMaker
        QtObject {
            property var installs: null
            property var installsAsked: []
            property int stepsAsked: 0
            property var settingsAsked: []
            property var storesAsked: []
            // A sheet the install opens over the page, when a test gives one.
            property var sheet: null
            function openInstall(request) {
                installsAsked = installsAsked.concat([request])
                if (sheet !== null) {
                    sheet.open()
                }
                return true
            }
            function seeInstall() { stepsAsked += 1 }
            function openSettingsAt(rowName) {
                settingsAsked = settingsAsked.concat([rowName])
                return true
            }
            function openStore(filter) { storesAsked = storesAsked.concat([filter]) }
        }
    }
    // The frame's install store, as the page reads it: its names only, and a note of what it is
    // asked.
    Component {
        id: installsMaker
        QtObject {
            property int revision: 0
            property string state: "idle"
            property bool sheetOpen: false
            property bool lineShown: false
            property string lineTone: ""
            property bool unfinished: false
            property bool endUnseen: false
            property string name: ""
            property string kind: ""
            property bool setUpOnly: false
            property bool setFailed: false
            property bool mayStillGo: false
            property var states: ({})
            property var asked: []
            signal refused(string kind)
            function rowStateOf(id) {
                return states[id] !== undefined ? states[id] : ""
            }
            function lookOnce() {
                asked = asked.concat(["lookOnce"])
                return true
            }
            function checkAgain() {
                asked = asked.concat(["checkAgain"])
                return true
            }
            function times(name) {
                return asked.filter(function(one) { return one === name }).length
            }
            function setRow(id, value) {
                var next = {}
                for (var key in states) {
                    next[key] = states[key]
                }
                next[id] = value
                states = next
                revision += 1
            }
        }
    }

    function init() {
        resize(1208, 848)
        clock = Date.parse("2026-11-30T12:00:00Z")
        apiClient = createTemporaryObject(clientMaker, testCase)
        frame = createTemporaryObject(frameMaker, testCase)
        installs = createTemporaryObject(installsMaker, testCase)
        frame.installs = installs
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

    function makePage(properties, noFrame) {
        stack = createTemporaryObject(stackComponent, host, { frame: noFrame === true ? null : frame })
        verify(stack !== null)
        stack.push(baseComponent, {}, StackView.Immediate)
        var given = { stackView: stack, addonPage: addonStandIn }
        for (var key in (properties || ({}))) given[key] = properties[key]
        page = stack.push(pageComponent, given, StackView.Immediate)
        verify(page !== null)
        page.store.now = function() { return testCase.clock }
        return page
    }
    // A turn passes: the client's posted ends, then whatever the page and its store left for later.
    function pass() {
        apiClient.turn()
        wait(0)
        apiClient.turn()
        wait(0)
    }
    function ids() { return apiClient.ids }
    function count(kind) {
        return apiClient.requests.filter(function(one) { return one.kind === kind }).length
    }
    function part(name, under) {
        var found = findChild(under === undefined ? page : under, name)
        verify(found !== null, name)
        return found
    }
    function shown(name) {
        var found = findChild(page, name)
        return found !== null && found.visible
    }
    // The page's list lays itself out before the next frame: a click waits for that, so that it
    // lands where the item is drawn.
    function settle() {
        var list = page !== null ? findChild(page, "storeList") : null
        if (list !== null) {
            waitForItemPolished(list)
        }
    }
    function click(item) {
        settle()
        mouseClick(item, item.width / 2, item.height / 2)
    }
    // A press on a card's row, away from its buttons, opens About for it. The list is settled
    // first, as for any click, and the sheet is waited for: it is made when it is first asked for.
    function openAbout(id) {
        settle()
        mouseClick(part("storeRow:" + id), 200, 32)
        tryVerify(function() { return findChild(page, "storeAboutSheet") !== null })
        return part("storeAboutSheet")
    }
    function holdCatalog(catalog) {
        apiClient.fetchExtensionsCatalog()
        verify(apiClient.catalogArrives(catalog) === 0)
        apiClient.turn()
    }
    function cards(n) {
        var all = apiClient.sampleStoreSearch().results
        return n === undefined ? all : all.slice(0, n)
    }
    function card(index) {
        return apiClient.sampleStoreSearch().results[index]
    }
    function searchView(phase, results, words_, tag, cursor) {
        var view = apiClient.sampleStoreSearch()
        view.phase = phase
        view.results = results === undefined ? cards(3) : results
        view.query.text = words_ === undefined ? "" : words_
        view.query.tags = tag === undefined || tag === "" ? [] : [tag]
        view.next_cursor = cursor === undefined ? null : cursor
        view.checked = view.results.length
        return view
    }
    function searchAnswers(view) {
        apiClient.storeSearchStarted()
        verify(apiClient.storeSearchArrives(view) !== 0)
        pass()
    }
    // The page opens and its first settings read is answered with `settings`.
    function judged(settings, properties, catalog) {
        holdCatalog(catalog === undefined ? apiClient.sampleCatalog() : catalog)
        makePage(properties)
        verify(apiClient.storeSettingsArrive(settings) !== 0)
        pass()
        return page
    }
    function ready(view, properties, catalog) {
        judged(apiClient.sampleStoreSettings(), properties, catalog)
        compare(page.store.state, "ready")
        searchAnswers(view === undefined ? searchView("ready") : view)
        return page
    }
    function storeTimer(name) {
        var found = findChild(page.store, name)
        verify(found !== null, name)
        return found
    }
    function freshSettings() { return apiClient.sampleStoreSettingsFresh() }
    function failedSettings() {
        var s = apiClient.sampleStoreSettings()
        s.runtime_status = "failed"
        s.runtime.phase = "failed"
        s.runtime.participation = null
        s.participation_applied = false
        s.startup = { configured: true, retry_owner_present: false, retry_after_seconds: null }
        return s
    }
    function publication() {
        return JSON.stringify(apiClient.sampleImportPublication())
    }
    // Who holds the keyboard: the nearest named item from the window's holder up.
    function holderName() {
        for (var at = testWindow.activeFocusItem; at !== null && at !== undefined; at = at.parent) {
            if (String(at.objectName) !== "") {
                return String(at.objectName)
            }
        }
        return ""
    }
    function entry(id, version, url, path, trust) {
        return { id: id, version: version, download_url: url, package_path: path, sha256: "aa", signature: "bb",
                 publisher_key_id: "k", trust: trust }
    }
    function withLists() {
        var catalog = apiClient.sampleCatalog()
        catalog.available = [
            entry("standin.registry.trailers", "1.0.0", "https://lists.example/trailers.tgz", null, "community"),
            entry("standin.blueprints.movie_night", "2.0.0", "", "/srv/movie_night.tgz", "community"),
            entry("elixir.modules.subtitles", "1.4.0", "", "/srv/subtitles.tgz", "verified"),
            entry("elixir.connectors.prowlarr_public_indexers", "1.0.0", "", "/srv/indexers.tgz", "verified")
        ]
        return catalog
    }

    // ---- the rows ----

    function test_a_search_answer_rebuilds_no_row() {
        ready(searchView("ready", cards(3)))
        var kept = []
        for (var i = 0; i < 3; ++i) {
            kept.push(part("storeRow:" + card(i).extension_id))
        }
        installs.setRow(card(0).extension_id, "installing")
        installs.setRow(card(1).extension_id, "waiting")
        storeTimer("storeSearchClock").triggered()
        verify(apiClient.storeSearchArrives(searchView("ready", cards(4))) !== 0)
        pass()
        compare(page.store.otherCount, 4)
        for (var j = 0; j < 3; ++j) {
            var now = findChild(page, "storeRow:" + card(j).extension_id)
            verify(now === kept[j], "the same row " + j)
            compare(kept[j].rowId, card(j).extension_id)
        }
        compare(kept[0].state, "installing")
        compare(kept[1].state, "waiting")
        compare(kept[2].state, "install")
        verify(findChild(page, "storeRow:" + card(3).extension_id) !== null)
    }

    function test_the_field_takes_the_keyboard_when_the_store_can_be_searched_and_the_page_otherwise() {
        ready()
        tryVerify(function() { return part("storeSearch").focused })
        compare(holderName(), "storeSearch")
        cleanup()

        judged(freshSettings())
        compare(page.store.state, "notConnected")
        tryVerify(function() { return page.activeFocus })
        verify(!part("storeStatusButton").focused)
        verify(!part("storeSearch").focused)

        // The store becomes searchable later: the page held it, so the field takes it.
        storeTimer("storeSettingsClock").triggered()
        verify(apiClient.storeSettingsArrive(apiClient.sampleStoreSettings()) !== 0)
        pass()
        compare(page.store.state, "ready")
        tryVerify(function() { return part("storeSearch").focused })
    }

    function test_the_keyboard_is_never_left_with_nobody() {
        ready()
        tryVerify(function() { return part("storeSearch").focused })
        // The store stops being searchable: the field is turned off under the keyboard.
        storeTimer("storeSettingsClock").triggered()
        verify(apiClient.storeSettingsArrive(failedSettings()) !== 0)
        pass()
        compare(page.store.state, "couldNotConnect")
        tryVerify(function() { return page.activeFocus })
    }

    function test_wide_and_narrow() {
        ready()
        var list = part("storeList")
        compare(list.width, 800)
        compare(list.x, 0)
        var note = part("storeNote")
        verify(note.visible)
        compare(note.mapToItem(list.parent, 0, 0).x, 824)
        compare(note.width, 320)
        compare(note.mapToItem(list.parent, 0, 0).y, list.y)
        compare(part("storeSearch").width, 420)
        compare(part("storeTags").x, 436)
        compare(part("storeTags").y, part("storeSearch").y + 2)
        verify(findChild(page, "storeNarrowNote") === null)
        compare(list.y, 58)

        resize(768, 668)
        compare(list.width, 704)
        verify(findChild(page, "storeNote") === null)
        var narrow = part("storeNarrowNote")
        verify(narrow.visible)
        compare(narrow.text, page.text.narrowNote)
        verify(narrow.mapToItem(list.parent, 0, 0).y >= list.y + list.height + 22)
        var link = part("storeFileLink")
        verify(link.y > narrow.y)
        compare(part("storeSearch").width, 704)
        compare(part("storeTags").x, 0)
        compare(part("storeTags").y, 36 + 12)
        compare(list.y, part("storeTags").y + 32 + 14)
        // No room is taken sideways.
        var flick = part("storeScroller")
        compare(flick.contentWidth, flick.width)
    }

    function test_an_installed_row_opens_its_page_and_another_opens_about() {
        ready()
        click(part("storeRow:" + ids().debrid))
        compare(stack.currentItem.objectName, "addonStandIn")
        compare(stack.currentItem.extensionId, ids().debrid)
        verify(stack.currentItem.stackView === stack)
        stack.pop(StackView.Immediate)
        compare(stack.currentItem, page)

        var id = card(0).extension_id
        var about = openAbout(id)
        tryVerify(function() { return about.opened })
        compare(about.title, "Subtitle Finder")
        compare(about.subtitle, "by Harbour Labs")
        var longId = part("storeAboutId", about.contentItem)
        compare(longId.text, id)
        verify(longId.readOnly)
        verify(longId.selectByMouse)
        compare(part("storeAboutInstall", about.contentItem).text, "Install")
        verify(part("storeAboutInstall", about.contentItem).enabled)
        click(part("storeAboutClose", about.contentItem))
        tryVerify(function() { return !about.opened })
        compare(frame.installsAsked.length, 0)
    }

    function test_install_hands_a_plain_request_to_the_frame_data() {
        return [
            { tag: "a store row", kind: "store" },
            { tag: "an Elixir entry", kind: "list" },
            { tag: "a set from a list", kind: "listSet" },
            { tag: "a developer's file", kind: "direct" }
        ]
    }
    function test_install_hands_a_plain_request_to_the_frame(data) {
        ready(undefined, undefined, withLists())
        var want = null
        if (data.kind === "store") {
            click(part("storeRowButton:" + card(0).extension_id))
            want = { kind: "store", extensionId: card(0).extension_id, releaseId: card(0).release_id, name: "Subtitle Finder",
                     publisher: "Harbour Labs", version: "2.3.1", downloadUrl: "", packagePath: "", previewId: "" }
        } else if (data.kind === "list") {
            click(part("storeRowButton:elixir.modules.subtitles"))
            want = { kind: "list", extensionId: "elixir.modules.subtitles", releaseId: "", name: "Subtitles", publisher: "",
                     version: "1.4.0", downloadUrl: "", packagePath: "/srv/subtitles.tgz", previewId: "" }
        } else if (data.kind === "listSet") {
            click(part("storeRowButton:standin.blueprints.movie_night"))
            want = { kind: "listSet", extensionId: "standin.blueprints.movie_night", releaseId: "", name: "Movie night",
                     publisher: "", version: "2.0.0", downloadUrl: "", packagePath: "/srv/movie_night.tgz", previewId: "" }
        } else {
            click(part("storeFileLink"))
            var sheet = part("storeFileSheet")
            tryVerify(function() { return sheet.opened })
            var input = part("textBoxInput", sheet.contentItem)
            input.forceActiveFocus()
            input.text = publication()
            click(part("storeFileCheck", sheet.contentItem))
            compare(count("storeImport"), 1)
            var preview = apiClient.sampleImportPreview()
            verify(apiClient.storeImportArrives(preview) !== 0)
            pass()
            compare(page.store.fileState, "shown")
            click(part("storeFileInstall", sheet.contentItem))
            tryVerify(function() { return !sheet.visible })
            compare(input.text, "")
            // The sheet closed without letting go of the checked file: the install takes it, and
            // the page forgets it, so the sheet opens empty next time.
            compare(page.store.fileState, "")
            verify(Object.keys(apiClient.marketplaceDirectReference).length > 0)
            compare(apiClient.calls.filter(function(one) { return one.name === "clearMarketplaceDirectReference" }).length, 0)
            want = { kind: "direct", extensionId: preview.extension_id, releaseId: preview.release_id, name: preview.name,
                     publisher: preview.publisher, version: preview.version, downloadUrl: "", packagePath: "",
                     previewId: preview.reference_id }
        }
        compare(frame.installsAsked.length, 1)
        var asked = frame.installsAsked[0]
        compare(JSON.stringify(asked), JSON.stringify(want))
        for (var key in asked) {
            compare(typeof asked[key], "string", key)
        }
        // The page makes no install store and no install sheet of its own.
        verify(findChild(page, "installSheet") === null)
        verify(findChild(page, "installStore") === null)
        compare(frame.stepsAsked, 0)

        // "See steps" on a row whose install is under way asks the frame for its steps.
        installs.setRow(card(1).extension_id, "installing")
        wait(0)
        var steps = part("storeRowButton:" + card(1).extension_id)
        compare(steps.text, "See steps")
        click(steps)
        compare(frame.stepsAsked, 1)
        compare(frame.installsAsked.length, 1)
    }

    function test_about_says_why_an_install_waits_and_its_button_installs() {
        ready()
        var id = card(0).extension_id
        var about = openAbout(id)
        tryVerify(function() { return about.opened })
        click(part("storeAboutInstall", about.contentItem))
        tryVerify(function() { return !about.opened })
        compare(frame.installsAsked.length, 1)
        compare(frame.installsAsked[0].kind, "store")
        compare(frame.installsAsked[0].extensionId, id)
    }

    function test_a_got_set_not_set_up_is_set_up_through_the_frame() {
        var id = "standin.registry.media_kit"
        var catalog = apiClient.sampleCatalogAfterListInstall(id, "Media kit", true)
        catalog.available = [entry(id, "1.0.0", "https://lists.example/media_kit.tgz", null, "community")]
        // The status the client already holds: the set is not set up yet.
        apiClient.fetchExtensionStatusSummary()
        apiClient.statusArrives({ needsAttentionCount: 0, items: [
            { extensionId: id, name: "Media kit", version: "1.0.0", kind: "blueprint", trustLevel: "community", enabled: true,
              severity: "progress", statusCode: "stack_setup_preparing", label: "Starting up",
              description: "Elixir is preparing this stack's setup.", primaryAction: "open", primaryActionLabel: "Open",
              canUninstall: true }] })
        apiClient.turn()
        compare(apiClient.extensionsStatusItems.length, 1)
        var statusReads = count("status")
        ready(undefined, undefined, catalog)
        var button = part("storeRowButton:" + id)
        verify(button.visible)
        compare(button.text, page.text.setUpRowWords)
        click(button)
        var want = JSON.stringify({ kind: "listSet", extensionId: id, name: "Media kit", alreadyGot: true })
        compare(frame.installsAsked.length, 1)
        compare(JSON.stringify(frame.installsAsked[0]), want)
        compare(frame.stepsAsked, 0)

        // The row itself opens About, which offers the same.
        var about = openAbout(id)
        tryVerify(function() { return about.opened })
        var go = part("storeAboutInstall", about.contentItem)
        compare(go.text, page.text.setUpRowWords)
        verify(go.enabled)
        click(go)
        tryVerify(function() { return !about.opened })
        compare(frame.installsAsked.length, 2)
        compare(JSON.stringify(frame.installsAsked[1]), want)
        compare(stack.currentItem, page)
        // The page asked the server nothing for the set's status.
        compare(count("status"), statusReads)
    }

    function test_without_a_frame_the_roads_do_nothing() {
        holdCatalog(apiClient.sampleCatalog())
        makePage({}, true)
        verify(apiClient.storeSettingsArrive(apiClient.sampleStoreSettings()) !== 0)
        pass()
        searchAnswers(searchView("ready"))
        compare(page.frame, null)
        compare(page.installs, null)
        click(part("storeRowButton:" + card(0).extension_id))
        compare(frame.installsAsked.length, 0)
    }

    // ---- the status line ----

    function test_set_it_up_and_see_settings_open_the_stores_rows() {
        judged(freshSettings())
        var status = part("storeStatus")
        verify(status.visible)
        compare(status.text, "The add-on store is not connected yet.")
        compare(status.tone, "quiet")
        var button = part("storeStatusButton")
        compare(button.text, "Set it up")
        click(button)
        compare(JSON.stringify(frame.settingsAsked), JSON.stringify(["sources.store"]))
        cleanup()

        judged(failedSettings())
        compare(page.store.state, "couldNotConnect")
        compare(part("storeStatus").tone, "red")
        compare(part("storeStatusButton").text, "See settings")
        click(part("storeStatusButton"))
        compare(frame.settingsAsked.length, 2)
        compare(frame.settingsAsked[1], "sources.store")
    }

    function test_the_line_says_how_the_store_stands_data() {
        return [
            { tag: "not set up", settings: "notSetUp", tone: "quiet", button: "",
              text: "The add-on store can't be used on this server. That is set up on the server's computer." },
            { tag: "connecting", settings: "starting", tone: "busy", button: "",
              text: "Connecting to the add-on store. This usually takes a minute or two." },
            { tag: "retrying", settings: "retrying", tone: "busy", button: "",
              text: "The add-on store could not connect yet. It tries again within 2 minutes." },
            { tag: "retrying with no time", settings: "retryingNoTime", tone: "busy", button: "",
              text: "The add-on store could not connect yet. It will try again." }
        ]
    }
    function test_the_line_says_how_the_store_stands(data) {
        var s = apiClient.sampleStoreSettings()
        if (data.settings === "notSetUp") {
            s = apiClient.sampleStoreSettingsNotSetUp()
        } else {
            s.runtime_status = data.settings === "starting" ? "starting" : "failed"
            s.runtime.phase = s.runtime_status
            s.runtime.participation = null
            s.participation_applied = false
            if (data.settings !== "starting") {
                s.startup = { configured: true, retry_owner_present: true,
                              retry_after_seconds: data.settings === "retrying" ? 90 : null }
            }
        }
        judged(s)
        var status = part("storeStatus")
        verify(status.visible)
        compare(status.text, data.text)
        compare(status.tone, data.tone)
        compare(status.button, data.button)
        if (data.tone === "busy") {
            verify(part("storeStatusSpinner").running)
        }
        // Nobody from other people is shown yet: the group says why.
        compare(part("storeOthersEmpty").visible, true)
        compare(part("storeOthersEmptyText").text, data.settings === "notSetUp"
                ? "Add-ons from other people show here once the store is set up."
                : "Add-ons from other people show here once the store is connected.")
        compare(part("storeHeader:others").detail, "")
        verify(!part("storeSearch").enabled)
        verify(!part("storeTags").enabled)
        verify(!part("storeFileLink").enabled)
    }

    function test_the_line_is_the_installs_line_with_see_steps_data() {
        return [
            { tag: "busy", lineTone: "busy", state: "working", unfinished: true, tone: "busy", text: "Installing Subtitle Finder", mark: "" },
            { tag: "needs", lineTone: "needs", state: "waiting", unfinished: true, tone: "orange", text: "Installing Subtitle Finder", mark: "" },
            { tag: "bad", lineTone: "bad", state: "failed", unfinished: true, tone: "red", text: "Could not install Subtitle Finder", mark: "" },
            // The page reads the store's own names for the "Set it up" road and a set's stopped run.
            { tag: "needs, set up only", lineTone: "needs", state: "waiting", unfinished: true, setUpOnly: true, tone: "orange",
              text: "Setting up Subtitle Finder", mark: "" },
            { tag: "bad, set up only", lineTone: "bad", state: "failed", unfinished: true, setUpOnly: true, tone: "red",
              text: "Could not set up Subtitle Finder", mark: "" },
            // Failed, but the install may still be going on: the line keeps saying so, in red.
            { tag: "bad, may still go", lineTone: "bad", state: "failed", unfinished: true, mayStillGo: true, tone: "red",
              text: "Installing Subtitle Finder", mark: "" },
            { tag: "bad, may still go, set up only", lineTone: "bad", state: "failed", unfinished: true, mayStillGo: true,
              setUpOnly: true, tone: "red", text: "Setting up Subtitle Finder", mark: "" },
            { tag: "bad, a set's run stopped", lineTone: "bad", state: "setRun", unfinished: true, setFailed: true, tone: "red",
              text: "Could not set up Subtitle Finder", mark: "" },
            { tag: "good", lineTone: "good", state: "installed", unfinished: false, tone: "quiet", text: "Subtitle Finder is installed", mark: "check" },
            { tag: "quiet", lineTone: "quiet", state: "stopped", unfinished: false, tone: "quiet", text: "Subtitle Finder was not installed", mark: "" }
        ]
    }
    function test_the_line_is_the_installs_line_with_see_steps(data) {
        ready()
        verify(!shown("storeStatus"))
        installs.name = "Subtitle Finder"
        installs.state = data.state
        installs.unfinished = data.unfinished
        installs.endUnseen = !data.unfinished
        installs.setUpOnly = data.setUpOnly === true
        installs.setFailed = data.setFailed === true
        installs.mayStillGo = data.mayStillGo === true
        installs.lineTone = data.lineTone
        installs.lineShown = true
        wait(0)
        var status = part("storeStatus")
        verify(status.visible)
        compare(status.text, page.text.lineOf(installs).text)
        compare(status.text, data.text)
        compare(status.tone, data.tone)
        compare(status.mark, data.mark)
        compare(status.button, "See steps")
        click(part("storeStatusButton"))
        compare(frame.stepsAsked, 1)
        compare(frame.installsAsked.length, 0)
        installs.lineShown = false
        wait(0)
        verify(!shown("storeStatus"))
    }

    function test_a_failed_search_says_so_on_the_line_and_try_again_stays_busy_through_its_press() {
        ready()
        page.store.typed("subtitles")
        storeTimer("storeTypingPause").triggered()
        compare(count("storeSearch"), 2)
        compare(part("storeStatus").text, "Searching…")
        compare(part("storeStatus").mark, "search")
        compare(part("storeStatus").tone, "quiet")
        verify(apiClient.storeRequestFails(["storeSearch"], "Marketplace search checks are unavailable.", undefined,
                                           { status: 503, code: "marketplace_unavailable" }) !== 0)
        pass()
        compare(page.store.searchState, "failed")
        var status = part("storeStatus")
        compare(status.tone, "red")
        compare(status.text, "Could not search. The add-on store did not answer in time.")
        var button = part("storeStatusButton")
        compare(button.text, "Try again")
        button.forceActiveFocus()
        keyClick(Qt.Key_Return)
        compare(count("storeSearch"), 3)
        // The press is said on its own button: it stays, busy, and keeps the keyboard.
        verify(button.visible)
        verify(button.busy)
        compare(button.text, "Try again")
        verify(button.activeFocus)
        searchAnswers(searchView("ready", cards(2), "subtitles"))
        compare(page.store.searchState, "shown")
        verify(!shown("storeStatus"))
        tryVerify(function() { return testWindow.activeFocusItem !== null && holderName() !== "" })
    }

    // ---- the panels, and the load notice ----

    function test_the_panels_replace_everything() {
        apiClient.homeRole = "viewer"
        makePage()
        // Before the answer, the role's guess already shows the calm panel.
        compare(page.panelKind, "notOwner")
        verify(shown("addonsPanel"))
        verify(!shown("storeSearch"))
        verify(!shown("storeTags"))
        verify(!shown("storeLoad"))
        verify(apiClient.refuseNotOwner("storeSettings") !== 0)
        pass()
        compare(page.store.state, "notOwner")
        verify(shown("addonsPanel"))
        verify(!shown("storeSearch"))
        verify(!shown("storeTags"))
        verify(findChild(page, "storeNote") === null)
        verify(!shown("storeList"))
        verify(findChild(page, "addonsPanelButton") === null || !shown("addonsPanelButton"))
        cleanup()

        apiClient.homeRole = "owner"
        holdCatalog(apiClient.sampleCatalog())
        makePage()
        verify(apiClient.refuseOwnerNotTold("storeSettings") !== 0)
        pass()
        compare(page.store.state, "ownerNotTold")
        compare(page.panelKind, "ownerNotTold")
        verify(shown("addonsPanel"))
        verify(!shown("storeSearch"))
        verify(findChild(page, "storeNote") === null)
        var before = count("storeSettings")
        installs.state = "refused"
        click(part("addonsPanelButton"))
        compare(count("storeSettings"), before + 1)
        compare(installs.times("checkAgain"), 1)
        verify(part("addonsPanelButton").busy)
    }

    function test_the_load_notice_alone_while_loading_and_try_again_when_it_failed() {
        holdCatalog(apiClient.sampleCatalog())
        makePage()
        compare(page.store.state, "loading")
        verify(findChild(page, "storeNote") === null)
        verify(!shown("storeHeader:others"))
        verify(!shown("storeStatus"))
        verify(!part("storeSearch").enabled)
        verify(apiClient.storeRequestFails(["storeSettings"], "Something broke.", undefined, { status: 500, code: "internal" }) !== 0)
        pass()
        compare(page.store.state, "failed")
        verify(shown("storeLoad"))
        verify(!shown("storeHeader:others"))
        var before = count("storeSettings")
        click(part("loadNoticeAgain"))
        compare(count("storeSettings"), before + 1)
    }

    // ---- the developer's file ----

    function test_the_developers_link_is_live_only_when_ready_and_opens_the_file_sheet() {
        judged(freshSettings())
        var link = part("storeFileLink")
        verify(!link.enabled)
        click(link)
        verify(findChild(page, "storeFileSheet") === null)
        cleanup()

        ready()
        link = part("storeFileLink")
        verify(link.enabled)
        click(link)
        var sheet = part("storeFileSheet")
        tryVerify(function() { return sheet.opened })
        compare(sheet.title, "Install from a developer's file")
        // The page's own field does not keep the keyboard under the sheet.
        verify(!part("storeSearch").focused)
    }

    function test_the_file_sheet_says_each_outcome_beside_the_box() {
        ready()
        click(part("storeFileLink"))
        var sheet = part("storeFileSheet")
        tryVerify(function() { return sheet.opened })
        var inner = sheet.contentItem
        var input = part("textBoxInput", inner)
        var error = function() {
            var found = findChild(inner, "textBoxError")
            return found !== null && found.visible ? found.text : ""
        }
        click(part("storeFileCheck", inner))
        compare(error(), "Paste the file first.")
        compare(count("storeImport"), 0)

        input.forceActiveFocus()
        input.text = "https://example.com/publication.json"
        compare(error(), "")
        click(part("storeFileCheck", inner))
        compare(error(), "That is not a developer's file. Paste the whole file, not a link.")

        input.text = publication()
        click(part("storeFileCheck", inner))
        compare(count("storeImport"), 1)
        verify(part("storeFileCheck", inner).busy)
        verify(sheet.busy)
        storeTimer("storeFileSlow").triggered()
        verify(part("storeFileSlowLine", inner).visible)
        compare(part("storeFileSlowLine", inner).text, "Still checking. This can take up to two and a half minutes.")
        verify(apiClient.storeImportArrives(apiClient.sampleImportPreview()) !== 0)
        pass()
        verify(!sheet.busy)
        var preview = part("storeFilePreview", inner)
        verify(preview.visible)
        var p = apiClient.sampleImportPreview()
        compare(part("storeFilePreviewTitle", inner).text, page.text.filePreviewTitle(p))
        compare(part("storeFilePreviewSigned", inner).text, "Signature checked. Not reviewed by anyone yet.")
        verify(part("storeFileInstall", inner).enabled)

        // Its check runs out: said beside the box.
        verify(apiClient.directRunsOut())
        pass()
        compare(page.store.fileState, "expired")
        compare(error(), "This check has run out. Check it again.")
        verify(!part("storeFileInstall", inner).enabled)

        // An edit drops what was checked.
        input.text = publication() + " "
        compare(page.store.fileState, "")
        compare(error(), "")
        click(part("storeFileCheck", inner))
        verify(apiClient.storeRequestFails(["storeImport"], "invalid signed direct reference", undefined,
                                           { status: 400, code: "bad_request" }) !== 0)
        pass()
        compare(error(), "Could not check it. The signature or the file is not right.")

        // Cancel lets go of it and empties the box.
        click(part("storeFileCancel", inner))
        tryVerify(function() { return !sheet.opened })
        compare(input.text, "")
        compare(page.store.fileState, "")
    }

    function test_starting_anew_closes_the_pages_own_sheets() {
        ready()
        click(part("storeFileLink"))
        var sheet = part("storeFileSheet")
        tryVerify(function() { return sheet.opened })
        var input = part("textBoxInput", sheet.contentItem)
        input.forceActiveFocus()
        input.text = publication()
        apiClient.selectProfile("profile-2", "")
        pass()
        tryVerify(function() { return !sheet.opened })
        compare(input.text, "")
    }

    // ---- the keyboard ----

    function test_a_row_that_goes_with_the_keyboard_hands_it_on() {
        ready(searchView("ready", cards(3)))
        var middle = part("storeRow:" + card(1).extension_id)
        middle.forceActiveFocus()
        verify(middle.activeFocus)
        storeTimer("storeSearchClock").triggered()
        verify(apiClient.storeSearchArrives(searchView("ready", [card(0), card(2)])) !== 0)
        pass()
        tryCompare(testCase, "holderNow", "storeRow:" + card(2).extension_id)

        // The last row of its group goes: the one before.
        storeTimer("storeSearchClock").triggered()
        verify(apiClient.storeSearchArrives(searchView("ready", [card(0)])) !== 0)
        pass()
        tryCompare(testCase, "holderNow", "storeRow:" + card(0).extension_id)

        // None is left: the field, which can be typed in.
        storeTimer("storeSearchClock").triggered()
        verify(apiClient.storeSearchArrives(searchView("ready", [])) !== 0)
        pass()
        tryCompare(testCase, "holderNow", "storeSearch")
    }
    property string holderNow: ""
    Connections {
        target: testWindow
        function onActiveFocusItemChanged() { testCase.holderNow = testCase.holderName() }
    }

    function test_tab_goes_through_the_page_in_order() {
        installs.name = "Subtitle Finder"
        installs.state = "working"
        installs.unfinished = true
        installs.lineTone = "busy"
        installs.lineShown = true
        ready(searchView("ready", cards(2), "", "", "page-2"), { filter: { kind: "connector", capability: "", label: "Connectors" } })
        // A later answer adds a row: the store's own order is offered.
        storeTimer("storeSearchClock").triggered()
        verify(apiClient.storeSearchArrives(searchView("ready", cards(3), "", "", "page-2")) !== 0)
        pass()
        verify(page.store.orderLink)
        verify(page.store.moreResultsShown)
        page.forceActiveFocus()
        var want = ["storeSearch", "storeTags", "storeFilterShowAll", "storeStatusButton", "sectionLink"]
        for (var i = 0; i < 3; ++i) {
            want.push("storeRow:" + card(i).extension_id)
            want.push("storeRowButton:" + card(i).extension_id)
        }
        want.push("storeMoreResults")
        want.push("storeFileLink")
        var got = []
        for (var k = 0; k < want.length; ++k) {
            keyClick(Qt.Key_Tab)
            got.push(holderName())
        }
        compare(JSON.stringify(got), JSON.stringify(want))
    }

    // ---- the filter, and the search's parts ----

    function test_the_filter_chip_and_show_all() {
        ready(undefined, { filter: { kind: "", capability: "indexer.registry", label: "Indexer connectors" } }, withLists())
        compare(part("storeFilter").text, "Showing: Indexer connectors")
        compare(part("storeFilterShowAll").text, "Show all")
        // The indexer connector comes from a list of the server's, not with Elixir.
        compare(page.store.elixirCount, 0)
        compare(page.store.listCount, 1)
        verify(findChild(page, "storeRow:elixir.connectors.prowlarr_public_indexers") !== null)
        verify(shown("storeHeader:lists"))
        verify(!shown("storeHeader:elixir"))
        verify(!shown("storeFilterNothing"))
        // The search below is not filtered.
        compare(page.store.otherCount, 3)
        click(part("storeFilterShowAll"))
        verify(!shown("storeFilter"))
        verify(page.store.elixirCount > 1)
        verify(shown("storeHeader:lists"))
        cleanup()

        ready(undefined, { filter: { kind: "connector", capability: "", label: "" } })
        compare(part("storeFilter").text, "Showing: add-ons for this")
        verify(shown("storeFilterNothing"))
        compare(part("storeFilterNothing").text, "Nothing on your server's lists matches this.")
        verify(!shown("storeHeader:elixir"))
        verify(!shown("storeHeader:lists"))
        verify(shown("storeHeader:others"))
    }

    function test_the_field_and_the_tags_ask_the_store() {
        ready()
        var field = part("storeSearch")
        field.takeFocus()
        keyClick(Qt.Key_S)
        keyClick(Qt.Key_U)
        compare(page.store.query, "su")
        keyClick(Qt.Key_Return)
        compare(count("storeSearch"), 2)
        compare(apiClient.lastRequest("storeSearch").body.query.text, "su")
        searchAnswers(searchView("ready", [], "su"))
        compare(page.store.searchState, "nothing")
        verify(shown("storeOthersEmpty"))
        compare(part("storeOthersEmptyText").text, "Nothing found for “su”.")
        var tags = part("storeTags")
        compare(tags.options.length, 5)
        tags.picked(1)
        compare(page.store.tagIndex, 1)
        compare(tags.index, 1)
        compare(count("storeSearch"), 3)
        searchAnswers(searchView("ready", [], "su", "movies"))
        compare(part("storeOthersEmptyText").text, "Nothing found for “su” in movies.")
        // Too long to send: said under the field.
        var many = ""
        for (var i = 0; i < 86; ++i) many += "あ"
        field.text = many
        field.edited(many)
        verify(page.store.tooLong)
        compare(field.error, "That is too long to search for.")
    }

    function test_more_results_and_the_stores_order() {
        ready(searchView("ready", cards(2), "", "", "page-2"))
        verify(shown("storeMoreResults"))
        compare(part("storeMoreResults").text, "More results")
        compare(part("storeHeader:others").link, "")
        storeTimer("storeSearchClock").triggered()
        verify(apiClient.storeSearchArrives(searchView("ready", cards(3), "", "", "page-2")) !== 0)
        pass()
        compare(part("storeHeader:others").link, "Show in the store's order")
        var before = apiClient.requests.length
        part("storeHeader:others").linkClicked()
        compare(apiClient.requests.length, before)
        compare(part("storeHeader:others").link, "")
        click(part("storeMoreResults"))
        compare(apiClient.lastRequest("storeSearch").body.cursor, "page-2")
        // The rows wait, dimmed, for the next page.
        compare(part("storeRow:" + card(0).extension_id).opacity, 0.5)
    }

    function test_names_are_there() {
        ready(undefined, undefined, withLists())
        compare(page.objectName, "communityMarketplaceView")
        compare(page.store.objectName, "storePageStore")
        compare(page.pageTitle, "Add-on store")
        verify(page.seeThrough)
        verify(page.frame === frame)
        verify(page.installs === installs)
        var names = ["storeScroller", "storeSearch", "storeTags", "storeList", "storeHeader:elixir", "storeGroup:elixir",
                     "storeHeader:lists", "storeGroup:lists", "storeHeader:others", "storeGroup:others", "storeNote",
                     "storeFileLink", "storeSheets"]
        for (var i = 0; i < names.length; ++i) {
            verify(findChild(page, names[i]) !== null, names[i])
        }
        compare(part("storeHeader:elixir").title, "From Elixir")
        compare(part("storeHeader:lists").title, "From your lists")
        compare(part("storeHeader:others").title, "From other people")
        compare(part("storeHeader:others").detail, "3")
        compare(part("storeSearch").placeholder, "Search add-ons")
        verify(findChild(page, "storeRowState:" + card(0).extension_id) !== null)
        verify(findChild(page, "storeAboutSheet") === null)
        verify(findChild(page, "storeFileSheet") === null)
    }

    function test_the_store_is_let_go_when_the_page_goes() {
        ready()
        compare(apiClient.marketplaceSearch.query_id, ids().queryId)
        stack.pop(StackView.Immediate)
        wait(0)
        compare(JSON.stringify(apiClient.marketplaceSearch), "{}")
    }

    // ---- what the page says from its own judgement, and the keyboard around the sheets ----

    function calls(name) {
        return apiClient.calls.filter(function(one) { return one.name === name }).length
    }

    function test_the_load_notice_says_an_unreadable_answer_in_the_apps_words() {
        holdCatalog(apiClient.sampleCatalog())
        makePage()
        apiClient.storeSettingsArrive({ nonsense: true })
        pass()
        compare(page.store.state, "failed")
        var said = part("loadNoticeFailed").text
        compare(said, "Could not check the add-on store. The server's answer could not be read.")
        verify(said.indexOf("Marketplace") < 0)
        verify(said.indexOf("The server said") < 0)
    }

    function test_retrying_stands_until_the_next_judgement() {
        var s = apiClient.sampleStoreSettings()
        s.runtime_status = "failed"
        s.runtime.phase = "failed"
        s.runtime.participation = null
        s.participation_applied = false
        s.startup = { configured: true, retry_owner_present: true, retry_after_seconds: null }
        judged(s)
        compare(page.store.state, "connecting")
        compare(page.lineLook.kind, "retrying")
        verify(apiClient.settingsRunOut())
        pass()
        compare(page.store.state, "connecting")
        compare(page.lineLook.kind, "retrying")
        compare(part("storeStatus").text, "The add-on store could not connect yet. It will try again.")
    }

    function test_about_follows_its_row() {
        ready()
        var id = card(0).extension_id
        var about = openAbout(id)
        tryVerify(function() { return about.opened })
        var install = part("storeAboutInstall", about.contentItem)
        verify(install.enabled)
        function lines() {
            var out = []
            for (var i = 0; i < about.about.lines.length; ++i) {
                out.push(about.about.lines[i])
            }
            return out
        }
        // A second on, so the search the store owes itself goes at once.
        testCase.clock += 1000
        verify(apiClient.searchRunsOut())
        pass()
        verify(page.store.dimmed)
        tryVerify(function() { return !install.enabled })
        verify(lines().indexOf("Search again to install it.") >= 0)
        searchAnswers(searchView("ready"))
        verify(!page.store.dimmed)
        tryVerify(function() { return install.enabled })
        verify(lines().indexOf("Search again to install it.") < 0)
        // Its install begins elsewhere: the button shows its steps.
        installs.setRow(id, "installing")
        pass()
        tryCompare(install, "text", "See steps")
    }

    function test_the_page_holds_the_keyboard_while_it_loads() {
        holdCatalog(apiClient.sampleCatalog())
        makePage()
        compare(page.store.state, "loading")
        tryVerify(function() { return page.activeFocus })
        verify(!part("storeSearch").focused)
        verify(apiClient.storeSettingsArrive(apiClient.sampleStoreSettings()) !== 0)
        pass()
        compare(page.store.state, "ready")
        tryVerify(function() { return part("storeSearch").focused })
    }

    // The frame hides a place by hiding its stack: the field lets the keyboard go to the page, so
    // typed letters never go into a hidden field, and takes it back when the page is in sight.
    function test_the_field_lets_the_keyboard_go_when_the_page_goes_out_of_sight() {
        ready()
        var field = part("storeSearch")
        tryVerify(function() { return field.focused })
        stack.visible = false
        wait(0)
        verify(!field.focused, "the hidden field keeps the keyboard: " + holderName())
        compare(holderName(), "communityMarketplaceView")
        keyClick(Qt.Key_A)
        compare(page.store.query, "")
        compare(count("storeSearch"), 1)
        stack.visible = true
        tryVerify(function() { return field.focused })
    }

    function test_install_from_about_or_the_file_leaves_no_keyboard_behind_the_shade() {
        var standIn = createTemporaryObject(standInSheetMaker, host, { parent: host })
        frame.sheet = standIn
        ready()
        var id = card(0).extension_id
        var row = part("storeRow:" + id)
        row.forceActiveFocus()
        keyClick(Qt.Key_Space)
        var about = part("storeAboutSheet")
        tryVerify(function() { return about.opened })
        click(part("storeAboutInstall", about.contentItem))
        compare(frame.installsAsked.length, 1)
        tryVerify(function() { return !about.visible })
        wait(300)
        verify(standIn.activeFocus, "the keyboard stays with the sheet over the page: " + holderName())
        verify(!row.activeFocus)
        standIn.close()
        tryVerify(function() { return !standIn.visible })

        // The same from the developer's file.
        var link = part("storeFileLink")
        link.forceActiveFocus()
        page.store.checkFile(publication())
        verify(apiClient.storeImportArrives(apiClient.sampleImportPreview()) !== 0)
        pass()
        page.openFile()
        var sheet = part("storeFileSheet")
        tryVerify(function() { return sheet.opened })
        click(part("storeFileInstall", sheet.contentItem))
        compare(frame.installsAsked.length, 2)
        tryVerify(function() { return !sheet.visible })
        wait(300)
        verify(standIn.activeFocus, "the keyboard stays with the sheet over the page: " + holderName())
        verify(!link.activeFocus)
    }

    function test_a_file_handed_to_the_install_is_never_cleared_under_it() {
        ready()
        page.store.checkFile(publication())
        verify(apiClient.storeImportArrives(apiClient.sampleImportPreview()) !== 0)
        pass()
        compare(page.store.fileState, "shown")
        page.openFile()
        var sheet = part("storeFileSheet")
        tryVerify(function() { return sheet.opened })
        click(part("storeFileInstall", sheet.contentItem))
        tryVerify(function() { return !sheet.visible })
        compare(frame.installsAsked.length, 1)
        compare(frame.installsAsked[0].kind, "direct")
        installs.kind = "direct"
        installs.state = "choosing"
        installs.unfinished = true

        // Opened again: empty, with nothing to install.
        page.openFile()
        tryVerify(function() { return sheet.opened })
        verify(!part("storeFilePreview", sheet.contentItem).visible)
        verify(!part("storeFileInstall", sheet.contentItem).enabled)
        var cleared = calls("clearMarketplaceDirectReference")
        click(part("storeFileCancel", sheet.contentItem))
        tryVerify(function() { return !sheet.visible })
        compare(calls("clearMarketplaceDirectReference"), cleared)
        verify(Object.keys(apiClient.marketplaceDirectReference).length > 0)

        // Another file is not checked while that install still chooses with the first.
        var previews = calls("previewMarketplaceDirectReference")
        verify(!page.store.checkFile(publication()))
        compare(page.store.fileWords, page.text.oneAtATime)
        compare(calls("previewMarketplaceDirectReference"), previews)
        verify(Object.keys(apiClient.marketplaceDirectReference).length > 0)
    }
}
