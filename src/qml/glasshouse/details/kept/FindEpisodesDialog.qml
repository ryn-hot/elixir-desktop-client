import QtQuick 6.5
import QtQuick.Controls 6.5
import QtQuick.Layouts 6.5

import "../../../components"
import "../.." as Glasshouse
import "../../settings" as Settings
import "../../Plain.js" as Plain
import Elixir 1.0

// The "Find Episodes" sheet of the classic Details page, kept as it is and opened from the
// rebuilt page until its own milestone rebuilds it. It keeps the classic look on purpose.
//
// What the classic sheet read from its page it now takes as properties. The page calls
// openForEpisode(episode) or openForSeason(). The request goes out exactly as before, but inside
// a request ticket of its own, so the sheet takes only its own answer and can say how it went:
// requested() when the request has gone out, finished() when its answer or failure is known.
Dialog {
    id: root
    objectName: "findEpisodesDialog"

    property string mediaId: ""
    property var details: null
    property string kind: ""                  // "movie" | "series" | "anime"
    property var seasons: []                  // the server's season objects
    property string seasonId: ""              // the season shown
    property int seasonNumber: 0
    property var episodes: []                 // the server's episode objects of that season
    // How often the source list is asked for again while the sheet is open.
    property int preferencesEvery: 4000
    // How long the sheet waits for its own request for the source list.
    property int sourcesLimit: 60000
    readonly property bool busy: sending.busy

    // requested(episodeIds): the ids of the episodes the request out now asks for.
    signal requested(var episodeIds)
    signal finished(bool ok, string words)

    // The sheet's own request for the source list. Until one has been answered, an empty list
    // only means that it has not come yet, so the sheet must not say that no source is installed.
    property double sourcesTicket: 0
    property bool sourcesCame: false
    property string sourcesFailure: ""

    property string selectedSourceProviderId: ""
    property var pendingAcquisitionTargetKeys: ({})
    property bool pendingAcquisitionTargetsRefreshArmed: false
    property var pendingAcquisitionRequest: null
    property var acquisitionSheetEpisode: null
    property string acquisitionSheetScope: "episode"
    property string acquisitionSheetOrigin: "episode"
    property string acquisitionSheetAudioPreferenceMode: "any"
    property string acquisitionSheetStatusText: ""
    property var selectedRecoveryEpisodeIds: ({})
    property string recoveryRangeStart: ""
    property string recoveryRangeEnd: ""
    property string recoverySelectionStatusText: ""
    // How many episodes the request out now asks for, to say so when it is answered.
    property int sentCount: 0

    // One request per press, and only its own answer is taken.
    property Glasshouse.Ask sending: Glasshouse.Ask {
        failWords: "Could not ask for them."
        canRetry: false
        // The same limit as every other press on the page.
        limit: 60000
        onFinished: function(ok, result) { root.answered(ok) }
    }

    function answered(ok) {
        if (ok) {
            pendingAcquisitionTargetsRefreshArmed = true
            finished(true, "Looking for " + formatEpisodeCount(sentCount) + ".")
        } else {
            clearPendingAcquisitionTargets()
            // No words means the request was dropped by a sign-out or a change of server:
            // nothing went wrong that the person should be told about.
            if (sending.error !== "") {
                finished(false, sending.error)
            }
        }
    }

    // ---- the source list ----

    // One request at a time; a poll while one is out sends nothing.
    function askForSources() {
        if (sourcesTicket !== 0) {
            return
        }
        var ticket = apiClient.beginRequestTicket()
        sourcesTicket = ticket
        apiClient.fetchManagerPreferences()
        apiClient.endRequestTicket(ticket)
    }

    // A list that offers a source has come from the server, whoever asked for it.
    function sourcesKnown() {
        return sourcesCame || sourceProvidersForDetails().length > 0
    }

    function sourcesAnswered(ok, result) {
        sourcesTicket = 0
        if (ok) {
            sourcesCame = true
            sourcesFailure = ""
        } else if (!(result && result.cancelled === true)) {
            var why = Plain.reason(Plain.firstMessage(result))
            sourcesFailure = why === "" ? "Could not load the sources." : "Could not load the sources. " + why
        }
    }

    Settings.LoadWatch {
        id: sourcesWatch
        ticket: root.sourcesTicket
        limit: root.sourcesLimit
        onGaveUp: function(ticket) {
            root.sourcesTicket = 0
            root.sourcesFailure = "Could not load the sources. " + Plain.reason(sourcesWatch.said)
        }
    }

    // ---- what the classic page knew about the title and the season ----

    function displayTitle() {
        return details && details.title ? String(details.title) : ""
    }

    function displayType() {
        return details && details.type ? details.type : kind
    }

    function displayYear() {
        var value = details && details.year ? details.year : ""
        return value ? String(value) : ""
    }

    function seasonTitle(season) {
        if (!season) {
            return "Episodes"
        }
        return season.title || ("Season " + season.season_number)
    }

    function activeSeason() {
        for (var i = 0; seasons && i < seasons.length; ++i) {
            if (seasons[i] && String(seasons[i].id) === seasonId) {
                return seasons[i]
            }
        }
        return null
    }

    function activeSeasonTitle() {
        var season = activeSeason()
        return season ? seasonTitle(season) : "Episodes"
    }

    function activeSeasonNumberValue() {
        if (seasonNumber > 0) {
            return seasonNumber
        }
        var season = activeSeason()
        if (season) {
            var fromSeason = Number(season.season_number || season.seasonNumber || 0)
            if (fromSeason > 0) return fromSeason
        }
        if (episodes && episodes.length > 0) {
            var fromEpisode = episodeNumberValue(episodes[0], "season_number", "seasonNumber")
            if (fromEpisode !== null) return fromEpisode
        }
        return 0
    }

    function episodeTitle(episode) {
        if (!episode) {
            return "Episode"
        }
        var number = episode.episode_number ? (episode.episode_number + ". ") : ""
        return number + (episode.title || ("Episode " + episode.episode_number))
    }

    // ---- an episode's state, as the classic page read it ----

    function stringValue(obj, snake, camel) {
        if (!obj) {
            return ""
        }
        var value = obj[camel]
        if (value === undefined || value === null || value === "") {
            value = obj[snake]
        }
        return value === undefined || value === null ? "" : String(value)
    }

    function episodeLifecycleInfo(episode) {
        return episode && episode.lifecycle ? episode.lifecycle : {}
    }

    function episodeBlocked(episode) {
        var lifecycle = episodeLifecycleInfo(episode)
        return lifecycle && Boolean(lifecycle.blocked_in_elixir || lifecycle.blockedInElixir)
    }

    function episodeAcquisitionInfo(episode) {
        return episode && episode.acquisition ? episode.acquisition : ({})
    }

    function episodeId(episode) {
        return String(episode && episode.id ? episode.id : "")
    }

    function episodeNumberValue(episode, snake, camel) {
        if (!episode) {
            return null
        }
        var value = episode[snake]
        if (value === undefined || value === null) {
            value = episode[camel]
        }
        if (value === undefined || value === null || value === "") {
            return null
        }
        return Number(value)
    }

    function targetKeyForEpisode(episode) {
        var season = episodeNumberValue(episode, "season_number", "seasonNumber")
        var episodeNo = episodeNumberValue(episode, "episode_number", "episodeNumber")
        var absoluteNo = episodeNumberValue(episode, "absolute_episode_number", "absoluteEpisodeNumber")
        if (season !== null && episodeNo !== null) {
            return "S" + String(season).padStart(2, "0") + "E" + String(episodeNo).padStart(2, "0")
        }
        if (absoluteNo !== null) {
            return "A" + String(absoluteNo).padStart(4, "0")
        }
        return episode && episode.id ? String(episode.id) : ""
    }

    function targetKeyIsPending(key) {
        return key !== "" && pendingAcquisitionTargetKeys
                && pendingAcquisitionTargetKeys[key] === true
    }

    function targetKeyPending(episode) {
        return targetKeyIsPending(targetKeyForEpisode(episode))
    }

    function markPendingAcquisitionTargets(keys) {
        var next = {}
        var current = pendingAcquisitionTargetKeys || ({})
        for (var key in current) {
            if (current[key] === true) {
                next[key] = true
            }
        }
        for (var i = 0; keys && i < keys.length; ++i) {
            var targetKey = String(keys[i] || "")
            if (targetKey !== "") {
                next[targetKey] = true
            }
        }
        pendingAcquisitionTargetKeys = next
        pendingAcquisitionTargetsRefreshArmed = false
    }

    function clearPendingAcquisitionTargets(keys) {
        if (!keys || keys.length === 0) {
            pendingAcquisitionTargetKeys = ({})
            pendingAcquisitionTargetsRefreshArmed = false
            return
        }
        var next = {}
        var current = pendingAcquisitionTargetKeys || ({})
        for (var key in current) {
            if (current[key] === true) {
                next[key] = true
            }
        }
        for (var i = 0; i < keys.length; ++i) {
            delete next[String(keys[i] || "")]
        }
        pendingAcquisitionTargetKeys = next
        if (Object.keys(next).length === 0) {
            pendingAcquisitionTargetsRefreshArmed = false
        }
    }

    // After a request worked, the next episode list the page hands in carries the server's own
    // state for the episodes asked for, so they stop counting as being searched here.
    function reconcilePendingAcquisitionTargets(items) {
        if (!pendingAcquisitionTargetsRefreshArmed || !items || !pendingAcquisitionTargetKeys) {
            return
        }
        var keys = []
        for (var i = 0; i < items.length; ++i) {
            var key = targetKeyForEpisode(items[i])
            if (targetKeyIsPending(key)) {
                keys.push(key)
            }
        }
        if (keys.length > 0) {
            clearPendingAcquisitionTargets(keys)
        }
    }

    function episodeRecoveryState(episode) {
        if (episodeBlocked(episode)) {
            return "blocked"
        }
        if (episode && episode.has_file === true) {
            return "available"
        }
        if (targetKeyPending(episode)) {
            return "searching"
        }
        var acquisition = episodeAcquisitionInfo(episode)
        var state = stringValue(acquisition, "state", "state")
        return state !== "" ? state : "missing"
    }

    function episodeRecoveryLabel(episode) {
        var state = episodeRecoveryState(episode)
        if (state === "available") {
            return ""
        }
        if (targetKeyPending(episode)) {
            return "Searching"
        }
        var acquisition = episodeAcquisitionInfo(episode)
        var label = stringValue(acquisition, "label", "label")
        if (label !== "") {
            return label
        }
        switch (state) {
        case "blocked": return "Blocked"
        case "queued": return "Queued"
        case "searching": return "Searching"
        case "downloading": return "Downloading"
        case "post_processing": return "Post-processing"
        case "review_needed": return "Review needed"
        case "no_results": return "No results"
        case "failed": return "Search failed"
        default: return "Missing"
        }
    }

    function episodeCanRequeue(episode) {
        var state = episodeRecoveryState(episode)
        return episode && !episodeBlocked(episode) &&
               (state === "missing" || state === "no_results" || state === "failed")
    }

    // ---- which episodes are chosen ----

    function episodeSelected(episode) {
        var id = episodeId(episode)
        return id !== "" && selectedRecoveryEpisodeIds && selectedRecoveryEpisodeIds[id] === true
    }

    function setEpisodeSelected(episode, selected) {
        var id = episodeId(episode)
        if (id === "" || !episodeCanRequeue(episode)) {
            return
        }
        var next = {}
        var current = selectedRecoveryEpisodeIds || ({})
        for (var key in current) {
            if (current[key] === true) {
                next[key] = true
            }
        }
        if (selected) {
            next[id] = true
        } else {
            delete next[id]
        }
        selectedRecoveryEpisodeIds = next
        recoverySelectionStatusText = ""
    }

    function clearRecoverySelection() {
        selectedRecoveryEpisodeIds = ({})
        recoverySelectionStatusText = ""
    }

    function recoverableEpisodesForActiveSeason() {
        var result = []
        if (!episodes) {
            return result
        }
        for (var i = 0; i < episodes.length; ++i) {
            if (episodeCanRequeue(episodes[i])) {
                result.push(episodes[i])
            }
        }
        return result
    }

    function recoverableEpisodesByState(state) {
        var result = []
        var candidates = recoverableEpisodesForActiveSeason()
        for (var i = 0; i < candidates.length; ++i) {
            if (episodeRecoveryState(candidates[i]) === state) {
                result.push(candidates[i])
            }
        }
        return result
    }

    function setRecoverySelectionFromEpisodes(items) {
        var next = {}
        for (var i = 0; i < items.length; ++i) {
            var id = episodeId(items[i])
            if (id !== "") {
                next[id] = true
            }
        }
        selectedRecoveryEpisodeIds = next
        recoverySelectionStatusText = items.length === 0
                                      ? "No selectable episodes matched that action."
                                      : (items.length + " episode" + (items.length === 1 ? "" : "s") + " selected.")
    }

    function selectedRecoveryEpisodes() {
        var selected = selectedRecoveryEpisodeIds || ({})
        var result = []
        if (!episodes) {
            return result
        }
        for (var i = 0; i < episodes.length; ++i) {
            var id = episodeId(episodes[i])
            if (id !== "" && selected[id] === true && episodeCanRequeue(episodes[i])) {
                result.push(episodes[i])
            }
        }
        return result
    }

    function selectedRecoveryCount() {
        return selectedRecoveryEpisodes().length
    }

    function recoverableEpisodesExcept(episode) {
        var result = []
        var excludedId = episodeId(episode)
        var candidates = recoverableEpisodesForActiveSeason()
        for (var i = 0; i < candidates.length; ++i) {
            if (episodeId(candidates[i]) !== excludedId) {
                result.push(candidates[i])
            }
        }
        return result
    }

    function formatEpisodeCount(count) {
        return count + " episode" + (count === 1 ? "" : "s")
    }

    function episodeSheetLabel(episode) {
        if (!episode) {
            return "episode"
        }
        var key = targetKeyForEpisode(episode)
        var title = episodeTitle(episode)
        return key !== "" ? key + " · " + title : title
    }

    // ---- opening ----

    function openForEpisode(episode) {
        if (!episode || !episodeCanRequeue(episode)) {
            return
        }
        ensureSelectedSourceProvider()
        acquisitionSheetEpisode = episode
        acquisitionSheetOrigin = "episode"
        acquisitionSheetScope = "episode"
        acquisitionSheetAudioPreferenceMode = "any"
        acquisitionSheetStatusText = ""
        clearRecoverySelection()
        setEpisodeSelected(episode, true)
        var number = episodeNumberValue(episode, "episode_number", "episodeNumber")
        recoveryRangeStart = number !== null ? String(number) : ""
        recoveryRangeEnd = number !== null ? String(number) : ""
        open()
    }

    function openForSeason() {
        if (recoverableEpisodesForActiveSeason().length === 0) {
            return
        }
        ensureSelectedSourceProvider()
        acquisitionSheetEpisode = null
        acquisitionSheetOrigin = "season"
        acquisitionSheetScope = "season"
        acquisitionSheetAudioPreferenceMode = "any"
        acquisitionSheetStatusText = ""
        clearRecoverySelection()
        setRecoverySelectionFromEpisodes(recoverableEpisodesForActiveSeason())
        recoverySelectionStatusText = ""
        recoveryRangeStart = ""
        recoveryRangeEnd = ""
        open()
    }

    // ---- the scope cards and the summary ----

    function acquisitionSheetSeasonScopeEnabled() {
        var count = recoverableEpisodesForActiveSeason().length
        if (acquisitionSheetOrigin === "season") {
            return count > 0
        }
        return recoverableEpisodesExcept(acquisitionSheetEpisode).length > 0
    }

    function acquisitionSheetScopeOptions() {
        var seasonCount = recoverableEpisodesForActiveSeason().length
        var otherCount = recoverableEpisodesExcept(acquisitionSheetEpisode).length
        var selectedCount = selectedRecoveryCount()
        return [
            {
                id: "episode",
                label: "This episode",
                detail: acquisitionSheetEpisode ? episodeSheetLabel(acquisitionSheetEpisode) : "Open from a missing episode.",
                enabled: acquisitionSheetEpisode !== null && episodeCanRequeue(acquisitionSheetEpisode),
                reason: "Open from a missing episode."
            },
            {
                id: "season",
                label: "Missing in this season",
                detail: seasonCount > 0 ? formatEpisodeCount(seasonCount) : "No missing episodes in this season.",
                enabled: acquisitionSheetSeasonScopeEnabled(),
                reason: otherCount === 0 && acquisitionSheetOrigin === "episode"
                        ? "No other missing episodes in this season."
                        : "No missing episodes in this season."
            },
            {
                id: "range",
                label: "Custom range",
                detail: seasonCount > 1 ? "Enter a contiguous episode slice." : "No other missing episodes in this season.",
                enabled: seasonCount > 1,
                reason: "No other missing episodes in this season."
            },
            {
                id: "selected_targets",
                label: "Selected episodes",
                detail: selectedCount > 0 ? formatEpisodeCount(selectedCount) + " selected" : "Choose exact episodes below.",
                enabled: seasonCount > 1,
                reason: "No episode set to choose from."
            }
        ]
    }

    function acquisitionSheetItemsForScope(scope) {
        if (scope === "episode") {
            return acquisitionSheetEpisode && episodeCanRequeue(acquisitionSheetEpisode)
                   ? [acquisitionSheetEpisode]
                   : []
        }
        if (scope === "season") {
            return recoverableEpisodesForActiveSeason()
        }
        if (scope === "range") {
            return episodesInRange(recoveryRangeStart, recoveryRangeEnd)
        }
        if (scope === "selected_targets") {
            return selectedRecoveryEpisodes()
        }
        return []
    }

    function acquisitionSheetRequestTitle(scope) {
        if (scope === "episode") return acquisitionSheetEpisode ? episodeSheetLabel(acquisitionSheetEpisode) : "this episode"
        if (scope === "season") return activeSeasonTitle()
        if (scope === "range") return "episodes " + recoveryRangeStart.trim() + "-" + recoveryRangeEnd.trim()
        if (scope === "selected_targets") return "selected episodes"
        return "episodes"
    }

    function acquisitionSheetSummary() {
        var reason = sourceProviderDisabledReason()
        if (reason !== "") {
            return reason
        }
        var items = acquisitionSheetItemsForScope(acquisitionSheetScope)
        if (acquisitionSheetScope === "range" && items.length === 0) {
            return "Enter a range like 1 to 5 or S02E01 to S02E05."
        }
        if (acquisitionSheetScope === "selected_targets" && items.length === 0) {
            return "Select one or more episodes."
        }
        if (items.length === 0) {
            return "No selectable episodes for this scope."
        }
        return "Searching " + formatEpisodeCount(items.length) + " from " + activeSeasonTitle() + "."
    }

    function acquisitionSheetCanSubmit() {
        return !sending.busy &&
               sourceProviderDisabledReason() === "" &&
               acquisitionSheetItemsForScope(acquisitionSheetScope).length > 0
    }

    function parseEpisodeRangeValue(value) {
        var text = String(value || "").trim().toUpperCase()
        if (text === "") {
            return null
        }
        var episodeMatch = text.match(/^S\d{1,3}E(\d{1,4})$/)
        if (episodeMatch && episodeMatch.length > 1) {
            return Number(episodeMatch[1])
        }
        var plainMatch = text.match(/^E?(\d{1,4})$/)
        if (plainMatch && plainMatch.length > 1) {
            return Number(plainMatch[1])
        }
        return null
    }

    function episodesInRange(startValue, endValue) {
        var start = parseEpisodeRangeValue(startValue)
        var end = parseEpisodeRangeValue(endValue)
        if (start === null || end === null) {
            return []
        }
        if (start > end) {
            var tmp = start
            start = end
            end = tmp
        }
        var result = []
        var candidates = recoverableEpisodesForActiveSeason()
        for (var i = 0; i < candidates.length; ++i) {
            var number = episodeNumberValue(candidates[i], "episode_number", "episodeNumber")
            if (number !== null && number >= start && number <= end) {
                result.push(candidates[i])
            }
        }
        return result
    }

    // ---- the source ----

    function acquisitionMediaType() {
        var type = displayType()
        if (type === "tv") {
            return "series"
        }
        return type === "anime" ? "anime" : "series"
    }

    function listValue(obj, snake, camel) {
        if (!obj) {
            return []
        }
        var value = obj[snake]
        if (value === undefined || value === null) {
            value = obj[camel]
        }
        return value === undefined || value === null ? [] : value
    }

    function sourceProvidersForDetails() {
        var type = acquisitionMediaType()
        var preferences = apiClient.mediaManagerPreferences || {}
        var providers = []
        if (type === "anime") {
            providers = listValue(preferences, "anime_source_providers", "animeSourceProviders")
            if (providers.length === 0) {
                providers = listValue(preferences, "anime_source_candidates", "animeSourceCandidates")
            }
        } else {
            providers = listValue(preferences, "series_source_providers", "seriesSourceProviders")
            if (providers.length === 0) {
                providers = listValue(preferences, "tv_source_providers", "tvSourceProviders")
            }
            if (providers.length === 0) {
                providers = listValue(preferences, "series_source_candidates", "seriesSourceCandidates")
            }
            if (providers.length === 0) {
                providers = listValue(preferences, "tv_source_candidates", "tvSourceCandidates")
            }
        }
        return providers
    }

    function preferencesObject() {
        var all = apiClient.mediaManagerPreferences || {}
        var value = all.preferences
        if (value === undefined || value === null) {
            value = all.preferencesState
        }
        return value || {}
    }

    function preferredSourceProviderId() {
        var pref = preferencesObject()
        if (acquisitionMediaType() === "anime") {
            return String(pref.anime_source_provider_id || pref.animeSourceProviderId || "")
        }
        return String(pref.series_source_provider_id || pref.seriesSourceProviderId || "")
    }

    function providerId(provider) {
        return String(provider && (provider.providerId || provider.provider_id || provider.id) || "")
    }

    function providerLabel(provider) {
        if (!provider) {
            return ""
        }
        return String(provider.displayLabel || provider.display_label || provider.label || provider.name || provider.implementation || "Acquisition source")
    }

    function selectedSourceProviderIndex() {
        var providers = sourceProvidersForDetails()
        for (var i = 0; i < providers.length; ++i) {
            if (providerId(providers[i]) === selectedSourceProviderId) {
                return i
            }
        }
        return providers.length > 0 ? 0 : -1
    }

    function sourceProviderOptions() {
        var providers = sourceProvidersForDetails()
        var options = []
        for (var i = 0; i < providers.length; ++i) {
            options.push({
                id: providerId(providers[i]),
                label: providerLabel(providers[i])
            })
        }
        return options
    }

    // The source the next request uses: the one chosen while it is still offered, else the
    // saved preference, else the first.
    function effectiveSourceProviderId() {
        var providers = sourceProvidersForDetails()
        if (providers.length === 0) {
            return ""
        }
        for (var i = 0; i < providers.length; ++i) {
            if (providerId(providers[i]) === selectedSourceProviderId) {
                return selectedSourceProviderId
            }
        }
        var preferred = preferredSourceProviderId()
        if (preferred !== "") {
            for (var j = 0; j < providers.length; ++j) {
                if (providerId(providers[j]) === preferred) {
                    return preferred
                }
            }
        }
        return providerId(providers[0])
    }

    function ensureSelectedSourceProvider() {
        var chosen = effectiveSourceProviderId()
        if (chosen !== selectedSourceProviderId) {
            selectedSourceProviderId = chosen
        }
    }

    // The classic page fixed the choice up from inside this check, which bindings read; here
    // the check only reads, and the choice is fixed up when the sheet opens, when the source
    // list changes and before sending.
    function sourceProviderDisabledReason() {
        if (!sourcesKnown()) {
            return sourcesFailure !== "" ? sourcesFailure : "Loading the sources…"
        }
        if (sourceProvidersForDetails().length === 0) {
            return "Install or enable an acquisition source from Extensions."
        }
        if (effectiveSourceProviderId() === "") {
            return "Select an acquisition source."
        }
        return ""
    }

    // ---- sending ----

    function mediaItemForAcquisition() {
        var item = {}
        item.title = displayTitle()
        var year = displayYear()
        if (year !== "") {
            item.year = Number(year)
        }
        if (details && details.external_ids) {
            item.externalIds = details.external_ids
        } else if (details && details.externalIds) {
            item.externalIds = details.externalIds
        }
        return item
    }

    function targetFromEpisode(episode) {
        var target = {
            targetKey: targetKeyForEpisode(episode),
            mediaType: acquisitionMediaType(),
            title: episode && episode.title ? episode.title : targetKeyForEpisode(episode),
            state: "pending",
            metadata: {
                mediaItemId: mediaId,
                libraryEpisodeId: episode && episode.id ? episode.id : ""
            }
        }
        var season = episodeNumberValue(episode, "season_number", "seasonNumber")
        var episodeNo = episodeNumberValue(episode, "episode_number", "episodeNumber")
        var absoluteNo = episodeNumberValue(episode, "absolute_episode_number", "absoluteEpisodeNumber")
        if (season !== null) {
            target.seasonNumber = season
        }
        if (episodeNo !== null) {
            target.episodeNumber = episodeNo
        }
        if (absoluteNo !== null) {
            target.absoluteEpisodeNumber = absoluteNo
        }
        return target
    }

    function animeAudioPreferenceForAcquisition() {
        if (acquisitionMediaType() === "anime" && acquisitionSheetAudioPreferenceMode === "dub") {
            return { mode: "prefer_dub", language: "en" }
        }
        return null
    }

    function hashString(value) {
        var hash = 5381
        var text = String(value || "")
        for (var i = 0; i < text.length; ++i) {
            hash = ((hash << 5) + hash + text.charCodeAt(i)) | 0
        }
        return (hash >>> 0).toString(16)
    }

    function acquisitionIdempotencySuffix(scope, targetKeys) {
        var first = targetKeys.length > 0 ? targetKeys[0] : "none"
        var last = targetKeys.length > 0 ? targetKeys[targetKeys.length - 1] : "none"
        var fingerprint = hashString(targetKeys.join("|"))
        return scope + ":" + seasonId + ":" + targetKeys.length + ":" + first + ":" + last + ":" + fingerprint
    }

    function acquisitionOptions(scope, target, targets, idempotencySuffix) {
        var options = {
            sourceProviderId: selectedSourceProviderId,
            routePolicy: "debrid_first",
            requestMode: "one_shot",
            requestScope: scope,
            metadataPolicy: "initial_only",
            completionPolicy: "terminal_selected_targets",
            monitorPolicy: "selected_targets",
            idempotencyKey: "one-shot:" + mediaId + ":" + idempotencySuffix + ":" + selectedSourceProviderId,
            target: target,
            targets: targets,
            scope: {
                requestedFrom: "media_detail",
                mediaItemId: mediaId,
                requestScope: scope,
                targetCount: targets.length
            }
        }
        var audioPreference = animeAudioPreferenceForAcquisition()
        if (audioPreference) {
            options.animeAudioPreference = audioPreference
        }
        return options
    }

    function buildPendingAcquisitionRequest(scope, title, items) {
        ensureSelectedSourceProvider()
        // The reason is not kept as the sheet's message: the summary says it while it holds,
        // and a reason such as "Loading the sources…" stops holding by itself.
        if (sourceProviderDisabledReason() !== "") {
            return false
        }
        if (!items || items.length === 0) {
            acquisitionSheetStatusText = "No selectable missing, no-result, or failed episodes are visible in this season."
            return false
        }
        var targets = []
        var targetKeys = []
        var episodeIds = []
        for (var i = 0; i < items.length; ++i) {
            var target = targetFromEpisode(items[i])
            if (target.targetKey !== "") {
                targets.push(target)
                targetKeys.push(target.targetKey)
                episodeIds.push(episodeId(items[i]))
            }
        }
        if (targets.length === 0) {
            acquisitionSheetStatusText = "Episode metadata is missing stable target keys."
            return false
        }
        var number = activeSeasonNumberValue()
        var requestTarget = {}
        if (scope === "episode") {
            requestTarget = {
                kind: "episode",
                targetKey: targets[0].targetKey,
                seasonNumber: targets[0].seasonNumber,
                episodeNumber: targets[0].episodeNumber,
                absoluteEpisodeNumber: targets[0].absoluteEpisodeNumber,
                title: targets[0].title,
                metadata: targets[0].metadata
            }
        } else {
            requestTarget = {
                kind: scope,
                metadata: {
                    mediaItemId: mediaId,
                    seasonId: seasonId,
                    targetKeys: targetKeys
                }
            }
        }
        if ((scope === "season" || scope === "range" || scope === "selected_targets") && number > 0) {
            requestTarget.seasonNumber = number
        }
        pendingAcquisitionRequest = {
            scope: scope,
            title: title,
            target: requestTarget,
            targets: targets,
            targetKeys: targetKeys,
            episodeIds: episodeIds,
            idempotencySuffix: acquisitionIdempotencySuffix(scope, targetKeys)
        }
        acquisitionSheetStatusText = ""
        return true
    }

    function submitAcquisitionSheet() {
        if (sending.busy) {
            return
        }
        var scope = acquisitionSheetScope
        var items = acquisitionSheetItemsForScope(scope)
        if (scope === "range" && items.length === 0) {
            acquisitionSheetStatusText = "Enter a range like 1 to 5 or S02E01 to S02E05 with missing, no-result, or failed episodes."
            return
        }
        if (scope === "selected_targets" && items.length === 0) {
            acquisitionSheetStatusText = "Select one or more episodes."
            return
        }
        if (!buildPendingAcquisitionRequest(scope, acquisitionSheetRequestTitle(scope), items)) {
            return
        }
        submitPendingAcquisitionRequest()
    }

    function submitPendingAcquisitionRequest() {
        var request = pendingAcquisitionRequest
        if (!request) {
            return
        }
        var mediaType = acquisitionMediaType()
        var item = mediaItemForAcquisition()
        var options = acquisitionOptions(request.scope, request.target, request.targets, request.idempotencySuffix)
        markPendingAcquisitionTargets(request.targetKeys)
        sentCount = request.targets.length
        if (!sending.run(function() { apiClient.addMediaToAcquisition(mediaType, item, options) })) {
            return
        }
        requested(request.episodeIds)
        if (request.scope === "selected_targets" || request.scope === "range") {
            clearRecoverySelection()
        }
        close()
    }

    // ---- the source list, asked for only while the sheet is open ----

    onAboutToShow: {
        // An empty list from an earlier opening may be out of date: it counts again only once
        // this opening's request is answered.
        sourcesCame = false
        sourcesFailure = ""
        askForSources()
    }
    onEpisodesChanged: reconcilePendingAcquisitionTargets(episodes)
    onSeasonIdChanged: {
        clearRecoverySelection()
        clearPendingAcquisitionTargets()
    }
    onMediaIdChanged: {
        clearRecoverySelection()
        clearPendingAcquisitionTargets()
    }

    Timer {
        id: preferencesPoll
        interval: Math.max(1, root.preferencesEvery)
        repeat: true
        running: root.visible && apiClient.authToken !== ""
        onTriggered: root.askForSources()
    }

    Connections {
        target: apiClient
        function onMediaManagerPreferencesChanged() {
            root.ensureSelectedSourceProvider()
        }
        function onRequestFinished(ticket, ok, result) {
            if (root.sourcesTicket !== 0 && ticket === root.sourcesTicket) {
                root.sourcesAnswered(ok, result)
            }
        }
    }

    // ---- the classic sheet, as it was ----

    modal: true
    x: parent ? (parent.width - width) / 2 : 0
    y: parent ? Math.max(Theme.spacingLarge, (parent.height - height) / 2) : 0
    width: parent ? Math.min(parent.width * 0.9, 720) : 720
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

    onClosed: {
        acquisitionSheetStatusText = ""
        pendingAcquisitionRequest = null
    }

    background: Rectangle {
        color: Theme.backgroundCard
        radius: Theme.radiusLarge
        border.color: Theme.border
    }

    contentItem: ColumnLayout {
        spacing: Theme.space16

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4

            Label {
                objectName: "findEpisodesTitle"
                text: "Find Episodes"
                color: Theme.textPrimary
                font.pixelSize: 20
                font.family: Theme.fontDisplay
                font.weight: Font.DemiBold
            }

            Label {
                Layout.fillWidth: true
                text: "Choose the exact scope for this one-time search. Elixir will only queue the selected targets."
                color: Theme.textSecondary
                font.pixelSize: 13
                font.family: Theme.fontBody
                wrapMode: Text.Wrap
            }
        }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 56
            radius: Theme.radius6
            color: Theme.panelSoft
            border.color: Theme.borderSubtle

            RowLayout {
                id: sourceSelectorRow
                anchors.fill: parent
                anchors.margins: Theme.space10
                spacing: Theme.space12

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Label {
                        text: "Source"
                        color: Theme.textPrimary
                        font.pixelSize: 13
                        font.family: Theme.fontBody
                        font.weight: Font.DemiBold
                    }

                    Label {
                        objectName: "sourceHint"
                        Layout.fillWidth: true
                        text: !root.sourcesKnown()
                              ? root.sourceProviderDisabledReason()
                              : root.sourceProviderOptions().length > 0
                                ? "Searches use this installed source extension."
                                : "Install or enable a source extension before starting a search."
                        color: Theme.textSecondary
                        font.pixelSize: 12
                        font.family: Theme.fontBody
                        elide: Text.ElideRight
                    }
                }

                ComboBox {
                    id: acquisitionSheetSourceCombo
                    objectName: "sourceCombo"
                    Layout.preferredWidth: 280
                    model: root.sourceProviderOptions()
                    textRole: "label"
                    valueRole: "id"
                    currentIndex: root.selectedSourceProviderIndex()
                    visible: root.sourceProviderOptions().length > 1
                    enabled: !root.sending.busy
                    contentItem: Label {
                        leftPadding: 10
                        rightPadding: 26
                        text: acquisitionSheetSourceCombo.displayText
                        color: Theme.textPrimary
                        font.pixelSize: 12
                        font.family: Theme.fontBody
                        verticalAlignment: Text.AlignVCenter
                        elide: Text.ElideRight
                    }
                    background: Rectangle {
                        radius: Theme.radiusSmall
                        color: Theme.backgroundCardRaised
                        border.color: Theme.border
                    }
                    onActivated: function(index) {
                        var options = root.sourceProviderOptions()
                        if (index >= 0 && index < options.length) {
                            root.selectedSourceProviderId = String(options[index].id || "")
                        }
                    }
                }

                Rectangle {
                    Layout.preferredHeight: 30
                    Layout.preferredWidth: Math.min(280, Math.max(sourceLabel.implicitWidth + Theme.space20, 150))
                    radius: Theme.radiusSmall
                    color: root.sourceProviderOptions().length === 0 ? Theme.accentDangerSoft : Theme.surfaceRaised
                    border.color: root.sourceProviderOptions().length === 0 ? Theme.accentDanger : Theme.borderSubtle
                    // Until the list has come there is nothing to show here.
                    visible: root.sourceProviderOptions().length <= 1 && root.sourcesKnown()

                    Label {
                        id: sourceLabel
                        objectName: "sourceBadge"
                        anchors.centerIn: parent
                        width: parent.width - Theme.space16
                        text: root.sourceProviderOptions().length === 1
                              ? root.sourceProviderOptions()[0].label
                              : "No source installed"
                        color: Theme.textPrimary
                        font.pixelSize: 12
                        font.family: Theme.fontBody
                        font.weight: Font.DemiBold
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                    }
                }
            }
        }

        Flow {
            id: scopeFlow
            Layout.fillWidth: true
            spacing: Theme.space8

            Repeater {
                model: root.acquisitionSheetScopeOptions()
                delegate: Rectangle {
                    objectName: "scopeCard:" + modelData.id
                    readonly property bool chosen: root.acquisitionSheetScope === modelData.id
                    width: Math.min(320, Math.max(220, (scopeFlow.width - Theme.space8) / 2))
                    height: 76
                    radius: Theme.radius6
                    color: root.acquisitionSheetScope === modelData.id ? Theme.surfaceHover : Theme.panelSoft
                    border.color: root.acquisitionSheetScope === modelData.id
                                  ? Theme.accent
                                  : (modelData.enabled ? Theme.borderSubtle : Theme.textDisabled)
                    opacity: modelData.enabled ? 1.0 : 0.48

                    MouseArea {
                        anchors.fill: parent
                        enabled: modelData.enabled && !root.sending.busy
                        onClicked: {
                            root.acquisitionSheetScope = modelData.id
                            root.acquisitionSheetStatusText = ""
                        }
                    }

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: Theme.space10
                        spacing: 4

                        Label {
                            Layout.fillWidth: true
                            text: modelData.label
                            color: Theme.textPrimary
                            font.pixelSize: 13
                            font.family: Theme.fontBody
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }

                        Label {
                            objectName: "scopeDetail"
                            Layout.fillWidth: true
                            text: modelData.enabled ? modelData.detail : modelData.reason
                            color: Theme.textSecondary
                            font.pixelSize: 12
                            font.family: Theme.fontBody
                            wrapMode: Text.Wrap
                            maximumLineCount: 2
                            elide: Text.ElideRight
                        }
                    }
                }
            }
        }

        RowLayout {
            objectName: "audioRow"
            Layout.fillWidth: true
            spacing: Theme.space8
            visible: root.acquisitionMediaType() === "anime"

            Label {
                text: "Audio"
                color: Theme.textPrimary
                font.pixelSize: 13
                font.family: Theme.fontBody
                font.weight: Font.DemiBold
            }

            Repeater {
                model: [
                    { id: "any", label: "Any" },
                    { id: "dub", label: "Dub" }
                ]

                delegate: Button {
                    id: acquisitionAudioButton
                    required property var modelData
                    objectName: "audio:" + modelData.id
                    text: modelData.label
                    enabled: !root.sending.busy
                    onClicked: {
                        root.acquisitionSheetAudioPreferenceMode = modelData.id
                        root.acquisitionSheetStatusText = ""
                    }
                    background: Rectangle {
                        radius: Theme.radiusSmall
                        color: root.acquisitionSheetAudioPreferenceMode === acquisitionAudioButton.modelData.id
                               ? Theme.surfaceHover
                               : Theme.backgroundCardRaised
                        border.color: root.acquisitionSheetAudioPreferenceMode === acquisitionAudioButton.modelData.id
                                      ? Theme.accent
                                      : Theme.border
                    }
                    contentItem: Label {
                        text: acquisitionAudioButton.text
                        color: Theme.textPrimary
                        font.pixelSize: 12
                        font.family: Theme.fontBody
                        font.weight: Font.DemiBold
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                }
            }

            Item { Layout.fillWidth: true }
        }

        ColumnLayout {
            objectName: "rangeFields"
            Layout.fillWidth: true
            spacing: Theme.space8
            visible: root.acquisitionSheetScope === "range"

            Label {
                text: "Episode range"
                color: Theme.textPrimary
                font.pixelSize: 13
                font.family: Theme.fontBody
                font.weight: Font.DemiBold
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.space8

                TextField {
                    objectName: "rangeFrom"
                    Layout.preferredWidth: 128
                    text: root.recoveryRangeStart
                    placeholderText: "From"
                    color: Theme.textPrimary
                    placeholderTextColor: Theme.textMuted
                    selectionColor: Theme.accent
                    font.pixelSize: 12
                    font.family: Theme.fontBody
                    onTextChanged: root.recoveryRangeStart = text
                    background: Rectangle {
                        radius: Theme.radiusSmall
                        color: Theme.backgroundCardRaised
                        border.color: Theme.border
                    }
                }

                TextField {
                    objectName: "rangeTo"
                    Layout.preferredWidth: 128
                    text: root.recoveryRangeEnd
                    placeholderText: "To"
                    color: Theme.textPrimary
                    placeholderTextColor: Theme.textMuted
                    selectionColor: Theme.accent
                    font.pixelSize: 12
                    font.family: Theme.fontBody
                    onTextChanged: root.recoveryRangeEnd = text
                    background: Rectangle {
                        radius: Theme.radiusSmall
                        color: Theme.backgroundCardRaised
                        border.color: Theme.border
                    }
                }

                Label {
                    Layout.fillWidth: true
                    text: "Use numbers like 647 or ranges like S01E640 to S01E660."
                    color: Theme.textSecondary
                    font.pixelSize: 12
                    font.family: Theme.fontBody
                    wrapMode: Text.Wrap
                }
            }
        }

        ColumnLayout {
            objectName: "selectedList"
            Layout.fillWidth: true
            spacing: Theme.space8
            visible: root.acquisitionSheetScope === "selected_targets"

            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.space8

                ActionButton {
                    objectName: "selectAll"
                    text: "All"
                    compact: true
                    onClicked: root.setRecoverySelectionFromEpisodes(root.recoverableEpisodesForActiveSeason())
                }
                ActionButton {
                    objectName: "selectNoResults"
                    text: "No results"
                    compact: true
                    onClicked: root.setRecoverySelectionFromEpisodes(root.recoverableEpisodesByState("no_results"))
                }
                ActionButton {
                    objectName: "selectFailed"
                    text: "Failed"
                    compact: true
                    onClicked: root.setRecoverySelectionFromEpisodes(root.recoverableEpisodesByState("failed"))
                }
                ActionButton {
                    objectName: "selectMissing"
                    text: "Missing"
                    compact: true
                    onClicked: root.setRecoverySelectionFromEpisodes(root.recoverableEpisodesByState("missing"))
                }
                ActionButton {
                    objectName: "selectClear"
                    text: "Clear"
                    compact: true
                    onClicked: root.clearRecoverySelection()
                }
                Item { Layout.fillWidth: true }
                Label {
                    objectName: "selectedCount"
                    text: root.selectedRecoveryCount() + " selected"
                    color: Theme.textSecondary
                    font.pixelSize: 12
                    font.family: Theme.fontBody
                }
            }

            ScrollView {
                id: selectedEpisodesScroll
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(220, Math.max(92, root.recoverableEpisodesForActiveSeason().length * 38))
                clip: true
                contentWidth: availableWidth
                contentHeight: selectedEpisodesColumn.implicitHeight
                ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                ScrollBar.vertical.policy: contentHeight > height + 1
                                           ? ScrollBar.AsNeeded
                                           : ScrollBar.AlwaysOff
                ScrollBar.vertical.interactive: true
                ScrollBar.vertical.width: 6
                ScrollBar.vertical.contentItem: Rectangle {
                    implicitWidth: 6
                    radius: 3
                    color: selectedEpisodesScroll.ScrollBar.vertical.pressed
                           ? Theme.textSecondary
                           : Qt.rgba(1, 1, 1, selectedEpisodesScroll.ScrollBar.vertical.active ? 0.34 : 0.18)
                }
                background: Rectangle {
                    color: "transparent"
                }

                ColumnLayout {
                    id: selectedEpisodesColumn
                    width: selectedEpisodesScroll.availableWidth
                    spacing: Theme.space4

                    Repeater {
                        model: root.recoverableEpisodesForActiveSeason()
                        delegate: Rectangle {
                            objectName: "pick:" + root.episodeId(modelData)
                            Layout.fillWidth: true
                            implicitHeight: 34
                            radius: Theme.radiusSmall
                            color: root.episodeSelected(modelData) ? Theme.surfaceHover : Theme.panelSoft
                            border.color: root.episodeSelected(modelData) ? Theme.accent : Theme.borderSubtle

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: Theme.space8
                                anchors.rightMargin: Theme.space8
                                spacing: Theme.space8

                                CheckBox {
                                    objectName: "pickBox"
                                    checked: root.episodeSelected(modelData)
                                    onToggled: root.setEpisodeSelected(modelData, checked)
                                }

                                Label {
                                    Layout.fillWidth: true
                                    text: root.episodeSheetLabel(modelData)
                                    color: Theme.textPrimary
                                    font.pixelSize: 12
                                    font.family: Theme.fontBody
                                    elide: Text.ElideRight
                                }

                                Label {
                                    text: root.episodeRecoveryLabel(modelData)
                                    color: Theme.textSecondary
                                    font.pixelSize: 11
                                    font.family: Theme.fontBody
                                }
                            }
                        }
                    }
                }
            }
        }

        InlineToast {
            objectName: "sheetMessage"
            Layout.fillWidth: true
            text: root.acquisitionSheetStatusText !== ""
                  ? root.acquisitionSheetStatusText
                  : root.acquisitionSheetSummary()
            autoClear: false
            color: root.sourceProviderDisabledReason() === ""
                   || (!root.sourcesKnown() && root.sourcesFailure === "")
                   ? Theme.textSecondary : Theme.accentDanger
            font.pixelSize: 12
            font.family: Theme.fontBody
            wrapMode: Text.Wrap
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Theme.space8

            ActionButton {
                objectName: "cancelSearch"
                text: "Cancel"
                compact: true
                enabled: !root.sending.busy
                onClicked: root.close()
            }

            Item { Layout.fillWidth: true }

            ActionButton {
                objectName: "startSearch"
                text: root.sending.busy ? "Requesting..." : "Start search"
                compact: true
                variant: "primary"
                Layout.preferredWidth: 136
                enabled: root.acquisitionSheetCanSubmit()
                onClicked: root.submitAcquisitionSheet()
            }
        }
    }
}
