import QtQuick
import QtQuick.Window
import QtTest
import Elixir 1.0
import "../../src/qml/glasshouse/find" as Find
import "support" as Support

// The sheet "Add <title>" on the real ScopeStore and the stand-in client: it opens and closes
// with the store, shows each state with its words (loading, could not load, cannot be added,
// nothing to add, ready), shows the person's choices as the store holds them and only asks the
// store to change them, and sends the add as one request in the blue button's own Ask: busy on
// that button, the sheet held open while it is out, a failure said under the summary with "Try
// again". The client is used unkindly on purpose: ends come a turn after their answer, the same
// add is answered twice, an older failure arrives after a newer request, the list is emptied
// before every request, and a sign-out cuts things off mid-request.
TestCase {
    id: testCase
    name: "GlasshouseScope"
    when: windowShown

    Window {
        id: testWindow
        width: 1280; height: 900
        visible: true
        Item { id: host; anchors.fill: parent }
    }

    // A fresh client, the store and the sheet, as the page holds them.
    Component {
        id: rigMaker
        Item {
            anchors.fill: parent
            property alias client: apiClient
            property alias store: scope
            property alias sheet: sheet
            property alias later: laterSheet
            Support.FindClient { id: apiClient }
            Find.ScopeStore { id: scope; active: true; loadLimit: 400 }
            Find.AddSheet { id: sheet; store: scope; askLimit: 600 }
            // A sheet built only when first asked for, as the page builds it.
            Loader {
                id: laterSheet
                active: false
                sourceComponent: Find.AddSheet { store: scope; askLimit: 600 }
            }
        }
    }

    property var rig: null
    property var client: null
    property var store: null
    property var sheet: null

    SignalSpy { id: addedSpy; signalName: "added" }
    SignalSpy { id: settingsSpy; signalName: "settingsWanted" }
    SignalSpy { id: addOnsSpy; signalName: "addOnsWanted" }

    function init() {
        rig = createTemporaryObject(rigMaker, host)
        client = rig.client
        store = rig.store
        sheet = rig.sheet
        addedSpy.clear()
        addedSpy.target = store
        settingsSpy.clear()
        settingsSpy.target = sheet
        addOnsSpy.clear()
        addOnsSpy.target = sheet
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
    }
    function cleanup() {
        testWindow.height = 900
    }

    // ---- the shapes, as the store's own test has them ----

    function lantern() {
        return { title: "Lantern Bay", year: 2020, kind: "series", overview: "A harbour town keeps its lighthouse.",
                 externalIds: { tvdbSeries: "81189", imdb: "tt0903747" }, providerId: "sonarr-1" }
    }
    function sources() {
        return [{ id: "src-1", label: "Torrentio (torrentio)" }, { id: "src-2", label: "Comet" }]
    }
    function pad(n) { return n < 10 ? "0" + n : String(n) }
    function ep(s, e, abs, title, air) {
        return { targetKey: "S" + pad(s) + "E" + pad(e), seasonNumber: s, episodeNumber: e, absoluteEpisodeNumber: abs,
                 title: title, airDate: air, thumbnailUrl: null, overview: null, runtimeMinutes: 45 }
    }
    function seasonOne() {
        return { seasonNumber: 1, episodeCount: 3, episodes: [
            ep(1, 1, 1, "Arrival", "2020-03-01"), ep(1, 2, 2, "Tide Tables", "2020-03-08"), ep(1, 3, 3, "Breakwater", "2020-03-15")] }
    }
    function seasonTwo() {
        var names = ["Low Water", "The Keeper's Log", "Foghorn", "Night Ferry", "Salt Lines", "The Light Goes Out",
                     "Harbour Fair", "Last Lamp"]
        var days = ["2021-03-04", "2021-03-11", "2021-03-18", "2021-03-25", "2021-04-01", "2021-04-08", "2021-04-15", "2021-04-22"]
        var episodes = []
        for (var i = 0; i < names.length; ++i) {
            episodes.push(ep(2, i + 1, i + 4, names[i], days[i]))
        }
        return { seasonNumber: 2, episodeCount: 8, episodes: episodes }
    }
    function seasonThree() {
        return { seasonNumber: 3, episodeCount: 2, episodes: [ep(3, 1, 12, "New Light", "2022-05-01"), ep(3, 2, 13, null, null)] }
    }
    function preview(change) {
        return Object.assign({
            media: { kind: "series", title: "Lantern Bay", year: 2020,
                     externalIds: { tvdbSeries: "81189", tvdb: "81189", imdb: "tt0903747" }, aliases: [] },
            capabilities: { entireTitle: true, seasons: true, episodeRange: true, selectedEpisodes: true, animeArcs: false },
            seasons: [seasonOne(), seasonTwo(), seasonThree()],
            arcs: [],
            blockers: []
        }, change || ({}))
    }
    function moonlit() {
        return { title: "Moonlit Relay", year: 2023, kind: "anime", externalIds: { anilist: "153288" } }
    }
    function animePreview() {
        var episodes = []
        for (var i = 1; i <= 24; ++i) {
            episodes.push(ep(1, i, i, "Leg " + i, "2023-01-" + pad(Math.min(28, i))))
        }
        return {
            media: { kind: "anime", title: "Moonlit Relay", year: 2023, externalIds: { anilist: "153288" }, aliases: [] },
            capabilities: { entireTitle: true, seasons: true, episodeRange: true, selectedEpisodes: true, animeArcs: false },
            seasons: [{ seasonNumber: 1, episodeCount: 24, episodes: episodes }],
            arcs: [],
            blockers: []
        }
    }
    function scopedAnswer(id) {
        return { accepted: true, subscriptionId: id || "sub-1", requestMode: "one_shot", requestOrigin: "find_media",
                 requestScope: "season", targetCount: 8, status: "queued" }
    }

    // ---- making and finding things ----

    function findAll(item, name, out) {
        var found = out || []
        if (!item) return found
        if (item.objectName === name) found.push(item)
        for (var i = 0; i < item.children.length; ++i) findAll(item.children[i], name, found)
        return found
    }
    function find(item, name) {
        var all = findAll(item, name)
        return all.length > 0 ? all[0] : null
    }
    function part(name) {
        var found = find(sheet.contentItem, name)
        verify(found !== null, "no " + name)
        return found
    }
    function shown(name) {
        var found = find(sheet.contentItem, name)
        if (found === null) return false
        for (var up = found; up !== null && up !== sheet.contentItem; up = up.parent) {
            if (!up.visible) return false
        }
        return true
    }
    // A click once the window has laid out what it shows; the part is scrolled into the
    // sheet's body first when it lies below what is in sight.
    function click(item) {
        verify(item !== null && item !== undefined)
        reveal(item)
        verify(waitForPolish(testWindow))
        waitForRendering(sheet.contentItem)
        mouseClick(item)
    }
    function reveal(item) {
        var body = find(sheet.contentItem, "sheetBody")
        if (body === null) return
        var inside = false
        for (var up = item; up !== null; up = up.parent) {
            if (up === body.contentItem) inside = true
        }
        if (!inside) return
        var top = item.mapToItem(body.contentItem, 0, 0).y
        if (top < body.contentY || top + item.height > body.contentY + body.height) {
            body.contentY = Math.max(0, Math.min(body.contentHeight - body.height, top - 40))
        }
    }
    function choiceRow(id) {
        var rows = findAll(part("addChoices"), "choiceRow")
        for (var i = 0; i < rows.length; ++i) {
            if (rows[i].choiceId === id) return rows[i]
        }
        return null
    }
    function tickRow(key) {
        var rows = findAll(part("addEpisodes"), "episodeTickRow")
        for (var i = 0; i < rows.length; ++i) {
            if (rows[i].rowKey === key) return rows[i]
        }
        return null
    }
    function seasonSegment(i) {
        return findAll(part("addSeasons"), "segment")[i]
    }
    function previews() { return client.sentTo("/api/v1/find-media/scope-preview") }
    function adds() { return client.sentTo("/api/v1/find-media/scoped-add") }
    function requestsOf(kind) {
        return client.requests.filter(function(one) { return one.kind === kind })
    }

    function openLantern() {
        store.open("series", lantern(), "src-1", sources(), "tv:81189")
        tryCompare(sheet, "opened", true)
    }
    function readyLantern(answer) {
        openLantern()
        client.previewArrives(answer || preview())
        client.turn()
        compare(store.phase, "ready")
        waitForRendering(sheet.contentItem)
    }
    function openSome() {
        readyLantern()
        click(choiceRow("some"))
        compare(store.how, "some")
        waitForRendering(sheet.contentItem)
    }
    function pressAdd() {
        var add = part("addConfirm")
        verify(add.enabled)
        click(add)
    }

    // ---- opening, and the states before the list is in ----

    function test_it_opens_with_the_store_and_says_it_is_loading() {
        verify(!sheet.opened)
        openLantern()
        compare(previews(), 1, "the store asks once; the sheet asks nothing itself")
        compare(sheet.title, "Add Lantern Bay")
        compare(sheet.subtitle, "TV show  ·  2020")
        compare(sheet.width, 600)
        verify(shown("addLoading"))
        compare(part("addLoadingWords").text, "Loading the episodes…")
        verify(!shown("addChoices"))
        compare(part("addCancel").text, "Cancel")
        verify(part("addCancel").enabled)
        var add = part("addConfirm")
        verify(shown("addConfirm"))
        compare(add.text, "Add")
        verify(!add.enabled, "the button waits until the episodes are in")

        client.previewArrives(preview())
        verify(shown("addLoading"), "nothing is taken before the store's ticket ends")
        client.turn()
        verify(!shown("addLoading"))
        verify(shown("addChoices"))
        compare(previews(), 1)
    }

    function test_a_sheet_built_later_opens_for_a_store_already_open() {
        store.open("series", lantern(), "src-1", sources(), "tv:81189")
        tryCompare(sheet, "opened", true)
        store.close()
        tryCompare(sheet, "visible", false)
        store.open("series", lantern(), "src-1", sources(), "tv:81189")
        tryCompare(sheet, "opened", true)
        store.close()
        tryCompare(sheet, "visible", false)
        // A second sheet, made only now, while the store is open: it shows itself.
        store.open("series", lantern(), "src-1", sources(), "tv:81189")
        tryCompare(sheet, "opened", true)
        var sent = previews()
        rig.later.active = true
        var later = rig.later.item
        verify(later !== null)
        tryCompare(later, "opened", true)
        compare(previews(), sent, "building the sheet asks nothing")
        store.close()
        tryCompare(later, "visible", false)
    }

    function test_nothing_is_asked_while_hidden() {
        store.active = false
        store.open("series", lantern(), "src-1", sources(), "tv:81189")
        tryCompare(sheet, "opened", true)
        compare(previews(), 0)
        verify(shown("addLoading"))
        store.active = true
        compare(previews(), 1)
    }

    function test_the_list_could_not_be_loaded_and_try_again() {
        openLantern()
        client.previewFails("Connection timed out", undefined, { status: 0 })
        client.turn()
        verify(shown("addLoadFailed"))
        compare(part("addLoadFailedWords").text, "Could not load the episodes.")
        compare(part("addLoadReason").text, "The server did not answer.")
        verify(!shown("addConfirm"), "only Cancel, as drawn")
        verify(part("addCancel").enabled)
        var again = part("addLoadRetry")
        compare(again.text, "Try again")
        click(again)
        compare(previews(), 2)
        verify(shown("addLoading"))
        client.previewArrives(preview())
        client.turn()
        verify(shown("addChoices"))
    }

    function test_a_list_that_never_comes_is_given_up() {
        openLantern()
        tryVerify(function() { return shown("addLoadFailed") }, 3000)
        compare(part("addLoadReason").text, "The server did not answer.")
    }

    function test_a_reason_it_cannot_be_added_with_open_settings() {
        openLantern()
        client.previewArrives(preview({ blockers: [{ code: "missing_metadata_credentials", message: "TMDB key missing" }] }))
        client.turn()
        verify(shown("addBlocked"))
        compare(part("addBlockedWords").text, "Elixir needs its TV listings key to list episodes.")
        compare(part("addBlockedAction").text, "Open Settings")
        verify(!shown("addConfirm"))
        verify(!shown("addChoices"))
        click(part("addBlockedAction"))
        compare(settingsSpy.count, 1)
        compare(addOnsSpy.count, 0)
        verify(!store.opened, "the sheet closes through the store")
        tryCompare(sheet, "visible", false)
    }

    function test_nothing_can_download_episodes_opens_add_ons() {
        openLantern()
        client.previewArrives(preview({ blockers: [{ code: "source_provider_unavailable" }] }))
        client.turn()
        compare(part("addBlockedWords").text, "Nothing can download episodes yet.")
        compare(part("addBlockedAction").text, "Open Add-ons")
        click(part("addBlockedAction"))
        compare(addOnsSpy.count, 1)
        compare(settingsSpy.count, 0)
        tryCompare(sheet, "visible", false)
    }

    function test_an_unknown_reason_is_the_server_s_own_and_one_that_can_be_tried_again() {
        openLantern()
        client.previewArrives(preview({ blockers: [{ code: "something_new", message: "The index is rebuilding" }] }))
        client.turn()
        compare(part("addBlockedWords").text, "“The index is rebuilding”")
        verify(!shown("addBlockedAction"))
        store.close()
        tryCompare(sheet, "visible", false)
        openLantern()
        client.previewArrives(preview({ blockers: [{ code: "metadata_unavailable" }] }))
        client.turn()
        compare(part("addBlockedWords").text, "The episode list could not be fetched just now.")
        var action = part("addBlockedAction")
        compare(action.text, "Try again")
        var sent = previews()
        click(action)
        compare(previews(), sent + 1)
        verify(sheet.opened)
    }

    function test_nothing_to_add() {
        openLantern()
        client.previewArrives(preview({ seasons: [] }))
        client.turn()
        verify(shown("addEmpty"))
        compare(part("addEmpty").text, "Elixir found no episodes of this show to add yet.")
        verify(!shown("addConfirm"))
    }

    // ---- the choices: shown as the store holds them, changed only by asking it ----

    function test_how_much_and_one_season() {
        readyLantern()
        compare(part("addHowMuch").text, "How much")
        var rows = findAll(part("addChoices"), "choiceRow").sort(function(a, b) { return a.index - b.index })
        compare(rows.map(function(one) { return one.choiceId }), ["whole", "season", "some", "run"])
        compare(rows.map(function(one) { return one.titleText }), ["The whole show", "One season", "Some episodes", "A run of episodes"])
        compare(choiceRow("whole").detailText, "13 episodes, once")
        compare(choiceRow("season").detailText, "Season 1  ·  3 episodes")
        verify(choiceRow("season").chosen)
        verify(shown("addSeasons"))
        compare(part("addSeasons").options, ["Season 1", "Season 2", "Season 3"])
        compare(part("addSeasons").index, 0)
        verify(!shown("addEpisodes"))
        verify(!shown("addAllInSeason"))
        compare(part("addSummary").text, "3 episodes: all of Season 1.")
        compare(part("addSummaryIcon").name, "info")
        compare(part("addConfirm").text, "Add Season 1")
        verify(part("addConfirm").enabled)

        click(seasonSegment(1))
        compare(store.season, 2)
        compare(part("addSeasons").index, 1)
        compare(choiceRow("season").detailText, "Season 2  ·  8 episodes")
        compare(part("addSummary").text, "8 episodes: all of Season 2.")
        compare(part("addConfirm").text, "Add Season 2")

        click(choiceRow("whole"))
        compare(store.how, "whole")
        verify(!shown("addSeasons"))
        compare(part("addSummary").text, "All 13 episodes, once. New episodes are not added.")
        compare(part("addConfirm").text, "Add the whole show")
        compare(adds(), 0, "choosing sends nothing")
    }

    function test_some_episodes_with_ticks_across_seasons() {
        openSome()
        verify(shown("addEpisodes"))
        verify(shown("addAllInSeason"))
        compare(part("addAllInSeason").text, "All in Season 1")
        compare(part("addNone").text, "None")
        compare(part("addTicked").text, "0 ticked")
        compare(part("addSummary").text, "Tick at least one episode.")
        compare(part("addSummaryIcon").name, "warning", "orange: the reason the button is off")
        verify(part("addSummary").warn)
        verify(!part("addConfirm").enabled)

        click(tickRow("S01E01"))
        compare(store.ticks["S01E01"], true)
        verify(tickRow("S01E01").ticked)
        click(tickRow("S01E02"))
        click(seasonSegment(1))
        compare(part("addAllInSeason").text, "All in Season 2")
        compare(findAll(part("addEpisodes"), "episodeTickRow").length > 0, true)
        compare(tickRow("S02E01").titleText, "Low Water")
        compare(tickRow("S02E01").asideText, "Mar 4, 2021")
        click(tickRow("S02E01"))
        click(tickRow("S02E02"))
        click(tickRow("S02E05"))
        compare(part("addTicked").text, "5 ticked")
        compare(part("addSummary").text, "5 episodes: 2 from Season 1, 3 from Season 2.")
        verify(!part("addSummary").warn)
        compare(part("addConfirm").text, "Add 5 episodes")
        verify(part("addConfirm").enabled)
        // A tick taken off is asked for, not done.
        click(tickRow("S02E05"))
        compare(part("addTicked").text, "4 ticked")
        click(part("addNone"))
        compare(part("addTicked").text, "2 ticked")
        click(part("addAllInSeason"))
        compare(part("addTicked").text, "10 ticked")
        compare(adds(), 0)
        // The ticks are the store's: back on Season 1 they are as they were.
        click(seasonSegment(0))
        verify(tickRow("S01E01").ticked)
        verify(!tickRow("S01E03").ticked)
    }

    function test_the_list_of_episodes_is_a_window_of_its_own() {
        openSome()
        click(seasonSegment(1))
        var list = part("addEpisodes")
        compare(list.count, 8)
        compare(list.height, Math.round(6.5 * 40))
        verify(list.scrolls)
    }

    function test_a_run_of_episodes_typed() {
        readyLantern()
        click(choiceRow("run"))
        verify(shown("addRunFrom"))
        compare(part("addRunFrom").label, "From")
        compare(part("addRunTo").label, "To")
        compare(part("addRunHint").text, "Episode numbers, like 3 and 8.")
        compare(part("addSummary").text, "Type the first and last episode.")
        verify(part("addSummary").warn)
        click(seasonSegment(1))
        click(part("addRunFrom"))
        keyClick(Qt.Key_3)
        compare(store.runFrom, "3")
        click(part("addRunTo"))
        keyClick(Qt.Key_8)
        compare(store.runTo, "8")
        compare(part("addSummary").text, "6 episodes: 3 to 8 of Season 2.")
        compare(part("addConfirm").text, "Add 6 episodes")
        // What the field shows is what the store holds.
        compare(part("addRunFrom").text, "3")
        compare(part("addRunTo").text, "8")
    }

    function test_anime_with_a_run_a_dub_and_two_ways_to_download() {
        store.open("anime", moonlit(), "src-1", sources(), "anime:153288")
        tryCompare(sheet, "opened", true)
        client.previewArrives(animePreview())
        client.turn()
        compare(sheet.title, "Add Moonlit Relay")
        compare(sheet.subtitle, "Anime  ·  2023")
        compare(findAll(part("addChoices"), "choiceRow").sort(function(a, b) { return a.index - b.index })
                .map(function(one) { return one.choiceId }), ["whole", "some", "run"])
        verify(!shown("addSeasons"), "one season: no season control")
        verify(shown("addDub"))
        compare(part("addDub").text, "Prefer an English dub")
        verify(!part("addDub").checked)
        verify(shown("addSource"))
        compare(part("addSourceLabel").text, "Downloads through")
        compare(part("addSource").labels, ["Torrentio", "Comet"])
        compare(part("addSource").shown, "Torrentio")

        click(choiceRow("run"))
        click(part("addRunFrom"))
        keyClick(Qt.Key_1); keyClick(Qt.Key_3)
        click(part("addRunTo"))
        keyClick(Qt.Key_2); keyClick(Qt.Key_4)
        compare(part("addSummary").text, "12 episodes: 13 to 24.")
        click(part("addDub"))
        verify(store.dub)
        verify(part("addDub").checked)
        compare(part("addConfirm").text, "Add 12 episodes")
        pressAdd()
        compare(adds(), 1)
        var body = client.lastRequest("addScoped").body
        compare(body.animeAudioPreference.mode, "prefer_dub")
        compare(body.scope.type, "range")
        compare(body.scope.episodeStart, 13)
        compare(body.scope.episodeEnd, 24)
    }

    function test_a_show_has_no_dub_and_one_way_to_download_shows_no_choice() {
        store.open("series", lantern(), "src-1", [{ id: "src-1", label: "Torrentio (torrentio)" }], "tv:81189")
        tryCompare(sheet, "opened", true)
        client.previewArrives(preview())
        client.turn()
        verify(!shown("addDub"))
        verify(!shown("addSource"))
    }

    function test_the_keyboard_reaches_how_much() {
        readyLantern()
        tryVerify(function() { return part("addChoices").activeFocus }, 1000, "the keyboard starts on How much")
        keyClick(Qt.Key_Down)
        keyClick(Qt.Key_Space)
        compare(store.how, "some")
        keyClick(Qt.Key_Tab)
        verify(part("addSeasons").activeFocus)
        keyClick(Qt.Key_Right)
        compare(store.season, 2)
    }

    // ---- "Downloads through", and a list that is emptied and asked for again ----

    function test_another_way_to_download_asks_again_and_keeps_the_ticks() {
        openSome()
        click(tickRow("S01E01"))
        click(tickRow("S01E03"))
        part("addSource").picked("src-2")
        compare(store.sourceId, "src-2")
        compare(previews(), 2)
        compare(JSON.stringify(client.mediaScopePreview), "{}", "the client emptied its list")
        // The rows stay, dimmed, and the button waits for the new list.
        verify(shown("addEpisodes"))
        verify(tickRow("S01E01").ticked)
        verify(part("addChoices").opacity < 1)
        verify(!part("addConfirm").enabled)
        client.previewArrives(preview({ seasons: [seasonTwo(), seasonThree(), { seasonNumber: 1, episodeCount: 1,
                                                    episodes: [ep(1, 1, 1, "Arrival", "2020-03-01")] }] }))
        client.turn()
        compare(part("addChoices").opacity, 1)
        compare(part("addTicked").text, "1 ticked")
        verify(shown("addNotice"))
        compare(part("addNotice").text, "1 ticked episode is no longer listed.")
        verify(part("addConfirm").enabled)
        // The notice is said once: the next change clears it.
        click(part("addAllInSeason"))
        verify(!shown("addNotice"))
    }

    // One list at a time: while one is out "Downloads through" is busy and asks nothing. An older
    // list is out beside a newer one only once the store gave up on it and "Try again" asked
    // again; its late failure does not fail the newer one.
    function test_an_older_list_that_fails_late_does_not_fail_the_newer_one() {
        openSome()
        part("addSource").picked("src-2")
        compare(previews(), 2)
        verify(part("addSource").busy, "busy while its list is out")
        part("addSource").picked("src-1")
        compare(previews(), 2, "a second pick while it runs asks nothing")
        compare(store.sourceId, "src-2")
        var older = requestsOf("preview")[1]
        // No answer: given up, and "Try again" asks again.
        tryVerify(function() { return shown("addLoadFailed") }, 3000)
        verify(!part("addLoadRetry").busy)
        click(part("addLoadRetry"))
        compare(previews(), 3)
        var newer = requestsOf("preview")[2]
        // The older one fails after the newer one was sent.
        client.previewFails("Connection timed out", older.id, { status: 0 })
        client.turn()
        verify(!shown("addLoadFailed"))
        client.previewArrives(preview(), newer.id)
        client.turn()
        verify(shown("addChoices"))
        compare(part("addChoices").opacity, 1)
        verify(!shown("addLoadFailed"))
        click(tickRow("S01E01"))
        verify(part("addConfirm").enabled)
    }

    // ---- "Try again" and "Downloads through" while a list is out, or blocked ----

    function test_try_again_on_a_blocker_shows_busy_and_takes_no_second_press() {
        openLantern()
        client.previewArrives(preview({ blockers: [{ code: "metadata_unavailable" }] }))
        client.turn()
        var action = part("addBlockedAction")
        verify(!action.busy)
        click(action)
        compare(previews(), 2)
        verify(action.busy, "the pressed Try again shows that it runs")
        mouseClick(action)
        compare(previews(), 2, "a second press while it runs does nothing")
        client.previewArrives(preview())
        client.turn()
        verify(shown("addChoices"))
    }

    // Another add-on chosen while blocked: the old reason stays shown until the new list is in,
    // and its "Open Add-ons" still opens Add-ons; closing lets the list go.
    function test_open_add_ons_works_while_a_list_is_out() {
        openLantern()
        client.previewArrives(preview({ blockers: [{ code: "source_provider_unavailable" }] }))
        client.turn()
        part("addSource").picked("src-2")
        compare(previews(), 2)
        verify(store.reloading)
        var action = part("addBlockedAction")
        compare(action.text, "Open Add-ons")
        verify(action.enabled && !action.busy)
        click(action)
        compare(addOnsSpy.count, 1)
        tryCompare(sheet, "visible", false)
        compare(previews(), 2)
    }

    function test_open_settings_works_while_a_list_is_out() {
        openLantern()
        client.previewArrives(preview({ blockers: [{ code: "missing_metadata_credentials", message: "TMDB key missing" }] }))
        client.turn()
        part("addSource").picked("src-2")
        verify(store.reloading)
        compare(part("addBlockedAction").text, "Open Settings")
        click(part("addBlockedAction"))
        compare(settingsSpy.count, 1)
        tryCompare(sheet, "visible", false)
    }

    function test_downloads_through_shows_when_blocked_by_the_chosen_add_on() {
        openLantern()
        client.previewArrives(preview({ blockers: [{ code: "source_provider_unavailable" }] }))
        client.turn()
        verify(shown("addBlocked"))
        verify(shown("addSource"), "another add-on can still be chosen")
        part("addSource").picked("src-2")
        compare(store.sourceId, "src-2")
        compare(previews(), 2)
    }

    function test_one_way_to_download_is_named_quietly() {
        store.open("series", lantern(), "src-1", [{ id: "src-1", label: "Torrentio (torrentio)" }], "tv:81189")
        tryCompare(sheet, "opened", true)
        client.previewArrives(preview())
        client.turn()
        verify(!shown("addSource"))
        verify(shown("addSingleSource"))
        compare(part("addSingleSource").text, store.singleSourceWords)
        compare(part("addSingleSource").text, "Downloads through Torrentio.")
        store.close()
        tryCompare(sheet, "visible", false)
        readyLantern()
        verify(shown("addSource"))
        verify(!shown("addSingleSource"))
    }

    // ---- a long season: a filter, and Clear all ----

    function test_a_long_season_can_be_filtered() {
        store.open("anime", moonlit(), "src-1", sources(), "anime:153288")
        tryCompare(sheet, "opened", true)
        client.previewArrives(animePreview())
        client.turn()
        click(choiceRow("some"))
        waitForRendering(sheet.contentItem)
        verify(shown("addFilter"), "24 episodes: a filter")
        compare(part("addAllInSeason").text, "All in Season 1")
        click(part("addFilter"))
        keyClick(Qt.Key_2)
        keyClick(Qt.Key_0)
        compare(store.filterText, "20")
        compare(part("addFilter").text, "20")
        compare(store.episodes.count, 1)
        tryCompare(part("addEpisodes"), "count", 1)          // the list takes a new model at its next layout
        compare(part("addAllInSeason").text, store.allInSeasonWords)
        compare(part("addAllInSeason").text, "All 1 shown")
        click(part("addAllInSeason"))
        compare(part("addTicked").text, "1 ticked")
        // A season of eight wants no filter.
        store.close()
        tryCompare(sheet, "visible", false)
        openSome()
        verify(!shown("addFilter"))
    }

    // The x empties the store's filter, and the field goes on showing what the store holds.
    function test_the_filter_field_shows_the_store_after_its_x() {
        store.open("anime", moonlit(), "src-1", sources(), "anime:153288")
        tryCompare(sheet, "opened", true)
        client.previewArrives(animePreview())
        client.turn()
        click(choiceRow("some"))
        waitForRendering(sheet.contentItem)
        click(part("addFilter"))
        keyClick(Qt.Key_2)
        compare(store.filterText, "2")
        click(find(part("addFilter"), "fieldClear"))
        compare(store.filterText, "")
        compare(part("addFilter").text, "")
        keyClick(Qt.Key_1)
        compare(store.filterText, "1")
        compare(part("addFilter").text, "1")
        // The store changes it: the field follows.
        store.setFilter("7")
        compare(part("addFilter").text, "7")
        store.close()
        tryCompare(sheet, "visible", false)
        store.open("anime", moonlit(), "src-1", sources(), "anime:153288")
        tryCompare(sheet, "opened", true)
        client.previewArrives(animePreview())
        client.turn()
        waitForRendering(sheet.contentItem)
        compare(part("addFilter").text, store.filterText)
    }

    function test_a_filter_that_matches_nothing_says_so_where_the_rows_would_be() {
        store.open("anime", moonlit(), "src-1", sources(), "anime:153288")
        tryCompare(sheet, "opened", true)
        client.previewArrives(animePreview())
        client.turn()
        click(choiceRow("some"))
        waitForRendering(sheet.contentItem)
        verify(!shown("addFilterEmpty"))
        click(part("addFilter"))
        keyClick(Qt.Key_9)
        keyClick(Qt.Key_9)
        tryCompare(part("addEpisodes"), "count", 0)
        compare(store.filterEmptyWords, "No episode matches \u201c99\u201d.")
        verify(shown("addFilterEmpty"))
        compare(part("addFilterEmpty").text, store.filterEmptyWords)
        var words = part("addFilterEmpty")
        var list = part("addEpisodes")
        verify(waitForPolish(testWindow))
        compare(words.mapToItem(null, 0, 0).y, list.mapToItem(null, 0, 0).y, "said where the rows would be")
        // find-v2-3: the empty list is no Tab stop; the keyboard is never where nothing shows.
        var filterField = part("addFilter")
        for (var i = 0; i < 4; ++i) {
            keyClick(Qt.Key_Tab)
            verify(!list.activeFocus, "Tab " + (i + 1) + " from the filter passes the empty list by")
        }
        click(filterField)
        keyClick(Qt.Key_End)
        keyClick(Qt.Key_Backspace)
        verify(!shown("addFilterEmpty"))
    }

    // Four seasons and every quick pick: the picks take a line of their own, never over the seasons.
    function test_the_quick_picks_take_their_own_line_when_they_do_not_fit() {
        var many = preview()
        var more = []
        for (var n = 4; n <= 7; ++n) {
            more.push({ seasonNumber: n, episodeCount: 1, episodes: [ep(n, 1, 20 + n, "One of " + n, "2023-01-0" + n)] })
        }
        many.seasons = [{ seasonNumber: 0, episodeCount: 1, episodes: [ep(0, 1, null, "Pilot", "2019-01-01")] }]
                .concat(many.seasons).concat(more)
        readyLantern(many)
        click(choiceRow("some"))
        click(seasonSegment(1))
        click(tickRow("S01E01"))
        click(seasonSegment(3))
        verify(shown("addClearAll"))
        verify(waitForPolish(testWindow))
        var seasons = part("addSeasons")
        var picks = part("addQuickPicks")
        var a = seasons.mapToItem(null, 0, 0)
        var b = picks.mapToItem(null, 0, 0)
        var apart = b.x >= a.x + seasons.width || b.y >= a.y + seasons.height
        verify(apart, "the picks do not lie over the seasons")
        verify(b.x + picks.width <= sheet.contentItem.mapToItem(null, 0, 0).x + sheet.width, "the picks stay in the sheet")
        // With room, one line.
        click(part("addClearAll"))
        store.close()
        tryCompare(sheet, "visible", false)
        openSome()
        verify(waitForPolish(testWindow))
        verify(!shown("addClearAll"))
        compare(part("addQuickPicks").mapToItem(null, 0, 0).y + part("addQuickPicks").height / 2,
                part("addSeasons").mapToItem(null, 0, 0).y + part("addSeasons").height / 2, "one line when they fit")
    }

    function test_clear_all_unticks_every_season() {
        openSome()
        click(tickRow("S01E01"))
        verify(!shown("addClearAll"), "every tick is in the season shown")
        click(seasonSegment(1))
        click(tickRow("S02E02"))
        verify(shown("addClearAll"))
        click(part("addClearAll"))
        compare(part("addTicked").text, "0 ticked")
        verify(!shown("addClearAll"))
    }

    // ---- what is always in sight, the keyboard, one dimming ----

    // The summary and the failure line are between the body and the buttons, never scrolled away.
    function stillInSight(name) {
        var item = part(name)
        var body = part("sheetBody")
        for (var up = item; up !== null; up = up.parent) {
            verify(up !== body, name + " is inside the part that scrolls")
        }
        var y = item.mapToItem(sheet.contentItem, 0, 0).y
        var foot = part("addConfirm").mapToItem(sheet.contentItem, 0, 0).y
        verify(y >= body.y + body.height - 1 && y + item.height <= foot, name + " lies between the body and the buttons")
        verify(sheet.y >= 0 && sheet.y + sheet.height <= testWindow.height, "the sheet fits the window")
    }

    function test_the_summary_and_the_failure_stay_in_sight_in_a_short_window() {
        var heights = [600, 720]
        for (var i = 0; i < heights.length; ++i) {
            testWindow.height = heights[i]
            openSome()
            click(seasonSegment(1))
            if (!tickRow("S02E02").ticked) click(tickRow("S02E02"))     // the ticks are kept from the last opening
            verify(waitForPolish(testWindow))
            stillInSight("addSummary")
            pressAdd()
            client.addFails("Connection timed out", undefined, { status: 0 })
            client.turn()
            verify(shown("addFailure"))
            verify(waitForPolish(testWindow))
            stillInSight("addFailure")
            store.close()
            tryCompare(sheet, "visible", false)
        }
    }

    function test_the_keyboard_s_place_is_scrolled_into_sight() {
        testWindow.height = 600
        openSome()
        click(seasonSegment(1))
        var body = part("sheetBody")
        verify(part("sheetBodyBar").visible, "the body can scroll, and says so")
        body.contentY = 0
        part("addChoices").forceActiveFocus()
        for (var i = 0; i < 8 && !part("addEpisodes").activeFocus; ++i) {
            keyClick(Qt.Key_Tab)
        }
        verify(part("addEpisodes").activeFocus)
        var list = part("addEpisodes")
        var top = list.mapToItem(body, 0, 0).y
        verify(top >= 0 && top + list.height <= body.height + 1, "the list with the keyboard is in sight (" + top + ")")
    }

    function test_how_much_shows_no_ring_until_a_key_is_used() {
        readyLantern()
        tryVerify(function() { return part("addChoices").activeFocus }, 1000)
        verify(findAll(part("addChoices"), "keyboardRing").every(function(one) { return !one.visible }))
        keyClick(Qt.Key_Down)
        verify(findAll(part("addChoices"), "keyboardRing").some(function(one) { return one.visible }))
    }

    // Tab or Shift-Tab into a list shows where the keyboard is; the focus the sheet gives at
    // opening does not.
    function test_tab_into_a_list_shows_its_ring() {
        openSome()
        click(seasonSegment(1))
        var choices = part("addChoices")
        part("addCancel").forceActiveFocus()
        for (var i = 0; i < 12 && !choices.activeFocus; ++i) {
            keyClick(Qt.Key_Tab)
        }
        verify(choices.activeFocus)
        verify(findAll(choices, "keyboardRing").some(function(one) { return one.visible }), "Tab shows the ring")
        for (var j = 0; j < 8 && !part("addEpisodes").activeFocus; ++j) {
            keyClick(Qt.Key_Tab)
        }
        var ticksList = part("addEpisodes")
        verify(ticksList.activeFocus)
        verify(findAll(ticksList, "keyboardRing").some(function(one) { return one.visible }), "Tab into the episodes shows it")
        verify(findAll(choices, "keyboardRing").every(function(one) { return !one.visible }))
        for (var k = 0; k < 8 && !choices.activeFocus; ++k) {
            keyClick(Qt.Key_Tab, Qt.ShiftModifier)
        }
        verify(choices.activeFocus)
        verify(findAll(choices, "keyboardRing").some(function(one) { return one.visible }), "Shift-Tab shows it")
        verify(findAll(ticksList, "keyboardRing").every(function(one) { return !one.visible }))
    }

    function dimmed(item) {
        var product = 1
        for (var up = item; up !== null && up !== sheet.contentItem; up = up.parent) {
            product *= up.opacity
        }
        return product
    }

    function test_one_dimming_while_adding() {
        openSome()
        click(tickRow("S01E02"))
        pressAdd()
        var seen = dimmed(find(tickRow("S01E01"), "episodeTickBox"))
        verify(seen >= 0.4 && seen <= 0.5, "the ticks are greyed once: " + seen)
        var choice = dimmed(find(choiceRow("whole"), "choiceTitle"))
        verify(choice >= 0.4 && choice <= 0.5, "the choices as much: " + choice)
    }

    // ---- the run's fields ----

    function test_the_run_fields_take_only_what_can_be_read_and_return_sends() {
        readyLantern()
        click(choiceRow("run"))
        click(seasonSegment(1))
        click(part("addRunFrom"))
        keyClick(Qt.Key_3)
        click(part("addRunTo"))
        keyClick(Qt.Key_8)
        keyClick("a")
        keyClick("b")
        compare(store.runTo, "8", "what cannot be read is not taken")
        compare(part("addRunTo").text, "8")
        compare(part("addRunTo").error, "")
        // Something that could become an episode but is not one yet: while it is typed it is not
        // marked; Return marks it.
        keyClick(Qt.Key_Backspace)
        keyClick("s")
        compare(store.runTo, "s")
        verify(store.runToBad)
        compare(part("addRunTo").error, "", "not marked while it is typed")
        keyClick(Qt.Key_Return)
        compare(adds(), 0, "Return sends only when the button could")
        verify(part("addRunTo").error !== "", "Return marks the field that cannot be read")
        compare(part("addRunFrom").error, "")
        keyClick(Qt.Key_Backspace)
        keyClick(Qt.Key_8)
        compare(part("addRunTo").error, "")
        verify(part("addConfirm").enabled)
        keyClick(Qt.Key_Return)
        compare(adds(), 1, "Return in a field sends")
        compare(client.lastRequest("addScoped").body.scope.episodeEnd, 8)
    }

    // An episode typed key by key, S2E8, is never called wrong on the way, and the sheet does
    // not grow under the person's hands; leaving the field with half of one marks it.
    function test_a_run_field_is_marked_only_once_the_keyboard_leaves_it() {
        readyLantern()
        click(choiceRow("run"))
        click(part("addRunFrom"))
        var field = part("addRunFrom")
        var tall = field.height
        var keys = ["s", "2", "e", "3"]
        for (var i = 0; i < keys.length; ++i) {
            keyClick(keys[i])
            compare(field.error, "", "not marked after " + store.runFrom)
            compare(field.height, tall, "the field keeps its height while typed in")
        }
        compare(store.runFrom, "s2e3")
        keyClick(Qt.Key_Backspace)
        keyClick(Qt.Key_Backspace)
        compare(store.runFrom, "s2")
        verify(store.runFromBad)
        compare(field.error, "")
        click(part("addRunTo"))
        compare(field.error, "Not an episode", "marked once the keyboard has left it")
        var marked = field.height
        verify(marked > tall)
        // find-v2-4: going back into it, by the pointer or by the keyboard, keeps the mark and
        // the height; only typing takes them off.
        click(field)
        verify(field.focused)
        compare(field.error, "Not an episode", "clicked into: still marked")
        compare(field.height, marked)
        keyClick(Qt.Key_Tab)
        keyClick(Qt.Key_Tab, Qt.ShiftModifier)
        verify(field.focused)
        compare(field.error, "Not an episode", "tabbed into: still marked")
        keyClick("e")
        compare(field.error, "", "typing in it again takes the mark off until it is left again")
        compare(field.height, tall)
        keyClick(Qt.Key_Return)
        compare(field.error, "Not an episode", "Return marks it")
        click(part("addRunTo"))
        click(field)
        compare(field.error, "Not an episode")
    }

    // find-v2-5: the summary keeps its quiet colour while the field it is about is still typed
    // in, as the field keeps its mark off; leaving the field, or Return, turns both orange.
    function test_the_summary_is_quiet_while_the_field_it_is_about_is_typed_in() {
        readyLantern()
        click(choiceRow("run"))
        click(part("addRunTo"))
        keyClick(Qt.Key_8)
        click(part("addRunFrom"))
        keyClick("s")
        keyClick(Qt.Key_2)
        verify(store.runFromBad)
        verify(store.summaryOff, "the store says the summary is why the button is off")
        verify(!part("addSummary").warn, "quiet while From is typed in")
        compare(part("addSummaryIcon").name, "info")
        verify(String(part("addSummary").color) !== String(Qt.color("#FFB340")), "not the orange")
        click(part("addRunTo"))
        verify(part("addSummary").warn, "orange once From is left")
        compare(part("addSummaryIcon").name, "warning")
        // Back in From, not typed: it is marked, so the summary stays orange.
        click(part("addRunFrom"))
        verify(part("addSummary").warn)
        keyClick("e")
        verify(store.runFromBad)
        verify(!part("addSummary").warn, "typed in again: quiet")
        keyClick(Qt.Key_Return)
        verify(part("addSummary").warn, "Return turns it orange")
        // Two fields that cannot be read: the one marked keeps the summary orange.
        click(part("addRunTo"))
        keyClick(Qt.Key_Backspace)
        keyClick("s")
        verify(store.runToBad)
        verify(part("addSummary").warn, "From is marked, so the summary is orange while To is typed in")
    }

    // ---- the add ----

    function test_the_add_is_one_request_busy_on_its_button_and_the_sheet_held_open() {
        openSome()
        click(tickRow("S01E02"))
        pressAdd()
        compare(adds(), 1)
        var request = client.lastRequest("addScoped")
        verify(request.ticket !== 0, "under the button's own ticket")
        compare(request.body.scope.type, "selected_targets")
        compare(request.body.scope.targetKeys, ["S01E02"])
        var add = part("addConfirm")
        verify(add.busy)
        compare(add.text, "Adding")
        verify(sheet.busy)
        verify(!part("addCancel").enabled)
        verify(!part("sheetClose").enabled)
        verify(!part("addChoices").live, "the choices are greyed")
        verify(!part("addEpisodes").live, "the ticks are greyed")
        // A second press sends nothing.
        mouseClick(add)
        compare(adds(), 1)
        keyClick(Qt.Key_Escape)
        wait(50)
        verify(sheet.opened, "it cannot be closed while its add is out")

        client.addAnswers(scopedAnswer("sub-7"))
        verify(sheet.opened, "nothing is taken before the ticket ends")
        client.turn()
        tryCompare(sheet, "visible", false)
        verify(!store.opened)
        compare(addedSpy.count, 1)
        compare(addedSpy.signalArguments[0][0], "tv:81189")
        compare(addedSpy.signalArguments[0][1], "sub-7")
        compare(addedSpy.signalArguments[0][2], "Asked for 1 episode of Lantern Bay.")
    }

    function test_the_same_add_twice_still_closes() {
        readyLantern()
        pressAdd()
        client.addAnswers(scopedAnswer("sub-1"))
        client.turn()
        tryCompare(sheet, "visible", false)
        // The same again: the client says nothing has changed.
        readyLantern()
        pressAdd()
        compare(adds(), 2)
        client.addAnswers(scopedAnswer("sub-1"))
        client.turn()
        tryCompare(sheet, "visible", false)
        compare(addedSpy.count, 2)
        compare(addedSpy.signalArguments[1][1], "sub-1")
    }

    function test_a_failed_add_is_said_under_the_summary_and_tried_again() {
        readyLantern()
        click(seasonSegment(1))
        pressAdd()
        client.addFails("Connection timed out", undefined, { status: 0 })
        client.turn()
        verify(sheet.opened)
        verify(shown("addFailure"))
        compare(part("addFailureWords").text, "Could not add them.")
        compare(part("addFailureReason").text, "The server did not answer.")
        var add = part("addConfirm")
        compare(add.text, "Try again")
        verify(!add.busy)
        verify(part("addCancel").enabled)
        verify(part("addChoices").live)
        compare(part("addSummary").text, "8 episodes: all of Season 2.", "the choice is kept")
        click(add)
        compare(adds(), 2)
        var bodies = requestsOf("addScoped").map(function(one) { return JSON.stringify(one.body) })
        compare(bodies[1], bodies[0], "the same scope again: one request on the server")
        verify(add.busy)
        verify(!shown("addFailure"))
        client.addAnswers(scopedAnswer("sub-2"))
        client.turn()
        tryCompare(sheet, "visible", false)
        compare(addedSpy.signalArguments[0][1], "sub-2")
    }

    function test_a_changed_choice_after_a_failure_names_the_deed_again() {
        readyLantern()
        pressAdd()
        client.addFails("Release index is locked")
        client.turn()
        compare(part("addFailureReason").text, "The server said: “Release index is locked”.")
        compare(part("addConfirm").text, "Try again")
        click(seasonSegment(2))
        verify(!shown("addFailure"))
        compare(part("addConfirm").text, "Add Season 3")
        click(part("addConfirm"))
        compare(requestsOf("addScoped")[1].body.scope.seasonNumber, 3)
    }

    function test_an_add_that_gets_no_answer_is_given_up_and_a_late_failure_is_left() {
        readyLantern()
        pressAdd()
        var first = requestsOf("addScoped")[0]
        tryVerify(function() { return shown("addFailure") }, 3000)
        compare(part("addFailureWords").text, "No answer came. Check whether it happened before you try again.")
        verify(part("addCancel").enabled)
        click(part("addConfirm"))
        compare(adds(), 2)
        var second = requestsOf("addScoped")[1]
        // The first one fails now, after the second was sent.
        client.addFails("Connection timed out", first.id, { status: 0 })
        client.turn()
        verify(part("addConfirm").busy, "the late failure is not this press's")
        verify(!shown("addFailure"))
        client.addAnswers(scopedAnswer("sub-9"), second.id)
        client.turn()
        tryCompare(sheet, "visible", false)
        compare(addedSpy.signalArguments[0][1], "sub-9")
    }

    function test_a_sign_out_mid_add_closes_and_says_nothing() {
        readyLantern()
        pressAdd()
        client.signOut()
        tryCompare(sheet, "visible", false)
        client.turn()
        verify(!part("addConfirm").busy)
        verify(!shown("addFailure"))
        compare(addedSpy.count, 0)
        // Signed in again: nothing is asked, and nothing of before is shown.
        client.authToken = "token-2"
        compare(previews(), 1)
        verify(!sheet.opened)
    }

    function test_a_sign_out_while_the_list_is_out() {
        openLantern()
        client.signOut()
        tryCompare(sheet, "visible", false)
        client.turn()
        client.authToken = "token-2"
        compare(previews(), 1)
        verify(!sheet.opened)
    }

    // ---- closing ----

    function test_cancel_and_escape_close_through_the_store_and_the_choice_is_kept() {
        openSome()
        click(tickRow("S01E02"))
        click(part("addCancel"))
        verify(!store.opened)
        tryCompare(sheet, "visible", false)
        compare(adds(), 0)
        openLantern()
        client.previewArrives(preview())
        client.turn()
        compare(store.how, "some")
        verify(choiceRow("some").chosen)
        waitForRendering(sheet.contentItem)
        verify(tickRow("S01E02").ticked)
        keyClick(Qt.Key_Escape)
        tryCompare(sheet, "visible", false)
        verify(!store.opened)
    }

    function test_a_failure_is_forgotten_when_the_sheet_opens_again() {
        readyLantern()
        pressAdd()
        client.addFails("Release index is locked")
        client.turn()
        verify(shown("addFailure"))
        click(part("addCancel"))
        tryCompare(sheet, "visible", false)
        readyLantern()
        verify(!shown("addFailure"))
        compare(part("addConfirm").text, "Add Season 1")
    }
}
