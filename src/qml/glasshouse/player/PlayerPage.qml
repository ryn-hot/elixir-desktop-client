import QtQuick
import ".."

// The video player of the Glasshouse look. A film covers the window: the picture, soft scrims,
// the top (Back, the title, "Technical details") and one floating bar. Skip and the next-episode
// card sit bottom right and stay when the controls hide. The page only puts the parts together
// and decides what shows when; the player's logic is PlayerCore's, the words are PlayerText's.
//
// The drop-in contract (the frame, its tests and the scripted runner count on it): the root is
// "playerView", it takes `stackView`, Back pops it, and Component.onDestruction ends the playback
// whatever happened. It offers none of the frame's toolbar hooks.
//
// In:  stackView, surfaceComponent (a test's surface; without one PlayerSurface.qml is loaded).
// Out: core, words, nowPlaying, automation, surface (the parts); controlsVisible, pointerHidden,
//      discShown, discWords, stallShown, menuOpen, techOpen, fullScreen, narrow, failureSentence,
//      copiedBy, skipShown, cardShown, volumeOpen, volumeTop (both the bar's word), techCrowded,
//      stateRoom (the width the state panel is centred in), nextHiddenFor (the playback whose
//      card the person hid); the page's timers (hideTimer,
//      stallTimer, clickTimer, copiedTimer) and their intervals (hideMs, stallMs, clickMs,
//      copiedMs, fadeMs), which a test moves by hand.
//
// The keyboard: with the controls hidden it is the page's, or stays on Skip or the card, which
// stay on screen; no hidden control takes a key. Every key wakes the controls. While the menu is
// open none of the page's keys acts.
Item {
    id: root
    objectName: "playerView"

    property var stackView: null
    property Component surfaceComponent: null

    // ---- the parts ----
    readonly property alias core: logic
    readonly property alias words: playerWords
    readonly property alias nowPlaying: now
    readonly property alias automation: runner
    readonly property var surface: surfaceLoader.item

    // ---- how long things take ----
    property int hideMs: 2400
    property int stallMs: 600
    property int copiedMs: 2000
    property int fadeMs: 180
    // How long a click on the picture can still become a double click, and be undone.
    property int clickMs: Qt.styleHints.mouseDoubleClickInterval

    // ---- where things stand (as M9Player draws them) ----
    readonly property bool narrow: width < 1100
    readonly property int side: narrow ? 16 : 32
    readonly property real barW: Math.max(0, Math.min(width - side * 2, 1120))
    readonly property real barX: Math.round((width - barW) / 2)
    readonly property real barY: height - 24 - 100
    readonly property real rightEdge: barX + barW
    readonly property real topY: 16
    readonly property real techY: topY + 40 + 16

    // ---- what the page is doing ----
    readonly property string busy: logic.busy
    readonly property string ended: logic.ended
    readonly property bool pictureStalled: logic.stalled
    property bool stallShown: false
    readonly property bool discShown: busy !== "" || stallShown
    readonly property string discWords: busy !== "" ? playerWords.busyWords(busy, logic.busyTarget) : ""
    // Where the bar shows the film: a seek's target while the clock has not caught up with it.
    readonly property real shownPlace: logic.shownTarget >= 0 ? logic.shownTarget : playerController.position

    // ---- the controls ----
    // The timer's word: false once the controls hide. hideDue: the timer ran out while only the
    // pointer resting on the bar or the top held them.
    property bool controlsShown: true
    property bool hideDue: false
    readonly property bool holdControls: heldByState || bar.resting || topHover.hovered
    // What holds the controls but the pointer resting on the bar or the top. The keyboard on a
    // control holds nothing.
    readonly property bool heldByState: playerController.paused || bar.held || menuOpen || techOpen
                                        || busy !== "" || ended !== "" || stallShown
    readonly property bool controlsVisible: controlsShown || holdControls
    readonly property bool pointerHidden: !controlsVisible
    readonly property bool barShown: controlsVisible && ended === ""
    property bool menuOpen: false
    property string subtitlePanel: ""
    readonly property bool trackMenuAvailable: logic.hasTrackChoice || subtitles.canFind
                                              || subtitles.canSync || subtitlePanel !== ""
                                              || subtitles.menuTracks.count > 1 || subtitles.checking
    property bool techOpen: false
    property var menuCameFrom: null
    property var techCameFrom: null
    // Skip and the card stand above the volume panel while it is open: the bar says when that is
    // and where the panel's top lies.
    readonly property bool volumeOpen: bar.volumeOpen
    readonly property real volumeTop: barY + bar.volumePanelTop
    readonly property bool fullScreen: root.Window.window !== null && root.Window.visibility === Window.FullScreen
    // The window the page itself put in full screen, and how it was before.
    property var madeFullScreen: null
    property int visibilityBefore: Window.Windowed

    // ---- what lies over the picture ----
    readonly property bool skipWanted: ended === "" && playerController.activeSkipLabel !== ""
    readonly property bool liveNextShown: ended === "" && playerController.upNextPromptVisible
    readonly property bool endNextShown: ended === "finished" && logic.nextOffered(logic.nextAtEnd)
    // The playback for which the person hid a card with no countdown ("Hide").
    // The logic is told nothing; a new playback, or the end of this one, shows the card again.
    property string nextHiddenFor: ""
    readonly property bool liveNextHidden: nextHiddenFor !== "" && nextHiddenFor === playerController.sessionId
    readonly property bool cardWanted: (liveNextShown && !liveNextHidden) || endNextShown
    // Skip and the card make way while the menu is open, and for "Technical details" when it
    // would have less than its least height above them.
    readonly property bool skipShown: skipWanted && !menuOpen && !techCrowded
    readonly property bool cardShown: cardWanted && !menuOpen && !techCrowded
    property int countFrom: -1                  // where the next episode's countdown began
    // The failure's sentence, taken when the failure begins: a later poll empties the logic's text.
    property string failureSentence: ""
    property string copiedBy: ""                // "tech" or "failure": that part says "Copied"

    // Skip and the card stand above the bar's place whether the controls show or not, so that
    // nothing moves when the pointer wakes them; above the volume panel while it is open; near the
    // foot of the window once the film is over, when there is no bar.
    readonly property real restBase: ended !== "" ? height - 24 : barY - 16
    readonly property real bottomBase: ended === "" && volumeOpen ? volumeTop - 12 : restBase
    readonly property real skipTop: bottomBase - skip.height
    readonly property real cardTop: (skipWanted ? skipTop - 12 : bottomBase) - (cardLoader.item ? cardLoader.item.height : 0)
    // Where Skip and the card stand without the lift for the volume panel. The technical
    // panel's room is worked out from these, so a hover does not take them away; while lifted
    // they lie over the panel's foot.
    readonly property real restSkipTop: restBase - skip.height
    readonly property real restCardTop: (skipWanted ? restSkipTop - 12 : restBase) - (cardLoader.item ? cardLoader.item.height : 0)
    // The technical panel stops 16 above whatever lies under it at the right.
    readonly property real techBase: barShown ? barY : height - 8
    readonly property real partsTop: Math.min(techBase, skipWanted ? restSkipTop : techBase, cardWanted ? restCardTop : techBase)
    // The panel's least height, as TechPanel keeps it: its head and foot and 80 of rows, or all
    // of it when it is shorter.
    readonly property real techLeast: techLoader.item
                                      ? Math.min(techLoader.item.fullHeight, techLoader.item.headHeight + techLoader.item.footHeight + 80)
                                      : 0
    readonly property bool techCrowded: techOpen && techLeast > 0 && partsTop - 16 - techY < techLeast
    readonly property real techFloor: (techCrowded ? techBase : partsTop) - 16
    // While stopped or hung, the info button opens the panel as usual and the state
    // panel stands in the room left of it (that panel keeps 32 inside its room on each side).
    readonly property bool stateBesideTech: techOpen && techLoader.item !== null
                                            && (ended === "stopped" || ended === "noAnswer")
    readonly property real stateRoom: stateBesideTech ? Math.max(0, techLoader.x) : width
    // The failure panel keeps 32 above and below inside its room (FailurePanel.qml), so a room
    // that begins 16 under the top's foot, less those 32, keeps it clear of the top.
    readonly property real failureMargin: techY - 32
    readonly property var failurePanel: failureLoader.item ? failureLoader.item.panel : null
    readonly property bool failureDetailsOpen: failurePanel !== null && failurePanel.detailsOpen === true
    readonly property real previewRightEdge: Math.min(rightEdge,
        skipShown ? skip.x - 8 : rightEdge, cardShown ? cardLoader.x - 8 : rightEdge)

    // Timeline work follows the active playback and the authenticated viewer. It never
    // calls the seek path and starts only while the scrubber has a pointer position.
    QtObject {
        id: timeline
        readonly property string session: playerController.active && root.ended === ""
                                          ? String(playerController.sessionId || "") : ""
        readonly property string viewer: JSON.stringify([apiClient.baseUrl || "", apiClient.homeId || "",
            apiClient.activeProfileId || "", apiClient.sessionId || "", !!apiClient.authToken,
            String(apiClient.capabilityRevision || 0)])
        readonly property bool available: initialized && session !== "" && session !== invalidatedSession
                                          && !unavailable && typeof apiClient.requestPlaybackTimeline === "function"
                                          && typeof apiClient.requestPlaybackTimelinePage === "function"
        readonly property real pointer: available && root.visible && root.barShown && !root.menuOpen
                                        && !root.techOpen && !root.volumeOpen && logic.refusedSeekTarget < 0
                                        && root.previewRightEdge - root.barX >= 96 ? bar.previewSeconds : -1
        readonly property bool pointing: pointer >= 0
        readonly property var frame: pointing && manifest ? frameAt(manifest.frames, pointer) : null
        readonly property string wantedPage: frame ? frame.page : ""
        readonly property string url: pageUrl(wantedPage)
        readonly property var tile: frame && url !== "" ? ({
            x: frame.x, y: frame.y, width: frame.width, height: frame.height,
            pageWidth: manifest.width, pageHeight: manifest.height, url: url
        }) : null

        property bool initialized: false
        property string invalidatedSession: ""
        property bool unavailable: false
        property int attempts: 0
        property bool manifestPending: false
        property string pagePending: ""
        property string revision: ""
        property var manifest: null
        property var pages: []

        Component.onCompleted: initialized = true
        onSessionChanged: reset()
        onViewerChanged: {
            if (initialized) {
                invalidatedSession = String(playerController.sessionId || "")
                reset()
            }
        }
        onPointingChanged: {
            if (pointing) {
                queueManifest()
                queuePage()
            } else if (initialized) {
                poll.stop()
                pageDelay.stop()
            }
        }
        onWantedPageChanged: queuePage()

        property Timer poll: Timer {
            onTriggered: {
                if (!timeline.pointing || timeline.manifest || timeline.manifestPending)
                    return
                timeline.attempts += 1
                timeline.manifestPending = true
                timeline.deadline.restart()
                apiClient.requestPlaybackTimeline(timeline.session)
            }
        }
        property Timer pageDelay: Timer {
            interval: 120
            onTriggered: {
                if (!timeline.pointing || timeline.wantedPage === "" || timeline.pagePending !== ""
                        || timeline.url !== "")
                    return
                timeline.pagePending = timeline.wantedPage
                timeline.deadline.restart()
                apiClient.requestPlaybackTimelinePage(timeline.session, timeline.revision, timeline.pagePending)
            }
        }
        // The API's deadline normally supplies the result. Stop the optional preview
        // if an answer gets lost so a later packet cannot be mistaken for a retry.
        property Timer deadline: Timer {
            interval: 9000
            onTriggered: timeline.disable()
        }

        function reset(disabled) {
            if (!initialized)
                return
            poll.stop()
            pageDelay.stop()
            deadline.stop()
            attempts = 0
            manifestPending = false
            pagePending = ""
            revision = ""
            manifest = null
            pages = []
            unavailable = disabled === true
            queueManifest()
        }

        function disable() {
            reset(true)
        }

        function queueManifest() {
            if (!pointing || manifest || manifestPending || attempts >= 8 || poll.running)
                return
            poll.interval = attempts === 0 ? 140 : Math.min(12000, 1500 * Math.pow(2, attempts - 1))
            poll.start()
        }

        function queuePage() {
            if (!pointing || wantedPage === "" || pagePending !== "" || pageUrl(wantedPage) !== "")
                return
            pageDelay.restart()
        }

        function pageUrl(page) {
            var saved = pages.find(entry => entry.page === page)
            return saved ? saved.url : ""
        }

        function frameAt(frames, seconds) {
            var start = 0
            var end = frames.length - 1
            while (start < end) {
                var middle = Math.ceil((start + end) / 2)
                if (frames[middle].time_seconds <= seconds)
                    start = middle
                else
                    end = middle - 1
            }
            return frames[start]
        }

        function validManifest(index) {
            if (!index || index.version !== 1 || !index.frames || !index.frames.length || index.frames.length > 120
                    || !Number.isInteger(index.width) || index.width < 1 || index.width > 1024
                    || !Number.isInteger(index.height) || index.height < 1 || index.height > 1024)
                return false
            var previous = -1
            for (var i = 0; i < index.frames.length; ++i) {
                var tile = index.frames[i]
                if (!tile || !/^page-[0-9]\.jpg$/.test(tile.page) || !Number.isFinite(tile.time_seconds)
                        || tile.time_seconds < 0 || tile.time_seconds <= previous
                        || !Number.isInteger(tile.x) || tile.x < 0 || !Number.isInteger(tile.y) || tile.y < 0
                        || !Number.isInteger(tile.width) || tile.width < 1 || tile.width > 160
                        || !Number.isInteger(tile.height) || tile.height < 1 || tile.height > 90
                        || tile.x + tile.width > index.width || tile.y + tile.height > index.height)
                    return false
                previous = tile.time_seconds
            }
            return true
        }

        function receive(sessionId, operation, data) {
            if (!available || sessionId !== session)
                return
            if (operation === "timeline" && manifestPending) {
                manifestPending = false
                deadline.stop()
                if (data.status === "pending") {
                    queueManifest()
                } else if (data.status === "ready" && /^[0-9a-f]{64}$/.test(data.revision)
                           && validManifest(data.manifest)) {
                    revision = String(data.revision)
                    manifest = data.manifest
                } else {
                    disable()
                }
            } else if (operation === "timeline-page" && pagePending !== ""
                       && String(data.revision || "") === revision && data.page === pagePending) {
                pagePending = ""
                deadline.stop()
                var pageUrl = String(data.url || "")
                if (!pageUrl.startsWith("data:image/jpeg;base64,")) {
                    disable()
                    return
                }
                pages = [{page: data.page, url: pageUrl}].concat(pages.slice(0, 1))
                queuePage()
            }
        }
    }

    Connections {
        target: apiClient
        ignoreUnknownSignals: true
        function onPlaybackExtrasReceived(sessionId, operation, data) {
            timeline.receive(sessionId, operation, data || {})
            subtitles.receive(sessionId, operation, data || {})
        }
        function onPlaybackExtrasFailed(sessionId, operation, message) {
            if (timeline.available && sessionId === timeline.session
                    && ((operation === "timeline" && timeline.manifestPending)
                        || (operation === "timeline-page" && timeline.pagePending !== "")))
                timeline.disable()
            subtitles.failed(sessionId, operation, message)
        }
    }

    QtObject {
        id: subtitles
        readonly property string session: timeline.session
        readonly property string viewer: timeline.viewer
        readonly property bool available: initialized && session !== "" && session !== invalidatedSession
                                          && typeof apiClient.requestPlaybackSubtitleTracks === "function"
        readonly property string revision: inventory ? inventory.media_revision : ""
        readonly property bool useServerTracks: !!inventory && playerController.serverSeekRequired
                                                && typeof apiClient.selectPlaybackSubtitle === "function"
        readonly property ListModel menuTracks: ListModel {}
        property int menuTrackIndex: -1
        readonly property bool searchConfigured: !!inventory && inventory.subtitle_search === true
        readonly property bool canFind: !!inventory && (searchConfigured || inventory.subtitle_search_needs_configuration === true)
                                        && typeof apiClient.searchPlaybackSubtitles === "function"
                                        && typeof apiClient.downloadPlaybackSubtitle === "function"
                                        && typeof apiClient.selectPlaybackSubtitle === "function"
        readonly property bool canAnalyze: !!inventory && inventory.subtitle_sync === true && audioIndex >= 0
            && playerController.duration >= 18 && selectedTrack !== null
            && ["srt", "subrip", "vtt", "webvtt", "ass", "ssa", "mov_text"].indexOf(selectedTrack.format) >= 0
            && typeof apiClient.startPlaybackSubtitleTiming === "function"
            && typeof apiClient.requestPlaybackSubtitleTiming === "function"
            && typeof apiClient.cancelPlaybackSubtitleTiming === "function"
            && typeof apiClient.applyPlaybackSubtitleTiming === "function"
            && typeof apiClient.selectPlaybackSubtitle === "function"
        readonly property string originalTrackId: originalFor(selectedTrack)
        readonly property bool canRestore: originalTrackId !== ""
        readonly property bool canSync: canAnalyze || canRestore
        readonly property bool monitorTimingAudio: !!inventory && playerController.mode === "direct_play"
            && inventory.tracks.some(track => track.id === inventory.selected_id
                && Number.isInteger(track.timing_audio_stream_index))
        readonly property bool checking: action !== "" || replacement !== null && replacement.session !== session
        readonly property bool canApply: jobStatus === "ready" && transform !== null
        readonly property bool canCancel: jobStatus === "running" || action === "subtitle-timing" && !discardAction
        readonly property var languages: {
            var keys = Object.keys(playerWords.languageNames).filter(code => /^[a-z]{2}$/.test(code))
            return keys.concat(["pt-br", "zh-cn", "zh-tw"]).map(code => ({ value: code, label: playerWords.languageName(code) }))
                .sort((first, second) => first.label.localeCompare(second.label))
        }

        property bool initialized: false
        property string invalidatedSession: ""
        property var inventory: null
        property bool inventoryPending: false
        property var selectedTrack: null
        property int audioIndex: -1
        property string language: "en"
        property var results: []
        property string resultId: ""
        property string status: ""
        property bool problem: false
        property string action: ""
        property bool discardAction: false
        property string jobId: ""
        property string jobStatus: ""
        property string jobTrack: ""
        property int jobAudio: -1
        property real jobStartedAt: 0
        property bool statusPending: false
        property var transform: null
        property var samples: []
        property var restore: null
        property string audioFallback: ""
        property string lastAudioFallbackKey: ""
        property var selection: null
        property var replacement: null
        property bool bitmapSwitchWaiting: false

        Component.onCompleted: { initialized = true; scheduleInventory() }
        onSessionChanged: resetPlayback()
        onViewerChanged: {
            if (!initialized) return
            invalidatedSession = String(playerController.sessionId || "")
            logic.cancelBitmapSeek()
            replacement = null
            resetPlayback()
            root.closeMenu()
        }

        property Timer discover: Timer {
            interval: 400
            onTriggered: subtitles.requestInventory()
        }
        property Timer watchTracks: Timer {
            interval: 250; repeat: true
            running: subtitles.inventory !== null && (root.menuOpen || subtitles.monitorTimingAudio)
            onTriggered: subtitles.updateSelection()
        }
        property Timer watchJob: Timer {
            interval: 1500; repeat: true
            running: subtitles.jobStatus === "running"
            onTriggered: subtitles.pollTiming()
        }
        property Timer switchDeadline: Timer {
            interval: 30000
            running: subtitles.replacement !== null && subtitles.replacement.session !== subtitles.session
            onTriggered: {
                subtitles.replacement = null
                subtitles.show("The subtitle switch did not finish. Try again.", true)
            }
        }
        property Timer bitmapSwitchRetry: Timer {
            interval: 1000
            onTriggered: subtitles.requestSubtitleSelection()
        }

        function scheduleInventory() {
            if (available) discover.restart()
        }

        function resetPlayback() {
            if (!initialized) return
            var continuing = replacement && replacement.session === session
            var previousMessage = continuing ? replacement.status : ""
            if (!continuing && session !== "") replacement = null
            inventory = null
            menuTracks.clear()
            menuTrackIndex = -1
            inventoryPending = false
            selectedTrack = null
            audioIndex = -1
            results = []
            resultId = ""
            status = previousMessage
            problem = false
            action = ""
            discardAction = false
            selection = null
            stopBitmapSwitchWait()
            restore = null
            audioFallback = ""
            lastAudioFallbackKey = ""
            clearJob()
            if (!continuing && !replacement) root.subtitlePanel = ""
            discover.stop()
            scheduleInventory()
        }

        function requestInventory() {
            if (!available || inventoryPending) return
            inventoryPending = true
            apiClient.requestPlaybackSubtitleTracks(session)
        }

        function findTrack(id) {
            if (!inventory || !id) return null
            return inventory.tracks.find(track => track.id === id) || null
        }

        function originalFor(track) {
            if (!track) return ""
            if (track.origin === "timing" && typeof track.original_track_id === "string"
                    && track.original_track_id !== track.id)
                return track.original_track_id
            return restore && restore.revision === revision && restore.corrected === track.id
                && restore.original !== track.id ? restore.original : ""
        }

        function fitsAudio(track) {
            return !Number.isInteger(track.timing_audio_stream_index)
                || track.timing_audio_stream_index === audioIndex
        }

        function nativeTrack(type, propertyName) {
            if (!logic.mpv || typeof logic.mpv.getProperty !== "function") return null
            var selected = logic.mpv.getProperty(propertyName)
            var tracks = logic.mpv.getProperty("track-list")
            if (!tracks || selected === "no" || selected === false) return null
            for (var i = 0; i < tracks.length; ++i) {
                var track = tracks[i]
                if (track.type === type && (String(track.id) === String(selected) || selected === "auto" && track.selected))
                    return track
            }
            return null
        }

        function ffIndex(track) {
            if (!track || track["ff-index"] === undefined || track["ff-index"] === null) return -1
            var index = Number(track["ff-index"])
            return Number.isInteger(index) && index >= 0 ? index : -1
        }

        function resolveNativeSubtitle() {
            var current = nativeTrack("sub", "sid")
            if (!current) return null
            var index = ffIndex(current)
            if (!current.external && index >= 0) return findTrack("embedded:" + index)
            if (current.external && playerController.subtitleUrl
                    && current["external-filename"] === playerController.subtitleUrl)
                return findTrack(playerController.exactSubtitleId || inventory.selected_id)
            var languageWords = playerWords.languageName(current.lang || "")
            var title = String(current.title || "").trim().toLowerCase()
            var candidates = inventory.tracks.filter(track => {
                return (current.external ? track.origin !== "embedded" : track.origin === "embedded")
                    && (languageWords === "" || playerWords.languageName(track.language || "") === languageWords)
                    && (title === "" || String(track.title || "").trim().toLowerCase() === title)
            })
            return candidates.length === 1 ? candidates[0] : null
        }

        function updateMenuTracks() {
            const serverRows = inventory.tracks.filter(track => fitsAudio(track)
                && (useServerTracks || track.origin === "download" || track.origin === "timing"))
            const loaded = !useServerTracks && typeof inventory.selected_id === "string"
                && inventory.selected_id.startsWith("managed:") && playerController.subtitleUrl && logic.mpv
                && typeof logic.mpv.getProperty === "function"
                ? (logic.mpv.getProperty("track-list") || []).find(track => track.type === "sub" && track.external
                    && track["external-filename"] === playerController.subtitleUrl) : null
            const rows = []
            if (useServerTracks) {
                rows.push({ words: "Off", key: "off", nativeIndex: -1 })
            } else if (serverRows.length > 0 || loaded || monitorTimingAudio) {
                for (let i = 0; i < logic.subtitleTracks.count; ++i) {
                    const row = logic.subtitleTracks.get(i)
                    // Keep one server row for a managed file and prevent a wrong-audio native bypass.
                    if (!(loaded && String(loaded.id) === String(row.trackId))
                            && (i !== logic.subtitleIndex || !selectedTrack || !selectedTrack.id.startsWith("managed:")))
                        rows.push({ words: row.words, key: "", nativeIndex: i })
                }
            }
            for (const track of serverRows) {
                const label = track.title || playerWords.languageName(track.language || "") || "Subtitle"
                const details = [track.format ? String(track.format).toUpperCase() : "",
                    track.origin === "timing" ? "Timing corrected" : "",
                    track.forced ? "Forced" : "", track.hearing_impaired ? "SDH" : ""].filter(Boolean)
                rows.push({ words: details.length ? label + " · " + details.join(" · ") : label,
                            key: track.id, nativeIndex: -1 })
            }
            if (!logic.sameRows(menuTracks, rows)) {
                menuTracks.clear()
                for (const row of rows) menuTracks.append(row)
            }
            menuTrackIndex = rows.findIndex(row => row.key
                ? row.key === (selectedTrack ? selectedTrack.id : inventory.selected_id || "off")
                : row.nativeIndex === logic.subtitleIndex)
        }

        function updateSelection() {
            if (!inventory) return
            var serverAudio = Number.isInteger(inventory.audio_stream_index) ? inventory.audio_stream_index : -1
            if (playerController.serverSeekRequired) {
                selectedTrack = findTrack(inventory.selected_id)
                audioIndex = serverAudio
            } else {
                selectedTrack = resolveNativeSubtitle()
                var index = ffIndex(nativeTrack("audio", "aid"))
                audioIndex = index >= 0 ? index : logic.audioTracks.count <= 2 ? serverAudio : -1
            }
            if (playerController.mode === "direct_play" && audioIndex >= 0 && selectedTrack && !fitsAudio(selectedTrack)) {
                const fallbackKey = selectedTrack.id + ":" + audioIndex
                if (lastAudioFallbackKey !== fallbackKey) {
                    lastAudioFallbackKey = fallbackKey
                    audioFallback = originalFor(selectedTrack)
                }
                logic.userSelectedSubtitle = true
                logic.applySubtitleSid("no", "timing-audio-changed")
                logic.subtitleIndex = 0
                selectedTrack = null
                show("The saved correction belongs to another audio track.")
            } else if (selectedTrack && audioFallback !== "") {
                audioFallback = ""
            }
            updateMenuTracks()
            if (jobTrack !== "" && (!selectedTrack || selectedTrack.id !== jobTrack || audioIndex !== jobAudio)) {
                abandonTiming()
                show("The audio or subtitle track changed. Analyze the current track.", true)
            }
            if (audioFallback !== "" && audioIndex >= 0 && !checking)
                selectTrack(audioFallback, null, "Restoring original subtitle for this audio…", true)
        }

        function show(message, isProblem) {
            status = message
            problem = isProblem === true
        }

        function begin(operation, message) {
            if (!available || checking || revision === "") return false
            action = operation
            discardAction = false
            show(message)
            return true
        }

        function changeLanguage(value) {
            language = value
            results = []
            resultId = ""
            show("")
        }

        function search() {
            if (!searchConfigured || !canFind || !begin("subtitle-search", "Searching subtitles…")) return
            results = []
            resultId = ""
            apiClient.searchPlaybackSubtitles(session, language)
        }

        function download() {
            if (!searchConfigured || !canFind || resultId === "" || !begin("subtitle-download", "Downloading subtitle…")) return
            apiClient.downloadPlaybackSubtitle(session, resultId)
        }

        function analyze() {
            updateSelection()
            if (!canAnalyze || !begin("subtitle-timing", "Analyzing subtitle timing…")) return
            clearJob()
            jobTrack = selectedTrack.id
            jobAudio = audioIndex
            jobStartedAt = Date.now()
            apiClient.startPlaybackSubtitleTiming(session, jobTrack, revision, jobAudio)
        }

        function clearJob() {
            jobId = ""
            jobStatus = ""
            jobTrack = ""
            jobAudio = -1
            jobStartedAt = 0
            statusPending = false
            transform = null
            samples = []
        }

        function abandonTiming() {
            if (jobId !== "" && jobStatus === "running" && available)
                apiClient.cancelPlaybackSubtitleTiming(session, jobId)
            if (action === "subtitle-timing" || action === "subtitle-timing-apply") discardAction = true
            clearJob()
        }

        function cancelTiming() {
            abandonTiming()
            show("Analysis cancelled.")
        }

        function dismiss() {
            abandonTiming()
            if (bitmapSwitchWaiting) cancelBitmapSwitch()
            if (action !== "subtitle-select") discardAction = action !== ""
        }

        function pollTiming() {
            if (Date.now() - jobStartedAt > 120000) {
                abandonTiming()
                show("Timing analysis timed out. Try again.", true)
            } else if (!statusPending && jobId !== "" && available) {
                statusPending = true
                apiClient.requestPlaybackSubtitleTiming(session, jobId)
            }
        }

        function timingResult(data) {
            switch (data.status) {
            case "running":
                jobStatus = "running"
                break
            case "ready":
                if (data.transform && Number(data.transform.offset_ms) === 0
                        && Number(data.transform.rate_num) === Number(data.transform.rate_den)) {
                    clearJob()
                    show("Subtitles are already aligned.")
                    break
                }
                jobStatus = "ready"
                transform = data.transform || null
                samples = data.samples ? data.samples.slice(0, 12) : []
                show(transform ? "Preview of the proposed cue times" : "No timing preview is available.", !transform)
                break
            case "low_confidence":
                clearJob()
                show("Couldn’t find a reliable match.")
                break
            case "cancelled":
                clearJob()
                show("Analysis cancelled.")
                break
            default:
                clearJob()
                show("Subtitle timing could not be analyzed. Try again.", true)
            }
        }

        function applyTiming() {
            updateSelection()
            if (!canApply || !begin("subtitle-timing-apply", "Preparing corrected subtitles…")) return
            apiClient.applyPlaybackSubtitleTiming(session, jobId)
        }

        function selectTrack(track, undo, message, restoresOriginal) {
            if (!track || !begin("subtitle-select", message)) return
            audioFallback = ""
            const nativeAudio = playerController.mode === "direct_play" ? ffIndex(nativeTrack("audio", "aid")) : -1
            selection = { track: track, undo: undo, revision: revision,
                audio: nativeAudio, restoresOriginal: restoresOriginal === true,
                seekRevision: typeof playerController.seekRevision === "function" ? playerController.seekRevision() : 0 }
            requestSubtitleSelection()
        }

        function requestSubtitleSelection() {
            if (!available || !selection || action !== "subtitle-select") return
            const seekChanged = typeof playerController.seekRevision === "function"
                && selection.seekRevision !== playerController.seekRevision()
            const nativeAudio = playerController.mode === "direct_play" ? ffIndex(nativeTrack("audio", "aid")) : -1
            if (seekChanged || selection.revision !== revision || selection.audio >= 0 && selection.audio !== nativeAudio) {
                action = ""
                selection = null
                stopBitmapSwitchWait()
                show("The subtitle selection expired. Try again.", true)
                return
            }
            apiClient.selectPlaybackSubtitle(session, selection.track, revision, playerController.position,
                playerController.paused, selection.audio, inventory.bitmap_preparation === true)
        }

        function stopBitmapSwitchWait() {
            bitmapSwitchRetry.stop()
            bitmapSwitchWaiting = false
        }

        function cancelBitmapSwitch() {
            if (!bitmapSwitchWaiting) return
            if (bitmapSwitchRetry.running) {
                selection = null
                action = ""
            } else {
                discardAction = true
            }
            stopBitmapSwitchWait()
            show("Subtitle switch cancelled.")
        }

        function receive(sessionId, operation, data) {
            if (!available || sessionId !== session) return
            if (operation === "tracks" && inventoryPending) {
                inventoryPending = false
                if (!/^[0-9a-f]{64}$/.test(data.media_revision) || !data.tracks) return
                inventory = data
                if (replacement && replacement.session === session) {
                    if (replacement.revision === revision) restore = replacement.undo
                    replacement = null
                }
                updateSelection()
                return
            }
            if (operation === "subtitle-timing-status") {
                if (statusPending && jobId !== "" && data.id === jobId) {
                    statusPending = false
                    timingResult(data)
                }
                return
            }
            if (operation !== action) return
            if (operation === "subtitle-select" && selection && !discardAction && data.status === "preparing_bitmap") {
                bitmapSwitchWaiting = true
                bitmapSwitchRetry.interval = Math.max(500, Math.min(5000, Number(data.retry_after_ms) || 1000))
                bitmapSwitchRetry.restart()
                return
            }
            action = ""
            if (operation === "subtitle-select") stopBitmapSwitchWait()
            if (discardAction) {
                discardAction = false
                if (operation === "subtitle-timing" && data.id) apiClient.cancelPlaybackSubtitleTiming(session, data.id)
                if (operation === "subtitle-select") {
                    selection = null
                    if (data.session_id && data.replaces_session_id === sessionId && data.session_id !== sessionId)
                        apiClient.endSession(String(data.session_id), -1, -1, "subtitle_switch")
                }
                return
            }
            switch (operation) {
            case "subtitle-search":
                results = data.results ? data.results.slice(0, 50) : []
                show(results.length > 0 ? "" : "No subtitles matched this file and language.")
                break
            case "subtitle-download":
                if (data.track_id) selectTrack(data.track_id, null, "Applying subtitle…")
                else show("The subtitle could not be applied. Try again.", true)
                break
            case "subtitle-timing":
                jobId = String(data.id || "")
                if (jobId !== "") timingResult(data)
                else { clearJob(); show("Timing analysis did not start. Try again.", true) }
                break
            case "subtitle-timing-apply":
                updateSelection()
                if (canApply && data.track_id && data.original_track_id)
                    selectTrack(data.track_id, { revision: revision, original: data.original_track_id, corrected: data.track_id },
                                "Applying correction…")
                break
            case "subtitle-select":
                var completed = selection
                selection = null
                const seekChanged = completed && typeof playerController.seekRevision === "function"
                    && completed.seekRevision !== playerController.seekRevision()
                const nativeAudio = playerController.mode === "direct_play" ? ffIndex(nativeTrack("audio", "aid")) : -1
                const audioChanged = completed && completed.audio >= 0 && nativeAudio >= 0 && completed.audio !== nativeAudio
                if (!completed || seekChanged || audioChanged || !data.session_id || data.selected_id && data.selected_id !== completed.track) {
                    if (data.session_id && data.replaces_session_id === sessionId && data.session_id !== sessionId)
                        apiClient.endSession(String(data.session_id), -1, -1, "subtitle_switch")
                    show("The subtitle could not be applied. Try again.", true)
                    return
                }
                var words = completed.undo ? "Timing correction applied."
                    : completed.restoresOriginal ? "Original timing restored." : "Subtitle applied."
                replacement = { session: String(data.session_id), revision: completed.revision, undo: completed.undo, status: words }
                if (replacement.session === session) {
                    restore = completed.undo
                    replacement = null
                    clearJob()
                    requestInventory()
                    show(words)
                } else {
                    const localPosition = logic.pictureTime()
                    if (typeof playerController.beginSubtitleReplacement !== "function"
                            || !playerController.beginSubtitleReplacement(sessionId, data, localPosition === null ? -1 : localPosition)) {
                        replacement = null
                        show("The subtitle could not be applied. Try again.", true)
                    } else if (session === sessionId) {
                        show("Changing subtitles…")
                    }
                }
                break
            }
        }

        function failed(sessionId, operation, message) {
            if (!available || sessionId !== session) return
            if (operation === "tracks") {
                inventoryPending = false
                return
            }
            if (operation === "subtitle-timing-status" && statusPending) {
                abandonTiming()
                show(message || "Timing analysis is unavailable.", true)
            } else if (operation === action) {
                action = ""
                if (operation === "subtitle-timing") clearJob()
                if (operation === "subtitle-select") {
                    selection = null
                    stopBitmapSwitchWait()
                }
                if (!discardAction) show(message || "This subtitle action couldn’t finish. Try again.", true)
                discardAction = false
            }
        }
    }

    // ---- what the controls do ----
    function wake() {
        controlsShown = true
        hideDue = false
        hideTimer.restart()
    }
    // The timer ran out. When only the pointer resting on the bar or the top (or the volume
    // panel) holds the controls, they are due to hide: the bar is told, so that the keyboard on
    // its volume button or slider does not keep its panel, and with it the controls, open for
    // good; and they hide as soon as nothing holds them.
    function hideNow() {
        if (!holdControls) {
            controlsShown = false
        } else if (!heldByState) {
            hideDue = true
        }
    }
    onHoldControlsChanged: {
        if (holdControls) {
            return
        }
        if (hideDue) {
            // A turn later: the pointer leaving the bar moves, and that move wakes them first.
            Qt.callLater(root.hideIfDue)
        } else {
            hideTimer.restart()
        }
    }
    function hideIfDue() {
        if (hideDue && !holdControls) {
            controlsShown = false
            hideDue = false
        }
    }
    // A hold by the page's state that ends starts the timer again, also while the pointer
    // or the volume panel still holds the controls: the timer may have run out during the hold,
    // and nothing else would start it.
    onHeldByStateChanged: if (!heldByState) hideTimer.restart()
    // Hidden controls hold no keyboard: a key would press a control nobody sees.
    onControlsVisibleChanged: if (!controlsVisible) keyboardFromControls()
    onStallShownChanged: if (stallShown) wake()
    // Skip or the card going away with the keyboard leaves it to the page.
    onSkipShownChanged: if (!skipShown) Qt.callLater(root.keyboardBack)
    onCardShownChanged: if (!cardShown) Qt.callLater(root.keyboardBack)

    property real lastPointerX: -1
    property real lastPointerY: -1
    function pointerMoved(x, y) {
        // A hover the window repeats after a change under a still pointer is not a move.
        if (x === lastPointerX && y === lastPointerY) {
            return
        }
        lastPointerX = x
        lastPointerY = y
        wake()
    }

    function leave() {
        putWindowBack()
        logic.leave(root.stackView)
    }

    function step(seconds) {
        var to = shownPlace + seconds
        if (playerController.duration > 0) {
            to = Math.min(to, playerController.duration)
        }
        logic.seekTo(Math.max(0, to))
    }
    function changeVolume(by) {
        logic.setVolume(logic.volume + by)
    }
    // A click on the picture plays or pauses at once; nothing while busy or over. A second
    // click within the double-click time makes a double click: what the first did is undone, so
    // the film is as it was, and the window goes full screen. A double click whose first click
    // only closed the menu does nothing more.
    property bool clickActed: false             // the click the double-click time runs for played or paused
    function clickedPicture() {
        clickActed = false
        if (ended === "" && busy === "") {
            clickActed = true
            logic.togglePause()
        }
        clickTimer.restart()
    }
    function doubleClickedPicture() {
        // Its first click was not the picture's: it only closed the menu, and so does this.
        if (!clickTimer.running) {
            return
        }
        clickTimer.stop()
        if (clickActed) {
            clickActed = false
            logic.togglePause()
        }
        toggleFullScreen()
    }

    function toggleFullScreen() {
        var window = root.Window.window
        if (!window) {
            return
        }
        if (window.visibility === Window.FullScreen) {
            leaveFullScreen()
            return
        }
        var before = window.visibility
        visibilityBefore = before === Window.Maximized ? Window.Maximized : Window.Windowed
        madeFullScreen = window
        window.visibility = Window.FullScreen
    }
    function leaveFullScreen() {
        var window = root.Window.window
        if (!window || window.visibility !== Window.FullScreen) {
            return
        }
        window.visibility = madeFullScreen === window ? visibilityBefore : Window.Windowed
        madeFullScreen = null
    }
    // Leaving the page gives the window back as it was, if the page made it full screen.
    function putWindowBack() {
        var window = madeFullScreen
        madeFullScreen = null
        if (window && window.visibility === Window.FullScreen) {
            window.visibility = visibilityBefore
        }
    }

    function inside(item) {
        for (var at = item; at; at = at.parent) {
            if (at === root) {
                return true
            }
        }
        return false
    }
    // The keyboard goes back where it was, or to the page, when what held it went away.
    function giveBack(back) {
        if (!root.visible) {
            return
        }
        var window = root.Window.window
        var at = window ? window.activeFocusItem : null
        // A Loader keeps the keyboard when the part it held goes: that is the keyboard lost.
        var lost = at === null || !inside(at) || !at.visible
                   || [surfaceLoader, stateLoader, failureLoader, cardLoader, techLoader, menuLoader].indexOf(at) >= 0
        if (!lost) {
            return
        }
        if (back && back.visible && back.enabled && inside(back)) {
            back.forceActiveFocus()
        } else {
            root.forceActiveFocus()
        }
    }
    function keyboardBack() {
        giveBack(null)
    }
    function within(item, part) {
        for (var at = item; at; at = at.parent) {
            if (at === part) {
                return true
            }
        }
        return false
    }
    // The keyboard comes back to the page from the top and the bar. Skip and the card stay on
    // screen, so they keep it until they go.
    function keyboardFromControls() {
        var window = root.Window.window
        var at = window ? window.activeFocusItem : null
        if (at && (within(at, top) || within(at, bar))) {
            root.forceActiveFocus()
        }
    }

    // One panel at a time at the right: the menu and "Technical details" take turns.
    function openMenu() {
        subtitles.updateSelection()
        if (menuOpen || !trackMenuAvailable) {
            return
        }
        var from = root.Window.window ? root.Window.window.activeFocusItem : null
        if (techOpen) {
            techOpen = false
            // The keyboard goes back, when the menu closes, to where it was before the panel.
            if (within(from, techLoader)) {
                from = techCameFrom
            }
            techCameFrom = null
        }
        menuCameFrom = from
        menuOpen = true
    }
    function closeMenu() {
        if (!menuOpen) {
            return
        }
        menuOpen = false
        var back = menuCameFrom
        menuCameFrom = null
        giveBack(back)
    }
    function openSubtitleTool(tool) {
        if ((tool === "find" && subtitles.canFind) || (tool === "sync" && subtitles.canSync)) {
            subtitles.show("")
            subtitlePanel = tool
        }
    }
    function closeSubtitleTool() {
        subtitles.dismiss()
        subtitlePanel = ""
    }
    onMenuOpenChanged: {
        if (!menuOpen && subtitlePanel !== "") closeSubtitleTool()
    }
    onTrackMenuAvailableChanged: if (!trackMenuAvailable) closeMenu()
    // While failed, "Technical details" is the failure panel's own, unfolded in place.
    function openTech() {
        if (ended === "failed") {
            if (failurePanel !== null) {
                failurePanel.detailsOpen = true
            }
            return
        }
        if (techOpen) {
            return
        }
        var from = root.Window.window ? root.Window.window.activeFocusItem : null
        if (menuOpen) {
            menuOpen = false
            if (within(from, menuLoader)) {
                from = menuCameFrom
            }
            menuCameFrom = null
            // The menu held the keyboard; it goes with the menu.
            Qt.callLater(root.keyboardBack)
        }
        techCameFrom = from
        techOpen = true
    }
    // The info button: opens or closes the panel; while failed, unfolds or folds the details.
    function technicalPressed() {
        if (ended === "failed") {
            if (failurePanel !== null) {
                failurePanel.detailsOpen = !failurePanel.detailsOpen
            }
        } else if (techOpen) {
            closeTech()
        } else {
            openTech()
        }
    }
    function closeTech() {
        if (!techOpen) {
            return
        }
        techOpen = false
        var back = techCameFrom
        techCameFrom = null
        giveBack(back)
    }

    function closeWhatIsOpen() {
        if (menuOpen) {
            closeMenu()
        } else if (techOpen) {
            closeTech()
        } else if (ended === "failed" && failureDetailsOpen) {
            // The failure's own details, unfolded in place, fold before full screen is left.
            failurePanel.detailsOpen = false
            Qt.callLater(root.keyboardBack)
        } else if (fullScreen) {
            leaveFullScreen()
        }
    }
    function keyPressed(event) {
        // Every key shows the controls, the ones the page does not act on too: Tab, left to
        // the window, then reaches them.
        wake()
        // While the menu is open its keys are its own: none of the page's acts, Escape closes.
        if (menuOpen) {
            event.accepted = true
            if (event.key === Qt.Key_Escape) {
                closeMenu()
            }
            return
        }
        if (event.modifiers & (Qt.ControlModifier | Qt.MetaModifier | Qt.AltModifier)) {
            return
        }
        if (event.key === Qt.Key_Escape) {
            event.accepted = true
            closeWhatIsOpen()
            return
        }
        // While failed or ended only the panels' own buttons and Escape act.
        if (ended !== "") {
            return
        }
        switch (event.key) {
        case Qt.Key_Space: logic.togglePause(); break
        case Qt.Key_Left: step(-10); break
        case Qt.Key_Right: step(10); break
        case Qt.Key_Up: changeVolume(5); break
        case Qt.Key_Down: changeVolume(-5); break
        case Qt.Key_M: logic.toggleMute(); break
        case Qt.Key_F: toggleFullScreen(); break
        default: return
        }
        event.accepted = true
    }
    Keys.onPressed: function(event) { root.keyPressed(event) }

    // "Copy": the whole of "Technical details" as one text, through a hidden text box. The next
    // episode kept at the end is given, so that why it is next is still there at "Finished".
    function copyTechnical(by) {
        copier.text = playerWords.technicalText(logic.nextAtEnd)
        copier.selectAll()
        copier.copy()
        copier.deselect()
        copier.text = ""
        copiedBy = by
        copiedTimer.restart()
    }

    function noteCountdown() {
        var left = playerController.upNextCountdownRemaining
        if (!playerController.upNextPromptVisible || left < 0) {
            countFrom = -1
        } else if (countFrom < 0 || left > countFrom) {
            countFrom = left
        }
    }

    function retakeFailure() {
        if (ended === "failed") {
            failureSentence = playerWords.failureSentence()
        }
    }
    onEndedChanged: {
        if (ended === "failed") {
            failureSentence = playerWords.failureSentence()
            // The logic finishes setting a failure within the turn it began in.
            Qt.callLater(root.retakeFailure)
        }
        if (ended !== "") {
            closeMenu()
        }
        // The panel at the right would lie over the failure or the state panel.
        if (ended === "failed" || ended === "stopped" || ended === "noAnswer") {
            closeTech()
        }
        Qt.callLater(root.keyboardBack)
    }
    onPictureStalledChanged: {
        if (pictureStalled) {
            stallTimer.restart()
        } else {
            stallTimer.stop()
            stallShown = false
        }
    }
    onVisibleChanged: if (visible) Qt.callLater(root.keyboardBack)

    readonly property Timer hideTimer: Timer {
        interval: root.hideMs
        onTriggered: root.hideNow()
    }
    // A short stall does not flash the disc.
    readonly property Timer stallTimer: Timer {
        interval: root.stallMs
        onTriggered: root.stallShown = root.pictureStalled
    }
    // Runs from a click on the picture for the double-click time: a second click in it is a
    // double click, which undoes the first.
    readonly property Timer clickTimer: Timer {
        interval: root.clickMs
        onTriggered: root.clickActed = false
    }
    readonly property Timer copiedTimer: Timer {
        interval: root.copiedMs
        onTriggered: root.copiedBy = ""
    }

    Component.onCompleted: {
        if (surfaceComponent !== null) {
            surfaceLoader.sourceComponent = surfaceComponent
        } else {
            surfaceLoader.source = Qt.resolvedUrl("PlayerSurface.qml")
        }
        noteCountdown()
        // The page is made after a start that failed too, to show why.
        if (ended === "failed") {
            failureSentence = playerWords.failureSentence()
        }
        wake()
        Qt.callLater(root.keyboardBack)
    }
    Component.onDestruction: {
        putWindowBack()
        playerController.endSession()
    }

    // ---- the logic and the words ----
    PlayerText { id: playerWords }
    PlayerCore {
        id: logic
        mpv: surfaceLoader.item
        playerText: playerWords
        timelinePreviewsAvailable: timeline.manifest !== null
        subtitleControlsMargin: {
            if (!bar.visible || !controlsLayer.visible || root.height <= 0) return 0
            const menuY = menuLoader.visible && menuLoader.item ? menuLoader.y : root.barY
            const clearanceY = Math.max(0, Math.min(menuY, root.barY + bar.scrubberPopupTop))
            return Math.ceil((root.height - clearanceY + 12) * 720 / root.height)
        }
    }
    NowPlaying { id: now; stackView: root.stackView }
    PlayerAutomation { id: runner; core: logic; stackView: root.stackView }

    Connections {
        target: logic
        function onControlsWanted() { root.wake() }
    }
    Connections {
        target: playerController
        function onUpNextChanged() { root.noteCountdown() }
    }

    // ---- the picture ----
    Rectangle { anchors.fill: parent; color: "black" }
    Loader {
        id: surfaceLoader
        anchors.fill: parent
    }
    Rectangle {
        objectName: "playerDim"
        anchors.fill: parent
        color: "black"
        opacity: root.ended === "failed" || root.ended === "noAnswer" ? 1
               : root.ended === "stopped" ? 0.6
               : root.ended === "finished" ? 0.55
               : root.discShown ? 0.35 : 0
    }
    // A click on the picture plays or pauses; a double click is full screen. A MouseArea, not a
    // TapHandler: the double click is the system's own, as the window reports it.
    MouseArea {
        objectName: "playerPicture"
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton
        onPressed: root.wake()
        onClicked: root.clickedPicture()
        onDoubleClicked: root.doubleClickedPicture()
    }
    HoverHandler {
        id: pageHover
        objectName: "playerPointer"
        cursorShape: root.pointerHidden ? Qt.BlankCursor : Qt.ArrowCursor
        onPointChanged: if (hovered) root.pointerMoved(point.position.x, point.position.y)
    }

    // ---- the scrims, the top and the bar: shown and hidden together ----
    Item {
        id: controlsLayer
        anchors.fill: parent
        opacity: root.controlsVisible ? 1 : 0
        // Shown at once when they wake, before the fade has begun, so that Tab can reach them.
        visible: root.controlsVisible || opacity > 0
        Behavior on opacity { enabled: root.fadeMs > 0; NumberAnimation { duration: root.fadeMs } }
        Rectangle {
            width: parent.width; height: 150
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, 0.55) }
                GradientStop { position: 0.55; color: Qt.rgba(0, 0, 0, 0.24) }
                GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.0) }
            }
        }
        Rectangle {
            anchors.bottom: parent.bottom; width: parent.width; height: 260
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, 0.0) }
                GradientStop { position: 0.5; color: Qt.rgba(0, 0, 0, 0.26) }
                GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.58) }
            }
        }
    }

    // ---- busy, in words; and what shows when nothing plays ----
    BusyDisc {
        id: disc
        visible: root.discShown
        anchors.centerIn: parent
        anchors.verticalCenterOffset: root.discWords !== "" ? 0 : -10
        text: root.discWords
    }
    Loader {
        id: stateLoader
        anchors.fill: parent
        active: root.ended === "finished" || root.ended === "stopped" || root.ended === "noAnswer"
        sourceComponent: Item {
            id: stateHolder
            readonly property var said: playerWords.stateWords(root.ended)
            // The room the panel is centred in: the window, or what lies left of "Technical
            // details" while it is open beside "Playback stopped" or "No answer".
            Item {
                width: root.stateRoom
                height: parent.height
                StatePanel {
                    id: statePanel
                    anchors.centerIn: parent
                    // The plain "Finished" stands a little above the middle, as drawn.
                    anchors.verticalCenterOffset: statePanel.plain ? (root.cardShown ? -40 : -20) : 0
                    title: stateHolder.said.title
                    sentence: stateHolder.said.sentence
                    // No "Try again" while the start that hung is still out with no playback held.
                    againText: root.ended !== "noAnswer" || logic.noAnswerRetry ? stateHolder.said.again : ""
                    backText: stateHolder.said.back !== "" ? stateHolder.said.back : "Back"
                    onAgainRequested: logic.tryAgainAfterNoAnswer()
                    onBackRequested: root.leave()
                }
            }
        }
    }
    // Its room ends under the top's foot and as far above the window's foot, so the panel stays
    // centred and clear of the title.
    Loader {
        id: failureLoader
        x: 0; y: root.failureMargin
        width: root.width; height: Math.max(0, root.height - root.failureMargin * 2)
        active: root.ended === "failed"
        sourceComponent: Item {
            readonly property alias panel: failurePart
            FailurePanel {
                id: failurePart
                anchors.centerIn: parent
                sentence: root.failureSentence
                retryFromText: playerWords.retryFromWords(playerController.position)
                lowerOffered: playerController.lowerQualityRetryAvailable
                rows: playerWords.technicalRows(logic.nextAtEnd)
                copied: root.copiedBy === "failure"
                onRetryRequested: logic.tryAgain()
                onRetryFromRequested: logic.tryAgainFrom()
                onLowerRequested: logic.tryLowerQuality()
                onCloseRequested: root.leave()
                onCopyRequested: root.copyTechnical("failure")
            }
        }
    }

    // ---- the top and the bar ----
    // Drawn above "Technical details", so that the open volume panel lies over it. Everything
    // after them but that panel is raised once more (z 2), so it stays drawn above them as before.
    Item {
        z: 1
        anchors.fill: parent
        opacity: controlsLayer.opacity
        visible: controlsLayer.visible
        PlayerTop {
            id: top
            y: root.topY; width: parent.width
            narrow: root.narrow
            title: now.title
            line: now.line
            technicalOpen: root.techOpen || (root.ended === "failed" && root.failureDetailsOpen)
            onBackRequested: root.leave()
            onTechnicalRequested: root.technicalPressed()
            HoverHandler { id: topHover }
        }
        PlayerBar {
            id: bar
            visible: root.ended === ""
            x: root.barX; y: root.barY; width: root.barW
            narrow: root.narrow
            position: playerController.position
            duration: playerController.duration
            paused: playerController.paused
            // Not offered while the page is busy with anything: the picture is not there
            // yet, or the page paused it itself.
            pauseOffered: root.busy === ""
            // The timer's word, not what shows: the keyboard on the bar must not hold them.
            controlsShown: root.controlsShown && !root.hideDue
            target: logic.shownTarget
            volume: logic.volume
            muted: logic.muted
            showTracks: root.trackMenuAvailable
            fullScreen: root.fullScreen
            tracksOpen: root.menuOpen
            clockText: playerWords.clockWords(root.shownPlace, playerController.duration)
            timeWords: function(seconds) { return playerWords.clock(seconds) }
            previewTile: timeline.tile
            previewRightEdge: root.previewRightEdge - x
            onPlayPauseRequested: { root.wake(); logic.togglePause() }
            onSeekRequested: function(seconds) { root.wake(); logic.seekTo(seconds) }
            onStepRequested: function(seconds) { root.wake(); root.step(seconds) }
            // A key the bar's own controls take wakes the controls, as every key does.
            onVolumeMoved: function(value) { root.wake(); logic.setVolume(value) }
            onMuteToggled: { root.wake(); logic.toggleMute() }
            onTracksRequested: root.menuOpen ? root.closeMenu() : root.openMenu()
            onFullScreenRequested: { root.wake(); root.toggleFullScreen() }
        }
    }

    // While the bar shows, the notice stands above the band where the scrubber shows the time
    // under the pointer (28 tall, 8 above the bar). It speaks only of a playback still going.
    SeekNotice {
        // The menu's outside-press shield must leave the pending preparation's Cancel reachable.
        z: preparing ? 3 : 2
        x: root.barX
        y: (root.barShown ? root.barY - 8 - 28 - 8 : root.height - 8 - 16) - height
        readonly property bool preparing: logic.bitmapSeekWaiting || subtitles.bitmapSwitchWaiting
        text: root.ended !== "" ? "" : preparing ? "Preparing bitmap subtitles…"
            : logic.refusedSeekTarget >= 0 ? playerWords.seekNoticeWords(logic.refusedSeekTarget) : ""
        canCancel: preparing
        onCancelled: {
            logic.cancelBitmapSeek()
            subtitles.cancelBitmapSwitch()
        }
    }

    // ---- Skip and the next episode: they stay when the controls hide ----
    SkipButton {
        id: skip
        z: 2
        visible: root.skipShown
        x: root.rightEdge - width
        y: root.skipTop
        text: playerWords.skipWords()
        onPressed: { root.wake(); logic.skipActiveSegment() }
    }
    // Built while there is a next episode to show, and shown when nothing needs its place.
    Loader {
        id: cardLoader
        z: 2
        active: root.cardWanted
        visible: root.cardShown
        x: root.rightEdge - width
        y: root.cardTop
        sourceComponent: NextCard {
            width: root.narrow ? 320 : 360
            readonly property bool atEnd: !root.liveNextShown
            title: atEnd ? playerWords.nextTitle(logic.nextAtEnd) : playerWords.nextTitle()
            line: atEnd ? playerWords.nextLine(logic.nextAtEnd) : playerWords.nextLine()
            status: atEnd ? playerWords.nextWords(logic.nextAtEnd, logic.preferencesAtEnd) : playerWords.nextWords()
            art: now.nextArt
            countdown: atEnd ? -1 : playerController.upNextCountdownRemaining
            countdownFrom: atEnd ? -1 : root.countFrom
            // While a countdown runs the second button cancels it; with none it hides the card
            // for the rest of this playback; the card at the end has none.
            readonly property bool countdownRuns: playerController.upNextCountdownRemaining >= 0
            showCancel: !atEnd
            cancelText: countdownRuns ? "Cancel" : "Hide"
            onPlayRequested: atEnd ? logic.playNextAfterEnd() : logic.playNextNow()
            onCancelRequested: {
                if (countdownRuns) {
                    logic.cancelNext()
                } else {
                    root.nextHiddenFor = playerController.sessionId
                }
            }
        }
    }

    // ---- "Technical details", at the right; under the top and the bar ----
    Loader {
        id: techLoader
        active: root.techOpen
        x: root.width - root.side - width
        y: root.techY
        sourceComponent: TechPanel {
            width: root.narrow ? 320 : 380
            room: root.techFloor - root.techY
            rows: playerWords.technicalRows(logic.nextAtEnd)
            copied: root.copiedBy === "tech"
            onCopyRequested: root.copyTechnical("tech")
            onCloseRequested: root.closeTech()
        }
    }

    // ---- "Audio and subtitles", above the tracks button; a press outside closes it ----
    PressShield {
        objectName: "playerMenuOutside"
        z: 2
        anchors.fill: parent
        visible: root.menuOpen
        onPressed: { root.wake(); root.closeMenu() }
    }
    Loader {
        id: menuLoader
        z: 2
        active: root.menuOpen
        x: root.rightEdge - width
        y: root.barY - 10 - height
        sourceComponent: root.subtitlePanel === "" ? trackMenuComponent : subtitleToolsComponent
    }
    Component {
        id: trackMenuComponent
        TrackMenu {
            narrow: root.narrow
            // It ends 10 above the bar and, at most, 16 under the top's foot; longer lists scroll.
            maxHeight: root.barY - 10 - root.techY
            audioModel: logic.audioTracks
            subtitleModel: subtitles.menuTracks.count > 0 ? subtitles.menuTracks : logic.subtitleTracks
            audioIndex: logic.audioIndex
            subtitleIndex: subtitles.menuTracks.count > 0 ? subtitles.menuTrackIndex : logic.subtitleIndex
            showAudio: logic.audioTracks.count > 2
            showFind: subtitles.canFind
            showSync: subtitles.canSync
            onAudioChosen: function(index) { logic.chooseAudio(index) }
            onSubtitleChosen: function(index) {
                if (!subtitles.menuTracks.count) {
                    logic.chooseSubtitle(index)
                    return
                }
                const row = subtitles.menuTracks.get(index)
                if (row.key) subtitles.selectTrack(row.key, null, "Changing subtitles…")
                else logic.chooseSubtitle(row.nativeIndex)
            }
            onSubtitleToolRequested: function(tool) { root.openSubtitleTool(tool) }
            onCloseRequested: root.closeMenu()
        }
    }
    Component {
        id: subtitleToolsComponent
        SubtitleTools {
            width: Math.min(root.barW, root.narrow ? 360 : 420)
            maxHeight: Math.max(0, root.barY - 10 - root.techY)
            mode: root.subtitlePanel
            searchConfigured: subtitles.searchConfigured
            languages: subtitles.languages
            language: subtitles.language
            languageWords: function(code) { return playerWords.languageName(code) }
            results: subtitles.results
            resultId: subtitles.resultId
            status: mode === "find" && !searchConfigured
                    ? "Ask the server owner to configure OpenSubtitles." : subtitles.status
            problem: subtitles.problem
            busy: subtitles.checking
            trackWords: subtitles.selectedTrack
                        ? [playerWords.languageName(subtitles.selectedTrack.language), subtitles.selectedTrack.title,
                           String(subtitles.selectedTrack.format || "").toUpperCase()].filter(word => !!word).join(" · ") : ""
            canAnalyze: subtitles.canAnalyze
            canCancel: subtitles.canCancel
            canApply: subtitles.canApply
            canRestore: subtitles.canRestore
            timingTransform: subtitles.transform
            samples: subtitles.samples
            onBackRequested: root.closeSubtitleTool()
            onLanguageChangedByUser: function(value) { subtitles.changeLanguage(value) }
            onSearchRequested: subtitles.search()
            onResultRequested: function(id) { subtitles.resultId = id }
            onDownloadRequested: subtitles.download()
            onAnalyzeRequested: subtitles.analyze()
            onCancelRequested: subtitles.cancelTiming()
            onApplyRequested: subtitles.applyTiming()
            onRestoreRequested: if (subtitles.canRestore)
                subtitles.selectTrack(subtitles.originalTrackId, null, "Restoring original subtitle…", true)
        }
    }

    TextEdit {
        id: copier
        visible: false
        textFormat: TextEdit.PlainText
    }
}
