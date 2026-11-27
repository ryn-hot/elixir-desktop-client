import QtQuick
import QtQuick.Controls
import QtQuick.Window
import QtTest
import Elixir 1.0
import Elixir.Testing 1.0
import "../../src/qml/glasshouse/downloads" as Downloads
import "support" as Support

// The whole review page of the Glasshouse look, on the real store and parts, the stand-in
// client, the app's library model and a stand-in frame: what it asks for when it opens, with a
// download named and without; every section and word of the pane for both sample downloads;
// what the person chooses, kept and never sent until a decision; each decision with its
// question, its one request, busy on its own button, its words beside the foot and in a toast,
// and its failure; the wrong-download sheet; the "…" entries; "Look inside"; the technical
// details; nothing waiting, loading and failed states, a download no longer waiting; nothing
// asked while hidden or because a signal fired; the narrow window; and parts built only when
// shown.
TestCase {
    id: testCase
    name: "GlasshouseReview"
    when: windowShown

    LibraryModel { id: libraryModel }
    Support.DownloadsClient { id: apiClient }

    Window {
        id: testWindow
        width: 1280; height: 900
        visible: true
        Item { id: host; anchors.fill: parent }
    }

    // What a page reads of the frame: its toasts.
    QtObject {
        id: standInFrame
        property var toasts: []
        function toast(text, detail, options) {
            toasts = toasts.concat([{ text: text, detail: detail, options: options || ({}) }])
        }
        function lastToast() { return toasts.length > 0 ? toasts[toasts.length - 1] : null }
    }
    Component {
        id: stackComponent
        StackView { property var frame: standInFrame; width: host.width; height: host.height }
    }
    Component { id: baseComponent; Item { objectName: "basePage" } }
    Component { id: pageComponent; Downloads.ReviewPage { askLimit: 3000; loadLimit: 3000 } }
    Component { id: overComponent; Item { objectName: "overPage" } }

    // ---- the sample server's shapes (S07), as the store's own test has them ----

    readonly property string ironId: "e47370d8-16b8-5542-ab99-b0d8d6deb07f"
    readonly property string almanacId: "9089b3ea-c5bb-5c45-9666-adabb6df8ca9"
    readonly property string ironFile: "64db332a-a5d3-5fe2-bde3-61b997e8300c"
    readonly property string almanacFile: "daba3f66-a0fa-5e63-89e2-2ce7bca8094f"
    readonly property string movieTarget: "bd9890f4-1bb1-547c-ba28-dcd0d41e773c"
    readonly property string octoberTarget: "e4bfe7eb-51dc-5a51-aac0-121a962b131b"
    readonly property string thawTarget: "5b1a7c33-90de-5d0f-8c2e-6a51b0f0c0e9"
    readonly property string thawFile: "c3f1e2a4-1b6d-5f3e-9a77-0c2d4e6f8a10"

    function ironSource() {
        return {
            id: "torrentio:standin7afaf16c835c5756a3178f59b59942670",
            title: "Iron.Meadow.2017.1080p.WEB.x264-STANDIN", sourceKind: "magnet",
            infoHash: "standin7afaf16c835c5756a3178f59b59942670", fileIndex: 0, quality: "1080p",
            sizeBytes: 6335076761, seeders: 0, language: "en", cachedDebrid: false, rank: 1, score: 0.88,
            supportedRoutes: ["acquisition.debrid.default", "downloaders.torrent.default"],
            defaultRoute: "downloaders.torrent.default",
            raw: { provider: "torrentio", indexer: "Harbour Index",
                   serverEvidence: { torrentHealth: { sourceKind: "magnet", cachedDebrid: false, trackerCount: 3, seeders: 0, seederState: "zero" } } }
        }
    }
    function ironRuntime() {
        return { downloadSpeedBytesPerSecond: 0, downloadedBytes: 2362232012, observedAt: "2026-11-20T17:40:00Z",
                 progress: 0.37, seeders: 0, state: "stalledDL", totalBytes: 6335076761 }
    }
    function ironRelease() {
        return {
            releaseId: ironId, subscriptionId: "3b92b061-0ccb-5af3-840d-c3a8ad5bfaeb", mediaType: "movie",
            title: "Iron Meadow", releaseTitle: "Iron.Meadow.2017.1080p.WEB.x264-STANDIN", sourceKind: "magnet",
            infoHash: "standin7afaf16c835c5756a3178f59b59942670", releaseKind: "single",
            resolverKind: "movie_radarr_style", confidence: "medium", score: 0.88,
            selectedRouteLogicalId: "downloaders.torrent.default", downloadId: "standin7afaf16c835c5756a3178f59b59942670",
            state: "review_required",
            stateReason: "Download stalled at 37% with no seeders. Approve it to keep waiting, or find another copy.",
            coveragePlan: {
                diagnostics: ["download_stalled", "no_seeders_for_40_minutes"],
                movieCoveragePlan: { parsedRelease: { confidence: "medium", quality: "1080p", releaseGroup: "STANDIN", title: "Iron Meadow", year: 2017 } },
                resolverEvidence: { parsedRelease: { confidence: "medium", quality: "1080p", releaseGroup: "STANDIN", title: "Iron Meadow", year: 2017 } },
                routePolicy: { allowedRoutes: ["downloaders.torrent.default"], policy: "torrent_only" },
                torrentRuntime: ironRuntime()
            }
        }
    }
    function ironEvidence() {
        return {
            sourceCandidate: ironSource(),
            resolverEvidence: { parsedRelease: { confidence: "medium", quality: "1080p", releaseGroup: "STANDIN", title: "Iron Meadow", year: 2017 },
                                releaseKind: "single", resolverKind: "movie_radarr_style" },
            routePolicy: { allowedRoutes: ["downloaders.torrent.default"], policy: "torrent_only" },
            targetScope: { targetCount: 1, targetIds: [movieTarget] },
            routeLogicalId: "downloaders.torrent.default",
            schedulerDispatch: null, priorityPolicy: null, manualReview: null,
            diagnostics: ["download_stalled", "no_seeders_for_40_minutes"],
            debridRuntime: null, torrentRuntime: ironRuntime(), importState: null, animeVerification: null
        }
    }
    function counts(change) {
        return Object.assign({ fileCount: 1, selectedFileCount: 0, skippedFileCount: 0, selectableFileCount: 1, coverageCount: 1,
                 selectedCoverageCount: 0, submittedCoverageCount: 0, reviewRequiredCoverageCount: 1, rejectedCoverageCount: 0,
                 activeJobCount: 0 }, change || ({}))
    }
    function almanacRelease() {
        return {
            releaseId: almanacId, subscriptionId: "1cdb6806-e210-576a-b72b-a7f085d4cd20", mediaType: "series",
            title: "Winter Almanac", releaseTitle: "Winter.Almanac.September.1080p.WEB.x264-STANDIN", sourceKind: "magnet",
            infoHash: "standin64ed5098fe91511d8745f060c62805cc", releaseKind: "single", resolverKind: "tv_sonarr_style",
            confidence: "review_required", score: 63.0, selectedRouteLogicalId: null, downloadId: null,
            state: "review_required", stateReason: "File name has no season or episode number. Pick the episode it is.",
            coveragePlan: {
                resolverEvidence: { parsedRelease: { confidence: "review_required", diagnostics: ["no_episode_marker", "month_name_in_title"],
                                                     episodeNumbers: [], quality: "1080p", seasonNumbers: [], title: "Winter Almanac" } },
                routePolicy: { allowedRoutes: ["downloaders.torrent.default"], policy: "torrent_only" },
                targetScope: { targetCount: 1, targetIds: [octoberTarget] }
            }
        }
    }
    function almanacSource() {
        return {
            id: "torrentio:standin86aa014534c655209", title: "Winter.Almanac.September.1080p.WEB.x264-STANDIN",
            sourceKind: "magnet", infoHash: "standin64ed5098fe91511d8745f060c62805cc", quality: "1080p",
            sizeBytes: 1921343488, seeders: 12, language: "en", cachedDebrid: false, rank: 1, score: 63.0,
            supportedRoutes: ["downloaders.torrent.default", "acquisition.debrid.default"],
            defaultRoute: "downloaders.torrent.default", raw: { parsedHints: { language: "en", quality: "1080p" }, provider: "torrentio" }
        }
    }
    function almanacEvidence() {
        return {
            sourceCandidate: almanacSource(),
            resolverEvidence: { parsedRelease: { confidence: "review_required", diagnostics: ["no_episode_marker", "month_name_in_title"],
                                                 episodeNumbers: [], quality: "1080p", seasonNumbers: [], title: "Winter Almanac" },
                                releaseKind: "single", resolverKind: "tv_sonarr_style" },
            routePolicy: { allowedRoutes: ["downloaders.torrent.default"], policy: "torrent_only" },
            targetScope: { targetCount: 1, targetIds: [octoberTarget] },
            routeLogicalId: null, schedulerDispatch: null, priorityPolicy: null, manualReview: null,
            diagnostics: ["no_episode_marker", "month_name_in_title"],
            debridRuntime: null, torrentRuntime: null, importState: null, animeVerification: null
        }
    }
    // The queue: GET /api/v1/acquisition/releases?state=review_required, newest first.
    function queue() {
        return [
            { release: ironRelease(), counts: counts({ activeJobCount: 1 }), reviewStatus: "review_required", evidence: ironEvidence() },
            { release: almanacRelease(), counts: counts(), reviewStatus: "review_required", evidence: almanacEvidence() }
        ]
    }
    function parsed(change) {
        return Object.assign({ title: null, seasonNumber: null, episodeNumber: null, episodeEndNumber: null,
                 absoluteEpisodeNumber: null, absoluteEpisodeEndNumber: null, airDate: null, quality: "1080p",
                 language: "en", releaseGroup: null, confidence: "high", reason: null }, change || ({}))
    }
    function ironDetail() {
        return {
            release: ironRelease(),
            subscription: { subscriptionId: "3b92b061-0ccb-5af3-840d-c3a8ad5bfaeb", mediaType: "movie", title: "Iron Meadow", year: 2017,
                            scope: { kind: "movie" }, routePolicy: "torrent_only" },
            files: [{
                releaseFileId: ironFile, fileIndex: 0, fileId: "0", providerFileId: "0",
                path: "Iron.Meadow.2017.1080p.WEB.x264-STANDIN/Iron.Meadow.2017.1080p.WEB.x264-STANDIN.mkv",
                basename: "Iron.Meadow.2017.1080p.WEB.x264-STANDIN.mkv", sizeBytes: 6335076761,
                selectable: true, selected: null, localPath: null,
                parsed: parsed({ title: "Iron Meadow", releaseGroup: "STANDIN" }), reviewReasons: []
            }],
            coverage: [{
                coverage: { releaseId: ironId, releaseFileId: ironFile, targetId: movieTarget, coverageKind: "movie",
                            confidence: "medium", score: 0.82, reason: "Download stalled; a person must approve or replace this copy.",
                            state: "review_required" },
                target: { targetId: movieTarget, targetKey: "MOVIE", mediaType: "movie", title: "Iron Meadow",
                          seasonNumber: null, episodeNumber: null, absoluteEpisodeNumber: null, airDate: null, state: "blocked" },
                releaseFileId: ironFile
            }],
            jobs: [{ releaseId: ironId, routeLogicalId: "downloaders.torrent.default", state: "downloading",
                     stateReason: "No seeders for 40 minutes.", active: true }],
            imports: [],
            animeVerification: { fileHashes: [], matchAttempts: [], mismatches: [] },
            counts: counts({ activeJobCount: 1 }),
            reviewStatus: "review_required",
            evidence: ironEvidence()
        }
    }
    function octoberRow(fileId) {
        return {
            coverage: { releaseId: almanacId, releaseFileId: fileId, targetId: octoberTarget, coverageKind: "single_episode",
                        confidence: "review_required", score: 63.0,
                        reason: "File name has no episode number; it may be S01E10 'October'.", state: "review_required" },
            target: { targetId: octoberTarget, targetKey: "S01E10", mediaType: "series", title: "October",
                      seasonNumber: 1, episodeNumber: 10, absoluteEpisodeNumber: null, airDate: "2026-03-28", state: "blocked" },
            releaseFileId: fileId
        }
    }
    function almanacFileShape() {
        return {
            releaseFileId: almanacFile, fileIndex: 0, fileId: "0", providerFileId: null,
            path: "Winter.Almanac.September.1080p.WEB.x264-STANDIN.mkv",
            basename: "Winter.Almanac.September.1080p.WEB.x264-STANDIN.mkv", sizeBytes: 1921343488,
            selectable: true, selected: null, localPath: null,
            // The server's own placeholder for the copy, as it marks it: not a file it has listed.
            providerMetadata: { selectable: true, sourceCandidateFile: true, synthetic: false },
            raw: { source: "manual_review_source_candidate", synthetic: false },
            parsed: parsed({ confidence: "review_required", reason: "Source candidate file row created for manual review mapping." }),
            reviewReasons: ["Source candidate file row created for manual review mapping."]
        }
    }
    function almanacDetail() {
        return {
            release: almanacRelease(),
            subscription: { subscriptionId: "1cdb6806-e210-576a-b72b-a7f085d4cd20", mediaType: "series", title: "Winter Almanac", year: 2023,
                            scope: { kind: "missing", seasonNumber: 1, targetKeys: ["S01E09", "S01E10"] }, routePolicy: "torrent_only" },
            files: [almanacFileShape()],
            coverage: [octoberRow(null)],
            jobs: [], imports: [],
            animeVerification: { fileHashes: [], matchAttempts: [], mismatches: [] },
            counts: counts(), reviewStatus: "review_required", evidence: almanacEvidence()
        }
    }
    // The same show as a pack of two, as the mock-up draws it: a file that names episode 9, and
    // the file Elixir could not read, which the server suggests is episode 10.
    function almanacPack() {
        var detail = almanacDetail()
        detail.files = [{
            releaseFileId: thawFile, fileIndex: 0, fileId: "0", path: "Winter.Almanac.S01E09.1080p.WEB.x264-GRP.mkv",
            basename: "Winter.Almanac.S01E09.1080p.WEB.x264-GRP.mkv", sizeBytes: 1800000000, selectable: true, selected: null,
            parsed: parsed({ seasonNumber: 1, episodeNumber: 9 }), reviewReasons: []
        }].concat([Object.assign(almanacFileShape(), { fileIndex: 1, fileId: "1" })])
        var thaw = octoberRow(thawFile)
        thaw.coverage = Object.assign({}, thaw.coverage, { targetId: thawTarget, confidence: "high", state: "planned",
                                                          reason: "File name names S01E09." })
        thaw.target = Object.assign({}, thaw.target, { targetId: thawTarget, targetKey: "S01E09", title: "Thaw", episodeNumber: 9, airDate: "2026-03-21" })
        // the server sends them in no useful order: October first
        detail.coverage = [octoberRow(almanacFile), thaw]
        return detail
    }

    // The server allows both ways for this copy (the samples allow torrent only).
    function bothWays(detail) {
        var both = { allowedRoutes: ["downloaders.torrent.default", "acquisition.debrid.default"], policy: "torrent_or_debrid" }
        detail.evidence.routePolicy = both
        detail.release.coveragePlan.routePolicy = both
        return detail
    }

    // ---- making and finding things ----

    function init() {
        apiClient.forget()
        apiClient.authToken = "token"
        apiClient.folds = false
        apiClient.followUps = false
        apiClient.followTicket = 0
        apiClient.reviewsOut = false
        apiClient.reviewsQueued = null
        apiClient.acquisitionReviewLoading = false
        apiClient.acquisitionReviewReleases = []
        apiClient.acquisitionReviewDetail = ({})
        standInFrame.toasts = []
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
    }

    function names(list) { return list.map(function(call) { return call.name }) }

    // A page on a stack in the stand-in frame, over a page it can go back to.
    function makePage(properties) {
        var stack = createTemporaryObject(stackComponent, host)
        verify(stack !== null)
        stack.push(baseComponent, {}, StackView.Immediate)
        var page = stack.push(pageComponent, Object.assign({ stackView: stack }, properties || ({})), StackView.Immediate)
        verify(page !== null)
        return page
    }
    // The page with the sample queue in, the first download chosen and its detail in.
    function openPage(detail) {
        var page = makePage()
        apiClient.reviewsArrive(queue())
        apiClient.releaseArrives(detail === undefined ? ironDetail() : detail)
        verify(page.store.detailLoaded)
        waitForRendering(page)
        return page
    }
    // The page with Winter Almanac chosen and the given detail of it in (the pack by default).
    function openAlmanac(detail) {
        var page = makePage({ releaseId: almanacId, subscriptionId: "1cdb6806-e210-576a-b72b-a7f085d4cd20" })
        apiClient.reviewsArrive(queue())
        apiClient.releaseArrives(detail === undefined ? almanacPack() : detail)
        compare(page.store.chosenId, almanacId)
        verify(page.store.detailLoaded)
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
    function shown(item, name) {
        var found = find(item, name)
        return found !== null && found.visible
    }
    function hiddenOrNotBuilt(item, name) {
        return !shown(item, name)
    }
    function waitRow(page, id) {
        var all = findAll(page, "reviewWaitRow")
        for (var i = 0; i < all.length; ++i) {
            if (all[i].rowId === id) return all[i]
        }
        return null
    }
    function fileRow(page, id) {
        var all = findAll(page, "reviewFileRow")
        for (var i = 0; i < all.length; ++i) {
            if (all[i].fileId === id) return all[i]
        }
        return null
    }
    function addRow(page, id) {
        var all = findAll(page, "reviewAddRow")
        for (var i = 0; i < all.length; ++i) {
            if (all[i].targetId === id) return all[i]
        }
        return null
    }
    function pane(page) { return find(page, "reviewPane") }
    function decidedRow(page, id) {
        var all = findAll(page, "reviewDecidedRow")
        for (var i = 0; i < all.length; ++i) {
            if (all[i].rowId === id) return all[i]
        }
        return null
    }
    function isInside(outer, item) {
        for (var up = item; up !== null && up !== undefined; up = up.parent) {
            if (up === outer) return true
        }
        return false
    }
    function toastsSaying(text) {
        return standInFrame.toasts.filter(function(one) { return one.text === text }).length
    }
    // Approves Winter Almanac through its question; returns the approve's ticket.
    function approveAlmanac(page) {
        click(button(page, "reviewMain"))
        tryCompare(pane(page).confirmSheet, "opened", true)
        click(sheetPart(pane(page).confirmSheet, "confirmAccept"))
        tryCompare(pane(page).confirmSheet, "visible", false)
        return apiClient.ticketOf("approveAcquisitionRelease")
    }
    function answeredPack() {
        var answered = almanacPack()
        answered.counts = counts({ fileCount: 2, selectedFileCount: 2, selectedCoverageCount: 2 })
        return answered
    }
    function button(page, name) { return find(page, name) }
    function words(page, name) {
        var item = find(page, name)
        verify(item !== null, "no " + name)
        return item.text
    }
    // Scrolls the pane until the item is above the foot.
    function reveal(page, item) {
        var flick = find(page, "reviewPaneScroll")
        var top = item.mapToItem(flick.contentItem, 0, 0).y
        if (top + item.height > flick.contentY + flick.height - 90 || top < flick.contentY) {
            flick.contentY = Math.max(0, Math.min(flick.contentHeight - flick.height, top - 120))
        }
        waitForRendering(page)
    }
    // A click once the window has laid out what it shows: a part just built or moved is
    // placed when the window is next drawn.
    function click(item) {
        verify(item !== null && item !== undefined)
        verify(waitForPolish(testWindow))
        mouseClick(item)
    }
    function press(page, item) {
        verify(item !== null)
        if (isInPane(page, item)) {
            reveal(page, item)
        }
        click(item)
    }
    function isInPane(page, item) {
        var flick = find(page, "reviewPaneScroll")
        if (flick === null) return false
        for (var up = item; up !== null && up !== undefined; up = up.parent) {
            if (up === flick.contentItem) return true
        }
        return false
    }
    function sheetPart(sheet, name) {
        verify(sheet !== null)
        return find(sheet.contentItem, name)
    }
    function decisionCalls() {
        return apiClient.calls.filter(function(call) {
            return ["approveAcquisitionRelease", "inspectAcquisitionRelease", "rejectAcquisitionRelease",
                    "retryAcquisitionRelease"].indexOf(call.name) >= 0
        })
    }
    function lastWords() {
        var toast = standInFrame.lastToast()
        return toast === null ? "" : toast.text
    }

    // ---- opening ----

    function test_01_opens_on_the_queue_and_chooses_the_first() {
        var page = makePage()
        compare(page.objectName, "acquisitionReviewView")
        compare(page.pageTitle, "Review")
        verify(page.seeThrough)
        compare(page.searchPlaceholder, undefined)            // no search
        compare(names(apiClient.calls), ["fetchAcquisitionReleases"])
        compare(apiClient.last("fetchAcquisitionReleases").args, ["review_required", "", 50])
        apiClient.reviewsArrive(queue())
        compare(names(apiClient.calls), ["fetchAcquisitionReleases", "fetchAcquisitionRelease"])
        compare(apiClient.last("fetchAcquisitionRelease").args, [ironId])
        apiClient.releaseArrives(ironDetail())
        waitForRendering(page)
        // Asked once each, nothing more.
        compare(names(apiClient.calls), ["fetchAcquisitionReleases", "fetchAcquisitionRelease"])

        compare(find(page, "reviewListHeader").title, "Waiting for you")
        compare(find(page, "reviewListHeader").detail, "2")
        var iron = waitRow(page, ironId)
        var almanac = waitRow(page, almanacId)
        verify(iron !== null && almanac !== null)
        verify(iron.selected)
        verify(!almanac.selected)
        compare(find(iron, "reviewWaitTitle").text, "Iron Meadow")
        compare(find(iron, "reviewWaitWhat").text, "Movie · 2017")
        compare(find(iron, "reviewWaitWhy").text, "Stalled")
        compare(find(almanac, "reviewWaitTitle").text, "Winter Almanac")
        compare(find(almanac, "reviewWaitWhy").text, "Which episode?")
        compare(words(page, "reviewTitle"), "Iron Meadow")
    }

    function test_02_opens_with_the_named_download_chosen() {
        apiClient.acquisitionReviewReleases = queue()          // what the frame keeps
        var page = makePage({ releaseId: almanacId, subscriptionId: "1cdb6806-e210-576a-b72b-a7f085d4cd20" })
        compare(page.store.chosenId, almanacId)
        compare(apiClient.sent("fetchAcquisitionReleases"), 1)
        compare(apiClient.sent("fetchAcquisitionRelease"), 1)
        compare(apiClient.last("fetchAcquisitionRelease").args, [almanacId])
        // The list the client held is not shown: it may be another person's. Its own answer is.
        compare(page.store.count, 0)
        apiClient.reviewsArrive(queue())
        waitForRendering(page)
        verify(waitRow(page, almanacId).selected)
        verify(!waitRow(page, ironId).selected)
        // The list's words stand in while the detail comes.
        compare(words(page, "reviewTitle"), "Winter Almanac")
        tryVerify(function() { return shown(pane(page), "loadNoticeLoading") }, 1000)
        compare(find(pane(page), "loadNoticeLoading").text, "Loading this download…")
        verify(!find(page, "reviewFoot").visible)
    }

    // ---- every word of the pane ----

    function test_03_every_word_of_the_show_pack() {
        var page = openAlmanac(bothWays(almanacPack()))
        compare(words(page, "reviewTitle"), "Winter Almanac")
        compare(words(page, "reviewWhat"), "TV show · Season 1")
        compare(words(page, "reviewFoundAs"), "Winter.Almanac.September.1080p.WEB.x264-STANDIN")
        compare(words(page, "reviewFacts"), "·  1080p · 1.8 GB · Found by Torrentio")
        verify(shown(page, "reviewWhySection"))
        compare(words(page, "reviewWhyWords"), "File name has no season or episode number. Pick the episode it is.")
        verify(hiddenOrNotBuilt(page, "reviewWhyBar"))       // no progress for a copy that did not stall
        compare(find(page, "reviewFilesHeader").title, "Files in this download")
        compare(find(page, "reviewFilesHeader").detail, "2")

        var thaw = fileRow(page, thawFile)
        var october = fileRow(page, almanacFile)
        compare(find(thaw, "reviewFileName").text, "Winter.Almanac.S01E09.1080p.WEB.x264-GRP.mkv")
        compare(find(thaw, "reviewFileName").elide, Text.ElideMiddle)
        compare(find(thaw, "reviewFileMeta").text, "1080p · 1.7 GB")
        verify(find(thaw, "reviewFileUse").checked)
        compare(find(thaw, "reviewFileUse").Accessible.name, "Use this file")
        compare(find(thaw, "reviewFilePicker").shown, "S1 · E9  Thaw")
        verify(hiddenOrNotBuilt(thaw, "reviewFileUnsure"))
        verify(hiddenOrNotBuilt(thaw, "reviewFileSuggested"))  // read well: no "Suggested"
        compare(find(october, "reviewFileName").text, "Winter.Almanac.September.1080p.WEB.x264-STANDIN.mkv")
        compare(find(october, "reviewFileMeta").text, "1080p · 1.8 GB")
        compare(find(october, "reviewFileUnsure").text, "Elixir could not tell")
        compare(find(october, "reviewFileSuggested").text, "Suggested")
        compare(find(october, "reviewFilePicker").shown, "S1 · E10  October")
        // The picker's entries: "Not part of this" first, then the episodes, with their notes.
        compare(find(october, "reviewFilePicker").labels, ["Not part of this", "S1 · E9  Thaw  ·  Used by the other file", "S1 · E10  October"])

        var thawAdd = addRow(page, thawTarget)
        var octoberAdd = addRow(page, octoberTarget)
        compare(find(thawAdd, "reviewAddTitle").text, "S1 · E9  Thaw")
        compare(find(thawAdd, "reviewAddFile").text, "Winter.Almanac.S01E09.1080p.WEB.x264-GRP.mkv")
        verify(shown(thawAdd, "reviewAddTick"))
        verify(hiddenOrNotBuilt(thawAdd, "reviewAddRing"))
        compare(find(octoberAdd, "reviewAddFile").text, "Winter.Almanac.September.1080p.WEB.x264-STANDIN.mkv")

        // Two ways: "How it downloads" with its picker, under what it will add.
        verify(shown(page, "reviewWayPicker"))
        verify(waitForPolish(testWindow))
        verify(find(page, "reviewWayPicker").mapToItem(page, 0, 0).y > find(addRow(page, octoberTarget), "reviewAddTitle").mapToItem(page, 0, 0).y + 30)
        verify(find(page, "reviewTechnicalToggle").mapToItem(page, 0, 0).y > find(page, "reviewWayPicker").mapToItem(page, 0, 0).y + 30)
        compare(find(page, "reviewWayPicker").shown, "Torrent")
        compare(find(page, "reviewWayPicker").labels, ["Torrent", "Debrid service"])
        // Technical details folded.
        verify(shown(page, "reviewTechnicalToggle"))
        compare(findAll(page, "reviewTechnicalLine").length, 0)

        // The foot.
        compare(button(page, "reviewWrong").text, "Wrong download…")
        compare(button(page, "reviewFind").text, "Find another copy")
        compare(button(page, "reviewMain").text, "Use these files")
        compare(button(page, "reviewMain").variant, "primary")
        verify(button(page, "reviewMain").enabled)
        verify(!find(page, "reviewMissing").visible)
        verify(find(page, "reviewMore").enabled)
    }

    function test_04_every_word_of_the_film_that_stalled() {
        var page = openPage()
        compare(words(page, "reviewTitle"), "Iron Meadow")
        compare(words(page, "reviewWhat"), "Movie · 2017")
        compare(words(page, "reviewFoundAs"), "Iron.Meadow.2017.1080p.WEB.x264-STANDIN")
        compare(words(page, "reviewFacts"), "·  1080p · 5.9 GB · Found by Torrentio")
        compare(words(page, "reviewWhyWords"), "Download stalled at 37% with no seeders. Approve it to keep waiting, or find another copy.")
        verify(shown(page, "reviewWhyBar"))
        fuzzyCompare(find(page, "reviewWhyBar").value, 0.37, 0.001)
        compare(words(page, "reviewWhyPercent"), "37%")
        compare(find(page, "reviewFilesHeader").detail, "1")
        var file = fileRow(page, ironFile)
        compare(find(file, "reviewFilePicker").shown, "The movie")
        verify(hiddenOrNotBuilt(file, "reviewFileUnsure"))
        verify(hiddenOrNotBuilt(file, "reviewFileSuggested"))
        var add = addRow(page, movieTarget)
        compare(find(add, "reviewAddTitle").text, "The movie")
        compare(find(add, "reviewAddFile").text, "Iron.Meadow.2017.1080p.WEB.x264-STANDIN.mkv")
        // Stalling is named by a code: "Keep waiting" in place of the main button's words, and
        // "Find another copy" is the one drawn blue.
        compare(button(page, "reviewMain").text, "Keep waiting")
        compare(button(page, "reviewMain").variant, "secondary")
        compare(button(page, "reviewFind").variant, "primary")
        verify(button(page, "reviewMain").x < button(page, "reviewFind").x)
        verify(button(page, "reviewMain").enabled)
    }

    function test_05_a_file_that_cannot_be_chosen_has_no_tick_and_no_picker() {
        var pack = almanacPack()
        pack.files[0].selectable = false
        var page = openAlmanac(pack)
        var thaw = fileRow(page, thawFile)
        verify(hiddenOrNotBuilt(thaw, "reviewFileUse"))
        verify(hiddenOrNotBuilt(thaw, "reviewFilePicker"))
        compare(find(thaw, "reviewFileName").text, "Winter.Almanac.S01E09.1080p.WEB.x264-GRP.mkv")
    }

    // ---- what the person chooses ----

    function test_06_a_tick_and_each_picker_change_only_the_store() {
        var page = openAlmanac(bothWays(almanacPack()))
        apiClient.forget()
        var thaw = fileRow(page, thawFile)
        press(page, find(thaw, "reviewFileUse"))
        tryCompare(find(thaw, "reviewFileUse"), "checked", false)
        verify(!page.store.files.get(page.store.files.indexOfKey(thawFile)).use)
        compare(button(page, "reviewMain").text, "Use this file")
        // Unticked, it is taken from its episode: the episode has no file and offers a picker.
        var thawAdd = addRow(page, thawTarget)
        compare(find(thawAdd, "reviewAddFile").text, "No file chosen")
        verify(shown(thawAdd, "reviewAddRing"))
        verify(shown(thawAdd, "reviewAddPicker"))
        compare(find(thawAdd, "reviewAddPicker").shown, "Choose a file…")
        compare(find(thawAdd, "reviewAddPicker").labels, ["Winter.Almanac.September.1080p.WEB.x264-STANDIN.mkv"])
        // The episode's picker gives it the ticked file.
        find(thawAdd, "reviewAddPicker").picked(almanacFile)
        compare(page.store.adds.get(page.store.adds.indexOfKey(thawTarget)).fileId, almanacFile)
        tryCompare(find(addRow(page, thawTarget), "reviewAddFile"), "text", "Winter.Almanac.September.1080p.WEB.x264-STANDIN.mkv")
        // The file's picker, with the pointer: "Not part of this" unticks it.
        var october = fileRow(page, almanacFile)
        var picker = find(october, "reviewFilePicker")
        press(page, picker)
        tryCompare(picker, "open", true)
        var options = findAll(testWindow.contentItem, "menuOption")
        verify(options.length >= 3)
        click(options[0])
        tryCompare(picker, "open", false)
        verify(!page.store.files.get(page.store.files.indexOfKey(almanacFile)).use)
        compare(picker.shown, "Not part of this")
        // The way's picker.
        find(page, "reviewWayPicker").picked("acquisition.debrid.default")
        compare(page.store.wayId, "acquisition.debrid.default")
        compare(find(page, "reviewWayPicker").shown, "Debrid service")
        // Nothing was sent.
        compare(apiClient.calls.length, 0)
    }

    function test_07_choices_are_kept_across_choosing_another() {
        var page = openAlmanac(bothWays(almanacPack()))
        var thaw = fileRow(page, thawFile)
        press(page, find(thaw, "reviewFileUse"))
        tryCompare(find(thaw, "reviewFileUse"), "checked", false)
        find(page, "reviewWayPicker").picked("acquisition.debrid.default")
        click(waitRow(page, ironId))
        compare(page.store.chosenId, ironId)
        apiClient.releaseArrives(ironDetail())
        waitForRendering(page)
        compare(words(page, "reviewTitle"), "Iron Meadow")
        click(waitRow(page, almanacId))
        compare(page.store.chosenId, almanacId)
        waitForRendering(page)
        verify(!find(fileRow(page, thawFile), "reviewFileUse").checked)
        compare(find(fileRow(page, almanacFile), "reviewFilePicker").shown, "S1 · E10  October")
        compare(find(page, "reviewWayPicker").shown, "Debrid service")
        apiClient.releaseArrives(bothWays(almanacPack()))
        waitForRendering(page)
        verify(!find(fileRow(page, thawFile), "reviewFileUse").checked)
        compare(find(page, "reviewWayPicker").shown, "Debrid service")
        compare(decisionCalls().length, 0)
    }

    function test_08_up_and_down_move_in_the_list() {
        var page = openPage()
        var iron = waitRow(page, ironId)
        iron.forceActiveFocus()
        keyClick(Qt.Key_Down)
        compare(page.store.chosenId, almanacId)
        tryVerify(function() { return waitRow(page, almanacId).activeFocus }, 1000)
        keyClick(Qt.Key_Up)
        compare(page.store.chosenId, ironId)
        verify(iron.activeFocusOnTab)
    }

    function test_09_a_refused_pairing_is_said_under_its_row() {
        var page = openAlmanac()
        var thaw = fileRow(page, thawFile)
        verify(hiddenOrNotBuilt(thaw, "reviewFileRefused"))
        find(thaw, "reviewFilePicker").picked(octoberTarget)
        tryVerify(function() { return shown(fileRow(page, thawFile), "reviewFileRefused") }, 1000)
        compare(words(fileRow(page, thawFile), "reviewFileRefused"), "The file name says S1 · E9, not S1 · E10.")
        // The picker still shows what would be sent.
        compare(find(fileRow(page, thawFile), "reviewFilePicker").shown, "S1 · E9  Thaw")
        compare(decisionCalls().length, 0)
    }

    function test_10_the_main_button_says_what_is_missing() {
        var page = openAlmanac()
        page.store.setUse(thawFile, false)
        page.store.setUse(almanacFile, false)
        page.store.setUse(almanacFile, true)
        waitForRendering(page)
        verify(!button(page, "reviewMain").enabled)
        verify(find(page, "reviewMissing").visible)
        compare(words(page, "reviewMissing"), "Choose what the second file is, or untick it.")
        compare(find(page, "reviewMissing").color, Qt.color("#FF9F0A"))
        var october = fileRow(page, almanacFile)
        compare(find(october, "reviewFilePicker").shown, "Choose…")
        verify(shown(october, "reviewFileChoose"))           // the one still to settle stands out
        click(button(page, "reviewMain"))
        compare(pane(page).confirmSheet, null)                // a disabled button asks nothing
        find(october, "reviewFilePicker").picked(octoberTarget)
        tryVerify(function() { return button(page, "reviewMain").enabled }, 1000)
        // The person's own choice now: no longer marked "Suggested".
        verify(hiddenOrNotBuilt(fileRow(page, almanacFile), "reviewFileSuggested"))
        verify(!find(page, "reviewMissing").visible)
        verify(hiddenOrNotBuilt(fileRow(page, almanacFile), "reviewFileChoose"))
    }

    // ---- the decisions ----

    function test_11_use_these_files_asks_first_then_sends_once() {
        var page = openAlmanac()
        var thePane = pane(page)
        apiClient.forget()
        click(button(page, "reviewMain"))
        var sheet = thePane.confirmSheet
        verify(sheet !== null)
        tryCompare(sheet, "opened", true)
        compare(sheet.title, "Use these files for Winter Almanac?")
        compare(sheet.message, "The downloader is told to go on with them. Other copies of the same episodes that wait are let go. This cannot be undone.")
        compare(sheet.cancelText, "Not yet")
        compare(sheet.confirmText, "Use these files")
        // "Not yet" sends nothing.
        click(sheetPart(sheet, "confirmCancel"))
        tryCompare(sheet, "visible", false)
        compare(decisionCalls().length, 0)

        click(button(page, "reviewMain"))
        tryCompare(sheet, "opened", true)
        click(sheetPart(sheet, "confirmAccept"))
        tryCompare(sheet, "visible", false)
        compare(decisionCalls().length, 1)
        var call = apiClient.last("approveAcquisitionRelease")
        verify(call.ticket !== 0)
        compare(call.args[0], almanacId)
        compare(call.args[1].selectedReleaseFileIds, [thawFile, almanacFile])
        compare(call.args[1].routeLogicalId, "downloaders.torrent.default")
        compare(call.args[1].mappings.length, 2)
        // Busy on its own button; the others dead meanwhile.
        verify(button(page, "reviewMain").busy)
        verify(!button(page, "reviewFind").enabled)
        verify(!button(page, "reviewWrong").enabled)
        verify(!find(page, "reviewMore").enabled)
        verify(!waitRow(page, ironId).enabled)
        verify(!find(fileRow(page, thawFile), "reviewFileUse").enabled)
        click(button(page, "reviewFind"))
        click(button(page, "reviewMain"))
        compare(decisionCalls().length, 1)

        var answered = almanacPack()
        answered.counts = counts({ fileCount: 2, selectedFileCount: 2, selectedCoverageCount: 2 })
        apiClient.decided(almanacId, "approve", answered)
        tryCompare(button(page, "reviewMain"), "busy", false)
        verify(shown(page, "reviewFootWords"))
        compare(words(page, "reviewFootWords"), "Going ahead with 2 files for 2 episodes.")
        compare(lastWords(), "Going ahead with 2 files for 2 episodes.")
        compare(standInFrame.lastToast().detail, "Winter Almanac")
        // The client asks for the list again by itself; the download has left it: the next is chosen.
        apiClient.says({ acquisitionReviewReleases: [queue()[0]] })
        compare(page.store.chosenId, ironId)
        compare(apiClient.last("fetchAcquisitionRelease").args, [ironId])
        verify(hiddenOrNotBuilt(page, "reviewFootWords"))
    }

    function test_12_a_failed_decision_is_said_and_asks_again() {
        var page = openAlmanac()
        var thePane = pane(page)
        click(button(page, "reviewMain"))
        tryCompare(thePane.confirmSheet, "opened", true)
        click(sheetPart(thePane.confirmSheet, "confirmAccept"))
        tryCompare(thePane.confirmSheet, "visible", false)
        apiClient.answer("Release is not waiting for review.", apiClient.ticketOf("approveAcquisitionRelease"))
        tryVerify(function() { return shown(page, "reviewFootProblem") }, 1000)
        compare(words(page, "reviewFootProblem"), "Could not go ahead with it. The server said: “Release is not waiting for review”.")
        verify(!button(page, "reviewMain").busy)
        verify(button(page, "reviewMain").enabled)
        compare(lastWords(), "")
        // "Try again" asks again.
        click(find(page, "reviewFootRetry"))
        tryCompare(thePane.confirmSheet, "opened", true)
        compare(apiClient.sent("approveAcquisitionRelease"), 1)
        click(sheetPart(thePane.confirmSheet, "confirmCancel"))
        tryCompare(thePane.confirmSheet, "visible", false)
        compare(apiClient.sent("approveAcquisitionRelease"), 1)
    }

    function test_13_a_decision_that_gets_no_answer_is_given_up() {
        var page = openAlmanac()
        page.askLimit = 150
        var thePane = pane(page)
        click(button(page, "reviewMain"))
        tryCompare(thePane.confirmSheet, "opened", true)
        click(sheetPart(thePane.confirmSheet, "confirmAccept"))
        tryVerify(function() { return shown(page, "reviewFootProblem") }, 2000)
        compare(words(page, "reviewFootProblem"), "No answer came. Check whether it happened before you try again.")
        verify(!button(page, "reviewMain").busy)
    }

    function test_14_keep_waiting_asks_in_its_own_words() {
        var page = openPage()
        var thePane = pane(page)
        apiClient.forget()
        click(button(page, "reviewMain"))
        var sheet = thePane.confirmSheet
        tryCompare(sheet, "opened", true)
        compare(sheet.title, "Keep waiting for Iron Meadow?")
        // Approve lets the other waiting copies go: the question says so (V9).
        compare(sheet.message, "The download stays as it is and Elixir goes on with it. Other copies that wait for the same film are let go. This cannot be undone.")
        compare(sheet.cancelText, "Not yet")
        compare(sheet.confirmText, "Keep waiting")
        click(sheetPart(sheet, "confirmAccept"))
        tryCompare(sheet, "visible", false)
        compare(names(decisionCalls()), ["approveAcquisitionRelease"])
        compare(apiClient.last("approveAcquisitionRelease").args[0], ironId)
    }

    function test_15_find_another_copy_asks_with_its_tick() {
        var page = openAlmanac()
        var thePane = pane(page)
        apiClient.forget()
        click(button(page, "reviewFind"))
        var sheet = thePane.findSheet
        verify(sheet !== null)
        tryCompare(sheet, "opened", true)
        compare(sheet.title, "Look for another copy of Winter Almanac?")
        compare(sheetPart(sheet, "reviewFindMessage").text, "This copy is let go and Elixir looks again. What has downloaded so far stays in the downloader.")
        var also = sheetPart(sheet, "reviewFindAlso")
        compare(also.text, "Also consider copies I turned down before")
        verify(!also.checked)
        compare(sheetPart(sheet, "reviewFindCancel").text, "Keep this copy")
        compare(sheetPart(sheet, "reviewFindAccept").text, "Find another copy")
        click(sheetPart(sheet, "reviewFindCancel"))
        tryCompare(sheet, "visible", false)
        compare(decisionCalls().length, 0)

        click(button(page, "reviewFind"))
        tryCompare(sheet, "opened", true)
        click(also)
        tryCompare(also, "checked", true)
        verify(page.store.alsoTurnedDown)
        click(sheetPart(sheet, "reviewFindAccept"))
        tryCompare(sheet, "visible", false)
        compare(decisionCalls().length, 1)
        var call = apiClient.last("retryAcquisitionRelease")
        compare(call.args, [almanacId, { mode: "source_discovery", clearSuppression: true }])
        verify(button(page, "reviewFind").busy)
        verify(!button(page, "reviewMain").enabled)
        verify(!button(page, "reviewWrong").enabled)
        apiClient.decided(almanacId, "retry", almanacPack())
        tryCompare(button(page, "reviewFind"), "busy", false)
        compare(words(page, "reviewFootWords"), "This copy was let go. Elixir is looking for another.")
        compare(lastWords(), "This copy was let go. Elixir is looking for another.")
        apiClient.says({ acquisitionReviewReleases: [queue()[0]] })
        compare(page.store.chosenId, ironId)
    }

    function test_16_a_failed_find_asks_again() {
        var page = openAlmanac()
        var thePane = pane(page)
        click(button(page, "reviewFind"))
        tryCompare(thePane.findSheet, "opened", true)
        click(sheetPart(thePane.findSheet, "reviewFindAccept"))
        tryCompare(thePane.findSheet, "visible", false)
        apiClient.answer("No other copy could be searched for.", apiClient.ticketOf("retryAcquisitionRelease"))
        tryVerify(function() { return shown(page, "reviewFootProblem") }, 1000)
        compare(words(page, "reviewFootProblem"), "Could not look for another copy. The server said: “No other copy could be searched for”.")
        click(find(page, "reviewFootRetry"))
        tryCompare(thePane.findSheet, "opened", true)
        compare(apiClient.sent("retryAcquisitionRelease"), 1)
        click(sheetPart(thePane.findSheet, "reviewFindCancel"))
        tryCompare(thePane.findSheet, "visible", false)
    }

    // ---- the wrong-download sheet ----

    function test_17_the_wrong_download_sheet() {
        var page = openAlmanac()
        var thePane = pane(page)
        verify(thePane.wrongSheet === null)                    // built when first asked for
        apiClient.forget()
        click(button(page, "reviewWrong"))
        var sheet = thePane.wrongSheet
        verify(sheet !== null)
        tryCompare(sheet, "opened", true)
        compare(sheet.title, "This is the wrong download?")
        compare(sheet.subtitle, "Winter Almanac  ·  Winter.Almanac.September.1080p.WEB.x264-STANDIN")
        var reason = sheetPart(sheet, "wrongReason")
        compare(reason.labels, ["It is a different show or film", "It is the wrong episode", "The quality is not what I want", "Something else"])
        compare(reason.shown, "Choose…")
        compare(sheetPart(sheet, "wrongNote").label, "Note, if you like")
        compare(sheetPart(sheet, "wrongNote").placeholder, "For example, it is the German version")
        compare(sheetPart(sheet, "wrongMessage").text, "Elixir lets this copy go and keeps looking. What has downloaded is not deleted from the downloader.")
        compare(findAll(sheet.contentItem, "checkLabel").length, 0)   // no tick: the server has no such choice
        compare(sheetPart(sheet, "wrongKeep").text, "Keep it")
        var send = sheetPart(sheet, "wrongSend")
        compare(send.text, "It is wrong")
        // A reason is needed; the note is not.
        verify(!send.enabled)
        click(send)
        compare(decisionCalls().length, 0)
        reason.picked("It is the wrong episode")
        compare(reason.shown, "It is the wrong episode")
        verify(send.enabled)
        // "Keep it" sends nothing, and the reason is kept for this download.
        click(sheetPart(sheet, "wrongKeep"))
        tryCompare(sheet, "visible", false)
        compare(decisionCalls().length, 0)
        click(button(page, "reviewWrong"))
        tryCompare(sheet, "opened", true)
        compare(sheetPart(sheet, "wrongReason").shown, "It is the wrong episode")
        var note = sheetPart(sheet, "wrongNote")
        click(note)
        keyClick(Qt.Key_G); keyClick(Qt.Key_E); keyClick(Qt.Key_R)
        tryCompare(page.store, "wrongNote", "ger")

        click(send)
        compare(decisionCalls().length, 1)
        compare(apiClient.last("rejectAcquisitionRelease").args, [almanacId,
            { reason: "It is the wrong episode", note: "ger", targetPolicy: "pending" }])
        verify(send.busy)
        verify(sheet.busy)
        // It cannot be closed while its request is out.
        verify(!sheetPart(sheet, "wrongKeep").enabled)
        verify(!sheetPart(sheet, "sheetClose").enabled)
        keyClick(Qt.Key_Escape)
        wait(50)
        verify(sheet.opened)
        verify(button(page, "reviewWrong").busy)
        verify(!button(page, "reviewMain").enabled)
        verify(!button(page, "reviewFind").enabled)
        // A failure is said inside it, and it can be closed again.
        apiClient.answer("Release cannot be rejected now.", apiClient.ticketOf("rejectAcquisitionRelease"))
        tryVerify(function() { return sheetPart(sheet, "wrongProblem").visible }, 1000)
        compare(sheetPart(sheet, "wrongProblem").text, "Could not mark it as the wrong download. The server said: “Release cannot be rejected now”.")
        verify(sheet.opened)
        verify(sheetPart(sheet, "wrongKeep").enabled)
        verify(hiddenOrNotBuilt(page, "reviewFootProblem"))   // said in the sheet, not under it
        // Sent again, and answered: the sheet closes and the words are said.
        click(send)
        compare(apiClient.sent("rejectAcquisitionRelease"), 2)
        apiClient.decided(almanacId, "reject", almanacPack())
        tryCompare(sheet, "visible", false)
        compare(words(page, "reviewFootWords"), "Marked as the wrong download. Elixir keeps looking.")
        compare(lastWords(), "Marked as the wrong download. Elixir keeps looking.")
    }

    // ---- the "…" menu ----

    function test_18_the_menu_entries_by_what_applies() {
        var page = openPage()
        var more = find(page, "reviewMore")
        compare(more.items.map(function(one) { return one.text }),
                ["Look inside the download again", "Try this download again", "Check again"])
        var detail = ironDetail()
        detail.imports = [{ run: { state: "blocked", routeLogicalId: "downloaders.torrent.default", retryCount: 0 } }]
        detail.animeVerification = { fileHashes: [{}], matchAttempts: [], mismatches: [] }
        verify(page.store.loadDetail())
        apiClient.releaseArrives(detail)
        compare(find(page, "reviewMore").items.map(function(one) { return one.text }),
                ["Look inside the download again", "Try this download again", "Try adding it to the library again",
                 "Check the files again", "Check again"])
        var bare = ironDetail()
        bare.files = []
        verify(page.store.loadDetail())
        apiClient.releaseArrives(bare)
        compare(find(page, "reviewMore").items.map(function(one) { return one.text }), ["Try this download again", "Check again"])
    }

    function test_19_a_menu_entry_sends_once_and_try_again_sends_again() {
        var page = openPage()
        apiClient.forget()
        var more = find(page, "reviewMore")
        more.picked("same_release")
        compare(names(decisionCalls()), ["retryAcquisitionRelease"])
        compare(apiClient.last("retryAcquisitionRelease").args, [ironId, { mode: "same_release", clearSuppression: false }])
        tryVerify(function() { return shown(page, "reviewMoreBusy") }, 1000)
        verify(!button(page, "reviewMain").enabled)
        verify(!button(page, "reviewFind").enabled)
        more.picked("same_release")                           // one at a time
        compare(decisionCalls().length, 1)
        apiClient.answer("Release is busy.", apiClient.ticketOf("retryAcquisitionRelease"))
        tryVerify(function() { return shown(page, "reviewFootProblem") }, 1000)
        compare(words(page, "reviewFootProblem"), "Could not try this download again. The server said: “Release is busy”.")
        click(find(page, "reviewFootRetry"))
        compare(apiClient.sent("retryAcquisitionRelease"), 2)  // safe to send again: no question
        apiClient.decided(ironId, "retry", ironDetail())
        tryCompare(pane(page).menuAsk, "busy", false)
        compare(words(page, "reviewFootWords"), "Elixir is trying this download again.")
        compare(lastWords(), "Elixir is trying this download again.")
        // Still waiting: it stays chosen.
        apiClient.says({ acquisitionReviewReleases: queue() })
        compare(page.store.chosenId, ironId)
        // "Check again" asks for the detail once more.
        apiClient.forget()
        more.picked("check")
        compare(names(apiClient.calls), ["fetchAcquisitionRelease"])
        more.picked("check")
        compare(apiClient.calls.length, 1)
        apiClient.answer("Release not found.", apiClient.ticketOf("fetchAcquisitionRelease"))
        tryVerify(function() { return shown(page, "reviewFootProblem") }, 1000)
        compare(words(page, "reviewFootProblem"), "Could not load this download. The server said: “Release not found”.")
        compare(words(page, "reviewTitle"), "Iron Meadow")    // what was shown stays
        click(find(page, "reviewFootRetry"))
        compare(apiClient.sent("fetchAcquisitionRelease"), 2)
    }

    // ---- no files listed yet ----

    function test_20_look_inside_when_no_files_are_listed() {
        var bare = almanacDetail()
        bare.files = []
        var page = openAlmanac(bare)
        verify(shown(page, "reviewNoFiles"))
        compare(words(page, "reviewNoFiles"), "Elixir has not looked inside this download yet.")
        verify(hiddenOrNotBuilt(page, "reviewFileRow"))
        compare(find(page, "reviewFilesHeader").detail, "")
        // The main button is still offered.
        compare(button(page, "reviewMain").text, "Use this download")
        verify(button(page, "reviewMain").enabled)
        apiClient.forget()
        var look = find(page, "reviewLookInside")
        compare(look.text, "Look inside")
        press(page, look)
        compare(names(decisionCalls()), ["inspectAcquisitionRelease"])
        compare(apiClient.last("inspectAcquisitionRelease").args[0], almanacId)
        verify(look.busy)
        verify(!button(page, "reviewMain").enabled)
        apiClient.answer("The downloader did not answer.", apiClient.ticketOf("inspectAcquisitionRelease"))
        tryVerify(function() { return shown(page, "reviewLookProblem") }, 1000)
        compare(words(page, "reviewLookProblem"), "Could not look inside this download. The server said: “The downloader did not answer”.")
        click(find(page, "reviewLookAgain"))
        compare(apiClient.sent("inspectAcquisitionRelease"), 2)
        apiClient.decided(almanacId, "inspect", almanacPack())
        tryCompare(look, "busy", false)
        compare(words(page, "reviewFootWords"), "Elixir looked inside this download. Its files are listed here.")   // the answer lists them
        compare(lastWords(), "Looking inside the download")
        // The files it found are shown, with the server's suggestions.
        tryVerify(function() { return fileRow(page, thawFile) !== null }, 1000)
        verify(hiddenOrNotBuilt(page, "reviewNoFiles"))
    }

    // ---- technical details ----

    function test_21_technical_details_fold_and_close_again_for_another() {
        var page = openPage()
        compare(findAll(page, "reviewTechnicalLine").length, 0)
        press(page, find(page, "reviewTechnicalToggle"))
        tryVerify(function() { return findAll(page, "reviewTechnicalLine").length > 0 }, 1000)
        var lines = findAll(page, "reviewTechnicalLine")
        verify(waitForPolish(testWindow))
        verify(lines[0].visible)
        verify(lines[0].mapToItem(page, 0, 0).y > find(page, "reviewTechnicalToggle").mapToItem(page, 0, 0).y + 40)
        compare(lines[0].label, "Found as")
        compare(lines[0].value, "Iron.Meadow.2017.1080p.WEB.x264-STANDIN")
        compare(lines.length, page.store.technical.length)
        press(page, find(page, "reviewTechnicalToggle"))
        tryVerify(function() { return findAll(page, "reviewTechnicalLine").length === 0 }, 1000)
        press(page, find(page, "reviewTechnicalToggle"))
        tryVerify(function() { return findAll(page, "reviewTechnicalLine").length > 0 }, 1000)
        // Another download: folded again, and coming back too.
        click(waitRow(page, almanacId))
        apiClient.releaseArrives(almanacPack())
        compare(findAll(page, "reviewTechnicalLine").length, 0)
        click(waitRow(page, ironId))
        compare(findAll(page, "reviewTechnicalLine").length, 0)
    }

    // ---- the page's states ----

    function test_22_nothing_waits() {
        var page = makePage()
        apiClient.reviewsArrive([])
        waitForRendering(page)
        verify(shown(page, "reviewEmpty"))
        compare(words(page, "reviewEmpty"), "Nothing is waiting for you.")
        compare(words(page, "reviewEmptyDetail"), "When Elixir cannot tell what a download is, or one stops, it waits here for you.")
        verify(!find(page, "reviewListScroll").visible)
        verify(!pane(page).visible)
        compare(apiClient.sent("fetchAcquisitionRelease"), 0)
    }

    function test_23_the_list_loading_and_failing() {
        var page = makePage()
        tryVerify(function() { return shown(find(page, "reviewList"), "loadNoticeLoading") }, 1000)
        compare(find(find(page, "reviewList"), "loadNoticeLoading").text, "Loading…")
        verify(hiddenOrNotBuilt(page, "reviewEmpty"))
        apiClient.answer("Release state is not valid.", apiClient.ticketOf("fetchAcquisitionReleases"))
        tryVerify(function() { return shown(find(page, "reviewList"), "loadNoticeFailed") }, 1000)
        compare(find(find(page, "reviewList"), "loadNoticeFailed").text,
                "Could not load the downloads waiting for you. The server said: “Release state is not valid”.")
        click(find(find(page, "reviewList"), "loadNoticeAgain"))
        compare(apiClient.sent("fetchAcquisitionReleases"), 2)
        apiClient.reviewsArrive(queue())
        tryVerify(function() { return hiddenOrNotBuilt(find(page, "reviewList"), "loadNoticeFailed") }, 1000)
        compare(page.store.count, 2)
    }

    function test_24_the_pane_loading_and_failing() {
        var page = makePage()
        apiClient.reviewsArrive(queue())
        tryVerify(function() { return shown(pane(page), "loadNoticeLoading") }, 1000)
        compare(find(pane(page), "loadNoticeLoading").text, "Loading this download…")
        apiClient.answer("Release not found.", apiClient.ticketOf("fetchAcquisitionRelease"))
        tryVerify(function() { return shown(pane(page), "loadNoticeFailed") }, 1000)
        compare(find(pane(page), "loadNoticeFailed").text, "Could not load this download. The server said: “Release not found”.")
        verify(!find(page, "reviewFoot").visible)
        click(find(pane(page), "loadNoticeAgain"))
        compare(apiClient.sent("fetchAcquisitionRelease"), 2)
        apiClient.releaseArrives(ironDetail())
        tryVerify(function() { return find(page, "reviewFoot").visible }, 1000)
        verify(hiddenOrNotBuilt(pane(page), "loadNoticeFailed"))
    }

    function test_25_a_download_no_longer_waiting() {
        var page = openPage()
        // It leaves the list by itself.
        apiClient.says({ acquisitionReviewReleases: [queue()[1]] })
        waitForRendering(page)
        verify(shown(page, "reviewGone"))
        compare(words(page, "reviewGone"), "This download is no longer waiting.")
        compare(words(page, "reviewTitle"), "Iron Meadow")
        verify(!button(page, "reviewMain").enabled)
        verify(!button(page, "reviewFind").enabled)
        verify(!button(page, "reviewWrong").enabled)
        // Only "Check again" is left in "…".
        compare(find(page, "reviewMore").items.map(function(one) { return one.text }), ["Check again"])
        verify(hiddenOrNotBuilt(page, "reviewWhySection"))     // the gone words stand in its place
        var back = find(page, "reviewGoneBack")
        compare(back.text, "Back to the list")
        apiClient.forget()
        verify(waitForPolish(testWindow))
        // Under the title, not over it.
        verify(back.mapToItem(page, 0, 0).y > find(page, "reviewWhat").mapToItem(page, 0, 0).y + 20)
        click(back)
        compare(page.store.chosenId, almanacId)
        compare(names(apiClient.calls), ["fetchAcquisitionRelease"])
        verify(hiddenOrNotBuilt(page, "reviewGone"))
    }

    // ---- when the page asks ----

    function test_26_nothing_is_asked_while_hidden() {
        var page = openPage()
        var stack = page.stackView
        stack.push(overComponent, {}, StackView.Immediate)
        verify(!page.visible)
        apiClient.forget()
        apiClient.says({ acquisitionReviewReleases: queue() })
        apiClient.says({ acquisitionReviewReleases: [queue()[1]] })
        page.store.loadList()
        page.store.loadDetail()
        compare(apiClient.calls.length, 0)
        stack.pop(StackView.Immediate)
        verify(page.visible)
        // Shown again: the list once, and the detail asked for while hidden, once, for the
        // download it was asked for.
        compare(names(apiClient.calls), ["fetchAcquisitionReleases", "fetchAcquisitionRelease"])
        compare(apiClient.last("fetchAcquisitionRelease").args, [ironId])
    }

    function test_27_nothing_is_asked_because_a_signal_fired() {
        var page = openPage()
        apiClient.forget()
        for (var i = 0; i < 3; ++i) {
            apiClient.says({ acquisitionReviewReleases: queue() })
            apiClient.says({ mediaAcquisitionItems: [] })
            apiClient.setDetail(ironDetail())
        }
        waitForRendering(page)
        compare(apiClient.calls.length, 0)
    }

    // ---- the narrow window ----

    function test_28_the_narrow_window() {
        var page = makePage()
        apiClient.reviewsArrive(queue())
        apiClient.releaseArrives(ironDetail())
        page.stackView.width = 640
        waitForRendering(page)
        verify(page.narrow)
        verify(find(page, "reviewListScroll").visible)
        verify(!pane(page).visible)
        // A press shows the chosen one over the list, with the way back.
        click(waitRow(page, almanacId))
        compare(page.store.chosenId, almanacId)
        verify(pane(page).visible)
        verify(!find(page, "reviewListScroll").visible)
        apiClient.releaseArrives(almanacPack())
        waitForRendering(page)
        verify(button(page, "reviewMain").visible)
        verify(button(page, "reviewMain").mapToItem(page, 0, 0).x + button(page, "reviewMain").width <= page.width)
        var back = find(page, "reviewBackToList")
        verify(back !== null && back.visible)
        click(back)
        verify(find(page, "reviewListScroll").visible)
        verify(!pane(page).visible)
        // Wide again: both.
        page.stackView.width = host.width
        waitForRendering(page)
        verify(!page.narrow)
        verify(find(page, "reviewListScroll").visible)
        verify(pane(page).visible)
    }

    function test_29_a_named_download_in_a_narrow_window_is_shown_at_once() {
        var page = makePage({ releaseId: almanacId })
        apiClient.reviewsArrive(queue())
        page.stackView.width = 640
        apiClient.releaseArrives(almanacPack())
        waitForRendering(page)
        verify(pane(page).visible)
        verify(!find(page, "reviewListScroll").visible)
    }

    // ---- built only when shown ----

    function test_30_parts_are_built_only_when_shown() {
        var page = openAlmanac()
        var thePane = pane(page)
        verify(thePane.confirmSheet === null)
        verify(thePane.findSheet === null)
        verify(thePane.wrongSheet === null)
        compare(find(page, "reviewWhyBar"), null)
        compare(find(page, "reviewFileRefused"), null)
        compare(find(page, "reviewAddRing"), null)
        compare(find(page, "reviewAddPicker"), null)
        compare(find(page, "reviewTechnicalLine"), null)
        compare(find(page, "reviewGone"), null)
        compare(find(page, "reviewLookProblem"), null)
        compare(find(page, "reviewMoreBusy"), null)
        compare(find(page, "reviewBackToList"), null)
        compare(find(fileRow(page, thawFile), "reviewFileUnsure"), null)
        compare(find(fileRow(page, thawFile), "reviewFileSuggested"), null)
    }

    function test_31_a_long_list_of_files_is_built_ten_at_a_time() {
        var pack = almanacPack()
        var files = []
        for (var i = 0; i < 25; ++i) {
            var one = JSON.parse(JSON.stringify(pack.files[0]))
            one.releaseFileId = "file-" + i
            one.basename = "Winter.Almanac.Extra." + i + ".mkv"
            files.push(one)
        }
        pack.files = files
        var page = makePage({ releaseId: almanacId })
        apiClient.reviewsArrive(queue())
        apiClient.releaseArrives(pack)
        compare(page.store.files.count, 25)
        // The first ten at once; the rest on the frames after.
        compare(findAll(page, "reviewFileRow").length, 10)
        tryVerify(function() { return findAll(page, "reviewFileRow").length === 25 }, 2000)
    }

    function test_32_how_it_downloads_only_when_there_is_a_choice() {
        // The server allows torrent only for the sample, although the copy could come either way.
        var page = openPage(ironDetail())
        compare(find(page, "reviewWayPicker"), null)
        verify(page.store.loadDetail())
        apiClient.releaseArrives(bothWays(ironDetail()))
        tryVerify(function() { return shown(page, "reviewWayPicker") }, 1000)
    }

    // ---- a question belongs to its download (V6) ----

    function test_33_a_question_closes_when_another_download_is_chosen() {
        var page = openAlmanac()
        var thePane = pane(page)
        apiClient.forget()
        // The confirm question.
        click(button(page, "reviewMain"))
        tryCompare(thePane.confirmSheet, "opened", true)
        page.store.choose(ironId)                             // the store chose another, as a list can make it
        tryCompare(thePane.confirmSheet, "visible", false)
        verify(thePane.confirmSheet.whenAccepted === null)
        apiClient.releaseArrives(ironDetail())
        verify(page.store.canDecide)
        // An answer to it would be for the download it named, not the one chosen now.
        verify(!thePane.sendMain(almanacId))
        compare(decisionCalls().length, 0)

        // The find question.
        page.store.choose(almanacId)
        apiClient.releaseArrives(almanacPack())
        click(button(page, "reviewFind"))
        tryCompare(thePane.findSheet, "opened", true)
        compare(thePane.findSheet.title, "Look for another copy of Winter Almanac?")
        page.store.choose(ironId)
        tryCompare(thePane.findSheet, "visible", false)
        apiClient.releaseArrives(ironDetail())
        verify(!thePane.sendFind(almanacId, false))
        compare(decisionCalls().length, 0)

        // The wrong-download sheet: Winter Almanac's reason and note never go to Iron Meadow.
        page.store.choose(almanacId)
        apiClient.releaseArrives(almanacPack())
        click(button(page, "reviewWrong"))
        tryCompare(thePane.wrongSheet, "opened", true)
        sheetPart(thePane.wrongSheet, "wrongReason").picked("It is the wrong episode")
        page.store.choose(ironId)
        tryCompare(thePane.wrongSheet, "visible", false)
        apiClient.releaseArrives(ironDetail())
        verify(!thePane.wrongSheet.send())
        compare(decisionCalls().length, 0)
        compare(page.store.wrongReason, "")

        // Iron Meadow has a reason of its own now: the sheet opened for Winter Almanac still
        // sends nothing for it, because the sheet belongs to the download it was opened for.
        page.store.setWrong("It is the wrong episode", "")
        compare(page.store.wrongReason, "It is the wrong episode")
        verify(!thePane.wrongSheet.send())
        compare(decisionCalls().length, 0)
        // Opened for Iron Meadow, it sends for Iron Meadow.
        click(button(page, "reviewWrong"))
        tryCompare(thePane.wrongSheet, "opened", true)
        verify(thePane.wrongSheet.send())
        compare(apiClient.last("rejectAcquisitionRelease").args[0], ironId)
    }

    // ---- the keyboard in a narrow window (V7) ----

    function test_34_up_and_down_in_a_narrow_window_only_move_the_lit_row() {
        var page = makePage()
        apiClient.reviewsArrive(queue())
        apiClient.releaseArrives(ironDetail())
        page.stackView.width = 640
        waitForRendering(page)
        verify(page.narrow)
        var iron = waitRow(page, ironId)
        iron.forceActiveFocus()
        keyClick(Qt.Key_Down)
        compare(page.store.chosenId, almanacId)
        // The list stays, and the keyboard is on the next row.
        verify(find(page, "reviewListScroll").visible)
        verify(!pane(page).visible)
        tryVerify(function() { return waitRow(page, almanacId).activeFocus }, 1000)
        keyClick(Qt.Key_Up)
        compare(page.store.chosenId, ironId)
        verify(!pane(page).visible)
        tryVerify(function() { return waitRow(page, ironId).activeFocus }, 1000)
        // Return opens the pane, and the keyboard goes with it.
        keyClick(Qt.Key_Return)
        tryVerify(function() { return pane(page).visible }, 1000)
        verify(!find(page, "reviewListScroll").visible)
        tryVerify(function() { return testWindow.activeFocusItem !== null && isInside(pane(page), testWindow.activeFocusItem) }, 1000)
        // Back to the list from the keyboard: the chosen row has it again.
        compare(testWindow.activeFocusItem.objectName, "reviewBackToList")
        keyClick(Qt.Key_Return)
        tryVerify(function() { return find(page, "reviewListScroll").visible }, 1000)
        tryVerify(function() { return waitRow(page, ironId).activeFocus }, 1000)
    }

    // ---- a detail that no longer waits (V8, V53) ----

    function test_35_a_detail_that_says_it_no_longer_waits() {
        var page = openPage()
        var detail = ironDetail()
        detail.release.state = "cancelled"
        verify(page.store.loadDetail())
        apiClient.releaseArrives(detail)
        waitForRendering(page)
        verify(page.store.notWaiting)
        verify(shown(page, "reviewGone"))
        compare(words(page, "reviewGone"), "This download is no longer waiting.")
        verify(hiddenOrNotBuilt(page, "reviewWhySection"))     // in place of the reason
        verify(hiddenOrNotBuilt(page, "reviewGoneBack"))       // the list is beside it
        verify(!button(page, "reviewMain").enabled)
        verify(!button(page, "reviewFind").enabled)
        verify(!button(page, "reviewWrong").enabled)
        verify(hiddenOrNotBuilt(page, "reviewMissing"))
        compare(find(page, "reviewMore").items.map(function(one) { return one.text }), ["Check again"])
        apiClient.forget()
        find(page, "reviewMore").picked("same_release")
        compare(apiClient.calls.length, 0)
        find(page, "reviewMore").picked("check")
        compare(names(apiClient.calls), ["fetchAcquisitionRelease"])
        apiClient.releaseArrives(detail)
        // In a narrow window, the way back to the list.
        page.stackView.width = 640
        click(waitRow(page, ironId))
        waitForRendering(page)
        verify(pane(page).visible)
        verify(shown(page, "reviewGoneBack"))
        click(find(page, "reviewGoneBack"))
        tryVerify(function() { return find(page, "reviewListScroll").visible }, 1000)
    }

    // ---- "Check again" locks the decisions (V10) ----

    function test_36_check_again_locks_the_decisions_until_it_answers() {
        var page = openAlmanac()
        var thePane = pane(page)
        verify(button(page, "reviewMain").enabled)
        find(page, "reviewMore").picked("check")
        verify(page.store.detailLoading)
        waitForRendering(page)
        verify(!button(page, "reviewMain").enabled)
        verify(!button(page, "reviewFind").enabled)
        verify(!button(page, "reviewWrong").enabled)
        verify(!find(fileRow(page, thawFile), "reviewFileUse").enabled)
        verify(!find(fileRow(page, thawFile), "reviewFilePicker").enabled)
        verify(!thePane.pressMain())
        verify(!thePane.pressFind())
        compare(thePane.confirmSheet, null)
        compare(decisionCalls().length, 0)
        apiClient.releaseArrives(almanacPack())
        tryVerify(function() { return button(page, "reviewMain").enabled }, 1000)
        verify(find(fileRow(page, thawFile), "reviewFileUse").enabled)
    }

    // ---- the foot at every width (V11) ----

    function rectIn(item, root) {
        var at = item.mapToItem(root, 0, 0)
        return { x: at.x, y: at.y, w: item.width, h: item.height, name: item.objectName }
    }
    function overlaps(a, b) {
        return a.x < b.x + b.w - 0.5 && b.x < a.x + a.w - 0.5 && a.y < b.y + b.h - 0.5 && b.y < a.y + a.h - 0.5
    }
    function checkFoot(page, wordsName, width) {
        var foot = find(page, "reviewFoot")
        var parts = [button(page, "reviewWrong"), find(page, "reviewMore"), button(page, "reviewFind"), button(page, "reviewMain"),
                     find(page, wordsName)]
        if (shown(page, "reviewFootRetry")) parts.push(find(page, "reviewFootRetry"))
        var rects = parts.map(function(one) { verify(one !== null && one.visible, "at " + width); return rectIn(one, foot) })
        var column = find(page, "reviewSections")
        for (var i = 0; i < rects.length; ++i) {
            verify(rects[i].w > 0, rects[i].name + " has no room at " + width)
            verify(rects[i].x >= 16 - 0.5 && rects[i].x + rects[i].w <= 16 + column.width + 0.5, rects[i].name + " out of the foot at " + width)
            verify(rects[i].y >= 0 && rects[i].y + rects[i].h <= foot.height + 0.5, rects[i].name + " out of the foot at " + width)
            for (var j = i + 1; j < rects.length; ++j) {
                verify(!overlaps(rects[i], rects[j]), rects[i].name + " overlaps " + rects[j].name + " at " + width)
            }
        }
        verify(!find(page, wordsName).truncated, wordsName + " cut short at " + width)
        // The pane's scroll ends where the foot begins.
        var flick = find(page, "reviewPaneScroll")
        verify(flick.mapToItem(page, 0, 0).y + flick.height <= foot.mapToItem(page, 0, 0).y + 0.5)
    }
    function test_37_nothing_in_the_foot_overlaps_at_any_width() {
        var widths = [560, 760, 1180]
        for (var w = 0; w < widths.length; ++w) {
            apiClient.forget()
            var page = openAlmanac()
            page.stackView.width = widths[w]
            page.stackView.height = 700
            verify(waitForPolish(testWindow))
            waitForRendering(page)
            // What is missing, beside or above the buttons.
            page.store.setUse(thawFile, false)
            page.store.setUse(almanacFile, false)
            page.store.setUse(almanacFile, true)
            if (page.narrow) page.paneOver = true
            verify(waitForPolish(testWindow))
            waitForRendering(page)
            compare(words(page, "reviewMissing"), "Choose what the second file is, or untick it.")
            checkFoot(page, "reviewMissing", widths[w])
            // The longest failure, with its "Try again".
            page.store.setTarget(almanacFile, octoberTarget)
            tryVerify(function() { return button(page, "reviewMain").enabled }, 1000)
            approveAlmanac(page)
            apiClient.answer("Release is not waiting for review.", apiClient.ticketOf("approveAcquisitionRelease"))
            tryVerify(function() { return shown(page, "reviewFootProblem") }, 1000)
            verify(waitForPolish(testWindow))
            waitForRendering(page)
            checkFoot(page, "reviewFootProblem", widths[w])
            page.stackView.destroy()
            wait(0)
        }
    }

    // ---- a file given to several episodes (V12, V42) ----

    function test_38_a_file_given_to_two_episodes_says_so_and_one_can_be_taken_away() {
        var page = openAlmanac()
        page.store.setFile(thawTarget, almanacFile)
        waitForRendering(page)
        var october = fileRow(page, almanacFile)
        tryCompare(find(october, "reviewFileMore"), "text", "+1 more episode")
        verify(find(october, "reviewFileMore").visible)
        verify(hiddenOrNotBuilt(fileRow(page, thawFile), "reviewFileMore"))
        // An episode that has a file keeps a small picker: "No file", then the other files.
        var change = find(addRow(page, octoberTarget), "reviewAddChange")
        verify(change !== null && change.visible)
        compare(change.labels, ["No file", "Winter.Almanac.S01E09.1080p.WEB.x264-GRP.mkv"])
        change.picked("")
        compare(page.store.adds.get(page.store.adds.indexOfKey(octoberTarget)).fileId, "")
        // The file keeps its other episode.
        compare(page.store.adds.get(page.store.adds.indexOfKey(thawTarget)).fileId, almanacFile)
        tryVerify(function() { return hiddenOrNotBuilt(fileRow(page, almanacFile), "reviewFileMore") }, 1000)
        compare(find(addRow(page, octoberTarget), "reviewAddFile").text, "No file chosen")
        compare(decisionCalls().length, 0)
    }

    // ---- decided just now (V36) ----

    function test_39_what_was_decided_can_be_seen_again_read_only() {
        var page = openAlmanac()
        approveAlmanac(page)
        apiClient.decided(almanacId, "approve", answeredPack())
        apiClient.says({ acquisitionReviewReleases: [queue()[0]] })
        compare(page.store.chosenId, ironId)
        apiClient.releaseArrives(ironDetail())
        waitForRendering(page)
        compare(find(page, "reviewDecidedHeader").title, "Decided just now")
        var row = decidedRow(page, almanacId)
        verify(row !== null && row.visible)
        compare(find(row, "reviewWaitTitle").text, "Winter Almanac")
        verify(hiddenOrNotBuilt(row, "reviewWaitWhy"))         // quiet: no orange
        verify(find(row, "reviewWaitTitle").mapToItem(page, 0, 0).y > waitRow(page, ironId).mapToItem(page, 0, 0).y)
        apiClient.forget()
        click(row)
        compare(page.store.chosenId, almanacId)
        verify(page.store.chosenDecided)
        waitForRendering(page)
        verify(row.selected)
        compare(words(page, "reviewDecidedWords"), "Going ahead with 2 files for 2 episodes.")
        verify(hiddenOrNotBuilt(page, "reviewWhySection"))
        verify(fileRow(page, thawFile) !== null)
        verify(!find(fileRow(page, thawFile), "reviewFileUse").enabled)
        verify(!find(fileRow(page, thawFile), "reviewFilePicker").enabled)
        verify(addRow(page, thawTarget) !== null)
        verify(find(page, "reviewFoot").visible)
        compare(words(page, "reviewFootWords"), "Going ahead with 2 files for 2 episodes.")
        verify(hiddenOrNotBuilt(page, "reviewMain"))
        verify(hiddenOrNotBuilt(page, "reviewFind"))
        verify(hiddenOrNotBuilt(page, "reviewWrong"))
        verify(hiddenOrNotBuilt(page, "reviewMore"))
        press(page, find(page, "reviewTechnicalToggle"))
        tryVerify(function() { return findAll(page, "reviewTechnicalLine").length > 0 }, 1000)
        compare(apiClient.calls.length, 0)
    }

    function test_40_nothing_waits_but_some_were_decided() {
        var page = makePage({ releaseId: almanacId })
        apiClient.reviewsArrive([queue()[1]])
        apiClient.releaseArrives(almanacPack())
        waitForRendering(page)
        approveAlmanac(page)
        apiClient.decided(almanacId, "approve", answeredPack())
        apiClient.says({ acquisitionReviewReleases: [] })
        compare(page.store.chosenId, "")
        waitForRendering(page)
        verify(hiddenOrNotBuilt(page, "reviewEmpty"))           // not the page's own empty state
        verify(shown(page, "reviewListEmpty"))
        compare(words(page, "reviewListEmpty"), "Nothing is waiting for you.")
        var row = decidedRow(page, almanacId)
        verify(row !== null && row.visible)
        verify(waitForPolish(testWindow))
        verify(find(page, "reviewListEmpty").mapToItem(page, 0, 0).y < row.mapToItem(page, 0, 0).y)
    }

    // ---- the opener's download in a long list (V44) ----

    function test_41_the_opener_s_download_is_scrolled_into_view() {
        var list = []
        for (var i = 0; i < 30; ++i) {
            var one = JSON.parse(JSON.stringify(queue()[1]))
            one.release.releaseId = "wait-" + i
            one.release.title = "Show " + i
            list.push(one)
        }
        var page = makePage({ releaseId: "wait-20" })
        apiClient.reviewsArrive(list)
        waitForRendering(page)
        var scroll = find(page, "reviewListScroll")
        verify(scroll.contentHeight > scroll.height)
        tryVerify(function() {
            var row = waitRow(page, "wait-20")
            if (row === null) return false
            var y = row.mapToItem(scroll, 0, 0).y
            return row.selected && y >= 0 && y + row.height <= scroll.height
        }, 2000)
    }

    // ---- "Look inside" says to check again (V46) ----

    function test_42_after_look_inside_the_pane_says_to_check_again() {
        var bare = almanacDetail()
        bare.files = []
        var page = openAlmanac(bare)
        press(page, find(page, "reviewLookInside"))
        apiClient.decided(almanacId, "inspect", bare)
        waitForRendering(page)
        compare(words(page, "reviewNoFiles"), "Elixir is looking inside this download. Press “Check again” in a moment to see its files.")
        // Said once, where the files will show: not again in the foot, and the toast is short.
        verify(hiddenOrNotBuilt(page, "reviewFootWords"))
        compare(lastWords(), "Looking inside the download")
        compare(standInFrame.lastToast().detail, "Winter Almanac")
        // Coming back to it later says it once too.
        click(waitRow(page, ironId))
        apiClient.releaseArrives(ironDetail())
        click(waitRow(page, almanacId))
        apiClient.releaseArrives(bare)
        waitForRendering(page)
        verify(shown(page, "reviewNoFiles"))
        compare(words(page, "reviewNoFiles"), "Elixir is looking inside this download. Press “Check again” in a moment to see its files.")
        verify(hiddenOrNotBuilt(page, "reviewFootWords"))
        verify(hiddenOrNotBuilt(page, "reviewLookInside"))
        var check = find(page, "reviewLookCheck")
        verify(check !== null && check.visible)
        compare(check.text, "Check again")
        apiClient.forget()
        press(page, check)
        compare(names(apiClient.calls), ["fetchAcquisitionRelease"])
        verify(check.busy)
        apiClient.releaseArrives(almanacPack())
        tryVerify(function() { return fileRow(page, thawFile) !== null }, 1000)
        // The files have come: nothing more is said of looking inside, here or in the foot.
        waitForRendering(page)
        verify(hiddenOrNotBuilt(page, "reviewNoFiles"))
        verify(hiddenOrNotBuilt(page, "reviewFootWords"))
    }

    // The server's placeholder for the copy stays a file row as it is, but "Look inside" is
    // not done until a real file is listed: the pane says so under it, with "Check again".
    function test_57_look_inside_with_only_the_server_s_placeholder() {
        var page = openAlmanac(almanacDetail())
        verify(fileRow(page, almanacFile) !== null)
        verify(hiddenOrNotBuilt(page, "reviewNoFiles"))
        verify(hiddenOrNotBuilt(page, "reviewLookInside"))
        compare(button(page, "reviewMain").text, "Use this file")
        var more = find(page, "reviewMore")
        compare(more.items[0].text, "Look inside the download")
        apiClient.forget()
        more.picked("inspect")
        compare(names(decisionCalls()), ["inspectAcquisitionRelease"])
        apiClient.decided(almanacId, "inspect", almanacDetail())
        tryCompare(pane(page).menuAsk, "busy", false)
        waitForRendering(page)
        verify(fileRow(page, almanacFile) !== null)
        verify(shown(page, "reviewNoFiles"))
        compare(words(page, "reviewNoFiles"), "Elixir is looking inside this download. Press “Check again” in a moment to see its files.")
        verify(hiddenOrNotBuilt(page, "reviewFootWords"))
        verify(hiddenOrNotBuilt(page, "reviewLookInside"))
        var check = find(page, "reviewLookCheck")
        verify(check !== null && check.visible)
        verify(waitForPolish(testWindow))
        var row = fileRow(page, almanacFile)
        verify(check.mapToItem(page, 0, 0).y > row.mapToItem(page, 0, 0).y + row.height - 1)   // under the files
        apiClient.forget()
        press(page, check)
        compare(names(apiClient.calls), ["fetchAcquisitionRelease"])
        apiClient.releaseArrives(almanacPack())
        tryVerify(function() { return fileRow(page, thawFile) !== null }, 1000)
        waitForRendering(page)
        verify(hiddenOrNotBuilt(page, "reviewNoFiles"))
        verify(hiddenOrNotBuilt(page, "reviewFootWords"))
        compare(find(page, "reviewMore").items[0].text, "Look inside the download again")
    }

    // ---- the way's help (V47) ----

    function test_43_the_way_s_help_words_come_from_the_store() {
        var page = openAlmanac(bothWays(almanacPack()))
        compare(find(page, "reviewWayRow").help, "Elixir picked the one that suits this copy. You can choose another.")
        compare(find(page, "reviewWayRow").help, page.store.wayHelpWords)
    }

    // ---- busy belongs to the download it was pressed for (V74) ----

    function test_44_busy_ends_with_the_answer_and_never_shows_on_the_next() {
        apiClient.followUps = true
        var page = openAlmanac()
        var thePane = pane(page)
        var ticket = approveAlmanac(page)
        verify(button(page, "reviewMain").busy)
        verify(shown(page, "reviewWhySection"))
        var approved = answeredPack()                         // as the server answers an approval
        approved.release.state = "ready"
        approved.release.stateReason = "Approved by acquisition release review."
        for (var c = 0; c < approved.coverage.length; ++c) {
            approved.coverage[c].coverage = Object.assign({}, approved.coverage[c].coverage, { state: "selected" })
        }
        apiClient.decided(almanacId, "approve", approved)
        // The server has answered; the client's own lists are still out under the same ticket.
        verify(apiClient.waiting.indexOf(ticket) >= 0)
        compare(button(page, "reviewMain").busy, false)       // at once, not when the Ask gives up
        // Until the list comes it is still listed, but it no longer waits: the server's line
        // about its new state is not shown as "why it is waiting".
        waitForRendering(page)
        verify(!page.store.editable)
        verify(hiddenOrNotBuilt(page, "reviewWhySection"))
        // The list arrives without it: the next is chosen, with nothing of the last press on it.
        apiClient.setReviews([queue()[0]])
        compare(page.store.chosenId, ironId)
        apiClient.releaseArrives(ironDetail())
        waitForRendering(page)
        verify(!thePane.busy)
        verify(!thePane.mainAsk.busy && !thePane.mainAsk.done)
        verify(!thePane.findAsk.busy && !thePane.menuAsk.busy)
        verify(!button(page, "reviewMain").busy)
        verify(!button(page, "reviewFind").busy)
        verify(!button(page, "reviewWrong").busy)
        verify(button(page, "reviewMain").enabled)
        verify(button(page, "reviewFind").enabled)
        verify(waitRow(page, ironId).enabled)
        verify(hiddenOrNotBuilt(page, "reviewFootWords"))
        // The lists end the ticket: nothing more is said.
        apiClient.listsFollow(null, { items: [], updatedAt: "2026-11-26T10:00:00Z" })
        compare(apiClient.waiting.indexOf(ticket), -1)
        waitForRendering(page)
        verify(!button(page, "reviewMain").busy)
        verify(hiddenOrNotBuilt(page, "reviewFootProblem"))
        compare(toastsSaying("The list may be out of date."), 0)
    }

    function test_45_the_wrong_sheet_closes_with_the_answer_before_the_lists() {
        apiClient.followUps = true
        var page = openAlmanac()
        var thePane = pane(page)
        click(button(page, "reviewWrong"))
        tryCompare(thePane.wrongSheet, "opened", true)
        sheetPart(thePane.wrongSheet, "wrongReason").picked("It is the wrong episode")
        click(sheetPart(thePane.wrongSheet, "wrongSend"))
        verify(thePane.wrongSheet.busy)
        apiClient.decided(almanacId, "reject", almanacPack())
        verify(!thePane.wrongSheet.busy)                     // at once, not when the Ask gives up
        tryCompare(thePane.wrongSheet, "visible", false)
        apiClient.setReviews([queue()[0]])
        compare(page.store.chosenId, ironId)
        verify(!thePane.busy)
        apiClient.listsFollow(null, null)
        verify(!thePane.busy)
    }

    // ---- a press that worked whose follow-up list failed (V80) ----

    function test_46_a_decision_whose_list_afterwards_failed_still_worked() {
        apiClient.followUps = true
        var page = openAlmanac()
        approveAlmanac(page)
        apiClient.decided(almanacId, "approve", answeredPack())
        compare(lastWords(), "Going ahead with 2 files for 2 episodes.")
        apiClient.listsFollow([queue()[0]], null, "Connection refused")
        compare(page.store.chosenId, ironId)
        apiClient.releaseArrives(ironDetail())
        waitForRendering(page)
        verify(hiddenOrNotBuilt(page, "reviewFootProblem"))
        verify(!button(page, "reviewMain").busy)
        verify(button(page, "reviewMain").enabled)
        // Said once, not as a failure of the next download's button.
        compare(toastsSaying("The list may be out of date."), 1)
    }

    // ---- a failed decision is forgotten (V52, the pane's half) ----

    function test_47_a_failed_decision_is_not_said_when_another_answers_it() {
        var page = openAlmanac()
        approveAlmanac(page)
        apiClient.answer("Release is busy.", apiClient.ticketOf("approveAcquisitionRelease"))
        tryVerify(function() { return shown(page, "reviewFootProblem") }, 1000)
        standInFrame.toasts = []
        // Another page's approval of the same download is answered: not said here as ours.
        apiClient.acquisitionReviewActionCompleted(almanacId, "approve", answeredPack())
        compare(standInFrame.toasts.length, 0)
        verify(hiddenOrNotBuilt(page, "reviewFootWords"))
    }

    // ---- "+1 more episode" beside the file's facts (W21) ----

    function checkFileRow(page, row, width) {
        var parts = ["reviewFileName", "reviewFileMeta", "reviewFileUnsure", "reviewFileSuggested", "reviewFileMore", "reviewFilePicker"]
            .map(function(name) { return find(row, name) })
            .filter(function(one) { return one !== null && one.visible })
        verify(parts.length >= 5, "parts missing at " + width)
        var rects = parts.map(function(one) { return rectIn(one, row) })
        for (var i = 0; i < rects.length; ++i) {
            verify(rects[i].w > 0, rects[i].name + " has no room at " + width)
            verify(rects[i].x >= 0 && rects[i].x + rects[i].w <= row.width + 0.5, rects[i].name + " out of the row at " + width)
            verify(rects[i].y >= 0 && rects[i].y + rects[i].h <= row.height + 0.5, rects[i].name + " out of the row at " + width)
            for (var j = i + 1; j < rects.length; ++j) {
                verify(!overlaps(rects[i], rects[j]), rects[i].name + " overlaps " + rects[j].name + " at " + width)
            }
        }
        verify(find(row, "reviewFileName").width >= 120, "the name has no room at " + width)
        verify(!find(row, "reviewFileMore").truncated, "+1 more episode cut short at " + width)
    }
    function test_48_more_episodes_never_draws_over_the_file_s_facts() {
        var widths = [600, 760, 1280]
        for (var w = 0; w < widths.length; ++w) {
            var page = openAlmanac()
            page.stackView.width = widths[w]
            page.store.setFile(thawTarget, almanacFile)
            verify(waitForPolish(testWindow))
            waitForRendering(page)
            var october = fileRow(page, almanacFile)
            tryCompare(find(october, "reviewFileMore"), "text", "+1 more episode")
            verify(waitForPolish(testWindow))
            checkFileRow(page, october, widths[w])
            // Wide, as drawn: one row of the usual height, the extras beside the picker.
            if (widths[w] === 1280) {
                compare(october.height, 64)
                verify(find(october, "reviewFileMore").mapToItem(october, 0, 0).x > find(october, "reviewFileMeta").mapToItem(october, 0, 0).x + 200)
            }
            page.stackView.destroy()
            wait(0)
        }
    }

    // ---- no "Try again" once it no longer waits (W22) ----

    function test_49_no_try_again_once_it_left_or_no_longer_waits() {
        // The main button's failure.
        var page = openAlmanac()
        approveAlmanac(page)
        apiClient.answer("Release is busy.", apiClient.ticketOf("approveAcquisitionRelease"))
        tryVerify(function() { return shown(page, "reviewFootRetry") }, 1000)
        apiClient.says({ acquisitionReviewReleases: [queue()[0]] })
        waitForRendering(page)
        verify(page.store.chosenGone)
        verify(shown(page, "reviewFootProblem"))              // still said
        verify(hiddenOrNotBuilt(page, "reviewFootRetry"))
        page.stackView.destroy()
        wait(0)

        // A "…" entry's failure: "Try again" goes through the menu's own guards.
        page = openPage()
        apiClient.forget()
        find(page, "reviewMore").picked("same_release")
        apiClient.answer("Release is busy.", apiClient.ticketOf("retryAcquisitionRelease"))
        tryVerify(function() { return shown(page, "reviewFootRetry") }, 1000)
        apiClient.says({ acquisitionReviewReleases: [queue()[1]] })
        waitForRendering(page)
        verify(page.store.chosenGone)
        verify(shown(page, "reviewFootProblem"))
        verify(hiddenOrNotBuilt(page, "reviewFootRetry"))
        verify(!pane(page).menuAsk.retry())
        compare(apiClient.sent("retryAcquisitionRelease"), 1)
        page.stackView.destroy()
        wait(0)

        // "Look inside" failed, then its detail says it no longer waits.
        var bare = almanacDetail()
        bare.files = []
        page = openAlmanac(bare)
        apiClient.forget()
        press(page, find(page, "reviewLookInside"))
        apiClient.answer("The downloader did not answer.", apiClient.ticketOf("inspectAcquisitionRelease"))
        tryVerify(function() { return shown(page, "reviewLookAgain") }, 1000)
        var gone = almanacDetail()
        gone.files = []
        gone.release.state = "cancelled"
        verify(page.store.loadDetail())
        apiClient.releaseArrives(gone)
        waitForRendering(page)
        verify(page.store.notWaiting)
        verify(shown(page, "reviewLookProblem"))
        verify(hiddenOrNotBuilt(page, "reviewLookAgain"))
        compare(apiClient.sent("inspectAcquisitionRelease"), 1)
    }

    // ---- the narrow window after the last decision (W23) ----

    function test_50_a_narrow_window_stays_on_the_list_after_the_last_decision() {
        var page = makePage({ releaseId: almanacId })
        page.stackView.width = 640
        apiClient.reviewsArrive([queue()[1]])
        apiClient.releaseArrives(almanacPack())
        waitForRendering(page)
        verify(page.narrow)
        verify(pane(page).visible)
        approveAlmanac(page)
        apiClient.decided(almanacId, "approve", answeredPack())
        apiClient.says({ acquisitionReviewReleases: [] })
        compare(page.store.chosenId, "")
        waitForRendering(page)
        verify(find(page, "reviewListScroll").visible)
        verify(!pane(page).visible)
        // The keyboard is on the list, not on the pane that went.
        tryVerify(function() { return testWindow.activeFocusItem !== null && isInside(find(page, "reviewList"), testWindow.activeFocusItem) }, 1000)
        // A download the next look brings does not cover the list by itself.
        apiClient.says({ acquisitionReviewReleases: [queue()[0]] })
        compare(page.store.chosenId, ironId)
        waitForRendering(page)
        verify(find(page, "reviewListScroll").visible)
        verify(!pane(page).visible)
    }

    // ---- "Change…" only when it can do something (W24) ----

    function test_51_change_only_where_it_can_do_something() {
        // A film with one file: nothing to change to.
        var page = openPage()
        verify(addRow(page, movieTarget) !== null)
        verify(hiddenOrNotBuilt(addRow(page, movieTarget), "reviewAddChange"))
        page.stackView.destroy()
        wait(0)
        // The pack with only one file ticked: no other file to give October.
        page = openAlmanac()
        page.store.setUse(thawFile, false)
        waitForRendering(page)
        verify(hiddenOrNotBuilt(addRow(page, octoberTarget), "reviewAddChange"))
        // Both ticked: October can have the other file.
        page.store.setUse(thawFile, true)
        tryVerify(function() { return shown(addRow(page, octoberTarget), "reviewAddChange") }, 1000)
        // One file given to both while the other is unticked: one episode can be taken off it.
        page.store.setFile(thawTarget, almanacFile)
        page.store.setUse(thawFile, false)
        waitForRendering(page)
        compare(page.store.adds.get(page.store.adds.indexOfKey(thawTarget)).fileId, almanacFile)
        tryVerify(function() { return shown(addRow(page, octoberTarget), "reviewAddChange") }, 1000)
        compare(find(addRow(page, octoberTarget), "reviewAddChange").labels, ["No file"])
    }

    // ---- a ticket cancelled by sign-out says nothing (W26) ----

    function test_52_lists_cut_by_signing_out_say_nothing() {
        apiClient.followUps = true
        var page = openAlmanac()
        var ticket = approveAlmanac(page)
        apiClient.decided(almanacId, "approve", answeredPack())
        verify(apiClient.waiting.indexOf(ticket) >= 0)
        // Signed out while the client's own lists are out: the real client ends the ticket as
        // cancelled.
        apiClient.authToken = ""
        apiClient.waiting = apiClient.waiting.filter(function(one) { return one !== ticket })
        apiClient.requestFinished(ticket, false, { ticket: ticket, ok: false, requests: 3, failed: 0, failures: [],
                                                   cancelled: true, notSent: false })
        wait(0)
        compare(toastsSaying("The list may be out of date."), 0)
    }

    // ---- the stale words after "Look inside" (W38) ----

    function test_53_the_stale_words_fit_every_press() {
        apiClient.followUps = true
        var bare = almanacDetail()
        bare.files = []
        var page = openAlmanac(bare)
        press(page, find(page, "reviewLookInside"))
        apiClient.decided(almanacId, "inspect", bare)
        apiClient.listsFollow(null, null, "Connection refused")
        compare(toastsSaying("The list may be out of date."), 1)
        compare(standInFrame.lastToast().detail, "It worked, but the list could not be fetched again.")
    }

    // ---- back to the list when the chosen one left (W28) ----

    function test_54_back_to_the_list_gives_the_keyboard_to_a_shown_row() {
        var page = openPage()
        page.stackView.width = 640
        click(waitRow(page, ironId))
        waitForRendering(page)
        verify(pane(page).visible)
        apiClient.says({ acquisitionReviewReleases: [queue()[1]] })
        waitForRendering(page)
        verify(page.store.chosenGone)
        var back = find(page, "reviewBackToList")
        back.forceActiveFocus()
        keyClick(Qt.Key_Return)
        tryVerify(function() { return find(page, "reviewListScroll").visible }, 1000)
        tryVerify(function() { return waitRow(page, almanacId).activeFocus }, 1000)
    }

    // ---- the technical details' groups and labels ----

    function test_55_technical_groups_are_drawn_and_no_label_is_cut() {
        var page = openAlmanac()
        verify(page.store.technicalGroups.length > 0)
        press(page, find(page, "reviewTechnicalToggle"))
        tryVerify(function() { return findAll(page, "reviewTechnicalLine").length > 0 }, 1000)
        verify(waitForPolish(testWindow))
        // Every label shows whole, the long ones too.
        var labels = findAll(page, "reviewTechnicalLabel")
        verify(labels.length > 0)
        var sawLong = false
        for (var i = 0; i < labels.length; ++i) {
            verify(!labels[i].truncated, labels[i].text + " is cut")
            verify(labels[i].implicitWidth <= labels[i].width + 0.5 || labels[i].lineCount > 1, labels[i].text + " is cut")
            if (labels[i].text === "How the name was read") sawLong = true
        }
        verify(sawLong)
        // The groups, under the lines: a quiet title, each entry's heading, then its lines.
        var titles = findAll(page, "reviewTechnicalGroup").map(function(one) { return one.text })
        compare(titles, page.store.technicalGroups.map(function(one) { return one.title }))
        var headings = findAll(page, "reviewTechnicalHeading").map(function(one) { return one.text })
        var wanted = []
        var notes = 0
        page.store.technicalGroups.forEach(function(group) {
            group.entries.forEach(function(entry) { wanted.push(entry.heading); notes += entry.lines.length })
        })
        compare(headings, wanted)
        var drawn = findAll(page, "reviewTechnicalNote")
        compare(drawn.length, notes)
        var lines = findAll(page, "reviewTechnicalLine")
        verify(findAll(page, "reviewTechnicalGroup")[0].mapToItem(page, 0, 0).y > lines[lines.length - 1].mapToItem(page, 0, 0).y)
        compare(drawn[0].label, page.store.technicalGroups[0].entries[0].lines[0].label)
        compare(drawn[0].value, page.store.technicalGroups[0].entries[0].lines[0].value)
        // A label longer than the column wraps; it is never cut.
        var longest = labels.reduce(function(most, one) { return Math.max(most, one.width) }, 0)
        verify(longest <= 280 + 0.5)
        // A value wraps between words; only a name with no space breaks inside.
        var values = findAll(page, "reviewTechnicalValue")
        compare(values.length, lines.length + notes)
        for (var v = 0; v < values.length; ++v) {
            compare(values[v].wrapMode, Text.Wrap, values[v].text)
        }
    }

    // ---- the way back's focus ring is whole (narrow window) ----

    function test_56_the_way_back_s_focus_ring_is_not_cut() {
        var page = makePage({ releaseId: almanacId })
        page.stackView.width = 640
        apiClient.reviewsArrive(queue())
        apiClient.releaseArrives(almanacPack())
        waitForRendering(page)
        var back = find(page, "reviewBackToList")
        back.forceActiveFocus()
        verify(waitForPolish(testWindow))
        // The ring stands 3 out from the link; the pane's scroll clips what is outside it.
        var at = back.mapToItem(find(page, "reviewPaneScroll"), 0, 0)
        verify(at.x >= 3 && at.y >= 3, "the ring is cut at " + at.x + ", " + at.y)
    }
}
