import QtQuick
import QtQuick.Controls
import QtTest
import Elixir 1.0
import Elixir.Testing 1.0
import "../../src/qml/views" as Views

// A page keeps its place when its data is fetched again: the real Home screen on the real
// library model keeps its cards, its sideways position in each shelf and its place down the
// page. The same for a list on the keyed model that later screens will use.
TestCase {
    id: testCase
    name: "PagesKeepTheirPlace"
    when: windowShown

    LibraryModel { id: libraryModel }

    // Stands in for the app's API client. Home asks it for the library and listens to it.
    QtObject {
        id: apiClient
        property int libraryFetches: 0
        signal scanCompleted()
        signal libraryReceived(var items)
        signal requestFailed(string endpoint, string error)
        function fetchLibrary() { libraryFetches += 1 }
        function runScan(forceMetadata) {}
        function startPlayback(mediaId, fileId) {}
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

    Component {
        id: homeComponent
        Views.HomeView { anchors.fill: parent }
    }

    Component {
        id: keyedListComponent
        Item {
            anchors.fill: parent
            property alias rows: rows
            property alias list: list
            property alias plain: plain
            property alias repeated: repeated

            KeyedListModel {
                id: rows
                fields: ["id", "title", "status"]
            }

            ListView {
                id: list
                width: parent.width
                height: 200
                orientation: ListView.Horizontal
                model: rows
                delegate: Item {
                    required property string id
                    required property string title
                    required property string status
                    required property int index
                    width: 150
                    height: 100
                }
            }

            // A delegate written for a plain list reads `modelData`. It works on the keyed model too.
            ListView {
                id: plain
                y: 220
                width: parent.width
                height: 120
                orientation: ListView.Horizontal
                model: rows
                delegate: Text {
                    required property var modelData
                    width: 150
                    text: modelData.title + " / " + modelData.status
                }
            }

            Row {
                y: 360
                Repeater {
                    id: repeated
                    model: rows
                    delegate: Text {
                        required property string title
                        width: 150
                        text: title
                    }
                }
            }
        }
    }

    function pad(number) { return (number < 10 ? "0" : "") + number }

    // What the server sends, newest first: 24 films, 8 series and 8 anime for 40 items.
    function serverItems(count) {
        var kinds = ["movie", "movie", "series", "movie", "anime"]
        var items = []
        for (var i = 0; i < count; ++i) {
            var item = {
                id: "item-" + i,
                type: kinds[i % 5],
                title: "Title " + i,
                year: 2000 + (i % 20),
                updated_at: "2026-11-20T" + pad(23 - Math.floor(i / 60)) + ":" + pad(59 - (i % 60)) + ":00Z",
                runtime_seconds: 6000,
                poster_url: "qrc:/icons/play.svg",
                backdrop_url: "qrc:/icons/play.svg"
            }
            if (i % 7 === 3) {
                item.playback_state = {
                    resume_seconds: 600 + i, duration_seconds: 6000, watched: false,
                    last_played_at: "2026-11-21T10:" + pad(i) + ":00Z"
                }
            }
            items.push(item)
        }
        return items
    }

    function watched(item, seconds, when) {
        var copy = JSON.parse(JSON.stringify(item))
        copy.playback_state = { resume_seconds: seconds, duration_seconds: 6000, watched: false, last_played_at: when }
        return copy
    }

    // The first item under `item` (searching inside scrolling areas too) that `wanted` accepts.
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

    function findAll(item, wanted, found) {
        if (!item) return found
        if (wanted(item)) found.push(item)
        var groups = [item.children]
        if (item.contentItem && item.contentItem !== item) groups.push(item.contentItem.children)
        for (var g = 0; g < groups.length; ++g) {
            for (var i = 0; i < groups[g].length; ++i) findAll(groups[g][i], wanted, found)
        }
        return found
    }

    // A view takes up row changes when it next lays out. Make every list on the page do that
    // now, then let the page draw, so the checks do not depend on how long a frame takes.
    function settle(home) {
        var lists = findAll(home, function(it) { return it.forceLayout !== undefined && it.itemAtIndex !== undefined }, [])
        for (var i = 0; i < lists.length; ++i) lists[i].forceLayout()
        waitForRendering(home, 300)
        for (var j = 0; j < lists.length; ++j) lists[j].forceLayout()
    }

    function shelfList(home, title) {
        var shelf = find(home, function(it) { return it.title === title && it.cardType !== undefined })
        verify(shelf !== null, "no shelf called " + title)
        var list = find(shelf, function(it) { return it !== shelf && it.orientation === ListView.Horizontal && it.itemAtIndex !== undefined })
        verify(list !== null, "the shelf has no list")
        return list
    }

    function pageOf(home) {
        var page = find(home, function(it) { return it !== home && it.flickableDirection !== undefined && it.itemAtIndex === undefined })
        verify(page !== null, "Home has no scrolling page")
        return page
    }

    // The cards a list has made, each with its index and what it shows.
    function cardsOf(list) {
        var cards = []
        for (var i = 0; i < list.count; ++i) {
            var card = list.itemAtIndex(i)
            if (card) cards.push({ index: i, card: card, mediaId: card.mediaId })
        }
        return cards
    }

    function cardFor(list, mediaId) {
        for (var i = 0; i < list.count; ++i) {
            var card = list.itemAtIndex(i)
            if (card && card.mediaId === mediaId) return card
        }
        return null
    }

    // True when every card in `before` is still the same object showing the same item.
    function sameCards(list, before) {
        for (var i = 0; i < before.length; ++i) {
            var now = cardFor(list, before[i].mediaId)
            if (now === null || now !== before[i].card) return false
        }
        return true
    }

    // Each test starts from its own library. The model is filled before the screen exists, as in
    // the app when Home is opened again.
    function openHome(items, section) {
        libraryModel.searchQuery = ""
        libraryModel.setItems(items)
        var home = createTemporaryObject(homeComponent, host, { sectionFilter: section || "all" })
        verify(home !== null)
        waitForRendering(home)
        return home
    }

    function test_fetching_the_same_library_again_changes_nothing_on_screen() {
        var items = serverItems(40)
        var home = openHome(items)
        var films = shelfList(home, "Recently Added Movies")
        var page = pageOf(home)
        tryCompare(films, "count", 24)

        films.contentX = 1500
        page.contentY = 260
        settle(home)
        var x = films.contentX
        var y = page.contentY
        verify(x > 1000, "the shelf did not scroll")
        var before = cardsOf(films)
        verify(before.length >= 6, "expected several cards, got " + before.length)

        for (var round = 0; round < 3; ++round) {
            libraryModel.setItems(items)
            settle(home)
        }
        verify(sameCards(films, before), "cards were rebuilt by an unchanged fetch")
        compare(films.contentX, x)
        compare(page.contentY, y)
        compare(films.count, 24)
    }

    function test_a_changed_item_updates_its_own_card() {
        var items = serverItems(40)
        var home = openHome(items)
        var films = shelfList(home, "Recently Added Movies")
        tryCompare(films, "count", 24)
        films.contentX = 900
        settle(home)
        var x = films.contentX
        var before = cardsOf(films)
        var middle = before[Math.floor(before.length / 2)]
        var index = libraryModel.indexOfId(middle.mediaId)
        compare(middle.card.progress, 0)

        items[index] = watched(items[index], 3000, "2026-11-25T09:00:00Z")
        items[index].title = "Renamed"
        libraryModel.setItems(items)
        settle(home)

        verify(sameCards(films, before), "cards were rebuilt when one item changed")
        compare(middle.card.progress, 0.5)
        compare(middle.card.title, "Renamed")
        compare(films.contentX, x)
    }

    function test_new_and_removed_items_leave_the_other_cards_alone() {
        var items = serverItems(40)
        var home = openHome(items)
        var films = shelfList(home, "Recently Added Movies")
        var page = pageOf(home)
        tryCompare(films, "count", 24)
        films.contentX = 1500
        page.contentY = 260
        settle(home)
        var before = cardsOf(films)
        var x = films.contentX
        var y = page.contentY

        // A scan found a new film; the server lists it first.
        items.unshift({ id: "new-film", type: "movie", title: "Brand New", year: 2026,
                        updated_at: "2026-11-25T12:00:00Z", runtime_seconds: 5000,
                        poster_url: "qrc:/icons/play.svg", backdrop_url: "qrc:/icons/play.svg" })
        libraryModel.setItems(items)
        settle(home)
        compare(films.count, 25)
        verify(sameCards(films, before), "cards were rebuilt when a film was added")
        compare(page.contentY, y)
        compare(home.heroItem.title, "Brand New")

        // A film is deleted.
        var gone = "item-0"
        verify(libraryModel.indexOfId(gone) >= 0)
        items = items.filter(function(item) { return item.id !== gone })
        var kept = cardsOf(films).filter(function(entry) { return entry.mediaId !== gone })
        libraryModel.setItems(items)
        settle(home)
        compare(films.count, 24)
        verify(sameCards(films, kept), "cards were rebuilt when a film was removed")
        compare(page.contentY, y)
        verify(films.contentX > 1000, "the shelf went back to its start")
        verify(libraryModel.indexOfId(gone) < 0)
    }

    function test_a_different_library_starts_the_shelves_again() {
        // The other side of the promise: when nothing is the same there is nothing to keep, and
        // this also shows that the checks above can tell a rebuilt shelf from a kept one.
        var home = openHome(serverItems(40))
        var films = shelfList(home, "Recently Added Movies")
        tryCompare(films, "count", 24)
        films.contentX = 1500
        settle(home)
        var before = cardsOf(films)

        var other = serverItems(40).map(function(item) { item.id = "other-" + item.id; return item })
        libraryModel.setItems(other)
        settle(home)
        verify(!sameCards(films, before))
        verify(films.contentX < 100, "a new library should start at the beginning")
    }

    function test_continue_watching_gains_and_loses_single_cards() {
        var items = serverItems(40)
        var home = openHome(items)
        var watching = shelfList(home, "Continue Watching")
        tryCompare(watching, "count", 6)   // items 3, 10, 17, 24, 31, 38
        // The first three cards are in view at any window width the test runs at. Cards further
        // along are made when the view fills its buffer, which is not this test's business.
        var before = cardsOf(watching).slice(0, 3)
        compare(before.length, 3)
        compare(before[0].mediaId, "item-38")  // most recently played first

        // Ten minutes of another film: it joins at the front and the six cards stay.
        items[5] = watched(items[5], 600, "2026-11-25T08:00:00Z")
        libraryModel.setItems(items)
        settle(home)
        compare(watching.count, 7)
        compare(watching.itemAtIndex(0).mediaId, "item-5")
        verify(sameCards(watching, before), "Continue Watching was rebuilt when a card joined")

        // An older one is watched again: it goes to the front, and every other card still shows
        // the item it showed before.
        var others = cardsOf(watching).filter(function(entry) { return entry.mediaId !== "item-17" })
        items[17] = watched(items[17], 900, "2026-11-25T09:00:00Z")
        libraryModel.setItems(items)
        settle(home)
        compare(watching.itemAtIndex(0).mediaId, "item-17")
        compare(watching.count, 7)
        verify(sameCards(watching, others), "cards swapped what they show when one item moved to the front")

        // One is finished: only its card goes.
        delete items[24].playback_state
        libraryModel.setItems(items)
        settle(home)
        compare(watching.count, 6)
        verify(cardFor(watching, "item-24") === null)
        verify(sameCards(watching, before.filter(function(entry) {
            return entry.mediaId !== "item-24" && entry.mediaId !== "item-17"
        })))
    }

    function test_a_shelf_with_one_item_survives_that_item_changing_place() {
        // One anime, at the end of the server's list. Scroll to the bottom of Home, where a
        // shelf that vanished for a moment would pull the page up.
        var items = serverItems(40).filter(function(item) { return item.type !== "anime" })
        items.push({ id: "only-anime", type: "anime", title: "The Only One", year: 2020,
                     updated_at: "2026-11-01T10:00:00Z", runtime_seconds: 1400,
                     poster_url: "qrc:/icons/play.svg", backdrop_url: "qrc:/icons/play.svg",
                     playback_state: { resume_seconds: 300, duration_seconds: 1400, watched: false,
                                       last_played_at: "2026-11-02T10:00:00Z" } })
        var home = openHome(items)
        var anime = shelfList(home, "Recently Added Anime")
        var page = pageOf(home)
        tryCompare(anime, "count", 1)
        settle(home)
        page.contentY = page.contentHeight - page.height
        settle(home)
        var y = page.contentY
        verify(y > 200, "Home is not tall enough to scroll")
        var lowest = y
        var shelf = anime.parent.parent
        function watch() { lowest = Math.min(lowest, page.contentY) }
        page.contentYChanged.connect(watch)

        // Watched again: it becomes the first card of Continue Watching, so it is taken out and
        // put back, and the anime shelf holds nothing for an instant.
        items[items.length - 1] = watched(items[items.length - 1], 600, "2026-11-25T10:00:00Z")
        libraryModel.setItems(items)
        settle(home)
        // The server lists it first now.
        items.unshift(items.pop())
        libraryModel.setItems(items)
        settle(home)

        page.contentYChanged.disconnect(watch)
        compare(anime.count, 1)
        verify(shelf.visible)
        compare(page.contentY, y)
        compare(lowest, y)   // the page was never pulled up on the way
        compare(libraryModel.get(0).mediaId, "only-anime")
    }

    function test_a_section_page_keeps_its_grid_and_its_place() {
        var items = serverItems(40)
        var home = openHome(items, "movies")
        var page = pageOf(home)
        var grid = find(home, function(it) { return it.cellWidth !== undefined && it.visible && it.count === 24 })
        verify(grid !== null, "no grid of films")
        tryVerify(function() { return page.contentHeight > page.height + 200 })
        page.contentY = 300
        settle(home)
        var y = page.contentY
        var before = cardsOf(grid)
        compare(before.length, 24)   // the grid makes every card

        libraryModel.setItems(items)
        items[5] = watched(items[5], 1200, "2026-11-25T09:00:00Z")   // a film
        libraryModel.setItems(items)
        settle(home)
        verify(sameCards(grid, before), "the grid was rebuilt")
        compare(page.contentY, y)
        compare(cardFor(grid, "item-5").progress, 0.2)
    }

    function test_the_hero_still_follows_the_first_item() {
        var items = serverItems(12)
        var home = openHome(items)
        compare(home.heroItem.title, "Title 0")
        items[0].title = "A new name"
        libraryModel.setItems(items)
        compare(home.heroItem.title, "A new name")   // same count, the hero is read again
        var first = items.shift()
        items.splice(3, 0, first)                    // the server now lists another item first
        libraryModel.setItems(items)
        compare(home.heroItem.title, "Title 1")
        compare(libraryModel.get(0).mediaId, "item-1")
    }

    function test_home_asks_for_the_library_once_when_it_opens() {
        var before = apiClient.libraryFetches
        var home = openHome(serverItems(12))
        compare(apiClient.libraryFetches, before + 1)
        compare(home.isLoading, true)
        apiClient.libraryReceived([])
        compare(home.isLoading, false)
    }

    function test_keyed_model_keeps_a_lists_items() {
        var view = createTemporaryObject(keyedListComponent, host)
        verify(view !== null)
        compare(view.rows.count, 0)
        view.rows.setItems([
            { id: "a", title: "Alpha", status: "queued" },
            { id: "b", title: "Beta", status: "queued" },
            { id: "c", title: "Gamma", status: "done" }
        ])
        tryCompare(view.list, "count", 3)
        view.list.forceLayout()
        var a = view.list.itemAtIndex(0)
        var b = view.list.itemAtIndex(1)
        var c = view.list.itemAtIndex(2)
        compare(b.title, "Beta")
        compare(view.plain.itemAtIndex(1).text, "Beta / queued")
        var repeatedB = view.repeated.itemAt(1)
        compare(repeatedB.text, "Beta")

        // A refresh with one changed value: the same items, one new value.
        view.rows.setItems([
            { id: "a", title: "Alpha", status: "queued" },
            { id: "b", title: "Beta", status: "running" },
            { id: "c", title: "Gamma", status: "done" }
        ])
        verify(view.list.itemAtIndex(1) === b)
        compare(b.status, "running")
        compare(view.plain.itemAtIndex(1).text, "Beta / running")
        verify(view.repeated.itemAt(1) === repeatedB)

        // A row moves to the front, one leaves and one arrives: the kept rows keep their items.
        view.rows.setItems([
            { id: "c", title: "Gamma", status: "done" },
            { id: "a", title: "Alpha", status: "queued" },
            { id: "d", title: "Delta", status: "queued" }
        ])
        compare(view.list.count, 3)
        view.list.forceLayout()   // a view takes up row changes when it next lays out
        verify(view.list.itemAtIndex(0) === c)
        verify(view.list.itemAtIndex(1) === a)
        compare(c.index, 0)
        compare(view.list.itemAtIndex(2).title, "Delta")
        compare(view.rows.keyed, true)
        compare(view.rows.indexOfKey("d"), 2)
        compare(view.rows.get(1).title, "Alpha")

        // Small changes from a screen.
        verify(view.rows.patch("a", { status: "done" }))
        compare(a.status, "done")
        verify(view.rows.upsert({ id: "e", title: "Epsilon", status: "queued" }))
        compare(view.list.count, 4)
        verify(view.rows.removeKey("c"))
        compare(view.list.count, 3)
        view.list.forceLayout()
        verify(view.list.itemAtIndex(0) === a)
    }
}
