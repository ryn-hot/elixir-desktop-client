import QtQuick
import ".."

// What the Playback group shows and changes.
//
// Two kinds of setting live here. Quality, picture size and streaming speed are kept on this
// computer (sessionManager) and are saved the moment they are set. Skipping, the next episode
// and the two look-up services are the signed-in person's, kept on the server: `load()` asks for
// them, and each change sends only what changed, so the server keeps everything else it has
// (the tuning numbers of its own finders among them).
//
// A change is sent with the function a row hands to its Ask:
//     saving.run(function() { store.setSkip("intro", "auto") })
Item {
    id: root
    visible: false

    // ---- kept on this computer ----
    readonly property string quality: String(sessionManager.playbackQualityMode || "original")
    readonly property string maxSize: String(sessionManager.playbackMaxResolution || "unlimited")
    readonly property int maxSpeed: Math.max(0, Number(sessionManager.playbackMaxBitrateBps) || 0)   // bits a second; 0 is no limit
    readonly property var qualityOptions: [
        { value: "original", label: "Original (best picture)" },
        { value: "automatic", label: "Automatic" },
        { value: "fixed", label: "Fixed" }
    ]
    readonly property var sizeOptions: [
        { value: "unlimited", label: "No limit" },
        { value: "2160p", label: "4K (2160p)" },
        { value: "1440p", label: "1440p" },
        { value: "1080p", label: "Full HD (1080p)" },
        { value: "720p", label: "HD (720p)" }
    ]
    // The steps on offer, and whatever is saved if it is none of them: it is kept and shown as
    // it is, not rounded to a step behind the person's back.
    readonly property var speedSteps: [0, 40000000, 20000000, 8000000, 4000000]
    readonly property var speedOptions: {
        var out = []
        for (var i = 0; i < speedSteps.length; ++i) {
            out.push({ value: speedSteps[i], label: speedWords(speedSteps[i]) })
        }
        if (speedSteps.indexOf(maxSpeed) < 0) {
            out.push({ value: maxSpeed, label: speedWords(maxSpeed) })
        }
        return out
    }
    function speedWords(bits) {
        if (bits <= 0) {
            return "No limit (recommended)"
        }
        var mbps = bits / 1000000
        if (mbps >= 1) {
            return (Math.round(mbps * 10) / 10) + " Mbps"
        }
        return Math.max(1, Math.round(bits / 1000)) + " kbps"
    }
    function setQuality(value) { sessionManager.playbackQualityMode = String(value) }
    function setMaxSize(value) { sessionManager.playbackMaxResolution = String(value) }
    function setMaxSpeed(bits) { sessionManager.playbackMaxBitrateBps = Math.max(0, Math.round(Number(bits) || 0)) }

    // ---- the person's own, kept on the server ----
    property bool loaded: false                 // the first answer is in
    property bool failed: false                 // the first answer was a failure
    property string failure: ""
    property double loadTicket: 0
    property int loadLimit: 60000               // how long a look is waited for
    readonly property bool loading: loadTicket !== 0 && !loaded
    property var prefs: ({})                    // what the server last said, as it said it

    readonly property var skipOptions: [
        { value: "prompt", label: "Show a Skip button" },
        { value: "auto", label: "Skip by itself" },
        { value: "disabled", label: "Do nothing" }
    ]
    readonly property var skipKinds: ["intro", "recap", "preview", "credits", "outro"]
    // What each kind is set to, as the server has it. The screen offers three choices. The
    // server knows a fourth, "ask_each_time", which the player treats as the Skip button: it is
    // shown in those words (`skipWords`) with none of the three marked, so that it is left alone
    // until the person picks one, and any of the three can be picked, the Skip button included.
    readonly property var skip: {
        var out = ({})
        for (var i = 0; i < skipKinds.length; ++i) {
            out[skipKinds[i]] = String(value("skip_" + skipKinds[i] + "_behavior", "skip" + cap(skipKinds[i]) + "Behavior", "prompt")).toLowerCase()
        }
        return out
    }
    readonly property string skipWords: "Show a Skip button"
    readonly property bool autoplay: value("autoplay_enabled", "autoplayEnabled", true) === true
    readonly property int autoplayWait: whole("autoplay_countdown_seconds", "autoplayCountdownSeconds", 10)
    readonly property int autoplayCount: whole("autoplay_max_consecutive", "autoplayMaxConsecutive", 3)
    readonly property int autoplayMinutes: whole("autoplay_max_elapsed_minutes", "autoplayMaxElapsedMinutes", 180)
    // A limit of 0 means the next episode never starts by itself, whatever the switch says.
    readonly property bool autoplayBlocked: loaded && autoplay && (autoplayCount === 0 || autoplayMinutes === 0)
    readonly property bool lookupShows: providerOn("theintrodb", true)
    readonly property bool lookupAnime: providerOn("aniskip", true)

    function cap(word) { return word.charAt(0).toUpperCase() + word.slice(1) }
    function value(snake, camel, fallback) {
        var found = prefs[snake]
        if (found === undefined || found === null) {
            found = prefs[camel]
        }
        return found === undefined || found === null ? fallback : found
    }
    function whole(snake, camel, fallback) {
        var number = parseInt(value(snake, camel, fallback))
        return isNaN(number) ? fallback : number
    }
    function providerOn(id, fallback) {
        var all = value("segment_provider_settings", "segmentProviderSettings", ({}))
        var entry = all ? all[id] : undefined
        if (entry === true || entry === false) {
            return entry
        }
        if (entry === undefined || entry === null || entry.enabled === undefined || entry.enabled === null) {
            return fallback
        }
        return entry.enabled === true
    }
    function minutesWords(minutes) {
        if (minutes <= 0) {
            return "0: none"
        }
        var hours = Math.floor(minutes / 60)
        var rest = minutes % 60
        if (hours === 0) {
            return rest + " min"
        }
        return rest === 0 ? hours + " h" : hours + " h " + rest + " min"
    }

    // Asks for the settings. The first time, and again whenever the group comes back into
    // sight; one request at a time.
    function load() {
        if (loadTicket !== 0 || apiClient.authToken === "") {
            return
        }
        var opened = apiClient.beginRequestTicket()
        loadTicket = opened
        apiClient.fetchPlaybackInteractionPreferences()
        apiClient.endRequestTicket(opened)
    }
    function take() {
        prefs = apiClient.playbackInteractionPreferences || ({})
    }

    // Each sends one changed thing and nothing else.
    function setSkip(kind, behaviour) {
        var change = ({})
        change["skip" + cap(kind) + "Behavior"] = String(behaviour)
        apiClient.updatePlaybackInteractionPreferences(change)
    }
    function setAutoplay(on) { apiClient.updatePlaybackInteractionPreferences({ autoplayEnabled: on === true }) }
    function setAutoplayWait(seconds) { apiClient.updatePlaybackInteractionPreferences({ autoplayCountdownSeconds: seconds }) }
    function setAutoplayCount(episodes) { apiClient.updatePlaybackInteractionPreferences({ autoplayMaxConsecutive: episodes }) }
    function setAutoplayMinutes(minutes) { apiClient.updatePlaybackInteractionPreferences({ autoplayMaxElapsedMinutes: minutes }) }
    function setLookup(id, on) {
        var providers = ({})
        providers[id] = { enabled: on === true }
        apiClient.updatePlaybackInteractionPreferences({ segmentProviderSettings: providers })
    }

    Connections {
        target: apiClient
        function onPlaybackInteractionPreferencesChanged() {
            root.take()
        }
        function onRequestFinished(ticket, ok, result) {
            if (root.loadTicket === 0 || ticket !== root.loadTicket) {
                return
            }
            root.loadTicket = 0
            if (ok) {
                root.take()
                root.loaded = true
                root.failed = false
                root.failure = ""
            } else if (!root.loaded && result.cancelled !== true) {
                root.failed = true
                var failures = result.failures || []
                root.failure = failures.length > 0 ? String(failures[0].message || "") : ""
            }
        }
    }
    // A look the server never answers is let go, so that "Try again" and the next look can be
    // sent. The first one says it failed; a later one keeps what is shown. An answer that still
    // comes is taken through the client's change signal like any other news.
    LoadWatch {
        id: loadWatch
        ticket: root.loadTicket
        limit: root.loadLimit
        onGaveUp: function(ticket) {
            if (ticket !== root.loadTicket) {
                return
            }
            root.loadTicket = 0
            if (!root.loaded) {
                root.failed = true
                root.failure = loadWatch.said
            }
        }
    }
    Component.onCompleted: take()
}
