import QtQuick
import QtQuick.Window
import QtTest
import Elixir 1.0
import "../../src/qml/glasshouse/details" as Details
import "support" as Support

// The sheet "Fix match…" on the real FixStore and the stand-in client: it keeps the face the
// title's page knows (openForEntry, the title handed in, applied), asks once for the entry's
// detail when it opens, shows each state with its words (loading, could not load, nothing else
// found, no longer waiting, ready), shows what the file could be as the store holds it and only
// asks the store to choose, and applies the choice as one press in the blue button's own Ask:
// busy on that button, the sheet held open while it is out, a failure said under the list with
// "Try again". The client is used unkindly on purpose: ends come a turn after their answer, the
// same detail comes twice, an older request fails after a newer one was sent, and a sign-out
// cuts things off mid-request.
TestCase {
    id: testCase
    name: "GlasshouseFixMatch"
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
            property var told: []
            Support.FindClient { id: apiClient }
            Details.FixMatchSheet {
                id: sheet
                active: true
                mediaId: "303c78f5-f9c9-5d71-b6a2-1271877218cf"
                kind: "movie"
                mediaTitle: "The Long Tide"
                year: 2024
                fileCount: 2
                loadLimit: 400
                askLimit: 600
                onApplied: function(words) { rig.told = rig.told.concat([words]) }
            }
        }
    }

    property var rig: null
    property var client: null
    property var sheet: null

    function init() {
        rig = createTemporaryObject(rigMaker, host)
        verify(rig !== null)
        client = rig.client
        sheet = rig.sheet
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
    }
    function cleanup() {
        testWindow.height = 900
    }

    // ---- the sample server's shapes (S11/review), as the store's own test has them ----

    readonly property string entryId: "97ce1e80-137a-5170-b8c1-02cbe2f35f01"
    readonly property string otherId: "5d2a0c11-7b3e-4f7a-9e65-1f0e8c2b4a90"

    function queueEntry(id) {
        return { id: id || entryId, media_file_id: "af6681d3-221a-5b57-8e75-0834abce6bb5", status: "pending",
                 confidence: 0.58, path: "/srv/elixir/media/Movies/lt.2024.2160p.mkv" }
    }
    function noIds() {
        return { imdb: null, tvdbSeries: null, tvdbMovie: null, anilist: null, anidb: null, mal: null, kitsu: null, tmdb: null }
    }
    function hypothesis(index, title, year, ids, score, kind) {
        return {
            hintIndex: 0, candidateIndex: index,
            candidate: { provider: "cinemeta", kind: kind || "movie", ids: Object.assign(noIds(), ids), title: title,
                         altTitles: [], year: year, score: score },
            score: score
        }
    }
    function detail(change) {
        return Object.assign({
            id: entryId, media_file_id: "af6681d3-221a-5b57-8e75-0834abce6bb5", status: "pending", confidence: 0.58,
            candidates: { hypotheses: [
                hypothesis(0, "The Long Tide", 2024, { imdb: "tt9900100", tmdb: "900100" }, 0.58),
                hypothesis(1, "Lighthouse Road", 2025, { imdb: "tt9800500", tmdb: "910500" }, 0.52),
                hypothesis(2, "Tidewater", 2019, { imdb: "tt9700300" }, 0.41)
            ] },
            file: { id: "af6681d3-221a-5b57-8e75-0834abce6bb5", path: "/srv/elixir/media/Movies/lt.2024.2160p.mkv",
                    scan_state: "ok", size_bytes: 21474836480 },
            current_match: { id: "303c78f5-f9c9-5d71-b6a2-1271877218cf", kind: "movie", title: "The Long Tide", year: 2024 }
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
    function click(item) {
        verify(item !== null && item !== undefined)
        verify(waitForPolish(testWindow))
        waitForRendering(sheet.contentItem)
        mouseClick(item)
    }
    // The rows built, in their order in the list (a ListView makes them in no particular order).
    function rows() {
        return findAll(part("fixChoices"), "choiceRow").sort(function(a, b) { return a.index - b.index })
    }
    function rowTitled(title) {
        var all = rows()
        for (var i = 0; i < all.length; ++i) {
            if (all[i].titleText === title) return all[i]
        }
        return null
    }
    function details() { return client.sentTo("/api/v1/library/review/queue/" + entryId) - applies() }
    function applies() { return client.sentTo("/api/v1/library/review/queue/" + entryId + "/apply") }

    function openEntry(id) {
        sheet.openForEntry(client.foreign(queueEntry(id)))
        tryCompare(sheet, "opened", true)
        waitForRendering(sheet.contentItem)
    }
    function readyEntry(given) {
        openEntry()
        client.detailArrives(given === undefined ? detail() : given)
        client.turn()
        compare(sheet.store.stage, given !== undefined && given.candidates && given.candidates.hypotheses
                && given.candidates.hypotheses.length === 0 ? "empty" : "ready")
        waitForRendering(sheet.contentItem)
    }
    function chooseRoad() {
        click(rowTitled("Lighthouse Road"))
        verify(rowTitled("Lighthouse Road").chosen)
    }
    function pressUse() {
        var button = part("fixUse")
        verify(button.enabled)
        click(button)
    }

    // ---- opening and the detail ----

    function test_it_opens_on_the_entry_says_it_is_loading_and_lists_what_it_could_be() {
        verify(!sheet.opened)
        compare(client.sent("fetchReviewQueueDetail"), 0)
        sheet.openForEntry(client.foreign(queueEntry()))
        tryCompare(sheet, "opened", true)
        compare(details(), 1)
        verify(client.lastRequest("reviewDetail").ticket !== 0, "asked under the store's own ticket")
        waitForRendering(sheet.contentItem)
        compare(part("sheetTitle").text, "Which title is this file?")
        compare(part("sheetSubtitle").text, "lt.2024.2160p.mkv")
        verify(shown("fixLoading"))
        compare(part("fixLoadingWords").text, "Loading what it could be…")
        verify(!shown("fixMatchedRow"))
        verify(!shown("fixChoices"))
        verify(shown("fixUse"))
        compare(part("fixUse").text, "Use this title")
        verify(!part("fixUse").enabled, "the button waits until the list is in")
        compare(part("fixLeave").text, "Leave it")
        tryVerify(function() { return part("fixLeave").activeFocus }, 1000, "Leave it has the keyboard while it loads")

        // A detail of another entry is not taken.
        client.reviewDetailReceived(detail({ id: otherId }))
        verify(shown("fixLoading"))
        client.detailArrives(detail())
        client.turn()
        waitForRendering(sheet.contentItem)
        verify(!shown("fixLoading"))
        compare(part("sheetSubtitle").text, "lt.2024.2160p.mkv · 20 GB")
        compare(part("fixMatchedLabel").text, "Matched to now")
        compare(part("fixMatched").text, "The Long Tide · 2024")
        compare(part("fixListLabel").text, "What it could be")
        compare(rows().map(function(row) { return row.titleText }), ["The Long Tide", "Lighthouse Road", "Tidewater"])
        compare(rows()[0].detailText, "Movie · 2024")
        // The first is the title it is matched to now: marked so, and no other is the best guess.
        verify(rows()[0].badged)
        compare(find(rows()[0], "choiceBadgeText").text, "Matched to now")
        verify(!rows()[1].badged)
        verify(rows().every(function(row) { return !row.chosen }), "nothing is chosen for the person")
        verify(!part("fixUse").enabled)
        compare(part("fixEffect").text, "Elixir will take everything filed under The Long Tide to be the title you choose: "
                + "both of its files now, and this file on every later scan. This cannot be undone from here.")
        compare(part("fixEffectIcon").name, "info")
        verify(!shown("fixFailure"))
        tryVerify(function() { return part("fixChoices").activeFocus }, 1000, "the list takes the keyboard once it is in")
    }

    function test_the_sentence_counts_the_title_s_files() {
        readyEntry()
        sheet.fileCount = 1
        compare(part("fixEffect").text, "Elixir will take everything filed under The Long Tide to be the title you choose: "
                + "its one file now, and this file on every later scan. This cannot be undone from here.")
        sheet.fileCount = 3
        verify(part("fixEffect").text.indexOf("all 3 of its files") > 0)
        sheet.fileCount = 0
        verify(part("fixEffect").text.indexOf("all of its files") > 0)
        compare(sheet.store.year, 2024)
    }

    function test_a_choice_of_another_kind_is_dimmed_with_its_reason() {
        var given = detail()
        given.candidates.hypotheses.push(hypothesis(3, "Long Tide", 2023, { tvdbSeries: "380001" }, 0.3, "series"))
        readyEntry(given)
        var other = rowTitled("Long Tide")
        verify(other.off)
        compare(other.detailText, "A different kind of title: cannot be used here.")
        compare(find(other, "choiceBody").opacity, 0.45)
        click(other)
        verify(!other.chosen)
        compare(sheet.store.chosenKey, "")
        verify(!part("fixUse").enabled)
    }

    // title-n3: two titles of one name and year are told apart on screen by the id each is known
    // by, on the row's one line under its title.
    function test_two_titles_of_one_name_show_their_ids() {
        readyEntry(detail({ candidates: { hypotheses: [
            hypothesis(0, "Ghosts", 2021, { imdb: "tt1234567" }, 0.6),
            hypothesis(1, "Ghosts", 2021, { imdb: "tt7654321" }, 0.5),
            hypothesis(2, "Tidewater", 2019, { imdb: "tt9700300" }, 0.4)
        ] } }))
        var shownRows = rows()
        compare(shownRows.length, 3)
        compare(shownRows.map(function(row) { return row.detailText }),
                ["Movie · 2021 · IMDb tt1234567", "Movie · 2021 · IMDb tt7654321", "Movie · 2019"])
        for (var i = 0; i < shownRows.length; ++i) {
            var line = find(shownRows[i], "choiceDetail")
            verify(line.visible)
            compare(line.lineCount, 1)
        }
    }

    function test_nothing_else_found() {
        readyEntry(detail({ candidates: { hypotheses: [] } }))
        verify(shown("fixEmpty"))
        compare(part("fixEmpty").text, "Elixir found no other title for this file.")
        compare(part("fixMatched").text, "The Long Tide · 2024")
        verify(!shown("fixChoices"))
        verify(!shown("fixUse"), "only Leave it")
        verify(shown("fixLeave"))
    }

    function test_a_file_filed_under_nothing_cannot_be_changed_here() {
        readyEntry(detail({ current_match: null }))
        compare(part("fixMatched").text, "Not matched to any title yet")
        compare(part("fixEffect").text, "This file is not filed under any title, so there is nothing here to change.")
        chooseRoad()
        verify(!part("fixUse").enabled)
    }

    function test_the_list_could_not_be_loaded_and_try_again() {
        openEntry()
        client.detailFails("Connection timed out", undefined, { status: 0 })
        client.turn()
        waitForRendering(sheet.contentItem)
        verify(shown("fixLoadFailed"))
        compare(part("fixLoadFailedWords").text, "Could not load what it could be.")
        compare(part("fixLoadReason").text, "The server did not answer.")
        verify(!shown("fixUse"), "only Leave it")
        verify(!shown("fixMatchedRow"))
        click(part("fixLoadRetry"))
        compare(details(), 2)
        waitForRendering(sheet.contentItem)
        verify(shown("fixLoading"))
        client.detailArrives(detail())
        client.turn()
        waitForRendering(sheet.contentItem)
        verify(shown("fixChoices"))
    }

    function test_a_detail_that_never_comes_is_given_up() {
        openEntry()
        tryVerify(function() { return shown("fixLoadFailed") }, 3000)
        compare(part("fixLoadReason").text, "The server did not answer.")
        compare(details(), 1, "nothing more until asked")
    }

    function test_an_older_request_failing_after_a_newer_one_says_nothing() {
        openEntry()
        var first = client.lastRequest("reviewDetail")
        click(part("fixLeave"))
        tryCompare(sheet, "visible", false)
        openEntry(otherId)
        compare(client.sentTo("/api/v1/library/review/queue/" + otherId), 1)
        client.detailFails("Connection timed out", first.id, { status: 0 })
        client.turn()
        waitForRendering(sheet.contentItem)
        verify(shown("fixLoading"), "the late failure is not this entry's")
        verify(!shown("fixLoadFailed"))
    }

    function test_the_same_detail_twice_keeps_the_choice() {
        readyEntry()
        chooseRoad()
        click(part("fixLeave"))
        tryCompare(sheet, "visible", false)
        verify(!sheet.store.isOpen)
        openEntry()
        compare(details(), 2, "asked again")
        verify(shown("fixChoices"), "what is in stays shown")
        verify(rowTitled("Lighthouse Road").chosen)
        client.detailArrives(detail())
        client.turn()
        waitForRendering(sheet.contentItem)
        verify(rowTitled("Lighthouse Road").chosen, "the choice is the person's")
        verify(part("fixUse").enabled)
    }

    function test_nothing_is_asked_while_hidden() {
        sheet.active = false
        openEntry()
        verify(shown("fixLoading"))
        compare(details(), 0)
        sheet.active = true
        compare(details(), 1)
    }

    // ---- the press ----

    function test_use_this_title_is_one_press_busy_on_its_button_and_closes_with_the_notice() {
        readyEntry()
        chooseRoad()
        pressUse()
        compare(applies(), 1)
        var request = client.lastRequest("applyMatch")
        verify(request.ticket !== 0)
        compare(request.ticket, sheet.applying.ticket, "under the button's own ticket")
        compare(client.last("applyReviewMatch").args[0], entryId)
        compare(client.last("applyReviewMatch").args[1], "movie")
        compare(request.body, { library_type: "movie", external_ids: { imdb: "tt9800500", tmdb: "910500" } })
        var button = part("fixUse")
        verify(button.busy)
        verify(sheet.busy)
        verify(!part("fixLeave").enabled)
        verify(!part("sheetClose").enabled)
        verify(!part("fixChoices").live, "the choices are greyed")
        mouseClick(button)
        sheet.send()
        compare(applies(), 1, "a second press sends nothing")
        keyClick(Qt.Key_Escape)
        wait(50)
        verify(sheet.opened, "it cannot be closed while its press is out")

        client.matchApplied()
        verify(sheet.opened, "nothing is taken before the client's turn")
        compare(rig.told.length, 0)
        client.turn()
        tryCompare(sheet, "visible", false)
        compare(rig.told, ["The Long Tide is now taken to be Lighthouse Road."])
        wait(20)
        compare(rig.told.length, 1, "told once")
        // The entry has left the server's list: opened again from an older list, it says so.
        openEntry()
        verify(shown("fixGone"))
        compare(part("fixGoneWords").text, "This file no longer waits for a choice.")
        verify(!shown("fixUse"))
        compare(details(), 1)
    }

    function test_a_failure_is_said_under_the_list_and_tried_again() {
        readyEntry()
        chooseRoad()
        pressUse()
        client.matchFails("Connection timed out", undefined, { status: 0 })
        client.turn()
        waitForRendering(sheet.contentItem)
        verify(sheet.opened)
        verify(shown("fixFailure"))
        compare(part("fixFailureWords").text, "Could not use this title. The server did not answer.")
        var button = part("fixUse")
        compare(button.text, "Try again")
        compare(button.icon, "refresh")
        verify(!button.busy)
        verify(part("fixLeave").enabled)
        compare(rig.told.length, 0)
        click(button)
        compare(applies(), 2)
        var bodies = client.requests.filter(function(one) { return one.kind === "applyMatch" })
                                    .map(function(one) { return JSON.stringify(one.body) })
        compare(bodies[1], bodies[0], "the same again")
        verify(!shown("fixFailure"))
        client.matchApplied()
        client.turn()
        tryCompare(sheet, "visible", false)
        compare(rig.told, ["The Long Tide is now taken to be Lighthouse Road."])
    }

    function test_a_changed_choice_after_a_failure_names_the_deed_again() {
        readyEntry()
        chooseRoad()
        pressUse()
        client.matchFails("library_type does not match current media item", undefined, { status: 400 })
        client.turn()
        waitForRendering(sheet.contentItem)
        compare(part("fixFailureWords").text, "Could not use this title. This file is filed under a different kind of title.")
        click(rowTitled("Tidewater"))
        waitForRendering(sheet.contentItem)
        verify(!shown("fixFailure"))
        compare(part("fixUse").text, "Use this title")
        click(part("fixUse"))
        compare(client.lastRequest("applyMatch").body.external_ids, { imdb: "tt9700300" })
    }

    function test_a_press_that_gets_no_answer_is_given_up_and_a_late_answer_still_counts() {
        readyEntry()
        chooseRoad()
        pressUse()
        tryVerify(function() { return shown("fixFailure") }, 3000)
        compare(part("fixFailureWords").text, "No answer came. Check whether it happened before you try again.")
        verify(part("fixLeave").enabled)
        client.matchApplied()
        client.turn()
        tryCompare(sheet, "visible", false)
        compare(rig.told, ["The Long Tide is now taken to be Lighthouse Road."])
    }

    function test_a_sign_out_mid_press_closes_and_says_nothing() {
        readyEntry()
        chooseRoad()
        pressUse()
        client.signOut()
        tryCompare(sheet, "visible", false)
        client.turn()
        verify(!part("fixUse").busy)
        verify(!shown("fixFailure"))
        compare(rig.told.length, 0)
        client.authToken = "token-2"
        compare(details(), 1, "signing in again asks nothing")
        verify(!sheet.opened)
    }

    function test_the_keyboard_chooses_and_uses() {
        readyEntry()
        tryVerify(function() { return part("fixChoices").activeFocus }, 1000)
        keyClick(Qt.Key_Down)
        keyClick(Qt.Key_Space)
        verify(rowTitled("Lighthouse Road").chosen)
        for (var i = 0; i < 4 && !part("fixUse").activeFocus; ++i) {
            keyClick(Qt.Key_Tab)
        }
        verify(part("fixUse").activeFocus, "Tab reaches the button")
        keyClick(Qt.Key_Return)
        compare(applies(), 1)
    }

    function test_leave_it_and_escape_close_through_the_store_and_a_failure_is_forgotten() {
        readyEntry()
        chooseRoad()
        pressUse()
        client.matchFails("Connection timed out", undefined, { status: 0 })
        client.turn()
        waitForRendering(sheet.contentItem)
        click(part("fixLeave"))
        tryCompare(sheet, "visible", false)
        verify(!sheet.store.isOpen)
        openEntry()
        verify(!shown("fixFailure"))
        compare(part("fixUse").text, "Use this title")
        keyClick(Qt.Key_Escape)
        tryCompare(sheet, "visible", false)
        verify(!sheet.store.isOpen)
    }

    // ---- the title it is matched to now, a long list, the sentence in sight ----

    function test_the_title_matched_to_now_is_marked_and_kept() {
        readyEntry()
        var now = rowTitled("The Long Tide")
        compare(find(now, "choiceBadgeText").text, "Matched to now")
        click(now)
        verify(rowTitled("The Long Tide").chosen)
        compare(part("fixUse").text, sheet.store.buttonWords)
        compare(part("fixUse").text, "Keep this title")
        compare(part("fixEffect").text, sheet.store.effectWords)
        verify(part("fixEffect").text.indexOf("Elixir will keep The Long Tide") === 0)
        chooseRoad()
        compare(part("fixUse").text, "Use this title")
        click(rowTitled("The Long Tide"))
        pressUse()
        client.matchApplied()
        client.turn()
        tryCompare(sheet, "visible", false)
        compare(rig.told, ["The Long Tide is kept as it is."])
    }

    function many(count) {
        var out = []
        for (var i = 0; i < count; ++i) {
            out.push(hypothesis(i, "Title " + i, 1990 + i, { imdb: "tt98" + (10000 + i) }, 0.5 - i / 100))
        }
        return detail({ candidates: { hypotheses: out } })
    }

    function test_a_long_list_builds_only_what_is_in_sight() {
        readyEntry(many(25))
        var list = part("fixChoices")
        compare(list.count, 25)
        compare(list.height, Math.round(5.5 * 54), "five and a half rows, then it scrolls")
        var built = rows().length
        verify(built < 12, "built " + built + " rows")
        // The keyboard goes down it and the lit row is kept in sight.
        list.forceActiveFocus()
        for (var i = 0; i < 20; ++i) keyClick(Qt.Key_Down)
        compare(list.lit, 20)
        waitForRendering(list)
        var lit = rowTitled("Title 20")
        verify(lit !== null)
        var top = lit.mapToItem(list, 0, 0).y
        verify(top >= -1 && top + lit.height <= list.height + 1)
    }

    function test_what_using_a_title_does_stays_in_sight() {
        testWindow.height = 720
        readyEntry(many(10))
        var item = part("fixEffect")
        var body = part("sheetBody")
        for (var up = item; up !== null; up = up.parent) {
            verify(up !== body, "the sentence is inside the part that scrolls")
        }
        verify(waitForPolish(testWindow))
        var y = item.mapToItem(sheet.contentItem, 0, 0).y
        var foot = part("fixUse").mapToItem(sheet.contentItem, 0, 0).y
        verify(y >= body.y + body.height - 1 && y + item.height <= foot, "between the list and the buttons")
        verify(sheet.y >= 0 && sheet.y + sheet.height <= testWindow.height)
        // The failure line too.
        click(rowTitled("Title 1"))
        pressUse()
        client.matchFails("Connection timed out", undefined, { status: 0 })
        client.turn()
        verify(shown("fixFailure"))
        var failure = part("fixFailure")
        for (up = failure; up !== null; up = up.parent) {
            verify(up !== body, "the failure is inside the part that scrolls")
        }
    }
}
