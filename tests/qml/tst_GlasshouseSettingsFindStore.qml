import QtQuick
import QtTest
import "../../src/qml/glasshouse/settings" as Settings
import "support" as Support

// The store behind where new titles come from, the language of downloads and the streams rule,
// alone on a stand-in client. What it asks for and when, the words it says for what the server
// reports, that each change sends the whole record with only the one change made, that two
// changes to the record are never out at once, and how a failed save is told to every row it
// touched.
TestCase {
    id: testCase
    name: "GlasshouseSettingsFindStore"
    when: windowShown

    Support.TicketClient {
        id: apiClient
        property var mediaManagerPreferences: ({})
        property var extensionsInstalled: []
        signal extensionsCatalogChanged()
        function fetchManagerPreferences() { note("fetchManagerPreferences", []) }
        function fetchExtensionsCatalog() { note("fetchExtensionsCatalog", []) }
        function updateManagerPreferences(a, b, c, d, e, f, g) { note("updateManagerPreferences", [a, b, c, d, e, f, g]) }
        function updateStreamHttpEgressPolicy(policy) { note("updateStreamHttpEgressPolicy", [policy]) }
        // The server's answer to the ticket a call went out under: the record as the client keeps
        // it, then the ticket's own answer.
        function serverSays(raw, call) {
            mediaManagerPreferences = testCase.normalized(raw)
            mediaManagerPreferencesChanged()
            return answer(undefined, ticketOf(call || "fetchManagerPreferences"))
        }
        function catalogueSays(installed) {
            extensionsInstalled = installed
            extensionsCatalogChanged()
            return answer(undefined, ticketOf("fetchExtensionsCatalog"))
        }
    }

    Window {
        id: testWindow
        width: 400; height: 300
        visible: true
        Item { id: host; anchors.fill: parent }
    }

    Component { id: storeComponent; Settings.FindStore {} }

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

    function init() {
        apiClient.forget()
        apiClient.authToken = "token"
        apiClient.mediaManagerPreferences = ({})
        apiClient.extensionsInstalled = []
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
    }

    // The store, loaded with `raw` unless it is null.
    function makeStore(raw) {
        var store = createTemporaryObject(storeComponent, host)
        verify(store !== null)
        if (raw !== null) {
            store.load()
            apiClient.serverSays(raw === undefined ? full() : raw)
            verify(store.loaded)
        }
        return store
    }
    function args() { return JSON.stringify(apiClient.last("updateManagerPreferences").args) }
    function labels(options) { return JSON.stringify(options.map(function(one) { return one.label })) }

    function test_it_asks_for_nothing_until_told_and_nothing_when_signed_out() {
        var store = makeStore(null)
        compare(apiClient.calls.length, 0)
        apiClient.authToken = ""
        store.load()
        compare(apiClient.calls.length, 0)
        verify(!store.loading)
        apiClient.authToken = "token"
        store.load()
        compare(apiClient.sent("fetchManagerPreferences"), 1)
        compare(apiClient.sent("fetchExtensionsCatalog"), 1)
        compare(apiClient.outsideTickets, 0)
        verify(apiClient.ticketOf("fetchManagerPreferences") !== apiClient.ticketOf("fetchExtensionsCatalog"))   // each its own ticket
        verify(store.loading)
        store.load()                                          // one of each at a time
        compare(apiClient.sent("fetchManagerPreferences"), 1)
        compare(apiClient.sent("fetchExtensionsCatalog"), 1)
        apiClient.serverSays(full())
        verify(store.loaded)
        verify(!store.loading)
        store.load()                                          // the add-on list is still out: only the record is asked again
        compare(apiClient.sent("fetchManagerPreferences"), 2)
        compare(apiClient.sent("fetchExtensionsCatalog"), 1)
        apiClient.catalogueSays([])
        apiClient.serverSays(full())
        store.load()                                          // the list of add-ons is asked for once
        compare(apiClient.sent("fetchManagerPreferences"), 3)
        compare(apiClient.sent("fetchExtensionsCatalog"), 1)
    }

    function test_the_list_of_add_ons_is_not_asked_for_during_a_look_and_is_after_it_when_never_in() {
        var store = makeStore(null)
        store.lookBusy = true
        store.load()
        compare(apiClient.sent("fetchExtensionsCatalog"), 0)  // the look's answer would be thrown away
        compare(store.loadCatalogue(), 0)
        compare(apiClient.sent("fetchExtensionsCatalog"), 0)
        compare(apiClient.sent("fetchManagerPreferences"), 1)
        apiClient.serverSays(full())
        store.lookBusy = false                                // the look is over, and the list was never in
        store.load()
        compare(apiClient.sent("fetchExtensionsCatalog"), 1)
        // whoever else asks while one is out shares it
        compare(store.loadCatalogue(), apiClient.ticketOf("fetchExtensionsCatalog"))
        compare(apiClient.sent("fetchExtensionsCatalog"), 1)
        apiClient.catalogueSays([])
        apiClient.serverSays(full())
        store.load()
        compare(apiClient.sent("fetchExtensionsCatalog"), 1)
        // the record alone, as the sources ask for it
        store.loadRecord()
        compare(apiClient.sent("fetchExtensionsCatalog"), 1)
        compare(apiClient.sent("fetchManagerPreferences"), 3)
    }

    function test_nothing_can_be_changed_before_the_record_is_in() {
        var store = makeStore(null)
        store.load()
        verify(!store.setRoute("movie", "auto"))
        verify(!store.setLanguageMode("prefer"))
        verify(!store.setTick("animeDubbed", false))
        store.setStreams("direct_only")
        compare(apiClient.sent("updateManagerPreferences"), 0)
        compare(apiClient.sent("updateStreamHttpEgressPolicy"), 0)
    }

    function test_a_failed_first_load_says_so_and_a_failed_refresh_changes_nothing() {
        var store = makeStore(null)
        store.load()
        apiClient.answer("The server did not answer", apiClient.ticketOf("fetchManagerPreferences"))
        verify(store.failed)
        verify(!store.loaded)
        verify(!store.loading)
        compare(store.failure, "The server did not answer")
        store.load()
        verify(store.loading)
        apiClient.serverSays(full())
        verify(store.loaded)
        verify(!store.failed)
        compare(store.failure, "")
        store.load()
        apiClient.answer("Gone", apiClient.ticketOf("fetchManagerPreferences"))
        verify(store.loaded)
        verify(!store.failed)
        compare(store.failure, "")
        compare(store.route.movie, "suite")                   // still showing what it had
    }

    function test_a_failed_list_of_add_ons_is_not_a_failed_load() {
        var store = makeStore(null)
        store.load()
        apiClient.answer("No list", apiClient.ticketOf("fetchExtensionsCatalog"))
        verify(!store.failed)
        verify(store.loading)
        apiClient.serverSays(full())
        verify(store.loaded)
        store.load()
        compare(apiClient.sent("fetchExtensionsCatalog"), 2)  // and it is asked for again next time
    }

    function test_the_choices_for_each_kind_of_title() {
        var store = makeStore(full())
        // a saved source that is on offer is the choice in use, as today
        compare(store.route.movie, "suite")
        compare(store.route.series, "suite")
        compare(store.route.anime, "suite")
        compare(labels(store.routeOptions.movie), JSON.stringify(["Let Elixir choose (recommended)", "Elixir's own sources", "Radarr"]))
        compare(labels(store.routeOptions.series), JSON.stringify(["Let Elixir choose (recommended)", "Elixir's own sources", "Sonarr"]))
        compare(store.routeOptions.series[2].value, "manager:" + sonarr)
        compare(store.routeNotes.movie, "")
        // an add-on with no source saved
        apiClient.serverSays(withPrefs(full(), { moviesDefaultSourceProviderId: null }))
        compare(store.route.movie, "manager:" + radarr)
        compare(store.route.series, "suite")
        // nothing saved
        apiClient.serverSays(withPrefs(full(), { moviesDefaultSourceProviderId: null, moviesDefaultManagerProviderId: null }))
        compare(store.route.movie, "auto")
    }

    function test_a_new_server_has_nothing_to_choose_and_says_so() {
        var store = makeStore(empty())
        var kinds = { movie: "movies", series: "TV shows", anime: "anime" }
        for (var kind in kinds) {
            compare(store.route[kind], "auto")
            compare(labels(store.routeOptions[kind]), JSON.stringify(["Let Elixir choose (recommended)"]))
            compare(store.routeNotes[kind], "No add-on can add new " + kinds[kind] + " yet.")
        }
        // and the language choice a new server starts on is "Any language", with every box ticked
        compare(store.languageMode, "off")
        compare(store.languageModeOptions[0].label, "Any language (recommended)")
        compare(store.tickCount, 5)
        compare(store.lockedTick, "")
    }

    function test_a_chosen_add_on_that_cannot_be_offered_is_kept_by_name() {
        // a saved source the server still knows but no longer offers (it needs setting up)
        var raw = full()
        raw.moviesSourceCandidates = []
        raw.moviesManagerCandidates = []
        raw.preferences.moviesDefaultManagerProviderId = null
        var store = makeStore(raw)
        compare(store.route.movie, "kept")
        var options = store.routeOptions.movie
        compare(options[options.length - 1].label, "Torrentio (not working)")
        compare(labels(options), JSON.stringify(["Let Elixir choose (recommended)", "Torrentio (not working)"]))
        // the list of installed add-ons says it is gone
        apiClient.catalogueSays([{ extension_id: "stack.98a1d7b3.radarr", name: "Radarr", enabled: true }])
        compare(store.routeOptions.movie[1].label, "Torrentio (not installed)")
        apiClient.catalogueSays([{ extension_id: "elx:standinpublisher/torrentio-source", name: "Torrentio", enabled: true }])
        compare(store.routeOptions.movie[1].label, "Torrentio (not working)")
        // turned off
        raw.sourceSuiteProviders[0].instanceEnabled = false
        apiClient.mediaManagerPreferences = normalized(raw)
        apiClient.mediaManagerPreferencesChanged()
        compare(store.routeOptions.movie[1].label, "Torrentio (turned off)")
        // known nowhere
        raw.sourceSuiteProviders = []
        apiClient.mediaManagerPreferences = normalized(raw)
        apiClient.mediaManagerPreferencesChanged()
        compare(store.routeOptions.movie[1].label, "The add-on chosen before (not installed)")
        // picking it again sends nothing, and the rest of the record keeps it as it is
        verify(!store.setRoute("movie", "kept"))
        compare(apiClient.sent("updateManagerPreferences"), 0)
        verify(store.setRoute("series", "auto"))
        compare(args(), JSON.stringify(["", "", sonarr, torrentio, "", torrentio, raw.preferences.languagePreference]))
    }

    function test_a_kept_add_on_takes_its_name_from_another_kind() {
        var raw = full()
        raw.preferences.animeDefaultSourceProviderId = null
        raw.animeManagerCandidates = []
        var store = makeStore(raw)
        compare(store.route.anime, "kept")
        compare(store.routeOptions.anime[store.routeOptions.anime.length - 1].label, "Sonarr (not working)")
    }

    function test_choosing_where_titles_come_from_sends_the_whole_record_with_one_change() {
        var store = makeStore(withPrefs(full(), { moviesDefaultSourceProviderId: null }))
        var lang = full().preferences.languagePreference
        // an add-on: names it and clears the source
        verify(store.setRoute("series", "manager:" + sonarr))
        compare(apiClient.sent("updateManagerPreferences"), 1)
        compare(apiClient.outsideTickets, 0)
        compare(apiClient.ticketOf("updateManagerPreferences"), store.seriesSaving.ticket)
        compare(args(), JSON.stringify([radarr, sonarr, sonarr, "", "", torrentio, lang]))
        apiClient.serverSays(withPrefs(full(), { moviesDefaultSourceProviderId: null, tvDefaultSourceProviderId: null }), "updateManagerPreferences")
        compare(store.route.series, "manager:" + sonarr)
        verify(store.seriesSaving.done)
        verify(!store.movieSaving.done)                       // "Saved" beside the row that changed only
        // Elixir's own sources: clears the add-on and names the first source on offer
        verify(store.setRoute("movie", "suite"))
        compare(args(), JSON.stringify(["", sonarr, sonarr, torrentio, "", torrentio, lang]))
        apiClient.serverSays(withPrefs(full(), { moviesDefaultManagerProviderId: null, tvDefaultSourceProviderId: null }), "updateManagerPreferences")
        // letting Elixir choose clears both
        verify(store.setRoute("anime", "auto"))
        compare(args(), JSON.stringify(["", sonarr, "", torrentio, "", "", lang]))
        apiClient.serverSays(empty(), "updateManagerPreferences")
        // picking the choice in use sends nothing
        verify(!store.setRoute("anime", "auto"))
        compare(apiClient.sent("updateManagerPreferences"), 3)
        compare(apiClient.sent("fetchManagerPreferences"), 1) // the answer is the record: nothing asked again
    }

    function test_own_sources_keep_the_source_that_is_saved() {
        var raw = full()
        var second = Object.assign(torrentioOffer(), { providerId: other, instanceName: "Second" })
        raw.tvSourceCandidates = [second, torrentioOffer()]
        raw.preferences.tvDefaultManagerProviderId = sonarr
        var store = makeStore(raw)
        compare(store.route.series, "suite")
        verify(store.setRoute("series", "manager:" + sonarr))
        // the saved source is the one named back when own sources are chosen again, not the first
        compare(args(), JSON.stringify([radarr, sonarr, sonarr, torrentio, "", torrentio, raw.preferences.languagePreference]))
        apiClient.answer(undefined, apiClient.ticketOf("updateManagerPreferences"))
        raw.preferences.tvDefaultSourceProviderId = torrentio
        raw.preferences.tvDefaultManagerProviderId = sonarr
        raw.tvSourceCandidates = [second]                    // saved source no longer offered: then the first on offer
        apiClient.mediaManagerPreferences = normalized(raw)
        apiClient.mediaManagerPreferencesChanged()
        compare(store.route.series, "manager:" + sonarr)
        verify(store.setRoute("series", "suite"))
        compare(args(), JSON.stringify([radarr, "", sonarr, torrentio, other, torrentio, raw.preferences.languagePreference]))
    }

    function test_the_language_ticks_show_what_the_server_has() {
        var store = makeStore(withPrefs(full(), { languagePreference: language("prefer", [], ["EN"], ["dual_audio"]) }))
        compare(JSON.stringify(store.ticks), JSON.stringify({ movieEnglish: false, tvEnglish: true, animeSubtitled: false, animeDual: true, animeDubbed: false }))
        compare(store.tickCount, 2)
        compare(store.lockedTick, "")
        compare(labels(store.tickChoices), JSON.stringify(["Movies in English", "TV shows in English",
            "Anime in Japanese with English subtitles", "Anime with Japanese and English audio", "Anime dubbed in English"]))
        compare(labels(store.languageModeOptions), JSON.stringify(["Any language (recommended)", "Prefer these",
            "Prefer these, hold back any of unknown language"]))
        compare(store.languageMode, "prefer")
        // one left while preferring: it cannot be unticked
        apiClient.serverSays(withPrefs(full(), { languagePreference: language("require_review", [], [], ["dual_audio"]) }))
        compare(store.lockedTick, "animeDual")
        verify(!store.canUntick("animeDual"))
        verify(store.canUntick("movieEnglish"))
        verify(!store.setTick("animeDual", false))
        compare(apiClient.sent("updateManagerPreferences"), 0)
        compare(store.keepOneWords, "Keep at least one ticked, or choose Any language.")
        // with any language every box may go
        apiClient.serverSays(withPrefs(full(), { languagePreference: language("off", [], [], ["dual_audio"]) }))
        compare(store.lockedTick, "")
        verify(store.canUntick("animeDual"))
        // nothing ticked: a "Prefer" choice cannot be picked
        apiClient.serverSays(withPrefs(full(), { languagePreference: language("off", [], [], []) }))
        compare(store.tickCount, 0)
        verify(!store.canChooseMode("prefer"))
        verify(!store.canChooseMode("require_review"))
        verify(store.canChooseMode("off"))
        verify(!store.setLanguageMode("prefer"))
        compare(apiClient.sent("updateManagerPreferences"), 0)
        // a mode the screen does not offer is shown, not changed
        apiClient.serverSays(withPrefs(full(), { languagePreference: Object.assign(language("off", ["en"], [], []), { mode: "strict" }) }))
        compare(store.languageMode, "strict")
        compare(store.languageModeOptions[3].label, "Set some other way")
    }

    function test_a_tick_sends_the_whole_language_with_one_change() {
        var saved = language("prefer", ["en", "fr"], ["en"], ["ja_audio_en_subs", "dual_audio", "en_audio"])
        saved.movie.subtitles = ["en"]
        saved.unknownLanguage = "allow"
        var store = makeStore(withPrefs(full(), { languagePreference: saved }))
        verify(store.setTick("movieEnglish", false))
        compare(apiClient.ticketOf("updateManagerPreferences"), store.languageSaving.ticket)
        var sent = JSON.parse(JSON.stringify(saved))
        sent.movie.audio = ["fr"]                             // the other language and the subtitles stay
        compare(args(), JSON.stringify([radarr, sonarr, sonarr, torrentio, torrentio, torrentio, sent]))
        apiClient.serverSays(withPrefs(full(), { languagePreference: sent }), "updateManagerPreferences")
        verify(!store.ticks.movieEnglish)                     // and it stays unticked
        verify(store.languageSaving.done)
        verify(store.setTick("animeDubbed", false))
        var next = JSON.parse(JSON.stringify(sent))
        next.anime.profiles = ["ja_audio_en_subs", "dual_audio"]
        compare(args(), JSON.stringify([radarr, sonarr, sonarr, torrentio, torrentio, torrentio, next]))
        apiClient.serverSays(withPrefs(full(), { languagePreference: next }), "updateManagerPreferences")
        verify(store.setTick("animeDubbed", true))
        compare(JSON.stringify(apiClient.last("updateManagerPreferences").args[6].anime.profiles), JSON.stringify(["ja_audio_en_subs", "dual_audio", "en_audio"]))
        apiClient.answer(undefined, apiClient.ticketOf("updateManagerPreferences"))
        // a tick that is already so sends nothing
        verify(!store.setTick("tvEnglish", true))
        compare(apiClient.sent("updateManagerPreferences"), 3)
    }

    function test_the_language_choice_sets_holding_back_with_it() {
        var store = makeStore(full())
        var lang = full().preferences.languagePreference
        verify(store.setLanguageMode("require_review"))
        var sent = JSON.parse(JSON.stringify(lang))
        sent.mode = "require_review"
        sent.unknownLanguage = "require_review"
        compare(args(), JSON.stringify([radarr, sonarr, sonarr, torrentio, torrentio, torrentio, sent]))
        apiClient.serverSays(withPrefs(full(), { languagePreference: sent }), "updateManagerPreferences")
        compare(store.languageMode, "require_review")
        verify(store.setLanguageMode("off"))
        var back = JSON.parse(JSON.stringify(lang))
        back.mode = "off"
        compare(args(), JSON.stringify([radarr, sonarr, sonarr, torrentio, torrentio, torrentio, back]))
        apiClient.answer(undefined, apiClient.ticketOf("updateManagerPreferences"))
        compare(store.languageMode, "require_review")         // the answer did not say it changed: nothing pretends
    }

    function test_two_changes_to_the_record_are_never_out_at_once() {
        var store = makeStore(full())
        verify(store.setRoute("movie", "auto"))
        verify(store.recordBusy)
        verify(!store.setRoute("series", "auto"))
        verify(!store.setTick("animeDubbed", false))
        verify(!store.setRoute("movie", "manager:" + radarr))
        compare(apiClient.sent("updateManagerPreferences"), 1)
        // the streams rule waits too: its answer is the whole record as well
        verify(!store.setStreams("always_protected"))
        compare(apiClient.sent("updateStreamHttpEgressPolicy"), 0)
        apiClient.serverSays(withPrefs(full(), { moviesDefaultSourceProviderId: null, moviesDefaultManagerProviderId: null }), "updateManagerPreferences")
        verify(!store.recordBusy)
        verify(store.setStreams("always_protected"))
        verify(store.recordBusy)
        verify(!store.setRoute("series", "auto"))             // and the record waits for it
        compare(apiClient.sent("updateManagerPreferences"), 1)
        apiClient.serverSays(withPrefs(full(), { moviesDefaultSourceProviderId: null, moviesDefaultManagerProviderId: null,
                                                 streamHttpEgressPolicy: "always_protected" }), "updateStreamHttpEgressPolicy")
        verify(!store.recordBusy)
        verify(store.setRoute("series", "auto"))
    }

    function test_try_again_waits_its_turn_behind_another_save() {
        var store = makeStore(full())
        verify(store.setRoute("movie", "manager:" + radarr))
        apiClient.answer("The server is busy", apiClient.ticketOf("updateManagerPreferences"))
        apiClient.serverSays(full())                          // the record asked for again after the failure
        verify(store.movieSaving.offersRetry)
        verify(store.setRoute("series", "manager:" + sonarr))
        compare(apiClient.sent("updateManagerPreferences"), 2)
        // while the TV shows save is out, Movies offers no "Try again", and one sends nothing
        verify(!store.movieSaving.offersRetry)
        verify(!store.movieSaving.retry())
        compare(apiClient.sent("updateManagerPreferences"), 2)
        apiClient.serverSays(withPrefs(full(), { tvDefaultSourceProviderId: null }), "updateManagerPreferences")
        // after it, Movies goes again from the record as it now is: TV shows keeps its new add-on
        verify(store.movieSaving.offersRetry)
        verify(store.movieSaving.retry())
        compare(apiClient.sent("updateManagerPreferences"), 3)
        compare(apiClient.ticketOf("updateManagerPreferences"), store.movieSaving.ticket)
        compare(args(), JSON.stringify([radarr, sonarr, sonarr, "", "", torrentio, full().preferences.languagePreference]))
        verify(store.recordBusy)
    }

    function test_a_failed_save_is_told_to_every_row_it_touched_and_the_record_is_asked_again() {
        var store = makeStore(full())
        verify(store.setRoute("anime", "manager:" + sonarr))
        apiClient.answer("provider is not a valid manager for the selected media type", apiClient.ticketOf("updateManagerPreferences"))
        compare(store.animeSaving.error, "Could not save. That add-on cannot add titles of this kind right now.")
        compare(store.recordProblems.anime, "")               // its own row says it already
        compare(store.recordProblems.movie, store.recordProblemWords)
        compare(store.recordProblems.series, store.recordProblemWords)
        compare(store.recordProblems.language, store.recordProblemWords)
        compare(store.route.anime, "suite")                   // still what the server has
        // part of it may have been saved: the record is asked for again, as the store's own
        compare(apiClient.sent("fetchManagerPreferences"), 2)
        verify(apiClient.ticketOf("fetchManagerPreferences") !== apiClient.ticketOf("updateManagerPreferences"))
        compare(apiClient.outsideTickets, 0)
        apiClient.serverSays(withPrefs(full(), { animeDefaultSourceProviderId: null }))
        compare(store.route.anime, "manager:" + sonarr)       // the truth, whatever the failure said
        verify(store.loaded)
        // the next save that works clears the words
        verify(store.setRoute("movie", "auto"))
        apiClient.serverSays(withPrefs(full(), { moviesDefaultSourceProviderId: null, moviesDefaultManagerProviderId: null }), "updateManagerPreferences")
        compare(store.recordProblems.movie, "")
        compare(store.recordProblems.language, "")
    }

    function test_the_record_is_not_asked_for_while_a_save_is_out() {
        var store = makeStore(full())
        verify(store.setTick("animeDubbed", false))
        store.load()                                          // its answer could be older than the save
        compare(apiClient.sent("fetchManagerPreferences"), 1)
        apiClient.answer("Gone", apiClient.ticketOf("updateManagerPreferences"))
        compare(apiClient.sent("fetchManagerPreferences"), 2) // after it, once, for the load and the failure both
        apiClient.serverSays(full())
        compare(apiClient.sent("fetchManagerPreferences"), 2)
        // a load asked for during a save that works goes after it
        verify(store.setTick("animeDubbed", false))
        store.load()
        compare(apiClient.sent("fetchManagerPreferences"), 2)
        apiClient.serverSays(full(), "updateManagerPreferences")
        compare(apiClient.sent("fetchManagerPreferences"), 3)
    }

    function test_a_load_that_comes_back_after_a_save_is_asked_again_and_holds_changes_meanwhile() {
        var store = makeStore(full())
        store.load()                                          // out before the save
        compare(apiClient.sent("fetchManagerPreferences"), 2)
        var early = apiClient.ticketOf("fetchManagerPreferences")
        verify(store.setRoute("movie", "auto"))
        apiClient.serverSays(withPrefs(full(), { moviesDefaultSourceProviderId: null, moviesDefaultManagerProviderId: null }), "updateManagerPreferences")
        compare(store.route.movie, "auto")
        // the load's answer, from before the save, comes last
        apiClient.mediaManagerPreferences = normalized(full())
        apiClient.mediaManagerPreferencesChanged()
        apiClient.answer(undefined, early)
        compare(apiClient.sent("fetchManagerPreferences"), 3) // so the record is asked for again
        verify(store.recordBusy)                              // and nothing is built from it meanwhile
        verify(!store.setRoute("series", "auto"))
        compare(apiClient.sent("updateManagerPreferences"), 1)
        apiClient.serverSays(withPrefs(full(), { moviesDefaultSourceProviderId: null, moviesDefaultManagerProviderId: null }))
        compare(store.route.movie, "auto")
        verify(!store.recordBusy)
        compare(apiClient.sent("fetchManagerPreferences"), 3)
        verify(store.setRoute("series", "auto"))
    }

    function test_retry_sends_the_change_again_from_the_record_as_it_now_is() {
        var store = makeStore(full())
        verify(store.setRoute("movie", "manager:" + radarr))
        apiClient.answer("The server is busy", apiClient.ticketOf("updateManagerPreferences"))
        compare(store.movieSaving.error, "Could not save. The server said: \u201CThe server is busy\u201D.")
        // the record comes back with a change made elsewhere meanwhile
        apiClient.serverSays(withPrefs(full(), { tvDefaultSourceProviderId: null }))
        verify(store.movieSaving.retry())
        compare(args(), JSON.stringify([radarr, sonarr, sonarr, "", "", torrentio, full().preferences.languagePreference]))
    }

    function test_a_save_dropped_by_a_sign_out_says_nothing() {
        var store = makeStore(full())
        verify(store.setRoute("movie", "auto"))
        var ticket = apiClient.ticketOf("updateManagerPreferences")
        apiClient.waiting = []
        apiClient.requestFinished(ticket, false, { ticket: ticket, ok: false, requests: 1, failed: 0, failures: [], cancelled: true, notSent: false })
        compare(store.movieSaving.error, "")
        compare(store.recordProblems.series, "")
        compare(apiClient.sent("fetchManagerPreferences"), 1)
    }

    function test_the_streams_rule_is_one_field_and_its_words() {
        var store = makeStore(full())
        compare(store.streams, "auto_http_only")
        compare(labels(store.streamOptions), JSON.stringify(["Unsecured links only (recommended)", "Every link", "None: unsecured links are refused"]))
        verify(!store.setStreams("auto_http_only"))           // the choice in use sends nothing
        verify(store.setStreams("direct_only"))
        compare(JSON.stringify(apiClient.last("updateStreamHttpEgressPolicy").args), JSON.stringify(["direct_only"]))
        compare(apiClient.outsideTickets, 0)
        compare(apiClient.ticketOf("updateStreamHttpEgressPolicy"), store.streamsSaving.ticket)
        compare(apiClient.sent("updateManagerPreferences"), 0)
        // a refusal is said by its own row alone: nothing else was sent
        apiClient.answer("invalid streamHttpEgressPolicy", apiClient.ticketOf("updateStreamHttpEgressPolicy"))
        compare(store.streamsSaving.error, "Could not save. The server did not accept that choice.")
        compare(store.recordProblems.movie, "")
        compare(store.recordProblems.language, "")
        compare(apiClient.sent("fetchManagerPreferences"), 1)
        verify(store.streamsSaving.retry())
        compare(apiClient.sent("updateStreamHttpEgressPolicy"), 2)
        apiClient.serverSays(withPrefs(full(), { streamHttpEgressPolicy: "direct_only" }), "updateStreamHttpEgressPolicy")
        verify(store.streamsSaving.done)
        apiClient.mediaManagerPreferences = normalized(withPrefs(full(), { streamHttpEgressPolicy: "always_protected" }))
        apiClient.mediaManagerPreferencesChanged()
        compare(store.streams, "always_protected")
        apiClient.mediaManagerPreferences = normalized(withPrefs(full(), { streamHttpEgressPolicy: "direct_only" }))
        apiClient.mediaManagerPreferencesChanged()
        compare(store.streams, "direct_only")
        compare(store.streamOptions.length, 3)
    }

    function test_the_servers_reasons_in_plain_words() {
        var store = makeStore(full())
        function said(message) { return store.plainFailure({ failures: [{ message: message }] }, "Could not save.") }
        compare(said("provider is not a valid acquisition source for the selected media type"),
                "Could not save. Elixir's own sources cannot find titles of this kind right now.")
        compare(said("invalid provider id"), "Could not save. That add-on was not recognised.")
        compare(said("invalid languagePreference: missing field"), "Could not save. The server did not accept these languages.")
        compare(said("invalid streamHttpEgressPolicy; expected auto_http_only, always_protected, or direct_only"),
                "Could not save. The server did not accept that choice.")
        compare(said("Stream HTTP egress policy is required."), "Could not save. The server did not accept that choice.")
        compare(said("Connection refused"), "Could not save. The server did not answer.")
        compare(said("The server is busy"), "Could not save. The server said: \u201CThe server is busy\u201D.")
        compare(said(""), "Could not save.")
        compare(store.plainFailure({ cancelled: true, failures: [] }, "Could not save."), "")
    }

    function test_a_failed_ask_after_an_old_answer_keeps_the_rows_waiting_and_says_so() {
        var store = makeStore(full())
        store.load()                                          // out before the save
        var early = apiClient.ticketOf("fetchManagerPreferences")
        verify(store.setRoute("movie", "auto"))
        apiClient.serverSays(withPrefs(full(), { moviesDefaultSourceProviderId: null, moviesDefaultManagerProviderId: null }), "updateManagerPreferences")
        apiClient.mediaManagerPreferences = normalized(full())   // the old answer comes last
        apiClient.mediaManagerPreferencesChanged()
        apiClient.answer(undefined, early)
        verify(store.behind)
        compare(apiClient.sent("fetchManagerPreferences"), 3)
        // asking again fails: the record shown is still the old one, so nothing may be built from it
        apiClient.answer("Connection refused", apiClient.ticketOf("fetchManagerPreferences"))
        verify(store.behind)
        verify(store.recordBusy)
        verify(store.checkFailed)
        compare(store.checkFailure, "Connection refused")
        compare(store.checkFailedWords, "Could not check what is saved, so changes are on hold.")
        verify(!store.setRoute("series", "auto"))
        compare(apiClient.sent("updateManagerPreferences"), 1)
        compare(apiClient.sent("fetchManagerPreferences"), 3) // no loop of asks by itself
        // "Try again" asks once more; a good answer lets changes through again
        store.refresh()
        compare(apiClient.sent("fetchManagerPreferences"), 4)
        apiClient.serverSays(withPrefs(full(), { moviesDefaultSourceProviderId: null, moviesDefaultManagerProviderId: null }))
        verify(!store.behind)
        verify(!store.checkFailed)
        compare(store.route.movie, "auto")
        verify(store.setRoute("series", "auto"))
    }

    function test_a_failed_ask_that_was_not_behind_says_nothing() {
        var store = makeStore(full())
        store.load()
        apiClient.answer("Gone", apiClient.ticketOf("fetchManagerPreferences"))
        verify(!store.behind)
        verify(!store.checkFailed)
        verify(!store.recordBusy)
    }

    function test_no_save_of_the_record_starts_while_a_source_switch_is_out() {
        var store = makeStore(full())
        store.switching = 1
        verify(store.recordBusy)
        verify(!store.setRoute("movie", "auto"))
        verify(!store.setTick("animeDubbed", false))
        verify(!store.setStreams("direct_only"))
        compare(apiClient.sent("updateManagerPreferences"), 0)
        compare(apiClient.sent("updateStreamHttpEgressPolicy"), 0)
        store.switching = 0
        verify(!store.recordBusy)
        verify(store.setRoute("movie", "auto"))
    }

    function test_a_look_does_not_ask_for_the_list_of_add_ons_again() {
        var store = makeStore(null)
        store.load()
        apiClient.catalogueSays([])
        apiClient.serverSays(full())
        compare(apiClient.sent("fetchExtensionsCatalog"), 1)
        store.lookBusy = true                                 // the look's own answer is the fresh list
        store.lookBusy = false
        store.load()
        compare(apiClient.sent("fetchExtensionsCatalog"), 1)
        compare(apiClient.sent("fetchManagerPreferences"), 2)
    }

    // ---- requests that never answer ----

    function test_a_first_load_that_never_answers_fails_and_can_be_asked_again() {
        var store = makeStore(null)
        store.loadLimit = 50
        store.load()
        var first = store.loadTicket
        tryCompare(store, "loadTicket", 0)
        verify(store.failed)
        verify(!store.loaded)
        verify(!store.loading)
        compare(store.failure, "The request timed out.")
        tryCompare(store, "catalogTicket", 0)                 // the list of add-ons is let go too
        verify(store.catalogWanted)
        store.load()                                          // "Try again" asks for both again
        compare(apiClient.sent("fetchManagerPreferences"), 2)
        compare(apiClient.sent("fetchExtensionsCatalog"), 2)
        // the first answer still comes: what it brought is taken
        apiClient.mediaManagerPreferences = normalized(full())
        apiClient.mediaManagerPreferencesChanged()
        apiClient.answer(undefined, first)
        verify(store.loaded)
        verify(!store.failed)
        compare(store.route.movie, "suite")
        verify(store.loadTicket !== 0)                        // the second is still waited for
    }

    function test_a_later_load_that_never_answers_changes_nothing_shown() {
        var store = makeStore(full())
        store.loadLimit = 50
        store.load()
        verify(store.loadTicket !== 0)
        tryCompare(store, "loadTicket", 0)
        verify(store.loaded)
        verify(!store.failed)
        verify(!store.checkFailed)
        verify(!store.behind)
        verify(!store.recordBusy)
        compare(store.route.movie, "suite")
        verify(store.setRoute("movie", "auto"))
    }

    function test_a_check_that_never_answers_says_changes_are_on_hold_and_can_be_tried_again() {
        var store = makeStore(full())
        store.loadLimit = 50
        store.load()                                          // out before the save
        var early = apiClient.ticketOf("fetchManagerPreferences")
        verify(store.setRoute("movie", "auto"))
        apiClient.serverSays(withPrefs(full(), { moviesDefaultSourceProviderId: null, moviesDefaultManagerProviderId: null }), "updateManagerPreferences")
        apiClient.answer(undefined, early)                    // may be older than the save
        verify(store.behind)
        compare(apiClient.sent("fetchManagerPreferences"), 3)
        verify(store.loadTicket !== 0)
        verify(!store.checkFailed)                            // still asking: nothing said yet
        tryCompare(store, "checkFailed", true)               // it never answers
        compare(store.loadTicket, 0)
        compare(store.checkFailure, "The request timed out.")
        verify(store.behind)
        verify(store.recordBusy)
        compare(apiClient.sent("fetchManagerPreferences"), 3) // no loop of asks by itself
        store.refresh()
        apiClient.serverSays(withPrefs(full(), { moviesDefaultSourceProviderId: null, moviesDefaultManagerProviderId: null }))
        verify(!store.behind)
        verify(!store.checkFailed)
        verify(store.setRoute("series", "auto"))
    }

    function test_a_late_answer_to_a_load_given_up_on_after_a_save_holds_changes_until_asked_again() {
        var store = makeStore(full())
        store.loadLimit = 50
        store.load()
        var lost = store.loadTicket
        tryCompare(store, "loadTicket", 0)
        verify(store.setRoute("movie", "auto"))
        apiClient.serverSays(withPrefs(full(), { moviesDefaultSourceProviderId: null, moviesDefaultManagerProviderId: null }), "updateManagerPreferences")
        compare(store.route.movie, "auto")
        // the old load answers at last, with the record from before the save
        apiClient.mediaManagerPreferences = normalized(full())
        apiClient.mediaManagerPreferencesChanged()
        apiClient.answer(undefined, lost)
        verify(store.behind)
        verify(store.recordBusy)
        verify(!store.setRoute("series", "auto"))
        // a late answer asks for nothing by itself: the rows say changes are on hold
        compare(apiClient.sent("fetchManagerPreferences"), 2)
        verify(store.checkFailed)
        compare(store.checkFailure, "")
        store.refresh()                                       // "Try again"
        compare(apiClient.sent("fetchManagerPreferences"), 3)
        apiClient.serverSays(withPrefs(full(), { moviesDefaultSourceProviderId: null, moviesDefaultManagerProviderId: null }))
        verify(!store.behind)
        verify(!store.checkFailed)
        compare(store.route.movie, "auto")
    }

    function test_a_late_answer_with_no_save_since_it_went_out_changes_nothing_and_asks_nothing() {
        var store = makeStore(full())
        store.loadLimit = 50
        store.load()
        var lost = store.loadTicket
        tryCompare(store, "loadTicket", 0)
        apiClient.mediaManagerPreferences = normalized(withPrefs(full(), { moviesDefaultSourceProviderId: null }))
        apiClient.mediaManagerPreferencesChanged()
        apiClient.answer(undefined, lost)
        compare(store.route.movie, "manager:" + radarr)       // the server's own record is taken
        verify(!store.behind)
        verify(!store.checkFailed)
        compare(apiClient.sent("fetchManagerPreferences"), 2)
    }

    // A server that answers every look after the limit: no late answer sends a look by itself.
    function test_late_answers_never_chase_new_looks() {
        var store = makeStore(full())
        store.loadLimit = 50
        store.movieSaving.limit = 50
        verify(store.setRoute("movie", "auto"))
        tryCompare(store.movieSaving, "busy", false)          // the save gets no answer
        compare(apiClient.sent("fetchManagerPreferences"), 2) // the check, sent by the give-up
        for (var round = 0; round < 3; ++round) {
            var check = store.loadTicket
            verify(check !== 0)
            tryCompare(store, "loadTicket", 0)                // the check gets no answer in time
            verify(store.checkFailed)
            verify(store.recordBusy)
            apiClient.mediaManagerPreferences = normalized(full())   // and then answers late
            apiClient.mediaManagerPreferencesChanged()
            apiClient.answer(undefined, check)
            compare(apiClient.sent("fetchManagerPreferences"), 2 + round)
            wait(120)                                         // nothing goes by itself meanwhile
            compare(apiClient.sent("fetchManagerPreferences"), 2 + round)
            verify(store.recordBusy)                          // still on hold, with "Try again"
            verify(store.checkFailed)
            if (round < 2) {
                store.refresh()
                compare(apiClient.sent("fetchManagerPreferences"), 3 + round)
            }
        }
        compare(apiClient.sent("fetchManagerPreferences"), 4)
    }

    function test_the_list_of_add_ons_that_never_answers_is_let_go_and_asked_for_again() {
        var store = makeStore(null)
        store.loadLimit = 50
        var gaveUp = []
        store.catalogGaveUp.connect(function(ticket) { gaveUp.push(ticket) })
        store.load()
        var lost = store.catalogTicket
        apiClient.serverSays(full())
        tryCompare(store, "catalogTicket", 0)
        compare(JSON.stringify(gaveUp), JSON.stringify([lost]))
        verify(store.catalogWanted)
        verify(!store.failed)                                 // not a failure of the load
        store.load()
        compare(apiClient.sent("fetchExtensionsCatalog"), 2)
        var next = store.catalogTicket
        apiClient.answer(undefined, lost)                     // a late answer settles nothing of the new one
        compare(store.catalogTicket, next)
    }

    function test_a_save_that_never_answers_holds_the_record_until_a_check_answers_well() {
        var store = makeStore(full())
        store.movieSaving.limit = 50
        verify(store.setRoute("movie", "auto"))
        var lost = apiClient.ticketOf("updateManagerPreferences")
        tryCompare(store.movieSaving, "busy", false)
        compare(store.movieSaving.error, store.movieSaving.gaveUpWords)
        // before the check answers, every row holds and a change is refused
        verify(store.behind)
        verify(store.recordBusy)
        verify(!store.setRoute("series", "auto"))
        verify(!store.setTick("animeDubbed", false))
        verify(!store.setStreams("direct_only"))
        verify(!store.movieSaving.offersRetry)
        compare(apiClient.sent("updateManagerPreferences"), 1)
        compare(store.recordProblems.series, "")              // not true yet
        compare(apiClient.sent("fetchManagerPreferences"), 2) // what the server has is asked for
        apiClient.serverSays(full())
        verify(!store.recordBusy)
        compare(store.recordProblems.series, "No answer came for the last change here or beside it. What is shown is what the server has.")
        compare(store.recordProblems.language, store.recordUnknownWords)
        compare(store.recordProblems.movie, "")               // its own row says it with the Ask's words
        // the save's answer comes at last: the record it brings is taken, and nothing is asked
        compare(apiClient.serverSays(withPrefs(full(), { moviesDefaultSourceProviderId: null, moviesDefaultManagerProviderId: null }), "updateManagerPreferences"), lost)
        verify(!store.behind)
        compare(apiClient.sent("fetchManagerPreferences"), 2)
        compare(store.route.movie, "auto")
        verify(store.setRoute("series", "auto"))
    }

    function test_a_check_after_a_save_that_never_answers_that_gets_no_answer_says_changes_are_on_hold() {
        var store = makeStore(full())
        store.loadLimit = 50
        store.movieSaving.limit = 50
        verify(store.setRoute("movie", "auto"))
        tryCompare(store.movieSaving, "busy", false)
        verify(store.loadTicket !== 0)
        verify(!store.checkFailed)
        tryCompare(store, "checkFailed", true)
        compare(store.checkFailure, "The request timed out.")
        verify(store.recordBusy)
        verify(!store.setRoute("series", "auto"))
        compare(store.recordProblems.series, "")
        compare(apiClient.sent("fetchManagerPreferences"), 2)
        store.refresh()                                       // "Try again"
        compare(apiClient.sent("fetchManagerPreferences"), 3)
        apiClient.serverSays(full())
        verify(!store.recordBusy)
        verify(!store.checkFailed)
        compare(store.recordProblems.series, store.recordUnknownWords)
    }

    function test_a_check_after_a_save_that_never_answers_that_fails_says_changes_are_on_hold() {
        var store = makeStore(full())
        store.languageSaving.limit = 50
        verify(store.setTick("animeDubbed", false))
        tryCompare(store.languageSaving, "busy", false)
        apiClient.answer("Connection refused", store.loadTicket)
        verify(store.checkFailed)
        verify(store.recordBusy)
        compare(store.recordProblems.movie, "")
        store.refresh()
        apiClient.serverSays(full())
        compare(store.recordProblems.movie, store.recordUnknownWords)
        compare(store.recordProblems.language, "")
    }

    function test_a_late_failure_of_a_save_given_up_on_holds_the_record_and_asks_nothing() {
        var store = makeStore(full())
        store.movieSaving.limit = 50
        verify(store.setRoute("movie", "auto"))
        var lost = apiClient.ticketOf("updateManagerPreferences")
        tryCompare(store.movieSaving, "busy", false)
        apiClient.serverSays(full())
        verify(!store.recordBusy)
        // part of it may have been saved after the check
        apiClient.answer("The server is busy", lost)
        verify(store.behind)
        verify(store.checkFailed)
        compare(apiClient.sent("fetchManagerPreferences"), 2)
        compare(store.movieSaving.error, store.movieSaving.gaveUpWords)   // the row keeps its words
    }
}
