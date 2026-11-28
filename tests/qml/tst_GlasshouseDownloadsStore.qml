import QtQuick
import QtQuick.Window
import QtTest
import Elixir 1.0
import Elixir.Testing 1.0
import "../../src/qml/glasshouse/downloads" as Downloads
import "support" as Support

// The store behind the Downloads page, alone, on a stand-in client: every row of the sample
// server's list in words, rows kept in place while the shared list keeps arriving, which list is
// the truth, what it asks and when, the tabs and the search, what an opened row shows, the
// server's actions (the question, what is sent, the words after), the review line, the
// protection card and the download the page was opened for.
TestCase {
    id: testCase
    name: "GlasshouseDownloadsStore"
    when: windowShown

    LibraryModel { id: libraryModel }
    Support.DownloadsClient { id: apiClient }

    Window {
        id: testWindow
        width: 400; height: 300
        visible: true
        Item { id: host; anchors.fill: parent }
    }

    Component {
        id: storeComponent
        Downloads.DownloadsStore { loadLimit: 50 }
    }
    // The rows on screen, to see that a list arriving again keeps them.
    Component {
        id: viewComponent
        Repeater {
            delegate: Item { width: 10; height: 10 }
        }
    }

    SignalSpy { id: changedSpy; signalName: "dataChanged" }
    SignalSpy { id: insertedSpy; signalName: "rowsInserted" }
    SignalSpy { id: removedSpy; signalName: "rowsRemoved" }

    readonly property string salt: "6fc1fdcf-02d6-5d15-9622-072660876412"
    readonly property string ember: "e0af490f-b081-5888-a65b-2c9767d9b8c2"
    readonly property string small: "890de1ad-1ad8-51ed-9f2e-016de4c4f08f"
    readonly property string iron: "3b92b061-0ccb-5af3-840d-c3a8ad5bfaeb"
    readonly property string halcyon: "45d9f0f4-7b21-59fd-8504-f2f5d8241cc9"
    readonly property string winter: "1cdb6806-e210-576a-b72b-a7f085d4cd20"
    readonly property string nine: "b48c911f-85b9-5726-bc78-967b8a08e495"
    readonly property string ironRelease: "e47370d8-16b8-5542-ab99-b0d8d6deb07f"

    // ---- the sample server's list (fixtures S15, acquisition.json), shapes as it sends them ----

    function evidence(extra) {
        var out = [{ label: "Source", value: "Torrentio (torrentio_stremio)", tone: "neutral" }]
        return out.concat(extra || [])
    }
    function routed() {
        return [{ label: "Route", value: "Torrent via protected downloader egress", tone: "neutral" },
                { label: "Route provider", value: "Torrent downloader (qbittorrent)", tone: "neutral" }]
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
    function transfer(id, title, downloadId, releaseId, subtitle, change) {
        return Object.assign({
            id: id, title: title, releaseId: releaseId,
            sourceProviderLabel: "Torrentio (torrentio_stremio)",
            routeProviderLabel: "Torrent downloader (qbittorrent)", routeLogicalId: "downloaders.torrent.default",
            subtitle: subtitle, downloadId: downloadId, status: "downloading", phase: "downloading", phaseLabel: "Downloading",
            headline: "Downloading via Protected torrent downloader.",
            detail: "Submitted through torrent fallback. downloaders.torrent.default",
            downloaderLabel: "Protected torrent downloader", protocol: "torrent via protected downloader egress"
        }, change || ({}))
    }
    function waitingPart(id, title, phase) {
        return { id: id, title: title, sourceProviderLabel: "Torrentio (torrentio_stremio)",
                 status: phase === "finding_another_release" ? "searching" : "pending", phase: phase || "requested",
                 phaseLabel: phase === "finding_another_release" ? "Finding another release" : "Requested",
                 headline: phase === "finding_another_release" ? "Trying next release." : "Waiting for source search.",
                 progressPercent: null, etaSeconds: null }
    }
    function saltwaterParts() {
        var ids = ["b34b5642-6f43-5b05-a222-64364e5533af", "10bcdf42-dce5-58b0-8536-3d67bebcdba4",
                   "c7f826c8-3b6d-579f-afb3-ffa2f06ecccb", "6e8a66a3-0000-5000-8000-000000000004",
                   "56b939a6-0000-5000-8000-000000000005", "af6efd7e-0000-5000-8000-000000000006"]
        var out = []
        for (var i = 0; i < ids.length; ++i) {
            out.push(transfer(ids[i], "S01E0" + (i + 1), "standine743208e134a57678d34a8daafa806b40",
                              "130603f1-9c63-5bb6-bb05-713baf0c9e02", "Saltwater.Kings.S01.1080p.WEB.x264-STANDIN · 1080p", {
                progressPercent: 62.0, etaSeconds: 360, sizeBytes: 15784004812, downloadedBytes: 9771050598,
                remainingBytes: 6012954214, downloadRateBps: 11200000, uploadRateBps: 1450000,
                connectedSeeds: 14, connectedPeers: 6, knownSeeds: 212, knownPeers: 41, availability: 18.4 }))
        }
        out.push(waitingPart("921ce254-0000-5000-8000-000000000007", "S01E07"))
        out.push(waitingPart("fc1c59bb-0000-5000-8000-000000000008", "S01E08"))
        return out
    }
    function halcyonParts() {
        var out = [waitingPart("9653a1ff-7703-58cd-9375-725b7032d744", "S02E01", "finding_another_release")]
        for (var i = 2; i <= 12; ++i) {
            out.push(waitingPart("halcyon-part-" + i, "S02E" + (i < 10 ? "0" : "") + i))
        }
        return out
    }
    function common(id, title, type, year) {
        return { intentId: id, title: title, mediaType: type, year: year,
                 managerLabel: "Torrentio (torrentio_stremio)", source: "acquisition_subscription",
                 createdAt: "2026-11-19T13:00:00Z", updatedAt: "2026-11-19T13:00:04Z" }
    }
    function sampleItems() {
        return [
            Object.assign(common(salt, "Saltwater Kings", "tv", 2021), {
                requestMode: "monitored", requestLabel: "Monitored acquisition", oneShot: false,
                phase: "downloading", phaseLabel: "Downloading", headline: "6 transfers downloading.",
                detail: "6 downloading out of 8 targets.", targetCount: 8, displayedChildCount: 8, hiddenChildCount: 0,
                evidence: evidence([{ label: "Targets", value: "8", tone: "neutral" },
                                    { label: "Downloading", value: "6", tone: "success" }]).concat(routed()),
                actions: [cancelAction(salt)], stage: "downloading", stageLabel: "Downloading",
                progressPercent: 46.5, etaSeconds: 360, downloaderLabel: "Protected torrent downloader",
                children: saltwaterParts() }),
            Object.assign(common(ember, "Ember Street", "tv", 2024), {
                requestLabel: "One-time episode request", oneShot: true,
                phase: "downloading", phaseLabel: "Downloading", headline: "1 transfer downloading.",
                detail: "1 downloading out of 1 targets.", targetCount: 1, displayedChildCount: 1, hiddenChildCount: 0,
                evidence: evidence([{ label: "Targets", value: "1", tone: "neutral" }]).concat(routed()),
                actions: [cancelAction(ember)], progressPercent: 18.0, etaSeconds: 840,
                downloaderLabel: "Protected torrent downloader",
                children: [transfer("48e3c469-cba6-52c2-a5d2-fe160bb78e74", "S01E05", "standinb05aad275ea25078960079b2cf52bacc0",
                                    "f87df8e0-658b-5846-b02c-bcece8386436", "Ember.Street.S01E05.1080p.WEB.x264-STANDIN · 1080p", {
                    progressPercent: 18.0, etaSeconds: 840, sizeBytes: 2254857830, downloadedBytes: 429496729,
                    downloadRateBps: 4600000, uploadRateBps: 650000, connectedSeeds: 9, connectedPeers: 3,
                    knownSeeds: 87, knownPeers: 15, availability: 9.6 })] }),
            Object.assign(common(small, "Small Hours", "movies", 2021), {
                requestLabel: "One-time movie request", oneShot: true,
                phase: "importing", phaseLabel: "Importing", headline: "1 transfer importing.",
                detail: "1 importing out of 1 targets.", targetCount: 1, displayedChildCount: 1, hiddenChildCount: 0,
                evidence: evidence([{ label: "Importing", value: "1", tone: "success" }]).concat(routed()),
                actions: [cancelAction(small)], progressPercent: 100.0, etaSeconds: null,
                downloaderLabel: "Protected torrent downloader",
                children: [transfer("484e7186-6617-5ef4-850d-3d0b2a55b618", "Small.Hours.2021.1080p.WEB.x264-STANDIN",
                                    "standin57fd3288a5205b8f88e9657907fdaeab0", "600266bf-8e79-5c58-9962-309014dec0cc",
                                    "Small.Hours.2021.1080p.WEB.x264-STANDIN · 1080p", {
                    status: "importing", phase: "importing", phaseLabel: "Importing", headline: "Importing into Elixir.",
                    progressPercent: 100.0 })] }),
            Object.assign(common(iron, "Iron Meadow", "movies", 2017), {
                requestLabel: "One-time movie request", oneShot: true,
                phase: "needs_attention", phaseLabel: "Needs attention", headline: "1 transfer need attention.",
                detail: "1 failed out of 1 targets.", targetCount: 1, displayedChildCount: 1, hiddenChildCount: 0,
                blocker: { code: "source_target_blocked", title: "Acquisition needs attention",
                           detail: "The release stalled and is waiting for the user to approve it, pick files, or find another copy.",
                           severity: "warning" },
                evidence: evidence([{ label: "Failed", value: "1", tone: "warning" }]).concat(routed()),
                actions: [
                    { id: "find_another_release", label: "Find another release", kind: "secondary",
                      confirmText: "Search for another release for the affected target?", releaseId: ironRelease,
                      subscriptionId: iron, retryMode: "source_discovery" },
                    { id: "retry_missing", label: "Retry missing", kind: "secondary",
                      confirmText: "Retry missing or failed targets from this acquisition request? Imported files are not touched.",
                      subscriptionId: iron, retryMode: "missing_targets" },
                    removeAction(iron)
                ],
                progressPercent: 37.0, etaSeconds: 8640000, downloaderLabel: "Protected torrent downloader",
                children: [transfer("bd9890f4-1bb1-547c-ba28-dcd0d41e773c", "Iron.Meadow.2017.1080p.WEB.x264-STANDIN",
                                    "standin7afaf16c835c5756a3178f59b59942670", ironRelease, "Iron.Meadow.2017.1080p.WEB.x264-STANDIN · 1080p", {
                    status: "stalledDL", phase: "needs_attention", phaseLabel: "Needs attention",
                    headline: "The release stalled and is waiting for the user to approve it, pick files, or find another copy.",
                    detail: "The release stalled and is waiting for the user to approve it, pick files, or find another copy.",
                    blocker: { code: "source_target_blocked", title: "Acquisition needs attention",
                               detail: "The release stalled and is waiting for the user to approve it, pick files, or find another copy.",
                               severity: "warning" },
                    progressPercent: 37.0, etaSeconds: 8640000, sizeBytes: 6335076761, downloadedBytes: 2362232012,
                    downloadRateBps: 0, uploadRateBps: 0, connectedSeeds: 0, connectedPeers: 0, knownSeeds: 0,
                    knownPeers: 3, availability: 0.37 })] }),
            Object.assign(common(halcyon, "Halcyon Run", "anime", 2022), {
                requestLabel: "Monitored acquisition", oneShot: false,
                phase: "requested", phaseLabel: "Requested", headline: "Waiting for source search.",
                detail: "0 of 12 targets imported.", targetCount: 12, displayedChildCount: 12, hiddenChildCount: 0,
                evidence: evidence([{ label: "Targets", value: "12", tone: "neutral" }]),
                actions: [removeAction(halcyon)], progressPercent: 0.0, etaSeconds: null, downloaderLabel: null,
                children: halcyonParts() }),
            Object.assign(common(winter, "Winter Almanac", "tv", 2023), {
                requestLabel: "One-time episode request", oneShot: true,
                phase: "requested", phaseLabel: "Requested", headline: "Waiting for source search.",
                detail: "0 of 1 targets imported.", targetCount: 1, displayedChildCount: 1, hiddenChildCount: 0,
                evidence: evidence([{ label: "Targets", value: "1", tone: "neutral" }]),
                actions: [removeAction(winter)], progressPercent: 0.0, etaSeconds: null, downloaderLabel: null,
                children: [waitingPart("25722624-36ba-5630-9bb7-8c422ceccd4f", "S01E09")] }),
            Object.assign(common(nine, "Nine Rivers", "movies", 2018), {
                requestLabel: "One-time movie request", oneShot: true,
                phase: "completed", phaseLabel: "Downloaded", headline: "All targets imported.",
                detail: "1 imported out of 1 targets.", targetCount: 1, displayedChildCount: 1, hiddenChildCount: 0,
                evidence: evidence([{ label: "Targets", value: "1", tone: "neutral" },
                                    { label: "Imported", value: "1", tone: "success" }]).concat(routed()),
                actions: [removeAction(nine)], stage: "ready", progressPercent: 100.0, etaSeconds: null,
                downloaderLabel: "Protected torrent downloader",
                children: [transfer("c21ffcb6-c067-5610-b56d-90615f49f328", "Nine.Rivers.2018.1080p.WEB.x264-STANDIN",
                                    "standin1f3d699d0e075d809b06bfbdb45946590", "a6a94261-cdc1-5050-9e5c-16afdf35a745",
                                    "Nine.Rivers.2018.1080p.WEB.x264-STANDIN · 1080p", {
                    status: "imported", phase: "completed", phaseLabel: "Downloaded", headline: "Imported.",
                    detail: "Imported into the Elixir library.", progressPercent: 100.0 })] })
        ]
    }
    function sample(items, counts) {
        return Object.assign({
            updatedAt: "2026-11-26T10:00:0" + (++testCase.tick % 10) + "Z", activeCount: 6, downloadingCount: 2,
            needsAttentionCount: 1, recentCompletedCount: 1, totalDownloadRateBps: 15800000, totalUploadRateBps: 2100000,
            items: items === undefined ? sampleItems() : items
        }, counts || ({}))
    }
    property int tick: 0

    // What the sample has none of: a download to review with every kind of action, one that
    // failed, and a finished one whose title is in the library.
    function quietHarbor() {
        return Object.assign(common("quiet-harbor", "Quiet Harbor", "tv", 2020), {
            requestLabel: "One-time episode request", phase: "review_required", phaseLabel: "Review required",
            headline: "Elixir could not tell which episode this is.", targetCount: 1,
            actions: [
                { id: "open_review", label: "Review", kind: "primary", releaseId: "r-quiet", subscriptionId: "s-quiet",
                  navigateView: "acquisition_review" },
                { id: "open_show", label: "Open show", kind: "secondary", navigateView: "media_detail", navigateMediaItemId: "m-quiet" },
                { id: "add_debrid_account", label: "Add debrid account", kind: "secondary",
                  navigateExtensionId: "elixir.modules.debrid", navigateView: "extension_control" },
                { id: "pause_everything", label: "Pause everything", kind: "secondary" },
                { id: "retry_import", label: "Retry import", kind: "secondary", releaseId: "r-quiet-import", retryMode: "import",
                  confirmText: "Retry the import of this release?" },
                removeAction("quiet-harbor"),
                cancelAction("quiet-harbor")
            ],
            children: [] })
    }
    function lanternBay() {
        return Object.assign(common("lantern-bay", "Lantern Bay", "tv", 2019), {
            requestLabel: "One-time episode request", phase: "failed", phaseLabel: "Failed",
            headline: "No release could be found.", blocker: { code: "no_release_found", title: "no_release_found", severity: "warning" },
            actions: [{ id: "retry_missing", label: "Retry missing", kind: "secondary", subscriptionId: "lantern-bay" }],
            children: [] })
    }
    function paperLanterns() {
        return Object.assign(common("paper-lanterns", "Paper Lanterns", "tv", 2020), {
            mediaItemId: "lib-paper", requestLabel: "Season 2 requested", phase: "completed", phaseLabel: "Downloaded",
            headline: "All targets imported.",
            actions: [{ id: "open_show", label: "Open show", kind: "secondary", navigateView: "media_detail",
                        navigateMediaItemId: "lib-paper" }, removeAction("paper-lanterns")],
            children: [] })
    }
    // A manager's download: no actions from the server but this one made up for the test, with
    // no copy named, so finding another goes the manager's way.
    function managerItem() {
        return { intentId: "manager-1", title: "Old Harbour", mediaType: "movies", year: 2011, phase: "needs_attention",
                 headline: "The download stalled.", actions: [{ id: "find_another_release", label: "Find another release" }],
                 children: [] }
    }
    function extraItems() {
        return sampleItems().concat([quietHarbor(), lanternBay(), paperLanterns(), managerItem()])
    }

    function init() {
        apiClient.forget()
        apiClient.folds = false
        apiClient.downloadsOut = false
        apiClient.downloadsQueued = 0
        apiClient.itemTextsGiven = null
        apiClient.textsOffered = true
        apiClient.baseUrl = "http://192.168.1.20:44301"
        apiClient.authToken = "token"
        apiClient.mediaAcquisitionItems = []
        apiClient.mediaAcquisitionStatus = ({})
        apiClient.acquisitionReviewReleases = []
        apiClient.networkProtectionStatus = ({})
        libraryModel.setItems([])
        changedSpy.clear()
        insertedSpy.clear()
        removedSpy.clear()
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
    }

    function makeStore(properties) {
        var store = createTemporaryObject(storeComponent, host, Object.assign({ active: true }, properties || ({})))
        verify(store !== null)
        return store
    }
    // A store with a list in, from its own load.
    function loadedStore(status) {
        var store = makeStore()
        compare(apiClient.last("fetchMediaAcquisition").args, [50])
        verify(apiClient.downloadsArrive(status === undefined ? sample() : status) !== 0)
        verify(store.loaded)
        verify(!store.loading)
        return store
    }
    function rowOf(store, id) {
        var i = store.rows.indexOfKey(id)
        verify(i >= 0, "no row " + id)
        return store.rows.get(i)
    }
    function press(send) {
        var ticket = apiClient.beginRequestTicket()
        var sent = send()
        apiClient.endRequestTicket(ticket)
        return sent
    }
    function lineOf(lines, label) {
        for (var i = 0; i < lines.length; ++i) {
            if (lines[i].label === label) return lines[i]
        }
        return null
    }
    function ids(list) {
        return list.map(function(one) { return one.id }).join(",")
    }
    function texts(list) {
        return list.map(function(one) { return one.text }).join(",")
    }

    // ---- the rows ----

    function test_every_sample_download_in_words() {
        var store = loadedStore()
        compare(store.rows.count, 7)

        var row = rowOf(store, salt)
        compare(row.title, "Saltwater Kings")
        compare(row.subWords, "Season 1 · 8 episodes")
        compare(row.kind, "tv")
        compare(row.posterUrl, "")
        compare(row.group, "progress")
        compare(row.pill, "downloading")
        compare(row.pillWords, "Downloading")
        compare(row.sentence, "6 min left")
        compare(row.sentenceTone, "")
        compare(row.problemDetail, "")
        fuzzyCompare(row.progress, 0.465, 0.0001)
        verify(!row.indeterminate)
        compare(row.percentWords, "47%")
        compare(row.sizeWords, "9.1 of 14.7 GB")            // the pack once, not eight times
        compare(row.speedWords, "10.7 MB/s")
        compare(row.action, "")
        compare(row.actionWords, "")
        compare(ids(row.menu), "cancel_acquisition_downloads")
        compare(texts(row.menu), "Stop downloading…")
        verify(row.menu[0].destructive)
        compare(row.partCount, 8)
        verify(row.canOpen)
        compare(row.releaseId, "")
        verify(row.visible)

        row = rowOf(store, ember)
        compare(row.subWords, "S1 · E5")
        compare(row.pill, "downloading")
        compare(row.sentence, "14 min left")
        compare(row.percentWords, "18%")
        compare(row.sizeWords, "410 MB of 2.1 GB")          // each figure in its own unit
        compare(row.speedWords, "4.4 MB/s")
        compare(ids(row.menu), "cancel_acquisition_downloads")
        compare(row.partCount, 1)

        row = rowOf(store, small)
        compare(row.kind, "film")
        compare(row.subWords, "Movie · 2021")
        compare(row.group, "progress")
        compare(row.pill, "finishing")
        compare(row.pillWords, "Finishing up")
        compare(row.sentence, "Adding to your library…")
        compare(row.progress, 1)
        compare(row.percentWords, "")
        compare(row.sizeWords, "")
        compare(row.speedWords, "")
        compare(row.action, "")
        compare(ids(row.menu), "cancel_acquisition_downloads")

        row = rowOf(store, iron)
        compare(row.kind, "film")
        compare(row.subWords, "Movie · 2017")
        compare(row.group, "needs")
        compare(row.pill, "needs")
        compare(row.pillWords, "Needs you")
        // The blocker's title is the server's stand-in, so its own detail speaks.
        compare(row.sentence, "The copy stalled and is waiting for you to approve it, pick files, or find another copy.")
        compare(row.sentenceTone, "attention")
        compare(row.problemDetail, "The copy stalled and is waiting for you to approve it, pick files, or find another copy.")
        fuzzyCompare(row.progress, 0.37, 0.0001)
        compare(row.percentWords, "37%")
        compare(row.sizeWords, "2.2 of 5.9 GB")
        compare(row.speedWords, "")                          // stalled: nothing moves
        compare(row.action, "find_another_release")
        compare(row.actionWords, "Find another copy")
        compare(row.actionKind, "primary")
        compare(ids(row.menu), "retry_missing,remove_acquisition_request")
        compare(texts(row.menu), "Look for it again,Remove from downloads…")   // a film has no episodes
        verify(!row.menu[0].destructive)
        verify(row.menu[1].destructive)

        row = rowOf(store, halcyon)
        compare(row.subWords, "Season 2 · 12 episodes")
        compare(row.group, "progress")
        // The server says "requested", but its first episode is being looked for (W2).
        compare(row.pill, "searching")
        compare(row.pillWords, "Searching")
        compare(row.sentence, "Looking for the best copy…")
        verify(row.indeterminate)
        compare(row.percentWords, "")
        compare(row.sizeWords, "")
        compare(ids(row.menu), "remove_acquisition_request")
        compare(row.partCount, 12)

        row = rowOf(store, winter)
        compare(row.pill, "asked")
        compare(row.subWords, "S1 · E9")
        compare(row.sentence, "Elixir has not looked for it yet.")
        compare(row.action, "")
        compare(row.partCount, 1)

        row = rowOf(store, nine)
        compare(row.group, "done")
        compare(row.pill, "done")
        compare(row.pillWords, "Done")
        compare(row.sentence, "Added to your library")
        compare(row.progress, -1)
        compare(row.action, "")                              // not in the library: nothing to open
        compare(ids(row.menu), "remove_acquisition_request")

        compare(store.headlineWords, "2 downloading, 1 needs you")
        compare(store.countsWords, "1 finishing up · 1 searching · 1 asked for · 1 done · 15.1 MB/s in all")
        compare(JSON.stringify(store.tabs), JSON.stringify([
            { id: "all", label: "All", count: 7 }, { id: "progress", label: "In progress", count: 5 },
            { id: "needs", label: "Needs you", count: 1 }, { id: "done", label: "Done", count: 1 }]))
        compare(store.groupCount("needs"), 1)
        compare(store.groupCount("progress"), 5)
        compare(store.groupCount("done"), 1)
    }

    function test_what_the_sample_has_none_of() {
        libraryModel.setItems([{ id: "lib-paper", type: "series", title: "Paper Lanterns", year: 2020,
                                 updated_at: "2026-11-20 20:00:00", poster_url: "qrc:/icons/play.svg" }])
        var store = loadedStore(sample(extraItems(), { activeCount: 8, recentCompletedCount: 2 }))

        var row = rowOf(store, "quiet-harbor")
        compare(row.group, "needs")
        compare(row.pill, "needs")
        compare(row.sentence, "Elixir could not tell which episode this is.")
        compare(row.action, "open_review")
        compare(row.actionWords, "Review…")
        compare(row.releaseId, "r-quiet")
        // The unknown action is left out; the two that cannot be undone come last.
        compare(ids(row.menu), "open_show,add_debrid_account,retry_import,cancel_acquisition_downloads,remove_acquisition_request")
        compare(texts(row.menu), "Open the title,Open the add-on…,Try adding it again,Stop downloading…,Remove from downloads…")
        verify(row.canOpen)                                 // no parts, but details to show

        row = rowOf(store, "lantern-bay")
        compare(row.group, "needs")
        compare(row.pill, "failed")
        compare(row.pillWords, "Failed")
        compare(row.sentence, "No copy could be found.")     // the title was only a code
        compare(row.sentenceTone, "bad")
        compare(row.action, "retry_missing")
        compare(row.actionWords, "Look for missing episodes")
        compare(row.menu.length, 0)

        row = rowOf(store, "paper-lanterns")
        compare(row.pill, "done")
        compare(row.posterUrl, String(libraryModel.get(libraryModel.indexOfId("lib-paper")).poster))
        verify(row.posterUrl !== "")
        compare(row.mediaItemId, "lib-paper")
        compare(row.action, "open")
        compare(row.actionWords, "Open")
        compare(row.actionKind, "secondary")
        compare(ids(row.menu), "remove_acquisition_request")   // "Open the title" is the button already

        // The title leaves the library: the poster and "Open" go with it.
        libraryModel.setItems([])
        tryVerify(function() { return store.rows.get(store.rows.indexOfKey("paper-lanterns")).action === "" })
        compare(rowOf(store, "paper-lanterns").posterUrl, "")
    }

    function test_what_each_download_is_under_its_title() {
        var show = function(id, type, year, titles, targets) {
            return Object.assign(common(id, id, type, year), {
                requestLabel: "Monitored acquisition", phase: "downloading", targetCount: targets,
                children: titles.map(function(title, i) { return { id: id + "-" + i, title: title, phase: "queued" } }) })
        }
        var store = loadedStore(sample([
            show("across", "tv", 2021, ["S01E08", "S02E01", "S02E02"], 8),
            show("unread", "tv", 2021, ["Unread.Name.2021"], 1),
            show("bare", "anime", 2022, [], 0),
            show("yearless", "tv", 0, [], 0),
            show("one-season", "anime", 2022, ["S03E01", "S03E02"], 0),
            Object.assign(common("film-no-year", "Film", "movies", null), { phase: "queued", children: [] })
        ], { activeCount: 6 }))
        compare(rowOf(store, "across").subWords, "8 episodes")
        compare(rowOf(store, "unread").subWords, "TV show · 2021")
        compare(rowOf(store, "bare").subWords, "Anime · 2022")
        compare(rowOf(store, "yearless").subWords, "TV show")
        compare(rowOf(store, "one-season").subWords, "Season 3 · 2 episodes")   // no count from the server: the parts
        compare(rowOf(store, "film-no-year").subWords, "Movie")
        // The server's own phrase is among the technical lines.
        compare(lineOf(store.technicalLines("across"), "Asked for").value, "Monitored download")
    }

    function test_the_sentence_of_a_problem() {
        var problem = function(id, blocker, headline) {
            return Object.assign(common(id, id, "movies", 2020), {
                phase: "needs_attention", headline: headline, blocker: blocker, children: [] })
        }
        var store = loadedStore(sample([
            problem("own-title", { code: "x", title: "The copy stalled.", detail: "The user must pick files." }, "Headline here."),
            problem("own-detail", { code: "x", title: "copy_stalled", detail: "The user must pick the user's files." }, "Headline here."),
            problem("headline", { code: "x", title: "copy_stalled" }, "The acquisition is stuck."),
            problem("nothing", { code: "x", title: "copy_stalled" }, "")
        ], { activeCount: 4 }))
        compare(rowOf(store, "own-title").sentence, "The copy stalled.")
        compare(rowOf(store, "own-title").problemDetail, "You must pick files.")
        compare(rowOf(store, "own-detail").sentence, "You must pick your files.")
        compare(rowOf(store, "headline").sentence, "The download is stuck.")
        compare(rowOf(store, "nothing").sentence, "Needs you")
    }

    // V69: asking for the waiting list changes data on the server, and the frame keeps it fresh.
    function test_the_review_list_is_never_asked_for() {
        var store = makeStore({ active: false })
        store.active = true
        apiClient.says({ acquisitionReviewReleases: [{ release: { releaseId: "x" } }] })
        apiClient.says({ mediaAcquisitionStatus: sample(), mediaAcquisitionItems: sampleItems() })
        store.active = false
        store.active = true
        compare(apiClient.sent("fetchAcquisitionReleases"), 0)
        compare(store.reviewLineWords, "1 download is waiting for your review")   // read from what the frame keeps
        verify(store.askReviews === undefined)
    }

    function test_a_list_arriving_again_unchanged_keeps_every_row_and_asks_nothing() {
        var store = loadedStore()
        var view = createTemporaryObject(viewComponent, host, { model: store.rows })
        compare(view.count, 7)
        var before = []
        for (var i = 0; i < view.count; ++i) before.push(view.itemAt(i))
        var calls = apiClient.calls.length
        changedSpy.target = store.rows
        insertedSpy.target = store.rows
        removedSpy.target = store.rows
        var version = store.rowsVersion

        // The frame's look, as it comes every 4 seconds: a new time, nothing else.
        apiClient.says({ mediaAcquisitionStatus: sample(), mediaAcquisitionItems: sampleItems() })
        apiClient.says({ mediaAcquisitionStatus: sample(), mediaAcquisitionItems: sampleItems() })

        compare(apiClient.calls.length, calls)
        compare(changedSpy.count, 0)
        compare(insertedSpy.count, 0)
        compare(removedSpy.count, 0)
        compare(store.rowsVersion, version)
        for (var j = 0; j < view.count; ++j) verify(view.itemAt(j) === before[j])
    }

    function test_a_changed_download_updates_its_row_in_place() {
        var store = loadedStore()
        var view = createTemporaryObject(viewComponent, host, { model: store.rows })
        var at = store.rows.indexOfKey(ember)
        var held = view.itemAt(at)
        changedSpy.target = store.rows
        insertedSpy.target = store.rows
        removedSpy.target = store.rows

        var items = sampleItems()
        items[1].progressPercent = 25
        items[1].children[0].progressPercent = 25           // the server moves both together
        items[1].etaSeconds = 30
        items[1].children[0].downloadedBytes = 563714457
        apiClient.says({ mediaAcquisitionStatus: sample(items), mediaAcquisitionItems: items })

        compare(changedSpy.count, 1)
        compare(insertedSpy.count, 0)
        compare(removedSpy.count, 0)
        verify(view.itemAt(at) === held)
        var row = rowOf(store, ember)
        compare(row.percentWords, "25%")
        compare(row.sentence, "Less than a minute left")
        compare(row.sizeWords, "538 MB of 2.1 GB")
        compare(apiClient.sent("fetchMediaAcquisition"), 1)  // still only the load
    }

    // ---- which list is the truth ----

    function many(count) {
        var out = []
        for (var i = 1; i <= count; ++i) {
            out.push(Object.assign(common("bulk-" + i, "Bulk " + i, "movies", 2000 + i), {
                phase: "downloading", headline: "1 transfer downloading.", progressPercent: i, children: [] }))
        }
        return out
    }

    // The frame's look, or the client's own after an action: a list the page did not ask for.
    function look(items, counts) {
        apiClient.says({ mediaAcquisitionStatus: sample(items, counts), mediaAcquisitionItems: items })
    }
    function keys(store) {
        var out = []
        for (var i = 0; i < store.rows.count; ++i) out.push(store.rows.get(i).id)
        return out.join(",")
    }
    // Ten downloading and five failed.
    function withFailed() {
        var out = many(15)
        for (var i = 10; i < 15; ++i) out[i].phase = "failed"
        return out
    }

    function test_a_partial_look_keeps_the_rows_it_does_not_hold() {
        var store = loadedStore(sample(many(14), { activeCount: 14, recentCompletedCount: 0, needsAttentionCount: 0 }))
        store.setOpen("bulk-14", true)

        // Twelve, and the counts say 14 are there: the two left out stay, in their place, still open.
        var cut = many(12)
        cut[0].progressPercent = 50
        look(cut, { activeCount: 14, recentCompletedCount: 0, needsAttentionCount: 0 })
        compare(store.rows.count, 14)
        compare(rowOf(store, "bulk-1").percentWords, "50%")
        compare(keys(store).split(",").slice(12).join(","), "bulk-13,bulk-14")
        verify(store.isOpen("bulk-14"))
        // One left out in the middle keeps its place too.
        var gap = many(13).filter(function(one) { return one.intentId !== "bulk-5" })
        look(gap, { activeCount: 14, recentCompletedCount: 0, needsAttentionCount: 0 })
        compare(keys(store).split(",").slice(3, 6).join(","), "bulk-4,bulk-5,bulk-6")

        // A row it holds that the page lacks is added after the row before it in the list.
        var newer = many(11)
        newer.splice(3, 0, Object.assign(common("fresh", "Fresh", "movies", 2020), { phase: "queued", children: [] }))
        look(newer, { activeCount: 15, recentCompletedCount: 0, needsAttentionCount: 0 })
        compare(store.rows.count, 15)
        compare(keys(store).split(",").slice(0, 5).join(","), "bulk-1,bulk-2,bulk-3,fresh,bulk-4")
        verify(store.rows.indexOfKey("bulk-12") >= 0)

        // Twelve with no counts at all proves nothing: a partial look.
        apiClient.says({ mediaAcquisitionStatus: { updatedAt: "x" + (++tick), items: many(12) }, mediaAcquisitionItems: many(12) })
        compare(store.rows.count, 15)
    }

    // V23, V70: failed downloads are in neither activeCount nor recentCompletedCount, so a cut that
    // left out only failed ones looked whole; the needs-you count shows them.
    function test_a_look_that_leaves_out_failed_downloads_is_partial() {
        var store = loadedStore(sample(withFailed(), { activeCount: 10, recentCompletedCount: 0, needsAttentionCount: 5 }))
        compare(store.rows.count, 15)
        store.setOpen("bulk-14", true)
        store.setDetailsOpen("bulk-15", true)
        var twelve = withFailed().slice(0, 12)
        look(twelve, { activeCount: 10, recentCompletedCount: 0, needsAttentionCount: 5 })
        compare(store.rows.count, 15)
        verify(store.isOpen("bulk-14"))
        verify(store.detailsOpen("bulk-15"))
    }

    function test_a_twelve_the_counts_prove_whole_is_the_truth() {
        var store = loadedStore(sample(many(14), { activeCount: 14, recentCompletedCount: 0, needsAttentionCount: 0 }))
        store.setOpen("bulk-13", true)
        // Twelve, and every count says twelve: two left, with their flags.
        look(many(12), { activeCount: 12, recentCompletedCount: 0, needsAttentionCount: 0 })
        compare(store.rows.count, 12)
        verify(store.rows.indexOfKey("bulk-13") < 0)
        verify(!store.isOpen("bulk-13"))

        // Eleven downloading and one failed, and the counts say so: whole.
        var failedOne = many(12)
        failedOne[11].phase = "failed"
        look(many(14), { activeCount: 14, recentCompletedCount: 0, needsAttentionCount: 0 })
        compare(store.rows.count, 14)
        look(failedOne, { activeCount: 11, recentCompletedCount: 0, needsAttentionCount: 1 })
        compare(store.rows.count, 12)

        // A list of any other length is the whole truth, whatever the counts say.
        look(many(5), { activeCount: 9, recentCompletedCount: 0, needsAttentionCount: 0 })
        compare(store.rows.count, 5)
        look(many(13), { activeCount: 40, recentCompletedCount: 0, needsAttentionCount: 0 })
        compare(store.rows.count, 13)
    }

    // V24, V77: the page's own 50 is the truth for the page, also when the counts say there are
    // more; the store says that only the first 50 are shown.
    function test_a_list_of_fifty_is_the_truth_and_says_there_are_more() {
        var store = loadedStore(sample(many(50), { activeCount: 50, recentCompletedCount: 0, needsAttentionCount: 0 }))
        verify(!store.moreThanShown)
        var later = many(55).slice(5)
        later[0].progressPercent = 70
        look(later, { activeCount: 55, recentCompletedCount: 0, needsAttentionCount: 0 })
        compare(store.rows.count, 50)
        verify(store.rows.indexOfKey("bulk-1") < 0)         // fell past the 50: gone, not frozen
        verify(store.rows.indexOfKey("bulk-55") >= 0)
        compare(rowOf(store, "bulk-6").percentWords, "70%")
        verify(store.moreThanShown)
        compare(store.moreWords, "Only the first 50 downloads are shown.")

        // A download that left the server goes, also past 50.
        var without = later.filter(function(one) { return one.intentId !== "bulk-20" })
        without.push(Object.assign(common("bulk-56", "Bulk 56", "movies", 2056), { phase: "downloading", children: [] }))
        look(without, { activeCount: 54, recentCompletedCount: 0, needsAttentionCount: 0 })
        verify(store.rows.indexOfKey("bulk-20") < 0)
        compare(store.rows.count, 50)

        // Fifty and no more: nothing to say.
        look(many(50), { activeCount: 50, recentCompletedCount: 0, needsAttentionCount: 0 })
        verify(!store.moreThanShown)
        compare(store.moreWords, "")
    }

    // V58, V76: the client's own 12 after a remove is partial, and would keep the removed row.
    function test_a_row_this_page_took_out_does_not_come_back_from_a_partial_look() {
        var store = loadedStore(sample(many(20), { activeCount: 20, recentCompletedCount: 0, needsAttentionCount: 0 }))
        var twenty = many(20)
        for (var i = 0; i < twenty.length; ++i) twenty[i].actions = [removeAction(twenty[i].intentId)]
        look(twenty, { activeCount: 20, recentCompletedCount: 0, needsAttentionCount: 0 })
        store.setOpen("bulk-15", true)

        verify(press(function() { return store.run("bulk-15", "remove_acquisition_request") }))
        // The client asks for 12 again by itself: a partial look without the removed one.
        var after = twenty.filter(function(one) { return one.intentId !== "bulk-15" }).slice(0, 12)
        look(after, { activeCount: 19, recentCompletedCount: 0, needsAttentionCount: 0 })
        verify(store.rows.indexOfKey("bulk-15") >= 0)        // the press has not ended yet
        store.went("bulk-15", "remove_acquisition_request")
        verify(store.rows.indexOfKey("bulk-15") < 0)
        verify(!store.isOpen("bulk-15"))
        compare(store.rows.count, 19)                        // the others the look left out stay

        look(after, { activeCount: 19, recentCompletedCount: 0, needsAttentionCount: 0 })
        verify(store.rows.indexOfKey("bulk-15") < 0)

        // A press that only tried again is not a removal.
        store.went("bulk-16", "retry_missing")
        verify(store.rows.indexOfKey("bulk-16") >= 0)

        // Seen again in a list: it is there after all, and a later look leaves it be.
        var back = twenty.slice(0, 12)
        back[11] = twenty[14]
        look(back, { activeCount: 20, recentCompletedCount: 0, needsAttentionCount: 0 })
        verify(store.rows.indexOfKey("bulk-15") >= 0)
        look(after, { activeCount: 20, recentCompletedCount: 0, needsAttentionCount: 0 })
        verify(store.rows.indexOfKey("bulk-15") >= 0)
    }

    // W1, W31: the press ends before any list without the row has come (the client's own 12 was
    // folded behind a look in flight), so the row is still held when the page says it went. The
    // next partial look that does not hold it is what takes it out.
    function test_a_row_that_went_while_still_held_goes_with_the_next_partial_look() {
        var twenty = many(20)
        for (var i = 0; i < twenty.length; ++i) twenty[i].actions = [removeAction(twenty[i].intentId)]
        var store = loadedStore(sample(twenty, { activeCount: 20, recentCompletedCount: 0, needsAttentionCount: 0 }))
        store.setOpen("bulk-15", true)
        store.setOpen("bulk-16", true)

        var ticket = apiClient.beginRequestTicket()
        verify(store.run("bulk-15", "remove_acquisition_request"))
        apiClient.endRequestTicket(ticket)
        verify(apiClient.answer(undefined, ticket) !== 0)
        // The list the client holds still has the row: it stays for now.
        verify(apiClient.mediaAcquisitionItems.some(function(one) { return one.intentId === "bulk-15" }))
        store.went("bulk-15", "remove_acquisition_request")
        verify(store.rows.indexOfKey("bulk-15") >= 0)
        verify(store.isOpen("bulk-15"))

        // Twelve without it, and the counts do not prove the twelve whole.
        var after = twenty.filter(function(one) { return one.intentId !== "bulk-15" }).slice(0, 12)
        look(after, { activeCount: 19, recentCompletedCount: 0, needsAttentionCount: 0 })
        verify(store.rows.indexOfKey("bulk-15") < 0)
        verify(!store.isOpen("bulk-15"))
        compare(store.rows.count, 19)                        // the others the look left out stay
        verify(store.rows.indexOfKey("bulk-16") >= 0)
        verify(store.isOpen("bulk-16"))
    }

    // ---- asking ----

    function test_load_asks_once_with_its_own_limit() {
        var store = makeStore()
        compare(apiClient.sent("fetchMediaAcquisition"), 1)
        compare(apiClient.last("fetchMediaAcquisition").args, [50])
        verify(apiClient.ticketOf("fetchMediaAcquisition") !== 0)
        verify(!store.loaded)
        verify(store.loading)
        compare(store.loadingWords, "Loading downloads…")
        store.load()                                        // one at a time
        store.refresh()
        compare(apiClient.sent("fetchMediaAcquisition"), 1)
        apiClient.downloadsArrive(sample())
        verify(store.loaded)
        verify(!store.loading)
        compare(store.rows.count, 7)
        store.refresh()                                     // quietly: no loading look
        compare(apiClient.sent("fetchMediaAcquisition"), 2)
        verify(!store.loading)
    }

    function test_a_load_that_fails_keeps_the_rows() {
        var store = loadedStore()
        store.load()
        compare(apiClient.sent("fetchMediaAcquisition"), 2)
        apiClient.answer("Connection refused")
        verify(store.failed)
        compare(store.failure, "Connection refused")
        compare(store.failedWords, "Could not load downloads.")
        compare(store.failureWords, "The server did not answer.")
        compare(store.rows.count, 7)
        verify(store.loaded)
        // Trying again starts clean.
        store.load()
        verify(!store.failed)
        apiClient.downloadsArrive(sample())
        verify(!store.failed)
    }

    function test_a_load_that_never_answers_gives_up() {
        var store = makeStore()
        verify(store.loadTicket !== 0)
        tryCompare(store, "failed", true)
        compare(store.failureWords, "The server did not answer.")
        compare(store.loadTicket, 0)
        verify(!store.loaded)
        store.load()                                        // a new request may go
        compare(apiClient.sent("fetchMediaAcquisition"), 2)
    }

    function test_nothing_is_asked_while_hidden() {
        var store = makeStore({ active: false })
        store.load()
        store.refresh()
        store.askProtection()
        compare(apiClient.calls.length, 0)
        store.active = true
        compare(apiClient.sent("fetchMediaAcquisition"), 1)
        compare(apiClient.sent("fetchNetworkProtectionStatus"), 1)
        verify(store.loading)                               // what was owed was a load
    }

    // V29: the list the client holds may be another person's or another server's.
    function test_a_list_held_before_is_not_shown() {
        apiClient.setDownloads(sample())
        var store = makeStore({ active: false })
        verify(!store.loaded)
        compare(store.rows.count, 0)
        compare(apiClient.calls.length, 0)
        store.active = true                                 // shown: a load, with its loading look
        compare(apiClient.sent("fetchMediaAcquisition"), 1)
        verify(store.loading)
        apiClient.downloadsArrive(sample())
        verify(store.loaded)
        compare(store.rows.count, 7)
    }

    function test_its_own_answer_is_taken_also_when_nothing_changed() {
        apiClient.setDownloads(sample())
        var store = makeStore()
        var held = apiClient.mediaAcquisitionStatus
        verify(apiClient.downloadsArrive(held) !== 0)       // the same answer: the client says nothing
        verify(store.loaded)
        compare(store.rows.count, 7)
    }

    function test_a_look_while_signed_in_is_taken_and_one_while_signed_out_is_not() {
        var store = makeStore({ active: false })
        apiClient.authToken = ""
        look(sampleItems())
        verify(!store.loaded)
        compare(store.rows.count, 0)
        apiClient.authToken = "token"
        look(sampleItems())
        verify(store.loaded)
        compare(store.rows.count, 7)
        compare(apiClient.calls.length, 0)                  // hidden: nothing asked
    }

    function test_a_change_of_server_drops_everything() {
        var store = loadedStore()
        apiClient.says({ networkProtectionStatus: protection("protected", warp) })
        store.setOpen(salt, true)
        verify(store.protectionKnown)
        apiClient.baseUrl = "http://192.168.1.21:44301"
        compare(store.rows.count, 0)
        verify(!store.loaded)
        verify(!store.isOpen(salt))
        verify(!store.protectionKnown)
        verify(!store.protectionAsked)
        compare(store.protectionTitle, "")
        compare(apiClient.sent("fetchMediaAcquisition"), 2)     // in sight: the new server's list
        apiClient.baseUrl = "http://192.168.1.20:44301"
    }

    // V68, V49: a token refresh is not a reason to ask.
    function test_a_token_refresh_asks_nothing_and_a_sign_in_asks_once() {
        var store = loadedStore()
        var before = apiClient.calls.length
        apiClient.authToken = "token-refreshed"
        apiClient.authToken = "token-again"
        compare(apiClient.calls.length, before)
        apiClient.authToken = ""
        apiClient.authToken = "token"
        compare(apiClient.sent("fetchMediaAcquisition"), 2)
        verify(store.loading)
        apiClient.authToken = "token-refreshed"
        compare(apiClient.sent("fetchMediaAcquisition"), 2)
    }

    // V25: the client folds a request into the one in flight and sends nothing under its ticket.
    // W32: the frame's look waited behind the store's own load and went out under its ticket. The
    // load was answered; only that look failed, so the load did not.
    function test_a_load_whose_only_failure_is_the_look_behind_it_is_answered() {
        apiClient.folds = true
        var store = makeStore({ loadLimit: 1000 })
        var ticket = apiClient.ticketOf("fetchMediaAcquisition")
        verify(ticket !== 0)
        apiClient.fetchMediaAcquisition(12)                 // the frame's look, folded behind it
        compare(apiClient.downloadsQueued, 12)
        compare(apiClient.downloadsArrive(sample()), 0)     // the look goes out under the load's ticket
        compare(store.rows.count, 7)
        verify(store.loadTicket === ticket)
        verify(apiClient.downloadsFail("Connection refused") === ticket)
        compare(store.loadTicket, 0)
        verify(store.loaded)
        verify(!store.failed)
        compare(store.failure, "")
        verify(!store.asking)
        compare(store.rows.count, 7)
        apiClient.folds = false
    }

    function test_a_folded_load_waits_for_the_list() {
        apiClient.folds = true
        apiClient.fetchMediaAcquisition(12)                 // the frame's look is in flight
        var store = makeStore({ loadLimit: 1000 })
        compare(apiClient.downloadsQueued, 50)
        tryCompare(store, "loadTicket", 0)
        verify(store.loading)                               // the ticket ended "not sent": still loading
        verify(store.asking)
        verify(!store.failed)
        apiClient.downloadsArrive(sample())                 // the frame's look answers first
        verify(store.loaded)
        verify(!store.loading)
        verify(!store.asking)
        compare(store.rows.count, 7)
        apiClient.downloadsArrive(sample())                 // the folded one, with no ticket
        apiClient.folds = false
    }

    function test_a_folded_load_that_never_gets_a_list_fails() {
        apiClient.folds = true
        apiClient.fetchMediaAcquisition(12)
        var store = makeStore()
        tryVerify(function() { return store.loadTicket === 0 && store.asking })
        tryCompare(store, "failed", true)
        verify(!store.asking)
        verify(!store.loading)
        compare(store.failedWords, "Could not load downloads.")
        compare(store.failureWords, "The server did not answer.")
        apiClient.folds = false
    }

    function test_a_folded_try_again_stays_busy_until_a_list_comes() {
        var store = makeStore({ loadLimit: 1000 })
        apiClient.downloadsFail("Connection refused")
        verify(store.failed)
        apiClient.folds = true
        apiClient.fetchMediaAcquisition(12)
        store.load()                                        // "Try again"
        tryVerify(function() { return store.loadTicket === 0 })
        verify(store.asking)
        verify(!store.failed)
        apiClient.downloadsArrive(sample())
        verify(!store.asking)
        verify(!store.failed)
        verify(store.loaded)
        apiClient.downloadsArrive(sample())
        apiClient.folds = false
    }

    // ---- the tabs and the search ----

    // ACQ-022: the counts end with the speed of every transfer downloading now, each counted
    // once (six episodes of Saltwater Kings share one), and with nothing when none gives one.
    function test_the_counts_end_with_the_speed_in_all() {
        var unsaid = { totalDownloadRateBps: null }       // a server that gives no total: the parts are summed
        var items = sampleItems()
        // A stalled copy's figure and a finished one's are not a speed of now.
        items[3].children[0].downloadRateBps = 3000000
        items[6].children[0].downloadRateBps = 5000000
        var store = loadedStore(sample(items, unsaid))
        compare(store.countsWords, "1 finishing up · 1 searching · 1 asked for · 1 done · 15.1 MB/s in all")

        // Not hidden by the tab or the search: the line counts every row the page holds.
        store.setTab("done")
        compare(store.countsWords, "1 finishing up · 1 searching · 1 asked for · 1 done · 15.1 MB/s in all")
        store.setTab("all")

        items = sampleItems()
        items[1].children[0].downloadRateBps = 0
        apiClient.says({ mediaAcquisitionStatus: sample(items, unsaid), mediaAcquisitionItems: items })
        compare(store.countsWords, "1 finishing up · 1 searching · 1 asked for · 1 done · 10.7 MB/s in all")

        items = sampleItems()
        items[0].children.forEach(function(child) { delete child.downloadRateBps })
        items[1].children[0].downloadRateBps = 0
        apiClient.says({ mediaAcquisitionStatus: sample(items, unsaid), mediaAcquisitionItems: items })
        compare(store.countsWords, "1 finishing up · 1 searching · 1 asked for · 1 done")

        // Only downloads that are downloading: the line is the speed alone.
        items = sampleItems().slice(0, 2)
        apiClient.says({ mediaAcquisitionStatus: sample(items, { activeCount: 2, needsAttentionCount: 0, recentCompletedCount: 0, totalDownloadRateBps: null }),
                         mediaAcquisitionItems: items })
        compare(store.countsWords, "15.1 MB/s in all")

        // The server's own total wins when it gives one: it also counts downloads past the list.
        items = sampleItems()
        apiClient.says({ mediaAcquisitionStatus: sample(items, { totalDownloadRateBps: 31457280 }), mediaAcquisitionItems: items })
        compare(store.countsWords, "1 finishing up · 1 searching · 1 asked for · 1 done · 30.0 MB/s in all")
        apiClient.says({ mediaAcquisitionStatus: sample(items, { totalDownloadRateBps: 0, updatedAt: "2026-11-26T12:00:09Z" }), mediaAcquisitionItems: items })
        compare(store.countsWords, "1 finishing up · 1 searching · 1 asked for · 1 done")
    }

    function test_tabs_search_and_counts() {
        var store = loadedStore()
        store.setTab("needs")
        compare(store.tab, "needs")
        verify(rowOf(store, iron).visible)
        verify(!rowOf(store, salt).visible)
        verify(store.shown(rowOf(store, iron)))
        verify(!store.shown(salt))
        compare(store.groupCount("needs"), 1)
        compare(store.groupCount("progress"), 0)
        compare(store.shownCount, 1)

        store.setTab("all")
        store.setQuery("S01E05")                            // a part's title
        verify(rowOf(store, salt).visible)
        verify(rowOf(store, ember).visible)
        verify(!rowOf(store, iron).visible)
        compare(store.tabs[0].count, 2)
        compare(store.tabs[1].count, 2)
        compare(store.tabs[2].count, 0)
        compare(store.shownCount, 2)

        store.setQuery("iron MEADOW")                       // case-blind
        verify(rowOf(store, iron).visible)
        compare(store.shownCount, 1)
        store.setQuery("s2 · e1")                           // the part as the app writes it
        verify(rowOf(store, halcyon).visible)
        store.setQuery("")
        compare(store.shownCount, 7)

        // A list arriving keeps the tab and the search as they are.
        store.setTab("done")
        apiClient.says({ mediaAcquisitionStatus: sample(), mediaAcquisitionItems: sampleItems() })
        compare(store.tab, "done")
        verify(rowOf(store, nine).visible)
        verify(!rowOf(store, salt).visible)
        store.setTab("nonsense")
        compare(store.tab, "done")
    }

    // ---- an opened row ----

    function test_open_details_and_all_parts_kept_and_dropped() {
        var store = loadedStore()
        store.setOpen(salt, true)
        store.setDetailsOpen(salt, true)
        store.setAllPartsShown(halcyon, true)
        verify(store.isOpen(salt))
        verify(store.detailsOpen(salt))
        verify(store.allPartsShown(halcyon))
        verify(!store.isOpen(ember))

        var items = sampleItems()
        items[0].progressPercent = 60
        apiClient.says({ mediaAcquisitionStatus: sample(items), mediaAcquisitionItems: items })
        verify(store.isOpen(salt))
        verify(store.detailsOpen(salt))
        verify(store.allPartsShown(halcyon))

        // Saltwater Kings leaves the list: its flags go; when it comes back it is closed.
        var without = sampleItems().slice(1)
        apiClient.says({ mediaAcquisitionStatus: sample(without, { activeCount: 5 }), mediaAcquisitionItems: without })
        verify(!store.isOpen(salt))
        verify(!store.detailsOpen(salt))
        verify(store.allPartsShown(halcyon))
        apiClient.says({ mediaAcquisitionStatus: sample(), mediaAcquisitionItems: sampleItems() })
        verify(!store.isOpen(salt))

        store.setOpen(ember, true)
        store.setOpen(ember, false)
        verify(!store.isOpen(ember))
    }

    function test_parts_transfer_words_and_technical_lines() {
        var store = loadedStore()
        var parts = store.partsOf(salt)
        compare(parts.length, 8)
        compare(parts[0].title, "S1 · E1")
        compare(parts[0].pill, "downloading")
        compare(parts[0].pillWords, "Downloading")
        compare(parts[0].sentence, "")
        compare(parts[0].percentWords, "62%")
        fuzzyCompare(parts[0].progress, 0.62, 0.0001)        // the server's own figure, as the per cent
        compare(parts[0].sizeWords, "")                     // shared by the pack: the row has it
        compare(parts[0].speedWords, "")
        compare(parts[6].title, "S1 · E7")
        compare(parts[6].pill, "asked")
        compare(parts[6].pillWords, "Asked for")
        compare(parts[6].sentence, "Elixir has not looked for it yet.")
        compare(parts[6].progress, -1)

        var alone = store.partsOf(ember)
        compare(alone[0].sizeWords, "410 MB of 2.1 GB")
        compare(alone[0].speedWords, "4.4 MB/s")
        compare(alone[0].percentWords, "18%")                // W6: the same figure as its row
        compare(alone[0].percentWords, rowOf(store, ember).percentWords)

        // W6: the server gives the row and its one part different figures: the row shows the part's.
        var items = sampleItems()
        items[1].children[0].progressPercent = 21
        look(items)
        compare(rowOf(store, ember).percentWords, "21%")
        compare(store.partsOf(ember)[0].percentWords, "21%")
        fuzzyCompare(rowOf(store, ember).progress, 0.21, 0.0001)
        // A part the server gives no figure for: its bytes.
        delete items[1].children[0].progressPercent
        look(items)
        compare(store.partsOf(ember)[0].percentWords, "19%")
        compare(rowOf(store, ember).percentWords, "19%")
        look(sampleItems())

        var stuck = store.partsOf(iron)
        compare(stuck[0].pill, "needs")
        compare(stuck[0].sentence, "The copy stalled and is waiting for you to approve it, pick files, or find another copy.")
        compare(stuck[0].sentenceTone, "attention")
        compare(stuck[0].percentWords, "37%")
        compare(stuck[0].title, "Iron.Meadow.2017.1080p.WEB.x264-STANDIN")

        var searching = store.partsOf(halcyon)
        compare(searching.length, 12)
        compare(searching[0].title, "S2 · E1")
        compare(searching[0].pill, "searching")
        compare(searching[0].sentence, "Looking for the best copy…")
        verify(searching[0].indeterminate)
        compare(store.partsWords(halcyon), "12 episodes")
        compare(store.partsWords(nine), "1 file")
        compare(store.partsOf("not-there").length, 0)

        compare(store.transferWords(salt), "14 seeds · 6 peers · Downloaded by the built-in torrent app")
        compare(store.transferWords(iron), "0 seeds · 0 peers · Downloaded by the built-in torrent app")
        compare(store.transferWords(halcyon), "")

        var lines = store.technicalLines(salt)
        compare(lines[0].label, "Asked for")
        compare(lines[0].value, "Monitored download")
        compare(lineOf(lines, "Handled by").value, "Torrentio")
        compare(lineOf(lines, "Found by").value, "Torrentio")
        compare(lineOf(lines, "Episodes wanted").value, "8")
        compare(lineOf(lines, "Downloading").tone, "success")
        compare(lineOf(lines, "Way").value, "Torrent via protected downloader")
        compare(lineOf(lines, "Downloaded through").value, "Torrent downloader (qbittorrent)")
        compare(lineOf(lines, "Copy").value, "Saltwater.Kings.S01.1080p.WEB.x264-STANDIN · 1080p")
        compare(lineOf(lines, "Size").value, "14.7 GB")
        compare(lineOf(lines, "Downloaded").value, "9.1 GB")
        compare(lineOf(lines, "Download speed").value, "10.7 MB/s")
        compare(lineOf(lines, "Seeds").value, "14 (212 known)")
        compare(lineOf(lines, "Peers").value, "6 (41 known)")
        compare(lineOf(lines, "Availability").value, "18.4x")
        compare(lines.filter(function(one) { return one.label === "Copy" }).length, 1)   // the pack once

        var ironLines = store.technicalLines(iron)
        compare(lineOf(ironLines, "Seeds").tone, "warning")
        compare(lineOf(ironLines, "Availability").value, "0.37x")
        compare(lineOf(ironLines, "Failed").tone, "warning")
        compare(lineOf(ironLines, "Wanted"), null)          // no targets pair on this one
        compare(lineOf(store.technicalLines(nine), "Result").value, "1 added, 0 not found, out of 1 file")
    }

    function test_a_batch_cut_by_the_server_and_its_source_lines() {
        var items = sampleItems()
        items[4].targetCount = 20
        items[4].hiddenChildCount = 8
        items[1].children[0].sourceSuite = {
            label: "Elixir Extension Suite", primaryProviderLabel: "Torrentio", primaryImplementation: "torrentio_stremio",
            contributors: [{ providerLabel: "Torrentio", primary: true, warnings: [] },
                           { providerLabel: "Knaben", primary: false, warnings: ["Rate limited for an hour."] }]
        }
        var store = loadedStore(sample(items))
        compare(store.partsWords(halcyon), "12 of 20 episodes shown")
        var lines = store.technicalLines(ember)
        compare(lineOf(lines, "Add-on").value, "Elixir Extension Suite")
        compare(lineOf(lines, "Main provider").value, "Torrentio")
        compare(lineOf(lines, "Technical name").value, "torrentio_stremio")
        compare(lineOf(lines, "Also searched").value, "Knaben")
        compare(lineOf(lines, "Warning").value, "Rate limited for an hour.")
        compare(lineOf(lines, "Warning").tone, "warning")
    }

    // ---- the actions ----

    function test_each_question() {
        var store = loadedStore(sample(extraItems()))
        var q = store.question(salt, "cancel_acquisition_downloads")
        verify(q.needed)
        compare(q.title, "Stop downloading Saltwater Kings?")
        compare(q.message, "The downloader is told to stop and remove these downloads. Files already in your library are kept.")
        compare(q.confirmText, "Stop downloading")
        compare(q.cancelText, "Keep downloading")
        verify(q.destructive)

        q = store.question(halcyon, "remove_acquisition_request")
        compare(q.title, "Remove Halcyon Run from downloads?")
        compare(q.message, "It leaves this list and Elixir stops looking for it. What has downloaded is kept.")
        compare(q.confirmText, "Remove")
        compare(q.cancelText, "Keep it")
        verify(q.destructive)

        q = store.question(iron, "find_another_release")
        compare(q.title, "Look for another copy of Iron Meadow?")
        compare(q.message, "This copy is let go and Elixir looks again.")
        compare(q.confirmText, "Find another copy")
        compare(q.cancelText, "Keep this copy")
        verify(!q.destructive)

        q = store.question(iron, "retry_missing")           // the server asks: its question, cleaned
        verify(q.needed)
        compare(q.title, "Look for Iron Meadow again?")      // a film has no episodes
        compare(q.message, "Retry missing or failed files from this download? Files already in your library are not touched.")
        compare(q.confirmText, "Look for it again")
        compare(q.cancelText, "Not now")

        q = store.question("quiet-harbor", "retry_import")
        compare(q.title, "Try adding Quiet Harbor to your library again?")
        compare(q.message, "Retry the import of this copy?")
        compare(q.confirmText, "Try adding it again")

        verify(!store.question("lantern-bay", "retry_missing").needed)   // no question from the server
        verify(!store.question("quiet-harbor", "open_review").needed)
        verify(!store.question(salt, "find_another_release").needed)    // Saltwater has no such action
        verify(!store.question("not-there", "cancel_acquisition_downloads").needed)
    }

    // An action that only opens something may carry the server's own question; the page asks it
    // from the store, not from the store's inner functions.
    function test_the_question_before_opening() {
        var items = extraItems()
        items[7].actions[0].confirmText = "Open the review for this release?"
        var store = loadedStore(sample(items))
        compare(JSON.stringify(store.openQuestion("quiet-harbor", "open_review")), JSON.stringify({
            icon: "info", title: "Open the review for this copy?", message: "Quiet Harbor",
            cancelText: "Cancel", destructive: false, confirmText: "Review" }))
        compare(store.openQuestion("quiet-harbor", "open_show"), null)          // no question from the server
        compare(store.openQuestion("quiet-harbor", "pause_everything"), null)   // not one the page can use
        compare(store.openQuestion("not-there", "open_review"), null)
        compare(store.frameLimit, undefined)                                   // not kept any more
    }

    function test_what_each_action_sends() {
        var store = loadedStore(sample(extraItems()))
        apiClient.forget()

        verify(press(function() { return store.run(salt, "cancel_acquisition_downloads") }))
        compare(apiClient.last("cancelAcquisitionSubscription").args,
                [salt, "cancel_downloads", "User requested acquisition removal from Downloads.", false])
        verify(apiClient.last("cancelAcquisitionSubscription").ticket !== 0)

        verify(press(function() { return store.run(halcyon, "remove_acquisition_request") }))
        compare(apiClient.last("cancelAcquisitionSubscription").args,
                [halcyon, "dismiss", "User requested acquisition removal from Downloads.", false])

        verify(press(function() { return store.run(iron, "find_another_release") }))
        compare(apiClient.last("retryAcquisitionRelease").args,
                [ironRelease, { mode: "source_discovery", reason: "Find another release from acquisition status." }])

        verify(press(function() { return store.run("manager-1", "find_another_release") }))
        compare(apiClient.last("findAnotherRelease").args, ["manager-1"])

        verify(press(function() { return store.run(iron, "retry_missing") }))
        compare(apiClient.last("retryAcquisitionRequest").args, [iron, "User retried missing targets from Downloads."])

        verify(press(function() { return store.run("quiet-harbor", "retry_import") }))
        compare(apiClient.last("retryAcquisitionRelease").args,
                ["r-quiet-import", { mode: "import", reason: "Retry import from acquisition status." }])

        var before = apiClient.calls.length
        verify(!store.run("quiet-harbor", "open_review"))  // opens, sends nothing
        verify(!store.run("quiet-harbor", "pause_everything"))
        verify(!store.run(salt, "retry_missing"))           // not offered on this one
        verify(!store.run("not-there", "cancel_acquisition_downloads"))
        compare(apiClient.calls.length, before)

        // The answers end the tickets; the store asks for nothing because of them.
        while (apiClient.answer() !== 0) {}
        compare(apiClient.sent("fetchMediaAcquisition"), 0)
    }

    function test_what_opens_and_the_words_after() {
        libraryModel.setItems([{ id: "lib-paper", type: "series", title: "Paper Lanterns", year: 2020,
                                 updated_at: "2026-11-20 20:00:00", poster_url: "qrc:/icons/play.svg" }])
        var store = loadedStore(sample(extraItems()))
        compare(JSON.stringify(store.navigation("quiet-harbor", "open_review")),
                JSON.stringify({ kind: "review", releaseId: "r-quiet", subscriptionId: "s-quiet" }))
        compare(JSON.stringify(store.navigation("quiet-harbor", "open_show")),
                JSON.stringify({ kind: "details", mediaId: "m-quiet" }))
        compare(JSON.stringify(store.navigation("quiet-harbor", "add_debrid_account")),
                JSON.stringify({ kind: "addon", extensionId: "elixir.modules.debrid" }))
        compare(JSON.stringify(store.navigation("paper-lanterns", "open")),
                JSON.stringify({ kind: "details", mediaId: "lib-paper" }))
        compare(store.navigation(iron, "find_another_release"), null)
        compare(store.navigation("quiet-harbor", "pause_everything"), null)
        compare(store.navigation("not-there", "open"), null)

        compare(store.doneWords("find_another_release"), "Looking for another copy")
        compare(store.doneWords("cancel_acquisition_downloads"), "The downloader was told to stop")
        compare(store.doneWords("remove_acquisition_request"), "Removed from downloads")
        compare(store.doneWords("retry_missing"), "Looking again for the missing episodes")
        compare(store.doneWords("retry_import"), "Trying to add it again")
        compare(store.doneWords("open_review"), "")
        compare(store.failWords("find_another_release"), "Could not look for another copy.")
        compare(store.failWords("cancel_acquisition_downloads"), "Could not stop downloading.")
        compare(store.failWords("remove_acquisition_request"), "Could not remove it from downloads.")
        compare(store.failWords("retry_missing"), "Could not look for the missing episodes.")
        compare(store.failWords("retry_import"), "Could not try adding it again.")
    }

    // ---- the review line ----

    function test_the_review_line() {
        var store = loadedStore(sample(extraItems()))
        compare(store.waitingReviews, 0)
        compare(store.reviewLineWords, "")

        apiClient.says({ acquisitionReviewReleases: [{ release: { releaseId: "r-quiet" } }] })
        compare(store.waitingReviews, 0)                    // its row offers "Review…" already
        compare(store.reviewLineWords, "")

        apiClient.says({ acquisitionReviewReleases: [{ release: { releaseId: "r-quiet" } },
                                                     { release: { releaseId: ironRelease } },
                                                     { release: { release_id: "9089b3ea-c5bb-5c45-9666-adabb6df8ca9" } }] })
        compare(store.waitingReviews, 2)
        compare(store.reviewLineWords, "3 downloads are waiting for your review")

        apiClient.says({ acquisitionReviewReleases: [{ release: { releaseId: ironRelease } }] })
        compare(store.waitingReviews, 1)
        compare(store.reviewLineWords, "1 download is waiting for your review")

        // The row that offered it leaves: the line counts that one too.
        apiClient.says({ acquisitionReviewReleases: [{ release: { releaseId: "r-quiet" } }] })
        var without = extraItems().filter(function(one) { return one.intentId !== "quiet-harbor" })
        apiClient.says({ mediaAcquisitionStatus: sample(without), mediaAcquisitionItems: without })
        compare(store.waitingReviews, 1)
    }

    // ---- the protection card ----

    function protection(state, profile, blocker) {
        return { state: state, mode: profile.kind, active_profile: profile, blocker: blocker || null }
    }
    readonly property var warp: ({ id: "cloudflare-warp", name: "Cloudflare WARP", kind: "cloudflare_warp" })

    function test_protection_words_in_each_state() {
        var store = makeStore({ active: false })
        verify(!store.protectionKnown)
        compare(store.protectionTitle, "")

        apiClient.says({ networkProtectionStatus: protection("protected", warp) })
        verify(store.protectionKnown)
        compare(store.protectionTitle, "Downloads are protected")
        compare(store.protectionSub, "Free built-in VPN")
        compare(store.protectionDetail, "Your address is hidden from other downloaders.")
        compare(store.protectionWord, "On")
        compare(store.protectionTone, "good")

        apiClient.says({ networkProtectionStatus: protection("protected",
            { id: "imported-wireguard-3502fc367d5d593bb063479d28684653", name: "My own VPN file", kind: "wireguard_config" }) })
        compare(store.protectionSub, "My own VPN file")
        compare(store.protectionWord, "On")

        apiClient.says({ networkProtectionStatus: protection("direct", { id: "legacy-direct", name: "Legacy Direct", kind: "direct" }) })
        compare(store.protectionTitle, "Downloads are not protected")
        compare(store.protectionSub, "")
        compare(store.protectionDetail, "Your address can be seen by other downloaders.")
        compare(store.protectionWord, "Off")
        compare(store.protectionTone, "attention")

        apiClient.says({ networkProtectionStatus: protection("unknown", { id: "external-only", name: "Existing Download Stack", kind: "external_only" }) })
        compare(store.protectionTitle, "Your own download apps")
        compare(store.protectionDetail, "Elixir does not put downloads through a VPN. Protecting them is up to your own download apps.")
        compare(store.protectionWord, "Your setup")
        compare(store.protectionTone, "quiet")

        apiClient.says({ networkProtectionStatus: protection("unknown", { id: "downloads-skipped", name: "Downloads Skipped", kind: "external_only" }) })
        compare(store.protectionTitle, "Downloads are off")
        compare(store.protectionDetail, "Downloads are off. Streaming still works.")
        compare(store.protectionWord, "Off")

        apiClient.says({ networkProtectionStatus: protection("blocked", warp, { code: "warp_runtime_pending", detail: "Starting." }) })
        compare(store.protectionTitle, "The built-in VPN is not connected")
        compare(store.protectionDetail, "Downloads are waiting until the VPN is connected.")
        compare(store.protectionWord, "Needs you")
        compare(store.protectionTone, "attention")

        apiClient.says({ networkProtectionStatus: protection("unknown", { id: "something-new", name: "New", kind: "new_kind" }) })
        compare(store.protectionTitle, "Protection not confirmed")
        compare(store.protectionDetail, "Elixir cannot tell right now whether downloads are protected.")
        compare(store.protectionWord, "Needs you")

        apiClient.says({ networkProtectionStatus: ({}) })
        verify(!store.protectionKnown)
        compare(store.protectionTitle, "")
        compare(apiClient.calls.length, 0)                  // never asked for by the words
    }

    function test_protection_asked_once() {
        var store = makeStore()
        apiClient.forget()
        store.askProtection()
        store.askProtection()
        compare(apiClient.sent("fetchNetworkProtectionStatus"), 1)
        verify(apiClient.ticketOf("fetchNetworkProtectionStatus") !== 0)
        apiClient.protectionArrives(protection("protected", warp))
        verify(store.protectionKnown)
        store.askProtection()
        compare(apiClient.sent("fetchNetworkProtectionStatus"), 1)
    }

    // V28: what the client held before may be from before a sign-out or from another server.
    function test_a_protection_status_held_before_is_not_shown_and_is_asked_for() {
        apiClient.networkProtectionStatus = protection("protected", warp)
        var store = makeStore()
        verify(!store.protectionKnown)
        compare(store.protectionTitle, "")
        apiClient.forget()
        store.askProtection()                               // asked whatever is held
        compare(apiClient.sent("fetchNetworkProtectionStatus"), 1)
        // The answer is the same as held, so the client says nothing; the ticket ending is the answer.
        verify(apiClient.answer(undefined, apiClient.ticketOf("fetchNetworkProtectionStatus")) !== 0)
        verify(store.protectionKnown)
        compare(store.protectionTitle, "Downloads are protected")

        // Signed out: forgotten, and asked again once signed in and shown.
        apiClient.authToken = ""
        verify(!store.protectionKnown)
        verify(!store.protectionAsked)
        compare(store.protectionTitle, "")
        apiClient.says({ networkProtectionStatus: protection("direct", { id: "legacy-direct", kind: "direct" }) })
        verify(!store.protectionKnown)                      // not while signed out
        apiClient.authToken = "token"
        store.askProtection()
        compare(apiClient.sent("fetchNetworkProtectionStatus"), 2)
    }

    function test_protection_that_fails_or_never_answers_stays_away() {
        var store = makeStore()
        store.askProtection()
        apiClient.answer("Connection refused", apiClient.ticketOf("fetchNetworkProtectionStatus"))
        verify(!store.protectionKnown)
        compare(store.protectionTicket, 0)
        store.askProtection()                               // once per store
        compare(apiClient.sent("fetchNetworkProtectionStatus"), 1)

        var quiet = makeStore()
        quiet.askProtection()
        verify(quiet.protectionTicket !== 0)
        tryCompare(quiet, "protectionTicket", 0)
        verify(!quiet.protectionKnown)
    }

    // ---- the download the page was opened for ----

    function test_focus_found_and_missing() {
        var store = makeStore({ focusId: salt })
        verify(!store.focusMissing)                         // not loaded yet: nothing to say
        apiClient.downloadsArrive(sample())
        verify(!store.focusMissing)
        verify(store.isOpen(salt))                          // opened for the person

        var gone = makeStore({ focusId: "no-longer-here" })
        apiClient.downloadsArrive(sample())
        verify(gone.focusMissing)
        gone.focusId = ember
        verify(!gone.focusMissing)
        verify(gone.isOpen(ember))
    }

    // V20, V30, V59: only a list that is the truth can say the download is not there.
    function test_focus_is_missing_only_from_a_list_that_is_the_truth() {
        apiClient.setDownloads(sample(many(12), { activeCount: 20, recentCompletedCount: 0, needsAttentionCount: 0 }))
        var store = makeStore({ focusId: "bulk-15" })
        verify(!store.focusMissing)                         // the held list is not this page's
        // The frame's 12 arrives before the page's own 50: partial, it says nothing of bulk-15.
        look(many(12), { activeCount: 20, recentCompletedCount: 0, needsAttentionCount: 0 })
        verify(store.loaded)
        verify(!store.focusMissing)
        apiClient.downloadsArrive(sample(many(20), { activeCount: 20, recentCompletedCount: 0, needsAttentionCount: 0 }))
        verify(!store.focusMissing)
        verify(store.isOpen("bulk-15"))

        var later = makeStore({ focusId: "bulk-30" })
        look(many(12), { activeCount: 20, recentCompletedCount: 0, needsAttentionCount: 0 })
        verify(!later.focusMissing)
        apiClient.downloadsArrive(sample(many(20), { activeCount: 20, recentCompletedCount: 0, needsAttentionCount: 0 }))
        verify(later.focusMissing)
    }

    // ---- the headline counts what the page shows as needing you ----

    // V13: the server's needs-you count leaves out downloads that only have a blocker.
    function test_the_headline_counts_every_row_that_needs_you() {
        var blocked = function(id) {
            return Object.assign(common(id, id, "movies", 2020), { phase: "requested", children: [],
                blocker: { code: "debrid_account_missing", title: "Add a debrid account to download this.", severity: "warning" } })
        }
        var items = sampleItems().concat([blocked("starling")])
        var store = loadedStore(sample(items, { activeCount: 7 }))
        compare(store.groupCount("needs"), 2)
        compare(store.headlineWords, "2 downloading, 2 need you")
        // Nothing downloading and one blocked: it needs you, so not "Nothing needs you".
        look([blocked("starling")], { activeCount: 1, downloadingCount: 0, needsAttentionCount: 0, recentCompletedCount: 0 })
        compare(store.headlineWords, "1 needs you")
        // The server's count wins when it is the larger.
        look([blocked("starling")], { activeCount: 1, downloadingCount: 0, needsAttentionCount: 3, recentCompletedCount: 0 })
        compare(store.headlineWords, "3 need you")
        store.setTab("done")                                // before tab and search
        store.setQuery("nothing matches")
        look([blocked("starling")], { activeCount: 1, downloadingCount: 0, needsAttentionCount: 0, recentCompletedCount: 0 })
        compare(store.headlineWords, "1 needs you")
        look([], { activeCount: 0, downloadingCount: 0, needsAttentionCount: 0, recentCompletedCount: 0 })
        compare(store.headlineWords, "")
    }

    // ---- whether a row still offers an action ----

    // V57: the page checks before it asks and before it sends.
    function test_offers_follows_the_list() {
        libraryModel.setItems([{ id: "lib-paper", type: "series", title: "Paper Lanterns", year: 2020,
                                 updated_at: "2026-11-20 20:00:00", poster_url: "qrc:/icons/play.svg" }])
        var store = loadedStore(sample(extraItems()))
        verify(store.offers(salt, "cancel_acquisition_downloads"))
        verify(store.offers(iron, "find_another_release"))
        verify(store.offers("quiet-harbor", "open_review"))
        verify(store.offers("quiet-harbor", "add_debrid_account"))
        verify(store.offers("paper-lanterns", "open"))
        verify(!store.offers("quiet-harbor", "pause_everything"))   // not one the page can use
        verify(!store.offers(salt, "retry_missing"))
        verify(!store.offers(nine, "open"))                          // not in the library
        verify(!store.offers("not-there", "cancel_acquisition_downloads"))
        // Saltwater Kings finishes: its "Stop downloading…" is gone.
        var items = extraItems()
        items[0].phase = "completed"
        items[0].actions = [removeAction(salt)]
        look(items)
        verify(!store.offers(salt, "cancel_acquisition_downloads"))
        verify(store.offers(salt, "remove_acquisition_request"))
    }

    // ---- no inside word reaches a person ----

    function test_no_inside_word_in_anything_a_person_sees() {
        libraryModel.setItems([{ id: "lib-paper", type: "series", title: "Paper Lanterns", year: 2020,
                                 updated_at: "2026-11-20 20:00:00", poster_url: "qrc:/icons/play.svg" }])
        var store = loadedStore(sample(extraItems()))
        apiClient.says({ acquisitionReviewReleases: [{ release: { releaseId: ironRelease } }, { release: { releaseId: "x" } }] })
        apiClient.says({ networkProtectionStatus: protection("protected", warp) })
        var said = []
        var take = function(value) { if (typeof value === "string" && value !== "") said.push(value) }
        var words = ["title", "subWords", "pillWords", "sentence", "problemDetail", "detailWords", "percentWords",
                     "sizeWords", "speedWords", "actionWords"]
        for (var i = 0; i < store.rows.count; ++i) {
            var row = store.rows.get(i)
            words.forEach(function(name) { take(row[name]) })
            var actionIds = row.menu.map(function(one) { take(one.text); return one.id })
            if (row.action !== "") actionIds.push(row.action)
            actionIds.forEach(function(actionId) {
                var q = store.question(row.id, actionId)
                take(q.title); take(q.message); take(q.confirmText); take(q.cancelText)
                take(store.doneWords(actionId, row.id)); take(store.failWords(actionId, row.id))
            })
            store.partsOf(row.id).forEach(function(part) {
                ["title", "pillWords", "sentence", "statusWords", "percentWords", "sizeWords", "speedWords"].forEach(function(name) { take(part[name]) })
            })
            take(store.transferWords(row.id))
            take(store.partsWords(row.id))
            store.technicalLines(row.id).forEach(function(one) { take(one.label); take(one.value) })
        }
        take(store.headlineWords); take(store.countsWords); take(store.reviewLineWords)
        store.tabs.forEach(function(one) { take(one.label) })
        take(store.protectionTitle); take(store.protectionSub); take(store.protectionDetail); take(store.protectionWord)
        take(store.loadingWords); take(store.failedWords)
        verify(said.length > 200, "walked " + said.length)
        for (var w = 0; w < said.length; ++w) {
            verify(!/acquisition|release|candidate|target/i.test(said[w]), "an inside word: " + said[w])
        }
    }

    // ---- the words of each state ----

    // A manager's download as the sample server sends it after an add: no parts, no actions.
    function managerAdd(id, type, label) {
        return Object.assign(common(id, id, type, 2022), {
            source: "find_media_add", managerLabel: label, requestLabel: "Manager add", phase: "accepted_by_manager",
            phaseLabel: "Accepted by manager", headline: "Accepted by manager.",
            detail: "The manager accepted the item and is still looking for a valid release. No downloader has accepted it yet.",
            evidence: [{ label: "Manager accepted", value: "Yes", tone: "success" },
                       { label: "Downloader accepted", value: "No", tone: "neutral" }],
            actions: [], children: [] })
    }

    // V14, V26, V56, V75: the server's status line for a download nobody has looked for yet is
    // not a sentence for people.
    function test_a_download_only_asked_for_says_so_plainly() {
        var unknown = Object.assign(common("new-phase", "New Phase", "tv", 2020), {
            phase: "being_weighed", phaseLabel: "Being weighed", headline: "The acquisition is being weighed.",
            children: [{ id: "np-1", title: "S01E01", phase: "being_weighed", phaseLabel: "Being weighed",
                         headline: "The target is being weighed." }] })
        var queuedPart = waitingPart("q-1", "S01E02")
        queuedPart.phase = "queued_in_downloader"
        var queuedOne = Object.assign(common("queued-one", "Queued One", "tv", 2020), {
            phase: "requested", headline: "Waiting for source search.",
            children: [waitingPart("q-0", "S01E01"), queuedPart] })
        var donePart = waitingPart("d-1", "S01E02")
        donePart.phase = "completed"
        var halfDone = Object.assign(common("half-done", "Half Done", "tv", 2020), {
            phase: "requested", headline: "Waiting for source search.",
            children: [waitingPart("d-0", "S01E01"), donePart] })
        var stuckPart = waitingPart("s-1", "S01E02")
        stuckPart.phase = "needs_attention"
        stuckPart.headline = "The copy stalled."
        var halfStuck = Object.assign(common("half-stuck", "Half Stuck", "tv", 2020), {
            phase: "requested", headline: "Waiting for source search.",
            children: [waitingPart("s-0", "S01E01"), stuckPart] })
        var items = sampleItems().concat([managerAdd("Starling", "anime", "Sonarr (sonarr)"),
                                          managerAdd("Nameless", "movies", ""), unknown, queuedOne, halfDone, halfStuck])
        var store = loadedStore(sample(items, { activeCount: 12 }))
        // W2: Elixir is looking for one of its episodes, so it is not "only asked for".
        compare(rowOf(store, halcyon).pill, "searching")
        compare(rowOf(store, halcyon).sentence, "Looking for the best copy…")
        compare(rowOf(store, "queued-one").pill, "queued")
        compare(rowOf(store, "queued-one").pillWords, "Queued")
        compare(rowOf(store, "queued-one").sentence, "Waiting its turn")
        // One episode done, or stuck, and the next not looked for: the row is not done, and
        // Elixir has looked for some of it (X2).
        compare(rowOf(store, "half-done").pill, "asked")
        compare(rowOf(store, "half-done").pillWords, "Asked for")
        compare(rowOf(store, "half-done").sentence, "Waiting to look for the rest.")
        compare(rowOf(store, "half-stuck").pill, "asked")
        compare(rowOf(store, "half-stuck").sentence, "Waiting to look for the rest.")
        compare(store.partsOf("half-done")[0].sentence, "Elixir has not looked for it yet.")
        compare(rowOf(store, winter).pill, "asked")
        compare(rowOf(store, winter).sentence, "Elixir has not looked for it yet.")
        compare(store.partsOf(winter)[0].sentence, "Elixir has not looked for it yet.")
        compare(store.partsOf(halcyon)[1].sentence, "Elixir has not looked for it yet.")
        compare(rowOf(store, "Starling").pill, "asked")
        compare(rowOf(store, "Starling").sentence, "Sonarr is looking for a copy.")
        compare(rowOf(store, "Nameless").sentence, "The download manager is looking for a copy.")
        // A phase the store does not know: the server's own line, cleaned, is all there is.
        compare(rowOf(store, "new-phase").pillWords, "Being weighed")
        compare(rowOf(store, "new-phase").sentence, "The download is being weighed.")
        compare(store.partsOf("new-phase")[0].sentence, "The episode is being weighed.")
        for (var i = 0; i < store.rows.count; ++i) {
            var row = store.rows.get(i)
            verify(!/source search|accepted by manager/i.test(row.sentence), row.title + ": " + row.sentence)
            store.partsOf(row.id).forEach(function(part) {
                verify(!/source search|accepted by manager/i.test(part.sentence), part.title + ": " + part.sentence)
            })
        }
    }

    // V15: a finished download that found nothing, or only some, does not say it was all added.
    function test_a_finished_download_says_what_it_added() {
        var finished = function(id, imported, noResults, targets) {
            return Object.assign(common(id, id, "tv", 2020), {
                phase: "completed", phaseLabel: "Downloaded", headline: "Done.", targetCount: targets,
                evidence: [{ label: "Targets", value: String(targets) }, { label: "Imported", value: String(imported) },
                           { label: "No results", value: String(noResults) }],
                children: [{ id: id + "-1", title: "S01E01", phase: "completed" }] })
        }
        var store = loadedStore(sample([finished("all-in", 8, 0, 8), finished("some", 5, 3, 8), finished("none", 0, 8, 8)],
                                       { activeCount: 0, recentCompletedCount: 3 }))
        compare(rowOf(store, "all-in").sentence, "Added to your library")
        compare(rowOf(store, "some").sentence, "5 added, 3 not found.")
        compare(rowOf(store, "none").sentence, "Nothing could be found.")
        compare(rowOf(store, "none").pill, "done")
        compare(lineOf(store.technicalLines("some"), "Result").value, "5 added, 3 not found, out of 8 episodes")
    }

    // V17, V32: a film has no episodes.
    function test_looking_again_for_a_film_says_it() {
        var store = loadedStore(sample(extraItems()))
        compare(texts(rowOf(store, iron).menu), "Look for it again,Remove from downloads…")
        var q = store.question(iron, "retry_missing")
        compare(q.title, "Look for Iron Meadow again?")
        compare(q.confirmText, "Look for it again")
        compare(store.doneWords("retry_missing", iron), "Looking for it again")
        compare(store.failWords("retry_missing", iron), "Could not look for it again.")
        // A show keeps the episode words.
        compare(rowOf(store, "lantern-bay").actionWords, "Look for missing episodes")
        compare(store.doneWords("retry_missing", "lantern-bay"), "Looking again for the missing episodes")
        compare(store.failWords("retry_missing", "lantern-bay"), "Could not look for the missing episodes.")
        // A film as the row's own button.
        var film = lanternBay()
        film.intentId = "lantern-film"
        film.mediaType = "movies"
        look([film], { activeCount: 0, recentCompletedCount: 0, needsAttentionCount: 1 })
        compare(rowOf(store, "lantern-film").actionWords, "Look for it again")
    }

    // V27: sizes and speeds in steps of 1024, as today's page and the approved picture.
    function test_sizes_are_counted_in_steps_of_1024() {
        var store = loadedStore()
        compare(store.ofWords(9771050598, 15784004812), "9.1 of 14.7 GB")
        compare(store.bytesWords(1536), "1.5 KB")
        compare(store.bytesWords(5 * 1048576), "5.0 MB")
        compare(store.speedWords(11200000), "10.7 MB/s")
        compare(store.speedWords(650000), "635 KB/s")
        // W7: each figure in the unit where it is at least 1 and below 1024 once rounded; the
        // unit said once when both share it.
        compare(store.ofWords(0, 15784004812), "0 of 14.7 GB")
        compare(store.ofWords(13212057, 15784004812), "12.6 MB of 14.7 GB")
        compare(store.ofWords(1073741823, 2147483648), "1.0 of 2.0 GB")
        compare(store.ofWords(500, 2048), "500 B of 2.0 KB")
        compare(store.bytesWords(1073741823), "1.0 GB")
        compare(store.bytesWords(1048575), "1.0 MB")
        compare(store.bytesWords(104815575), "100 MB")            // 99.96 MB
        compare(store.bytesWords(1023), "1023 B")
        compare(store.bytesWords(1099511627776 * 2), "2.0 TB")
        compare(rowOf(store, salt).sizeWords, "9.1 of 14.7 GB")
        compare(lineOf(store.technicalLines(ember), "Upload speed").value, "635 KB/s")
    }

    // V60: rows there, but the tab or the search shows none of them.
    function test_the_words_when_nothing_shows() {
        var store = makeStore()
        compare(store.emptyWords, "")                       // nothing loaded: the page's own words
        apiClient.downloadsArrive(sample([sampleItems()[0]], { activeCount: 1, needsAttentionCount: 0, recentCompletedCount: 0 }))
        compare(store.emptyWords, "")
        store.setTab("needs")
        compare(store.emptyWords, "Nothing needs you.")
        store.setTab("done")
        compare(store.emptyWords, "Nothing is done yet.")
        store.setTab("progress")
        compare(store.emptyWords, "")
        store.setQuery("no such title")
        compare(store.emptyWords, "No download matches your search.")
        // W3: it matches, under another tab.
        store.setQuery("salt")
        store.setTab("done")
        compare(store.emptyWords, "No download in this tab matches your search.")
        store.setTab("progress")
        compare(store.emptyWords, "")
        store.setQuery("")
        look([sampleItems()[6]], { activeCount: 0, needsAttentionCount: 0, recentCompletedCount: 1 })
        compare(store.emptyWords, "Nothing is in progress.")
        store.setTab("all")
        compare(store.emptyWords, "")
        look([], { activeCount: 0, needsAttentionCount: 0, recentCompletedCount: 0 })
        compare(store.emptyWords, "")                       // no rows at all: the page's empty words
    }

    // V16: what the server says of a download, beyond the row's own sentence, opens with it.
    function test_the_opened_row_tells_what_the_server_says() {
        var asked = waitingPart("asked-with-detail", "S01E03")
        asked.detail = "The target waits for the user's indexer."
        var other = { id: "other-part", title: "S01E04", phase: "being_weighed", phaseLabel: "Being weighed",
                      headline: "The release is being weighed.", detail: "The release waits for a free slot." }
        var bare = { id: "bare-part", title: "S01E05", phase: "being_weighed", headline: "The release is being weighed." }
        var items = sampleItems().concat([managerAdd("Starling", "anime", "Sonarr (sonarr)")])
        items[5].children = items[5].children.concat([asked, other, bare])
        var store = loadedStore(sample(items, { activeCount: 7 }))
        // Its sentence says the manager is looking already.
        compare(rowOf(store, "Starling").detailWords, "")
        compare(rowOf(store, "Starling").sentence, "Sonarr is looking for a copy.")
        verify(rowOf(store, "Starling").canOpen)            // its technical details
        compare(rowOf(store, salt).detailWords, "6 downloading out of 8 episodes.")
        // W41: what needs you speaks for itself; the server's tally said "failed".
        compare(rowOf(store, iron).detailWords, "")
        compare(rowOf(store, nine).detailWords, "1 added out of 1 file.")
        compare(rowOf(store, halcyon).detailWords, "")      // "0 of 12 targets imported.": nothing counted
        compare(rowOf(store, small).detailWords, "1 being added out of 1 file.")
        // A tally that holds nothing of what the pill says is left out; one that does stays.
        var tallies = sampleItems()
        tallies[0].detail = "2 failed out of 8 targets."
        tallies[1].detail = "1 downloading, 1 failed out of 2 targets."
        look(tallies)
        compare(rowOf(store, salt).detailWords, "")
        compare(rowOf(store, ember).detailWords, "1 downloading, 1 failed out of 2 episodes.")
        // The same as the problem's own detail: said once.
        var same = managerItem()
        same.detail = "The download stalled."
        same.blocker = { code: "x", title: "copy_stalled", detail: "The download stalled." }
        look([same], { activeCount: 0, needsAttentionCount: 1, recentCompletedCount: 0 })
        compare(rowOf(store, "manager-1").detailWords, "")
        compare(rowOf(store, "manager-1").sentence, "The download stalled.")

        look(items, { activeCount: 7 })
        var parts = store.partsOf(winter)
        compare(parts[0].statusWords, "")                   // only asked for, nothing more to say
        compare(parts[1].statusWords, "The episode waits for your indexer.")
        compare(parts[2].sentence, "The copy is being weighed.")
        compare(parts[2].statusWords, "The copy waits for a free slot.")
        compare(parts[3].statusWords, "")                   // its line is the sentence already
        compare(store.partsOf(salt)[0].statusWords, "")     // downloading: its bar says it
        compare(store.partsOf(halcyon)[0].statusWords, "")
    }

    // V21: how long each transfer has left, and the stream route's own name.
    function test_technical_details_tell_time_left_and_the_stream_route() {
        var items = sampleItems()
        items[1].children[0].routeLogicalId = "acquisition.http_stream.default"
        items[1].children[0].routeProviderLabel = ""
        items[1].children[0].streamRuntime = { egress: { routeLabel: "Direct HTTPS debrid" } }
        items[1].evidence = evidence()                      // only the transfer names its route
        // W5: two transfers, each with its own time, and the download's own another.
        items.push(Object.assign(common("two-copies", "Two Copies", "tv", 2020), {
            phase: "downloading", etaSeconds: 3700, progressPercent: 30,
            children: [transfer("tc-1", "S01E01", "dl-1", "r-1", "Two.Copies.S01E01 · 1080p", { etaSeconds: 600 }),
                       transfer("tc-2", "S01E02", "dl-2", "r-2", "Two.Copies.S01E02 · 720p", { etaSeconds: 90000 })] }))
        var store = loadedStore(sample(items, { activeCount: 7 }))
        var lines = store.technicalLines(salt)
        // W4, W40: the label says "left" already.
        compare(lineOf(lines, "Time left").value, "6 min")
        compare(lines.filter(function(one) { return one.label === "Time left" }).length, 1)   // the pack and the item agree
        compare(rowOf(store, salt).sentence, "6 min left")
        lines = store.technicalLines(ember)
        compare(lineOf(lines, "Downloaded through").value, "Direct HTTPS debrid download")
        compare(lineOf(lines, "Time left").value, "14 min")
        compare(lineOf(store.technicalLines(nine), "Time left"), null)      // done
        // A stalled copy's figure (100 days) is no guide: not for the download, nor its transfer.
        compare(lineOf(store.technicalLines(iron), "Time left"), null)
        var times = store.technicalLines("two-copies").filter(function(one) { return one.label === "Time left" })
            .map(function(one) { return one.value })
        compare(times.join(","), "1 h 2 min,10 min,More than a day")
        compare(store.leftWords(30), "Less than a minute left")
        compare(store.durationWords(30), "Less than a minute")
        // The route's evidence names it first; the fixed words only when nothing does.
        items[1].children[0].evidence = [{ label: "Route", value: "Debrid service download" }]
        look(items)
        compare(lineOf(store.technicalLines(ember), "Downloaded through").value, "Debrid service download")
        delete items[1].children[0].evidence
        delete items[1].children[0].streamRuntime
        look(items)
        compare(lineOf(store.technicalLines(ember), "Downloaded through").value, "HTTP stream download")
    }

    // V33 and V22: each label and value once; the server's own labels made plain.
    function test_technical_details_say_nothing_twice() {
        var items = sampleItems().concat([managerAdd("Starling", "anime", "Sonarr (sonarr)")])
        items[0].evidence.push({ label: "Acquisition targets", value: "8" })
        var store = loadedStore(sample(items, { activeCount: 7 }))
        var lines = store.technicalLines(salt)
        compare(lines.filter(function(one) { return one.label === "Found by" }).length, 1)
        compare(lines.filter(function(one) { return one.label === "Downloaded through" }).length, 1)
        compare(lineOf(lines, "Download episodes").value, "8")
        var seen = {}
        for (var i = 0; i < lines.length; ++i) {
            var key = lines[i].label + "\n" + lines[i].value
            verify(seen[key] !== true, "twice: " + lines[i].label + " " + lines[i].value)
            seen[key] = true
        }
        compare(lineOf(store.technicalLines("Starling"), "Manager accepted").value, "Yes")
        // A name followed by its own code loses the code; a code that says which stays.
        compare(lineOf(store.technicalLines("Starling"), "Handled by").value, "Sonarr")
        compare(store.clean("Handled by Radarr (radarr) today."), "Handled by Radarr today.")
        compare(store.clean("Torrent downloader (qbittorrent)"), "Torrent downloader (qbittorrent)")
        // The server's "imported" is "added" everywhere.
        compare(store.clean("Imported into the Elixir library."), "Added to the Elixir library.")
        compare(store.clean("1 imported out of 1 targets.", "film"), "1 added out of 1 file.")
        compare(store.clean("Imported files are not touched."), "Files already in your library are not touched.")
    }

    // A page that only borrows the rows turns the listening off: a look is then not taken,
    // and take() by hand still is.
    function test_a_store_that_is_not_listening_leaves_a_look_alone() {
        var store = makeStore({ active: false, listening: false })
        apiClient.setDownloads({ items: [{ intentId: "a", title: "Iron Meadow", mediaType: "movie", phase: "downloading" }] })
        compare(store.rows.count, 0)
        store.take()
        compare(store.rows.count, 1)
        store.listening = true
        apiClient.setDownloads({ items: [] })
        compare(store.rows.count, 0)
    }

    // The client gives each download as one line of text. One whose text is the same as at the
    // look before is not read again: the very item read then serves. One that changed is read.
    function test_a_download_that_did_not_change_is_not_read_again() {
        var store = makeStore({ active: false })
        var first = { intentId: "a", title: "Iron Meadow", mediaType: "movie", phase: "downloading", progressPercent: 10 }
        var second = { intentId: "b", title: "Salt Lines", mediaType: "tv", phase: "downloading", progressPercent: 20 }
        apiClient.setDownloads({ updatedAt: "1", items: [first, second] })
        compare(store.rows.count, 2)
        var heldFirst = store.raw[0], heldSecond = store.raw[1]
        compare(heldSecond.progressPercent, 20)
        // The next look: the first as it was, the second further on.
        apiClient.setDownloads({ updatedAt: "2", items: [first, Object.assign({}, second, { progressPercent: 45 })] })
        verify(store.raw[0] === heldFirst, "the unchanged download was not read again")
        verify(store.raw[1] !== heldSecond, "the changed one was")
        compare(store.raw[1].progressPercent, 45)
        compare(store.rows.get(1).percentWords, "45%")
        // A download that left the list is forgotten: when it comes back it is read afresh.
        apiClient.setDownloads({ updatedAt: "3", items: [second] })
        apiClient.setDownloads({ updatedAt: "4", items: [first, second] })
        verify(store.raw[0] !== heldFirst)
        compare(store.raw[0].title, "Iron Meadow")
    }

    // A text that cannot be read is left out, as a download with no id is; the others stand.
    function test_a_text_that_cannot_be_read_is_left_out() {
        var store = makeStore({ active: false })
        apiClient.itemTextsGiven = ["{ not json", JSON.stringify({ intentId: "a", title: "Iron Meadow", mediaType: "movie", phase: "queued" })]
        apiClient.setDownloads({ updatedAt: "1", items: [{ intentId: "x" }, { intentId: "a" }] })
        compare(store.rows.count, 1)
        compare(store.rows.get(0).title, "Iron Meadow")
        apiClient.itemTextsGiven = null
    }

    // The texts come as the client's C++ gives a list: not a plain array. The store takes them so.
    function test_the_texts_are_taken_as_the_clients_lists_are() {
        var store = makeStore({ active: false })
        apiClient.setDownloads({ updatedAt: "1", items: [{ intentId: "a", title: "Iron Meadow", mediaType: "movie", phase: "queued" }] })
        var texts = apiClient.mediaAcquisitionItemTexts()
        verify(!Array.isArray(texts), "the stand-in's texts are no plain array, as the real call's are not")
        compare(texts.length, 1)
        compare(store.rows.count, 1)
        compare(store.rows.get(0).title, "Iron Meadow")
    }

    // A client that gives no texts: the store copies the client's list itself, as it did
    // before there were texts, and reads every download at every look.
    function test_a_client_with_no_texts_has_its_list_copied() {
        apiClient.textsOffered = false
        var store = makeStore({ active: false })
        var first = { intentId: "a", title: "Iron Meadow", mediaType: "movie", phase: "downloading", progressPercent: 10 }
        var second = { intentId: "b", title: "Salt Lines", mediaType: "tv", phase: "downloading", progressPercent: 20 }
        var told = 0
        store.listTaken.connect(function() { told += 1 })
        apiClient.setDownloads({ updatedAt: "1", items: [first, second, { title: "No id" }, second] })
        compare(store.rows.count, 2, "one with no id and one named twice are left out")
        compare(Object.keys(store.itemsByText).length, 0)
        var held = store.raw[0]
        apiClient.setDownloads({ updatedAt: "2", items: [first, Object.assign({}, second, { progressPercent: 45 })] })
        verify(store.raw[0] !== held, "with no texts every download is read again")
        compare(store.raw[0].title, "Iron Meadow")
        compare(store.rows.get(1).percentWords, "45%")
        verify(told >= 2, "each new list is told of")
        // A write into what the store holds does not reach the client's list.
        store.raw[0].title = "Changed"
        compare(apiClient.mediaAcquisitionItems[0].title, "Iron Meadow")
        apiClient.textsOffered = true
    }

    function test_a_sign_out_forgets_what_was_read() {
        var store = loadedStore()
        verify(Object.keys(store.itemsByText).length > 0)
        apiClient.authToken = ""
        compare(Object.keys(store.itemsByText).length, 0)
        apiClient.authToken = "token"
    }

    function test_a_sign_out_forgets_the_rows() {
        var store = loadedStore()
        store.setOpen(salt, true)
        apiClient.authToken = ""
        compare(store.rows.count, 0)
        verify(!store.loaded)
        verify(!store.isOpen(salt))
        apiClient.authToken = "token"
        compare(apiClient.sent("fetchMediaAcquisition"), 2)
    }
}
