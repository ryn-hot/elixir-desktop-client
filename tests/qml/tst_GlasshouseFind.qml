import QtQuick
import QtQuick.Controls
import QtQuick.Window
import QtTest
import Elixir 1.0
import "../../src/qml/glasshouse/find" as Find
import "support" as Support

// The whole Find & Add page of the Glasshouse look, on the real stores, the stand-in client and
// a stand-in frame: what it asks for when it opens and nothing while hidden; the field, the kind
// and "Search in"; the states and their words; the rows, kept and dimmed while a new search is
// out; each row's add in its own request, busy on its own button, its failure under it with
// "Try again"; where new titles come from, changed in place through the Settings store; the sheet
// "Add <title>", built when first asked for; the pages a row opens; the keyboard; and a narrow
// window. The client is used unkindly on purpose: ends come a turn after their answer, the same
// answer twice says nothing, an older search fails after a newer one was sent, another page's
// empty search wipes the shared result, and a sign-out cuts things off mid-request.
TestCase {
    id: testCase
    name: "GlasshouseFind"
    when: windowShown

    Window {
        id: testWindow
        width: 1300; height: 900
        visible: true
        Item { id: host; anchors.fill: parent }
    }

    // What the page reads of the frame: its toasts, a way to another place, and whether the
    // client told of a downloads list in this sign-in (the real frame's mark).
    QtObject {
        id: standInFrame
        property var toasts: []
        property var opened: []
        property bool downloadsHeard: false
        function toast(text, detail, options) {
            toasts = toasts.concat([{ text: text, detail: detail, options: options || ({}) }])
        }
        function open(id) { opened = opened.concat([id]) }
        function lastToast() { return toasts.length > 0 ? toasts[toasts.length - 1] : null }
    }

    // A fresh client, and a stack in the stand-in frame with the page on it.
    Component {
        id: rigMaker
        Item {
            id: rig
            anchors.fill: parent
            property alias client: apiClient
            property alias stack: stack
            Support.FindClient { id: apiClient }
            StackView {
                id: stack
                anchors.fill: parent
                property var frame: standInFrame
                property var detailsPage: detailsStandIn
                property var reviewPage: reviewStandIn
            }
            Component { id: baseMaker; Item { objectName: "basePage" } }
            Component { id: overMaker; Item { objectName: "overPage" } }
            Component {
                id: pageMaker
                Find.FindPage {
                    progressPage: progressStandIn
                    typingPause: 40; slowAfter: 300; searchLimit: 900; loadLimit: 900; askLimit: 900
                }
            }
            Component { id: detailsStandIn; Item { objectName: "detailsStandIn"; property StackView stackView: null; property string mediaId: "" } }
            Component { id: reviewStandIn; Item { objectName: "reviewStandIn"; property StackView stackView: null; property string releaseId: "unset"; property string subscriptionId: "unset" } }
            Component { id: progressStandIn; Item { objectName: "progressStandIn"; property StackView stackView: null; property string focusIntentId: "unset"; property bool justAsked: false } }
            function open() {
                stack.push(baseMaker, {}, StackView.Immediate)
                return stack.push(pageMaker, { stackView: stack }, StackView.Immediate)
            }
            function cover() { return stack.push(overMaker, {}, StackView.Immediate) }
            function uncover() { stack.pop(StackView.Immediate) }
            // The page made by itself, hidden, as a page kept out of sight is.
            function hidden() { return pageMaker.createObject(rig, { visible: false, width: rig.width, height: rig.height }) }
        }
    }

    property var rig: null
    property var client: null
    property var page: null

    function init() {
        standInFrame.toasts = []
        standInFrame.opened = []
        standInFrame.downloadsHeard = false
        rig =createTemporaryObject(rigMaker, host)
        client = rig.client
        page = null
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
    }
    function cleanup() {
        testWindow.width = 1300
    }

    // ---- the server's shapes, as the stores' own tests have them ----

    function provider(id, name, code) {
        return { providerId: id, extensionId: code, instanceId: id + "-i", instanceName: name, capability: "search",
                 implementation: code, healthState: "healthy", mediaTypes: ["tv"], label: name + " (" + code + ")" }
    }
    function tvTargets() {
        return {
            searchProviders: [provider("p-sonarr", "Sonarr", "sonarr"), provider("p-sonarr4k", "Sonarr 4K", "sonarr")],
            managerCandidates: [provider("m-sonarr", "Sonarr", "sonarr")],
            sourceCandidates: [provider("s-torrentio", "Torrentio", "torrentio")],
            defaultManagerProviderId: "m-sonarr", preferredManagerProviderId: null,
            defaultSourceProviderId: "s-torrentio", preferredSourceProviderId: null
        }
    }
    function movieTargets() {
        return {
            searchProviders: [provider("p-radarr", "Radarr", "radarr")],
            managerCandidates: [provider("m-radarr", "Radarr", "radarr")],
            sourceCandidates: [provider("s-torrentio", "Torrentio", "torrentio")],
            defaultManagerProviderId: "m-radarr", preferredManagerProviderId: null,
            defaultSourceProviderId: "s-torrentio", preferredSourceProviderId: null
        }
    }
    function ids(change) {
        return Object.assign({ imdb: null, tmdb: null, tvdb: null, tvdbSeries: null, tvdbMovie: null, anilist: null,
                               anidb: null, mal: null, kitsu: null }, change || ({}))
    }
    function show(title, year, idChange, by, label) {
        return { title: title, type: "series", year: year, externalIds: ids(idChange),
                 description: "When the keeper of the <b>harbour light</b> goes missing on the night of the winter fair.",
                 posterUrl: null, popularityScore: 12.5,
                 sourceProviderIds: by === undefined ? ["p-sonarr"] : by,
                 sourceLabels: label === undefined ? ["Sonarr (sonarr)"] : label }
    }
    function lanternBay() { return show("Lantern Bay", 2020, { imdb: "tt1000001", tmdb: "5001", tvdbSeries: "81189" }) }
    function lanternmaker() {
        return show("The Lanternmaker", 2017, { imdb: "tt1000002", tvdbSeries: "81190" }, ["p-sonarr4k"], ["Sonarr 4K (sonarr)"])
    }
    function lanternWatch() { return show("Lantern Watch", 2016, { tvdbSeries: "81300" }) }
    function lamplight() { return show("Lamplight Lane", 2021, {}, ["p-sonarr4k"], ["Sonarr 4K (sonarr)"]) }
    function tvAnswer(words, results, errors) {
        return { query: words, mediaType: "tv", results: results, providerErrors: errors || [] }
    }
    function preferences(tvManager) {
        var sonarr = provider("m-sonarr", "Sonarr", "sonarr"), radarr = provider("m-radarr", "Radarr", "radarr")
        var torrentio = provider("s-torrentio", "Torrentio", "torrentio")
        return {
            preferences: {
                moviesDefaultManagerProviderId: null, tvDefaultManagerProviderId: tvManager ? tvManager : null,
                animeDefaultManagerProviderId: null,
                moviesDefaultSourceProviderId: "s-torrentio", tvDefaultSourceProviderId: tvManager ? null : "s-torrentio",
                animeDefaultSourceProviderId: "s-torrentio",
                languagePreference: {}, streamHttpEgressPolicy: "auto_http_only"
            },
            moviesManagerCandidates: [radarr], tvManagerCandidates: [sonarr], animeManagerCandidates: [sonarr],
            moviesSourceCandidates: [torrentio], tvSourceCandidates: [torrentio], animeSourceCandidates: [torrentio],
            sourceSuiteProviders: []
        }
    }
    function acquired(id, title) {
        return { created: true, existing: false, expandedTargetCount: 1,
                 targetCounts: { pending: 1, searching: 0, submitted: 0, blocked: 0, imported: 0, excluded: 0, total: 1 },
                 blockers: [], detail: { subscription: { subscriptionId: id, title: title, mediaType: "series",
                                                         requestMode: "monitored" }, targets: [] } }
    }
    function pad(n) { return n < 10 ? "0" + n : String(n) }
    function ep(s, e, title) {
        return { targetKey: "S" + pad(s) + "E" + pad(e), seasonNumber: s, episodeNumber: e, absoluteEpisodeNumber: (s - 1) * 3 + e,
                 title: title, airDate: "2021-03-0" + e, thumbnailUrl: null, overview: null, runtimeMinutes: 45 }
    }
    function preview(change) {
        return Object.assign({
            media: { kind: "series", title: "Lantern Bay", year: 2020,
                     externalIds: { tvdbSeries: "81189", tvdb: "81189", imdb: "tt1000001" }, aliases: [] },
            capabilities: { entireTitle: true, seasons: true, episodeRange: true, selectedEpisodes: true, animeArcs: false },
            seasons: [{ seasonNumber: 1, episodeCount: 3, episodes: [ep(1, 1, "Arrival"), ep(1, 2, "Tide Tables"), ep(1, 3, "Breakwater")] },
                      { seasonNumber: 2, episodeCount: 2, episodes: [ep(2, 1, "Low Water"), ep(2, 2, "Foghorn")] }],
            arcs: [],
            blockers: []
        }, change || ({}))
    }

    // ---- finding things ----

    function findAll(item, name, out) {
        var found = out || []
        if (!item) return found
        if (item.objectName === name) found.push(item)
        var kids = item.children || []
        for (var i = 0; i < kids.length; ++i) findAll(kids[i], name, found)
        return found
    }
    function shownItems(name, under) {
        return findAll(under || testWindow.contentItem, name).filter(function(one) {
            for (var up = one; up !== null; up = up.parent) {
                if (!up.visible) return false
            }
            return true
        })
    }
    function part(name, under) {
        var all = shownItems(name, under || page)
        verify(all.length > 0, "no " + name + " shown")
        return all[0]
    }
    function shown(name, under) { return shownItems(name, under || page).length > 0 }
    function rows() {
        return findAll(page, "resultRow").filter(function(one) { return one.visible })
            .sort(function(a, b) { return a.mapToItem(page, 0, 0).y - b.mapToItem(page, 0, 0).y })
    }
    function rowNamed(title) {
        var all = rows()
        for (var i = 0; i < all.length; ++i) {
            if (all[i].title === title) return all[i]
        }
        return null
    }
    function button(title, id) {
        var row = rowNamed(title)
        verify(row !== null, "no row " + title)
        var all = findAll(row, "resultButton_" + id)
        verify(all.length > 0 && all[0].visible, "no " + id + " on " + title)
        return all[0]
    }
    function hasButton(title, id) {
        var all = findAll(rowNamed(title), "resultButton_" + id)
        return all.length > 0 && all[0].visible
    }
    function click(item) {
        verify(item !== null && item !== undefined)
        reveal(item)
        verify(waitForPolish(testWindow))
        waitForRendering(testWindow.contentItem, 100)
        mouseClick(item)
    }
    // Scrolls the page so that the item is in sight.
    function reveal(item) {
        var scroller = findAll(page, "findScroller")[0]
        if (!scroller) return
        var inside = false
        for (var up = item; up !== null; up = up.parent) {
            if (up === scroller.contentItem) inside = true
        }
        if (!inside) return
        var top = item.mapToItem(scroller.contentItem, 0, 0).y
        if (top < scroller.contentY || top + item.height > scroller.contentY + scroller.height) {
            scroller.contentY = Math.max(0, Math.min(scroller.contentHeight - scroller.height, top - 60))
        }
    }
    function type(words) {
        for (var i = 0; i < words.length; ++i) keyClick(words.charAt(i))
    }
    function finds() { return client.sent("findMedia") }
    function lastFind() { return client.last("findMedia").args }

    // ---- getting the page to a state ----

    // The page opened, its look for movies' add-ons and the record of where titles come from in.
    function opened(record) {
        page = rig.open()
        verify(page !== null)
        client.targetsArrive(movieTargets(), "")
        client.preferencesArrive(record || preferences())
        client.catalogArrives({ installed: [], available: [], core_extensions: [] })
        client.turn()
        verify(waitForPolish(testWindow))
    }
    function kindTab(i) { return findAll(part("findKinds"), "segment")[i] }
    // TV shows chosen with nothing typed, its look answered, then `words` typed and answered.
    function tvResults(results, words, record) {
        opened(record)
        click(kindTab(1))
        compare(lastFind()[0], "")
        compare(lastFind()[1], "series")
        client.targetsArrive(tvTargets(), "")
        client.turn()
        part("findInput").forceActiveFocus()
        type(words || "lantern")
        tryVerify(function() { return finds() === 3 })
        compare(lastFind()[0], words || "lantern")
        verify(client.searchAnswers(tvTargets(), tvAnswer(words || "lantern", results || [lanternBay(), lanternmaker(), lamplight()]),
                                    words || "lantern") !== 0)
        client.turn()
        tryVerify(function() { return rows().length === (results || [1, 2, 3]).length })
    }

    // ---- opening, and nothing asked while hidden ----

    function test_opening_asks_once_and_puts_the_keyboard_in_the_field() {
        page = rig.open()
        compare(page.objectName, "findMediaView")
        compare(page.pageTitle, "Find & Add")
        verify(page.searchPlaceholder === undefined)
        compare(part("findHeadline").text, "Find & Add")
        tryVerify(function() { return part("findInput").activeFocus })
        // One look for which add-ons can search movies, and the record of where titles come from.
        compare(finds(), 1)
        compare(lastFind(), ["", "movie", []])
        verify(client.last("findMedia").ticket !== 0)
        compare(client.sent("fetchManagerPreferences"), 1)
        compare(client.sent("fetchExtensionsCatalog"), 1)
        compare(client.sent("fetchMediaAcquisition"), 0)      // the frame keeps the downloads fresh
        // Nothing typed: the first state.
        compare(part("findStateWords").text, "Find a movie, show or anime by name, then add it. Elixir gets it for you, and you can follow it in Downloads.")
        verify(shown("findEmptyMark"))
        compare(part("findPlaceholder").text, "Search for a movie")
        // The line is not shown before the record is in.
        verify(!shown("findWhere"))
        client.targetsArrive(movieTargets(), "")
        client.preferencesArrive(preferences())
        client.catalogArrives({ installed: [], available: [], core_extensions: [] })
        client.turn()
        compare(part("whereWords").text, "New movies come through Elixir's own sources.")
        compare(part("whereChange").text, "Change…")
        // Movies: one add-on can search, so no "Search in".
        verify(!shown("findSearchIn"))
        // Shown again with nothing typed: who can search and where titles come from are asked
        // for again, once, so a change made elsewhere meanwhile is seen. The list of add-ons is
        // not asked for again.
        rig.cover()
        verify(!page.active)
        rig.uncover()
        verify(page.active)
        compare(finds(), 2)
        compare(lastFind(), ["", "movie", []])
        compare(client.sent("fetchManagerPreferences"), 2)
        compare(client.sent("fetchExtensionsCatalog"), 1)
    }

    // A record that did not come is asked for again when the page comes back, and
    // the line shows once it is in.
    function test_a_record_that_did_not_come_is_asked_for_again_when_shown() {
        page = rig.open()
        client.targetsArrive(movieTargets(), "")
        client.preferencesFail("Connection refused")
        client.catalogArrives({ installed: [], available: [], core_extensions: [] })
        client.turn()
        verify(!shown("findWhere"))
        rig.cover()
        rig.uncover()
        compare(client.sent("fetchManagerPreferences"), 2)
        client.preferencesArrive(preferences())
        client.turn()
        tryVerify(function() { return shown("findWhere") })
        compare(part("whereWords").text, "New movies come through Elixir's own sources.")
    }

    // The keyboard goes to the field on the first showing only; coming back, the
    // control that had it gets it back.
    function test_coming_back_gives_the_keyboard_back_to_the_control_that_had_it() {
        tvResults([lanternBay(), lanternWatch()])
        client.setDownloads({ items: [
            { intentId: "sub-lw", title: "Lantern Watch", year: 2016, mediaType: "series", phase: "downloading",
              progressPercent: 46, etaSeconds: 360, externalIds: { tvdbSeries: "81300" }, actions: [] } ] })
        tryVerify(function() { return hasButton("Lantern Watch", "downloads") })
        var see = button("Lantern Watch", "downloads")
        see.forceActiveFocus(Qt.TabFocusReason)
        verify(see.activeFocus)
        keyClick(Qt.Key_Space)
        compare(rig.stack.currentItem.objectName, "progressStandIn")
        rig.stack.pop(StackView.Immediate)
        verify(page.active)
        wait(50)
        tryVerify(function() { return button("Lantern Watch", "downloads").activeFocus })
        verify(!part("findInput").activeFocus)
    }

    // Escape in the field empties it when it holds words.
    function test_escape_in_the_field_empties_it() {
        opened()
        var input = part("findInput")
        input.forceActiveFocus()
        type("lantern")
        compare(input.text, "lantern")
        keyClick(Qt.Key_Escape)
        compare(input.text, "")
        compare(page.search.query, "")
        compare(part("findStateWords").text, "Find a movie, show or anime by name, then add it. Elixir gets it for you, and you can follow it in Downloads.")
        verify(input.activeFocus)
    }

    // The spinner shows whenever the count line says "Searching", the typing pause too.
    function test_the_spinner_shows_in_the_typing_pause() {
        opened()
        page.typingPause = 5000
        part("findInput").forceActiveFocus()
        type("la")
        compare(finds(), 1)                                   // nothing sent yet: the pause runs
        compare(part("findStateWords").text, "Searching for “la”…")
        verify(shown("findSpinner"))
        keyClick(Qt.Key_Escape)
        verify(!shown("findSpinner"))
    }

    // The downloads the client already holds when the page is made are used at once,
    // once the frame has heard a list in this sign-in.
    function test_downloads_held_before_the_page_opened_are_used() {
        standInFrame.downloadsHeard = true
        client.setDownloads({ items: [
            { intentId: "sub-lb", title: "Lantern Bay", year: 2020, mediaType: "series", phase: "downloading",
              progressPercent: 10, etaSeconds: 600, externalIds: { tvdbSeries: "81189" }, actions: [] } ] })
        tvResults([lanternBay(), lanternmaker()])
        verify(hasButton("Lantern Bay", "downloads"))
        verify(!hasButton("Lantern Bay", "add"))
        compare(findAll(rowNamed("Lantern Bay"), "resultPill")[0].text, "Downloading")
        compare(client.sent("fetchMediaAcquisition"), 0)
    }

    // A list that came while the page was hidden (told before the page was made
    // here, as a page kept out of sight) is taken when it is shown.
    function test_downloads_are_taken_again_when_the_page_is_shown() {
        standInFrame.downloadsHeard = true
        tvResults([lanternBay(), lanternmaker()])
        verify(hasButton("Lantern Bay", "add"))
        rig.cover()
        // The client's copy changes behind the page's back, with no word of it.
        client.keep("mediaAcquisitionItems", [
            { intentId: "sub-lb", title: "Lantern Bay", year: 2020, mediaType: "series", phase: "downloading",
              progressPercent: 10, etaSeconds: 600, externalIds: { tvdbSeries: "81189" }, actions: [] } ])
        rig.uncover()
        tryVerify(function() { return hasButton("Lantern Bay", "downloads") })
    }

    // The list says where a result stands, so it is left alone while no result is on screen:
    // not taken as the page opens, not taken at the frame's looks; taken when results show.
    function test_the_downloads_list_is_left_alone_while_no_result_is_shown() {
        standInFrame.downloadsHeard = true
        var lanternDownload = { intentId: "sub-lb", title: "Lantern Bay", year: 2020, mediaType: "series", phase: "downloading",
                                progressPercent: 10, etaSeconds: 600, externalIds: { tvdbSeries: "81189" }, actions: [] }
        client.setDownloads({ items: [lanternDownload] })
        tvResults([lanternBay(), lanternmaker()])
        compare(page.standingWanted, true)
        compare(page.search.downloads.rows.count, 1, "taken when results came")
        verify(hasButton("Lantern Bay", "downloads"))
        // A look while results are shown is taken as it comes.
        client.setDownloads({ items: [] })
        tryVerify(function() { return hasButton("Lantern Bay", "add") })
        compare(page.search.downloads.rows.count, 0)
        // With the field emptied there is no result on screen: a look is left alone.
        part("findInput").forceActiveFocus()
        keyClick(Qt.Key_Escape)
        tryVerify(function() { return rows().length === 0 })
        compare(page.standingWanted, false)
        client.setDownloads({ items: [lanternDownload], updatedAt: "2" })
        compare(page.search.downloads.rows.count, 0, "a look with no result on screen is not taken")
    }

    // A page shown again with its results takes the list the client holds; hidden, it listens
    // to nothing.
    function test_a_hidden_page_leaves_the_downloads_list_alone() {
        standInFrame.downloadsHeard = true
        var lanternDownload = { intentId: "sub-lb", title: "Lantern Bay", year: 2020, mediaType: "series", phase: "downloading",
                                progressPercent: 10, etaSeconds: 600, externalIds: { tvdbSeries: "81189" }, actions: [] }
        tvResults([lanternBay(), lanternmaker()])
        verify(hasButton("Lantern Bay", "add"))
        rig.cover()
        compare(page.standingWanted, false)
        client.setDownloads({ items: [lanternDownload] })
        compare(page.search.downloads.rows.count, 0)
        rig.uncover()
        tryVerify(function() { return hasButton("Lantern Bay", "downloads") })
    }

    // The client keeps its last list across a sign-out. Until the frame has heard a
    // list in this sign-in, what the client holds is the last session's: the page takes nothing,
    // when made, when made out of sight or when shown again, and waits for the list's own news.
    function test_a_list_held_from_before_a_sign_out_is_not_taken() {
        standInFrame.downloadsHeard = true
        client.setDownloads({ items: [
            { intentId: "sub-lb", title: "Lantern Bay", year: 2020, mediaType: "series", phase: "downloading",
              progressPercent: 10, etaSeconds: 600, externalIds: { tvdbSeries: "81189" }, actions: [] } ] })
        client.signOut()
        standInFrame.downloadsHeard = false                  // as the frame does when the sign-in goes
        client.turn()
        client.authToken = "token-2"
        // A page made out of sight, with no frame to ask, takes nothing either.
        var away = rig.hidden()
        verify(away !== null)
        compare(away.search.downloads.rows.count, 0)
        away.destroy()
        tvResults([lanternBay(), lanternmaker()])
        compare(page.search.downloads.rows.count, 0)
        verify(hasButton("Lantern Bay", "add"))
        verify(!hasButton("Lantern Bay", "downloads"))
        rig.cover()
        rig.uncover()
        wait(50)
        verify(hasButton("Lantern Bay", "add"))
        compare(page.search.downloads.rows.count, 0)
        // This sign-in's first list, told by the client: taken.
        client.setDownloads({ items: [
            { intentId: "sub-lb", title: "Lantern Bay", year: 2020, mediaType: "series", phase: "downloading",
              progressPercent: 20, etaSeconds: 500, externalIds: { tvdbSeries: "81189" }, actions: [] } ] })
        tryVerify(function() { return hasButton("Lantern Bay", "downloads") })
        verify(!hasButton("Lantern Bay", "add"))
    }

    // Every answer is built ten a frame, and the neighbours are worked out once a
    // frame, not once a row.
    function test_every_answer_is_built_ten_a_frame() {
        var first = [], second = []
        for (var i = 0; i < 40; ++i) {
            first.push(show("Lantern " + i, 1980 + i, { tvdbSeries: String(90000 + i) }))
            second.push(show("Beacon " + i, 1980 + i, { tvdbSeries: String(70000 + i) }))
        }
        tvResults(first)
        tryVerify(function() { return findAll(page, "resultRow").length === 40 })
        // The neighbours were worked out far fewer times than there are rows.
        var links = page.links
        part("findInput").forceActiveFocus()
        keyClick(Qt.Key_Return)
        client.searchAnswers(tvTargets(), tvAnswer("lantern", second), "lantern")
        client.turn()
        compare(page.rowCount, 40)
        compare(page.built, page.buildStep)
        var beacons = findAll(page, "resultRow").filter(function(one) { return one.title.indexOf("Beacon") === 0 })
        verify(beacons.length <= page.buildStep, beacons.length + " rows built at once")
        tryVerify(function() {
            return findAll(page, "resultRow").filter(function(one) { return one.title.indexOf("Beacon") === 0 }).length === 40
        })
        wait(50)
        verify(page.links - links <= 12, (page.links - links) + " times for 40 rows")
        // Up and Down still go to the next row.
        button("Beacon 0", "add").forceActiveFocus()
        keyClick(Qt.Key_Down)
        verify(button("Beacon 1", "add").activeFocus)
    }

    function test_nothing_is_asked_while_hidden() {
        page = rig.hidden()
        verify(page !== null)
        verify(!page.active)
        page.setSearchQuery("lantern")
        wait(120)
        compare(client.calls.length, 0)
        compare(findAll(page, "findInput")[0].text, "lantern")
        page.visible = true
        verify(page.active)
        // The search asked for meanwhile goes, once; the record is asked for.
        compare(finds(), 1)
        compare(lastFind()[0], "lantern")
        compare(client.sent("fetchManagerPreferences"), 1)
        wait(120)
        compare(finds(), 1)
        page.destroy()
    }

    function test_a_page_over_this_one_stops_its_asking() {
        tvResults()
        rig.cover()
        page.setSearchQuery("lanterns")
        wait(120)
        compare(finds(), 3)
        rig.uncover()
        compare(finds(), 4)
        compare(lastFind()[0], "lanterns")
    }

    // ---- the field ----

    function test_typing_searches_after_a_pause_and_return_at_once() {
        opened()
        part("findInput").forceActiveFocus()
        type("l")
        compare(part("findStateWords").text, "Keep typing, or press Return to search.")
        wait(120)
        compare(finds(), 1)
        // Return searches at once, even one letter.
        keyClick(Qt.Key_Return)
        compare(finds(), 2)
        compare(lastFind()[0], "l")
        verify(shown("findSpinner"))
        compare(part("findStateWords").text, "Searching for “l”…")
        // Letters typed in the pause make one search of the last words.
        type("ant")
        compare(finds(), 2)
        tryVerify(function() { return finds() === 3 })
        compare(lastFind()[0], "lant")
        wait(120)
        compare(finds(), 3)
        // The clear x: the first state again, nothing asked, the keyboard back in the field.
        click(part("findClear"))
        compare(part("findInput").text, "")
        compare(finds(), 3)
        verify(!shown("findSpinner"))
        compare(part("findStateWords").text, "Find a movie, show or anime by name, then add it. Elixir gets it for you, and you can follow it in Downloads.")
        verify(part("findInput").activeFocus)
        verify(!shown("findClear"))
    }

    function test_rows_say_what_each_result_is_and_stay_dimmed_while_searching_again() {
        tvResults([lanternBay(), lanternmaker(), lamplight()])
        compare(rows().map(function(one) { return one.title }), ["Lantern Bay", "The Lanternmaker", "Lamplight Lane"])
        compare(part("findCount").text, "3 results for “lantern”")
        verify(!shown("findSpinner"))
        var bay = rowNamed("Lantern Bay")
        compare(findAll(bay, "resultSub")[0].text, "TV show  ·  found by Sonarr")
        compare(findAll(rowNamed("The Lanternmaker"), "resultSub")[0].text, "TV show  ·  found by Sonarr 4K")
        compare(findAll(bay, "resultAbout")[0].text, "When the keeper of the harbour light goes missing on the night of the winter fair.")
        compare(button("Lantern Bay", "add").text, "Add show")
        compare(button("Lantern Bay", "choose").text, "Choose episodes…")
        compare(part("findRows").opacity, 1)
        // Another letter: the rows stay, dimmed, until the new answer comes.
        part("findInput").forceActiveFocus()
        type("s")
        tryVerify(function() { return finds() === 4 })
        verify(shown("findSpinner"))
        compare(part("findCount").text, "Searching for “lanterns”…")
        verify(part("findRows").opacity < 1)
        compare(rows().length, 3)
        var kept = rowNamed("Lantern Bay")
        client.searchAnswers(tvTargets(), tvAnswer("lanterns", [lanternBay(), lanternWatch()]), "lanterns")
        verify(part("findRows").opacity < 1)                 // nothing taken before the end
        client.turn()
        tryCompare(part("findRows"), "opacity", 1)
        compare(rows().map(function(one) { return one.title }), ["Lantern Bay", "Lantern Watch"])
        verify(rowNamed("Lantern Bay") === kept)              // kept in place, not built again
        compare(part("findCount").text, "2 results for “lanterns”")
    }

    function test_the_same_answer_twice_still_ends_the_search() {
        tvResults([lanternBay()])
        part("findInput").forceActiveFocus()
        keyClick(Qt.Key_Return)
        compare(finds(), 4)
        verify(shown("findSpinner"))
        // The very answer already held: the client says nothing has changed.
        client.searchAnswers(tvTargets(), tvAnswer("lantern", [lanternBay()]), "lantern")
        client.turn()
        verify(!shown("findSpinner"))
        compare(part("findCount").text, "1 result for “lantern”")
        tryCompare(part("findRows"), "opacity", 1)
    }

    function test_an_older_search_failing_after_a_newer_one_is_not_this_search() {
        tvResults([lanternBay()])
        part("findInput").forceActiveFocus()
        type("s")
        tryVerify(function() { return finds() === 4 })
        var older = client.lastRequestId
        keyClick(Qt.Key_Return)
        compare(finds(), 5)
        client.findFails("Connection refused", older)
        client.turn()
        verify(!shown("findFailed"))
        verify(shown("findSpinner"))
        client.searchAnswers(tvTargets(), tvAnswer("lanterns", [lanternBay(), lanternWatch()]), "lanterns")
        client.turn()
        verify(!shown("findFailed"))
        compare(rows().length, 2)
    }

    function test_another_pages_empty_search_does_not_empty_the_rows() {
        tvResults([lanternBay(), lanternmaker()])
        // Another page learns which add-ons can search: the client's shared result is wiped.
        client.findMedia("", "tv", [])
        client.targetsArrive(tvTargets(), "")
        client.turn()
        compare(client.mediaFindResult.results.length, 0)
        compare(rows().length, 2)
        compare(part("findCount").text, "2 results for “lantern”")
    }

    // ---- the states ----

    function test_a_failed_search_says_so_where_the_results_go_with_try_again() {
        tvResults([lanternBay()])
        part("findInput").forceActiveFocus()
        type("s")
        tryVerify(function() { return finds() === 4 })
        client.findFails("Connection refused", "lanterns")
        client.turn()
        compare(part("findFailedWords").text, "Could not search.")
        compare(part("findFailedReason").text, "The server did not answer.")
        verify(part("findRows").opacity < 1)                 // the rows already shown stay, dimmed
        compare(rows().length, 1)
        verify(!shown("findFailedDetails"))
        click(part("findRetry"))
        compare(finds(), 5)
        compare(lastFind()[0], "lanterns")
        verify(!shown("findFailed"))
        // The server's own sentence waits under "Details".
        client.findFails("Search backend exploded.", "lanterns", { status: 400 })
        client.turn()
        compare(part("findFailedReason").text, "")
        click(part("findFailedDetails"))
        compare(part("findFailedServer").text, "“Search backend exploded”")
    }

    function test_a_slow_search_says_so_and_gives_up() {
        tvResults([lanternBay()])
        part("findInput").forceActiveFocus()
        type("s")
        tryVerify(function() { return finds() === 4 })
        verify(!shown("findSlow"))
        tryVerify(function() { return shown("findSlow") })
        compare(part("findSlow").text, "This can take a while when an add-on is slow.")
        tryVerify(function() { return shown("findFailed") }, 3000)
        compare(part("findFailedWords").text, "Search took too long.")
        verify(!shown("findSlow"))
        verify(!shown("findSpinner"))
        click(part("findRetry"))
        compare(finds(), 5)
    }

    function test_nothing_found_and_one_add_on_that_could_not_search() {
        tvResults([lanternBay()])
        part("findInput").forceActiveFocus()
        keyClick(Qt.Key_Backspace)
        keyClick(Qt.Key_Backspace)
        type("urn")
        tryVerify(function() { return finds() === 4 })
        client.searchAnswers(tvTargets(), tvAnswer("lanteurn", []), "lanteurn")
        client.turn()
        tryVerify(function() { return rows().length === 0 })
        compare(part("findStateWords").text, "Nothing found for “lanteurn”.")
        compare(part("findStateDetail").text, "Check the spelling, or look under Movies or Anime.")
        // One add-on could not search: the orange note, the add-on's words under "Details".
        keyClick(Qt.Key_Return)
        client.searchAnswers(tvTargets(), tvAnswer("lanteurn", [lanternBay()],
                             [{ providerId: "p-sonarr4k", label: "Sonarr 4K (sonarr)", message: "Indexer timed out." }]), "lanteurn")
        client.turn()
        compare(part("findNoteWords").text, "Sonarr 4K could not search. The results below come from the others.")
        verify(!shown("findNoteDetailWords"))
        click(part("findNoteDetails"))
        compare(part("findNoteDetailWords").text, "“Indexer timed out”")
        compare(rows().length, 1)
        verify(!shown("findNoteRetry"))                      // results came: nothing to try again
    }

    // Nothing found while an add-on could not search: no spelling line, the
    // orange note, and "Try again" on it searches again, once.
    function test_nothing_found_while_an_add_on_could_not_search_offers_try_again() {
        tvResults([lanternBay()])
        part("findInput").forceActiveFocus()
        type("s")
        tryVerify(function() { return finds() === 4 })
        client.searchAnswers(tvTargets(), tvAnswer("lanterns", [],
                             [{ providerId: "p-sonarr4k", label: "Sonarr 4K (sonarr)", message: "Indexer timed out." }]), "lanterns")
        client.turn()
        tryVerify(function() { return rows().length === 0 })
        compare(part("findStateWords").text, "Nothing found for “lanterns”.")
        verify(!shown("findStateDetail"))
        compare(part("findNoteWords").text, "Sonarr 4K could not search.")
        click(part("findNoteRetry"))
        compare(finds(), 5)
        compare(lastFind()[0], "lanterns")
        click(part("findNoteRetry"))                         // a second press while it runs does nothing
        compare(finds(), 5)
    }

    // The note is about the words and kind it came with.
    // While a search for other words is out it is not shown, so it never seems to be about the
    // search not yet answered; the note's own search again shows it, with "Try again" busy.
    function test_the_note_s_try_again_is_only_for_its_own_words() {
        tvResults([lanternBay()])
        part("findInput").forceActiveFocus()
        type("s")
        tryVerify(function() { return finds() === 4 })
        client.searchAnswers(tvTargets(), tvAnswer("lanterns", [],
                             [{ providerId: "p-sonarr4k", label: "Sonarr 4K (sonarr)", message: "Indexer timed out." }]), "lanterns")
        client.turn()
        tryVerify(function() { return rows().length === 0 })
        verify(shown("findNoteRetry"))
        verify(!part("findNoteRetry").busy)
        // Other words: their search goes out, and the old note is not shown meanwhile.
        type("x")
        tryVerify(function() { return finds() === 5 })
        compare(lastFind()[0], "lanternsx")
        verify(page.search.searching)
        verify(page.search.noteWords !== "", "the store still holds the old note")
        verify(!shown("findNote"))
        verify(!shown("findNoteRetry"))
        // Back to the note's words: the search out is the note's own, and "Try again" is busy.
        keyClick(Qt.Key_Backspace)
        tryVerify(function() { return finds() === 6 })
        compare(lastFind()[0], "lanterns")
        verify(shown("findNote"))
        compare(part("findNoteWords").text, "Sonarr 4K could not search.")
        verify(shown("findNoteRetry"))
        verify(part("findNoteRetry").busy)
    }

    // Every add-on failed (the red failure, which names them). New words
    // go out: the orange note about the old answer does not come up above their search.
    function test_after_every_add_on_failed_new_words_raise_no_old_note() {
        tvResults([lanternBay()])
        part("findInput").forceActiveFocus()
        type("s")
        tryVerify(function() { return finds() === 4 })
        client.searchAnswers(tvTargets(), tvAnswer("lanterns", [],
                             [{ providerId: "p-sonarr", label: "Sonarr (sonarr)", message: "Indexer timed out." },
                              { providerId: "p-sonarr4k", label: "Sonarr 4K (sonarr)", message: "Indexer timed out." }]), "lanterns")
        client.turn()
        tryVerify(function() { return shown("findFailed") })
        verify(!shown("findNote"), "the failure says it; no note beside it")
        type("x")
        tryVerify(function() { return finds() === 5 })
        verify(page.search.searching)
        verify(!shown("findFailed"))
        verify(page.search.noteWords !== "")
        verify(!shown("findNote"), "no note while the new words' search is out")
        // Their answer comes: the note is about it again.
        client.searchAnswers(tvTargets(), tvAnswer("lanternsx", [lanternBay()],
                             [{ providerId: "p-sonarr4k", label: "Sonarr 4K (sonarr)", message: "Indexer timed out." }]), "lanternsx")
        client.turn()
        tryVerify(function() { return shown("findNote") })
        compare(part("findNoteWords").text, "Sonarr 4K could not search. The results below come from the others.")
    }

    // In a narrow page "Search in" sits on the count line, and stays there after
    // "Nothing found" and after a failure, so a pick that found nothing can be undone.
    function test_search_in_stays_reachable_in_a_narrow_page_after_nothing_or_a_failure() {
        testWindow.width = 1000
        tvResults([lanternBay()])
        verify(page.narrowTop)
        click(part("findSearchIn"))
        click(shownItems("searchInOption")[2])               // Sonarr 4K only
        keyClick(Qt.Key_Escape)
        compare(lastFind(), ["lantern", "series", ["p-sonarr4k"]])
        client.searchAnswers(tvTargets(), tvAnswer("lantern", []), "lantern")
        client.turn()
        tryVerify(function() { return rows().length === 0 })
        compare(part("findStateWords").text, "Nothing found for “lantern”.")
        verify(shown("findSearchIn"))
        compare(part("searchInWords").text, "Search in: Sonarr 4K")
        // A failure: still there.
        part("findInput").forceActiveFocus()
        keyClick(Qt.Key_Return)
        client.findFails("Connection refused", "lantern")
        client.turn()
        tryVerify(function() { return shown("findFailed") })
        verify(shown("findSearchIn"))
        // Back to everywhere.
        click(part("findSearchIn"))
        click(shownItems("searchInOption")[0])
        keyClick(Qt.Key_Escape)
        compare(lastFind(), ["lantern", "series", []])
    }

    // ---- the kind and "Search in" ----

    function test_the_kind_with_words_typed_searches_once_and_search_in_shows_for_more_than_one() {
        opened()
        part("findInput").forceActiveFocus()
        type("lantern")
        tryVerify(function() { return finds() === 2 })
        client.searchAnswers(movieTargets(), { query: "lantern", mediaType: "movies", results: [], providerErrors: [] }, "lantern")
        client.turn()
        verify(!shown("findSearchIn"))
        click(kindTab(1))
        compare(finds(), 3)
        compare(lastFind(), ["lantern", "series", []])
        compare(findAll(page, "findPlaceholder")[0].text, "Search for a TV show")
        wait(120)
        compare(finds(), 3)
        client.searchAnswers(tvTargets(), tvAnswer("lantern", [lanternBay()]), "lantern")
        client.turn()
        verify(shown("findSearchIn"))
        compare(part("searchInWords").text, "Search in: everywhere")
        // Picking an add-on searches again at once, in that add-on only.
        click(part("findSearchIn"))
        var options = shownItems("searchInOption")
        compare(options.map(function(one) { return one.optionText }), ["Everywhere", "Sonarr", "Sonarr 4K"])
        click(options[1])
        compare(finds(), 4)
        compare(lastFind(), ["lantern", "series", ["p-sonarr"]])
        compare(part("searchInWords").text, "Search in: Sonarr")
        keyClick(Qt.Key_Escape)
    }

    // ---- adding from a row ----

    function test_an_add_is_one_request_busy_on_its_own_button() {
        tvResults()
        click(button("Lantern Bay", "add"))
        compare(client.sent("addMediaToAcquisition"), 1)
        var call = client.last("addMediaToAcquisition")
        verify(call.ticket !== 0)
        compare(call.args[0], "series")
        compare(call.args[1], lanternBay())
        compare(call.args[2], { sourceSelectionRoute: "suite:default", sourceSelectionMode: "suite", sourceSuiteId: "default",
                                sourceProviderId: "s-torrentio" })
        var add = button("Lantern Bay", "add")
        compare(add.text, "Adding")
        verify(add.busy)
        verify(!button("Lantern Bay", "choose").enabled)
        // A second press sends nothing; the other rows stay usable.
        click(add)
        compare(client.sent("addMediaToAcquisition"), 1)
        verify(button("The Lanternmaker", "add").enabled)
        verify(!button("The Lanternmaker", "add").busy)
        // The end comes a turn after the answer.
        client.addAnswers(acquired("sub-1", "Lantern Bay"), "Lantern Bay")
        verify(button("Lantern Bay", "add").busy)
        client.turn()
        var row = rowNamed("Lantern Bay")
        tryVerify(function() { return !hasButton("Lantern Bay", "add") })
        compare(findAll(row, "resultPill")[0].text, "Asked for")
        compare(findAll(row, "resultStanding")[0].text, "Added. See Downloads for how it goes.")
        compare(button("Lantern Bay", "downloads").text, "See in Downloads")
        compare(standInFrame.toasts.length, 0)                // the row says it; no notice
    }

    function test_a_failed_add_is_said_under_its_row_and_try_again_sends_the_same() {
        tvResults()
        click(button("Lamplight Lane", "add"))
        var first = client.lastRequest("addToAcquisition").body
        client.addFails("Connection refused", "Lamplight Lane")
        client.turn()
        var row = rowNamed("Lamplight Lane")
        tryCompare(findAll(row, "resultProblem")[0], "text", "Could not add it.")
        compare(findAll(row, "resultProblemReason")[0].text, "The server did not answer.")
        compare(button("Lamplight Lane", "add").text, "Add show")
        click(findAll(row, "resultTryAgain")[0])
        compare(client.sent("addMediaToAcquisition"), 2)
        compare(client.lastRequest("addToAcquisition").body, first)
        verify(button("Lamplight Lane", "add").busy)
        verify(findAll(row, "resultProblem").length === 0 || !findAll(row, "resultProblem")[0].visible)
        client.addAnswers(acquired("sub-9", "Lamplight Lane"), "Lamplight Lane")
        client.turn()
        tryVerify(function() { return hasButton("Lamplight Lane", "downloads") })
    }

    function test_an_add_that_gets_no_answer_is_said_modestly() {
        tvResults()
        click(button("Lantern Bay", "add"))
        tryVerify(function() { return findAll(rowNamed("Lantern Bay"), "resultProblem").length > 0 }, 3000)
        compare(findAll(rowNamed("Lantern Bay"), "resultProblem")[0].text, "No answer came. Check Downloads before you try again.")
        verify(!button("Lantern Bay", "add").busy)
    }

    function test_two_adds_answered_in_one_turn() {
        tvResults()
        click(button("Lantern Bay", "add"))
        click(button("The Lanternmaker", "add"))
        compare(client.sent("addMediaToAcquisition"), 2)
        client.addAnswers(acquired("sub-bay", "Lantern Bay"), "Lantern Bay")
        client.addAnswers(acquired("sub-maker", "The Lanternmaker"), "The Lanternmaker")
        client.turn()
        tryVerify(function() { return hasButton("Lantern Bay", "downloads") && hasButton("The Lanternmaker", "downloads") })
    }

    // ---- where new titles come from ----

    function test_change_opens_the_list_in_place_and_saves_through_settings() {
        tvResults()
        compare(part("whereWords").text, "New TV shows come through Elixir's own sources. “Add show” also gets new episodes as they come out; “Choose episodes…” gets only what you tick.")
        click(part("whereChange"))
        tryVerify(function() { return part("findWhere").listOpen })
        var options = shownItems("menuOption")
        compare(options.map(function(one) { return String(one.modelData) }),
                ["Let Elixir choose (recommended)", "Elixir's own sources", "Sonarr"])
        click(options[2])
        compare(client.sent("updateManagerPreferences"), 1)
        var save = client.last("updateManagerPreferences")
        verify(save.ticket !== 0)
        compare(save.args[1], "m-sonarr")
        compare(save.args[4], "")
        verify(shown("whereBusy"))
        // Nothing more can be picked while it saves.
        tryVerify(function() { return !part("findWhere").listShowing })
        click(part("whereChange"))
        wait(50)
        verify(!part("findWhere").listShowing)
        client.preferencesArrive(preferences("m-sonarr"))
        client.turn()
        tryVerify(function() { return !shown("whereBusy") })
        compare(part("whereWords").text, "New TV shows come through Sonarr. “Add show” hands the show to Sonarr, and cannot be taken back from here.")
    }

    // While the Settings store would turn a save away (another kind's save is out),
    // the line is busy and offers nothing to pick: no pick is dropped without a word.
    function test_the_line_is_busy_while_another_kinds_save_is_out() {
        opened()
        click(part("whereChange"))
        tryVerify(function() { return part("findWhere").listOpen })
        click(shownItems("menuOption")[2])                   // Radarr for movies
        compare(client.sent("updateManagerPreferences"), 1)
        tryVerify(function() { return !part("findWhere").listShowing })
        verify(page.routes.recordBusy)
        click(kindTab(1))
        client.targetsArrive(tvTargets(), "")
        client.turn()
        compare(part("whereWords").text.indexOf("New TV shows come through"), 0)
        verify(part("findWhere").busy)
        verify(shown("whereBusy"))
        click(part("whereChange"))
        wait(50)
        verify(!part("findWhere").listShowing)
        compare(client.sent("updateManagerPreferences"), 1)
        // The movie save answers: TV can be changed.
        client.preferencesArrive(preferences())
        client.turn()
        tryVerify(function() { return !part("findWhere").busy })
        click(part("whereChange"))
        tryVerify(function() { return part("findWhere").listOpen })
        keyClick(Qt.Key_Escape)
    }

    function test_a_failed_save_is_said_under_the_line() {
        tvResults()
        click(part("whereChange"))
        tryVerify(function() { return part("findWhere").listOpen })
        click(shownItems("menuOption")[2])
        client.preferencesFail("Connection refused")
        client.turn()
        tryVerify(function() { return shown("whereError") })
        verify(part("whereError").text.indexOf("Could not save.") === 0)
    }

    function test_no_change_for_someone_who_may_not_change_it() {
        client.capabilities = ["settings_view"]
        tvResults()
        verify(shown("whereWords"))
        verify(!shown("whereChange"))
    }

    function test_an_add_that_cannot_go_anywhere_turns_the_line_orange() {
        tvResults([lanternBay()], "lantern", preferences("m-sonarr"))
        click(button("Lantern Bay", "add"))
        compare(client.sent("addMediaToManager"), 1)
        client.addFails("Multiple managers match this media type.", "Lantern Bay",
                        { status: 409, code: "manager_selection_required", details: { candidates: [] } })
        client.turn()
        tryCompare(part("whereWords"), "text", "Choose how new TV shows are added before adding one.")
        verify(shown("whereMark"))
        verify(!shown("whereChange"))
        compare(findAll(rowNamed("Lantern Bay"), "resultProblemReason")[0].text, "Choose how new TV shows are added before adding one.")
        // The choice in place saves through the Settings store.
        var choose = part("whereChoose")
        click(choose)
        tryVerify(function() { return choose.open })
        click(shownItems("menuOption")[1])
        compare(client.sent("updateManagerPreferences"), 1)
        // Someone who may not choose: the owner has to.
        client.capabilities = ["settings_view"]
        compare(part("whereWords").text, "The owner has to choose how new TV shows are added first.")
        verify(!shown("whereChoose"))
    }

    function test_nothing_can_add_offers_add_ons() {
        opened({ preferences: { languagePreference: {} }, moviesManagerCandidates: [], tvManagerCandidates: [],
                 animeManagerCandidates: [], moviesSourceCandidates: [], tvSourceCandidates: [], animeSourceCandidates: [],
                 sourceSuiteProviders: [] })
        part("findInput").forceActiveFocus()
        type("hill")
        tryVerify(function() { return finds() === 2 })
        client.searchAnswers({ searchProviders: [provider("p-radarr", "Radarr", "radarr")], managerCandidates: [],
                               sourceCandidates: [], defaultManagerProviderId: null, defaultSourceProviderId: null },
                             { query: "hill", mediaType: "movies", providerErrors: [],
                               results: [{ title: "Lantern Hill", type: "movie", year: 2022, externalIds: ids({ imdb: "tt2022" }),
                                           sourceProviderIds: ["p-radarr"], sourceLabels: ["Radarr (radarr)"] }] }, "hill")
        client.turn()
        tryCompare(part("whereWords"), "text", "Nothing can add movies yet.")
        verify(!button("Lantern Hill", "add").enabled)
        click(part("whereAddOns"))
        compare(standInFrame.opened, ["extensions"])
    }

    // The record of where titles come from failed to load and nothing is out. The
    // line waits for nothing, so it is not busy; "Open Add-ons" works; "Choose…" asks for the
    // record again, is busy while that load is out, and offers the choice once it is in.
    function test_a_record_that_failed_holds_nothing_and_choose_asks_for_it_again() {
        page = rig.open()
        client.targetsArrive(movieTargets(), "")
        client.preferencesFail("Connection refused")
        client.catalogArrives({ installed: [], available: [], core_extensions: [] })
        client.turn()
        verify(!page.routes.loaded)
        compare(page.routes.loadTicket, 0)
        verify(waitForPolish(testWindow))
        tryVerify(function() { return part("findInput").activeFocus })
        // A movie look with nothing that can add them.
        type("hill")
        tryVerify(function() { return finds() === 2 })
        compare(lastFind()[0], "hill")
        var hill = { query: "hill", mediaType: "movies", providerErrors: [],
                     results: [{ title: "Lantern Hill", type: "movie", year: 2022, externalIds: ids({ imdb: "tt2022" }),
                                 sourceProviderIds: ["p-radarr"], sourceLabels: ["Radarr (radarr)"] }] }
        client.searchAnswers({ searchProviders: [provider("p-radarr", "Radarr", "radarr")], managerCandidates: [],
                               sourceCandidates: [], defaultManagerProviderId: null, defaultSourceProviderId: null }, hill, "hill")
        client.turn()
        tryVerify(function() { return shown("whereWords") && part("whereWords").text === "Nothing can add movies yet." })
        verify(!part("findWhere").busy)
        verify(!shown("whereBusy"))
        click(part("whereAddOns"))
        compare(standInFrame.opened, ["extensions"])
        compare(client.sent("fetchManagerPreferences"), 1)
        // Two add-ons could add them and none is chosen: "Choose…".
        keyClick(Qt.Key_Return)
        tryVerify(function() { return finds() === 3 })
        var radarr = provider("m-radarr", "Radarr", "radarr"), radarr4k = provider("m-radarr4k", "Radarr 4K", "radarr")
        client.searchAnswers({ searchProviders: [provider("p-radarr", "Radarr", "radarr")], managerCandidates: [radarr, radarr4k],
                               sourceCandidates: [], defaultManagerProviderId: null, defaultSourceProviderId: null }, hill, "hill")
        client.turn()
        tryCompare(part("whereWords"), "text", "Choose how new movies are added before adding one.")
        verify(!part("findWhere").busy)
        verify(!shown("whereBusy"))
        verify(!shown("whereChoose"))
        click(part("whereChooseAsk"))
        compare(client.sent("fetchManagerPreferences"), 2)
        compare(client.sent("updateManagerPreferences"), 0)
        verify(part("findWhere").busy)
        verify(shown("whereBusy"))
        verify(part("whereChoose").busy)
        // A second press while it is out asks nothing more.
        click(part("whereChoose"))
        compare(client.sent("fetchManagerPreferences"), 2)
        client.preferencesArrive({ preferences: { languagePreference: {} }, moviesManagerCandidates: [radarr, radarr4k],
                                   tvManagerCandidates: [], animeManagerCandidates: [], moviesSourceCandidates: [],
                                   tvSourceCandidates: [], animeSourceCandidates: [], sourceSuiteProviders: [] })
        client.turn()
        tryVerify(function() { return !part("findWhere").busy })
        verify(!shown("whereBusy"))
        var choose = part("whereChoose")
        click(choose)
        tryVerify(function() { return choose.open })
        var options = shownItems("menuOption")
        compare(options.map(function(one) { return String(one.modelData) }), ["Radarr", "Radarr 4K"])
        click(options[0])
        compare(client.sent("updateManagerPreferences"), 1)
        compare(client.last("updateManagerPreferences").args[0], "m-radarr")
    }

    // ---- the sheet "Add <title>" ----

    function test_choose_episodes_opens_the_sheet_built_when_first_asked_for() {
        tvResults()
        verify(page.addSheet === null)                        // not built before it is asked for
        compare(client.sent("fetchFindMediaScopePreview"), 0)
        click(button("Lantern Bay", "choose"))
        tryVerify(function() { return page.addSheet !== null && page.addSheet.opened })
        var sheet = page.addSheet
        compare(findAll(sheet.contentItem, "sheetTitle")[0].text, "Add Lantern Bay")
        compare(client.sent("fetchFindMediaScopePreview"), 1)
        var asked = client.last("fetchFindMediaScopePreview").args
        compare(asked[0], "series")
        compare(asked[1], lanternBay())
        compare(asked[2], "s-torrentio")
        client.previewArrives(preview(), "Lantern Bay")
        client.turn()
        tryCompare(sheet, "phase", "ready")
        var confirm = findAll(sheet.contentItem, "addConfirm")[0]
        compare(confirm.text, page.scope.buttonWords)
        verify(confirm.text.indexOf("Add ") === 0)
        waitForRendering(sheet.contentItem, 100)
        mouseClick(confirm)
        compare(client.sent("addScopedMediaFromFind"), 1)
        verify(confirm.busy)
        client.addAnswers({ accepted: true, subscriptionId: "sub-sheet", requestMode: "one_shot", requestOrigin: "find_media",
                            requestScope: "entire_title", targetCount: 5, status: "queued" }, "Lantern Bay")
        client.turn()
        tryVerify(function() { return !sheet.visible })
        // The notice, and the row takes the add's id.
        verify(standInFrame.lastToast() !== null)
        verify(standInFrame.lastToast().text.indexOf("Asked for") === 0)
        verify(standInFrame.lastToast().text.indexOf("Lantern Bay") > 0)
        tryVerify(function() { return hasButton("Lantern Bay", "downloads") })
        compare(findAll(rowNamed("Lantern Bay"), "resultPill")[0].text, "Asked for")
        // "Choose episodes…" stays on a show that has been asked for.
        verify(hasButton("Lantern Bay", "choose"))
        // Opened again: the same sheet, one more list asked for.
        click(button("The Lanternmaker", "choose"))
        tryVerify(function() { return sheet.opened })
        verify(page.addSheet === sheet)
        compare(client.sent("fetchFindMediaScopePreview"), 2)
    }

    function test_the_sheet_sends_the_person_to_settings_or_add_ons() {
        tvResults()
        click(button("Lantern Bay", "choose"))
        tryVerify(function() { return page.addSheet !== null && page.addSheet.opened })
        var sheet = page.addSheet
        client.previewArrives(preview({ blockers: [{ code: "missing_metadata_credentials", message: "TVDB key missing." }] }), "Lantern Bay")
        client.turn()
        tryCompare(sheet, "phase", "blocked")
        var action = findAll(sheet.contentItem, "addBlockedAction")[0]
        compare(action.text, "Open Settings")
        waitForRendering(sheet.contentItem, 100)
        mouseClick(action)
        tryVerify(function() { return !sheet.visible })
        compare(standInFrame.opened, ["settings"])
        click(button("Lantern Bay", "choose"))
        tryVerify(function() { return sheet.opened })
        client.previewArrives(preview({ blockers: [{ code: "missing_provider", message: "No provider." }] }), "Lantern Bay")
        client.turn()
        tryCompare(sheet, "phase", "blocked")
        waitForRendering(sheet.contentItem, 100)
        mouseClick(findAll(sheet.contentItem, "addBlockedAction")[0])
        tryVerify(function() { return !sheet.visible })
        compare(standInFrame.opened, ["settings", "extensions"])
    }

    // ---- what an asked-for row opens ----

    function test_asked_for_rows_open_downloads_the_review_and_the_title() {
        tvResults([lanternBay(), lanternWatch(), lanternmaker()])
        client.setDownloads({ items: [
            { intentId: "sub-lw", title: "Lantern Watch", year: 2016, mediaType: "series", phase: "downloading",
              progressPercent: 46, etaSeconds: 360, externalIds: { tvdbSeries: "81300" }, actions: [] },
            { intentId: "sub-lm", title: "The Lanternmaker", year: 2017, mediaType: "series", phase: "review_required",
              headline: "Elixir could not tell which episode this is.",
              actions: [{ id: "open_review", label: "Review", releaseId: "rel-1", subscriptionId: "sub-lm" }] },
            { intentId: "sub-lb", title: "Lantern Bay", year: 2020, mediaType: "series", phase: "completed", mediaItemId: "media-9",
              externalIds: { imdb: "tt1000001" } } ] })
        tryVerify(function() { return hasButton("Lantern Watch", "downloads") })
        compare(findAll(rowNamed("Lantern Watch"), "resultPill")[0].text, "Downloading")
        compare(findAll(rowNamed("Lantern Watch"), "resultStanding")[0].text, "46% · 6 min left")
        var stack = rig.stack
        click(button("Lantern Watch", "downloads"))
        compare(stack.currentItem.objectName, "progressStandIn")
        compare(stack.currentItem.focusIntentId, "sub-lw")
        verify(stack.currentItem.stackView === stack)
        stack.pop(StackView.Immediate)
        click(button("The Lanternmaker", "review"))
        compare(stack.currentItem.objectName, "reviewStandIn")
        compare(stack.currentItem.releaseId, "rel-1")
        compare(stack.currentItem.subscriptionId, "sub-lm")
        stack.pop(StackView.Immediate)
        click(button("Lantern Bay", "open"))
        compare(stack.currentItem.objectName, "detailsStandIn")
        compare(stack.currentItem.mediaId, "media-9")
        stack.pop(StackView.Immediate)
        // Nothing of the downloads list was asked for by the page.
        compare(client.sent("fetchMediaAcquisition"), 0)
        // A download the list holds is not one that was just asked for.
        click(button("Lantern Watch", "downloads"))
        compare(stack.currentItem.justAsked, false)
        stack.pop(StackView.Immediate)
    }

    // "See in Downloads" on a row just added, before the list holds it, tells Downloads
    // so, at the add's own id.
    function test_see_in_downloads_just_after_an_add_says_it_was_just_asked_for() {
        tvResults()
        click(button("Lantern Bay", "add"))
        client.addAnswers(acquired("sub-1", "Lantern Bay"), "Lantern Bay")
        client.turn()
        tryVerify(function() { return hasButton("Lantern Bay", "downloads") })
        click(button("Lantern Bay", "downloads"))
        var stack = rig.stack
        compare(stack.currentItem.objectName, "progressStandIn")
        compare(stack.currentItem.focusIntentId, "sub-1")
        compare(stack.currentItem.justAsked, true)
        stack.pop(StackView.Immediate)
    }

    // An add whose answer could not be tied to the row keeps no id: Downloads opens
    // with no download named.
    function test_see_in_downloads_with_no_id_names_no_download() {
        tvResults()
        click(button("Lantern Bay", "add"))
        client.addAnswers(acquired("sub-x", "Somebody Else"), "Lantern Bay")
        client.turn()
        tryVerify(function() { return hasButton("Lantern Bay", "downloads") })
        compare(page.search.rowOf(rowNamed("Lantern Bay").rowKey).downloadId, "")
        click(button("Lantern Bay", "downloads"))
        var stack = rig.stack
        compare(stack.currentItem.objectName, "progressStandIn")
        compare(stack.currentItem.focusIntentId, "unset")      // not handed in at all
        compare(stack.currentItem.justAsked, false)
        stack.pop(StackView.Immediate)
    }

    // ---- a sign-out mid-request ----

    function test_a_sign_out_mid_add_says_nothing_and_drops_everything() {
        tvResults()
        click(button("Lantern Bay", "add"))
        client.signOut()
        verify(!page.active)
        tryVerify(function() { return rows().length === 0 })
        compare(part("findInput", page).text, "")
        client.turn()
        compare(client.addAnswers(acquired("sub-1", "Lantern Bay"), "Lantern Bay"), 0)
        client.turn()
        compare(standInFrame.toasts.length, 0)
        compare(rows().length, 0)
        verify(!shown("findFailed"))
        // Signed in again: the record of where titles come from is asked for again.
        var loads = client.sent("fetchManagerPreferences")
        client.authToken = "token-2"
        verify(page.active)
        compare(client.sent("fetchManagerPreferences"), loads + 1)
    }

    function test_a_sign_out_mid_sheet_closes_it_and_says_nothing() {
        tvResults()
        click(button("Lantern Bay", "choose"))
        tryVerify(function() { return page.addSheet !== null && page.addSheet.opened })
        client.signOut()
        tryVerify(function() { return !page.addSheet.visible })
        client.turn()
        compare(standInFrame.toasts.length, 0)
    }

    // ---- the keyboard ----

    function test_the_keyboard() {
        tvResults()
        // The page links each row to its neighbours on a later frame: wait for the first two.
        tryVerify(function() {
            var first = page.rowAt(0), second = page.rowAt(1)
            return first !== null && second !== null && first.below === second && second.above === first
        })
        var input = part("findInput")
        input.forceActiveFocus()
        // Down from the field goes to the first row; Up and Down move between rows.
        keyClick(Qt.Key_Down)
        verify(button("Lantern Bay", "add").activeFocus)
        keyClick(Qt.Key_Down)
        verify(button("The Lanternmaker", "add").activeFocus)
        keyClick(Qt.Key_Up)
        verify(button("Lantern Bay", "add").activeFocus)
        keyClick(Qt.Key_Up)
        verify(input.activeFocus)
        // Tab: the field, the kind, "Search in", then each row's buttons.
        keyClick(Qt.Key_Tab)
        verify(part("findKinds").activeFocus)
        keyClick(Qt.Key_Right)
        compare(finds(), 4)
        compare(lastFind()[1], "anime")
        // Anime's add-ons are not known yet, so "Search in" is not shown and not a stop.
        verify(!shown("findSearchIn"))
        keyClick(Qt.Key_Tab)
        verify(button("Lantern Bay", "choose").activeFocus)
        keyClick(Qt.Key_Tab)
        verify(button("Lantern Bay", "add").activeFocus)
        // Space presses the button that has the keyboard: one add.
        keyClick(Qt.Key_Space)
        compare(client.sent("addMediaToAcquisition"), 1)
        verify(button("Lantern Bay", "add").activeFocus)      // the busy button keeps the keyboard
        keyClick(Qt.Key_Space)
        compare(client.sent("addMediaToAcquisition"), 1)
    }

    // ---- a narrow window ----

    function test_a_narrow_window() {
        testWindow.width = 768
        tvResults()
        var row = rowNamed("Lantern Bay")
        verify(!row.wide)
        verify(row.x + row.width <= page.width)
        // "Search in" moves to the end of the count line.
        var searchIn = part("findSearchIn")
        var count = part("findCount")
        verify(Math.abs(searchIn.mapToItem(page, 0, searchIn.height / 2).y - count.mapToItem(page, 0, count.height / 2).y) < 4)
        // It ends where the rows end, not past them.
        var group = part("findRows")
        verify(searchIn.mapToItem(page, searchIn.width, 0).x <= group.mapToItem(page, group.width, 0).x,
               searchIn.mapToItem(page, searchIn.width, 0).x + " past " + group.mapToItem(page, group.width, 0).x)
        var field = part("findField")
        var kinds = part("findKinds")
        verify(field.mapToItem(page, 0, 0).x + field.width <= kinds.mapToItem(page, 0, 0).x)
        verify(kinds.mapToItem(page, 0, 0).x + kinds.width <= page.width - 16)
    }
}
