import QtQuick
import QtQuick.Controls
import QtTest
import Elixir 1.0
import "../../src/qml/glasshouse" as Glasshouse
import "../../src/qml/glasshouse/settings" as Settings
import "support" as Support

// The two parts fed by the server's find record, each alone in its group of the real Settings
// page: the Downloads section of Downloads & privacy (the streams rule and the language of
// downloads) and Where new titles come from in Add-ons & sources. What they ask for and when,
// what each change sends and that it is sent once, that a control waits for the server before
// it moves, and that "Saved" or what went wrong is said beside the right rows.
TestCase {
    id: testCase
    name: "GlasshouseSettingsFindParts"
    when: windowShown

    Support.SettingsClient {
        id: apiClient
        // The server's answer to the ticket a call went out under: the record as the client keeps
        // it, then the ticket's own answer. With no ticket, the record changed on the server.
        function serverSays(raw, ticket) {
            mediaManagerPreferences = testCase.normalized(raw)
            mediaManagerPreferencesChanged()
            return ticket === undefined ? 0 : answer(undefined, ticket)
        }
    }
    Support.SettingsSession { id: sessionManager }
    Support.SettingsDiscovery { id: serverDiscovery }
    Support.SettingsOnline { id: controlPlaneClient }

    Window {
        id: testWindow
        width: 1280; height: 900
        visible: true
        Item { id: host; anchors.fill: parent }
    }

    Component { id: privacyGroup; Settings.SettingsPane { groupId: "privacy"; Settings.PrivacyDownloadsPart {} } }
    Component { id: sourcesGroup; Settings.SettingsPane { groupId: "sources"; Settings.SourcesRoutingPart {} } }
    Component { id: emptyGroup; Settings.SettingsPane {} }
    Component {
        id: pageComponent
        Settings.SettingsPage {
            anchors.fill: parent
            open: "privacy"
            groupSources: ({
                "library": emptyGroup, "playback": emptyGroup, "privacy": privacyGroup, "sources": sourcesGroup,
                "people": emptyGroup, "server": emptyGroup, "advanced": emptyGroup
            })
        }
    }

    readonly property string sonarr: "227aa49f-a9c4-5e52-9d18-74313d36a990"
    readonly property string radarr: "ad1db299-76a9-5b58-a4f3-6c7c1b46e838"
    readonly property string torrentio: "5e52fad5-8e15-533d-941c-b93f880adb32"
    readonly property string other: "0b0b0b0b-1111-5222-8333-444444444444"

    // What the client keeps from the server's answer, as ApiClient's normalizeFindMediaPreferencesPayload does.
    function normalized(raw) {
        var p = raw.preferences
        return {
            preferences: {
                movieProviderId: p.moviesDefaultManagerProviderId, seriesProviderId: p.tvDefaultManagerProviderId,
                animeProviderId: p.animeDefaultManagerProviderId, movieSourceProviderId: p.moviesDefaultSourceProviderId,
                seriesSourceProviderId: p.tvDefaultSourceProviderId, animeSourceProviderId: p.animeDefaultSourceProviderId,
                languagePreference: p.languagePreference, streamHttpEgressPolicy: p.streamHttpEgressPolicy
            },
            movieProviders: raw.moviesManagerCandidates, seriesProviders: raw.tvManagerCandidates, animeProviders: raw.animeManagerCandidates,
            movieSourceProviders: raw.moviesSourceCandidates, seriesSourceProviders: raw.tvSourceCandidates,
            animeSourceProviders: raw.animeSourceCandidates, sourceSuiteProviders: raw.sourceSuiteProviders
        }
    }
    function sonarrOffer() {
        return { providerId: sonarr, extensionId: "stack.98a1d7b3.sonarr", instanceId: "afa99d00-b3fc-5a87-994c-fe5558ee77d7",
                 instanceName: "Sonarr", capability: "media.manager.tv", implementation: "sonarr", healthState: "healthy",
                 mediaTypes: ["series", "anime"], label: "Sonarr (sonarr)" }
    }
    function radarrOffer() {
        return { providerId: radarr, extensionId: "stack.98a1d7b3.radarr", instanceId: "8805ef37-64bc-50cd-88e5-1f8f09ca7e5a",
                 instanceName: "Radarr", capability: "media.manager.movies", implementation: "radarr", healthState: "healthy",
                 mediaTypes: ["movie"], label: "Radarr (radarr)" }
    }
    function torrentioOffer() {
        return { providerId: torrentio, extensionId: "elx:standinpublisher/torrentio-source", instanceId: "d98c6e9c-0fd3-54d7-80d2-1d1719911a70",
                 instanceName: "Torrentio", capability: "acquisition.candidate_provider", implementation: "torrentio_stremio",
                 healthState: "healthy", mediaTypes: ["movie", "series", "anime"], label: "Torrentio (torrentio_stremio)" }
    }
    function torrentioStatus() {
        return Object.assign(torrentioOffer(), { extensionName: "Torrentio", enabled: true, extensionEnabled: true, instanceEnabled: true,
                 actions: ["search"], lastHealthcheckAt: "2026-11-20T17:45:00Z", readinessPhase: "driver_ready", readinessDetail: null,
                 lastReadinessCheckedAt: "2026-11-20T17:45:00Z", lastError: null, sourceModules: [] })
    }
    function language(mode, movieAudio, tvAudio, animeProfiles) {
        return { mode: mode, movie: { audio: movieAudio, subtitles: [], profiles: [] }, tv: { audio: tvAudio, subtitles: [], profiles: [] },
                 anime: { audio: [], subtitles: [], profiles: animeProfiles }, unknownLanguage: "allow_lower_priority" }
    }
    // standin/fixtures/S15/preferences.json
    function full() {
        return {
            preferences: {
                tvDefaultManagerProviderId: sonarr, moviesDefaultManagerProviderId: radarr, animeDefaultManagerProviderId: sonarr,
                tvDefaultSourceProviderId: torrentio, moviesDefaultSourceProviderId: torrentio, animeDefaultSourceProviderId: torrentio,
                languagePreference: language("prefer", ["en"], ["en"], ["ja_audio_en_subs", "dual_audio", "en_audio"]),
                streamHttpEgressPolicy: "auto_http_only"
            },
            tvManagerCandidates: [sonarrOffer()], moviesManagerCandidates: [radarrOffer()], animeManagerCandidates: [sonarrOffer()],
            tvSourceCandidates: [torrentioOffer()], moviesSourceCandidates: [torrentioOffer()], animeSourceCandidates: [torrentioOffer()],
            sourceSuiteProviders: [torrentioStatus()]
        }
    }
    // standin/fixtures/S15/preferences.empty.json: a new server with nothing saved
    function empty() {
        return {
            preferences: {
                tvDefaultManagerProviderId: null, moviesDefaultManagerProviderId: null, animeDefaultManagerProviderId: null,
                tvDefaultSourceProviderId: null, moviesDefaultSourceProviderId: null, animeDefaultSourceProviderId: null,
                languagePreference: language("off", ["en"], ["en"], ["ja_audio_en_subs", "dual_audio", "en_audio"]),
                streamHttpEgressPolicy: "auto_http_only"
            },
            tvManagerCandidates: [], moviesManagerCandidates: [], animeManagerCandidates: [],
            tvSourceCandidates: [], moviesSourceCandidates: [], animeSourceCandidates: [], sourceSuiteProviders: []
        }
    }
    function withPrefs(raw, change) {
        raw.preferences = Object.assign({}, raw.preferences, change)
        return raw
    }
    function withLanguage(lang) { return withPrefs(full(), { languagePreference: lang }) }

    function init() {
        apiClient.forget()
        apiClient.authToken = "token"
        apiClient.homeRole = "owner"
        apiClient.capabilities = ["settings_view", "settings_manage", "library_scan", "live_manage"]
        apiClient.mediaManagerPreferences = ({})
        apiClient.extensionsInstalled = []
        sessionManager.reset()
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
    }

    // Answers what the page asks for its own list of groups (how downloads are protected, and
    // the sources, which read the same record) and takes those calls out of the note, so that
    // only the parts' own requests are counted. The add-on names the find store asks for are
    // answered too, and stay in the note.
    function settle(page) {
        var theirs = []
        var status = apiClient.ticketOf("fetchNetworkProtectionStatus")
        if (status !== 0 && apiClient.waiting.indexOf(status) >= 0) {
            theirs.push(status)
            apiClient.answer(undefined, status)
        }
        if (page.sources.loadTicket !== 0) {
            theirs.push(page.sources.loadTicket)
            apiClient.answer(undefined, page.sources.loadTicket)
        }
        if (page.find.catalogTicket !== 0) {
            apiClient.answer(undefined, page.find.catalogTicket)
        }
        apiClient.calls = apiClient.calls.filter(function(call) { return theirs.indexOf(call.ticket) < 0 })
    }
    // The page with `open` open and, unless `raw` is null, the record in.
    function makePage(open, raw) {
        var page = createTemporaryObject(pageComponent, host, { open: open })
        verify(page !== null)
        settle(page)
        compare(apiClient.sent("fetchManagerPreferences"), 1)   // the part's own load
        if (raw !== null) {
            apiClient.serverSays(raw === undefined ? full() : raw, page.find.loadTicket)
            verify(page.find.loaded)
        }
        waitForRendering(page)
        return page
    }
    function child(item, name) {
        var found = findChild(item, name)
        verify(found !== null, "nothing called " + name)
        return found
    }
    function group(page, id) { return findChild(page, "settingsLoader:" + id).item }
    function paneOf(page, name) { return group(page, page.index.row(name).group) }
    function row(page, name) { return child(paneOf(page, name), "setting:" + name) }
    function bring(page, name) {
        verify(paneOf(page, name).reveal(name))
        waitForRendering(page)
    }
    // Opens a pop-up choice by clicking it, as a person would, and picks one of its options.
    function pick(page, select, value) {
        mouseClick(select)
        tryVerify(function() { return select.open })
        var panel = findChild(select.Overlay.overlay, "selectPanel")
        verify(panel !== null)
        verify(select.indexOfValue(value) >= 0, "no option " + value)
        panel.picked(select.indexOfValue(value))
        tryVerify(function() { return !select.menuShowing })
    }
    function sentRecord() { return JSON.stringify(apiClient.last("updateManagerPreferences").args) }
    function record(movie, series, anime, movieSource, seriesSource, animeSource, lang) {
        return JSON.stringify([movie, series, anime, movieSource, seriesSource, animeSource, lang])
    }
    function labels(options) { return JSON.stringify(options.map(function(one) { return one.label })) }

    // ---- loading ----

    function test_the_downloads_part_asks_once_and_shows_nothing_made_up_until_the_record_is_in() {
        var page = makePage("privacy", null)
        compare(apiClient.outsideTickets, 0)
        compare(apiClient.sent("fetchExtensionsCatalog"), 0)    // these rows show no add-on names
        compare(apiClient.sent("fetchManagerPreferences"), 1)
        var pane = group(page, "privacy")
        verify(!row(page, "privacy.streams").visible)
        verify(!row(page, "privacy.language").visible)
        verify(!child(pane, "section:downloads").visible)
        var notice = child(pane, "loadNotice")
        tryVerify(function() { return notice.visible && child(notice, "loadNoticeLoading").visible })
        compare(child(notice, "loadNoticeLoading").text, "Loading the rules for downloads…")
        apiClient.serverSays(full(), page.find.loadTicket)
        verify(!notice.visible)
        verify(child(pane, "section:downloads").visible)
        compare(child(row(page, "privacy.streams"), "selectValue").text, "Unsecured links only (recommended)")
        compare(child(row(page, "privacy.language"), "selectValue").text, "Prefer these")
        var keys = ["movieEnglish", "tvEnglish", "animeSubtitled", "animeDual", "animeDubbed"]
        for (var i = 0; i < keys.length; ++i) {
            verify(child(pane, "languageTick:" + keys[i]).checked, keys[i])
        }
        compare(apiClient.sent("fetchManagerPreferences"), 1)
        compare(apiClient.sent("updateManagerPreferences"), 0)   // showing the record saves nothing
        compare(apiClient.sent("updateStreamHttpEgressPolicy"), 0)
    }

    function test_a_first_load_that_fails_says_so_and_can_be_tried_again() {
        var page = makePage("sources", null)
        var pane = group(page, "sources")
        apiClient.answer("Connection refused", page.find.loadTicket)
        var notice = child(pane, "loadNotice")
        verify(notice.failed)
        compare(child(notice, "loadNoticeFailed").text, "Could not load where new titles come from. The server did not answer.")
        verify(!row(page, "sources.movies").visible)
        waitForRendering(page)
        mouseClick(child(notice, "loadNoticeAgain"))
        compare(apiClient.sent("fetchManagerPreferences"), 2)
        verify(child(notice, "loadNoticeAgain").busy)
        mouseClick(child(notice, "loadNoticeAgain"))           // busy: a second press asks for nothing
        compare(apiClient.sent("fetchManagerPreferences"), 2)
        apiClient.serverSays(full(), page.find.loadTicket)
        verify(!notice.visible)
        verify(row(page, "sources.movies").visible)
        compare(child(row(page, "sources.movies"), "selectValue").text, "Elixir's own sources")
    }

    function test_each_part_asks_only_while_in_sight_and_keeps_its_rows_meanwhile() {
        var page = makePage("privacy")
        compare(apiClient.sent("fetchManagerPreferences"), 1)
        page.visible = false
        compare(apiClient.sent("fetchManagerPreferences"), 1)
        page.visible = true
        settle(page)
        compare(apiClient.sent("fetchManagerPreferences"), 2)   // back in sight: it asks again
        verify(row(page, "privacy.language").visible)         // and keeps showing what it has
        apiClient.answer("Gone", page.find.loadTicket)          // a refresh that fails takes nothing away
        verify(row(page, "privacy.language").visible)
        verify(!child(group(page, "privacy"), "loadNotice").visible)
        // the other part, in its own group, asks when it is opened, the first time included
        verify(group(page, "sources") === null)
        page.openGroup("sources")
        compare(apiClient.sent("fetchManagerPreferences"), 3)
        verify(row(page, "sources.movies").visible)           // the record is already in
        apiClient.serverSays(full(), page.find.loadTicket)
        page.openGroup("privacy")
        compare(apiClient.sent("fetchManagerPreferences"), 4)
        page.openGroup("privacy")
        compare(apiClient.sent("fetchManagerPreferences"), 4)
    }

    // ---- files saved from streams ----

    function test_the_streams_rule_is_sent_alone_once_and_waits_for_the_server() {
        var page = makePage("privacy")
        var streams = row(page, "privacy.streams")
        var select = child(streams, "streamsChoice")
        compare(labels(select.options), JSON.stringify(["Unsecured links only (recommended)", "Every link", "None: unsecured links are refused"]))
        bring(page, "privacy.streams")
        pick(page, select, "direct_only")
        verify(!page.sheet.opened)                             // no question first
        compare(apiClient.sent("updateStreamHttpEgressPolicy"), 1)
        compare(JSON.stringify(apiClient.last("updateStreamHttpEgressPolicy").args), JSON.stringify(["direct_only"]))
        compare(apiClient.sent("updateManagerPreferences"), 0)
        compare(apiClient.outsideTickets, 0)                   // in the row's own ticket
        verify(select.busy)
        compare(child(streams, "selectValue").text, "Unsecured links only (recommended)")
        mouseClick(select)                                     // busy: nothing opens, nothing is sent
        wait(30)
        verify(!select.open)
        compare(apiClient.sent("updateStreamHttpEgressPolicy"), 1)
        // the language waits too: the answer to either is the whole record
        verify(child(row(page, "privacy.language"), "languageMode").busy)
        verify(child(row(page, "privacy.language"), "languageTick:tvEnglish").busy)
        apiClient.serverSays(withPrefs(full(), { streamHttpEgressPolicy: "direct_only" }), apiClient.ticketOf("updateStreamHttpEgressPolicy"))
        compare(child(streams, "selectValue").text, "None: unsecured links are refused")
        verify(child(streams, "rowSaved").visible)
        verify(!child(row(page, "privacy.language"), "rowSaved").visible)
    }

    function test_a_refused_streams_rule_says_why_in_plain_words_and_can_be_sent_again() {
        var page = makePage("privacy")
        var streams = row(page, "privacy.streams")
        bring(page, "privacy.streams")
        pick(page, child(streams, "streamsChoice"), "always_protected")
        apiClient.answer("Stream HTTP egress policy is required.", apiClient.ticketOf("updateStreamHttpEgressPolicy"))
        compare(child(streams, "rowProblemText").text, "Could not save. The server did not accept that choice.")
        compare(child(streams, "selectValue").text, "Unsecured links only (recommended)")
        verify(!child(row(page, "privacy.language"), "rowProblem").visible)
        waitForRendering(page)
        mouseClick(child(streams, "rowTryAgain"))
        compare(apiClient.sent("updateStreamHttpEgressPolicy"), 2)
        compare(JSON.stringify(apiClient.last("updateStreamHttpEgressPolicy").args), JSON.stringify(["always_protected"]))
        apiClient.answer("The server is busy", apiClient.ticketOf("updateStreamHttpEgressPolicy"))
        compare(child(streams, "rowProblemText").text, "Could not save. The server said: \u201CThe server is busy\u201D.")
    }

    function test_a_language_change_and_the_streams_rule_are_never_out_at_once() {
        var page = makePage("privacy")
        var lang = row(page, "privacy.language")
        bring(page, "privacy.language")
        mouseClick(child(lang, "languageTick:animeDubbed"))
        compare(apiClient.sent("updateManagerPreferences"), 1)
        var select = child(row(page, "privacy.streams"), "streamsChoice")
        verify(select.busy)
        mouseClick(select)                                     // busy: nothing opens, nothing is sent
        wait(30)
        verify(!select.open)
        compare(apiClient.sent("updateStreamHttpEgressPolicy"), 0)
        var wanted = full().preferences.languagePreference
        wanted.anime.profiles = ["ja_audio_en_subs", "dual_audio"]
        apiClient.serverSays(withLanguage(wanted), apiClient.ticketOf("updateManagerPreferences"))
        verify(!select.busy)
        pick(page, select, "direct_only")
        compare(apiClient.sent("updateStreamHttpEgressPolicy"), 1)
    }

    function test_a_streams_rule_set_some_other_way_is_shown_and_left_alone() {
        var page = makePage("privacy", withPrefs(full(), { streamHttpEgressPolicy: "something_new" }))
        compare(child(row(page, "privacy.streams"), "selectValue").text, "Set some other way")
        compare(apiClient.sent("updateStreamHttpEgressPolicy"), 0)
    }

    // ---- the language of downloads ----

    function test_a_language_choice_sends_the_whole_record_with_the_one_change() {
        var page = makePage("privacy")
        var lang = row(page, "privacy.language")
        verify(lang.stacked)
        var mode = child(lang, "languageMode")
        compare(labels(mode.options), JSON.stringify(["Any language (recommended)", "Prefer these", "Prefer these, hold back any of unknown language"]))
        bring(page, "privacy.language")
        pick(page, mode, "require_review")
        verify(!page.sheet.opened)
        var wanted = full().preferences.languagePreference
        wanted.mode = "require_review"
        wanted.unknownLanguage = "require_review"
        compare(sentRecord(), record(radarr, sonarr, sonarr, torrentio, torrentio, torrentio, wanted))
        compare(apiClient.outsideTickets, 0)
        // everything that saves the record waits, here and beside it
        verify(mode.busy)
        verify(child(lang, "languageTick:movieEnglish").busy)
        compare(child(lang, "selectValue").text, "Prefer these")
        mouseClick(child(lang, "languageTick:animeDubbed"))
        compare(apiClient.sent("updateManagerPreferences"), 1)
        verify(child(lang, "languageTick:animeDubbed").checked)
        apiClient.serverSays(withLanguage(wanted), apiClient.ticketOf("updateManagerPreferences"))
        compare(child(lang, "selectValue").text, "Prefer these, hold back any of unknown language")
        verify(child(lang, "rowSaved").visible)
        verify(!child(row(page, "privacy.streams"), "rowSaved").visible)
    }

    function test_a_tick_changes_its_one_value_and_waits_for_the_server() {
        var page = makePage("privacy")
        var lang = row(page, "privacy.language")
        var dub = child(lang, "languageTick:animeDubbed")
        bring(page, "privacy.language")
        mouseClick(dub)
        var wanted = full().preferences.languagePreference
        wanted.anime.profiles = ["ja_audio_en_subs", "dual_audio"]
        compare(sentRecord(), record(radarr, sonarr, sonarr, torrentio, torrentio, torrentio, wanted))
        verify(dub.checked)                                    // not flipped by the click
        verify(dub.busy)
        mouseClick(dub)
        compare(apiClient.sent("updateManagerPreferences"), 1)
        apiClient.serverSays(withLanguage(wanted), apiClient.ticketOf("updateManagerPreferences"))
        verify(!dub.checked)
        verify(child(lang, "rowSaved").visible)
        mouseClick(dub)
        wanted.anime.profiles = ["ja_audio_en_subs", "dual_audio", "en_audio"]
        compare(sentRecord(), record(radarr, sonarr, sonarr, torrentio, torrentio, torrentio, wanted))
    }

    function test_the_last_tick_cannot_be_taken_away_while_a_prefer_choice_is_in_use() {
        var page = makePage("privacy", withLanguage(language("prefer", ["en"], [], [])))
        var lang = row(page, "privacy.language")
        var movie = child(lang, "languageTick:movieEnglish")
        verify(movie.checked)
        verify(!movie.enabled)
        verify(child(lang, "languageTickWhy:movieEnglish").visible)
        compare(child(lang, "languageTickWhy:movieEnglish").text, "Keep at least one ticked, or choose Any language.")
        verify(!child(lang, "languageTickWhy:tvEnglish").visible)
        verify(child(lang, "languageTick:tvEnglish").enabled)
        bring(page, "privacy.language")
        mouseClick(movie)
        compare(apiClient.sent("updateManagerPreferences"), 0)
        verify(movie.checked)
        // with a second one ticked, either may go
        mouseClick(child(lang, "languageTick:tvEnglish"))
        apiClient.serverSays(withLanguage(language("prefer", ["en"], ["en"], [])), apiClient.ticketOf("updateManagerPreferences"))
        verify(movie.enabled)
        verify(!child(lang, "languageTickWhy:movieEnglish").visible)
    }

    function test_under_any_language_the_ticks_are_dimmed_but_still_there_to_set() {
        var page = makePage("privacy", empty())
        var lang = row(page, "privacy.language")
        compare(child(lang, "selectValue").text, "Any language (recommended)")
        var ticks = child(lang, "languageTicks")
        verify(ticks.visible)
        verify(ticks.opacity < 1)
        verify(child(lang, "languageTicksIdle").visible)
        compare(child(lang, "languageTicksIdle").text, "These are used once you choose Prefer these.")
        var tv = child(lang, "languageTick:tvEnglish")
        verify(tv.enabled)
        bring(page, "privacy.language")
        mouseClick(tv)
        var wanted = empty().preferences.languagePreference
        wanted.tv.audio = []
        compare(sentRecord(), record("", "", "", "", "", "", wanted))
        apiClient.serverSays(withPrefs(empty(), { languagePreference: wanted }), apiClient.ticketOf("updateManagerPreferences"))
        verify(!tv.checked)
        // a "Prefer" choice turns the ticks on
        apiClient.serverSays(withPrefs(empty(), { languagePreference: language("prefer", ["en"], ["en"], []) }))
        compare(ticks.opacity, 1)
        verify(!child(lang, "languageTicksIdle").visible)
    }

    function test_with_nothing_ticked_a_prefer_choice_waits_for_a_tick() {
        var page = makePage("privacy", withPrefs(empty(), { languagePreference: language("off", [], [], []) }))
        var lang = row(page, "privacy.language")
        var mode = child(lang, "languageMode")
        verify(!mode.enabled)                                  // nothing else can be chosen yet
        verify(child(lang, "languageModeWhy").visible)
        compare(child(lang, "languageModeWhy").text, "Tick at least one language first.")
        bring(page, "privacy.language")
        mouseClick(mode)
        wait(30)
        verify(!mode.open)
        compare(apiClient.sent("updateManagerPreferences"), 0)
        // a language saved under "Prefer these" with every list empty may still go back to Any language
        apiClient.serverSays(withPrefs(empty(), { languagePreference: language("prefer", [], [], []) }))
        verify(mode.enabled)
        pick(page, mode, "off")
        compare(apiClient.sent("updateManagerPreferences"), 1)
    }

    // ---- where new titles come from ----

    function test_try_again_on_one_row_waits_while_another_row_saves() {
        var page = makePage("sources")
        var movies = row(page, "sources.movies"), series = row(page, "sources.series")
        bring(page, "sources.movies")
        pick(page, child(movies, "routeChoice:movie"), "manager:" + radarr)
        apiClient.answer("The server is busy", apiClient.ticketOf("updateManagerPreferences"))
        apiClient.serverSays(full(), page.find.loadTicket)
        waitForRendering(page)
        verify(child(movies, "rowTryAgain").visible)
        pick(page, child(series, "routeChoice:series"), "auto")
        compare(apiClient.sent("updateManagerPreferences"), 2)
        // while TV shows is out, Movies offers no "Try again", so it cannot put the old TV choice back
        verify(!child(movies, "rowTryAgain").visible)
        verify(!page.find.movieSaving.retry())
        compare(apiClient.sent("updateManagerPreferences"), 2)
        apiClient.serverSays(withPrefs(full(), { tvDefaultSourceProviderId: null, tvDefaultManagerProviderId: null }), apiClient.ticketOf("updateManagerPreferences"))
        waitForRendering(page)
        mouseClick(child(movies, "rowTryAgain"))
        compare(apiClient.sent("updateManagerPreferences"), 3)
        compare(sentRecord(), record(radarr, "", sonarr, "", "", torrentio, full().preferences.languagePreference))
    }

    function test_each_kind_shows_its_choice_by_the_add_ons_own_name() {
        var page = makePage("sources")
        compare(child(row(page, "sources.movies"), "selectValue").text, "Elixir's own sources")
        compare(labels(child(row(page, "sources.movies"), "routeChoice:movie").options),
                JSON.stringify(["Let Elixir choose (recommended)", "Elixir's own sources", "Radarr"]))
        compare(labels(child(row(page, "sources.series"), "routeChoice:series").options),
                JSON.stringify(["Let Elixir choose (recommended)", "Elixir's own sources", "Sonarr"]))
        compare(child(row(page, "sources.anime"), "selectValue").text, "Elixir's own sources")
        verify(!child(row(page, "sources.movies"), "rowDetail").visible)
    }

    function test_a_choice_sends_the_whole_record_once_and_every_choice_waits() {
        var page = makePage("sources")
        var movies = row(page, "sources.movies")
        var select = child(movies, "routeChoice:movie")
        bring(page, "sources.movies")
        pick(page, select, "manager:" + radarr)
        verify(!page.sheet.opened)
        compare(sentRecord(), record(radarr, sonarr, sonarr, "", torrentio, torrentio, full().preferences.languagePreference))
        compare(apiClient.outsideTickets, 0)
        verify(select.busy)
        verify(child(row(page, "sources.series"), "routeChoice:series").busy)
        verify(child(row(page, "sources.anime"), "routeChoice:anime").busy)
        compare(child(movies, "selectValue").text, "Elixir's own sources")
        mouseClick(child(row(page, "sources.series"), "routeChoice:series"))
        wait(30)
        compare(apiClient.sent("updateManagerPreferences"), 1)
        apiClient.serverSays(withPrefs(full(), { moviesDefaultSourceProviderId: null }), apiClient.ticketOf("updateManagerPreferences"))
        compare(child(movies, "selectValue").text, "Radarr")
        verify(child(movies, "rowSaved").visible)
        verify(!child(row(page, "sources.series"), "rowSaved").visible)
        verify(!select.busy)
        // letting Elixir choose clears both
        pick(page, child(row(page, "sources.anime"), "routeChoice:anime"), "auto")
        compare(sentRecord(), record(radarr, sonarr, "", "", torrentio, "", full().preferences.languagePreference))
    }

    function test_a_failed_save_is_said_beside_every_row_it_touched() {
        var page = makePage("sources")
        var series = row(page, "sources.series")
        bring(page, "sources.series")
        pick(page, child(series, "routeChoice:series"), "auto")
        apiClient.answer("provider is not a valid manager for the selected media type", apiClient.ticketOf("updateManagerPreferences"))
        compare(child(series, "rowProblemText").text, "Could not save. That add-on cannot add titles of this kind right now.")
        verify(!child(series, "rowDetail").visible)            // its own row says it once
        var words = "The last change here or beside it was not saved. What is shown is what the server has."
        var movies = row(page, "sources.movies")
        compare(child(movies, "rowDetail").text, words)
        verify(child(movies, "rowDetail").visible)
        compare(movies.detailTone, "bad")
        compare(child(row(page, "sources.anime"), "rowDetail").text, words)
        verify(!child(movies, "rowProblem").visible)
        compare(child(series, "selectValue").text, "Elixir's own sources")
        // the record is asked for again, to show what is true
        compare(apiClient.sent("fetchManagerPreferences"), 2)
        apiClient.serverSays(full(), page.find.loadTicket)
        // and the language, in the other group, says so too
        page.openGroup("privacy")
        settle(page)
        var lang = row(page, "privacy.language")
        compare(child(lang, "rowDetail").text, words)
        compare(lang.detailTone, "bad")
        verify(!child(row(page, "privacy.streams"), "rowDetail").visible)   // the streams rule was not sent
        // try again from the row that failed, and the words go
        page.openGroup("sources")
        settle(page)
        waitForRendering(page)
        mouseClick(child(series, "rowTryAgain"))
        compare(sentRecord(), record(radarr, "", sonarr, torrentio, "", torrentio, full().preferences.languagePreference))
        apiClient.serverSays(withPrefs(full(), { tvDefaultSourceProviderId: null, tvDefaultManagerProviderId: null }), apiClient.ticketOf("updateManagerPreferences"))
        verify(!child(movies, "rowDetail").visible)
        verify(!child(series, "rowProblem").visible)
        compare(child(series, "selectValue").text, "Let Elixir choose (recommended)")
    }

    function test_a_new_server_says_when_no_add_on_can_add_a_kind() {
        var page = makePage("sources", empty())
        var kinds = { "sources.movies": ["movie", "movies"], "sources.series": ["series", "TV shows"], "sources.anime": ["anime", "anime"] }
        for (var name in kinds) {
            var one = row(page, name)
            compare(child(one, "selectValue").text, "Let Elixir choose (recommended)")
            compare(child(one, "routeChoice:" + kinds[name][0]).options.length, 1)
            compare(child(one, "rowDetail").text, "No add-on can add new " + kinds[name][1] + " yet.")
            compare(one.detailTone, "")
        }
    }

    function test_a_chosen_add_on_that_is_gone_is_shown_by_name() {
        var page = makePage("sources", withPrefs(full(), { moviesDefaultSourceProviderId: null, moviesDefaultManagerProviderId: other }))
        var movies = row(page, "sources.movies")
        compare(child(movies, "selectValue").text, "The add-on chosen before (not installed)")
        // picking it again sends nothing; picking another does
        bring(page, "sources.movies")
        pick(page, child(movies, "routeChoice:movie"), "auto")
        compare(sentRecord(), record("", sonarr, sonarr, "", torrentio, torrentio, full().preferences.languagePreference))
    }

    // ---- who sees what, and the index's words ----

    function test_an_admin_who_is_not_the_owner_sees_both_parts() {
        apiClient.homeRole = "member"
        apiClient.capabilities = ["settings_view", "settings_manage"]
        var page = makePage("privacy")
        verify(row(page, "privacy.streams").visible)
        verify(row(page, "privacy.language").visible)
        page.openGroup("sources")
        verify(row(page, "sources.movies").visible)
        verify(row(page, "sources.anime").visible)
    }

    function test_a_viewer_sees_neither_part_and_nothing_is_asked() {
        apiClient.homeRole = "member"
        apiClient.capabilities = ["settings_view"]
        var page = createTemporaryObject(pageComponent, host, { open: "privacy" })
        verify(page !== null)
        waitForRendering(page)
        verify(!page.isShown("privacy"))
        verify(!page.openGroup("privacy"))
        verify(!page.openGroup("sources"))
        verify(group(page, "privacy") === null)
        verify(group(page, "sources") === null)
        compare(apiClient.sent("fetchManagerPreferences"), 0)
        compare(apiClient.sent("fetchExtensionsCatalog"), 0)
    }

    function test_the_rows_carry_the_words_of_the_index() {
        var page = makePage("privacy")
        var sections = [["privacy", "downloads", ["privacy.streams", "privacy.language"]],
                        ["sources", "where-new-titles-come-from", ["sources.movies", "sources.series", "sources.anime"]]]
        for (var s = 0; s < sections.length; ++s) {
            page.openGroup(sections[s][0])
            settle(page)
            var listed = null
            var all = page.index.group(sections[s][0]).sections
            for (var i = 0; i < all.length; ++i) {
                if (all[i].id === sections[s][1]) {
                    listed = all[i]
                }
            }
            verify(listed !== null)
            compare(listed.rows, sections[s][2])               // every row the index lists is built
            var section = child(group(page, sections[s][0]), "section:" + sections[s][1])
            verify(section.visible)
            compare(section.entry.title, listed.title)
            for (var r = 0; r < listed.rows.length; ++r) {
                var one = row(page, listed.rows[r])
                verify(one.visible, listed.rows[r] + " is shown")
                compare(one.title, page.index.row(listed.rows[r]).title)
                compare(one.help, page.index.row(listed.rows[r]).help)
                compare(child(one, "rowTitle").text, page.index.row(listed.rows[r]).title)
            }
        }
        compare(child(group(page, "sources"), "sectionNote").text, "One choice for the whole server.")
    }

    // An answer older than a save, and then asking again fails: the rows wait, and say why.
    function test_when_what_is_saved_could_not_be_checked_the_rows_say_so_and_can_ask_again() {
        var page = makePage("sources")
        var pane = group(page, "sources")
        var notice = child(pane, "checkNotice")
        verify(!notice.visible)
        page.find.load()                                       // out before the save
        var early = page.find.loadTicket
        var movies = row(page, "sources.movies")
        bring(page, "sources.movies")
        pick(page, child(movies, "routeChoice:movie"), "auto")
        apiClient.serverSays(withPrefs(full(), { moviesDefaultSourceProviderId: null, moviesDefaultManagerProviderId: null }), apiClient.ticketOf("updateManagerPreferences"))
        apiClient.serverSays(full(), early)                     // the old answer comes last
        apiClient.answer("Connection refused", page.find.loadTicket)
        verify(notice.visible)
        compare(child(notice, "loadNoticeFailed").text, "Could not check what is saved, so changes are on hold. The server did not answer.")
        verify(child(movies, "routeChoice:movie").busy)
        var before = apiClient.sent("fetchManagerPreferences")
        waitForRendering(page)
        mouseClick(child(notice, "loadNoticeAgain"))
        compare(apiClient.sent("fetchManagerPreferences"), before + 1)
        apiClient.serverSays(withPrefs(full(), { moviesDefaultSourceProviderId: null, moviesDefaultManagerProviderId: null }), page.find.loadTicket)
        verify(!notice.visible)
        verify(!child(movies, "routeChoice:movie").busy)
        compare(child(movies, "selectValue").text, "Let Elixir choose (recommended)")
        // the rules for downloads say so too
        page.find.checkFailed = true
        page.openGroup("privacy")
        settle(page)
        verify(child(group(page, "privacy"), "checkNotice").visible)
    }

    // ---- requests that never answer ----

    function test_a_first_load_that_never_answers_says_so_in_both_groups_and_can_be_tried_again() {
        var page = makePage("sources", null)
        page.find.loadLimit = 50
        var pane = group(page, "sources")
        var notice = child(pane, "loadNotice")
        tryVerify(function() { return notice.failed })
        compare(child(notice, "loadNoticeFailed").text, "Could not load where new titles come from. The server did not answer.")
        verify(!row(page, "sources.movies").visible)
        verify(!child(notice, "loadNoticeAgain").busy)
        page.openGroup("privacy")
        settle(page)
        var other = child(group(page, "privacy"), "loadNotice")
        verify(other.failed)
        compare(child(other, "loadNoticeFailed").text, "Could not load the rules for downloads. The server did not answer.")
        page.find.loadLimit = 60000
        waitForRendering(page)
        mouseClick(child(other, "loadNoticeAgain"))
        verify(page.find.loadTicket !== 0)
        apiClient.serverSays(full(), page.find.loadTicket)
        verify(!other.visible)
        verify(row(page, "privacy.streams").visible)
    }

    function test_a_check_that_never_answers_says_changes_are_on_hold_rather_than_leaving_the_rows_shut() {
        var page = makePage("sources")
        var pane = group(page, "sources")
        var notice = child(pane, "checkNotice")
        page.find.load()                                       // out before the save
        var early = page.find.loadTicket
        var movies = row(page, "sources.movies")
        bring(page, "sources.movies")
        pick(page, child(movies, "routeChoice:movie"), "auto")
        apiClient.serverSays(withPrefs(full(), { moviesDefaultSourceProviderId: null, moviesDefaultManagerProviderId: null }), apiClient.ticketOf("updateManagerPreferences"))
        apiClient.serverSays(full(), early)                     // the old answer comes last
        verify(page.find.behind)
        verify(page.find.loadTicket !== 0)                      // asked again; it never answers
        page.find.loadLimit = 50
        tryVerify(function() { return notice.visible })
        compare(child(notice, "loadNoticeFailed").text, "Could not check what is saved, so changes are on hold. The server did not answer.")
        verify(child(movies, "routeChoice:movie").busy)
        page.find.loadLimit = 60000
        var before = apiClient.sent("fetchManagerPreferences")
        waitForRendering(page)
        mouseClick(child(notice, "loadNoticeAgain"))
        compare(apiClient.sent("fetchManagerPreferences"), before + 1)
        apiClient.serverSays(withPrefs(full(), { moviesDefaultSourceProviderId: null, moviesDefaultManagerProviderId: null }), page.find.loadTicket)
        verify(!notice.visible)
        verify(!child(movies, "routeChoice:movie").busy)
    }

    // A save that gets no answer: the rows hold until a check answers well, a check that gets no
    // answer says changes are on hold in both groups, and only then is the sentence beside them.
    function test_a_save_that_never_answers_holds_the_rows_until_the_server_says_what_it_has() {
        var page = makePage("sources")
        page.find.loadLimit = 50
        var series = row(page, "sources.series")
        var movies = row(page, "sources.movies")
        var notice = child(group(page, "sources"), "checkNotice")
        bring(page, "sources.series")
        page.find.seriesSaving.limit = 50
        pick(page, child(series, "routeChoice:series"), "auto")
        tryCompare(page.find.seriesSaving, "busy", false)
        compare(child(series, "rowProblemText").text, "No answer came. Check whether it happened before you try again.")
        verify(child(movies, "routeChoice:movie").busy)          // held while the check is out
        verify(!child(movies, "rowDetail").visible)              // nothing said that is not known
        verify(!page.find.setRoute("movie", "auto"))
        tryVerify(function() { return notice.visible })          // the check gets no answer either
        compare(child(notice, "loadNoticeFailed").text, "Could not check what is saved, so changes are on hold. The server did not answer.")
        verify(child(movies, "routeChoice:movie").busy)
        verify(!child(movies, "rowDetail").visible)
        page.openGroup("privacy")
        settle(page)
        verify(child(group(page, "privacy"), "checkNotice").visible)
        verify(child(row(page, "privacy.streams"), "streamsChoice").busy)
        page.find.loadLimit = 60000
        page.openGroup("sources")
        settle(page)
        waitForRendering(page)
        mouseClick(child(notice, "loadNoticeAgain"))
        apiClient.serverSays(full(), page.find.loadTicket)
        verify(!notice.visible)
        verify(!child(movies, "routeChoice:movie").busy)
        compare(child(movies, "rowDetail").text, "No answer came for the last change here or beside it. What is shown is what the server has.")
        compare(child(series, "rowProblemText").text, "No answer came. Check whether it happened before you try again.")
    }
}
