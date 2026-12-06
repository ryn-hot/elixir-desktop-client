import QtQuick
import QtQuick.Controls
import QtQuick.Window
import QtTest
import Elixir 1.0
import Elixir.Testing 1.0
import "../../src/qml/glasshouse" as Glasshouse
import "../../src/qml/glasshouse/downloads" as Downloads
import "support" as Support

// The whole Downloads page of the Glasshouse look, on the real store and parts, the stand-in
// client, the real library model and a stand-in frame: what it asks when it opens and when it is
// shown again, every group, row and word on the sample list, rows kept in place while the shared
// list keeps arriving, the tabs and the search, a row opened into its parts, every kind of the
// server's actions from the button and from the "…" (one request, busy on that row, the toast,
// the failure under the row, the question first), what a row opens, the download a title's page
// opened this for, the first load, a failed load, the empty page, the protection card, a long
// list built ten rows at a time, and Up and Down across the groups.
TestCase {
    id: testCase
    name: "GlasshouseDownloads"
    when: windowShown
    // The tests' own picture: a file of the tests, so that no test leans on the app's resources.
    readonly property string standInPicture: Qt.resolvedUrl("support/stand-in-picture.svg")

    LibraryModel { id: libraryModel }
    Support.DownloadsClient { id: apiClient }

    Window {
        id: testWindow
        width: 1280; height: 1400
        visible: true
        Item { id: host; anchors.fill: parent }
    }

    // What the page reads of the frame: its toasts, and the add-on pages it was asked to open.
    QtObject {
        id: standInFrame
        property var toasts: []
        property var openedAddons: []
        function openAddon(id) { openedAddons = openedAddons.concat([id]) }
        function toast(text, detail, options) {
            toasts = toasts.concat([{ text: text, detail: detail, options: options || ({}) }])
        }
        function lastToast() { return toasts.length > 0 ? toasts[toasts.length - 1] : null }
    }
    Component {
        id: stackComponent
        StackView {
            property var frame: standInFrame
            property var detailsPage: detailsStandIn
            anchors.fill: parent
        }
    }
    Component { id: baseComponent; Item { objectName: "basePage" } }
    Component { id: pageComponent; Downloads.DownloadsPage { } }
    // Stand-ins for the pages a row opens.
    Component {
        id: reviewStandIn
        Item { objectName: "reviewStandIn"; property StackView stackView: null; property string releaseId: "unset"; property string subscriptionId: "unset" }
    }
    Component {
        id: detailsStandIn
        Item { objectName: "detailsStandIn"; property StackView stackView: null; property string mediaId: "" }
    }

    readonly property string salt: "6fc1fdcf-02d6-5d15-9622-072660876412"
    readonly property string ember: "e0af490f-b081-5888-a65b-2c9767d9b8c2"
    readonly property string small: "890de1ad-1ad8-51ed-9f2e-016de4c4f08f"
    readonly property string iron: "3b92b061-0ccb-5af3-840d-c3a8ad5bfaeb"
    readonly property string halcyon: "45d9f0f4-7b21-59fd-8504-f2f5d8241cc9"
    readonly property string winter: "1cdb6806-e210-576a-b72b-a7f085d4cd20"
    readonly property string nine: "b48c911f-85b9-5726-bc78-967b8a08e495"
    readonly property string ironRelease: "e47370d8-16b8-5542-ab99-b0d8d6deb07f"

    // ---- the sample server's list, shapes as it sends them ----

    function evidence(extra) {
        return [{ label: "Source", value: "Torrentio (torrentio_stremio)", tone: "neutral" }].concat(extra || [])
    }
    function removeAction(id) {
        return { id: "remove_acquisition_request", label: "Remove request", kind: "secondary",
                 confirmText: "Remove this acquisition request from the active queue? History is preserved.",
                 subscriptionId: id, cancelMode: "dismiss" }
    }
    function cancelAction(id) {
        return { id: "cancel_acquisition_downloads", label: "Cancel download", kind: "danger",
                 confirmText: "Cancel active download work and remove this acquisition request? Imported library files are not deleted.",
                 subscriptionId: id, cancelMode: "cancel_downloads" }
    }
    function transfer(id, title, downloadId, releaseId, change) {
        return Object.assign({
            id: id, title: title, releaseId: releaseId, downloadId: downloadId,
            sourceProviderLabel: "Torrentio (torrentio_stremio)",
            routeProviderLabel: "Torrent downloader (qbittorrent)", routeLogicalId: "downloaders.torrent.default",
            subtitle: title + " · 1080p", status: "downloading", phase: "downloading", phaseLabel: "Downloading",
            headline: "Downloading via Protected torrent downloader.",
            downloaderLabel: "Protected torrent downloader"
        }, change || ({}))
    }
    function waitingPart(id, title, phase) {
        return { id: id, title: title, status: "pending", phase: phase || "requested",
                 phaseLabel: phase === "finding_another_release" ? "Finding another release" : "Requested",
                 headline: phase === "finding_another_release" ? "Trying next release." : "Waiting for source search.",
                 progressPercent: null, etaSeconds: null }
    }
    property double saltDone: 9771050598
    function saltwaterParts() {
        var out = []
        for (var i = 1; i <= 6; ++i) {
            out.push(transfer("salt-part-" + i, "S01E0" + i, "salt-download", "salt-release", {
                progressPercent: 62.0, etaSeconds: 360, sizeBytes: 15784004812, downloadedBytes: testCase.saltDone,
                downloadRateBps: 11200000, connectedSeeds: 14, connectedPeers: 6, knownSeeds: 212, knownPeers: 41,
                availability: 18.4 }))
        }
        out.push(waitingPart("salt-part-7", "S01E07"))
        out.push(waitingPart("salt-part-8", "S01E08"))
        return out
    }
    function halcyonParts() {
        var out = [waitingPart("halcyon-part-1", "S02E01", "finding_another_release")]
        for (var i = 2; i <= 12; ++i) {
            out.push(waitingPart("halcyon-part-" + i, "S02E" + (i < 10 ? "0" : "") + i))
        }
        return out
    }
    function common(id, title, type, year) {
        return { intentId: id, title: title, mediaType: type, year: year,
                 managerLabel: "Torrentio (torrentio_stremio)", source: "acquisition_subscription" }
    }
    function sampleItems() {
        return [
            Object.assign(common(salt, "Saltwater Kings", "tv", 2021), {
                requestLabel: "Monitored acquisition", phase: "downloading", phaseLabel: "Downloading",
                headline: "6 transfers downloading.", targetCount: 8,
                evidence: evidence([{ label: "Targets", value: "8", tone: "neutral" }]),
                actions: [{ id: "open_show", label: "Open show", navigateView: "media_detail", navigateMediaItemId: "m-salt" },
                          { id: "retry_missing", label: "Retry missing", subscriptionId: salt },
                          cancelAction(salt), removeAction(salt)],
                progressPercent: 46.5, etaSeconds: 360, downloaderLabel: "Protected torrent downloader",
                children: saltwaterParts() }),
            Object.assign(common(ember, "Ember Street", "tv", 2024), {
                requestLabel: "One-time episode request", phase: "downloading", phaseLabel: "Downloading",
                headline: "1 transfer downloading.", targetCount: 1, evidence: evidence(),
                actions: [cancelAction(ember)], progressPercent: 18.0, etaSeconds: 840,
                children: [transfer("ember-part", "S01E05", "ember-download", "ember-release", {
                    progressPercent: 18.0, sizeBytes: 2254857830, downloadedBytes: 429496729, downloadRateBps: 4600000,
                    connectedSeeds: 9, connectedPeers: 3 })] }),
            Object.assign(common(small, "Small Hours", "movies", 2021), {
                requestLabel: "One-time movie request", phase: "importing", phaseLabel: "Importing",
                headline: "1 transfer importing.", targetCount: 1, evidence: evidence(),
                actions: [cancelAction(small)], progressPercent: 100.0,
                children: [transfer("small-part", "Small.Hours.2021.1080p.WEB.x264-STANDIN", "small-download", "small-release", {
                    status: "importing", phase: "importing", phaseLabel: "Importing", progressPercent: 100.0 })] }),
            Object.assign(common(iron, "Iron Meadow", "movies", 2017), {
                requestLabel: "One-time movie request", phase: "needs_attention", phaseLabel: "Needs attention",
                headline: "1 transfer need attention.", targetCount: 1,
                blocker: { code: "source_target_blocked", title: "Acquisition needs attention",
                           detail: "The release stalled and is waiting for the user to approve it, pick files, or find another copy.",
                           severity: "warning" },
                evidence: evidence([{ label: "Failed", value: "1", tone: "warning" }]),
                actions: [
                    { id: "find_another_release", label: "Find another release", kind: "secondary",
                      confirmText: "Search for another release for the affected target?", releaseId: ironRelease,
                      subscriptionId: iron, retryMode: "source_discovery" },
                    { id: "retry_missing", label: "Retry missing", kind: "secondary",
                      confirmText: "Retry missing or failed targets from this acquisition request? Imported files are not touched.",
                      subscriptionId: iron, retryMode: "missing_targets" },
                    removeAction(iron)
                ],
                progressPercent: 37.0, etaSeconds: 8640000,
                children: [transfer("iron-part", "Iron.Meadow.2017.1080p.WEB.x264-STANDIN", "iron-download", ironRelease, {
                    status: "stalledDL", phase: "needs_attention", phaseLabel: "Needs attention",
                    blocker: { code: "source_target_blocked", title: "Acquisition needs attention",
                               detail: "The release stalled and is waiting for the user to approve it, pick files, or find another copy." },
                    progressPercent: 37.0, sizeBytes: 6335076761, downloadedBytes: 2362232012, downloadRateBps: 0,
                    connectedSeeds: 0, connectedPeers: 0 })] }),
            Object.assign(common(halcyon, "Halcyon Run", "anime", 2022), {
                requestLabel: "Monitored acquisition", phase: "requested", phaseLabel: "Requested",
                headline: "Waiting for source search.", targetCount: 12, evidence: evidence(),
                actions: [removeAction(halcyon)], children: halcyonParts() }),
            Object.assign(common(winter, "Winter Almanac", "tv", 2023), {
                requestLabel: "One-time episode request", phase: "requested", phaseLabel: "Requested",
                headline: "Waiting for source search.", targetCount: 1, evidence: evidence(),
                actions: [removeAction(winter)], children: [waitingPart("winter-part", "S01E09")] }),
            Object.assign(common(nine, "Nine Rivers", "movies", 2018), {
                mediaItemId: "lib-nine", requestLabel: "One-time movie request", phase: "completed", phaseLabel: "Downloaded",
                headline: "All targets imported.", targetCount: 1,
                evidence: evidence([{ label: "Imported", value: "1", tone: "success" }]),
                actions: [removeAction(nine)],
                children: [transfer("nine-part", "Nine.Rivers.2018.1080p.WEB.x264-STANDIN", "nine-download", "nine-release", {
                    status: "imported", phase: "completed", phaseLabel: "Downloaded", progressPercent: 100.0 })] })
        ]
    }
    property int tick: 0
    function sample(items, counts) {
        return Object.assign({
            updatedAt: "2026-11-26T10:00:" + (10 + (++testCase.tick % 50)) + "Z", activeCount: 6, downloadingCount: 2,
            needsAttentionCount: 1, recentCompletedCount: 1,
            items: items === undefined ? sampleItems() : items
        }, counts || ({}))
    }
    // What the sample has none of: a download to review with every kind of action, and one that
    // failed.
    function quietHarbor() {
        return Object.assign(common("quiet-harbor", "Quiet Harbor", "tv", 2020), {
            requestLabel: "One-time episode request", phase: "review_required", phaseLabel: "Review required",
            headline: "Elixir could not tell which episode this is.", targetCount: 1,
            actions: [
                { id: "open_review", label: "Review", kind: "primary", releaseId: "r-quiet", subscriptionId: "s-quiet" },
                { id: "open_show", label: "Open show", navigateView: "media_detail", navigateMediaItemId: "m-quiet" },
                { id: "add_debrid_account", label: "Add debrid account",
                  navigateExtensionId: "elixir.modules.debrid", navigateView: "extension_control" },
                { id: "retry_import", label: "Retry import", releaseId: "r-quiet-import", retryMode: "import" },
                removeAction("quiet-harbor"), cancelAction("quiet-harbor")
            ],
            children: [] })
    }
    function lanternBay() {
        return Object.assign(common("lantern-bay", "Lantern Bay", "tv", 2019), {
            requestLabel: "One-time episode request", phase: "failed", phaseLabel: "Failed",
            headline: "No release could be found.", blocker: { code: "no_release_found", title: "no_release_found" },
            actions: [{ id: "retry_missing", label: "Retry missing", kind: "secondary", subscriptionId: "lantern-bay" }],
            children: [] })
    }
    function extraItems() {
        return [quietHarbor(), lanternBay()].concat(sampleItems())
    }
    function many(count) {
        var out = []
        for (var i = 1; i <= count; ++i) {
            out.push(Object.assign(common("bulk-" + i, "Bulk " + i, "movies", 2000 + i), {
                phase: "downloading", headline: "1 transfer downloading.", progressPercent: i, children: [] }))
        }
        return out
    }
    readonly property var warp: ({ id: "cloudflare-warp", name: "Cloudflare WARP", kind: "cloudflare_warp" })

    // ---- making and finding things ----

    function init() {
        apiClient.forget()
        apiClient.folds = false
        apiClient.followUps = false
        apiClient.downloadsOut = false
        apiClient.downloadsQueued = 0
        apiClient.authToken = "token"
        apiClient.mediaAcquisitionItems = []
        apiClient.mediaAcquisitionStatus = ({})
        apiClient.acquisitionReviewReleases = []
        apiClient.networkProtectionStatus = ({})
        testCase.saltDone = 9771050598
        libraryModel.setItems([{ id: "lib-nine", type: "movie", title: "Nine Rivers", year: 2018,
                                 updated_at: "2026-11-20 20:00:00", poster_url: standInPicture }])
        standInFrame.toasts = []
        standInFrame.openedAddons = []
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
    }

    // The page on a stack in the stand-in frame, over a page it can go back to.
    function makePage(properties) {
        var stack = createTemporaryObject(stackComponent, host)
        verify(stack !== null)
        stack.push(baseComponent, {}, StackView.Immediate)
        var page = stack.push(pageComponent, Object.assign({ stackView: stack, reviewPage: reviewStandIn,
                                                             askLimit: 3000 }, properties || ({})),
                              StackView.Immediate)
        verify(page !== null)
        return page
    }
    function openSample(items, counts, properties) {
        var page = makePage(properties)
        verify(apiClient.downloadsArrive(sample(items, counts)) !== 0)
        waitForRendering(page)
        return page
    }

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
    // Whether an item is there and shown, up to `within`.
    function shown(item, within) {
        if (item === null) return false
        for (var at = item; at !== null && at !== within; at = at.parent) {
            if (!at.visible) return false
        }
        return true
    }
    function shownNamed(within, name) { return findAll(within, name).filter(function(one) { return shown(one, within) }) }
    function rows(page) { return shownNamed(page, "downloadRow") }
    function row(page, id) {
        var all = findAll(page, "downloadRow")
        for (var i = 0; i < all.length; ++i) {
            if (all[i].rowId === id && shown(all[i], page)) return all[i]
        }
        return null
    }
    function reveal(page, item) {
        var flick = find(page, "downloadsScroller")
        var top = item.mapToItem(flick.contentItem, 0, 0).y
        if (top + item.height > flick.contentY + flick.height - 20 || top < flick.contentY) {
            flick.contentY = Math.max(0, Math.min(top - 120, flick.contentHeight - flick.height))
        }
        waitForRendering(page)
    }
    function press(page, item, x, y) {
        reveal(page, item)
        if (x === undefined) mouseClick(item)
        else mouseClick(item, x, y)
    }
    function pressRow(page, id) { press(page, row(page, id), 150, 36) }
    function pressAction(page, id) { press(page, find(row(page, id), "downloadAction")) }
    // Picks an entry of a row's "…" by its words.
    function pick(page, id, words) {
        var target = row(page, id)
        var more = find(target, "downloadMore")
        press(page, find(more, "moreButton"))
        tryVerify(function() { return more.open })
        var panel = findChild(more.Overlay.overlay, "morePanel")
        var options = findAll(panel, "moreOption")
        for (var i = 0; i < options.length; ++i) {
            if (options[i].Accessible.name === words) {
                mouseClick(options[i])
                tryVerify(function() { return !more.menuShowing })
                return
            }
        }
        fail("no entry " + words + " in " + options.map(function(o) { return o.Accessible.name }).join(", "))
    }
    function sheetOf(page) {
        var sheet = page.questionSheet
        verify(sheet !== null, "no question was asked")
        tryCompare(sheet, "opened", true)
        return sheet
    }
    function answerSheet(page, yes) {
        var sheet = sheetOf(page)
        mouseClick(findChild(sheet.contentItem, yes ? "confirmAccept" : "confirmCancel"))
        tryCompare(sheet, "visible", false)
    }
    function names(list) { return list.map(function(call) { return call.name }) }

    // ---- opening ----

    function test_01_it_opens_on_the_sample_list_as_drawn() {
        var page = makePage()
        // What is asked, once each: the list (under its own ticket, for 50) and the protection
        // card's state. Never the downloads that wait for review: asking changes data on the
        // server, and the frame keeps that list.
        compare(apiClient.sent("fetchMediaAcquisition"), 1)
        compare(apiClient.last("fetchMediaAcquisition").args, [50])
        verify(apiClient.ticketOf("fetchMediaAcquisition") !== 0)
        compare(apiClient.sent("fetchNetworkProtectionStatus"), 1)
        compare(apiClient.sent("fetchAcquisitionReleases"), 0)
        compare(apiClient.calls.length, 2)

        // How it fits the frame.
        compare(page.objectName, "acquisitionView")
        compare(page.pageTitle, "Downloads")
        verify(page.seeThrough)
        compare(page.searchPlaceholder, "Search downloads")
        compare(page.searchQuery, "")

        verify(apiClient.downloadsArrive(sample()) !== 0)
        waitForRendering(page)
        compare(find(page, "downloadsHeadline").text, "2 downloading, 1 needs you")
        // Ending with the speed of the two that download now, each transfer once.
        compare(find(page, "downloadsCounts").text, "1 finishing up · 1 searching · 1 asked for · 1 done · 15.1 MB/s in all")
        verify(!shown(find(page, "downloadsLoading"), page))

        // The tabs with their counts, All chosen.
        var tabs = find(page, "downloadsTabs")
        verify(shown(tabs, page))
        compare(JSON.stringify(tabs.options), JSON.stringify([{ label: "All", count: 7 }, { label: "In progress", count: 5 },
                                                               { label: "Needs you", count: 1 }, { label: "Done", count: 1 }]))
        compare(tabs.index, 0)

        // The groups, in order, with their counts and their rows in the server's order.
        var headers = shownNamed(page, "downloadsGroupHeader")
        compare(headers.map(function(h) { return h.title + " " + h.detail }).join(" | "), "Needs you 1 | In progress 5 | Done 1")
        compare(rows(page).map(function(r) { return r.title }).join(", "),
                "Iron Meadow, Saltwater Kings, Ember Street, Small Hours, Halcyon Run, Winter Almanac, Nine Rivers")

        var r = row(page, iron)
        compare(r.subWords, "Movie · 2017")
        compare(r.pillWords, "Needs you")
        compare(r.sentence, "The copy stalled and is waiting for you to approve it, pick files, or find another copy.")
        compare(find(r, "downloadSentence").elide, Text.ElideRight)   // one line, cut
        compare(r.percentWords, "37%")
        compare(find(r, "downloadAction").text, "Find another copy")
        verify(find(r, "downloadAction").visible)

        r = row(page, salt)
        compare(r.subWords, "Season 1 · 8 episodes")
        compare(r.pillWords, "Downloading")
        compare(r.sentence, "6 min left")
        compare(r.percentWords, "47%")
        compare(find(r, "downloadSize").text, "9.1 of 14.7 GB")      // steps of 1024, as drawn
        compare(find(r, "downloadSpeed").text, "10.7 MB/s")
        verify(find(r, "downloadChevron") !== null)
        verify(!r.open)

        r = row(page, ember)
        compare(r.subWords, "S1 · E5")
        compare(r.sentence, "14 min left")

        r = row(page, small)
        compare(r.pillWords, "Finishing up")
        compare(r.sentence, "Adding to your library…")

        // Asked for, with one episode being looked for already: searching, as drawn.
        r = row(page, halcyon)
        compare(r.subWords, "Season 2 · 12 episodes")
        compare(r.pillWords, "Searching")
        compare(r.sentence, "Looking for the best copy…")

        // Only asked for: never the server's own status line.

        r = row(page, winter)
        compare(r.subWords, "S1 · E9")
        compare(r.pillWords, "Asked for")
        compare(r.sentence, "Elixir has not looked for it yet.")

        r = row(page, nine)
        compare(r.subWords, "Movie · 2018")
        compare(r.pillWords, "Done")
        compare(r.sentence, "Added to your library")
        compare(find(r, "downloadAction").text, "Open")
        verify(find(r, "downloadPoster") !== null)             // in the library: its poster
        verify(find(row(page, iron), "downloadPoster") === null)
        verify(find(row(page, iron), "downloadTile") !== null)
        verify(rows(page)[rows(page).length - 1].last)

        // No sheet, no opened panel, no failure line is built yet.
        compare(page.questionSheet, null)
        compare(findAll(page, "downloadParts").length, 0)
        compare(findAll(page, "downloadProblemLine").length, 0)
        compare(findAll(page, "downloadsFailed").length, 0)
        compare(names(apiClient.calls).sort().join(","), "fetchMediaAcquisition,fetchNetworkProtectionStatus")
    }

    function test_02_the_list_arriving_again_asks_nothing_and_keeps_every_row() {
        var page = openSample()
        var before = rows(page)
        var calls = apiClient.calls.length
        // The frame's look, every 4 seconds: a new time and maybe a moved download.
        var items = sampleItems()
        items[1].progressPercent = 25
        items[1].children[0].progressPercent = 25          // the server moves its one part with it
        items[1].etaSeconds = 30
        apiClient.says({ mediaAcquisitionStatus: sample(items), mediaAcquisitionItems: items })
        apiClient.says({ mediaAcquisitionStatus: sample(items), mediaAcquisitionItems: items })
        waitForRendering(page)
        compare(apiClient.calls.length, calls)
        var after = rows(page)
        compare(after.length, before.length)
        for (var i = 0; i < after.length; ++i) {
            verify(after[i] === before[i], "row " + i + " was built again")
        }
        compare(row(page, ember).percentWords, "25%")
        compare(row(page, ember).sentence, "Less than a minute left")
    }

    // ---- the tabs and the search ----

    function test_03_tabs_and_search() {
        var page = openSample()
        var tabs = find(page, "downloadsTabs")
        var segments = findAll(tabs, "segment")
        compare(segments.length, 4)
        press(page, segments[2])                                // Needs you
        compare(page.store.tab, "needs")
        compare(tabs.index, 2)
        waitForRendering(page)
        compare(rows(page).map(function(r) { return r.title }).join(", "), "Iron Meadow")
        verify(shown(find(page, "downloadsNeeds"), page))
        verify(!shown(find(page, "downloadsProgress"), page))
        verify(!shown(find(page, "downloadsDone"), page))
        // A list arriving does not move the tab.
        apiClient.says({ mediaAcquisitionStatus: sample(), mediaAcquisitionItems: sampleItems() })
        compare(tabs.index, 2)

        press(page, segments[0])
        compare(rows(page).length, 7)

        // The toolbar's search looks through the titles and the parts' titles.
        page.setSearchQuery("ember")
        compare(page.searchQuery, "ember")
        waitForRendering(page)
        compare(rows(page).map(function(r) { return r.title }).join(", "), "Ember Street")
        page.setSearchQuery("S2 · E7")
        compare(rows(page).map(function(r) { return r.title }).join(", "), "Halcyon Run")
        compare(tabs.options[0].count, 1)
        page.setSearchQuery("")
        compare(rows(page).length, 7)
    }

    // ---- a row opened ----

    function test_04_a_row_opens_into_its_parts_and_shuts() {
        var page = openSample()
        var salty = row(page, salt)
        pressRow(page, salt)
        verify(salty.open)
        verify(page.store.isOpen(salt))
        var panel = find(salty, "downloadParts")
        verify(panel !== null)
        waitForRendering(page)
        // Five parts at first, with "Show all 8".
        var parts = shownNamed(salty, "downloadPart")
        compare(parts.length, 5)
        compare(findAll(salty, "downloadPart").length, 5)      // the others are not built
        compare(find(parts[0], "downloadPartTitle").text, "S1 · E1")
        compare(find(parts[0], "downloadPartPill").text, "Downloading")
        compare(find(parts[0], "downloadPartPercent").text, "62%")
        var more = find(salty, "downloadPartsMore")
        compare(more.text, "Show all 8")
        press(page, more)
        compare(shownNamed(salty, "downloadPart").length, 8)
        compare(more.text, "Show fewer")
        var seventh = shownNamed(salty, "downloadPart")[6]
        compare(find(seventh, "downloadPartTitle").text, "S1 · E7")
        compare(find(seventh, "downloadPartPill").text, "Asked for")
        compare(find(seventh, "downloadPartSentence").text, "Elixir has not looked for it yet.")
        compare(find(salty, "downloadTransfer").text, "14 seeds · 6 peers · Downloaded by the built-in torrent app")

        // The technical details, folded until asked for.
        compare(find(salty, "downloadTechnical"), null)
        press(page, find(salty, "downloadTechnicalToggle"))
        var technical = find(salty, "downloadTechnical")
        verify(technical !== null)
        compare(find(technical, "downloadTechnicalLabel").text, "Asked for")
        compare(find(technical, "downloadTechnicalValue").text, "Monitored download")

        // The list arrives with a part moved: the same part, its words updated in place; the row
        // stays open, with all its parts and its details.
        var first = shownNamed(salty, "downloadPart")[0]
        testCase.saltDone = 12000000000
        var moved = sampleItems()
        for (var i = 0; i < 6; ++i) moved[0].children[i].progressPercent = 76
        apiClient.says({ mediaAcquisitionStatus: sample(moved), mediaAcquisitionItems: moved })
        waitForRendering(page)
        verify(row(page, salt) === salty)
        verify(find(salty, "downloadParts") === panel)
        verify(shownNamed(salty, "downloadPart")[0] === first)
        compare(find(first, "downloadPartPercent").text, "76%")
        verify(salty.open)
        compare(shownNamed(salty, "downloadPart").length, 8)
        verify(find(salty, "downloadTechnical") !== null)

        // Shut: the panel goes.
        pressRow(page, salt)
        verify(!salty.open)
        compare(find(salty, "downloadParts"), null)
        // A row with nothing to open stays shut.
        compare(apiClient.sent("fetchMediaAcquisition"), 1)
    }

    function test_05_a_problem_is_one_line_on_the_row_and_whole_when_opened() {
        var page = openSample()
        var r = row(page, iron)
        pressRow(page, iron)
        verify(r.open)
        var whole = find(r, "downloadPartsProblem")
        verify(whole !== null)
        compare(whole.text, "The copy stalled and is waiting for you to approve it, pick files, or find another copy.")
        compare(whole.wrapMode, Text.WordWrap)
    }

    // ---- the server's actions ----

    function test_06_find_another_copy_from_the_button_asks_then_sends_once_busy_on_that_row() {
        var page = openSample()
        var r = row(page, iron)
        pressAction(page, iron)
        var sheet = sheetOf(page)
        compare(sheet.title, "Look for another copy of Iron Meadow?")
        compare(sheet.message, "This copy is let go and Elixir looks again.")
        compare(sheet.cancelText, "Keep this copy")
        compare(sheet.confirmText, "Find another copy")
        tryVerify(function() { return findChild(sheet.contentItem, "confirmCancel").activeFocus })   // the safe one has the keyboard
        answerSheet(page, false)
        compare(apiClient.sent("retryAcquisitionRelease"), 0)  // Cancel sends nothing
        compare(r.busy, "")

        pressAction(page, iron)
        answerSheet(page, true)
        compare(apiClient.sent("retryAcquisitionRelease"), 1)
        compare(apiClient.last("retryAcquisitionRelease").args,
                [ironRelease, { mode: "source_discovery", reason: "Find another release from acquisition status." }])
        verify(apiClient.ticketOf("retryAcquisitionRelease") !== 0)
        compare(r.busy, "action")
        rows(page).forEach(function(other) { if (other !== r) compare(other.busy, "", other.title + " is busy too") })
        // A second press while it runs does nothing, from the button or the menu.
        r.actionPressed()
        r.menuPicked("retry_missing")
        compare(page.questionSheet.opened, false)
        compare(apiClient.sent("retryAcquisitionRelease"), 1)
        compare(apiClient.sent("retryAcquisitionRequest"), 0)

        apiClient.answer(undefined, apiClient.ticketOf("retryAcquisitionRelease"))
        compare(r.busy, "")
        compare(standInFrame.lastToast().text, "Looking for another copy")
        compare(standInFrame.lastToast().detail, "Iron Meadow")
        compare(r.problem, "")
        compare(apiClient.sent("fetchMediaAcquisition"), 1)    // the page asks for nothing after
    }

    function test_07_a_failure_is_said_under_that_row_and_try_again_asks_again() {
        var page = openSample()
        var r = row(page, iron)
        pressAction(page, iron)
        answerSheet(page, true)
        apiClient.answer("Connection refused", apiClient.ticketOf("retryAcquisitionRelease"))
        waitForRendering(page)
        compare(r.problem, "Could not look for another copy.")
        compare(r.problemReason, "The server did not answer.")
        verify(r.canRetry)
        compare(find(r, "downloadProblem").text, "Could not look for another copy.")
        compare(find(r, "downloadProblemReason").text, "The server did not answer.")
        rows(page).forEach(function(other) { if (other !== r) compare(other.problem, "") })
        // "Try again" asks first again, as the first press did.
        press(page, find(r, "downloadTryAgain"))
        var sheet = sheetOf(page)
        compare(sheet.title, "Look for another copy of Iron Meadow?")
        answerSheet(page, true)
        compare(apiClient.sent("retryAcquisitionRelease"), 2)
        compare(r.problem, "")
    }

    function test_08_stop_and_remove_from_the_menu_ask_first() {
        var page = openSample()
        var r = row(page, salt)
        compare(r.menu.map(function(one) { return one.text }).join(", "),
                "Open the title, Look for missing episodes, Stop downloading…, Remove from downloads…")
        pick(page, salt, "Stop downloading…")
        var sheet = sheetOf(page)
        compare(sheet.title, "Stop downloading Saltwater Kings?")
        compare(sheet.message, "The downloader is told to stop and remove these downloads. Files already in your library are kept.")
        compare(sheet.cancelText, "Keep downloading")
        compare(sheet.confirmText, "Stop downloading")
        verify(sheet.destructive)
        tryVerify(function() { return findChild(sheet.contentItem, "confirmCancel").activeFocus })
        answerSheet(page, false)
        compare(apiClient.sent("cancelAcquisitionSubscription"), 0)

        pick(page, salt, "Stop downloading…")
        answerSheet(page, true)
        compare(apiClient.sent("cancelAcquisitionSubscription"), 1)
        compare(apiClient.last("cancelAcquisitionSubscription").args,
                [salt, "cancel_downloads", "User requested acquisition removal from Downloads.", false])
        compare(r.busy, "menu")                                 // the "…" shows it, not a button
        verify(find(r, "downloadMoreBusy") !== null)
        apiClient.answer("Connection refused", apiClient.ticketOf("cancelAcquisitionSubscription"))
        compare(r.problem, "Could not stop downloading.")
        press(page, find(r, "downloadTryAgain"))
        compare(sheetOf(page).title, "Stop downloading Saltwater Kings?")   // asks again
        answerSheet(page, true)
        compare(apiClient.sent("cancelAcquisitionSubscription"), 2)
        apiClient.answer(undefined, apiClient.ticketOf("cancelAcquisitionSubscription"))
        compare(standInFrame.lastToast().text, "The downloader was told to stop")
        compare(standInFrame.lastToast().detail, "Saltwater Kings")

        // Remove: its question, and its toast even though the row has left the list by then.
        pick(page, halcyon, "Remove from downloads…")
        sheet = sheetOf(page)
        compare(sheet.title, "Remove Halcyon Run from downloads?")
        compare(sheet.message, "It leaves this list and Elixir stops looking for it. What has downloaded is kept.")
        compare(sheet.cancelText, "Keep it")
        compare(sheet.confirmText, "Remove")
        answerSheet(page, true)
        compare(apiClient.last("cancelAcquisitionSubscription").args,
                [halcyon, "dismiss", "User requested acquisition removal from Downloads.", false])
        var ticket = apiClient.ticketOf("cancelAcquisitionSubscription")
        var without = sampleItems().filter(function(one) { return one.intentId !== halcyon })
        apiClient.says({ mediaAcquisitionStatus: sample(without, { activeCount: 5 }), mediaAcquisitionItems: without })
        compare(row(page, halcyon), null)
        apiClient.answer(undefined, ticket)
        compare(standInFrame.lastToast().text, "Removed from downloads")
        compare(standInFrame.lastToast().detail, "Halcyon Run")
    }

    function test_09_the_missing_episodes_and_adding_again() {
        var page = openSample(extraItems(), { activeCount: 8 })
        // With the server's question: it is asked, in plain words. A film has no episodes: it is
        // looked for again.
        pick(page, iron, "Look for it again")
        var sheet = sheetOf(page)
        compare(sheet.title, "Look for Iron Meadow again?")
        compare(sheet.confirmText, "Look for it again")
        compare(sheet.message, "Retry missing or failed files from this download? Files already in your library are not touched.")
        answerSheet(page, true)
        compare(apiClient.last("retryAcquisitionRequest").args, [iron, "User retried missing targets from Downloads."])
        compare(row(page, iron).busy, "menu")
        apiClient.answer(undefined, apiClient.ticketOf("retryAcquisitionRequest"))
        compare(standInFrame.lastToast().text, "Looking for it again")
        // ...and its failure says the same.
        pick(page, iron, "Look for it again")
        answerSheet(page, true)
        apiClient.answer("Connection refused", apiClient.ticketOf("retryAcquisitionRequest"))
        compare(row(page, iron).problem, "Could not look for it again.")
        compare(row(page, iron).problemReason, "The server did not answer.")

        // With none: sent at once, from the button; a failure tries again at once.
        var lantern = row(page, "lantern-bay")
        compare(find(lantern, "downloadAction").text, "Look for missing episodes")
        compare(lantern.sentence, "No copy could be found.")
        pressAction(page, "lantern-bay")
        compare(apiClient.sent("retryAcquisitionRequest"), 3)
        compare(lantern.busy, "action")
        pressAction(page, "lantern-bay")                        // busy: nothing more
        compare(apiClient.sent("retryAcquisitionRequest"), 3)
        apiClient.answer("Connection refused", apiClient.ticketOf("retryAcquisitionRequest"))
        compare(lantern.problem, "Could not look for the missing episodes.")
        press(page, find(lantern, "downloadTryAgain"))
        compare(apiClient.sent("retryAcquisitionRequest"), 4)
        verify(!page.questionSheet.opened)

        // Adding it again, from the menu.
        pick(page, "quiet-harbor", "Try adding it again")
        compare(apiClient.last("retryAcquisitionRelease").args,
                ["r-quiet-import", { mode: "import", reason: "Retry import from acquisition status." }])
        compare(row(page, "quiet-harbor").busy, "menu")
        apiClient.answer(undefined, apiClient.ticketOf("retryAcquisitionRelease"))
        compare(standInFrame.lastToast().text, "Trying to add it again")
        compare(standInFrame.lastToast().detail, "Quiet Harbor")
    }

    // ---- what a row opens ----

    function test_10_review_and_the_review_line_open_the_review_page() {
        var page = openSample(extraItems(), { activeCount: 8 })
        var stack = page.stackView
        compare(find(page, "downloadsReviewLine"), null)        // nothing waits beyond the rows
        pressAction(page, "quiet-harbor")
        compare(stack.currentItem.objectName, "reviewStandIn")
        compare(stack.currentItem.releaseId, "r-quiet")
        compare(stack.currentItem.subscriptionId, "s-quiet")
        verify(stack.currentItem.stackView === stack)
        compare(apiClient.sent("approveAcquisitionRelease") + apiClient.sent("fetchAcquisitionRelease"), 0)
        stack.pop(StackView.Immediate)

        apiClient.says({ acquisitionReviewReleases: [{ release: { releaseId: "r-quiet" } },
                                                     { release: { releaseId: "r-other" } },
                                                     { release: { releaseId: "r-third" } }] })
        waitForRendering(page)
        var line = find(page, "downloadsReviewLine")
        verify(shown(line, page))
        compare(find(line, "downloadsReviewWords").text, "3 downloads are waiting for your review")
        // It is the first line of "Needs you".
        verify(line.mapToItem(page, 0, 0).y < row(page, "quiet-harbor").mapToItem(page, 0, 0).y)
        press(page, find(line, "downloadsReviewButton"))
        compare(stack.currentItem.objectName, "reviewStandIn")
        compare(stack.currentItem.releaseId, "")
        compare(stack.currentItem.subscriptionId, "")
    }

    function test_11_open_opens_the_title_and_the_add_on() {
        var page = openSample(extraItems(), { activeCount: 8 })
        var stack = page.stackView
        pressAction(page, nine)
        compare(stack.currentItem.objectName, "detailsStandIn")
        compare(stack.currentItem.mediaId, "lib-nine")
        verify(stack.currentItem.stackView === stack)
        stack.pop(StackView.Immediate)
        waitForRendering(page)
        pick(page, "quiet-harbor", "Open the title")
        compare(stack.currentItem.mediaId, "m-quiet")
        stack.pop(StackView.Immediate)
        waitForRendering(page)
        pick(page, "quiet-harbor", "Open the add-on…")
        // The add-on's page opens in the Add-ons place, through the frame; nothing goes on this stack.
        compare(standInFrame.openedAddons, ["elixir.modules.debrid"])
        compare(stack.currentItem, page)
        compare(page.addonPage, undefined)                      // the page holds no add-on page of its own
        compare(apiClient.sent("cancelAcquisitionSubscription") + apiClient.sent("retryAcquisitionRelease"), 0)
    }

    // ---- opened from a title's page ----

    function test_12_the_download_a_title_opened_is_scrolled_to_opened_and_marked() {
        var items = many(24)
        var page = openSample(items, { activeCount: 24, downloadingCount: 24, needsAttentionCount: 0, recentCompletedCount: 0 },
                              { focusIntentId: "bulk-24" })
        var target = row(page, "bulk-24")
        verify(target !== null, "the row asked for is built at once")
        verify(target.open)
        verify(target.focused)
        verify(find(target, "downloadEdge") !== null)
        var flick = find(page, "downloadsScroller")
        tryVerify(function() { return flick.contentY > 0 })
        var top = target.mapToItem(flick, 0, 0).y
        verify(top >= 0 && top < flick.height, "the row is in sight: " + top)
        compare(find(page, "downloadsFocusMissing").visible, false)
        // A list arriving keeps the mark; a press on another row takes it away.
        apiClient.says({ mediaAcquisitionStatus: sample(items, { activeCount: 24 }), mediaAcquisitionItems: items })
        verify(target.focused)
        tryVerify(function() { return row(page, "bulk-23") !== null })   // the new list's rows are drawn
        pressRow(page, "bulk-23")
        verify(!target.focused)
        verify(target.open)
    }

    function test_13_a_download_no_longer_in_the_list() {
        var page = openSample(undefined, undefined, { focusIntentId: "gone-away" })
        var line = find(page, "downloadsFocusMissing")
        verify(shown(line, page))
        compare(line.text, "This download is no longer in the list.")
        compare(rows(page).length, 7)
    }

    // Opened at a download just asked for that the list does not hold yet: it is being
    // set up, until the list holds it; after two lists without it, it is no longer there.
    function test_13b_a_download_just_asked_for_is_being_set_up() {
        var page = openSample(undefined, undefined, { focusIntentId: "just-added", justAsked: true })
        var line = find(page, "downloadsFocusMissing")
        verify(shown(line, page))
        compare(line.text, "Elixir is setting it up. It will show here in a moment.")
        // The next list still without it: Downloads' own words.
        apiClient.says({ mediaAcquisitionStatus: sample(), mediaAcquisitionItems: sampleItems() })
        waitForRendering(page)
        verify(shown(line, page))
        compare(line.text, "This download is no longer in the list.")
    }

    function test_13c_a_download_just_asked_for_that_comes_shows_no_line() {
        var page = openSample(undefined, undefined, { focusIntentId: "just-added", justAsked: true })
        var line = find(page, "downloadsFocusMissing")
        compare(line.text, "Elixir is setting it up. It will show here in a moment.")
        var items = sampleItems().concat([Object.assign(common("just-added", "Lighthouse Road", "movies", 2023), {
            phase: "queued", headline: "Waiting to start.", children: [] })])
        apiClient.says({ mediaAcquisitionStatus: sample(items, { activeCount: 7 }), mediaAcquisitionItems: items })
        tryVerify(function() { return row(page, "just-added") !== null })
        verify(!shown(line, page))
        // Seen once and gone later: no longer in the list, at once.
        apiClient.says({ mediaAcquisitionStatus: sample(), mediaAcquisitionItems: sampleItems() })
        waitForRendering(page)
        verify(shown(line, page))
        compare(line.text, "This download is no longer in the list.")
    }

    // ---- loading, failing, empty ----

    function test_14_the_first_load_and_a_first_load_that_fails() {
        var page = makePage()
        waitForRendering(page)
        var loading = find(page, "downloadsLoading")
        verify(shown(loading, page))
        compare(loading.text, "Loading downloads…")
        verify(!shown(find(page, "downloadsTabs"), page))
        apiClient.answer("Connection refused", apiClient.ticketOf("fetchMediaAcquisition"))
        waitForRendering(page)
        verify(!shown(find(page, "downloadsLoading"), page))
        var failed = find(page, "downloadsFailed")
        verify(shown(failed, page))
        compare(find(failed, "downloadsFailedWords").text, "Could not load downloads.")
        compare(find(failed, "downloadsFailedReason").text, "The server did not answer.")
        press(page, find(failed, "downloadsTryAgain"))
        compare(apiClient.sent("fetchMediaAcquisition"), 2)
        verify(shown(find(page, "downloadsLoading"), page))
        apiClient.downloadsArrive(sample())
        waitForRendering(page)
        compare(findAll(page, "downloadsFailed").length, 0)
        compare(rows(page).length, 7)
    }

    function test_15_a_failed_load_keeps_the_rows_under_it() {
        var page = openSample()
        var before = rows(page)
        var stack = page.stackView
        stack.push(baseComponent, {}, StackView.Immediate)
        stack.pop(StackView.Immediate)                          // shown again: asked again, quietly
        compare(apiClient.sent("fetchMediaAcquisition"), 2)
        verify(!shown(find(page, "downloadsLoading"), page))
        apiClient.answer("Connection refused", apiClient.ticketOf("fetchMediaAcquisition"))
        waitForRendering(page)
        var failed = find(page, "downloadsFailed")
        verify(shown(failed, page))
        compare(find(failed, "downloadsFailedReason").text, "The server did not answer. What you see may be out of date.")
        compare(rows(page).length, 7)
        verify(rows(page)[0] === before[0])
        verify(failed.mapToItem(page, 0, 0).y < find(page, "downloadsNeeds").mapToItem(page, 0, 0).y)
        press(page, find(failed, "downloadsTryAgain"))
        compare(apiClient.sent("fetchMediaAcquisition"), 3)
        compare(rows(page).length, 7)                          // still there while it is asked again
        apiClient.downloadsArrive(sample())
        waitForRendering(page)
        compare(findAll(page, "downloadsFailed").length, 0)
    }

    function test_16_the_empty_page() {
        var page = openSample([], { activeCount: 0, downloadingCount: 0, needsAttentionCount: 0, recentCompletedCount: 0 })
        compare(find(page, "downloadsHeadline").text, "Nothing is downloading.")
        compare(find(page, "downloadsCounts").text, "What you add in Find & Add shows up here.")
        verify(!shown(find(page, "downloadsTabs"), page))
        verify(!shown(find(page, "downloadsNeeds"), page))
        verify(!shown(find(page, "downloadsProgress"), page))
        verify(!shown(find(page, "downloadsDone"), page))
        verify(!shown(find(page, "downloadsLoading"), page))
    }

    // ---- the protection card ----

    function test_17_the_protection_card_absent_then_shown_asked_once() {
        var page = openSample()
        compare(find(page, "downloadsProtection"), null)       // not known: not built
        compare(apiClient.sent("fetchNetworkProtectionStatus"), 1)
        apiClient.protectionArrives({ state: "protected", active_profile: warp })
        waitForRendering(page)
        var card = find(page, "downloadsProtection")
        verify(shown(card, page))
        compare(find(card, "protectionTitle").text, "Downloads are protected")
        compare(find(card, "protectionSub").text, "Free built-in VPN")
        compare(find(card, "protectionDetail").text, "Your address is hidden from other downloaders.")
        compare(find(card, "protectionWord").text, "On")
        compare(card.tone, "good")
        // At the right of the headline.
        verify(card.mapToItem(page, 0, 0).x > find(page, "downloadsHeadline").mapToItem(page, 0, 0).x + 400)
        var stack = page.stackView
        stack.push(baseComponent, {}, StackView.Immediate)
        stack.pop(StackView.Immediate)
        compare(apiClient.sent("fetchNetworkProtectionStatus"), 1)
        apiClient.says({ networkProtectionStatus: { state: "direct", active_profile: { id: "legacy-direct", kind: "direct" } } })
        compare(find(card, "protectionTitle").text, "Downloads are not protected")
        compare(find(card, "protectionWord").text, "Off")
        compare(card.tone, "attention")
    }

    // The headline is never cut while the page has room under it: the card sits beside it only
    // when both fit, else under the headline and the counts, at full width.
    function test_17b_the_headline_stays_whole_and_the_card_moves_under_it_when_narrow() {
        var widths = [560, 668, 1048]
        try {
            for (var w = 0; w < widths.length; ++w) {
                testWindow.width = widths[w]
                var page = openSample()
                apiClient.protectionArrives({ state: "protected", active_profile: warp })
                waitForRendering(page)
                var headline = find(page, "downloadsHeadline")
                var counts = find(page, "downloadsCounts")
                var card = find(page, "downloadsProtection")
                var tabs = find(page, "downloadsTabs")
                var where = " at " + widths[w]
                verify(shown(card, page), "the card" + where)
                compare(headline.text, "2 downloading, 1 needs you")
                verify(!headline.truncated, "the headline is cut" + where)
                compare(headline.lineCount, 1, "the headline on one line" + where)
                verify(!counts.truncated, "the counts are cut" + where)
                var h = headline.mapToItem(page, 0, 0)
                var c = counts.mapToItem(page, 0, 0)
                var k = card.mapToItem(page, 0, 0)
                var bodyWidth = widths[w] - 64
                if (widths[w] >= 1048) {
                    // Beside: at the right, level with the headline, clear of its words.
                    verify(k.x >= h.x + headline.implicitWidth + 24, "the card overlaps the headline" + where)
                    verify(k.y < h.y + headline.height, "the card is not beside the headline" + where)
                    verify(k.x + card.width <= h.x + bodyWidth + 0.5)
                } else {
                    // Under the headline and the counts, at full width.
                    verify(k.y >= c.y + counts.height, "the card is not under the counts" + where)
                    compare(Math.round(k.x), Math.round(h.x))
                    compare(Math.round(card.width), bodyWidth)
                }
                verify(!find(card, "protectionDetail").truncated, "the card's second line is cut" + where)
                verify(tabs.mapToItem(page, 0, 0).y >= k.y + card.height, "the tabs run under the card" + where)
                page.stackView.visible = false     // out of the way of the next width
            }
        } finally {
            testWindow.width = 1280
        }
    }

    // The card's second line wraps to two lines before it is cut.
    function test_17c_the_cards_second_line_wraps_before_it_is_cut() {
        var card = createTemporaryObject(cardComponent, host, { width: 300 })
        verify(card !== null)
        waitForRendering(card)
        var detail = find(card, "protectionDetail")
        compare(detail.lineCount, 2)
        verify(!detail.truncated)
        verify(card.height >= detail.mapToItem(card, 0, detail.height).y + 8, "the words run out of the card")
    }
    Component {
        id: cardComponent
        Glasshouse.ProtectionCard {
            title: "Downloads are protected"; sub: "Free built-in VPN"
            detail: "Your address is hidden from other downloaders."
            word: "On"; tone: "good"
        }
    }

    function test_18_a_protection_check_that_fails_leaves_the_card_away() {
        var page = openSample()
        apiClient.answer("Connection refused", apiClient.ticketOf("fetchNetworkProtectionStatus"))
        waitForRendering(page)
        compare(find(page, "downloadsProtection"), null)
        var stack = page.stackView
        stack.push(baseComponent, {}, StackView.Immediate)
        stack.pop(StackView.Immediate)
        compare(apiClient.sent("fetchNetworkProtectionStatus"), 1)
    }

    // ---- hidden and shown again ----

    function test_19_nothing_is_asked_while_hidden_and_all_again_when_shown() {
        var page = openSample()
        var stack = page.stackView
        var before = rows(page)
        stack.push(baseComponent, {}, StackView.Immediate)
        verify(!page.visible)
        apiClient.forget()
        apiClient.says({ mediaAcquisitionStatus: sample(), mediaAcquisitionItems: sampleItems() })
        apiClient.says({ acquisitionReviewReleases: [{ release: { releaseId: "x" } }] })
        page.store.load()
        wait(30)
        compare(apiClient.calls.length, 0)
        stack.pop(StackView.Immediate)
        verify(page.visible)
        // Exactly the list, once: the protection card was asked for already, and the downloads
        // that wait for review are never asked for here.
        compare(names(apiClient.calls).join(","), "fetchMediaAcquisition")
        compare(apiClient.last("fetchMediaAcquisition").args, [50])
        apiClient.downloadsArrive(sample())
        waitForRendering(page)
        var after = rows(page)
        for (var i = 0; i < after.length; ++i) {
            verify(after[i] === before[i])
        }
    }

    // ---- a long list ----

    function test_20_a_long_list_builds_ten_rows_at_once_and_the_rest_soon_after() {
        var page = makePage()
        apiClient.downloadsArrive(sample(many(30), { activeCount: 30, downloadingCount: 30, needsAttentionCount: 0, recentCompletedCount: 0 }))
        // When the answer has been taken: ten rows, the first ten.
        var built = findAll(page, "downloadRow")
        compare(built.length, 10)
        compare(built.map(function(r) { return r.title }).join(","), many(10).map(function(one) { return one.title }).join(","))
        tryVerify(function() { return findAll(page, "downloadRow").length === 30 }, 2000)
        compare(shownNamed(page, "downloadsGroupHeader").map(function(h) { return h.title + " " + h.detail }).join(" | "),
                "In progress 30")
    }

    function test_21_up_and_down_go_from_row_to_row_across_the_groups() {
        var page = openSample()
        var ironRow = row(page, iron)
        ironRow.forceActiveFocus()
        tryCompare(ironRow, "activeFocus", true)
        keyClick(Qt.Key_Down)
        tryCompare(row(page, salt), "activeFocus", true)    // from "Needs you" into "In progress"
        keyClick(Qt.Key_Up)
        tryCompare(ironRow, "activeFocus", true)
        var winterRow = row(page, winter)
        winterRow.forceActiveFocus()
        keyClick(Qt.Key_Down)
        tryCompare(row(page, nine), "activeFocus", true)    // into "Done"
        // Return opens the row that has the keyboard.
        row(page, salt).forceActiveFocus()
        keyClick(Qt.Key_Return)
        verify(row(page, salt).open)
    }

    // A download that stalls, goes on and stalls again moves from group to group; each group
    // keeps a copy of it built. The keyboard goes to the copy that is shown, also when the row
    // had it as it moved.
    function test_21b_up_and_down_follow_a_row_that_moved_group_and_came_back() {
        var page = openSample()
        var held = row(page, iron)
        held.forceActiveFocus()
        tryCompare(held, "activeFocus", true)
        var going = sampleItems()
        var at = going.map(function(one) { return one.intentId }).indexOf(iron)
        delete going[at].blocker
        going[at].phase = "downloading"
        delete going[at].children[0].blocker
        going[at].children[0].phase = "downloading"
        going[at].children[0].downloadRateBps = 1000000
        apiClient.says({ mediaAcquisitionStatus: sample(going, { needsAttentionCount: 0, downloadingCount: 3 }),
                         mediaAcquisitionItems: going })
        waitForRendering(page)
        var moved = row(page, iron)
        compare(moved.pillWords, "Downloading")
        verify(moved !== held)
        tryVerify(function() { return testWindow.activeFocusItem === moved }, 1000, "the keyboard went with the row")
        verify(page.rowItem(iron) === moved)
        verify(row(page, small).below === moved)
        // Into "In progress": Up from the row under it, Down from the row above it.
        row(page, halcyon).forceActiveFocus()
        keyClick(Qt.Key_Up)
        tryCompare(moved, "activeFocus", true)
        row(page, small).forceActiveFocus()
        keyClick(Qt.Key_Down)
        tryCompare(moved, "activeFocus", true)

        // And back into "Needs you", with the keyboard.
        apiClient.says({ mediaAcquisitionStatus: sample(), mediaAcquisitionItems: sampleItems() })
        waitForRendering(page)
        var back = row(page, iron)
        compare(back.pillWords, "Needs you")
        verify(back !== moved)
        tryVerify(function() { return testWindow.activeFocusItem === back }, 1000, "the keyboard came back with the row")
        verify(page.rowItem(iron) === back)
        verify(row(page, salt).above === back)
        verify(row(page, small).below === row(page, halcyon))
        row(page, salt).forceActiveFocus()
        keyClick(Qt.Key_Up)
        tryCompare(back, "activeFocus", true)
        verify(testWindow.activeFocusItem === back)
        keyClick(Qt.Key_Down)
        tryCompare(row(page, salt), "activeFocus", true)
        // Shown once more in "In progress": that copy again, and the keyboard with it.
        back.forceActiveFocus()
        tryCompare(back, "activeFocus", true)
        apiClient.says({ mediaAcquisitionStatus: sample(going, { needsAttentionCount: 0, downloadingCount: 3 }),
                         mediaAcquisitionItems: going })
        waitForRendering(page)
        verify(row(page, iron) === moved)
        tryVerify(function() { return testWindow.activeFocusItem === moved }, 1000, "the keyboard went with the row again")
        verify(page.rowItem(iron) === moved)
        verify(row(page, halcyon).above === moved)
        // A row that moves without the keyboard does not take it.
        row(page, salt).forceActiveFocus()
        apiClient.says({ mediaAcquisitionStatus: sample(), mediaAcquisitionItems: sampleItems() })
        waitForRendering(page)
        wait(20)
        verify(testWindow.activeFocusItem === row(page, salt))
    }

    // ---- the list after a press, and which list is the truth ----

    function bulkToRemove(count) {
        return many(count).map(function(one) { one.actions = [removeAction(one.intentId)]; return one })
    }
    function bulkCounts(count) {
        return { activeCount: count, downloadingCount: count, needsAttentionCount: 0, recentCompletedCount: 0 }
    }
    // The sample with one action taken away from one download.
    function without(id, actionId, items) {
        return (items || sampleItems()).map(function(one) {
            if (one.intentId === id) {
                one.actions = one.actions.filter(function(action) { return action.id !== actionId })
            }
            return one
        })
    }

    function test_22_a_download_removed_here_leaves_also_when_the_next_look_is_partial() {
        var items = bulkToRemove(14)
        var page = openSample(items, bulkCounts(14))
        tryVerify(function() { return findAll(page, "downloadRow").length === 14 })
        pick(page, "bulk-3", "Remove from downloads…")
        answerSheet(page, true)
        var ticket = apiClient.ticketOf("cancelAcquisitionSubscription")
        // The client's own look after a remove asks for 12: it cannot say what it does not hold.
        var look = items.filter(function(one) { return one.intentId !== "bulk-3" }).slice(0, 12)
        apiClient.says({ mediaAcquisitionStatus: sample(look, bulkCounts(13)), mediaAcquisitionItems: look })
        verify(row(page, "bulk-3") !== null)
        apiClient.answer(undefined, ticket)
        waitForRendering(page)
        compare(row(page, "bulk-3"), null)                     // this page took it out
        verify(row(page, "bulk-14") !== null)                  // past the 12: kept as it was
        compare(standInFrame.lastToast().text, "Removed from downloads")
        compare(standInFrame.lastToast().detail, "Bulk 3")
    }

    // The remove as the real client plays it while the frame's look of 50 is out. The
    // remove's answer ends the press at once (the client's own look of 12 folds behind the 50);
    // then the 50 arrives, then the 12.
    function test_22b_a_remove_while_the_frames_look_is_out() {
        apiClient.folds = true
        apiClient.followUps = true
        var items = bulkToRemove(16)
        var page = openSample(items, bulkCounts(16))
        tryVerify(function() { return findAll(page, "downloadRow").length === 16 })
        var but = function(gone) { return bulkToRemove(16).filter(function(one) { return gone.indexOf(one.intentId) < 0 }) }

        // The 50 was sent after the server took the download out: it lacks the row.
        apiClient.sendOutside(function() { apiClient.fetchMediaAcquisition(50) })
        pick(page, "bulk-3", "Remove from downloads…")
        answerSheet(page, true)
        verify(apiClient.actionDone("cancelAcquisitionSubscription") !== 0)
        waitForRendering(page)
        compare(standInFrame.lastToast().text, "Removed from downloads")
        compare(standInFrame.lastToast().detail, "Bulk 3")
        compare(row(page, "bulk-3").busy, "")
        verify(row(page, "bulk-3") !== null)                   // the list held still has it
        apiClient.downloadsArrive(sample(but(["bulk-3"]), bulkCounts(15)))
        waitForRendering(page)
        compare(row(page, "bulk-3"), null)                     // gone with the list that lacks it
        compare(apiClient.last("fetchMediaAcquisition").args, [12])
        apiClient.downloadsArrive(sample(but(["bulk-3"]).slice(0, 12), bulkCounts(15)))   // nothing to draw
        compare(row(page, "bulk-3"), null)
        verify(row(page, "bulk-16") !== null)                  // past the 12: kept as it was
        compare(standInFrame.toasts.length, 1)

        // The 50 was sent before: it still holds the row, which the page then shows as the
        // server's list says. The client's 12 cannot say what it does not hold; the frame's next
        // look, which lacks it, takes it out.
        apiClient.sendOutside(function() { apiClient.fetchMediaAcquisition(50) })
        pick(page, "bulk-5", "Remove from downloads…")
        answerSheet(page, true)
        verify(apiClient.actionDone("cancelAcquisitionSubscription") !== 0)
        waitForRendering(page)
        compare(standInFrame.lastToast().text, "Removed from downloads")
        compare(standInFrame.lastToast().detail, "Bulk 5")
        apiClient.downloadsArrive(sample(but(["bulk-3"]), bulkCounts(15)))   // the same rows: nothing to draw
        verify(row(page, "bulk-5") !== null)
        apiClient.downloadsArrive(sample(but(["bulk-3", "bulk-5"]).slice(0, 12), bulkCounts(14)))   // nothing to draw
        verify(row(page, "bulk-5") !== null)
        compare(findAll(row(page, "bulk-5"), "downloadProblemLine").length, 0)
        var next = sample(but(["bulk-3", "bulk-5"]), bulkCounts(14))
        apiClient.says({ mediaAcquisitionStatus: next, mediaAcquisitionItems: next.items })
        waitForRendering(page)
        compare(row(page, "bulk-5"), null)
        verify(row(page, "bulk-16") !== null)
        compare(standInFrame.toasts.length, 2)
    }

    // A failed refresh keeps its line above the rows; asking again while the frame's own look is
    // out is folded into that look by the client, and the line's Try again stays busy until a
    // list comes.
    function test_23_a_refresh_folded_into_the_frames_look_shows_busy_until_a_list_comes() {
        apiClient.folds = true
        var page = openSample()
        var stack = page.stackView
        stack.push(baseComponent, {}, StackView.Immediate)
        stack.pop(StackView.Immediate)
        apiClient.downloadsFail("Connection refused")
        waitForRendering(page)
        var failed = find(page, "downloadsFailed")
        verify(shown(failed, page))
        verify(!find(failed, "downloadsTryAgain").busy)
        // The frame's own look is out when the page is shown again: the client sends nothing more.
        apiClient.sendOutside(function() { apiClient.fetchMediaAcquisition(50) })
        stack.push(baseComponent, {}, StackView.Immediate)
        stack.pop(StackView.Immediate)
        tryVerify(function() { return page.store.loadFolded })
        verify(shown(failed, page))
        verify(find(failed, "downloadsTryAgain").busy, "still waiting for the list")
        apiClient.downloadsArrive(sample())
        waitForRendering(page)
        compare(findAll(page, "downloadsFailed").length, 0)
        compare(rows(page).length, 7)
    }

    // The stop worked; only the list the client fetched by itself afterwards did not come.
    function test_24_a_stop_that_worked_whose_list_did_not_come() {
        var page = openSample()
        var r = row(page, salt)
        pick(page, salt, "Stop downloading…")
        answerSheet(page, true)
        apiClient.answer("Connection refused", apiClient.ticketOf("cancelAcquisitionSubscription"), "/api/v1/find/acquisition", true)
        waitForRendering(page)
        compare(r.busy, "")
        compare(r.problem, "")                                  // not said to have failed
        compare(findAll(r, "downloadProblemLine").length, 0)
        compare(standInFrame.toasts.length, 1)                  // said once
        compare(standInFrame.lastToast().text, "The downloader was told to stop")
        compare(standInFrame.lastToast().detail, "Saltwater Kings. The list may be out of date.")
    }

    // ---- the review line, whatever the list holds ----

    function test_25_the_review_line_shows_with_no_rows_and_after_a_failed_load() {
        var three = [{ release: { releaseId: "r-1" } }, { release: { releaseId: "r-2" } }, { release: { releaseId: "r-3" } }]
        apiClient.acquisitionReviewReleases = three
        // The first load fails: the line still leads to the review page.
        var page = makePage()
        apiClient.answer("Connection refused", apiClient.ticketOf("fetchMediaAcquisition"))
        waitForRendering(page)
        verify(shown(find(page, "downloadsFailed"), page))
        var line = find(page, "downloadsReviewLine")
        verify(shown(line, page), "the review line after a failed load")
        compare(find(line, "downloadsReviewWords").text, "3 downloads are waiting for your review")
        verify(line.mapToItem(page, 0, 0).y > find(page, "downloadsFailed").mapToItem(page, 0, 0).y)
        press(page, find(line, "downloadsReviewButton"))
        compare(page.stackView.currentItem.objectName, "reviewStandIn")
        page.stackView.pop(StackView.Immediate)
        waitForRendering(page)

        // The list is in and empty: the line, and not "Nothing is downloading.".
        var empty = openSample([], { activeCount: 0, downloadingCount: 0, needsAttentionCount: 0, recentCompletedCount: 0 })
        line = find(empty, "downloadsReviewLine")
        verify(shown(line, empty), "the review line with no rows")
        verify(!shown(find(empty, "downloadsHeadline"), empty))
        var header = shownNamed(empty, "downloadsGroupHeader")
        compare(header.map(function(h) { return h.title + "|" + h.detail }).join(" "), "Needs you|")
        // Nothing waits: the empty page as before.
        apiClient.says({ acquisitionReviewReleases: [] })
        waitForRendering(empty)
        verify(!shown(find(empty, "downloadsReviewLine"), empty))
        compare(find(empty, "downloadsHeadline").text, "Nothing is downloading.")
        verify(shown(find(empty, "downloadsHeadline"), empty))
    }

    // ---- more than the page's own 50 ----

    function test_26_with_more_than_fifty_the_page_says_only_the_first_are_shown() {
        var page = openSample(many(50), { activeCount: 60, downloadingCount: 60, needsAttentionCount: 0, recentCompletedCount: 0 })
        tryVerify(function() { return findAll(page, "downloadRow").length === 50 }, 3000)
        var more = find(page, "downloadsMoreThanShown")
        verify(shown(more, page))
        compare(more.text, "Only the first 50 downloads are shown.")
        // Under the last group.
        var progress = find(page, "downloadsProgress")
        verify(more.mapToItem(page, 0, 0).y >= progress.mapToItem(page, 0, progress.height).y)
        apiClient.says({ mediaAcquisitionStatus: sample(many(50), bulkCounts(50)), mediaAcquisitionItems: many(50) })
        verify(!shown(find(page, "downloadsMoreThanShown"), page))
    }

    // ---- an action the row no longer offers ----

    function test_27_an_action_the_row_no_longer_offers_does_nothing() {
        var page = openSample()
        var r = row(page, salt)
        pick(page, salt, "Stop downloading…")
        sheetOf(page)
        // While the question is open, the frame's look brings the download without that action.
        var items = without(salt, "cancel_acquisition_downloads")
        apiClient.says({ mediaAcquisitionStatus: sample(items), mediaAcquisitionItems: items })
        var tickets = apiClient.lastTicket
        answerSheet(page, true)
        wait(30)
        compare(apiClient.sent("cancelAcquisitionSubscription"), 0)
        compare(apiClient.lastTicket, tickets)                  // no request with nothing in it
        compare(r.busy, "")
        compare(r.problem, "")
        // Picked from a menu that was open before the list moved: nothing is asked.
        r.menuPicked("cancel_acquisition_downloads")
        wait(30)
        verify(!page.questionSheet.opened)

        // A failure line whose action the row no longer offers goes when the list says so.
        pick(page, salt, "Remove from downloads…")
        answerSheet(page, true)
        apiClient.answer("Connection refused", apiClient.ticketOf("cancelAcquisitionSubscription"))
        compare(r.problem, "Could not remove it from downloads.")
        apiClient.says({ mediaAcquisitionStatus: sample(items), mediaAcquisitionItems: items })
        compare(r.problem, "Could not remove it from downloads.")   // still offered: it stays
        items = without(salt, "remove_acquisition_request", items)
        apiClient.says({ mediaAcquisitionStatus: sample(items), mediaAcquisitionItems: items })
        compare(r.problem, "")
        verify(!r.canRetry)

        // The other order: the list without the action comes while the press is out, then the
        // press fails. The row no longer offers it, so nothing is said and no "Try again" stays.
        var halcyonItems = sampleItems()
        pick(page, halcyon, "Remove from downloads…")
        answerSheet(page, true)
        var h = row(page, halcyon)
        compare(h.busy, "menu")
        halcyonItems = without(halcyon, "remove_acquisition_request", halcyonItems)
        apiClient.says({ mediaAcquisitionStatus: sample(halcyonItems), mediaAcquisitionItems: halcyonItems })
        apiClient.answer("Connection refused", apiClient.ticketOf("cancelAcquisitionSubscription"))
        waitForRendering(page)
        compare(h.busy, "")
        compare(h.problem, "")
        verify(!h.canRetry)
        compare(findAll(h, "downloadProblemLine").length, 0)
        // The same list again (only its time differs) says nothing either.
        apiClient.says({ mediaAcquisitionStatus: sample(halcyonItems), mediaAcquisitionItems: halcyonItems })
        compare(h.problem, "")
    }

    // ---- opened for a download past the frame's 12 ----

    function test_28_opened_for_a_download_the_frames_twelve_does_not_hold() {
        var items = many(30)
        var page = makePage({ focusIntentId: "bulk-30" })
        // The frame asked for 12 while Downloads was not on top; that look comes first.
        var twelve = items.slice(0, 12)
        apiClient.says({ mediaAcquisitionStatus: sample(twelve, bulkCounts(30)), mediaAcquisitionItems: twelve })
        waitForRendering(page)
        var missing = find(page, "downloadsFocusMissing")
        verify(!shown(missing, page), "a look of 12 cannot say it is gone")
        apiClient.downloadsArrive(sample(items, bulkCounts(30)))
        tryVerify(function() { return row(page, "bulk-30") !== null })
        verify(!shown(missing, page))
        // A whole list without it: it is gone.
        var rest = items.slice(0, 29)
        apiClient.says({ mediaAcquisitionStatus: sample(rest, bulkCounts(29)), mediaAcquisitionItems: rest })
        waitForRendering(page)
        verify(shown(missing, page))
    }

    // ---- a tab or a search that shows nothing ----

    function test_29_a_tab_or_a_search_that_shows_nothing_says_so() {
        var items = sampleItems().filter(function(one) { return one.intentId !== nine })
        var page = openSample(items, { recentCompletedCount: 0 })
        verify(!shown(find(page, "downloadsNothingShown"), page))
        var segments = findAll(find(page, "downloadsTabs"), "segment")
        press(page, segments[3])                                // Done 0
        compare(page.store.tab, "done")
        waitForRendering(page)
        var nothing = find(page, "downloadsNothingShown")
        verify(shown(nothing, page))
        compare(nothing.text, "Nothing is done yet.")
        compare(rows(page).length, 0)
        verify(nothing.mapToItem(page, 0, 0).y > find(page, "downloadsTabs").mapToItem(page, 0, 0).y)
        press(page, segments[0])
        verify(!shown(find(page, "downloadsNothingShown"), page))
        page.setSearchQuery("no such title")
        waitForRendering(page)
        verify(shown(nothing, page))
        compare(nothing.text, "No download matches your search.")
        page.setSearchQuery("")
        verify(!shown(nothing, page))
    }

    // ---- what the server says of a download, in the opened row ----

    function test_30_an_opened_row_says_what_the_server_says_of_it() {
        var items = sampleItems()
        var at = items.map(function(one) { return one.intentId }).indexOf(winter)
        items[at] = Object.assign(items[at], {
            phase: "accepted_by_manager", phaseLabel: "Accepted by manager", managerLabel: "Sonarr (sonarr)",
            detail: "The manager accepted the item and is still looking for a valid release. No downloader has accepted it yet.",
            children: [Object.assign(waitingPart("winter-part", "S01E09"), {
                phase: "accepted_by_manager", detail: "Sonarr has not picked a copy of this episode yet." })] })
        var emberAt = items.map(function(one) { return one.intentId }).indexOf(ember)
        items[emberAt].detail = "The downloader found few sources for this copy, so it may be slow."
        var page = openSample(items)
        var r = row(page, winter)
        compare(r.sentence, "Sonarr is looking for a copy.")
        pressRow(page, winter)
        verify(r.open)
        waitForRendering(page)
        // Its sentence already says what the server's detail says: no second line.
        compare(find(r, "downloadPartsDetail"), null)
        var part = shownNamed(r, "downloadPart")[0]
        compare(find(part, "downloadPartSentence").text, "Sonarr is looking for a copy.")
        var status = find(part, "downloadPartStatus")
        verify(shown(status, part))
        compare(status.text, "Sonarr has not picked a copy of this episode yet.")
        verify(status.mapToItem(part, 0, 0).y > find(part, "downloadPartSentence").mapToItem(part, 0, 0).y)
        // A detail that says more is the first line of the opened panel.
        var emberRow = row(page, ember)
        pressRow(page, ember)
        verify(emberRow.open)
        waitForRendering(page)
        var said = find(emberRow, "downloadPartsDetail")
        verify(shown(said, emberRow))
        compare(said.text, "The downloader found few sources for this copy, so it may be slow.")
        var emberPart = shownNamed(emberRow, "downloadPart")[0]
        verify(said.mapToItem(emberRow, 0, 0).y < emberPart.mapToItem(emberRow, 0, 0).y)
        // A row whose server says nothing more has no such line.
        pressRow(page, salt)
        compare(find(row(page, salt), "downloadPartsDetail"), null)
    }

    // ---- an action that opens something, with the server's question ----

    function test_31_an_opening_action_with_a_question_asks_first() {
        var items = extraItems()
        items[0].actions = items[0].actions.map(function(action) {
            if (action.id === "add_debrid_account") {
                action.confirmText = "Open the debrid add-on to add an account?"
            }
            return action
        })
        var page = openSample(items, { activeCount: 8 })
        var stack = page.stackView
        pick(page, "quiet-harbor", "Open the add-on…")
        var sheet = sheetOf(page)
        compare(sheet.title, "Open the debrid add-on to add an account?")
        compare(sheet.cancelText, "Cancel")
        compare(sheet.confirmText, "Open the add-on")
        verify(!sheet.destructive)
        compare(stack.currentItem, page)                        // nothing opened yet
        answerSheet(page, false)
        compare(stack.currentItem, page)
        pick(page, "quiet-harbor", "Open the add-on…")
        compare(standInFrame.openedAddons, [])                  // nothing opened on "No"
        answerSheet(page, true)
        compare(standInFrame.openedAddons, ["elixir.modules.debrid"])
        compare(stack.currentItem, page)
        compare(apiClient.sent("cancelAcquisitionSubscription") + apiClient.sent("retryAcquisitionRelease"), 0)
        // The question is the store's: the page builds none of its own from the store's insides.
        compare(page.openQuestion, undefined)
    }

    // ---- the order of the rows, worked out once per list ----

    function test_32_the_rows_order_is_worked_out_once_per_list() {
        var page = openSample(many(30), bulkCounts(30))
        tryVerify(function() { return findAll(page, "downloadRow").length === 30 }, 3000)
        compare(page.shownOrder.length, 30)
        compare(page.shownOrder[0], "bulk-1")
        var worked = page.orderWorked
        var items = many(30)
        items[4].progressPercent = 77                           // one moves
        apiClient.says({ mediaAcquisitionStatus: sample(items, bulkCounts(30)), mediaAcquisitionItems: items })
        waitForRendering(page)
        compare(page.orderWorked, worked + 1)                   // once, not once per row
        // The rows still find their neighbours and the last of each group.
        verify(row(page, "bulk-5").above === row(page, "bulk-4"))
        verify(row(page, "bulk-5").below === row(page, "bulk-6"))
        compare(row(page, "bulk-1").above, null)
        compare(row(page, "bulk-30").below, null)
        verify(row(page, "bulk-30").last)
        verify(!row(page, "bulk-29").last)
        // A search: the order follows what is shown.
        page.setSearchQuery("Bulk 2")                          // Bulk 2, Bulk 20 to Bulk 29
        waitForRendering(page)
        compare(page.shownOrder.join(","), ["bulk-2"].concat([20, 21, 22, 23, 24, 25, 26, 27, 28, 29].map(function(n) { return "bulk-" + n })).join(","))
        verify(row(page, "bulk-2").below === row(page, "bulk-20"))
        verify(row(page, "bulk-29").last)
    }

    // ---- a narrow window ----

    function test_33_a_narrow_page_keeps_every_row_apart() {
        testWindow.width = 560
        try {
            var page = openSample(extraItems(), { activeCount: 8 })
            var all = rows(page)
            verify(all.length === 9)
            all.forEach(function(r) {
                verify(r.width <= 560 - 64, r.title + " is " + r.width + " wide")
                verify(!r.wide, r.title + " is laid out for a narrow page")
            })
            // The longest button stands whole and clear of the words: the words run under it, on
            // a line of their own.
            var lantern = row(page, "lantern-bay")
            var button = find(lantern, "downloadAction")
            compare(button.text, "Look for missing episodes")
            verify(button.width >= button.implicitWidth)
            var sentence = find(lantern, "downloadSentence")
            verify(sentence.mapToItem(lantern, 0, 0).y >= button.mapToItem(lantern, 0, button.height).y)
            var title = find(lantern, "downloadTitle")
            verify(title.mapToItem(lantern, title.width, 0).x <= button.mapToItem(lantern, 0, 0).x - 12)

            // An opened row's parts keep apart too, inside their panel, with no size and speed.
            pressRow(page, salt)
            waitForRendering(page)
            var salty = row(page, salt)
            var panel = find(salty, "downloadParts")
            var parts = shownNamed(salty, "downloadPart")
            verify(parts.length > 0)
            parts.forEach(function(part) {
                var boxes = ["downloadPartTitle", "downloadPartPill", "downloadPartSentence", "downloadPartPercent", "downloadPartBar"]
                    .map(function(name) { return find(part, name) })
                    .filter(function(item) { return item !== null && shown(item, part) && item.width > 0 })
                    .map(function(item) {
                        var at = item.mapToItem(panel, 0, 0)
                        return { name: item.objectName, x: at.x, r: at.x + item.width, y: at.y, b: at.y + item.height }
                    })
                boxes.forEach(function(one, i) {
                    verify(one.x >= 0 && one.r <= panel.width, one.name + " runs past the panel: " + one.r + " of " + panel.width)
                    boxes.slice(i + 1).forEach(function(other) {
                        if (one.y < other.b && other.y < one.b) {
                            verify(Math.max(other.x - one.r, one.x - other.r) >= 6, one.name + " and " + other.name + " overlap")
                        }
                    })
                })
                verify(!shown(find(part, "downloadPartSize"), part))
            })
        } finally {
            testWindow.width = 1280
        }
    }
}
