import QtQuick
import QtQuick.Window
import QtTest
import Elixir 1.0
import "../../src/qml/glasshouse/downloads" as Downloads
import "support" as Support

// The store behind the review page, alone, on a stand-in client and the sample server's own
// shapes: the waiting list and when it is asked for, the chosen download and its detail, every
// word of the pane for the two sample downloads, what the person chose and how long it is kept,
// the main button's words and what it needs, and exactly what each decision sends and says.
TestCase {
    id: testCase
    name: "GlasshouseReviewStore"
    when: windowShown

    Support.DownloadsClient { id: apiClient }

    Window {
        id: testWindow
        width: 400; height: 300
        visible: true
        Item { id: host; anchors.fill: parent }
    }

    Component {
        id: storeComponent
        Downloads.ReviewStore { loadLimit: 50 }
    }

    SignalSpy { id: decidedSpy; signalName: "decided" }

    readonly property string ironId: "e47370d8-16b8-5542-ab99-b0d8d6deb07f"
    readonly property string almanacId: "9089b3ea-c5bb-5c45-9666-adabb6df8ca9"
    readonly property string ironFile: "64db332a-a5d3-5fe2-bde3-61b997e8300c"
    readonly property string almanacFile: "daba3f66-a0fa-5e63-89e2-2ce7bca8094f"
    readonly property string movieTarget: "bd9890f4-1bb1-547c-ba28-dcd0d41e773c"
    readonly property string octoberTarget: "e4bfe7eb-51dc-5a51-aac0-121a962b131b"
    readonly property string thawTarget: "5b1a7c33-90de-5d0f-8c2e-6a51b0f0c0e9"
    readonly property string thawFile: "c3f1e2a4-1b6d-5f3e-9a77-0c2d4e6f8a10"

    // ---- the sample server's shapes, cut to what the store reads ----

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
    // A detail whose server allows both ways.
    function bothWays(detail) {
        var both = { allowedRoutes: ["downloaders.torrent.default", "acquisition.debrid.default"], policy: "any" }
        detail.evidence.routePolicy = both
        detail.release.coveragePlan.routePolicy = both
        return detail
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

    function init() {
        apiClient.forget()
        apiClient.authToken = "token"
        apiClient.baseUrl = "http://192.168.1.20:44301"
        apiClient.folds = false
        apiClient.followUps = false
        apiClient.reviewsOut = false
        apiClient.reviewsQueued = null
        apiClient.acquisitionReviewLoading = false
        apiClient.acquisitionReviewReleases = []
        apiClient.acquisitionReviewDetail = ({})
        decidedSpy.clear()
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
    }

    function makeStore(properties) {
        var store = createTemporaryObject(storeComponent, host, Object.assign({ active: true }, properties || ({})))
        verify(store !== null)
        decidedSpy.target = store
        return store
    }
    // A store with the sample queue in and the first download's detail in.
    function loadedStore(detail) {
        var store = makeStore()
        compare(apiClient.sent("fetchAcquisitionReleases"), 1)
        apiClient.reviewsArrive(queue())
        compare(store.chosenId, ironId)
        apiClient.releaseArrives(detail === undefined ? ironDetail() : detail)
        verify(store.detailLoaded)
        return store
    }
    // A store with Winter Almanac chosen and the given detail of it in.
    function almanacStore(detail) {
        var store = loadedStore()
        store.choose(almanacId)
        compare(apiClient.last("fetchAcquisitionRelease").args[0], almanacId)
        apiClient.releaseArrives(detail === undefined ? almanacDetail() : detail)
        compare(store.title, "Winter Almanac")
        return store
    }
    function rowOf(model, id) {
        var i = model.indexOfKey(id)
        verify(i >= 0, "no row " + id)
        return model.get(i)
    }
    // A press, as a part's Ask sends it: inside its own ticket.
    function press(send) {
        var ticket = apiClient.beginRequestTicket()
        var sent = send()
        apiClient.endRequestTicket(ticket)
        return sent
    }
    function technicalOf(store, label) {
        var out = []
        for (var i = 0; i < store.technical.length; ++i) {
            if (store.technical[i].label === label) out.push(store.technical[i].value)
        }
        return out
    }

    // ---- the waiting list ----

    function test_the_waiting_list_from_the_sample_queue() {
        var store = makeStore()
        compare(apiClient.sent("fetchAcquisitionReleases"), 1)
        compare(apiClient.last("fetchAcquisitionReleases").args, ["review_required", "", 50])
        verify(apiClient.last("fetchAcquisitionReleases").ticket !== 0)
        verify(store.listLoading)
        verify(!store.listLoaded)
        compare(store.listLoadingWords, "Loading…")
        apiClient.reviewsArrive(queue())
        verify(store.listLoaded)
        verify(!store.listLoading)
        compare(store.count, 2)
        compare(store.waiting.keyAt(0), ironId)
        compare(store.waiting.keyAt(1), almanacId)

        var iron = rowOf(store.waiting, ironId)
        compare(iron.title, "Iron Meadow")
        compare(iron.kind, "film")
        compare(iron.whatWords, "Movie · 2017")
        compare(iron.whyWord, "Stalled")
        compare(iron.whyLabel, "Stalled")
        compare(iron.whyTone, "attention")
        compare(iron.subscriptionId, "3b92b061-0ccb-5af3-840d-c3a8ad5bfaeb")

        var almanac = rowOf(store.waiting, almanacId)
        compare(almanac.title, "Winter Almanac")
        compare(almanac.kind, "tv")
        compare(almanac.whatWords, "TV show")             // the list alone names no season
        compare(almanac.whyWord, "Which episode?")

        // With nothing named by the opener, the first is chosen and its detail asked for.
        compare(store.chosenId, ironId)
        compare(apiClient.sent("fetchAcquisitionRelease"), 1)
        compare(apiClient.last("fetchAcquisitionRelease").args[0], ironId)
    }

    function test_a_reason_with_no_code_says_needs_you() {
        var list = queue()
        list[1].evidence.diagnostics = []
        list[1].evidence.resolverEvidence.parsedRelease.diagnostics = []
        list[1].release.coveragePlan.resolverEvidence.parsedRelease.diagnostics = []
        var store = makeStore()
        apiClient.reviewsArrive(list)
        var almanac = rowOf(store.waiting, almanacId)
        compare(almanac.whyWord, "")                      // its sentence is never read for a word
        compare(almanac.whyLabel, "Needs you")
    }

    function test_the_season_comes_into_the_list_once_the_detail_is_seen() {
        var store = almanacStore()
        compare(rowOf(store.waiting, almanacId).whatWords, "TV show · Season 1")
    }

    SignalSpy { id: resetSpy; signalName: "modelReset" }
    SignalSpy { id: insertedSpy; signalName: "rowsInserted" }
    SignalSpy { id: removedSpy; signalName: "rowsRemoved" }
    SignalSpy { id: changedSpy; signalName: "dataChanged" }

    function test_the_list_is_updated_in_place() {
        var store = makeStore()
        apiClient.reviewsArrive(queue())
        resetSpy.target = store.waiting; insertedSpy.target = store.waiting
        removedSpy.target = store.waiting; changedSpy.target = store.waiting
        resetSpy.clear(); insertedSpy.clear(); removedSpy.clear(); changedSpy.clear()
        var again = queue()
        again[1].release.title = "Winter Almanac (2023)"
        apiClient.says({ acquisitionReviewReleases: again })      // the frame's own look
        compare(store.count, 2)
        compare(rowOf(store.waiting, almanacId).title, "Winter Almanac (2023)")
        compare(resetSpy.count, 0)
        compare(insertedSpy.count, 0)
        compare(removedSpy.count, 0)
        compare(changedSpy.count, 1)
        compare(changedSpy.signalArguments[0][0].row, 1)
    }

    function test_nothing_is_asked_while_hidden_and_a_held_list_is_not_shown() {
        // What the client held before this store asked may be another person's or another
        // server's: it is not shown.
        apiClient.acquisitionReviewReleases = queue()
        var store = makeStore({ active: false })
        compare(store.count, 0)
        verify(!store.listLoaded)
        compare(store.chosenId, "")
        compare(apiClient.sent("fetchAcquisitionReleases"), 0)
        compare(apiClient.sent("fetchAcquisitionRelease"), 0)
        store.loadList()
        store.loadDetail()
        store.choose(almanacId)
        compare(apiClient.calls.length, 0)
        store.active = true
        compare(apiClient.sent("fetchAcquisitionReleases"), 1)
        compare(apiClient.sent("fetchAcquisitionRelease"), 1)
        compare(apiClient.last("fetchAcquisitionRelease").args[0], almanacId)
        // The same list arriving again tells of nothing; the answer is still the list.
        apiClient.reviewsArrive(queue())
        verify(store.listLoaded)
        compare(store.count, 2)
        compare(store.chosenId, almanacId)
    }

    // The real client tells of the list only when it differs from the one it held.
    function test_an_empty_or_unchanged_answer_counts_as_loaded() {
        var store = makeStore()
        verify(store.listLoading)
        apiClient.reviewsArrive([])                       // the same empty list: no signal
        verify(store.listLoaded)
        verify(!store.listLoading)
        verify(!store.listFailed)
        compare(store.count, 0)
        compare(store.chosenId, "")
        compare(apiClient.sent("fetchAcquisitionRelease"), 0)
    }

    function test_the_opener_s_download_found_gone_in_an_unchanged_answer() {
        apiClient.acquisitionReviewReleases = [queue()[1]]
        var store = makeStore({ wantedId: ironId })
        apiClient.reviewsArrive([queue()[1]])             // unchanged, and without Iron Meadow
        verify(store.listLoaded)
        compare(store.chosenId, ironId)
        verify(store.chosenGone)
    }

    // A look of the frame's is out when the page asks: the client folds the page's ask into it.
    function frameLookOut() {
        apiClient.folds = true
        apiClient.sendOutside(function() { apiClient.fetchAcquisitionReleases("review_required", "", 50) })
        verify(apiClient.acquisitionReviewLoading)
    }

    function test_a_list_ask_folded_into_a_look_and_nothing_waits() {
        frameLookOut()
        var store = makeStore({ loadLimit: 10000 })
        compare(apiClient.sent("fetchAcquisitionReleases"), 1)        // only the frame's went out
        wait(0)                                                        // the page's ticket ends "not sent"
        verify(store.listLoading)
        verify(!store.listLoaded)
        verify(!store.listFailed)
        apiClient.reviewsArrive([])                   // the frame's look; the folded one goes out
        verify(store.listLoading)
        compare(apiClient.sent("fetchAcquisitionReleases"), 2)
        compare(apiClient.last("fetchAcquisitionReleases").ticket, 0)
        apiClient.reviewsArrive([])                   // that one too, unchanged: nothing said
        // Once the client's flag has been down a while, the page asks once more, under a
        // ticket of its own, and takes that answer.
        compare(apiClient.sent("fetchAcquisitionReleases"), 2)
        tryVerify(function() { return apiClient.sent("fetchAcquisitionReleases") === 3 }, 3000)
        verify(apiClient.last("fetchAcquisitionReleases").ticket !== 0)
        verify(store.listLoading)
        apiClient.reviewsArrive([])
        verify(store.listLoaded)
        verify(!store.listLoading)
        compare(store.count, 0)
        compare(store.emptyWords, "Nothing is waiting for you.")
    }

    function test_a_list_ask_folded_into_a_look_on_a_failing_server() {
        frameLookOut()
        var store = makeStore({ loadLimit: 10000 })
        wait(0)
        apiClient.reviewsFail("Database is locked.")
        apiClient.reviewsFail("Database is locked.")
        verify(store.listLoading)
        verify(!store.listFailed)                     // the looks' failures are not the page's
        tryVerify(function() { return apiClient.sent("fetchAcquisitionReleases") === 3 }, 3000)
        verify(apiClient.last("fetchAcquisitionReleases").ticket !== 0)
        apiClient.reviewsFail("Database is locked.")
        verify(store.listFailed)
        verify(!store.listLoading)
        compare(store.listFailure, "Database is locked.")
    }

    function test_a_folded_ask_ends_with_a_changed_list() {
        frameLookOut()
        var store = makeStore()
        wait(0)
        apiClient.reviewsArrive(queue())              // the frame's look brings news
        verify(store.listLoaded)
        verify(!store.listLoading)
        compare(store.count, 2)
        apiClient.reviewsArrive(queue())              // the folded one, unchanged
        compare(apiClient.sent("fetchAcquisitionReleases"), 2)        // nothing more asked
    }

    // The client's loading flag is one for lists, details and decisions: the chosen download's
    // detail answering lowers it while the look is still out. That proves nothing about the list.
    function test_a_folded_ask_outlasts_a_detail_answered_meanwhile() {
        frameLookOut()
        var store = makeStore({ wantedId: almanacId, loadLimit: 10000 })
        compare(apiClient.sent("fetchAcquisitionRelease"), 1)
        wait(0)                                       // the page's ticket ends "not sent"
        verify(store.listLoading)
        apiClient.releaseArrives(almanacDetail())     // the flag goes down early
        verify(!apiClient.acquisitionReviewLoading)
        wait(0)
        wait(0)
        verify(store.listLoading)
        verify(!store.listFailed)
        compare(apiClient.sent("fetchAcquisitionReleases"), 1)
        apiClient.reviewsArrive([])                   // the look; the folded one goes out with no ticket
        compare(apiClient.sent("fetchAcquisitionReleases"), 2)
        compare(apiClient.last("fetchAcquisitionReleases").ticket, 0)
        apiClient.reviewsArrive([])                   // unchanged: nothing said
        verify(store.listLoading)
        verify(!store.listFailed)
        tryVerify(function() { return apiClient.sent("fetchAcquisitionReleases") === 3 }, 3000)
        verify(apiClient.last("fetchAcquisitionReleases").ticket !== 0)
        apiClient.reviewsArrive([])
        verify(store.listLoaded)
        verify(!store.listLoading)
        verify(!store.listFailed)
        compare(store.count, 0)
        compare(store.chosenId, almanacId)
    }

    // A decision's answer lowers the same flag while the look is out.
    function test_a_folded_ask_outlasts_a_decision_answered_meanwhile() {
        var store = loadedStore()
        store.loadLimit = 10000
        verify(press(function() { return store.inspect() }))
        frameLookOut()
        store.active = false
        store.active = true                           // shown again: asks, and the client folds it
        wait(0)
        verify(store.listLoading)
        apiClient.decided(ironId, "inspect", ironDetail())
        verify(!apiClient.acquisitionReviewLoading)
        wait(0)
        wait(0)
        verify(store.listLoading)
        verify(!store.listFailed)
        compare(apiClient.sent("fetchAcquisitionReleases"), 2)        // the first load and the frame's look
        apiClient.reviewsArrive(queue())              // the look, unchanged
        apiClient.reviewsArrive(queue())              // the folded one, unchanged
        verify(!store.listFailed)
        tryVerify(function() { return apiClient.sent("fetchAcquisitionReleases") === 4 }, 3000)
        verify(apiClient.last("fetchAcquisitionReleases").ticket !== 0)
        apiClient.reviewsArrive(queue())
        verify(store.listLoaded)
        verify(!store.listLoading)
        verify(!store.listFailed)
        compare(store.count, 2)
    }

    // The page's own ask can fold again (a look is out though the flag was lowered): it waits
    // again, as often as it takes, with no count of asks.
    function test_a_folded_ask_that_folds_again_waits_again() {
        frameLookOut()
        var store = makeStore({ wantedId: almanacId, loadLimit: 10000 })
        wait(0)
        var tickets = apiClient.lastTicket
        apiClient.releaseArrives(almanacDetail())     // the flag is down; the look is still out
        // Nothing is asked before the flag has been down for the quiet while, and then at most
        // once each while: a folded ask never spins.
        var quiet = apiClient.lastTicket
        wait(150)
        compare(apiClient.lastTicket, quiet)
        wait(700)
        verify(apiClient.lastTicket - quiet >= 1 && apiClient.lastTicket - quiet <= 3,
               (apiClient.lastTicket - quiet) + " asks in 850 ms")
        tryVerify(function() { return apiClient.lastTicket >= tickets + 3 }, 5000)
        verify(store.listLoading)
        verify(!store.listFailed)
        compare(apiClient.sent("fetchAcquisitionReleases"), 1)        // each one was folded
        apiClient.reviewsArrive([])                   // the look
        apiClient.reviewsArrive([])                   // the folded one
        tryVerify(function() { return apiClient.sent("fetchAcquisitionReleases") === 3 }, 3000)
        verify(apiClient.last("fetchAcquisitionReleases").ticket !== 0)
        apiClient.reviewsArrive([])
        verify(store.listLoaded)
        verify(!store.listFailed)
    }

    // While the flag stays up nothing more is asked; the list watch's limit ends the round.
    function test_a_folded_ask_that_never_ends_gives_up_at_the_limit() {
        frameLookOut()
        var store = makeStore({ loadLimit: 1000 })
        wait(0)
        verify(store.listLoading)
        var tickets = apiClient.lastTicket
        tryVerify(function() { return store.listFailed }, 5000)
        compare(store.listFailure, "The request timed out.")
        verify(!store.listLoading)
        compare(apiClient.lastTicket, tickets)        // nothing asked while the look was out
        compare(apiClient.sent("fetchAcquisitionReleases"), 1)
        // "Try again" starts a fresh round.
        verify(store.loadList())
        verify(store.listLoading)
        verify(!store.listFailed)
    }

    // Nothing is asked while the page is hidden: the folded round is owed until it is shown.
    function test_a_folded_ask_cut_by_hiding_is_owed() {
        frameLookOut()
        var store = makeStore({ loadLimit: 10000 })
        wait(0)
        store.active = false
        verify(!store.listLoading)
        var tickets = apiClient.lastTicket
        apiClient.reviewsArrive([])                   // the look
        apiClient.reviewsArrive([])                   // the folded one
        wait(700)
        compare(apiClient.lastTicket, tickets)
        compare(apiClient.sent("fetchAcquisitionReleases"), 2)
        verify(!store.listFailed)
        store.active = true
        compare(apiClient.sent("fetchAcquisitionReleases"), 3)
        verify(apiClient.last("fetchAcquisitionReleases").ticket !== 0)
        apiClient.reviewsArrive([])
        verify(store.listLoaded)
    }

    // The client sends a look that waited behind the page's own ask under the page's ticket:
    // when only that look fails, the page's ask was answered.
    function test_a_list_whose_follow_up_failed_is_still_the_answer() {
        apiClient.folds = true
        apiClient.acquisitionReviewReleases = queue()             // held by the client already
        var store = makeStore()
        var mine = apiClient.ticketOf("fetchAcquisitionReleases")
        verify(mine !== 0)
        apiClient.sendOutside(function() { apiClient.fetchAcquisitionReleases("review_required", "", 50) })
        apiClient.reviewsArrive(queue())              // the page's answer, the same list: nothing said
        compare(apiClient.sent("fetchAcquisitionReleases"), 2)
        compare(apiClient.last("fetchAcquisitionReleases").ticket, mine)
        verify(store.listLoading)
        apiClient.reviewsFail("Database is locked.")  // the look behind it
        verify(store.listLoaded)
        verify(!store.listFailed)
        verify(!store.listLoading)
        compare(store.count, 2)
    }

    function test_a_new_token_asks_nothing_and_signing_in_again_asks_once() {
        var store = loadedStore()
        compare(apiClient.sent("fetchAcquisitionReleases"), 1)
        apiClient.authToken = "token-refreshed"
        compare(apiClient.sent("fetchAcquisitionReleases"), 1)
        compare(apiClient.sent("fetchAcquisitionRelease"), 1)
        compare(store.count, 2)

        // Signing out drops everything; a list told of meanwhile is not taken.
        apiClient.authToken = ""
        compare(store.count, 0)
        verify(!store.listLoaded)
        compare(store.chosenId, "")
        verify(!store.detailLoaded)
        apiClient.says({ acquisitionReviewReleases: [queue()[1]] })
        compare(store.count, 0)
        compare(apiClient.sent("fetchAcquisitionReleases"), 1)

        apiClient.authToken = "token"
        compare(apiClient.sent("fetchAcquisitionReleases"), 2)
        apiClient.reviewsArrive(queue())
        compare(store.count, 2)
        compare(store.chosenId, ironId)
    }

    function test_another_server_drops_everything_and_asks_again() {
        var store = loadedStore()
        apiClient.baseUrl = "http://192.168.1.21:44301"
        compare(store.count, 0)
        verify(!store.listLoaded)
        compare(store.chosenId, "")
        compare(apiClient.sent("fetchAcquisitionReleases"), 2)
    }

    function test_the_list_is_asked_for_once_per_showing_and_never_because_of_a_signal() {
        var store = makeStore()
        compare(apiClient.sent("fetchAcquisitionReleases"), 1)
        store.loadList()                                  // one already out
        compare(apiClient.sent("fetchAcquisitionReleases"), 1)
        apiClient.reviewsArrive(queue())
        apiClient.releaseArrives(ironDetail())
        for (var i = 0; i < 3; ++i) {
            apiClient.says({ acquisitionReviewReleases: queue() })
            apiClient.says({ mediaAcquisitionItems: [] })
        }
        compare(apiClient.sent("fetchAcquisitionReleases"), 1)
        compare(apiClient.sent("fetchAcquisitionRelease"), 1)
        store.active = false
        store.active = true
        compare(apiClient.sent("fetchAcquisitionReleases"), 2)
        compare(apiClient.sent("fetchAcquisitionRelease"), 1)      // the detail is not asked again
    }

    function test_a_list_that_fails_or_never_answers() {
        var store = makeStore()
        apiClient.answer("Release state is not valid.", apiClient.ticketOf("fetchAcquisitionReleases"))
        verify(store.listFailed)
        compare(store.listFailure, "Release state is not valid.")
        compare(store.listFailedWords, "Could not load the downloads waiting for you.")
        verify(!store.listLoading)
        verify(store.loadList())                         // "Try again"
        tryVerify(function() { return store.listFailed && store.listFailure === "The request timed out." }, 1000)
        verify(!store.listLoading)
        // A later list from the frame is news like any other.
        apiClient.says({ acquisitionReviewReleases: queue() })
        verify(!store.listFailed)
        compare(store.count, 2)
    }

    function test_the_opener_s_download_is_chosen_first() {
        var store = makeStore({ wantedId: almanacId })
        compare(store.chosenId, almanacId)
        compare(apiClient.sent("fetchAcquisitionRelease"), 1)
        compare(apiClient.last("fetchAcquisitionRelease").args[0], almanacId)
        apiClient.reviewsArrive(queue())
        compare(store.chosenId, almanacId)
        compare(store.title, "Winter Almanac")            // from the list while its detail comes
        compare(store.whatWords, "TV show")
        verify(!store.detailLoaded)
        verify(store.detailLoading)
        compare(store.detailLoadingWords, "Loading this download…")
    }

    // ---- the chosen download's detail ----

    function test_choosing_asks_once_and_takes_only_the_chosen_detail() {
        var store = loadedStore()
        compare(apiClient.sent("fetchAcquisitionRelease"), 1)
        store.choose(ironId)                              // already chosen
        compare(apiClient.sent("fetchAcquisitionRelease"), 1)

        store.choose(almanacId)
        compare(apiClient.sent("fetchAcquisitionRelease"), 2)
        // The client empties the shared detail first: that is not an answer.
        compare(apiClient.acquisitionReviewDetail.release, undefined)
        verify(!store.detailLoaded)
        verify(store.detailLoading)
        // A late or foreign detail is left alone.
        apiClient.setDetail(ironDetail())
        verify(!store.detailLoaded)
        compare(store.title, "Winter Almanac")
        compare(store.foundAs, "")
        apiClient.releaseArrives(almanacDetail())
        verify(store.detailLoaded)
        verify(!store.detailLoading)
        compare(store.foundAs, "Winter.Almanac.September.1080p.WEB.x264-STANDIN")

        // Coming back shows what was seen at once, and asks once more.
        store.choose(ironId)
        verify(store.detailLoaded)
        compare(store.title, "Iron Meadow")
        compare(apiClient.sent("fetchAcquisitionRelease"), 3)
        // "Check again" asks once more; the emptied value leaves what is shown.
        apiClient.releaseArrives(ironDetail())
        verify(store.loadDetail())
        verify(!store.loadDetail())                       // one at a time
        compare(apiClient.sent("fetchAcquisitionRelease"), 4)
        verify(store.detailLoaded)
        compare(store.title, "Iron Meadow")
        compare(store.files.count, 1)
    }

    function test_a_detail_that_fails_and_one_that_never_answers() {
        var store = makeStore()
        apiClient.reviewsArrive(queue())
        apiClient.answer("Release not found.", apiClient.ticketOf("fetchAcquisitionRelease"))
        verify(store.detailFailed)
        verify(!store.detailLoaded)
        verify(!store.detailLoading)
        compare(store.detailFailure, "Release not found.")
        compare(store.detailFailedWords, "Could not load this download.")
        verify(store.loadDetail())                        // "Try again"
        verify(!store.detailFailed)
        tryVerify(function() { return store.detailFailed }, 1000)
        compare(store.detailFailure, "The request timed out.")
        verify(!store.detailLoading)
        // An answer that came with nothing the client could keep: no answer, in the page's
        // words, never the client's own.
        verify(store.loadDetail())
        apiClient.answer(undefined, apiClient.ticketOf("fetchAcquisitionRelease"))
        verify(store.detailFailed)
        compare(store.detailFailure, "The request timed out.")
    }

    // Stands in for a detail the client came to hold while the request was out without telling
    // of it: its answer, equal to that, then says nothing.
    function holdQuietly(detail) {
        var held = apiClient.acquisitionReviewDetail
        for (var key in detail) {
            held[key] = detail[key]
        }
        compare(JSON.stringify(apiClient.acquisitionReviewDetail), JSON.stringify(detail))
    }

    function test_an_answer_equal_to_the_held_detail_is_taken() {
        var store = makeStore({ wantedId: almanacId })
        apiClient.reviewsArrive(queue())
        verify(store.detailLoading)
        holdQuietly(almanacDetail())
        apiClient.releaseArrives(almanacDetail())     // the same: nothing said
        verify(store.detailLoaded)
        verify(!store.detailFailed)
        verify(!store.detailLoading)
        compare(store.foundAs, "Winter.Almanac.September.1080p.WEB.x264-STANDIN")
        compare(store.files.count, 1)
        // What it holds is of another download: that is no answer.
        store.choose(ironId)
        holdQuietly(almanacDetail())
        apiClient.releaseArrives(almanacDetail())
        verify(store.detailFailed)
        verify(!store.detailLoaded)
        compare(store.detailFailure, "The request timed out.")
    }

    function test_a_detail_whose_follow_up_failed_is_still_the_answer() {
        var store = makeStore({ wantedId: almanacId })
        apiClient.reviewsArrive(queue())
        var ticket = apiClient.ticketOf("fetchAcquisitionRelease")
        apiClient.acquisitionReviewLoading = false
        apiClient.setDetail(almanacDetail())          // the answer itself came
        apiClient.answer("Database is locked.", ticket, "/api/v1/acquisition/releases", true)
        verify(store.detailLoaded)
        verify(!store.detailFailed)
        compare(store.files.count, 1)
    }

    // ---- every word of the pane ----

    function test_every_word_of_a_show_with_a_file_elixir_could_not_read() {
        var store = almanacStore()
        compare(store.kind, "tv")
        compare(store.whatWords, "TV show · Season 1")
        compare(store.foundAs, "Winter.Almanac.September.1080p.WEB.x264-STANDIN")
        compare(store.factsWords, "1080p · 1.8 GB · Found by Torrentio")
        compare(store.whyWords, "File name has no season or episode number. Pick the episode it is.")
        compare(store.whyProgress, -1)
        verify(!store.stalled)
        verify(store.editable)
        verify(store.hasFiles)
        compare(store.files.count, 1)
        var file = rowOf(store.files, almanacFile)
        compare(file.name, "Winter.Almanac.September.1080p.WEB.x264-STANDIN.mkv")
        compare(file.metaWords, "1080p · 1.8 GB")
        verify(file.selectable)
        verify(file.unsure)
        compare(store.unsureWords, "Elixir could not tell")
        verify(!file.use)                                 // the server suggests nothing for it
        compare(file.targetId, "")
        compare(file.targetWords, "Not part of this")
        compare(file.moreTargets, 0)
        verify(!file.suggested)
        compare(file.refusedWords, "")
        compare(store.adds.count, 1)
        var add = rowOf(store.adds, octoberTarget)
        compare(add.title, "S1 · E10  October")
        compare(add.fileId, "")
        compare(add.fileName, "")
        compare(add.fileWords, "No file chosen")
        compare(store.targetChoices(almanacFile), [
            { id: "", text: "Not part of this", tag: "" },
            { id: octoberTarget, text: "S1 · E10  October", tag: "" }
        ])
        compare(store.fileChoices(octoberTarget), [])     // nothing ticked yet
        compare(store.ways, [])                           // the server allows the torrent only
        compare(store.wayId, "downloaders.torrent.default")
        compare(store.mainWords, "Use this file")
        verify(!store.canUse)
        compare(store.missingWords, "Choose a file for at least one episode.")
        verify(!store.canRetryImport)
        verify(!store.canRetryVerification)
        compare(store.usedWords, "")
    }

    function test_every_word_of_the_film_that_stalled() {
        var store = loadedStore()
        compare(store.title, "Iron Meadow")
        compare(store.kind, "film")
        compare(store.whatWords, "Movie · 2017")
        compare(store.foundAs, "Iron.Meadow.2017.1080p.WEB.x264-STANDIN")
        compare(store.factsWords, "1080p · 5.9 GB · Found by Torrentio")
        compare(store.whyWords, "Download stalled at 37% with no seeders. Approve it to keep waiting, or find another copy.")
        verify(store.stalled)
        fuzzyCompare(store.whyProgress, 0.37, 0.0001)
        var file = rowOf(store.files, ironFile)
        compare(file.name, "Iron.Meadow.2017.1080p.WEB.x264-STANDIN.mkv")
        compare(file.metaWords, "1080p · 5.9 GB")
        verify(!file.unsure)
        verify(file.use)                                  // the server's own pairing
        compare(file.targetId, movieTarget)
        compare(file.targetWords, "The movie")
        verify(file.suggested)
        var add = rowOf(store.adds, movieTarget)
        compare(add.title, "The movie")
        compare(add.fileId, ironFile)
        compare(add.fileWords, "Iron.Meadow.2017.1080p.WEB.x264-STANDIN.mkv")
        verify(add.suggested)
        compare(store.targetChoices(ironFile)[1], { id: movieTarget, text: "The movie", tag: "Suggested" })
        compare(store.fileChoices(movieTarget), [{ id: ironFile, text: "Iron.Meadow.2017.1080p.WEB.x264-STANDIN.mkv" }])
        compare(store.mainWords, "Keep waiting")         // stalling is named by a code
        verify(store.canUse)
        compare(store.missingWords, "")
    }

    function test_keep_waiting_comes_only_from_a_code() {
        var detail = ironDetail()
        detail.evidence.diagnostics = []
        detail.evidence.torrentRuntime = null
        detail.release.coveragePlan.diagnostics = []
        detail.release.coveragePlan.torrentRuntime = null
        var store = loadedStore(detail)
        compare(store.whyWords, "Download stalled at 37% with no seeders. Approve it to keep waiting, or find another copy.")
        verify(!store.stalled)
        compare(store.whyProgress, -1)
        compare(store.mainWords, "Use this file")
    }

    // The server's code for a copy nobody shares, alone, names stalling too.
    function test_stalled_from_a_no_seeders_code_alone() {
        var list = queue()
        list[0].release.coveragePlan.diagnostics = ["no_seeders_for_12_minutes"]
        list[0].evidence.diagnostics = ["no_seeders_for_12_minutes"]
        var store = makeStore()
        apiClient.reviewsArrive(list)
        compare(rowOf(store.waiting, ironId).whyWord, "Stalled")
        var detail = ironDetail()
        detail.release.coveragePlan.diagnostics = ["no_seeders_for_12_minutes"]
        detail.evidence.diagnostics = ["no_seeders_for_12_minutes"]
        apiClient.releaseArrives(detail)
        verify(store.stalled)
        compare(store.mainWords, "Keep waiting")
        compare(rowOf(store.waiting, ironId).whyWord, "Stalled")
    }

    // The downloader's own passing state is not the server's word that a copy stalled.
    function test_the_downloader_s_passing_state_is_not_stalling() {
        var list = queue()
        var runtime = { state: "stalledDL", progress: 0.2, downloadedBytes: 1, totalBytes: 5 }
        list[1].evidence.torrentRuntime = runtime
        list[1].release.coveragePlan.torrentRuntime = runtime
        var store = makeStore({ wantedId: almanacId })
        apiClient.reviewsArrive(list)
        compare(rowOf(store.waiting, almanacId).whyWord, "Which episode?")
        var detail = almanacDetail()
        detail.evidence.torrentRuntime = runtime
        detail.release.coveragePlan.torrentRuntime = runtime
        detail.evidence.movieEvidence = { runtime: { torrent: runtime } }
        apiClient.releaseArrives(detail)
        verify(!store.stalled)
        compare(store.whyProgress, -1)
        compare(store.mainWords, "Use this file")
        compare(rowOf(store.waiting, almanacId).whyWord, "Which episode?")
        compare(technicalOf(store, "Downloader says"), ["Stalled"])      // still told as a detail
    }

    // A way is offered only when the server's policy allows it.
    function test_the_ways_follow_what_the_server_allows() {
        var store = loadedStore()                         // allowed: torrent only; the copy could use both
        compare(store.ways, [])
        compare(store.wayId, "downloaders.torrent.default")
        store.setWay("acquisition.debrid.default")
        compare(store.wayId, "downloaders.torrent.default")
        verify(press(function() { return store.approve() }))
        compare(apiClient.last("approveAcquisitionRelease").args[1].routeLogicalId, "downloaders.torrent.default")

        // No allowed list from the server: the ways the copy can use.
        var open = ironDetail()
        open.evidence.routePolicy = { policy: "any" }
        open.release.coveragePlan.routePolicy = { policy: "any" }
        verify(store.loadDetail())
        apiClient.releaseArrives(open)
        compare(store.ways, [
            { id: "downloaders.torrent.default", text: "Torrent" },
            { id: "acquisition.debrid.default", text: "Debrid service" }
        ])
    }

    // With no way to go through, "Look inside" sends nothing, as on the classic screen.
    function test_look_inside_needs_a_way() {
        var detail = almanacDetail()
        detail.release.selectedRouteLogicalId = null
        detail.release.coveragePlan.routePolicy = { allowedRoutes: [] }
        detail.evidence.routePolicy = { allowedRoutes: [] }
        detail.evidence.sourceCandidate.defaultRoute = null
        detail.evidence.sourceCandidate.supportedRoutes = []
        var store = almanacStore(detail)
        compare(store.wayId, "")
        verify(!store.canInspect)
        verify(store.canDecide)
        verify(!press(function() { return store.inspect() }))
        compare(apiClient.sent("inspectAcquisitionRelease"), 0)
        compare(store.menuItems[0], { id: "inspect", text: "Look inside the download", enabled: false })
        verify(store.loadDetail())                        // a way again
        apiClient.releaseArrives(almanacDetail())
        verify(store.canInspect)
        verify(press(function() { return store.inspect() }))
    }

    function test_the_technical_lines() {
        var store = loadedStore()
        compare(technicalOf(store, "Found as"), ["Iron.Meadow.2017.1080p.WEB.x264-STANDIN"])
        compare(technicalOf(store, "Found by"), ["Torrentio"])
        compare(technicalOf(store, "Listed on"), ["Harbour Index"])
        compare(technicalOf(store, "Where it stands"), ["Waiting for you"])
        compare(technicalOf(store, "Review"), [])        // the review mark says what the state says
        compare(technicalOf(store, "Quality"), ["1080p · English"])
        compare(technicalOf(store, "English audio"), ["Likely, the name says so"])
        compare(technicalOf(store, "Size"), ["5.9 GB"])
        compare(technicalOf(store, "People sharing it"), ["Nobody"])   // why a copy stalls: said, though other counts of 0 are left out
        compare(technicalOf(store, "Trackers"), ["3"])
        compare(technicalOf(store, "Ready on the debrid service"), ["No"])
        compare(technicalOf(store, "Torrent hash"), ["standin7afaf"])
        compare(technicalOf(store, "Sure of it"), ["Fairly"])
        compare(technicalOf(store, "Score"), ["0.88"])
        compare(technicalOf(store, "Kind of download"), ["One file"])
        compare(technicalOf(store, "How the name was read"), ["From the film's name and year"])
        compare(technicalOf(store, "Found through"), ["Magnet link"])
        compare(technicalOf(store, "Meant for"), ["The movie"])
        compare(technicalOf(store, "Downloader"), ["Torrent · Downloading · No seeders for 40 minutes."])
        compare(technicalOf(store, "Downloader says"), ["Stalled"])
        compare(technicalOf(store, "Progress"), ["37% · 2.2 of 5.9 GB"])
        compare(technicalOf(store, "Noted"), ["The download stalled", "Nobody to download from for 40 minutes"])
        // A key the server sends as null makes no line (the classic screen's empty box).
        compare(technicalOf(store, "Planned with"), [])
        compare(technicalOf(store, "Debrid service"), [])

        store.choose(almanacId)
        apiClient.releaseArrives(almanacDetail())
        compare(technicalOf(store, "Sure of it"), ["No, it needs a person to look"])
        compare(technicalOf(store, "Downloader"), ["Not sent to the downloader yet"])
        compare(technicalOf(store, "Meant for"), ["Season 1, episode 10"])
        compare(technicalOf(store, "Noted"), ["No episode number in the file name", "A month's name in the title"])
        compare(technicalOf(store, "Score"), ["63"])
        compare(technicalOf(store, "How the name was read"), ["From the show's name, season and episode"])
    }

    // Sizes count in steps of 1024, with the same figures and units as Downloads, so that one
    // download never has two sizes.
    function test_sizes_count_in_steps_of_1024_as_on_downloads() {
        var detail = ironDetail()
        detail.evidence.sourceCandidate.sizeBytes = 1073741823                // just under 1 GB
        detail.files[0].sizeBytes = 500
        detail.evidence.torrentRuntime = { state: "downloading", progress: 0.01, downloadedBytes: 13212058,
                                           totalBytes: 15784004812 }
        var store = loadedStore(detail)
        compare(store.factsWords, "1080p · 1.0 GB · Found by Torrentio")
        compare(technicalOf(store, "Size"), ["1.0 GB"])
        compare(rowOf(store.files, ironFile).metaWords, "1080p · 500 B")
        compare(technicalOf(store, "Progress"), ["1% · 12.6 MB of 14.7 GB"])
        var big = ironDetail()
        big.evidence.sourceCandidate.sizeBytes = 107374182400                 // 100 GB: no decimal
        big.files[0].sizeBytes = 1536
        verify(store.loadDetail())
        apiClient.releaseArrives(big)
        compare(technicalOf(store, "Size"), ["100 GB"])
        compare(rowOf(store.files, ironFile).metaWords, "1080p · 1.5 KB")
    }

    // The server's codes for how a name was read become plain words; one the page does not
    // know is not shown.
    function test_how_the_name_was_read_is_never_a_code() {
        var detail = ironDetail()
        detail.release.resolverKind = "anime_shoko_style"
        var store = loadedStore(detail)
        compare(technicalOf(store, "How the name was read"), ["From the anime's name and episode number"])
        var odd = ironDetail()
        odd.release.resolverKind = "something_new_style"
        odd.evidence.sourceCandidate.sourceKind = "carrier_pigeon"
        verify(store.loadDetail())
        apiClient.releaseArrives(odd)
        compare(technicalOf(store, "How the name was read"), [])
        compare(technicalOf(store, "Found through"), [])
    }

    // What the server really sends for the scheduler, the imports and the anime checks.
    function test_the_server_s_own_paths_make_lines() {
        var detail = ironDetail()
        detail.evidence.schedulerDispatch = {
            schedulerPhase: "dispatch", groupKey: "movie:iron",
            selectedPlanScore: { coveredTargetCount: 2, overfetchCount: 1, confidence: "high" },
            routeDecision: { selectedRouteLogicalId: "acquisition.debrid.default", routePolicy: "any", reason: "cached" }
        }
        detail.imports = [{
            run: { state: "completed", routeLogicalId: "downloaders.torrent.default", downloadId: "dl-77",
                   remoteReleaseId: "remote-5", retryCount: 0 },
            fileLinks: [{ link: { localPath: "/media/Iron Meadow.mkv", mediaFileId: "mf-1", movieId: "mv-2", episodeId: null,
                                  verificationState: "verified" },
                          fileHash: { hashStatus: "hashed", ed2k: "abcdef0123456789" } }]
        }]
        detail.animeVerification = { fileHashes: [], matchAttempts: [], mismatches: [
            { state: "open", confidence: "low", reason: "Other cut.", plannedTarget: { episode: 3 }, verifiedIdentity: { episode: 4 } }] }
        detail.evidence.debridRuntime = { providerName: "Home debrid", providerImplementation: "real_debrid", status: "downloading" }
        detail.evidence.resolverEvidence.reason = "The year in the name is one off."
        detail.evidence.resolverEvidence.rejectionCodes = ["year_mismatch"]
        var store = loadedStore(detail)
        compare(technicalOf(store, "Planned with"), [])          // the plan's own key is the server's, not words
        compare(technicalOf(store, "Planned way"), ["Debrid service"])
        compare(technicalOf(store, "Planned for"), ["The movie"])
        compare(technicalOf(store, "Extra episodes"), [])           // a film has no episodes
        compare(technicalOf(store, "Download id"), ["dl-77"])
        compare(technicalOf(store, "Id at the downloader"), ["remote-5"])
        compare(technicalOf(store, "File"), ["/media/Iron Meadow.mkv · Checked · ED2K abcdef012345 · File check done"])
        compare(technicalOf(store, "Library file id"), ["mf-1"])
        compare(technicalOf(store, "Library film id"), ["mv-2"])
        compare(technicalOf(store, "Library episode id"), [])
        compare(technicalOf(store, "Expected"), ["Episode 3"])
        compare(technicalOf(store, "Found"), ["Episode 4"])
        compare(technicalOf(store, "Debrid service"), ["Home debrid"])
        compare(technicalOf(store, "Debrid kind"), ["Real-Debrid"])
        compare(technicalOf(store, "Warning"), ["Year mismatch", "The year in the name is one off."])

        // A show's plan names episodes.
        var show = almanacDetail()
        show.evidence.schedulerDispatch = { groupKey: "show:almanac", selectedPlanScore: { coveredTargetCount: 2, overfetchCount: 0 },
                                            routeDecision: { selectedRouteLogicalId: "downloaders.torrent.default" } }
        store.choose(almanacId)
        apiClient.releaseArrives(show)
        compare(technicalOf(store, "Planned for"), ["2 episodes"])
        compare(technicalOf(store, "Extra episodes"), [])           // none extra: no line
        // The service's own name is not said twice.
        var same = ironDetail()
        same.evidence.debridRuntime = { providerImplementation: "real_debrid" }
        store.choose(ironId)
        verify(store.loadDetail() || store.detailLoading)
        apiClient.releaseArrives(same)
        compare(technicalOf(store, "Debrid service"), ["Real-Debrid"])
        compare(technicalOf(store, "Debrid kind"), [])
    }

    // What the download was asked for, from the server's own scope, also before it has listed
    // any episode.
    function test_the_scope_says_what_it_is_for() {
        var bare = almanacDetail()
        bare.coverage = []
        bare.evidence.targetScope = { mediaType: "series", targets: ["a", "b"], targetKeys: ["S01E09", "S01E10"],
                                      seasonNumber: 1, episodeNumbers: [9, 10] }
        var store = almanacStore(bare)
        compare(technicalOf(store, "Meant for"), ["Season 1, episodes 9 and 10"])
        compare(technicalOf(store, "Episodes asked for"), ["S01E09, S01E10"])
        // The sample server's shape: only how many.
        var counted = almanacDetail()
        counted.coverage = []
        verify(store.loadDetail())
        apiClient.releaseArrives(counted)
        compare(technicalOf(store, "Meant for"), ["1 episode"])
        compare(technicalOf(store, "Episodes asked for"), [])
        // With episodes listed, they say it.
        verify(store.loadDetail())
        var scoped = almanacDetail()
        scoped.evidence.targetScope = { targetKeys: ["S01E10"] }
        apiClient.releaseArrives(scoped)
        compare(technicalOf(store, "Meant for"), ["Season 1, episode 10"])
        compare(technicalOf(store, "Episodes asked for"), ["S01E10"])
    }

    // What the server read from each file, and why it matched each episode, are two groups of
    // the technical details: one sub-heading per file or episode, then its notes.
    function test_each_file_and_episode_has_its_notes_in_the_technical_groups() {
        var pack = almanacPack()
        pack.files[0].parsed.releaseGroup = "GRP"
        pack.files[0].path = "Winter.Almanac.S01/Winter.Almanac.S01E09.1080p.WEB.x264-GRP.mkv"
        pack.files.push({ releaseFileId: "f-sample", fileIndex: 2, path: "Sample/sample.mkv", basename: "sample.mkv",
                          sizeBytes: 1000000, selectable: false, selected: false, parsed: parsed({}), reviewReasons: [] })
        var store = almanacStore(pack)
        compare(store.technicalGroups, [
            { title: "The files", entries: [
                { heading: "Winter.Almanac.S01E09.1080p.WEB.x264-GRP.mkv", lines: [
                    { label: "The file name says", value: "S1 · E9" },
                    { label: "Packed by", value: "GRP" },
                    { label: "In the folder", value: "Winter.Almanac.S01" }
                ] },
                // The second file's only note is a sentence the server puts on every such file,
                // which tells a person nothing: it is left out, and with it the file's entry.
                { heading: "sample.mkv", lines: [
                    { label: "In the folder", value: "Sample" },
                    { label: "Can be chosen", value: "No" }
                ] }
            ] },
            { title: "The episodes", entries: [
                { heading: "S1 · E9  Thaw", lines: [
                    { label: "How it was matched", value: "One episode" },
                    { label: "Sure of it", value: "Yes" },
                    { label: "Where it stands", value: "Planned" },
                    { label: "Why", value: "File name names S01E09." }
                ] },
                // What the lines above already say ("Sure of it", "Where it stands") is not
                // said again under the episode.
                { heading: "S1 · E10  October", lines: [
                    { label: "How it was matched", value: "One episode" },
                    { label: "Why", value: "File name has no episode number; it may be S01E10 'October'." }
                ] }
            ] }
        ])
        // A file's own reason is said once, in its notes: no "Second file" line as well.
        compare(technicalOf(store, "Second file"), [])
        for (var i = 0; i < store.technical.length; ++i) {
            verify(store.technical[i].value !== "Source candidate file row created for manual review mapping.",
                   store.technical[i].label)
        }
    }

    // The film's own sample: its file's id at the provider is in the file's notes, and the
    // group of what it is for names the film, not episodes.
    function test_the_film_s_groups_and_its_file_s_id_at_the_provider() {
        var store = loadedStore()
        compare(store.technicalGroups, [
            { title: "The files", entries: [
                { heading: "Iron.Meadow.2017.1080p.WEB.x264-STANDIN.mkv", lines: [
                    { label: "Packed by", value: "STANDIN" },
                    { label: "In the folder", value: "Iron.Meadow.2017.1080p.WEB.x264-STANDIN" },
                    { label: "Id at the provider", value: "0" }
                ] }
            ] },
            { title: "The movie", entries: [
                // The film's certainty and state are the lines above: not said twice.
                { heading: "Iron Meadow", lines: [
                    { label: "How it was matched", value: "One file for the movie" },
                    { label: "Why", value: "Download stalled; a person must approve or replace this copy." }
                ] }
            ] }
        ])
        // An entry left with nothing of its own is left out, and so is its group.
        var said = ironDetail()
        delete said.coverage[0].coverage.coverageKind
        delete said.coverage[0].coverage.reason
        verify(store.loadDetail())
        apiClient.releaseArrives(said)
        compare(store.technicalGroups.map(function(group) { return group.title }), ["The files"])
        // Nothing to say: no group, and an empty list when no file or episode has notes.
        var bare = ironDetail()
        bare.files = []
        bare.coverage = []
        verify(store.loadDetail())
        apiClient.releaseArrives(bare)
        compare(store.technicalGroups, [])
    }

    // "Where it stands" is the download's own state. The review mark is sticky (it does not
    // follow the state), so it is a line of its own, and only when it says something more.
    function test_where_it_stands_is_the_download_s_own_state() {
        var store = loadedStore()
        compare(technicalOf(store, "Where it stands"), ["Waiting for you"])
        compare(technicalOf(store, "Review"), [])
        verify(press(function() { return store.inspect() }))
        var staged = ironDetail()                         // as the sample's inspect answer
        staged.reviewStatus = "inspection_requested"
        apiClient.decided(ironId, "inspect", staged)
        compare(technicalOf(store, "Where it stands"), ["Waiting for you"])
        compare(technicalOf(store, "Review"), ["Looking inside"])
        // Later the server lets it go; the mark stays as it was.
        var cancelled = ironDetail()
        cancelled.reviewStatus = "inspection_requested"
        cancelled.release.state = "cancelled"
        verify(store.loadDetail())
        apiClient.releaseArrives(cancelled)
        compare(technicalOf(store, "Where it stands"), ["Let go"])
        compare(technicalOf(store, "Review"), ["Looking inside"])
    }

    // Every code of the server's sets becomes plain words; a code nobody mapped shows with
    // spaces only when none of its words is one of the server's inner words.
    function test_no_code_and_no_inner_word_in_the_technical_details() {
        var detail = ironDetail()
        detail.release.state = "candidate"
        detail.release.releaseKind = "multi_episode"
        detail.imports = [
            { run: { state: "importing", mismatchClass: "release_group_mismatch" },
              fileLinks: [{ link: { localPath: "/media/a.mkv", verificationState: "verified", mismatchClass: "size_differs" },
                            fileHash: { hashStatus: "invalidated" } }] },
            { run: { state: "mismatched" } }
        ]
        detail.animeVerification = { fileHashes: [{}], matchAttempts: [], mismatches: [
            { state: "open", confidence: "low", reason: "Other cut.",
              plannedTarget: { seasonNumber: 1, episodeNumber: 3, targetId: "t-1" },
              verifiedIdentity: { episodeNumber: 4, candidateFingerprint: "x1" } },
            { state: "resolved" }, { state: "ignored" }] }
        detail.evidence.debridRuntime = { providerImplementation: "real_debrid", status: "waiting_files_selection",
                                          remoteStatus: "candidate_pruned", fallbackState: "slot_full", failureClass: "too_slow" }
        detail.evidence.resolverEvidence.rejectionCodes = ["year_mismatch", "parse_failed"]
        detail.evidence.diagnostics = ["download_stalled", "manifest_missing", "odd_thing"]
        detail.evidence.torrentRuntime.state = "forcedDL"
        detail.coverage[0].coverage.coverageKind = "hash_verified"
        detail.files[0].parsed.releaseGroup = null
        var store = loadedStore(detail)
        compare(technicalOf(store, "Where it stands"), ["Found, not yet checked"])
        compare(technicalOf(store, "Kind of download"), ["Several episodes in one file"])
        compare(technicalOf(store, "Adding to the library"), ["Being added to the library", "Did not match what was expected"])
        compare(technicalOf(store, "File"), ["/media/a.mkv · Checked · Size differs · File check out of date"])
        compare(technicalOf(store, "File checks"), ["1 checked · 3 did not match"])
        compare(technicalOf(store, "Did not match"), ["Still open · Not sure · Other cut.", "Settled", "Set aside"])
        compare(technicalOf(store, "Expected"), ["Season number 1 · Episode number 3"])
        compare(technicalOf(store, "Found"), ["Episode number 4"])
        compare(technicalOf(store, "Debrid service"), ["Real-Debrid"])
        compare(technicalOf(store, "Debrid state"), ["Waiting files selection"])
        compare(technicalOf(store, "Debrid says"), [])
        compare(technicalOf(store, "Fallback"), [])
        compare(technicalOf(store, "Debrid problem"), ["Too slow"])
        compare(technicalOf(store, "Warning"), ["Year mismatch"])
        compare(technicalOf(store, "Noted"), ["The download stalled", "Odd thing"])
        compare(technicalOf(store, "Downloader says"), ["Downloading, forced"])
        compare(store.technicalGroups[1].entries[0].lines[0], { label: "How it was matched", value: "Matched by a file check" })
        // An unknown kind of download says nothing.
        var odd = ironDetail()
        odd.release.releaseKind = "unknown"
        verify(store.loadDetail())
        apiClient.releaseArrives(odd)
        compare(technicalOf(store, "Kind of download"), [])
        verify(store.loadDetail())
        apiClient.releaseArrives(detail)
        checkPlain(store, ["Other cut.", "Download stalled at 37% with no seeders. Approve it to keep waiting, or find another copy.",
                           "Download stalled; a person must approve or replace this copy.", "No seeders for 40 minutes."])
    }
    // Every label and value of the technical details, read as a person would: no code, no inner
    // word, nothing empty. The server's own sentences are named by the test.
    function checkPlain(store, sentences) {
        var inner = ["candidate", "release", "manifest", "resolver", "scheduler", "fingerprint", "import", "intent",
                     "subscription", "slot", "payload", "parse", "overfetch", "acquisition", "target", "coverage"]
        var pairs = store.technical.slice()
        for (var g = 0; g < store.technicalGroups.length; ++g) {
            var group = store.technicalGroups[g]
            pairs.push({ label: "group", value: group.title })
            for (var e = 0; e < group.entries.length; ++e) {
                pairs.push({ label: "heading", value: group.entries[e].heading })
                pairs = pairs.concat(group.entries[e].lines)
            }
        }
        for (var i = 0; i < pairs.length; ++i) {
            var label = String(pairs[i].label)
            var value = String(pairs[i].value)
            verify(value !== "" && value !== "undefined" && value !== "null", label + " is empty")
            var words = [label]
            if (sentences.indexOf(value) < 0) words.push(value)
            for (var w = 0; w < words.length; ++w) {
                var said = words[w].toLowerCase()
                verify(said.indexOf("_") < 0, "\"" + words[w] + "\" has a code")
                for (var k = 0; k < inner.length; ++k) {
                    verify(said.indexOf(inner[k]) < 0, "\"" + words[w] + "\" says " + inner[k])
                }
            }
        }
    }

    // An anime mismatch as the server writes it: its reasons and the identity it found are
    // codes, and none reaches the page as one.
    function test_an_anime_mismatch_carries_no_code() {
        var detail = ironDetail()
        detail.animeVerification = { fileHashes: [{}], matchAttempts: [], mismatches: [
            { state: "open", confidence: "high", reason: "hash_identity_disagrees_with_plan",
              plannedTarget: { seasonNumber: 1, episodeNumber: 3 },
              verifiedIdentity: { lookupKey: "ed2k:abc:123", anidbEpisodeId: 77, episodeType: "regular",
                                  episodeNumber: 4, percentageStart: 0, percentageEnd: 100, episodeOrder: 1,
                                  provider: "anidb", confidence: "high" } },
            { state: "open", confidence: "medium", reason: "verified_episode_not_in_planned_targets" },
            { state: "open", reason: "odd_new_reason" }] }
        var store = loadedStore(detail)
        compare(technicalOf(store, "Did not match"), [
            "Still open · Sure · The file check found another episode than planned",
            "Still open · Fairly sure · The file check found an episode that was not asked for",
            "Still open · Odd new reason"])
        compare(technicalOf(store, "Found"), [
            "Episode type Regular · Episode number 4 · Percentage start 0 · Percentage end 100 · Episode order 1"
            + " · Checked with: AniDB · Sure of it: Yes"])
        checkPlain(store, ["Download stalled at 37% with no seeders. Approve it to keep waiting, or find another copy.",
                           "Download stalled; a person must approve or replace this copy.", "No seeders for 40 minutes."])
    }

    // A film's plan names no episodes, and a count of 0 is left out.
    function test_a_film_s_plan_has_no_episodes_and_no_count_is_zero() {
        var detail = ironDetail()
        detail.coverage = []                              // no rows yet: still a film
        detail.evidence.schedulerDispatch = { groupKey: "movie:iron", selectedPlanScore: { coveredTargetCount: 1, overfetchCount: 1 } }
        var store = loadedStore(detail)
        compare(technicalOf(store, "Planned for"), ["The movie"])
        compare(technicalOf(store, "Extra episodes"), [])
        compare(technicalOf(store, "Extra files"), [])
        compare(technicalOf(store, "Meant for"), ["The movie"])
        compare(store.missingWords, "Choose a file for the movie.")
        var show = almanacDetail()
        show.evidence.schedulerDispatch = { selectedPlanScore: { coveredTargetCount: 0, overfetchCount: 0 } }
        show.evidence.debridRuntime = { providerName: "Home debrid", selectedFileCount: 0, skippedFileCount: 2 }
        store.choose(almanacId)
        apiClient.releaseArrives(show)
        compare(technicalOf(store, "Planned for"), [])
        compare(technicalOf(store, "Extra episodes"), [])
        compare(technicalOf(store, "Files picked there"), [])
        compare(technicalOf(store, "Files left out there"), ["2"])
    }

    // A decision's answer with no detail in it: the decided pane is made from what the store
    // knew of the download (its row and its last detail), never "A download".
    function test_an_answer_without_a_detail_is_shown_from_what_was_known() {
        var store = loadedStore()
        verify(press(function() { return store.approve() }))
        apiClient.decided(ironId, "approve")
        apiClient.says({ acquisitionReviewReleases: [queue()[1]] })
        compare(store.chosenId, almanacId)
        var row = rowOf(store.decidedNow, ironId)
        compare(row.title, "Iron Meadow")
        compare(row.whatWords, "Movie · 2017")
        store.choose(ironId)
        verify(store.chosenDecided)
        compare(store.title, "Iron Meadow")
        compare(store.whatWords, "Movie · 2017")
        compare(technicalOf(store, "Found as"), ["Iron.Meadow.2017.1080p.WEB.x264-STANDIN"])
        compare(technicalOf(store, "Downloader"), ["Torrent · Downloading · No seeders for 40 minutes."])
        compare(rowOf(store.files, ironFile).name, "Iron.Meadow.2017.1080p.WEB.x264-STANDIN.mkv")
    }

    // A decided download is read-only: no "Check the files again", whatever its answer holds.
    function test_a_decided_download_offers_no_file_check_again() {
        var store = loadedStore()
        verify(press(function() { return store.approve() }))
        var answer = approvedIronAt("2026-11-20T18:00:00Z")
        answer.animeVerification = { fileHashes: [], matchAttempts: [{}], mismatches: [{ state: "open" }] }
        answer.imports = [{ run: { state: "pending" } }]
        apiClient.decided(ironId, "approve", answer)
        apiClient.says({ acquisitionReviewReleases: [queue()[1]] })
        store.choose(ironId)
        verify(store.chosenDecided)
        verify(!store.canRetryVerification)
        verify(!store.canRetryImport)
    }

    function test_imports_checks_and_plans_show_in_the_technical_lines() {
        var detail = ironDetail()
        detail.imports = [{ run: { state: "blocked", routeLogicalId: "downloaders.torrent.default", retryCount: 1,
                                   stateReason: "Hash mismatch." },
                            files: [{ link: { localPath: "/media/Iron Meadow.mkv", verificationState: "pending" } }] }]
        detail.animeVerification = { fileHashes: [{}], matchAttempts: [{}, {}], mismatches: [{ state: "failed", confidence: "low", reason: "Other cut." }] }
        detail.evidence.schedulerDispatch = { groupKey: "movie:iron", selectedPlanScore: { coveredTargetCount: 1, overfetchCount: 0 },
                                              routeDecision: { selectedRouteLogicalId: "downloaders.torrent.default" } }
        var store = loadedStore(detail)
        verify(store.canRetryImport)
        verify(store.canRetryVerification)
        compare(technicalOf(store, "Adding to the library"), ["Held back · Torrent · tried 2 times · Hash mismatch."])
        compare(technicalOf(store, "File"), ["/media/Iron Meadow.mkv · Waiting"])
        compare(technicalOf(store, "File checks"), ["1 checked · 2 tries to match · 1 did not match"])
        compare(technicalOf(store, "Did not match"), ["Failed · Not sure · Other cut."])
        compare(technicalOf(store, "Planned with"), [])          // the plan's own key is the server's, not words
        compare(technicalOf(store, "Planned for"), ["The movie"])
        compare(technicalOf(store, "Planned way"), ["Torrent"])
    }

    function test_no_word_a_person_sees_names_the_server_s_parts() {
        var store = loadedStore()
        var seen = []
        function collect() {
            seen.push(store.title, store.whatWords, store.foundAs, store.factsWords, store.whyWords, store.mainWords,
                      store.missingWords, store.usedWords)
            var i
            for (i = 0; i < store.waiting.count; ++i) {
                var w = store.waiting.get(i)
                seen.push(w.title, w.whatWords, w.whyWord, w.whyLabel)
            }
            for (i = 0; i < store.files.count; ++i) {
                var f = store.files.get(i)
                seen.push(f.name, f.metaWords, f.targetWords, f.refusedWords)
                var picks = store.targetChoices(f.id)
                for (var p = 0; p < picks.length; ++p) seen.push(picks[p].text, picks[p].tag)
            }
            for (i = 0; i < store.adds.count; ++i) {
                var a = store.adds.get(i)
                seen.push(a.title, a.fileWords, a.refusedWords)
            }
            for (i = 0; i < store.ways.length; ++i) seen.push(store.ways[i].text)
            notes(store.technical)
            for (i = 0; i < store.technicalGroups.length; ++i) {
                var group = store.technicalGroups[i]
                seen.push(group.title)
                for (var e = 0; e < group.entries.length; ++e) {
                    seen.push(group.entries[e].heading)
                    notes(group.entries[e].lines)
                }
            }
            for (i = 0; i < store.files.count; ++i) seen.push(store.files.get(i).moreWords)
            for (i = 0; i < store.decidedNow.count; ++i) {
                var d = store.decidedNow.get(i)
                seen.push(d.title, d.whatWords, d.decidedWords)
            }
            seen.push(store.decidedWords, store.wayHelpWords, store.lookingWords)
        }
        // A sentence the server wrote for people may be shown as its own words (a file's own
        // review reason in the sample names a "candidate"): only labels and the page's own words
        // are checked for those.
        var serverSentences = ["Source candidate file row created for manual review mapping."]
        function notes(list) {
            for (var n = 0; n < (list || []).length; ++n) {
                seen.push(list[n].label)
                if (serverSentences.indexOf(list[n].value) < 0) seen.push(list[n].value)
            }
        }
        collect()
        store.choose(almanacId)
        apiClient.releaseArrives(almanacDetail())
        collect()
        store.choose(ironId)
        store.choose(almanacId)
        apiClient.releaseArrives(almanacPack())
        store.setTarget(thawFile, octoberTarget)          // refused: its name says episode 9
        store.setFile(thawTarget, almanacFile)            // one file for two episodes
        collect()
        // What was decided, chosen again.
        verify(press(function() { return store.approve() }))
        var answered = almanacPack()
        answered.release.state = "ready"
        answered.files[1].selected = true
        apiClient.decided(almanacId, "approve", answered)
        apiClient.says({ acquisitionReviewReleases: [queue()[0]] })
        store.choose(almanacId)
        verify(store.chosenDecided)
        collect()
        seen.push(store.listLoadingWords, store.listFailedWords, store.emptyWords, store.emptyDetailWords,
                  store.detailLoadingWords, store.detailFailedWords, store.goneWords, store.unsureWords,
                  store.noFilesWords, store.noFileWords)
        for (var j = 0; j < seen.length; ++j) {
            var said = String(seen[j]).toLowerCase()
            var names = ["acquisition", "release", "candidate", "target", "coverage", "manifest", "resolver", "scheduler",
                         "fingerprint", "import", "intent", "subscription", "slot", "payload", "parse", "overfetch"]
            for (var k = 0; k < names.length; ++k) {
                verify(said.indexOf(names[k]) < 0, "\"" + seen[j] + "\" says " + names[k])
            }
        }
    }

    // ---- what the person chose ----

    function test_the_suggestions_are_filled_in_and_sorted() {
        var store = almanacStore(almanacPack())
        compare(store.files.count, 2)
        compare(store.adds.count, 2)
        compare(store.adds.keyAt(0), thawTarget)          // in episode order, not the server's
        compare(store.adds.keyAt(1), octoberTarget)
        var thaw = rowOf(store.files, thawFile)
        verify(thaw.use)
        verify(!thaw.unsure)
        compare(thaw.targetWords, "S1 · E9  Thaw")
        var october = rowOf(store.files, almanacFile)
        verify(october.use)
        verify(october.unsure)
        compare(october.targetId, octoberTarget)
        compare(october.targetWords, "S1 · E10  October")
        verify(october.suggested)
        compare(store.targetChoices(almanacFile), [
            { id: "", text: "Not part of this", tag: "" },
            { id: thawTarget, text: "S1 · E9  Thaw", tag: "Used by the other file" },
            { id: octoberTarget, text: "S1 · E10  October", tag: "Suggested" }
        ])
        compare(rowOf(store.adds, octoberTarget).fileWords, "Winter.Almanac.September.1080p.WEB.x264-STANDIN.mkv")
        compare(store.mainWords, "Use these files")
        verify(store.canUse)
        compare(store.missingWords, "")
    }

    function test_choices_change_only_the_person_s_own_and_are_kept() {
        var store = almanacStore(bothWays(almanacDetail()))
        compare(apiClient.calls.filter(function(one) { return one.name.indexOf("Acquisition") >= 0 && one.name.indexOf("fetch") !== 0 }).length, 0)
        verify(store.setTarget(almanacFile, octoberTarget))
        var file = rowOf(store.files, almanacFile)
        verify(file.use)                                  // giving it an episode ticks it
        compare(file.targetWords, "S1 · E10  October")
        verify(!file.suggested)                           // the person's own now
        compare(rowOf(store.adds, octoberTarget).fileId, almanacFile)
        verify(store.canUse)
        store.setWay("acquisition.debrid.default")
        compare(store.wayId, "acquisition.debrid.default")
        // Nothing was sent: the choice is the person's until they decide.
        compare(apiClient.sent("approveAcquisitionRelease"), 0)

        function kept(why) {
            var row = rowOf(store.files, almanacFile)
            verify(row.use, why)
            compare(row.targetId, octoberTarget, why)
            compare(store.wayId, "acquisition.debrid.default", why)
            verify(store.canUse, why)
        }
        apiClient.says({ acquisitionReviewReleases: queue() })
        kept("a list refresh")
        verify(store.loadDetail())
        apiClient.releaseArrives(bothWays(almanacDetail()))
        kept("a detail arriving again")
        store.choose(ironId)
        compare(store.title, "Iron Meadow")
        store.choose(almanacId)
        kept("choosing another and coming back")
        apiClient.releaseArrives(bothWays(almanacDetail()))
        kept("its detail after coming back")
    }

    function test_new_files_after_look_inside_take_the_server_s_suggestion() {
        var store = almanacStore()
        verify(store.setUse(almanacFile, true))
        // "Look inside" found a second file, which the server suggests is episode 9.
        apiClient.releaseArrives(almanacPack())
        var thaw = rowOf(store.files, thawFile)
        verify(thaw.use)
        compare(thaw.targetId, thawTarget)
        verify(thaw.suggested)
        verify(rowOf(store.files, almanacFile).use)       // still the person's own tick
    }

    function test_unticking_takes_the_file_from_every_episode() {
        var store = almanacStore(almanacPack())
        verify(store.setFile(octoberTarget, almanacFile))
        verify(store.setFile(thawTarget, almanacFile))     // one file for two episodes
        var shared = rowOf(store.files, almanacFile)
        compare(shared.targetId, thawTarget)
        compare(shared.targetWords, "S1 · E9  Thaw")
        compare(shared.moreTargets, 1)
        compare(rowOf(store.adds, thawTarget).fileId, almanacFile)
        compare(rowOf(store.adds, octoberTarget).fileId, almanacFile)
        // The other file, still ticked, has no episode now.
        compare(rowOf(store.files, thawFile).targetWords, "")
        verify(!store.canUse)
        compare(store.missingWords, "Choose what the first file is, or untick it.")

        verify(store.setUse(almanacFile, false))
        var unticked = rowOf(store.files, almanacFile)
        verify(!unticked.use)
        compare(unticked.targetId, "")
        compare(unticked.targetWords, "Not part of this")
        compare(rowOf(store.adds, thawTarget).fileId, "")
        compare(rowOf(store.adds, octoberTarget).fileWords, "No file chosen")
        compare(store.fileChoices(octoberTarget), [{ id: thawFile, text: "Winter.Almanac.S01E09.1080p.WEB.x264-GRP.mkv" }])
        // Ticking it again gives it no episode back: the person took it away.
        verify(store.setUse(almanacFile, true))
        compare(rowOf(store.files, almanacFile).targetId, "")
    }

    // A file with one episode moves to the one picked; a file with several never loses one
    // silently: the picked one is added.
    function test_the_file_picker_moves_one_and_never_takes_others_silently() {
        var store = almanacStore(almanacPack())
        verify(store.setTarget(thawFile, octoberTarget) === false)   // refused by its name; nothing moves
        verify(store.setUse(thawFile, false))
        verify(store.setTarget(almanacFile, thawTarget))             // one episode: it moves
        var moved = rowOf(store.files, almanacFile)
        compare(moved.targetId, thawTarget)
        compare(moved.moreTargets, 0)
        compare(moved.moreWords, "")
        compare(rowOf(store.adds, octoberTarget).fileId, "")

        verify(store.setFile(octoberTarget, almanacFile))            // now two episodes
        var shared = rowOf(store.files, almanacFile)
        compare(shared.moreTargets, 1)
        compare(shared.moreWords, "+1 more episode")
        // Its picker marks both episodes it holds.
        compare(store.targetChoices(almanacFile), [
            { id: "", text: "Not part of this", tag: "" },
            { id: thawTarget, text: "S1 · E9  Thaw", tag: "This file" },
            { id: octoberTarget, text: "S1 · E10  October", tag: "This file" }
        ])
        // Picking one it holds takes none away.
        verify(store.setTarget(almanacFile, octoberTarget))
        compare(rowOf(store.adds, thawTarget).fileId, almanacFile)
        compare(rowOf(store.adds, octoberTarget).fileId, almanacFile)
        // One episode's file can be taken away alone.
        verify(store.setFile(thawTarget, ""))
        compare(rowOf(store.adds, thawTarget).fileId, "")
        compare(rowOf(store.adds, octoberTarget).fileId, almanacFile)
        verify(rowOf(store.files, almanacFile).use)
        compare(rowOf(store.files, almanacFile).moreWords, "")
        // "Not part of this" unticks it.
        verify(store.setTarget(almanacFile, ""))
        verify(!rowOf(store.files, almanacFile).use)
        compare(rowOf(store.adds, octoberTarget).fileId, "")
    }

    function test_a_file_with_three_episodes_says_two_more() {
        var pack = almanacPack()
        var third = octoberRow(almanacFile)
        third.coverage = Object.assign({}, third.coverage, { targetId: "t-11", state: "planned" })
        third.target = Object.assign({}, third.target, { targetId: "t-11", targetKey: "S01E11", title: "November", episodeNumber: 11 })
        pack.coverage.push(third)
        var store = almanacStore(pack)
        verify(store.setFile(thawTarget, almanacFile))
        verify(store.setFile(octoberTarget, almanacFile))
        verify(store.setFile("t-11", almanacFile))
        compare(rowOf(store.files, almanacFile).moreWords, "+2 more episodes")
    }

    function test_a_file_whose_name_says_another_episode_is_refused() {
        var store = almanacStore(almanacPack())
        verify(!store.setTarget(thawFile, octoberTarget))
        var thaw = rowOf(store.files, thawFile)
        compare(thaw.refusedWords, "The file name says S1 · E9, not S1 · E10.")
        compare(thaw.targetId, thawTarget)                // the picker shows what would be sent
        compare(rowOf(store.adds, octoberTarget).fileId, almanacFile)
        verify(!store.setFile(octoberTarget, thawFile))
        compare(rowOf(store.adds, octoberTarget).refusedWords, "The file name says S1 · E9, not S1 · E10.")
        compare(rowOf(store.adds, octoberTarget).fileId, almanacFile)
        // A choice that is taken clears the words beside that row.
        verify(store.setTarget(thawFile, thawTarget))
        compare(rowOf(store.files, thawFile).refusedWords, "")
        verify(store.setFile(octoberTarget, almanacFile))
        compare(rowOf(store.adds, octoberTarget).refusedWords, "")
        // What goes out is what the pickers show.
        press(function() { return store.approve() })
        compare(apiClient.last("approveAcquisitionRelease").args[1].mappings.map(function(one) {
            return one.targetId + "=" + one.releaseFileId }), [thawTarget + "=" + thawFile, octoberTarget + "=" + almanacFile])
    }

    // ---- the main button ----

    function test_the_main_button_in_each_case() {
        var store = almanacStore(almanacPack())
        compare(store.mainWords, "Use these files")
        verify(store.canUse)                              // all chosen

        verify(store.setUse(almanacFile, false))
        compare(store.mainWords, "Use this file")
        verify(store.canUse)

        verify(store.setUse(thawFile, false))
        compare(store.mainWords, "Use these files")
        verify(!store.canUse)                             // nothing chosen
        compare(store.missingWords, "Choose a file for at least one episode.")

        verify(store.setUse(almanacFile, true))
        compare(store.missingWords, "Choose what the second file is, or untick it.")
        verify(!store.canUse)

        // A download with no file list yet can be used as it is.
        var bare = almanacDetail()
        bare.files = []
        store.choose(ironId)
        store.choose(almanacId)
        apiClient.releaseArrives(bare)
        verify(!store.hasFiles)
        compare(store.noFilesWords, "Elixir has not looked inside this download yet.")
        compare(store.mainWords, "Use this download")
        verify(store.canUse)
        compare(store.missingWords, "")

        // The film: one file for the movie.
        store.choose(ironId)
        verify(store.setUse(ironFile, false))
        compare(store.missingWords, "Choose a file for the movie.")
        verify(!store.canUse)
    }

    function test_a_download_that_no_longer_waits_cannot_be_used() {
        var store = loadedStore()
        var gone = ironDetail()
        gone.release.state = "cancelled"
        verify(store.loadDetail())
        apiClient.releaseArrives(gone)
        verify(!store.editable)
        verify(!store.canUse)
        compare(store.missingWords, "")
    }

    function test_the_ways_only_when_there_is_a_choice() {
        var detail = ironDetail()
        detail.evidence.routePolicy = { policy: "any" }
        detail.release.coveragePlan.routePolicy = { policy: "any" }
        detail.evidence.sourceCandidate.supportedRoutes = ["downloaders.torrent.default"]
        var store = loadedStore(detail)
        compare(store.ways, [])
        compare(store.wayId, "downloaders.torrent.default")
        verify(store.loadDetail())
        apiClient.releaseArrives(bothWays(ironDetail()))
        compare(store.ways.length, 2)
        compare(store.ways[0].text, "Torrent")
        compare(store.ways[1].text, "Debrid service")
        store.setWay("nonsense")                          // a way it does not offer is not taken
        compare(store.wayId, "downloaders.torrent.default")
    }

    // ---- the senders ----

    function test_approve_sends_what_today_s_screen_sends() {
        var store = almanacStore(bothWays(almanacPack()))
        verify(store.setUse(almanacFile, false))
        store.setWay("acquisition.debrid.default")
        verify(press(function() { return store.approve() }))
        var call = apiClient.last("approveAcquisitionRelease")
        verify(call.ticket !== 0)
        compare(call.args[0], almanacId)
        compare(call.args[1], {
            routeLogicalId: "acquisition.debrid.default",
            selectedReleaseFileIds: [thawFile],
            skippedReleaseFileIds: [almanacFile],
            mappings: [{ targetId: thawTarget, releaseFileId: thawFile, coverageKind: "manual_override",
                         confidence: "high", reason: "Approved in acquisition review." }],
            reason: "Approved from the Elixir acquisition review UI."
        })
    }

    function test_approve_with_no_file_list_sends_nothing_of_files() {
        var bare = almanacDetail()
        bare.files = []
        var store = almanacStore(bare)
        verify(press(function() { return store.approve() }))
        compare(apiClient.last("approveAcquisitionRelease").args[1], {
            routeLogicalId: "downloaders.torrent.default", selectedReleaseFileIds: [], skippedReleaseFileIds: [],
            mappings: [], reason: "Approved from the Elixir acquisition review UI."
        })
    }

    function test_inspect_reject_and_the_retries_send_what_today_s_screen_sends() {
        var store = loadedStore()
        verify(press(function() { return store.inspect() }))
        compare(apiClient.last("inspectAcquisitionRelease").args, [ironId,
            { routeLogicalId: "downloaders.torrent.default", reason: "Inspect files before manual approval." }])

        verify(!press(function() { return store.reject("  ", "") }))      // a reason is needed
        compare(apiClient.sent("rejectAcquisitionRelease"), 0)
        verify(press(function() { return store.reject("It is the wrong episode", "  Not the cut I wanted. ") }))
        compare(apiClient.last("rejectAcquisitionRelease").args, [ironId,
            { reason: "It is the wrong episode", note: "Not the cut I wanted.", targetPolicy: "pending" }])
        compare(store.wrongReason, "It is the wrong episode")             // kept for this download

        var modes = ["same_release", "import", "verification", "source_discovery", "source_discovery"]
        var also = [true, false, false, false, true]
        for (var i = 0; i < modes.length; ++i) {
            verify(press(function() { return store.retry(modes[i], also[i]) }))
            // No reason key: the server keeps its own default reason.
            compare(apiClient.last("retryAcquisitionRelease").args, [ironId,
                { mode: modes[i], clearSuppression: modes[i] === "source_discovery" && also[i] }], modes[i])
            verify(!("reason" in apiClient.last("retryAcquisitionRelease").args[1]), modes[i])
        }
        verify(store.alsoTurnedDown)
        verify(!store.retry("everything", false))
        compare(apiClient.sent("retryAcquisitionRelease"), 5)
    }

    function test_nothing_is_sent_before_the_detail_is_in() {
        var store = makeStore()
        apiClient.reviewsArrive(queue())
        verify(!store.approve())
        verify(!store.inspect())
        compare(apiClient.sent("approveAcquisitionRelease") + apiClient.sent("inspectAcquisitionRelease"), 0)
    }

    // ---- the answers ----

    function approvedIron() {
        var detail = ironDetail()
        detail.release.state = "ready"
        detail.release.stateReason = "Approved by acquisition release review."
        detail.files[0].selected = true
        detail.coverage[0].coverage.state = "selected"
        detail.coverage[0].coverage.coverageKind = "manual_override"
        detail.counts = counts({ selectedFileCount: 1, selectedCoverageCount: 1, reviewRequiredCoverageCount: 0, activeJobCount: 1 })
        detail.reviewStatus = "approved"
        return detail
    }

    function test_approval_says_what_the_answer_says_and_the_next_is_chosen() {
        var store = loadedStore()
        verify(press(function() { return store.approve() }))
        apiClient.decided(ironId, "approve", approvedIron())
        compare(decidedSpy.count, 1)
        compare(decidedSpy.signalArguments[0][0], ironId)
        compare(decidedSpy.signalArguments[0][1], "approve")
        compare(decidedSpy.signalArguments[0][2], "Going ahead with 1 file for the movie.")
        compare(store.usedWords, "Going ahead with 1 file for the movie.")
        verify(!store.canUse)                             // no longer waiting
        // The client asks for the list by itself; the download has left it.
        apiClient.says({ acquisitionReviewReleases: [queue()[1]] })
        compare(store.chosenId, almanacId)
        verify(!store.chosenGone)
        compare(apiClient.last("fetchAcquisitionRelease").args[0], almanacId)
    }

    function test_the_words_of_each_decision() {
        var pack = almanacPack()
        var answered = almanacPack()
        answered.counts = counts({ fileCount: 2, selectedFileCount: 2, selectedCoverageCount: 2 })
        var store = almanacStore(pack)
        verify(press(function() { return store.approve() }))
        apiClient.decided(almanacId, "approve", answered)
        compare(decidedSpy.signalArguments[0][2], "Going ahead with 2 files for 2 episodes.")

        var cases = [
            // the answer in this test lists only the server's placeholder: the files come later
            [function() { return store.inspect() }, "inspect", "inspect", "Elixir is looking inside this download. Press “Check again” in a moment to see its files."],
            [function() { return store.reject("Something else", "") }, "reject", "reject", "Marked as the wrong download. Elixir keeps looking."],
            [function() { return store.retry("source_discovery", false) }, "retry", "source_discovery", "This copy was let go. Elixir is looking for another."],
            [function() { return store.retry("same_release", false) }, "retry", "same_release", "Elixir is trying this download again."],
            [function() { return store.retry("import", false) }, "retry", "import", "Elixir is trying to add it to your library again."],
            [function() { return store.retry("verification", false) }, "retry", "verification", "Elixir is checking the files again."]
        ]
        for (var i = 0; i < cases.length; ++i) {
            decidedSpy.clear()
            verify(press(cases[i][0]))
            apiClient.decided(almanacId, cases[i][1], almanacDetail())
            compare(decidedSpy.count, 1, cases[i][2])
            compare(decidedSpy.signalArguments[0][1], cases[i][2])
            compare(decidedSpy.signalArguments[0][2], cases[i][3])
        }
    }

    // After "Look inside" the files come later: the pane says so in place of "not looked inside
    // yet" until a detail with files comes.
    function test_look_inside_says_to_check_again() {
        var bare = almanacDetail()
        bare.files = []
        var store = almanacStore(bare)
        verify(!store.lookingInside)
        verify(press(function() { return store.inspect() }))
        var staged = almanacDetail()
        staged.files = []
        staged.release.state = "inspection_requested"
        decidedSpy.clear()
        apiClient.decided(almanacId, "inspect", staged)
        verify(store.lookingInside)
        compare(store.lookingWords, "Elixir is looking inside this download. Press “Check again” in a moment to see its files.")
        // The answer lists no files yet, so the words of the answer say to check again too.
        compare(decidedSpy.signalArguments[0][2], store.lookingWords)
        // Another download is not looking inside.
        store.choose(ironId)
        verify(!store.lookingInside)
        store.choose(almanacId)
        verify(store.lookingInside)
        apiClient.releaseArrives(almanacPack())            // the files have come
        verify(!store.lookingInside)
    }

    // The server's placeholder for the copy is shown and paired as a file, but it is not a file
    // it has listed: "Look inside" is not yet done, and its answer says to check again until a
    // real file is listed.
    function test_the_server_s_placeholder_file_is_not_a_listed_file() {
        var store = almanacStore()
        verify(store.hasFiles)
        compare(store.files.count, 1)
        compare(store.mainWords, "Use this file")
        verify(!store.lookingInside)
        compare(store.menuItems[0], { id: "inspect", text: "Look inside the download", enabled: true })
        verify(press(function() { return store.inspect() }))
        decidedSpy.clear()
        apiClient.decided(almanacId, "inspect", almanacDetail())    // still only the placeholder
        compare(decidedSpy.signalArguments[0][2], store.lookingWords)
        verify(store.lookingInside)
        verify(store.hasFiles)
        compare(store.menuItems[0].text, "Look inside the download")
        // A real file listed: no more looking, and the answer to another look says so.
        verify(store.loadDetail())
        apiClient.releaseArrives(almanacPack())
        verify(!store.lookingInside)
        compare(store.menuItems[0].text, "Look inside the download again")
        verify(press(function() { return store.inspect() }))
        decidedSpy.clear()
        apiClient.decided(almanacId, "inspect", almanacPack())
        compare(decidedSpy.signalArguments[0][2], store.lookedWords)
        // Either of the server's two marks makes a placeholder.
        var byRaw = almanacDetail()
        delete byRaw.files[0].providerMetadata
        var byMark = almanacDetail()
        byMark.files[0].raw = null
        var marks = [byRaw, byMark]
        for (var i = 0; i < marks.length; ++i) {
            verify(store.loadDetail())
            apiClient.releaseArrives(marks[i])
            compare(store.menuItems[0].text, "Look inside the download", "mark " + i)
            verify(store.lookingInside, "mark " + i)
        }
    }

    // The words under the way's picker, only when there is a choice.
    function test_the_way_s_help_words() {
        var store = loadedStore()
        compare(store.wayHelpWords, "")
        verify(store.loadDetail())
        apiClient.releaseArrives(bothWays(ironDetail()))
        compare(store.wayHelpWords, "Elixir picked the one that suits this copy. You can choose another.")
    }

    function test_an_answer_for_one_left_is_said_and_one_not_sent_here_is_not() {
        var store = loadedStore()
        verify(press(function() { return store.approve() }))
        store.choose(almanacId)
        apiClient.releaseArrives(almanacDetail())
        // The one left: its answer is said, and its detail is not shown over the chosen one.
        apiClient.decided(ironId, "approve", approvedIron())
        compare(decidedSpy.count, 1)
        compare(decidedSpy.signalArguments[0][0], ironId)
        compare(decidedSpy.signalArguments[0][2], "Going ahead with 1 file for the movie.")
        compare(store.titleFor(ironId), "Iron Meadow")
        compare(store.title, "Winter Almanac")
        compare(store.usedWords, "")
        compare(store.chosenId, almanacId)
        decidedSpy.clear()
        // A decision another page sent for the chosen one: its detail is taken, no words said.
        var other = almanacDetail()
        other.release.stateReason = "Inspecting release files before approval."
        apiClient.acquisitionReviewActionCompleted(almanacId, "inspect", other)
        compare(decidedSpy.count, 0)
        compare(store.whyWords, "Inspecting release files before approval.")
    }

    function test_a_download_that_leaves_by_itself() {
        var store = loadedStore()
        verify(store.setUse(ironFile, false))
        apiClient.says({ acquisitionReviewReleases: [queue()[1]] })
        verify(store.chosenGone)
        compare(store.chosenId, ironId)                   // not moved on
        compare(store.goneWords, "This download is no longer waiting.")
        verify(store.detailLoaded)
        compare(store.title, "Iron Meadow")               // the detail stays as it was
        compare(store.files.count, 1)
        verify(!store.canUse)
        verify(!store.approve())
        compare(apiClient.sent("fetchAcquisitionRelease"), 1)
        // If it comes back, it waits again.
        apiClient.says({ acquisitionReviewReleases: queue() })
        verify(!store.chosenGone)
        verify(!store.canUse)
        compare(store.missingWords, "Choose a file for the movie.")
        verify(store.setTarget(ironFile, movieTarget))
        verify(store.canUse)
    }

    // The frame's own look can come before the decision's answer, already without the download.
    function test_a_decision_answered_after_the_download_left_the_list() {
        var store = loadedStore()
        verify(press(function() { return store.approve() }))
        apiClient.says({ acquisitionReviewReleases: [queue()[1]] })
        verify(!store.chosenGone)                         // it left because of the person's own press
        compare(store.chosenId, ironId)
        compare(apiClient.sent("fetchAcquisitionRelease"), 1)
        apiClient.decided(ironId, "approve", approvedIron())
        compare(decidedSpy.count, 1)
        compare(decidedSpy.signalArguments[0][2], "Going ahead with 1 file for the movie.")
        compare(store.chosenId, almanacId)
        verify(!store.chosenGone)
        compare(apiClient.sent("fetchAcquisitionRelease"), 2)
        compare(apiClient.last("fetchAcquisitionRelease").args[0], almanacId)
    }

    // "Look inside" does not take a download out, so it is not kept as decided: when it later
    // leaves, it left by itself. The server's times are real ones, so a look that was out before
    // the answer cannot hide this.
    function test_a_look_inside_that_left_by_itself_later_says_so() {
        var store = loadedStore()
        verify(press(function() { return store.inspect() }))
        var looked = ironDetail()
        looked.release.updatedAt = "2026-11-20T18:00:00Z"
        apiClient.decided(ironId, "inspect", looked)
        compare(decidedSpy.count, 1)
        // A look that was out before the answer, holding it as it was.
        apiClient.says({ acquisitionReviewReleases: queueAt("2026-11-20T17:40:00Z") })
        compare(store.decidedNow.count, 0)
        // Later, gone by itself.
        apiClient.says({ acquisitionReviewReleases: [queueAt("2026-11-20T17:40:00Z")[1]] })
        compare(store.chosenId, ironId)
        verify(store.chosenGone)
        compare(store.decidedNow.count, 0)
    }

    // A retry that leaves the download waiting: the client's own follow-up list holds it as the
    // retry left it (the answer's time), so it waits again, and a later leaving is its own.
    function test_one_decided_that_came_back_and_left_by_itself_says_so() {
        apiClient.followUps = true
        var store = loadedStore()
        verify(press(function() { return store.retry("same_release", false) }))
        var tried = ironDetail()
        tried.release.updatedAt = "2026-11-20T18:00:00Z"
        apiClient.decided(ironId, "retry", tried)
        apiClient.listsFollow(queueAt("2026-11-20T18:00:00Z"), { items: [], updatedAt: "2026-11-20T18:00:01Z" })
        compare(store.chosenId, ironId)
        compare(store.decidedNow.count, 0)
        apiClient.says({ acquisitionReviewReleases: [queueAt("2026-11-20T18:00:00Z")[1]] })
        compare(store.chosenId, ironId)
        verify(store.chosenGone)
        compare(store.decidedNow.count, 0)
    }

    // A look answered after the server made the change but before the decision's answer came
    // already saw it waiting; the follow-up that brings the same list says nothing.
    function test_one_seen_waiting_before_its_answer_came_left_by_itself_later() {
        var store = loadedStore()
        verify(press(function() { return store.retry("same_release", false) }))
        apiClient.says({ acquisitionReviewReleases: queueAt("2026-11-20T18:00:00Z") })
        var tried = ironDetail()
        tried.release.updatedAt = "2026-11-20T18:00:00Z"
        apiClient.decided(ironId, "retry", tried)
        apiClient.setReviews(queueAt("2026-11-20T18:00:00Z"))      // the follow-up: nothing said
        compare(store.decidedNow.count, 0)
        apiClient.says({ acquisitionReviewReleases: [queueAt("2026-11-20T18:00:00Z")[1]] })
        compare(store.chosenId, ironId)
        verify(store.chosenGone)
        compare(store.decidedNow.count, 0)
    }

    function test_a_look_inside_answered_after_the_download_left_says_it_left() {
        var store = loadedStore()
        verify(press(function() { return store.inspect() }))
        apiClient.says({ acquisitionReviewReleases: [queue()[1]] })
        verify(!store.chosenGone)
        apiClient.decided(ironId, "inspect", ironDetail())
        compare(store.chosenId, ironId)
        verify(store.chosenGone)
    }

    // A decision that failed is forgotten: an answer later for the same download is not this
    // page's own.
    function test_a_failed_decision_is_forgotten() {
        var store = loadedStore()
        verify(press(function() { return store.retry("same_release", false) }))
        apiClient.answer("Release is busy.", apiClient.ticketOf("retryAcquisitionRelease"))
        store.forgetSent(ironId)
        apiClient.acquisitionReviewActionCompleted(ironId, "retry", ironDetail())
        compare(decidedSpy.count, 0)
        // Forgetting a press whose download has left meanwhile says it left.
        verify(press(function() { return store.retry("same_release", false) }))
        apiClient.says({ acquisitionReviewReleases: [queue()[1]] })
        verify(!store.chosenGone)
        store.forgetSent(ironId)
        verify(store.chosenGone)
    }

    // The detail itself can say the download no longer waits: its own state, not the list.
    function test_a_detail_that_no_longer_waits_offers_only_check_again() {
        var store = loadedStore()
        verify(store.canDecide)
        verify(!store.notWaiting)
        compare(store.menuItems.map(function(one) { return one.id }), ["inspect", "same_release", "check"])
        var gone = ironDetail()
        gone.release.state = "cancelled"
        verify(store.loadDetail())
        apiClient.releaseArrives(gone)
        verify(store.notWaiting)
        compare(store.notWaitingWords, "This download is no longer waiting.")
        verify(!store.canDecide)
        verify(!store.canUse)
        compare(store.missingWords, "")
        compare(store.menuItems, [{ id: "check", text: "Check again", enabled: true }])
        verify(!press(function() { return store.retry("source_discovery", false) }))
        verify(!press(function() { return store.approve() }))
        verify(!press(function() { return store.inspect() }))
        verify(!press(function() { return store.reject("Something else", "") }))
        compare(apiClient.sent("retryAcquisitionRelease") + apiClient.sent("approveAcquisitionRelease")
                + apiClient.sent("inspectAcquisitionRelease") + apiClient.sent("rejectAcquisitionRelease"), 0)
        // Once it has left the list it still offers only "Check again".
        apiClient.says({ acquisitionReviewReleases: [queue()[1]] })
        verify(store.chosenGone)
        compare(store.menuItems.map(function(one) { return one.id }), ["check"])
    }

    function test_no_decision_while_the_detail_loads() {
        var store = loadedStore()
        verify(store.canDecide)
        verify(store.loadDetail())                        // "Check again"
        verify(store.detailLoaded)
        verify(!store.canDecide)
        verify(!store.approve())
        verify(!store.retry("source_discovery", false))
        verify(!store.reject("Something else", ""))
        verify(!store.inspect())
        verify(store.menuItems.filter(function(one) { return one.enabled }).length === 0)
        apiClient.releaseArrives(ironDetail())
        verify(store.canDecide)
    }

    // A detail asked for before a decision's answer, that comes after it, is older news.
    function test_a_late_detail_does_not_undo_a_decision_s_answer() {
        var store = loadedStore()
        verify(press(function() { return store.approve() }))
        store.choose(almanacId)
        store.choose(ironId)                              // asks for Iron Meadow's detail again
        verify(store.detailLoading)
        apiClient.decided(ironId, "approve", approvedIron())
        verify(!store.editable)
        compare(store.usedWords, "Going ahead with 1 file for the movie.")
        apiClient.releaseArrives(ironDetail())            // the older look, still waiting
        verify(!store.editable)
        verify(!store.detailLoading)
        verify(!store.detailFailed)
        compare(store.usedWords, "Going ahead with 1 file for the movie.")
        // A look asked for after the answer is taken.
        verify(store.loadDetail())
        apiClient.releaseArrives(ironDetail())
        verify(store.editable)
    }

    // ---- decided just now ----

    function queueAt(ironUpdated) {
        var list = queue()
        list[0].release.updatedAt = ironUpdated
        return list
    }
    function approvedIronAt(updated) {
        var detail = approvedIron()
        detail.release.updatedAt = updated
        return detail
    }
    function approveIron(store) {
        verify(press(function() { return store.approve() }))
        apiClient.decided(ironId, "approve", approvedIronAt("2026-11-20T18:00:00Z"))
    }

    function test_what_was_decided_can_be_seen_again() {
        var store = loadedStore()
        compare(store.decidedNow.count, 0)
        approveIron(store)
        compare(store.decidedNow.count, 0)                // still in the list until the list says not
        apiClient.says({ acquisitionReviewReleases: [queue()[1]] })
        compare(store.chosenId, almanacId)
        apiClient.releaseArrives(almanacDetail())
        compare(store.decidedNow.count, 1)
        var row = rowOf(store.decidedNow, ironId)
        compare(row.title, "Iron Meadow")
        compare(row.kind, "film")
        compare(row.whatWords, "Movie · 2017")
        compare(row.decidedWords, "Going ahead with 1 file for the movie.")
        compare(row.subscriptionId, "3b92b061-0ccb-5af3-840d-c3a8ad5bfaeb")

        // Choosing it shows what was decided, read-only, and asks nothing.
        var asked = apiClient.calls.length
        store.choose(ironId)
        compare(apiClient.calls.length, asked)
        verify(store.chosenDecided)
        verify(store.detailLoaded)
        verify(!store.detailLoading)
        verify(!store.chosenGone)
        verify(!store.notWaiting)
        compare(store.title, "Iron Meadow")
        compare(store.decidedWords, "Going ahead with 1 file for the movie.")
        compare(store.usedWords, "Going ahead with 1 file for the movie.")
        var file = rowOf(store.files, ironFile)
        verify(file.use)                                  // the server's selected mark
        compare(rowOf(store.adds, movieTarget).fileId, ironFile)
        verify(store.technical.length > 0)
        verify(!store.canDecide)
        verify(!store.canUse)
        compare(store.missingWords, "")
        compare(store.ways, [])
        compare(store.menuItems, [])
        verify(!store.loadDetail())
        verify(!store.setUse(ironFile, false))
        verify(!store.setTarget(ironFile, ""))
        verify(!store.setFile(movieTarget, ""))
        verify(rowOf(store.files, ironFile).use)
        verify(!press(function() { return store.approve() }))
        verify(!press(function() { return store.retry("same_release", false) }))
        verify(!press(function() { return store.reject("Something else", "") }))
        verify(!press(function() { return store.inspect() }))
        compare(apiClient.calls.length, asked)
        // A list that does not hold it leaves it chosen, as decided.
        apiClient.says({ acquisitionReviewReleases: [] })
        compare(store.chosenId, ironId)
        verify(store.chosenDecided)
        verify(!store.chosenGone)

        // Back to one that waits.
        apiClient.says({ acquisitionReviewReleases: [queue()[1]] })
        store.choose(almanacId)
        verify(!store.chosenDecided)
        compare(store.decidedWords, "")
        compare(apiClient.last("fetchAcquisitionRelease").args[0], almanacId)
    }

    function test_one_decided_that_waits_again_leaves_decided_just_now() {
        var store = loadedStore()
        approveIron(store)
        apiClient.says({ acquisitionReviewReleases: [queue()[1]] })
        compare(store.decidedNow.count, 1)
        store.choose(ironId)
        verify(store.chosenDecided)
        var asked = apiClient.sent("fetchAcquisitionRelease")
        // It is listed again, changed after the decision: it waits again.
        apiClient.says({ acquisitionReviewReleases: queueAt("2026-11-20T19:00:00Z") })
        compare(store.decidedNow.count, 0)
        verify(!store.chosenDecided)
        compare(store.chosenId, ironId)
        compare(apiClient.sent("fetchAcquisitionRelease"), asked + 1)   // its detail as it is now
        // Until that comes it is loading, not "no longer waiting", and the approval's words
        // no longer stand.
        verify(!store.detailLoaded)
        verify(store.detailLoading)
        verify(!store.notWaiting)
        verify(!store.canDecide)
        compare(store.usedWords, "")
        compare(store.title, "Iron Meadow")
        apiClient.releaseArrives(ironDetail())
        verify(store.detailLoaded)
        verify(!store.notWaiting)
        verify(store.canDecide)
    }

    // The same, when it waits again while another is chosen: the detail of the decision goes
    // with its record, so choosing it later shows it loading until its fresh detail is in.
    function test_one_decided_that_waits_again_while_another_is_chosen_loads_when_chosen() {
        var store = loadedStore()
        approveIron(store)
        apiClient.says({ acquisitionReviewReleases: [queue()[1]] })
        compare(store.chosenId, almanacId)
        apiClient.releaseArrives(almanacDetail())
        apiClient.says({ acquisitionReviewReleases: queueAt("2026-11-20T19:00:00Z") })
        compare(store.decidedNow.count, 0)
        compare(store.chosenId, almanacId)
        store.choose(ironId)
        verify(store.detailLoading)
        verify(!store.detailLoaded)
        verify(!store.notWaiting)
        verify(!store.canDecide)
        compare(store.usedWords, "")
        compare(rowOf(store.waiting, ironId).whatWords, "Movie · 2017")
        apiClient.releaseArrives(ironDetail())
        verify(store.detailLoaded)
        verify(!store.notWaiting)
        verify(store.canDecide)
    }

    // The same, when it is still the chosen one (an old look kept it listed): a newer list
    // that holds it means it waits again, so it loads its detail as it is now.
    function test_one_decided_that_waits_again_while_still_chosen_loads_again() {
        var store = loadedStore()
        approveIron(store)
        apiClient.says({ acquisitionReviewReleases: queueAt("2026-11-20T17:40:00Z") })    // a look that was already out
        compare(store.chosenId, ironId)
        verify(!store.notWaiting)
        var asked = apiClient.sent("fetchAcquisitionRelease")
        apiClient.says({ acquisitionReviewReleases: queueAt("2026-11-20T19:00:00Z") })    // it waits again
        compare(store.chosenId, ironId)
        compare(store.decidedNow.count, 0)
        verify(!store.notWaiting)
        verify(!store.detailLoaded)
        verify(store.detailLoading)
        verify(!store.canDecide)
        compare(store.usedWords, "")
        compare(apiClient.sent("fetchAcquisitionRelease"), asked + 1)
        apiClient.releaseArrives(ironDetail())
        verify(store.detailLoaded)
        verify(store.canDecide)
    }

    // After the page's own approval a look that was already out still holds the download: the
    // pane keeps what the approval said, and does not say it no longer waits.
    function test_an_old_look_after_the_page_s_own_approval_keeps_its_words() {
        var store = loadedStore()
        approveIron(store)
        verify(!store.notWaiting)
        apiClient.says({ acquisitionReviewReleases: queueAt("2026-11-20T17:40:00Z") })
        compare(store.chosenId, ironId)
        verify(!store.notWaiting)
        compare(store.usedWords, "Going ahead with 1 file for the movie.")
        verify(!store.chosenGone)
    }

    // Its detail no longer open to a decision (after the page's own approval): every sender and
    // the menu agree with the pane.
    function test_no_decision_once_the_detail_is_not_open_to_one() {
        var store = loadedStore()
        approveIron(store)
        verify(!store.editable)
        verify(!store.notWaiting)
        verify(!store.canDecide)
        compare(store.menuItems.filter(function(one) { return one.enabled && one.id !== "check" }), [])
        verify(!press(function() { return store.retry("same_release", false) }))
        verify(!press(function() { return store.approve() }))
        verify(!press(function() { return store.inspect() }))
        verify(!press(function() { return store.reject("Something else", "") }))
        compare(apiClient.sent("retryAcquisitionRelease") + apiClient.sent("inspectAcquisitionRelease")
                + apiClient.sent("rejectAcquisitionRelease"), 0)
        compare(apiClient.sent("approveAcquisitionRelease"), 1)
    }

    // A look the frame had out before the decision can still hold the download: it has not come
    // back, and when the next list drops it the page moves on.
    function test_a_look_older_than_the_decision_does_not_bring_it_back() {
        var store = loadedStore()
        approveIron(store)
        apiClient.says({ acquisitionReviewReleases: queueAt("2026-11-20T17:40:00Z") })
        compare(store.chosenId, ironId)
        apiClient.says({ acquisitionReviewReleases: [queue()[1]] })
        compare(store.chosenId, almanacId)
        verify(!store.chosenGone)
        compare(store.decidedNow.count, 1)
    }

    function test_decided_just_now_holds_the_newest_twenty() {
        var list = []
        var ids = []
        for (var i = 0; i < 22; ++i) {
            var entry = queue()[0]
            var id = "id-" + i
            entry.release.releaseId = id
            entry.release.title = "Film " + i
            list.push(entry)
            ids.push(id)
        }
        var store = makeStore()
        apiClient.reviewsArrive(list)
        for (var j = 0; j < 21; ++j) {
            compare(store.chosenId, ids[j])
            var detail = ironDetail()
            detail.release.releaseId = ids[j]
            detail.release.title = "Film " + j
            apiClient.releaseArrives(detail)
            verify(press(function() { return store.reject("Something else", "") }), ids[j])
            var answer = JSON.parse(JSON.stringify(detail))
            answer.release.state = "cancelled"
            apiClient.decided(ids[j], "reject", answer)
            apiClient.says({ acquisitionReviewReleases: list.slice(j + 1) })
        }
        compare(store.decidedNow.count, 20)
        compare(store.decidedNow.keyAt(0), "id-20")      // newest first
        compare(store.decidedNow.keyAt(19), "id-1")
        compare(rowOf(store.decidedNow, "id-20").decidedWords, "Marked as the wrong download. Elixir keeps looking.")
        // Signing out empties it.
        apiClient.authToken = ""
        compare(store.decidedNow.count, 0)
    }

    function test_the_last_one_decided_leaves_nothing_chosen() {
        var store = makeStore()
        apiClient.reviewsArrive([queue()[0]])
        apiClient.releaseArrives(ironDetail())
        verify(press(function() { return store.reject("It is a different show or film", "") }))
        var rejected = ironDetail()
        rejected.release.state = "cancelled"
        apiClient.decided(ironId, "reject", rejected)
        compare(decidedSpy.count, 1)
        apiClient.says({ acquisitionReviewReleases: [] })
        compare(store.chosenId, "")
        compare(store.count, 0)
        compare(store.emptyWords, "Nothing is waiting for you.")
        compare(store.emptyDetailWords, "When Elixir cannot tell what a download is, or one stops, it waits here for you.")
    }
}
