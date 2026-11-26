import QtQuick
import QtQuick.Controls
import QtQuick.Window
import QtTest
import Elixir 1.0
import Elixir.Testing 1.0
import "../../src/qml/glasshouse" as Glasshouse
import "../../src/qml/glasshouse/details" as Details
import "support" as Support

// How the episode rows are built: each row builds only the parts its state shows, a long season
// builds ten rows at once and the rest on the frames after, and the list's sheets and the rows'
// menus are built the first time they are asked for. What matters: nothing a person sees or
// does changes. A part not built yet is built when it is wanted and works the first time; the
// list's height does not jump while its rows are built; Up and Down cross from row to row.
TestCase {
    id: testCase
    name: "GlasshouseDetailsSpeed"
    when: windowShown

    LibraryModel { id: libraryModel }
    Support.DetailsClient { id: apiClient }

    Window {
        id: testWindow
        width: 1100; height: 800
        visible: true
        Item {
            id: host
            anchors.fill: parent
            // What the page gives its parts: a way to show a toast, and where sheets go.
            Item {
                id: fakePage
                anchors.fill: parent
                property var toasts: []
                property Item sheetParent: host
                function toast(text, detail, options) {
                    toasts = toasts.concat([{ text: text, detail: detail, options: options }])
                }
            }
        }
    }

    Component { id: seasonComponent; Details.SeasonStore { } }
    Component { id: listComponent; Details.EpisodeList { x: 20; y: 20; width: 1000; page: fakePage } }
    Component {
        id: rowComponent
        Glasshouse.EpisodeRow {
            x: 20; y: 40; width: 860
            number: 3; title: "The Ledger"; subWords: "47 min"; label: "S2 · E3  The Ledger"
            state: "watched"; trailingWords: "Watched"; tone: "good"; canPlay: true
            menu: [{ id: "about", text: "About this episode" }, { id: "mark", text: "Mark as not watched" }]
        }
    }

    readonly property string seriesId: "fb864c18-73c3-5388-b8ad-a7b93696924f"
    readonly property string season2: "821e1d1c-ae6f-509d-94ca-b3b445009ce3"
    readonly property string season3: "a3b0f6a1-0f43-5f0e-9d2c-3c1f3c1e7a01"

    // ---- the server's shapes ----

    function episode(id, season, number) {
        return {
            id: id, season_number: season, episode_number: number, absolute_episode_number: null,
            title: "Episode " + number, runtime_seconds: 2700,
            description: "Season " + season + ", episode " + number + ".",
            thumbnail_url: null,                         // a picture would be fetched from a server the test does not have
            has_file: true,
            lifecycle: { blockedInElixir: false, canDeleteLocally: true, canBlockInElixir: true, canRestore: false },
            acquisition: { state: "available", label: "Available", message: "Ready to play.", action: "play",
                targetKey: null, subscriptionId: null, releaseId: null }
        }
    }
    function idOf(season, number) { return "s" + season + "-e" + number }
    function many(season, count) {
        var out = []
        for (var i = 1; i <= count; ++i) out.push(episode(idOf(season, i), season, i))
        return out
    }

    // ---- making things ----

    function init() {
        apiClient.forget()
        apiClient.authToken = "token"
        libraryModel.setItems([])
        fakePage.toasts = []
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
        mouseMove(host, 1090, 790)                       // the pointer starts away from everything
    }
    function openSeason() {
        var season = createTemporaryObject(seasonComponent, host, { seriesId: seriesId, seasonId: season2, active: true })
        verify(season !== null)
        return season
    }
    function make(component, properties) {
        var item = createTemporaryObject(component, host, properties || ({}))
        verify(item !== null)
        waitForRendering(item)
        return item
    }
    function named(item, name) {
        var out = []
        function walk(at) {
            if (at.objectName === name) out.push(at)
            for (var i = 0; i < at.children.length; ++i) walk(at.children[i])
        }
        walk(item)
        return out
    }
    function shown(within, name) {
        var item = typeof name === "string" ? findChild(within, name) : name
        verify(item !== null, String(name))
        for (var at = item; at !== null && at !== within; at = at.parent) {
            if (!at.visible) return false
        }
        return within.visible
    }
    // Not on screen: a part built only when its state shows it may not be there at all; if it
    // is there, it or something above it inside `within` is hidden.
    function hidden(within, name) {
        var item = findChild(within, name)
        if (item === null) return true
        for (var at = item; at !== null; at = at.parent) {
            if (at === within) return false
            if (!at.visible) return true
        }
        return true                                      // let go by the row, not yet deleted
    }
    function counted(row) {
        var c = { mark: 0, play: 0, action: 0, retry: 0, picked: [] }
        row.markPressed.connect(function() { c.mark += 1 })
        row.playPressed.connect(function() { c.play += 1 })
        row.actionPressed.connect(function() { c.action += 1 })
        row.retryPressed.connect(function() { c.retry += 1 })
        row.menuPicked.connect(function(id) { c.picked.push(id) })
        return c
    }
    function panelOf(more) {
        return findChild(more.Overlay.overlay, "morePanel")
    }
    // A menu's list is not built until it is first opened. Its panel reaches the overlay only
    // while it is open, so the proof is in the menu's own parts: no list there at all.
    function menuBuilt(more) {
        return findChild(more, "moreMenu") !== null
    }
    // How many of a season's rows are built, after checking that they are the first ones.
    function builtInOrder(list, season, count) {
        var built = 0
        for (var i = 1; i <= count; ++i) {
            if (list.rowItem(idOf(season, i)) === null) break
            built = i
        }
        for (var k = built + 1; k <= count; ++k) {
            verify(list.rowItem(idOf(season, k)) === null, "row " + k + " was built before row " + (built + 1))
        }
        return built
    }

    // ---- one row ----

    function test_a_row_in_the_library_builds_only_what_it_shows() {
        var row = make(rowComponent)
        var c = counted(row)
        // none of what a watched row does not show is there
        compare(findChild(row, "episodeAction"), null)
        compare(findChild(row, "episodeTryAgain"), null)
        compare(findChild(row, "episodeProblem"), null)
        compare(findChild(row, "episodeMarkMissing"), null)
        compare(findChild(row, "episodeMarkBusy"), null)
        compare(findChild(row, "episodePlayBusy"), null)
        compare(findChild(row, "episodeBar"), null)
        compare(findChild(row, "episodeEdge"), null)
        compare(findChild(row, "episodeFocusRing"), null)
        compare(panelOf(findChild(row, "episodeMore")), null)
        verify(!menuBuilt(findChild(row, "episodeMore")))
        compare(findChild(row, "moreMenu"), null)
        verify(shown(row, "episodeMarkWatched"))
        verify(shown(row, "episodePlay"))
        compare(row.height, 58)

        // a problem brings its line, and "Try again" when trying again is offered
        row.problem = "Could not mark this episode. The server did not answer."
        compare(row.height, 58 + 24)
        verify(shown(row, "episodeProblem"))
        verify(hidden(row, "episodeTryAgain"))
        row.canRetry = true
        waitForRendering(row)
        verify(shown(row, "episodeTryAgain"))
        mouseClick(findChild(row, "episodeTryAgain"))
        compare(c.retry, 1)
        compare(c.play, 0)                               // the row did not play as well
        row.problem = ""
        compare(row.height, 58)
        verify(hidden(row, "episodeTryAgain"))

        // the part-way parts
        row.state = "progress"; row.progress = 0.4; row.percentWords = "40%"; row.leftWords = "27 min left"
        verify(shown(row, "episodeBar"))
        verify(shown(row, "episodeEdge"))
        verify(shown(row, "episodeMarkProgress"))
        compare(findChild(row, "episodePercent").text, "40%")

        // not in the library: the dashed ring and the action button, which takes its own press
        row.state = "missing"; row.canPlay = false; row.action = "get"; row.actionWords = "Get"
        waitForRendering(row)
        verify(shown(row, "episodeMarkMissing"))
        verify(shown(row, "episodeAction"))
        verify(hidden(row, "episodePlay"))
        verify(hidden(row, "episodeBar"))
        mouseClick(findChild(row, "episodeAction"))
        compare(c.action, 1)                             // once, not once for the button and once for the row
        row.actionBusy = true
        verify(findChild(row, "episodeAction").busy)
        mouseClick(findChild(row, "episodeAction"))
        compare(c.action, 1)
        row.actionBusy = false

        // the spinners
        row.state = "unwatched"; row.canPlay = true; row.action = ""
        row.markBusy = true
        verify(shown(row, "episodeMarkBusy"))
        row.playBusy = true
        verify(shown(row, "episodePlayBusy"))
        mouseClick(findChild(row, "episodePlay"))
        compare(c.play, 0)                               // a busy play button takes its press, and plays nothing
        row.markBusy = false; row.playBusy = false
        verify(hidden(row, "episodeMarkBusy"))
        verify(hidden(row, "episodePlayBusy"))
        mouseClick(findChild(row, "episodePlay"))
        compare(c.play, 1)

        // the focus ring
        row.forceActiveFocus()
        verify(shown(row, "episodeFocusRing"))
    }

    function test_a_menu_is_built_when_first_opened_from_the_pointer() {
        var row = make(rowComponent)
        var c = counted(row)
        var more = findChild(row, "episodeMore")
        compare(panelOf(more), null)
        verify(!menuBuilt(more))
        more.closeMenu()                                 // nothing to close yet: nothing happens
        verify(!more.open)
        compare(panelOf(more), null)
        verify(!menuBuilt(more))
        mouseMove(row, 400, 20)
        tryVerify(function() { return more.visible })
        mouseClick(findChild(more, "moreButton"))
        tryVerify(function() { return more.open })
        verify(menuBuilt(more))
        var panel = panelOf(more)
        verify(panel !== null)
        var lines = named(panel, "moreOption")
        compare(lines.length, 2)
        compare(panel.hoveredIndex, -1)                  // with the pointer nothing is lit
        mouseClick(lines[1])
        tryVerify(function() { return !more.menuShowing })
        compare(c.picked, ["mark"])
        compare(c.play, 0)
        // opened again, it is the same list
        mouseMove(row, 400, 20)                          // the "…" shows while the pointer is over the row
        tryVerify(function() { return more.visible })
        mouseClick(findChild(more, "moreButton"))
        tryVerify(function() { return more.open })
        verify(panelOf(more) === panel)
        keyClick(Qt.Key_Escape)
        tryVerify(function() { return !more.menuShowing })
        compare(c.picked, ["mark"])
    }

    // The list is built at its first opening, with its entries already there: it must be as wide
    // as its longest entry then, not only from the second opening on.
    function test_a_menu_is_wide_enough_the_first_time_it_opens() {
        var longWords = "Allow hidden episodes again, all of them"
        var row = make(rowComponent, { menu: [{ id: "about", text: "About this episode" }, { id: "long", text: longWords }] })
        var more = findChild(row, "episodeMore")
        verify(!menuBuilt(more))                         // so this is the first opening
        mouseMove(row, 400, 20)
        tryVerify(function() { return more.visible })
        mouseClick(findChild(more, "moreButton"))
        tryVerify(function() { return more.open })
        var panel = panelOf(more)
        verify(panel !== null)
        var texts = named(panel, "moreOptionText")
        compare(texts.length, 2)
        tryVerify(function() { return panel.width > 190 })
        var widest = 0
        for (var i = 0; i < texts.length; ++i) {
            verify(!texts[i].truncated, "cut short at the first opening: " + texts[i].text)
            verify(texts[i].width >= Math.floor(texts[i].implicitWidth), texts[i].text)
            widest = Math.max(widest, texts[i].implicitWidth)
        }
        // Measured in the menu's own font, not the app's. Here the app's font measures wider (it
        // is larger in this window), so a list measured too early comes out too wide rather than
        // cut short, as it was in the app: only the exact width shows it.
        fuzzyCompare(panel.width, Math.max(190, Math.ceil(widest) + 24 + 10), 2)
        keyClick(Qt.Key_Escape)
        tryVerify(function() { return !more.menuShowing })
    }

    function test_a_menu_is_built_when_first_opened_from_the_keyboard_and_gives_it_back() {
        var row = make(rowComponent)
        var c = counted(row)
        var more = findChild(row, "episodeMore")
        compare(panelOf(more), null)
        verify(!menuBuilt(more))
        row.forceActiveFocus()
        keyClick(Qt.Key_M)
        tryVerify(function() { return more.open })
        verify(menuBuilt(more))
        var panel = panelOf(more)
        verify(panel !== null)
        compare(panel.hoveredIndex, 0)                   // from the keyboard the first action is lit
        keyClick(Qt.Key_Down)
        keyClick(Qt.Key_Return)
        tryVerify(function() { return !more.menuShowing })
        compare(c.picked, ["mark"])
        tryVerify(function() { return row.activeFocus })  // the keyboard is back on the row
        keyClick(Qt.Key_M)
        tryVerify(function() { return more.open })
        keyClick(Qt.Key_Escape)
        tryVerify(function() { return !more.menuShowing })
        verify(row.activeFocus)
        compare(c.mark, 0)
        compare(c.play, 0)
    }

    // ---- a long season ----

    function test_a_long_season_builds_ten_rows_at_once_and_the_rest_on_the_frames_after() {
        var season = openSeason()
        var list = make(listComponent, { season: season })
        apiClient.episodesArrive(season2, many(2, 60))
        verify(season.loaded)
        // when the answer has been taken, ten rows are built and the list already has its height
        compare(builtInOrder(list, 2, 60), 10)
        compare(named(list, "episodeRow").length, 10)
        compare(list.rowCount, 60)
        verify(list.showRows)
        verify(!list.showEmpty)
        verify(waitForPolish(testWindow))          // the rows' column lays itself out
        compare(list.implicitHeight, 60 * 58)
        var started = Date.now()
        var seen = [10]
        // The bound is generous, for a machine busy with other work; the frames seen prove the
        // rows were not built in one go.
        while (builtInOrder(list, 2, 60) < 60 && Date.now() - started < 5000) {
            wait(5)
            var now = builtInOrder(list, 2, 60)           // the rows are built in order
            if (now !== seen[seen.length - 1]) seen.push(now)
            compare(list.implicitHeight, 60 * 58)        // and the list's height does not move
        }
        compare(builtInOrder(list, 2, 60), 60, "all sixty, soon after")
        verify(seen.length > 2, "built over several frames: " + seen.join(", "))
        compare(named(list, "episodeRow").length, 60)
        verify(list.rowItem(idOf(2, 60)).last)
        verify(!list.rowItem(idOf(2, 59)).last)
        compare(list.implicitHeight, 60 * 58)
    }

    function test_up_and_down_cross_from_the_tenth_row_to_the_eleventh() {
        var season = openSeason()
        var list = make(listComponent, { season: season })
        apiClient.episodesArrive(season2, many(2, 30))
        compare(list.rowItem(idOf(2, 11)), null)
        tryVerify(function() { return list.rowItem(idOf(2, 30)) !== null })
        var tenth = list.rowItem(idOf(2, 10))
        var eleventh = list.rowItem(idOf(2, 11))
        tryVerify(function() { return tenth.below === eleventh })
        verify(eleventh.above === tenth)
        tenth.forceActiveFocus()
        keyClick(Qt.Key_Down)
        verify(eleventh.activeFocus)
        keyClick(Qt.Key_Up)
        verify(tenth.activeFocus)
        compare(list.rowItem(idOf(2, 30)).below, null)
        compare(list.rowItem(idOf(2, 1)).above, null)
    }

    function test_another_season_builds_ten_of_its_rows_at_once() {
        var season = openSeason()
        var list = make(listComponent, { season: season })
        apiClient.episodesArrive(season2, many(2, 30))
        tryVerify(function() { return list.rowItem(idOf(2, 30)) !== null })
        season.seasonId = season3
        verify(season.loading)
        apiClient.episodesArrive(season3, many(3, 25))
        compare(builtInOrder(list, 3, 25), 10)
        compare(named(list, "episodeRow").length, 10)
        compare(list.rowItem(idOf(2, 1)), null)          // the season left has gone
        verify(waitForPolish(testWindow))
        compare(list.implicitHeight, 25 * 58)
        tryVerify(function() { return builtInOrder(list, 3, 25) === 25 })
        compare(list.implicitHeight, 25 * 58)
        // and a short season is built whole at once
        season.seasonId = season2
        apiClient.episodesArrive(season2, many(2, 8))
        compare(builtInOrder(list, 2, 8), 8)
    }

    function test_a_row_built_late_shows_its_problem_when_a_press_fails() {
        var season = openSeason()
        var list = make(listComponent, { season: season })
        apiClient.episodesArrive(season2, many(2, 60))
        compare(list.rowItem(idOf(2, 50)), null)
        tryVerify(function() { return list.rowItem(idOf(2, 50)) !== null })
        var item = list.rowItem(idOf(2, 50))
        item.markPressed()
        verify(item.markBusy)
        compare(apiClient.last("updateMediaItemWatchState").args.slice(0, 3), [idOf(2, 50), "episode", "watched"])
        apiClient.answer("Connection refused", apiClient.ticketOf("updateMediaItemWatchState"))
        compare(item.problem, "Could not mark this episode. The server did not answer.")
        verify(shown(item, "episodeProblem"))
        verify(shown(item, "episodeTryAgain"))
        compare(item.height, 58 + 24)
        verify(waitForPolish(testWindow))
        compare(list.implicitHeight, 60 * 58 + 24)       // the row's holder grew with it
        item.retryPressed()
        compare(apiClient.calls.filter(function(call) { return call.name === "updateMediaItemWatchState" }).length, 2)
        compare(item.problem, "")
        verify(waitForPolish(testWindow))
        compare(list.implicitHeight, 60 * 58)
    }

    // Whether the keyboard is on `item` or on something inside it.
    function keyboardIn(item) {
        for (var at = testWindow.activeFocusItem; at !== null && at !== undefined; at = at.parent) {
            if (at === item) return true
        }
        return false
    }

    // "Try again" pressed from the keyboard: its line goes while the press is out, but the keyboard
    // stays in the row, so the row's keys still work and a second failure finds it on the button.
    function test_try_again_from_the_keyboard_keeps_the_keyboard_in_the_row() {
        failOnWarning(/./)                               // no warning of any kind
        var season = openSeason()
        var list = make(listComponent, { season: season })
        apiClient.episodesArrive(season2, many(2, 6))
        var item = list.rowItem(idOf(2, 3))
        function marks() { return apiClient.calls.filter(function(call) { return call.name === "updateMediaItemWatchState" }).length }
        item.markPressed()
        apiClient.answer("Connection refused", apiClient.ticketOf("updateMediaItemWatchState"))
        verify(item.canRetry)
        waitForRendering(item)
        item.forceActiveFocus()
        keyClick(Qt.Key_Tab)
        var again = findChild(item, "episodeTryAgain")
        verify(again !== null)
        verify(again.activeFocus, "Tab goes from the row to its Try again")

        keyClick(Qt.Key_Return)
        compare(marks(), 2)
        compare(item.problem, "")
        verify(hidden(item, "episodeTryAgain"))
        verify(keyboardIn(item), "the keyboard is still in the row")
        verify(item.keyboardHere)
        compare(item.height, 58)

        // the second try fails too: the button is back, with the keyboard on it
        apiClient.answer("Connection refused", apiClient.ticketOf("updateMediaItemWatchState"))
        compare(item.problem, "Could not mark this episode. The server did not answer.")
        again = findChild(item, "episodeTryAgain")
        verify(shown(item, again))
        verify(again.activeFocus)
        verify(item.keyboardHere)

        // the third goes well
        keyClick(Qt.Key_Return)
        compare(marks(), 3)
        verify(keyboardIn(item))
        apiClient.markAnswered(idOf(2, 3), "episode", "watched", { watched: true, resume_seconds: 0 })
        compare(item.state, "watched")
        compare(item.problem, "")
        verify(hidden(item, "episodeTryAgain"))
        verify(keyboardIn(item))
        verify(item.keyboardHere)

        // the row's keys still reach it: M opens its menu, Escape gives the keyboard back to the row
        var more = findChild(item, "episodeMore")
        keyClick(Qt.Key_M)
        tryVerify(function() { return more.open })
        keyClick(Qt.Key_Escape)
        tryVerify(function() { return !more.menuShowing })
        verify(item.activeFocus)
        keyClick(Qt.Key_Down)
        verify(list.rowItem(idOf(2, 4)).activeFocus)
        keyClick(Qt.Key_Up)
        verify(item.activeFocus)
        verify(hidden(item, "episodeTryAgain"))
    }

    // ---- the sheets ----

    function test_the_sheets_are_built_when_first_asked_for() {
        var season = openSeason()
        var list = make(listComponent, { season: season })
        apiClient.episodesArrive(season2, many(2, 6))
        // not built: the names hold stand-ins that are not open
        verify(list.deleteSheet.objectName !== "deleteEpisodeSheet")
        verify(list.infoSheet.objectName !== "episodeInfoSheet")
        verify(!list.deleteSheet.opened)
        verify(!list.infoSheet.opened)
        list.deleteSheet.close()                         // nothing is open: closing does nothing
        list.infoSheet.close()
        verify(list.deleteSheet.objectName !== "deleteEpisodeSheet")
        verify(list.infoSheet.objectName !== "episodeInfoSheet")

        list.deleteSheet.ask({ id: idOf(2, 3), label: "S2 · E3  Episode 3", canHide: true })
        var sheet = list.deleteSheet
        compare(sheet.objectName, "deleteEpisodeSheet")
        tryVerify(function() { return sheet.opened })
        compare(sheet.parent, host)
        compare(sheet.title, "Delete S2 · E3?")
        verify(findChild(sheet.contentItem, "deleteEpisodeHide").visible)
        keyClick(Qt.Key_Escape)
        tryVerify(function() { return !sheet.visible })
        list.deleteSheet.ask({ id: idOf(2, 4), label: "S2 · E4  Episode 4", canHide: false })
        verify(list.deleteSheet === sheet)               // asked again: the same sheet
        tryVerify(function() { return sheet.opened })
        compare(sheet.title, "Delete S2 · E4?")
        keyClick(Qt.Key_Escape)
        tryVerify(function() { return !sheet.visible })
        verify(list.infoSheet.objectName !== "episodeInfoSheet")   // the other is still not built

        list.infoSheet.showEpisode({ label: "S2 · E5  Episode 5", subWords: "45 min", description: "", state: "unwatched" })
        var info = list.infoSheet
        compare(info.objectName, "episodeInfoSheet")
        tryVerify(function() { return info.opened })
        compare(info.parent, host)
        compare(info.title, "S2 · E5  Episode 5")
        compare(findChild(info.contentItem, "episodeInfoDescription").text, "No description available.")
        keyClick(Qt.Key_Escape)
        tryVerify(function() { return !info.visible })
        compare(apiClient.calls.filter(function(call) { return call.name !== "fetchEpisodes" }).length, 0)
    }

    function test_the_sheets_open_the_first_time_from_a_rows_menu() {
        var season = openSeason()
        var list = make(listComponent, { season: season })
        apiClient.episodesArrive(season2, many(2, 6))
        var item = list.rowItem(idOf(2, 2))
        item.menuPicked("about")
        tryVerify(function() { return list.infoSheet.opened })
        compare(list.infoSheet.title, "S2 · E2  Episode 2")
        keyClick(Qt.Key_Escape)
        tryVerify(function() { return !list.infoSheet.visible })
        item.menuPicked("delete")
        tryVerify(function() { return list.deleteSheet.opened })
        compare(list.deleteSheet.title, "Delete S2 · E2?")
        keyClick(Qt.Key_Escape)
        tryVerify(function() { return !list.deleteSheet.visible })
        compare(apiClient.sent("deleteEpisode"), 0)
    }

    // The sheets are built by a pick made from the keyboard in a row's own menu: the new sheet
    // takes the keyboard, keeps it after the menu has faded, and gives it back to the row.
    function test_the_sheets_built_from_a_rows_menu_with_the_keyboard_keep_it() {
        failOnWarning(/./)                               // no warning of any kind
        var season = openSeason()
        var list = make(listComponent, { season: season })
        apiClient.episodesArrive(season2, many(2, 6))
        var item = list.rowItem(idOf(2, 2))
        var c = counted(item)
        var more = findChild(item, "episodeMore")
        verify(list.deleteSheet.objectName !== "deleteEpisodeSheet")
        verify(list.infoSheet.objectName !== "episodeInfoSheet")
        var ids = item.menu.map(function(entry) { return entry.id })
        verify(ids.indexOf("delete") > 0)
        compare(ids[0], "about")

        function pickWithKeys(id) {
            item.forceActiveFocus()
            keyClick(Qt.Key_M)
            tryVerify(function() { return more.open })
            compare(panelOf(more).hoveredIndex, 0)       // from the keyboard the first is lit
            for (var n = 0; n < ids.indexOf(id); ++n) keyClick(Qt.Key_Down)
            keyClick(Qt.Key_Return)
        }
        function keepsTheKeyboard(sheet) {
            tryVerify(function() { return sheet.opened })
            tryVerify(function() { return !more.menuShowing })   // the list has faded out
            wait(Glasshouse.Tokens.dPress + 50)
            verify(sheet.activeFocus, "the sheet has the keyboard")
            verify(!item.activeFocus)
            keyClick(Qt.Key_Return)                      // keys meant for the sheet do not reach the row
            keyClick(Qt.Key_Space)
            compare(c.play, 0)
            compare(c.mark, 0)
            verify(sheet.opened)
            keyClick(Qt.Key_Escape)
            tryVerify(function() { return !sheet.visible })
            tryVerify(function() { return item.activeFocus })   // and when it closes the keyboard is back on the row
        }

        pickWithKeys("delete")
        compare(c.picked, ["delete"])
        var sheet = list.deleteSheet
        compare(sheet.objectName, "deleteEpisodeSheet")
        compare(sheet.title, "Delete S2 · E2?")
        keepsTheKeyboard(sheet)
        verify(list.infoSheet.objectName !== "episodeInfoSheet")   // the other is still not built

        pickWithKeys("about")
        compare(c.picked, ["delete", "about"])
        var info = list.infoSheet
        compare(info.objectName, "episodeInfoSheet")
        compare(info.title, "S2 · E2  Episode 2")
        keepsTheKeyboard(info)
        compare(apiClient.sent("deleteEpisode"), 0)
        compare(apiClient.sent("updateMediaItemWatchState"), 0)
    }

    // Another season picked while a long one is still being built: the new season starts again
    // from ten rows, nothing of the old one is left, and the height is the new season's throughout.
    function test_a_season_switched_while_a_long_one_is_being_built() {
        failOnWarning(/./)                               // no warning of any kind
        var season = openSeason()
        var list = make(listComponent, { season: season })
        apiClient.episodesArrive(season2, many(2, 60))
        compare(builtInOrder(list, 2, 60), 10)
        season.seasonId = season3
        verify(season.loading)
        apiClient.episodesArrive(season3, many(3, 25))
        compare(builtInOrder(list, 3, 25), 10)
        compare(named(list, "episodeRow").length, 10)
        compare(list.rowItem(idOf(2, 1)), null)          // nothing of the season left
        compare(list.rowCount, 25)
        verify(waitForPolish(testWindow))
        compare(list.implicitHeight, 25 * 58)
        var started = Date.now()
        while (builtInOrder(list, 3, 25) < 25 && Date.now() - started < 5000) {
            wait(5)
            compare(list.implicitHeight, 25 * 58)
        }
        compare(builtInOrder(list, 3, 25), 25)
        compare(named(list, "episodeRow").length, 25)
        compare(list.implicitHeight, 25 * 58)
        verify(list.rowItem(idOf(3, 25)).last)

        // and back again before the third season has finished
        apiClient.episodesArrive(season3, many(3, 50))
        season.seasonId = season2
        apiClient.episodesArrive(season2, many(2, 40))
        compare(builtInOrder(list, 2, 40), 10)
        compare(list.rowItem(idOf(3, 1)), null)
        verify(waitForPolish(testWindow))
        compare(list.implicitHeight, 40 * 58)
        tryVerify(function() { return builtInOrder(list, 2, 40) === 40 })
        compare(named(list, "episodeRow").length, 40)
        compare(list.implicitHeight, 40 * 58)
    }
}
