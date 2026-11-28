import QtQuick
import QtQuick.Window
import QtTest
import Elixir 1.0
import "../../src/qml/glasshouse/details" as Details
import "support" as Support

// The sheet "Get episodes" on the real GetStore and the stand-in client: it keeps the face the
// title's page knows (the properties handed in, openForEpisode, openForSeason, requested and
// finished), asks once for what can download when it opens and says it is loading, shows each
// state with its words, shows the person's choices as the store holds them and only asks the
// store to change them, and sends the request as one press in the blue button's own Ask: busy
// on that button, the sheet held open while it is out, a failure said under the summary with
// "Try again". The client is used unkindly on purpose: ends come a turn after their answer, the
// same answer comes twice, an older press fails after a newer one was sent, and a sign-out cuts
// things off mid-request.
TestCase {
    id: testCase
    name: "GlasshouseGetEpisodes"
    when: windowShown

    Window {
        id: testWindow
        width: 1280; height: 900
        visible: true
        Item { id: host; anchors.fill: parent }
    }

    // A fresh client and the sheet, as the page holds it, noting what the sheet tells the page.
    Component {
        id: rigMaker
        Item {
            id: rig
            anchors.fill: parent
            property alias client: apiClient
            property alias sheet: sheet
            property var requested: []
            property var outcomes: []
            property int addOnsAsked: 0
            Support.FindClient { id: apiClient }
            Details.GetEpisodesSheet {
                id: sheet
                active: true
                askLimit: 600
                loadLimit: 400
                onRequested: function(ids) { rig.requested = rig.requested.concat([ids]) }
                onFinished: function(ok, words) { rig.outcomes = rig.outcomes.concat([{ ok: ok, words: words }]) }
                onAddOnsWanted: rig.addOnsAsked += 1
            }
        }
    }

    property var rig: null
    property var client: null
    property var sheet: null

    SignalSpy { id: addResultSpy; signalName: "mediaAddResultChanged" }

    function init() {
        rig = createTemporaryObject(rigMaker, host)
        verify(rig !== null)
        client = rig.client
        sheet = rig.sheet
        addResultSpy.clear()
        addResultSpy.target = client
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
    }
    function cleanup() {
        testWindow.height = 900
    }

    // ---- the server's shapes, as the store's own test has them ----

    readonly property var names: ["Homecoming", "Paper and Wire", "The Ledger", "The Night Market", "Rain Week",
                                  "A Borrowed Flame", "What the River Took", "Festival"]
    function episode(n, change) {
        return Object.assign({ id: "ep-20" + n, season_number: 2, episode_number: n, title: names[n - 1],
                               has_file: n <= 6, acquisition: {}, lifecycle: {} }, change || ({}))
    }
    // Season 2 of Paper Lanterns: 1 to 6 in the library, 7 and 8 not.
    function seasonTwo(changes) {
        var out = []
        for (var n = 1; n <= 8; ++n) {
            out.push(episode(n, (changes || ({}))[n]))
        }
        return out
    }
    // 5 found nothing last time, 6 failed, 7 and 8 never looked for.
    function mixedSeason() {
        return seasonTwo({
            5: { has_file: false, acquisition: { state: "no_results", action: "search_again" } },
            6: { has_file: false, acquisition: { state: "failed", action: "try_again" } }
        })
    }
    function details(change) {
        return Object.assign({ id: "media-1", title: "Paper Lanterns", year: 2021, type: "series",
                               external_ids: { tvdb: "81234", imdb: "tt7654321" } }, change || ({}))
    }
    function seasons() {
        return [{ id: "season-1", season_number: 1, title: "Season 1" },
                { id: "season-2", season_number: 2, title: "Season 2" },
                { id: "season-3", season_number: 3, title: "Season 3" }]
    }
    // GET /api/v1/find/preferences, in the server's shape: one add-on that downloads shows.
    function prefs(change) {
        return Object.assign({
            preferences: { tvDefaultSourceProviderId: "src-b", animeDefaultSourceProviderId: "" },
            tvSourceCandidates: [{ providerId: "src-b", label: "Comet (comet)" }],
            animeSourceCandidates: [{ providerId: "src-c", label: "Nyaa (nyaa)" }, { providerId: "src-d", label: "AnimeTosho (animetosho)" }]
        }, change || ({}))
    }
    // POST /api/v1/find/acquisition's answer.
    function intent(keys, change) {
        var targets = keys.map(function(key) { return { targetKey: key, state: "pending" } })
        return Object.assign({
            created: true, existing: false, expandedTargetCount: keys.length,
            targetCounts: { pending: keys.length, searching: 0, submitted: 0, blocked: 0, imported: 0, excluded: 0, total: keys.length },
            blockers: [],
            detail: { subscription: { subscriptionId: "sub-1", title: "Paper Lanterns", mediaType: "series",
                                      requestMode: "one_shot", requestScope: "season" },
                      targets: targets }
        }, change || ({}))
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
    function reveal(item) {
        var body = find(sheet.contentItem, "sheetBody")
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
    // A click once the window has laid out what it shows.
    function click(item) {
        verify(item !== null && item !== undefined)
        reveal(item)
        verify(waitForPolish(testWindow))
        waitForRendering(sheet.contentItem)
        mouseClick(item)
    }
    function choiceRow(id) {
        var rows = findAll(part("getChoices"), "choiceRow")
        for (var i = 0; i < rows.length; ++i) {
            if (rows[i].choiceId === id) return rows[i]
        }
        return null
    }
    // The rows in their order in the list (a ListView makes them in no particular order).
    function choiceIds() {
        return findAll(part("getChoices"), "choiceRow").sort(function(a, b) { return a.index - b.index })
                                                       .map(function(row) { return row.choiceId })
    }
    function tickRow(id) {
        var rows = findAll(part("getEpisodes"), "episodeTickRow")
        for (var i = 0; i < rows.length; ++i) {
            if (rows[i].rowKey === id) return rows[i]
        }
        return null
    }
    function pickButton(text) {
        var all = findAll(part("getPicks"), "getPick")
        for (var i = 0; i < all.length; ++i) {
            if (all[i].text === text) return all[i]
        }
        return null
    }
    function adds() { return client.sentTo("/api/v1/find/acquisition") }
    function loads() { return client.sent("fetchManagerPreferences") }
    function addRequests() { return client.requests.filter(function(one) { return one.kind === "addToAcquisition" }) }
    function lastAdd() {
        var call = client.last("addMediaToAcquisition")
        verify(call !== null, "nothing was sent")
        return call
    }

    // What the page hands in before it opens the sheet, as DetailsPage does: the details, the
    // seasons and the episodes are the client's values (lists that are not arrays, a fresh object
    // on each read, writes lost).
    function handIn(change) {
        var given = Object.assign({ mediaId: "media-1", details: details(), kind: "series", seasons: seasons(),
                                    seasonId: "season-2", seasonNumber: 2, episodes: seasonTwo() }, change || ({}))
        var theirs = ["details", "seasons", "episodes"]
        for (var i = 0; i < theirs.length; ++i) {
            given[theirs[i]] = client.foreign(given[theirs[i]])
        }
        for (var key in given) {
            sheet[key] = given[key]
        }
    }
    function openSeason(change) {
        handIn(change)
        sheet.openForSeason()
        tryCompare(sheet, "opened", true)
        waitForRendering(sheet.contentItem)
    }
    function readySeason(change, body) {
        openSeason(change)
        client.preferencesArrive(body === undefined ? prefs() : body)
        client.turn()
        compare(sheet.store.sourcesState, body === undefined || body.tvSourceCandidates === undefined
                || body.tvSourceCandidates.length > 0 ? "ready" : "none")
        waitForRendering(sheet.contentItem)
    }
    function pressConfirm() {
        var button = part("getConfirm")
        verify(button.enabled)
        click(button)
    }

    // ---- opening, and what can download ----

    function test_it_keeps_the_face_the_page_knows_and_says_it_is_loading() {
        handIn()
        verify(!sheet.opened)
        compare(loads(), 0)                                             // made and handed in: nothing asked
        compare(sheet.mediaId, "media-1")
        compare(sheet.kind, "series")
        compare(sheet.seasonId, "season-2")
        compare(sheet.seasonNumber, 2)
        compare(sheet.episodes.length, 8)
        compare(sheet.seasons.length, 3)
        compare(sheet.store.mediaId, "media-1")
        compare(sheet.store.episodes.length, 8)

        sheet.openForSeason()
        tryCompare(sheet, "opened", true)
        compare(loads(), 1)
        verify(client.lastRequest("preferences").ticket !== 0, "asked under the store's own ticket")
        waitForRendering(sheet.contentItem)
        compare(part("sheetTitle").text, "Get episodes")
        compare(part("sheetSubtitle").text, "Paper Lanterns · Season 2")
        verify(shown("getLoading"))
        compare(part("getLoadingWords").text, "Loading…")
        verify(!shown("getChoices"))
        verify(shown("getConfirm"))
        verify(!part("getConfirm").enabled, "the button waits until it knows")
        compare(part("getConfirm").text, "Look for 2 episodes")
        tryVerify(function() { return part("getCancel").activeFocus }, 1000, "Cancel has the keyboard while it loads")
        verify(!part("getCancel").focused, "no ring before the keyboard is used")

        client.preferencesArrive(prefs())
        verify(shown("getLoading"), "nothing is taken before the ticket ends")
        client.turn()
        waitForRendering(sheet.contentItem)
        verify(!shown("getLoading"))
        compare(part("getHowMuch").text, "How much")
        compare(choiceIds(), ["season", "selected_targets", "range"])
        verify(choiceRow("season").chosen)
        compare(choiceRow("season").titleText, "Every missing episode in Season 2")
        compare(choiceRow("season").detailText, "2 episodes")
        compare(choiceRow("selected_targets").detailText, "Tick the ones you want")
        compare(choiceRow("range").detailText, "From one episode to another")
        verify(shown("getEpisodes"))
        compare(part("getEpisodesLabel").text, "Episodes")
        verify(!shown("getPicks"), "the small picks are for Some episodes")
        compare(tickRow("ep-207").titleText, "What the River Took")
        compare(tickRow("ep-207").asideText, "Not in your library yet")
        verify(tickRow("ep-207").ticked)
        verify(tickRow("ep-208").ticked)
        compare(part("getSummary").text, "2 episodes of Season 2: E7 and E8.")
        verify(!part("getSummary").warn)
        compare(part("getSummaryIcon").name, "info")
        verify(!shown("getDub"), "a TV show has no dub")
        verify(!shown("getSource"), "one way to download shows no choice")
        verify(!shown("getNote"))
        verify(part("getConfirm").enabled)
        compare(part("getConfirm").text, "Look for 2 episodes")
        tryVerify(function() { return part("getChoices").activeFocus }, 1000, "How much takes the keyboard once it is in")

        // Not every four seconds: nothing more while it is open.
        wait(150)
        client.turn()
        compare(loads(), 1)
        compare(adds(), 0)
    }

    function test_opened_from_one_episode_that_episode_is_chosen() {
        handIn()
        sheet.openForEpisode(client.foreign(episode(7)))
        tryCompare(sheet, "opened", true)
        client.preferencesArrive(prefs())
        client.turn()
        waitForRendering(sheet.contentItem)
        compare(choiceIds(), ["episode", "season", "selected_targets", "range"])
        verify(choiceRow("episode").chosen)
        compare(choiceRow("episode").titleText, "This episode")
        compare(choiceRow("episode").detailText, "S2 · E7  What the River Took")
        verify(!shown("getEpisodes"), "one episode needs no list")
        compare(part("getSummary").text, "1 episode of Season 2: E7.")
        compare(part("getConfirm").text, "Look for this episode")
        pressConfirm()
        var options = lastAdd().args[2]
        compare(options.requestScope, "episode")
        // The key goes once, in the one target: the server refuses a key said twice.
        compare(options.targets.length, 1)
        compare(options.targets[0].targetKey, "S02E07")
        compare(options.target.targetKey, undefined)
        compare(rig.requested, [["ep-207"]])
    }

    // The classic dialog did not open for these; the sheet opens and says why.
    function test_an_episode_or_a_season_that_cannot_be_asked_for_says_why() {
        handIn()
        sheet.openForEpisode(client.foreign(episode(1)))
        tryCompare(sheet, "opened", true)
        client.preferencesArrive(prefs())
        client.turn()
        waitForRendering(sheet.contentItem)
        verify(shown("getNote"))
        compare(part("getNoteWords").text, "E1 is already in your library.")
        verify(choiceRow("season").chosen, "it opens on the rest of the season")
        compare(choiceIds(), ["season", "selected_targets", "range"])
        click(part("getCancel"))
        tryCompare(sheet, "visible", false)

        // Everything is in the library: nothing to choose, and the button is off.
        handIn({ episodes: seasonTwo({ 7: { has_file: true }, 8: { has_file: true } }) })
        sheet.openForSeason()
        tryCompare(sheet, "opened", true)
        client.preferencesArrive(prefs())
        client.turn()
        waitForRendering(sheet.contentItem)
        compare(part("getNoteWords").text, "Every episode of Season 2 is in your library or already being looked for.")
        verify(!shown("getChoices"))
        verify(!shown("getHowMuch"))
        verify(!part("getConfirm").enabled)
        sheet.send()
        compare(adds(), 0)
    }

    // title-n1: the server refuses any episode of season 0, so the Specials are not offered,
    // opened from one of them or for the season, and are named as the title's page names them.
    function test_specials_are_not_offered_and_are_called_specials() {
        var specials = [1, 2, 3].map(function(n) {
            return episode(n, { id: "ep-00" + n, season_number: 0, has_file: false,
                                acquisition: { state: "missing", action: "get_episode" } })
        })
        var given = { seasons: [{ id: "season-0", season_number: 0, title: "Specials" }].concat(seasons()),
                      seasonId: "season-0", seasonNumber: 0, episodes: specials }
        handIn(given)
        sheet.openForEpisode(client.foreign(specials[1]))
        tryCompare(sheet, "opened", true)
        client.preferencesArrive(prefs())
        client.turn()
        waitForRendering(sheet.contentItem)
        compare(part("sheetSubtitle").text, "Paper Lanterns · Specials")
        verify(shown("getNote"))
        compare(part("getNoteWords").text, "Elixir cannot look for specials yet.")
        verify(!shown("getChoices"))
        verify(!shown("getHowMuch"))
        verify(!shown("getEpisodes"))
        verify(!part("getConfirm").enabled)
        sheet.send()
        compare(adds(), 0)
        keyClick(Qt.Key_Escape)
        tryCompare(sheet, "visible", false)

        handIn(given)
        sheet.openForSeason()
        tryCompare(sheet, "opened", true)
        client.preferencesArrive(prefs())
        client.turn()
        waitForRendering(sheet.contentItem)
        compare(part("sheetSubtitle").text, "Paper Lanterns · Specials")
        compare(part("getNoteWords").text, "Elixir cannot look for specials yet.")
        verify(!shown("getChoices"))
        verify(!part("getConfirm").enabled)
        click(part("getConfirm"))
        compare(adds(), 0)
        compare(rig.requested, [])
    }

    // live2-cancel-ring-at-open: opened with nothing to offer, Cancel holds the keyboard so that
    // Escape and Tab work, but shows no ring until the keyboard is used.
    function test_cancel_shows_no_ring_until_the_keyboard_is_used() {
        var cancel = null
        var full = { episodes: seasonTwo({ 7: { has_file: true }, 8: { has_file: true } }) }
        readySeason(full)
        cancel = part("getCancel")
        tryVerify(function() { return cancel.activeFocus }, 1000)
        verify(!cancel.focused, "no ring as it opens")
        keyClick(Qt.Key_Escape)
        tryCompare(sheet, "visible", false)

        readySeason(full)
        tryVerify(function() { return cancel.activeFocus }, 1000)
        verify(!cancel.focused)
        keyClick(Qt.Key_Down)
        verify(cancel.activeFocus)
        verify(cancel.focused, "a key was used: the ring shows")
        keyClick(Qt.Key_Escape)
        tryCompare(sheet, "visible", false)

        readySeason(full)
        tryVerify(function() { return cancel.activeFocus }, 1000)
        verify(!cancel.focused)
        for (var i = 0; i < 6; ++i) {
            keyClick(Qt.Key_Tab)
            if (cancel.activeFocus) break
        }
        verify(cancel.activeFocus, "Tab comes back to Cancel")
        verify(cancel.focused, "Tab brought the keyboard: the ring shows")
    }

    function test_nothing_is_asked_while_hidden() {
        sheet.active = false
        openSeason()
        verify(shown("getLoading"))
        compare(loads(), 0)
        sheet.active = true
        compare(loads(), 1)
    }

    function test_nothing_can_download_episodes_opens_add_ons() {
        readySeason(undefined, prefs({ tvSourceCandidates: [] }))
        compare(sheet.store.sourcesState, "none")
        verify(shown("getNone"))
        compare(part("getNoneWords").text, "Nothing can download episodes yet.")
        compare(part("getNoneAction").text, "Open Add-ons")
        verify(!shown("getChoices"))
        verify(!shown("getConfirm"), "only Cancel in the foot")
        verify(shown("getCancel"))
        click(part("getNoneAction"))
        tryCompare(sheet, "visible", false)
        compare(rig.addOnsAsked, 1)
        compare(adds(), 0)
    }

    function test_what_can_download_could_not_be_checked_and_try_again() {
        openSeason()
        client.preferencesFail("Connection timed out", undefined, { status: 0 })
        client.turn()
        waitForRendering(sheet.contentItem)
        verify(shown("getLoadFailed"))
        compare(part("getLoadFailedWords").text, "Could not check what can download episodes.")
        compare(part("getLoadReason").text, "The server did not answer.")
        verify(!shown("getConfirm"))
        click(part("getLoadRetry"))
        compare(loads(), 2)
        waitForRendering(sheet.contentItem)
        verify(shown("getLoading"))
        client.preferencesArrive(prefs())
        client.turn()
        waitForRendering(sheet.contentItem)
        verify(shown("getChoices"))
        verify(part("getConfirm").enabled)
    }

    function test_a_load_that_never_answers_is_given_up() {
        openSeason()
        tryVerify(function() { return shown("getLoadFailed") }, 3000)
        compare(part("getLoadReason").text, "The server did not answer.")
        compare(loads(), 1, "nothing more until asked")
    }

    // ---- the choices ----

    function test_some_episodes_with_ticks_and_the_small_picks() {
        readySeason({ episodes: mixedSeason() })
        compare(choiceRow("season").detailText, "4 episodes")
        compare(tickRow("ep-205").asideText, "Nothing found last time")
        compare(tickRow("ep-206").asideText, "The last search failed")
        // A tick changed on the whole season becomes "Some episodes".
        click(tickRow("ep-207"))
        compare(sheet.store.scope, "selected_targets")
        waitForRendering(sheet.contentItem)
        verify(choiceRow("selected_targets").chosen)
        verify(!tickRow("ep-207").ticked)
        verify(shown("getPicks"))
        compare(part("getTicked").text, "3 ticked")
        compare(findAll(part("getPicks"), "getPick").map(function(one) { return one.text }),
                ["All in Season 2", "None", "Never looked for", "Found nothing", "Failed"])
        compare(part("getSummary").text, "3 episodes of Season 2: E5, E6 and E8.")
        compare(part("getConfirm").text, "Look for 3 episodes")

        click(pickButton("None"))
        compare(part("getTicked").text, "0 ticked")
        compare(part("getSummary").text, "Tick at least one episode.")
        verify(part("getSummary").warn)
        compare(part("getSummaryIcon").name, "warning")
        verify(!part("getConfirm").enabled)

        click(pickButton("Found nothing"))
        verify(tickRow("ep-205").ticked)
        verify(!tickRow("ep-206").ticked)
        compare(part("getSummary").text, "1 episode of Season 2: E5.")
        click(tickRow("ep-208"))
        compare(part("getTicked").text, "2 ticked")
        pressConfirm()
        var options = lastAdd().args[2]
        compare(options.requestScope, "selected_targets")
        compare(options.target.metadata.targetKeys, ["S02E05", "S02E08"])
        compare(rig.requested, [["ep-205", "ep-208"]])
    }

    function test_a_run_of_episodes_typed() {
        readySeason({ episodes: mixedSeason() })
        click(choiceRow("range"))
        waitForRendering(sheet.contentItem)
        verify(shown("getRunFrom"))
        verify(!shown("getEpisodes"))
        compare(part("getRunFrom").label, "From")
        compare(part("getRunTo").label, "To")
        compare(part("getRunHint").text, "Episode numbers, like 3 and 8.")
        compare(part("getSummary").text, "Type a first and last episode, like 3 and 8.")
        verify(part("getSummary").warn)
        verify(!part("getConfirm").enabled)
        click(part("getRunFrom"))
        keyClick(Qt.Key_6)
        compare(sheet.store.rangeFrom, "6")
        click(part("getRunTo"))
        keyClick(Qt.Key_8)
        compare(sheet.store.rangeTo, "8")
        compare(part("getRunWords").text, "3 episodes: 6 to 8 of Season 2.")
        compare(part("getSummary").text, "3 episodes of Season 2: E6 to E8.")
        compare(part("getConfirm").text, "Look for 3 episodes")
        // What the fields show is what the store holds.
        compare(part("getRunFrom").text, "6")
        compare(part("getRunTo").text, "8")
        pressConfirm()
        var options = lastAdd().args[2]
        compare(options.requestScope, "range")
        compare(options.target.metadata.targetKeys, ["S02E06", "S02E07", "S02E08"])
    }

    function test_anime_with_a_dub_and_two_ways_to_download() {
        readySeason({ kind: "anime", details: details({ type: "anime" }) })
        verify(shown("getDub"))
        compare(part("getDub").text, "Prefer an English dub")
        verify(!part("getDub").checked)
        click(part("getDub"))
        verify(sheet.store.preferDub)
        verify(part("getDub").checked)
        verify(shown("getSource"))
        compare(part("getSourceLabel").text, "Downloads through")
        compare(part("getSource").options.map(function(one) { return one.label }), ["Nyaa", "AnimeTosho"])
        compare(part("getSource").value, "src-c")
        part("getSource").picked("src-d")
        compare(sheet.store.sourceId, "src-d")
        compare(part("getSource").value, "src-d")
        pressConfirm()
        var call = lastAdd()
        compare(call.args[0], "anime")
        compare(call.args[2].sourceProviderId, "src-d")
        compare(call.args[2].animeAudioPreference, { mode: "prefer_dub", language: "en" })
    }

    function test_the_keyboard_reaches_how_much_and_the_ticks() {
        readySeason()
        tryVerify(function() { return part("getChoices").activeFocus }, 1000)
        keyClick(Qt.Key_Down)
        keyClick(Qt.Key_Space)
        compare(sheet.store.scope, "selected_targets")
        waitForRendering(sheet.contentItem)
        for (var i = 0; i < 4 && !part("getEpisodes").activeFocus; ++i) {
            keyClick(Qt.Key_Tab)
        }
        verify(part("getEpisodes").activeFocus, "Tab reaches the ticks")
        verify(findAll(part("getEpisodes"), "keyboardRing").some(function(one) { return one.visible }),
               "Tab shows where the keyboard is")
        keyClick(Qt.Key_Space)
        verify(!tickRow("ep-207").ticked)
        compare(part("getSummary").text, "1 episode of Season 2: E8.")
    }

    // ---- the press ----

    function test_the_request_is_one_press_busy_on_its_button_and_the_sheet_held_open() {
        readySeason()
        pressConfirm()
        compare(adds(), 1)
        var request = client.lastRequest("addToAcquisition")
        verify(request.ticket !== 0)
        compare(request.ticket, sheet.sending.ticket, "under the button's own ticket")
        var call = lastAdd()
        compare(call.args[0], "series")
        compare(call.args[2].requestScope, "season")
        compare(call.args[2].sourceProviderId, "src-b")
        compare(call.args[2].target.metadata.targetKeys, ["S02E07", "S02E08"])
        compare(rig.requested, [["ep-207", "ep-208"]])
        var button = part("getConfirm")
        verify(button.busy)
        verify(sheet.busy)
        verify(!part("getCancel").enabled)
        verify(!part("sheetClose").enabled)
        verify(!part("getChoices").live, "the choices are greyed")
        verify(!part("getEpisodes").live, "the ticks are greyed")
        mouseClick(button)
        sheet.send()
        compare(adds(), 1, "a second press sends nothing")
        keyClick(Qt.Key_Escape)
        wait(50)
        verify(sheet.opened, "it cannot be closed while its request is out")

        client.addAnswers(intent(["S02E07", "S02E08"]))
        verify(sheet.opened, "nothing is taken before the ticket ends")
        compare(rig.outcomes.length, 0)
        client.turn()
        tryCompare(sheet, "visible", false)
        compare(rig.outcomes, [{ ok: true, words: "Looking for 2 episodes." }])
        verify(!button.busy)
    }

    function test_the_same_answer_twice_still_closes() {
        readySeason()
        pressConfirm()
        client.addAnswers(intent(["S02E07", "S02E08"]))
        client.turn()
        tryCompare(sheet, "visible", false)
        compare(addResultSpy.count, 1)
        // Another season and back: what was asked is forgotten, and the same is sent again.
        sheet.seasonId = "season-3"
        sheet.seasonId = "season-2"
        readySeason()
        pressConfirm()
        compare(adds(), 2)
        client.addAnswers(intent(["S02E07", "S02E08"]))
        client.turn()
        compare(addResultSpy.count, 1, "the client says nothing has changed")
        tryCompare(sheet, "visible", false)
        compare(rig.outcomes.length, 2)
        compare(rig.outcomes[1], { ok: true, words: "Looking for 2 episodes." })
    }

    function test_a_failure_is_said_under_the_summary_and_tried_again() {
        readySeason()
        pressConfirm()
        client.addFails("Connection timed out", undefined, { status: 0 })
        client.turn()
        waitForRendering(sheet.contentItem)
        verify(sheet.opened)
        verify(shown("getFailure"))
        compare(part("getFailureWords").text, "Could not ask for them.")
        compare(part("getFailureReason").text, "The server did not answer.")
        compare(rig.outcomes, [{ ok: false, words: "Could not ask for them. The server did not answer." }])
        var button = part("getConfirm")
        compare(button.text, "Try again")
        compare(button.icon, "refresh")
        verify(!button.busy)
        verify(part("getCancel").enabled)
        verify(part("getChoices").live)
        compare(part("getSummary").text, "2 episodes of Season 2: E7 and E8.", "the choice is kept")
        click(button)
        compare(adds(), 2)
        var bodies = addRequests().map(function(one) { return JSON.stringify(one.body) })
        compare(bodies[1], bodies[0], "the same again: one request on the server")
        verify(button.busy)
        verify(!shown("getFailure"))
        client.addAnswers(intent(["S02E07", "S02E08"]))
        client.turn()
        tryCompare(sheet, "visible", false)
        compare(rig.outcomes[1].ok, true)
    }

    function test_a_changed_choice_after_a_failure_names_the_deed_again() {
        readySeason()
        pressConfirm()
        client.addFails("Release index is locked")
        client.turn()
        waitForRendering(sheet.contentItem)
        compare(part("getConfirm").text, "Try again")
        click(choiceRow("selected_targets"))
        waitForRendering(sheet.contentItem)
        verify(!shown("getFailure"))
        compare(part("getConfirm").text, "Look for 2 episodes")
        verify(part("getConfirm").icon === "")
    }

    function test_a_press_that_gets_no_answer_is_given_up_and_a_late_failure_is_left() {
        readySeason()
        pressConfirm()
        var first = addRequests()[0]
        tryVerify(function() { return shown("getFailure") }, 3000)
        compare(part("getFailureWords").text, "No answer came. Check whether it happened before you try again.")
        compare(part("getFailureReason").text, "")
        compare(rig.outcomes, [{ ok: false, words: "No answer came. Check whether it happened before you try again." }])
        verify(part("getCancel").enabled)
        click(part("getConfirm"))
        compare(adds(), 2)
        var second = addRequests()[1]
        // The first fails now, after the second was sent.
        client.addFails("Connection timed out", first.id, { status: 0 })
        client.turn()
        verify(part("getConfirm").busy, "the late failure is not this press's")
        verify(!shown("getFailure"))
        compare(rig.outcomes.length, 1)
        client.addAnswers(intent(["S02E07", "S02E08"]), second.id)
        client.turn()
        tryCompare(sheet, "visible", false)
        compare(rig.outcomes[1], { ok: true, words: "Looking for 2 episodes." })
    }

    function test_a_sign_out_mid_press_closes_and_says_nothing() {
        readySeason()
        pressConfirm()
        client.signOut()
        tryCompare(sheet, "visible", false)
        client.turn()
        verify(!part("getConfirm").busy)
        verify(!shown("getFailure"))
        compare(rig.outcomes.length, 0)
        // Signed in again: nothing is asked.
        client.authToken = "token-2"
        compare(loads(), 1)
        verify(!sheet.opened)
    }

    function test_a_sign_out_while_it_loads_closes_and_asks_nothing_after() {
        openSeason()
        client.signOut()
        tryCompare(sheet, "visible", false)
        client.turn()
        client.authToken = "token-2"
        compare(loads(), 1)
        // Opened again by the next person: asked again, and nothing of before is shown.
        openSeason()
        compare(loads(), 2)
        verify(shown("getLoading"))
    }

    function test_cancel_and_escape_close_and_a_failure_is_forgotten_when_it_opens_again() {
        readySeason()
        pressConfirm()
        client.addFails("Connection timed out", undefined, { status: 0 })
        client.turn()
        waitForRendering(sheet.contentItem)
        verify(shown("getFailure"))
        click(part("getCancel"))
        tryCompare(sheet, "visible", false)
        readySeason()
        verify(!shown("getFailure"))
        compare(part("getConfirm").text, "Look for 2 episodes")
        keyClick(Qt.Key_Escape)
        tryCompare(sheet, "visible", false)
        compare(adds(), 1)
    }

    // ---- what is always in sight, one dimming, the run's fields, one add-on ----

    function stillInSight(name) {
        var item = part(name)
        var body = part("sheetBody")
        for (var up = item; up !== null; up = up.parent) {
            verify(up !== body, name + " is inside the part that scrolls")
        }
        var y = item.mapToItem(sheet.contentItem, 0, 0).y
        var foot = part("getConfirm").mapToItem(sheet.contentItem, 0, 0).y
        verify(y >= body.y + body.height - 1 && y + item.height <= foot, name + " lies between the body and the buttons")
        verify(sheet.y >= 0 && sheet.y + sheet.height <= testWindow.height, "the sheet fits the window")
    }

    function test_the_summary_and_the_failure_stay_in_sight_in_a_short_window() {
        var heights = [600, 720]
        for (var i = 0; i < heights.length; ++i) {
            testWindow.height = heights[i]
            readySeason({ episodes: mixedSeason(), kind: "anime", details: details({ type: "anime" }) })
            click(choiceRow("selected_targets"))
            waitForRendering(sheet.contentItem)
            verify(waitForPolish(testWindow))
            stillInSight("getSummary")
            pressConfirm()
            client.addFails("Connection timed out", undefined, { status: 0 })
            client.turn()
            verify(shown("getFailure"))
            verify(waitForPolish(testWindow))
            stillInSight("getFailure")
            click(part("getCancel"))
            tryCompare(sheet, "visible", false)
        }
    }

    function dimmed(item) {
        var product = 1
        for (var up = item; up !== null && up !== sheet.contentItem; up = up.parent) {
            product *= up.opacity
        }
        return product
    }

    function test_one_dimming_while_asking_the_same_as_add() {
        readySeason()
        pressConfirm()
        var ticks = dimmed(find(tickRow("ep-207"), "episodeTickBox"))
        verify(ticks >= 0.4 && ticks <= 0.5, "the ticks are greyed once: " + ticks)
        var choice = dimmed(find(choiceRow("season"), "choiceTitle"))
        verify(choice >= 0.4 && choice <= 0.5, "the choices as much: " + choice)
    }

    function test_the_run_fields_take_only_what_can_be_read_and_return_sends() {
        readySeason({ episodes: mixedSeason() })
        click(choiceRow("range"))
        waitForRendering(sheet.contentItem)
        click(part("getRunFrom"))
        keyClick(Qt.Key_6)
        click(part("getRunTo"))
        keyClick(Qt.Key_8)
        keyClick("x")
        compare(sheet.store.rangeTo, "8", "what cannot be read is not taken")
        compare(part("getRunTo").text, "8")
        compare(part("getRunTo").error, "")
        // An episode of another season cannot be read here: not marked while it is typed;
        // Return marks it.
        keyClick(Qt.Key_Backspace)
        keyClick("s"); keyClick(Qt.Key_3); keyClick("e"); keyClick(Qt.Key_8)
        compare(sheet.store.rangeTo, "s3e8")
        verify(sheet.store.runToBad)
        compare(part("getRunTo").error, "", "not marked while it is typed")
        keyClick(Qt.Key_Return)
        compare(adds(), 0, "Return sends only when the button could")
        verify(part("getRunTo").error !== "", "Return marks the field that cannot be read")
        compare(part("getRunFrom").error, "")
        for (var i = 0; i < 4; ++i) keyClick(Qt.Key_Backspace)
        keyClick(Qt.Key_8)
        compare(part("getRunTo").error, "")
        verify(part("getConfirm").enabled)
        keyClick(Qt.Key_Return)
        compare(adds(), 1, "Return in a field sends")
        compare(lastAdd().args[2].target.metadata.targetKeys, ["S02E06", "S02E07", "S02E08"])
    }

    // S2E7 typed key by key is never called wrong on the way, and the sheet keeps its height;
    // leaving the field with half of one marks it.
    function test_a_run_field_is_marked_only_once_the_keyboard_leaves_it() {
        readySeason({ episodes: mixedSeason() })
        click(choiceRow("range"))
        waitForRendering(sheet.contentItem)
        click(part("getRunFrom"))
        var field = part("getRunFrom")
        var tall = sheet.height
        var keys = ["s", "2", "e", "7"]
        for (var i = 0; i < keys.length; ++i) {
            keyClick(keys[i])
            compare(field.error, "", "not marked after " + sheet.store.rangeFrom)
            compare(sheet.height, tall, "the sheet keeps its height while typed in")
        }
        compare(sheet.store.rangeFrom, "s2e7")
        keyClick(Qt.Key_Backspace)
        compare(sheet.store.rangeFrom, "s2e")
        verify(sheet.store.runFromBad)
        click(part("getRunTo"))
        compare(field.error, "Not an episode", "marked once the keyboard has left it")
        click(field)
        keyClick(Qt.Key_7)
        compare(field.error, "", "typing in it again takes the mark off")
    }

    function test_one_way_to_download_is_named_quietly() {
        readySeason()
        verify(!shown("getSource"))
        verify(shown("getSingleSource"))
        compare(part("getSingleSource").text, sheet.store.singleSourceWords)
        compare(part("getSingleSource").text, "Downloads through Comet.")
        click(part("getCancel"))
        tryCompare(sheet, "visible", false)
        readySeason({ kind: "anime", details: details({ type: "anime" }) })
        verify(shown("getSource"))
        verify(!shown("getSingleSource"))
    }

    // The server answered, but would look for none of the episodes asked for: said as a failure.
    function test_a_press_refused_for_every_episode_is_said_and_can_be_tried_again() {
        readySeason()
        pressConfirm()
        var refused = intent(["S02E07", "S02E08"])
        refused.detail.targets = refused.detail.targets.map(function(one) {
            return { targetKey: one.targetKey, state: "blocked", stateReason: "The show has no air dates yet." }
        })
        refused.blockers = refused.detail.targets.map(function(one) {
            return { targetKey: one.targetKey, reason: "The show has no air dates yet." }
        })
        refused.targetCounts = { pending: 0, searching: 0, submitted: 0, blocked: 2, imported: 0, excluded: 0, total: 2 }
        client.addAnswers(refused)
        client.turn()
        waitForRendering(sheet.contentItem)
        verify(sheet.opened)
        compare(rig.outcomes[0].ok, false)
        verify(shown("getFailure"))
        compare(part("getFailureWords").text, "Could not ask for them.")
        compare(part("getFailureReason").text, "The server said: “The show has no air dates yet”.")
        var button = part("getConfirm")
        compare(button.text, "Try again")
        click(button)
        compare(adds(), 2, "a fresh press")
        verify(!shown("getFailure"))
    }
}
