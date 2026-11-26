import QtQuick
import Elixir 1.0

// What the server's own hardware can do: use its graphics card to keep playback smooth, and run
// its own AI to pick the right anime episodes. Both are status the server reports; the one thing
// a person can change is "Use it anyway", the anime AI on a server too slow for it.
//
// Two loads, so a part asks only for what it shows: `loadGraphics()` for the graphics card (its
// status line and the list of chips under Advanced), `loadAnime()` for anime matching. Neither
// asks for anything until called, nor when signed out.
//
// A person's action is sent with the function a row hands to its Ask:
//     checking.run(function() { store.checkGraphics() })
//     saving.run(function() { store.setUseAnyway(true) })
//
// Anime matching can take minutes to get ready (a first download and a speed test). While it
// says "Getting ready…" or "Turning off…", and `active` is true, the store asks again every
// `recheckEvery` milliseconds until the server says it has settled. While `active` is false it
// never asks by itself.
Item {
    id: root
    visible: false

    // Set by the page only while This server, where the anime status is, is open: the only time
    // the store asks by itself. The graphics card asks only when a part calls for it.
    property bool active: false
    property int recheckEvery: 5000
    property int loadLimit: 60000               // how long a look is waited for

    // ================= graphics card =================

    property bool graphicsLoaded: false         // a first good answer is in
    property bool graphicsFailed: false         // the first answer was a failure
    property string graphicsFailure: ""         // the server's words for that failure
    property double graphicsTicket: 0
    readonly property bool graphicsLoading: graphicsTicket !== 0 && !graphicsLoaded
    property var readiness: ({})                // what the server last said, as it said it
    property var warnings: []

    // The status line: a few words, a sentence on what to fix (or "" when nothing needs doing),
    // and a tone for StatusWord or a row's detailTone: good | attention | quiet.
    property string graphicsStatus: ""
    property string graphicsFix: ""
    property string graphicsTone: "quiet"
    // The chips the server tested, problems first. Fields:
    //   key      the server's id for the result
    //   name     the chip, such as "NVIDIA GeForce GTX 1050"
    //   how      how and when it was tested, such as "Tested with NVIDIA's video engine on
    //            17 Nov 2026", or without the date when the server gives none
    //   result   one or two words, such as "Working" or "Needs a newer driver"
    //   tone     good | attention | bad | quiet, for the result
    //   advice   what to do, or "" when nothing needs doing
    //   driver   "Driver 470.256.02", or ""
    //   checked  the date it was tested, such as "17 Nov 2026", or ""
    //   old      true when the server says the result may be out of date
    readonly property KeyedListModel chips: KeyedListModel {
        keyFields: ["key"]
        fields: ["key", "name", "how", "result", "tone", "advice", "driver", "checked", "old"]
    }
    property int chipCount: 0
    // What the list says when it is empty.
    property string chipsEmptyWords: ""

    // Asks for the graphics card's state: two requests (readiness and warnings) in one ticket.
    function loadGraphics() {
        if (graphicsTicket !== 0 || apiClient.authToken === "") {
            return
        }
        var opened = apiClient.beginRequestTicket()
        graphicsTicket = opened
        apiClient.refreshPlaybackHardwareStatus(false)
        apiClient.endRequestTicket(opened)
    }
    // "Check again". It reads again what the server found; it does not make the server test its
    // chips again (it does that when it starts). The readiness read runs a few commands on the
    // server and can take some seconds, so give the Ask some patience.
    function checkGraphics() {
        apiClient.refreshPlaybackHardwareStatus(false)
    }

    function takeGraphics() {
        readiness = apiClient.playbackHardwareReadiness || ({})
        warnings = apiClient.playbackHardwareWarnings || []
        workOutGraphics()
    }

    function workOutGraphics() {
        var r = readiness
        var list = []
        var records = r.records || []
        for (var i = 0; i < records.length; ++i) {
            list.push(chipRow(records[i], i))
        }
        // Problems first, then what works, then what does not apply; the server's order within each.
        list.sort(function(a, b) { return a.rank - b.rank || a.at - b.at })
        for (var j = 0; j < list.length; ++j) {
            delete list[j].rank
            delete list[j].at
        }
        chips.setItems(list)
        chipCount = list.length

        if (r.enabled === undefined || r.enabled === null) {
            graphicsStatus = ""
            graphicsFix = ""
            graphicsTone = "quiet"
            chipsEmptyWords = ""
            return
        }
        var software = "Playback still works; the server's processor does the work."
        if (r.enabled === false) {
            say("Off on this server", "It is turned off in the server's settings. " + software, "quiet")
            chipsEmptyWords = "Nothing was tested: it is turned off in the server's settings."
            return
        }
        if (records.length === 0) {
            chipsEmptyWords = "The server has not tested any graphics card yet."
            if (r.warmed !== true) {
                say("Still being checked", "The server tests its graphics card when it starts. Until then, playback uses its processor.", "quiet")
            } else if (!anyApplicable(r.candidates || [])) {
                say("No graphics card it can use", software, "quiet")
                chipsEmptyWords = "The server found no graphics card it can use for video."
            } else {
                say("Not tested yet", "The server tests its graphics card when it starts. Restart the Elixir server to test it now.", "attention")
            }
            return
        }
        chipsEmptyWords = ""
        var caps = r.capabilities || ({})
        var apis = caps.available_apis || caps.availableApis || []
        var working = apis.length > 0
        for (var k = 0; k < records.length && !working; ++k) {
            working = String(records[k].status || "") === "available"
        }
        var problems = warnings.length
        if (problems > 0) {
            var first = advice(String(warnings[0].user_message_code || warnings[0].userMessageCode || ""), String(warnings[0].status || ""))
            if (working) {
                say(problems === 1 ? "Ready, but one graphics card needs attention" : "Ready, but " + problems + " graphics cards need attention", first, "attention")
            } else {
                say("Not in use: the graphics card needs attention", first, "attention")
            }
        } else if (working) {
            say("Ready", "", "good")
        } else {
            say("Not in use", "None of the server's graphics cards can help with video. " + software, "quiet")
        }
    }
    function say(status, fix, tone) {
        graphicsStatus = status
        graphicsFix = fix
        graphicsTone = tone
    }
    function anyApplicable(candidates) {
        for (var i = 0; i < candidates.length; ++i) {
            if (candidates[i].applicable === true) {
                return true
            }
        }
        return false
    }

    function chipRow(record, at) {
        var status = String(record.status || "")
        var code = String(record.user_message_code || record.userMessageCode || "")
        var vendor = String(record.gpu_vendor || record.gpuVendor || "").trim()
        var model = String(record.gpu_model || record.gpuModel || "").trim()
        var driver = String(record.gpu_driver_version || record.gpuDriverVersion || "").trim()
        var when = String(record.last_checked_at || record.lastCheckedAt || "")
        var date = when !== "" ? new Date(when) : null
        var outcome = resultWords(status)
        var day = date !== null && !isNaN(date.getTime()) ? Qt.formatDate(date, "d MMM yyyy") : ""
        return {
            key: String(record.id || record.accelerator_id || record.acceleratorId || (String(record.api || "") + ":" + model + ":" + at)),
            name: model !== "" ? model : (vendor !== "" ? vendorName(vendor) + " graphics" : "Unknown graphics card"),
            how: "Tested with " + methodWords(String(record.api || "")) + (day !== "" ? " on " + day : ""),
            result: outcome.words,
            tone: outcome.tone,
            advice: status === "available" ? "" : advice(code, status),
            driver: driver !== "" ? "Driver " + driver : "",
            checked: day,
            old: record.stale === true,
            rank: outcome.tone === "attention" || outcome.tone === "bad" ? 0 : (outcome.tone === "good" ? 1 : 2),
            at: at
        }
    }
    function vendorName(vendor) {
        var known = { nvidia: "NVIDIA", amd: "AMD", intel: "Intel", apple: "Apple" }
        var lower = vendor.toLowerCase()
        return known[lower] !== undefined ? known[lower] : vendor.charAt(0).toUpperCase() + vendor.slice(1)
    }
    // The server spells Apple's both "videotoolbox" and "video_toolbox".
    function methodWords(api) {
        var known = {
            nvenc: "NVIDIA's video engine",
            amf: "AMD's video engine",
            qsv: "Intel Quick Sync",
            vaapi: "the Linux video interface",
            videotoolbox: "Apple's video engine",
            video_toolbox: "Apple's video engine"
        }
        var found = known[api.toLowerCase()]
        return found !== undefined ? found : "another method"
    }
    function resultWords(status) {
        switch (status) {
        case "available": return { words: "Working", tone: "good" }
        case "disabled_by_config": return { words: "Turned off", tone: "quiet" }
        case "not_applicable": return { words: "Not used here", tone: "quiet" }
        case "driver_too_old":
        case "driver_runtime_incompatible": return { words: "Needs a newer driver", tone: "attention" }
        case "permission_denied": return { words: "Not allowed", tone: "attention" }
        // A different video converter on the server would help: something the person can do.
        case "ffmpeg_missing_support": return { words: "Needs a look", tone: "attention" }
        // Nothing to do about this one, so it has words of its own and the quiet tone.
        case "unsupported_gpu": return { words: "Cannot be used", tone: "quiet" }
        case "device_busy_or_session_limit": return { words: "Busy", tone: "attention" }
        case "probe_timeout": return { words: "Test took too long", tone: "attention" }
        default: return { words: "Not working", tone: "bad" }
        }
    }
    // What to do about a chip, from the server's message code, or from its status when the
    // code is one this app does not know.
    function advice(code, status) {
        var restart = "then restart the Elixir server."
        var permission = "Elixir is not allowed to use this card. Give the account Elixir runs under access to the graphics card, " + restart
        switch (code) {
        case "hardware_acceleration_available": return ""
        case "hardware_acceleration_disabled": return "It is turned off in the server's settings."
        case "nvidia_driver_update_required": return "Update the NVIDIA graphics driver on the server, " + restart
        case "amd_driver_update_required": return "Update the AMD graphics driver on the server, " + restart
        case "hardware_driver_update_required": return "Update the graphics driver on the server, " + restart
        case "ffmpeg_hardware_support_missing": return "The server's video converter was built without support for this card."
        case "linux_render_device_permission_denied":
        case "hardware_device_permission_denied": return permission
        case "hardware_acceleration_unsupported_gpu": return "This card cannot convert video in a way Elixir can use."
        case "hardware_device_busy": return "This card was busy, or already handling as many videos as it can."
        case "hardware_probe_timeout": return "The test took too long. The server's processor is used until the next test."
        case "hardware_probe_failed": return "The test failed. The server's processor is used instead."
        case "hardware_acceleration_not_applicable": return "Not used on this kind of computer."
        }
        switch (status) {
        case "available": return ""
        case "disabled_by_config": return "It is turned off in the server's settings."
        case "not_applicable": return "Not used on this kind of computer."
        case "driver_too_old":
        case "driver_runtime_incompatible": return "Update the graphics driver on the server, " + restart
        case "permission_denied": return permission
        case "ffmpeg_missing_support": return "The server's video converter was built without support for this card."
        case "unsupported_gpu": return "This card cannot convert video in a way Elixir can use."
        case "device_busy_or_session_limit": return "This card was busy, or already handling as many videos as it can."
        case "probe_timeout": return "The test took too long. The server's processor is used until the next test."
        }
        return "Elixir could not tell what went wrong with this card."
    }

    // ================= anime matching =================

    // Only people who may change settings may read this; the server refuses everyone else.
    readonly property bool mayAsk: apiClient.capabilities !== undefined && apiClient.capabilities !== null
                                   && apiClient.capabilities.indexOf("settings_manage") >= 0
    property bool animeLoaded: false
    property bool animeFailed: false
    property string animeFailure: ""
    // The server said no to this person. Not shown as a failure: the part has nothing to say.
    property bool animeRefused: false
    property double animeTicket: 0
    readonly property bool animeLoading: animeTicket !== 0 && !animeLoaded
    property var anime: ({})                    // what the server last said, as it said it

    // The status line: "On", "Getting ready…", "Off: this server is too slow",
    // "Not available on this server", and a few rarer ones; a plain detail line under it, or "";
    // and a tone: good | busy | attention | quiet.
    property string animeStatus: ""
    property string animeDetail: ""
    property string animeTone: "quiet"
    // True while the server is still on its way somewhere: the store asks again while `active`.
    property bool animeSettling: false

    // "Use it anyway": shown only when the server says it is too slow, or when it is already on,
    // so whoever turned it on can turn it off. `anywayOn` is what the server says, nothing else.
    property bool anywayShown: false
    property bool anywayOn: false
    // The server's own warning, to go under the switch.
    property string anywayWarning: ""
    // A plain note when the switch is on but makes no difference, or "".
    property string anywayNote: ""

    function loadAnime() {
        if (animeTicket !== 0 || apiClient.authToken === "" || !mayAsk) {
            return
        }
        var opened = apiClient.beginRequestTicket()
        animeTicket = opened
        apiClient.fetchAnimeInferenceSettings()
        apiClient.endRequestTicket(opened)
    }
    // Sends the one value the server lets a person change. Its answer is the new state, which
    // may still be "Getting ready…"; the store follows it from there while `active`.
    function setUseAnyway(on) {
        apiClient.setAnimeInferenceSlowHardwareEnabled(on === true)
    }

    function takeAnime() {
        anime = apiClient.animeInferenceSettings || ({})
        workOutAnime()
    }

    function workOutAnime() {
        var a = anime
        var state = String(a.state || "")
        var tier = String(a.performanceTier || "")
        var slowOn = a.slowHardwareEnabled === true
        var usual = "Anime is still matched the usual way."
        var settling = false
        if (state === "") {
            setAnime("", "", "quiet")
        } else if (a.effectiveEnabled === true) {
            setAnime("On", tier === "opt_in_required" && slowOn ? "On because you chose to use it on this slower server." : "", "good")
        } else if (state === "bootstrapping" || state === "downloading" || state === "probing" || tier === "pending") {
            settling = true
            var why = state === "downloading" ? "Downloading what it needs. This can take a while."
                    : state === "bootstrapping" ? "Starting up."
                    : "Testing how fast this server is."
            setAnime("Getting ready…", why, "busy")
        } else if (state === "shutting_down") {
            settling = true
            setAnime("Turning off…", "", "busy")
        } else if ((tier === "opt_in_required" || state === "available_opt_in") && !slowOn) {
            setAnime("Off: this server is too slow", usual, "quiet")
        } else if (tier === "unavailable") {
            setAnime("Not available on this server", usual, "quiet")
        } else if (a.playbackPriorityActive === true) {
            setAnime("Paused while videos play", usual, "quiet")
        } else if (a.resourceSuspended === true) {
            setAnime("Paused: the server is short of memory", usual, "quiet")
        } else if (a.lastError !== undefined && a.lastError !== null && String(a.lastError) !== "") {
            setAnime("Not working right now", usual, "attention")
        } else {
            setAnime("Off", usual, "quiet")
        }
        animeSettling = settling

        anywayShown = state !== "" && (tier === "opt_in_required" || slowOn)
        anywayOn = slowOn
        var warning = String(a.slowHardwareWarning || "").trim()
        anywayWarning = warning !== "" ? warning : "Better anime matches, but downloads can take much longer and the server works harder."
        if (slowOn && tier === "unavailable") {
            anywayNote = "This server has nothing to run it on, so this changes nothing for now."
        } else if (slowOn && tier === "default_enabled") {
            anywayNote = "This server is fast enough, so smarter anime matching is on either way."
        } else {
            anywayNote = ""
        }
    }
    function setAnime(status, detail, tone) {
        animeStatus = status
        animeDetail = detail
        animeTone = tone
    }

    // The server's refusal of someone without the right to change settings.
    function refusal(result) {
        var failures = result && result.failures ? result.failures : []
        var said = failures.length > 0 ? String(failures[0].message || "") : ""
        return /required capability|forbidden/i.test(said)
    }
    function firstFailure(result) {
        var failures = result && result.failures ? result.failures : []
        return failures.length > 0 ? String(failures[0].message || "") : ""
    }

    Timer {
        id: recheck
        interval: Math.max(500, root.recheckEvery)
        repeat: true
        running: root.active && root.animeSettling && root.animeLoaded && apiClient.authToken !== ""
        onTriggered: root.loadAnime()
    }

    // A look the server never answers is let go, so that "Try again", the next look and the
    // re-checks above can be sent. The first one says it failed; a later one keeps what is
    // shown. An answer that still comes is taken through the client's change signals below.
    LoadWatch {
        id: graphicsWatch
        ticket: root.graphicsTicket
        limit: root.loadLimit
        onGaveUp: function(ticket) {
            if (ticket !== root.graphicsTicket) {
                return
            }
            root.graphicsTicket = 0
            if (!root.graphicsLoaded) {
                root.graphicsFailed = true
                root.graphicsFailure = graphicsWatch.said
            }
        }
    }
    LoadWatch {
        id: animeWatch
        ticket: root.animeTicket
        limit: root.loadLimit
        onGaveUp: function(ticket) {
            if (ticket !== root.animeTicket) {
                return
            }
            root.animeTicket = 0
            if (!root.animeLoaded && !root.animeRefused) {
                root.animeFailed = true
                root.animeFailure = animeWatch.said
            }
        }
    }

    Connections {
        target: apiClient
        function onPlaybackHardwareChanged() {
            root.takeGraphics()
            // An answer to a row's "Check again" counts as a first good answer too.
            if (root.graphicsTicket === 0 && root.readiness.enabled !== undefined) {
                root.graphicsLoaded = true
                root.graphicsFailed = false
                root.graphicsFailure = ""
            }
        }
        function onAnimeInferenceSettingsChanged() {
            root.takeAnime()
            // So does an answer to the switch.
            if (root.animeTicket === 0 && root.anime.state !== undefined) {
                root.animeLoaded = true
                root.animeFailed = false
                root.animeFailure = ""
                root.animeRefused = false
            }
        }
        function onRequestFinished(ticket, ok, result) {
            if (ticket === 0) {
                return
            }
            if (ticket === root.graphicsTicket) {
                root.graphicsTicket = 0
                if (ok) {
                    root.takeGraphics()
                    root.graphicsLoaded = true
                    root.graphicsFailed = false
                    root.graphicsFailure = ""
                } else if (!root.graphicsLoaded && result.cancelled !== true) {
                    root.graphicsFailed = true
                    root.graphicsFailure = root.firstFailure(result)
                }
            } else if (ticket === root.animeTicket) {
                root.animeTicket = 0
                if (ok) {
                    root.takeAnime()
                    root.animeLoaded = true
                    root.animeFailed = false
                    root.animeFailure = ""
                    root.animeRefused = false
                } else if (!root.animeLoaded && result.cancelled !== true) {
                    if (root.refusal(result)) {
                        root.animeRefused = true
                    } else {
                        root.animeFailed = true
                        root.animeFailure = root.firstFailure(result)
                    }
                }
            }
        }
    }
    Component.onCompleted: {
        takeGraphics()
        takeAnime()
    }
}
