import QtQuick
import "../Plain.js" as Plain

// The player's words. Not visual: it reads the context name playerController as the classic
// player (views/PlayerView.qml) did, and gives text only. It changes nothing.
//
// views/PlayerView.qml was retired; its line numbers here are of client commit 9f9c81c.
//
// Carried over from views/PlayerView.qml under their own names, so that "Technical details"
// still holds every line the classic player wrote over the picture and in its notice:
//
//   name                        lines in PlayerView.qml   what changed
//   sessionMessage              35-39                     as it was (remediationDetailsText reads it)
//   hasObjectData               370-383                   as it was (the helpers below use it)
//   mapValue                    652-657                   as it was
//   joinParts                   659-667                   as it was
//   diagnosticJobState          669-680                   as it was
//   planReasonIncludes          682-691                   as it was
//   addDiagnosticLabel          693-700                   as it was
//   playbackDiagnosticLabels    702-738                   as it was
//   playbackDiagnosticsText     740-742                   as it was
//   structuredErrorSummary      744-760                   as it was
//   objectValue                 762-767                   as it was
//   arrayValue                  769-775                   as it was
//   firstMapValue               777-788                   as it was
//   upNextTitle                 790-794                   as it was
//   upNextSubtitle              796-814                   as it was
//   upNextStatusText            816-840                   as it was
//   preferredRemediation        842-855                   as it was
//   actionLabel                 857-902                   as it was
//   titleCaseFromId             904-912                   as it was
//   remediationDetailsText      914-945                   as it was
//   joinArrayValues             947-959                   as it was
//   feasibilityDiagnosticsText  961-1021                  as it was
//   preferredPlanSummary        1023-1033                 as it was
//   errorDetailsText            1035-1054                 as it was
//
// New, for the rebuilt controls (sentence case, and none of the server's words outside the
// technical rows):
//   clock(seconds)              "18:20", "1:12:40": the body of formatTime (44-54), and a time
//                               that is not a number or below zero reads 0:00
//   busyWords(busy, target)     what the page is busy with, in one line
//   seekNoticeWords(target)     "Couldn't move to 59:00."
//   languageName(code)          "English" for "en" or "eng", "Portuguese (Brazil)" for "pt-BR";
//                               an unknown code in capitals
//   trackWords(row, channels, rows)  a row of the track lists as a person reads it; given its
//                               list, never the same words as another row of it
//   clockWords(position, duration)  "18:20 / 48:00", or "18:20" when the length is not known
//   failureSentence()           the main line of the failure panel; never "You are signed out."
//   failureTitle, retryWords, retryFromWords(seconds), lowerWords, closeWords
//                               the failure panel's heading and buttons
//   stateWords(ended)           the state panel's { title, sentence, again, back }
//   nextTitle(next), nextLine(next)  the next-episode card's title and "S2 · E5"
//   nextWords(next, preferences, promptVisible, countdown, paused)
//                               the next-episode card's status
//   skipWords()                 "Skip intro" from the C++'s "Skip Intro"
//   technicalRows(kept)         the rows of "Technical details"; `kept` is the core's nextAtEnd,
//                               read when the logic's own next episode is empty
//   technicalText(kept)         the same rows as one text, for "Copy"
Item {
    id: root
    visible: false

    // The C++ fallback words and the one failure that is a seek; read as the classic notice read them.
    property string sessionMessage: playerController.sessionState === "ended"
        ? "Session ended"
        : (playerController.sessionState === "error"
           ? (playerController.sessionError !== "" ? playerController.sessionError : "Playback session error")
           : (playerController.sessionError !== "" ? playerController.sessionError : ""))

    // The group of the rows that are shown only after a failure, as the classic notice showed them.
    readonly property string failureGroup: "What went wrong"

    // The failure panel's heading and its buttons.
    readonly property string failureTitle: "This can't play right now"
    readonly property string retryWords: "Try again"
    readonly property string lowerWords: "Try a lower quality"
    readonly property string closeWords: "Close"

    // Language names for the common two- and three-letter codes (ISO 639-1 and 639-2, both the
    // bibliographic and the terminology forms).
    readonly property var languageNames: ({
        "und": "Unknown", "mul": "Several languages", "zxx": "No language",
        "en": "English", "eng": "English",
        "es": "Spanish", "spa": "Spanish",
        "fr": "French", "fre": "French", "fra": "French",
        "de": "German", "ger": "German", "deu": "German",
        "it": "Italian", "ita": "Italian",
        "pt": "Portuguese", "por": "Portuguese",
        "nl": "Dutch", "dut": "Dutch", "nld": "Dutch",
        "sv": "Swedish", "swe": "Swedish",
        "no": "Norwegian", "nor": "Norwegian", "nb": "Norwegian Bokmål", "nob": "Norwegian Bokmål",
        "nn": "Norwegian Nynorsk", "nno": "Norwegian Nynorsk",
        "da": "Danish", "dan": "Danish",
        "fi": "Finnish", "fin": "Finnish",
        "is": "Icelandic", "ice": "Icelandic", "isl": "Icelandic",
        "pl": "Polish", "pol": "Polish",
        "cs": "Czech", "cze": "Czech", "ces": "Czech",
        "sk": "Slovak", "slo": "Slovak", "slk": "Slovak",
        "sl": "Slovenian", "slv": "Slovenian",
        "hu": "Hungarian", "hun": "Hungarian",
        "ro": "Romanian", "rum": "Romanian", "ron": "Romanian",
        "bg": "Bulgarian", "bul": "Bulgarian",
        "hr": "Croatian", "hrv": "Croatian",
        "sr": "Serbian", "srp": "Serbian",
        "uk": "Ukrainian", "ukr": "Ukrainian",
        "ru": "Russian", "rus": "Russian",
        "el": "Greek", "gre": "Greek", "ell": "Greek",
        "tr": "Turkish", "tur": "Turkish",
        "et": "Estonian", "est": "Estonian",
        "lv": "Latvian", "lav": "Latvian",
        "lt": "Lithuanian", "lit": "Lithuanian",
        "ca": "Catalan", "cat": "Catalan",
        "eu": "Basque", "baq": "Basque", "eus": "Basque",
        "gl": "Galician", "glg": "Galician",
        "ga": "Irish", "gle": "Irish",
        "cy": "Welsh", "wel": "Welsh", "cym": "Welsh",
        "he": "Hebrew", "heb": "Hebrew",
        "ar": "Arabic", "ara": "Arabic",
        "fa": "Persian", "per": "Persian", "fas": "Persian",
        "hi": "Hindi", "hin": "Hindi",
        "bn": "Bengali", "ben": "Bengali",
        "ta": "Tamil", "tam": "Tamil",
        "te": "Telugu", "tel": "Telugu",
        "ur": "Urdu", "urd": "Urdu",
        "th": "Thai", "tha": "Thai",
        "vi": "Vietnamese", "vie": "Vietnamese",
        "id": "Indonesian", "ind": "Indonesian",
        "ms": "Malay", "may": "Malay", "msa": "Malay",
        "tl": "Filipino", "tgl": "Filipino", "fil": "Filipino",
        "zh": "Chinese", "chi": "Chinese", "zho": "Chinese",
        "ja": "Japanese", "jpn": "Japanese",
        "ko": "Korean", "kor": "Korean"
    })

    // Names for the regions and scripts that follow a language code ("pt-BR", "zh-Hans"), so
    // that two tracks that differ only there still read differently.
    readonly property var regionNames: ({
        "419": "Latin America", "AR": "Argentina", "AT": "Austria", "AU": "Australia",
        "BE": "Belgium", "BR": "Brazil", "CA": "Canada", "CH": "Switzerland", "CL": "Chile",
        "CN": "China", "CO": "Colombia", "DE": "Germany", "DK": "Denmark", "EG": "Egypt",
        "ES": "Spain", "FI": "Finland", "FR": "France", "GB": "United Kingdom", "GR": "Greece",
        "HK": "Hong Kong", "IE": "Ireland", "IL": "Israel", "IN": "India", "IT": "Italy",
        "JP": "Japan", "KR": "South Korea", "LU": "Luxembourg", "MO": "Macao", "MX": "Mexico",
        "NL": "Netherlands", "NO": "Norway", "NZ": "New Zealand", "PL": "Poland", "PT": "Portugal",
        "RU": "Russia", "SA": "Saudi Arabia", "SE": "Sweden", "SG": "Singapore", "TW": "Taiwan",
        "UA": "Ukraine", "UK": "United Kingdom", "US": "United States", "ZA": "South Africa"
    })
    readonly property var scriptNames: ({
        "hans": "Simplified", "hant": "Traditional", "latn": "Latin", "cyrl": "Cyrillic", "arab": "Arabic"
    })

    // Each language's name in that language, by its English name, so that a title such as
    // "Español" is known to say the language again.
    readonly property var ownNames: ({
        "English": ["English"], "Spanish": ["Español", "Castellano"], "French": ["Français"],
        "German": ["Deutsch"], "Italian": ["Italiano"], "Portuguese": ["Português"],
        "Dutch": ["Nederlands"], "Swedish": ["Svenska"], "Norwegian": ["Norsk"],
        "Norwegian Bokmål": ["Norsk bokmål", "Bokmål"], "Norwegian Nynorsk": ["Norsk nynorsk", "Nynorsk"],
        "Danish": ["Dansk"], "Finnish": ["Suomi"], "Icelandic": ["Íslenska"], "Polish": ["Polski"],
        "Czech": ["Čeština"], "Slovak": ["Slovenčina"], "Slovenian": ["Slovenščina"],
        "Hungarian": ["Magyar"], "Romanian": ["Română"], "Bulgarian": ["Български"],
        "Croatian": ["Hrvatski"], "Serbian": ["Srpski", "Српски"], "Ukrainian": ["Українська"],
        "Russian": ["Русский"], "Greek": ["Ελληνικά"], "Turkish": ["Türkçe"], "Estonian": ["Eesti"],
        "Latvian": ["Latviešu"], "Lithuanian": ["Lietuvių"], "Catalan": ["Català"],
        "Basque": ["Euskara"], "Galician": ["Galego"], "Irish": ["Gaeilge"], "Welsh": ["Cymraeg"],
        "Hebrew": ["עברית"], "Arabic": ["العربية"], "Persian": ["فارسی"], "Hindi": ["हिन्दी"],
        "Thai": ["ไทย"], "Vietnamese": ["Tiếng Việt"], "Indonesian": ["Bahasa Indonesia"],
        "Malay": ["Bahasa Melayu"], "Chinese": ["中文"], "Japanese": ["日本語"], "Korean": ["한국어"],
        // Not a language's own name, but the words a title uses to say "mul" again.
        "Several languages": ["Multi", "Multilingual", "Multiple languages"]
    })

    // Three-letter language codes that are also everyday words or names; written in small
    // letters inside a title they are read as the word, not as the code.
    readonly property var codesThatAreWords: ["per", "may", "ice", "lit", "cat", "ben", "tam", "fin", "dan",
        "nor", "spa", "rum", "hun", "pol", "ell", "est", "ind", "fil", "tel", "vie"]

    // Plain sentences for the failure codes the app knows (the server's code, or its kind of
    // failure, details.error_taxonomy). A code not here is never shown as the main line.
    readonly property var codeSentences: ({
        "transcode_capacity_exhausted": "The server is busy right now. Try again in a few minutes.",
        "capacity_exhausted": "The server is busy right now. Try again in a few minutes.",
        "unsupported_codec": "The server can't play this file in this app.",
        "ffmpeg_startup_failed": "The server couldn't get this ready to play.",
        "hls_artifact_missing": "The server couldn't get this ready to play.",
        "not_found": "The server couldn't find this file.",
        "forbidden": "You are not allowed to play this.",
        "auth_denied": "You are not allowed to play this.",
        // In the player a refused sign-in is the playback the server no longer holds.
        "unauthorized": "The server ended this playback.",
        "session_expired": "The server ended this playback.",
        "internal_error": "Something went wrong on the server.",
        "base_url_missing": "The app has no server address.",
        "auth_context_transition": "The app is signing in or out. Try again in a moment.",
        "auth_queue_full": "The app couldn't confirm your sign-in. Try again.",
        "auth_refresh_failed": "The app couldn't confirm your sign-in. Try again."
    })

    // ---- carried over from views/PlayerView.qml, bodies as they were ----

    function hasObjectData(value) {
        if (value === undefined || value === null) {
            return false
        }
        if (typeof value !== "object") {
            return true
        }
        for (var key in value) {
            if (value[key] !== undefined && value[key] !== null && String(value[key]) !== "") {
                return true
            }
        }
        return false
    }

    function mapValue(map, key) {
        if (!map || map[key] === undefined || map[key] === null) {
            return ""
        }
        return String(map[key])
    }

    function joinParts(parts) {
        var out = []
        for (var i = 0; i < parts.length; i++) {
            if (parts[i] !== "") {
                out.push(parts[i])
            }
        }
        return out.join(" · ")
    }

    function diagnosticJobState() {
        var job = playerController.jobState || ({})
        var state = mapValue(job, "state")
        var errorKind = mapValue(job, "error_kind")
        if (state !== "" && errorKind !== "") {
            return state + " (" + errorKind + ")"
        }
        if (state !== "") {
            return state
        }
        return errorKind
    }

    function planReasonIncludes(plan, needle) {
        var reasons = plan.decision_reasons || plan.decisionReasons || []
        for (var i = 0; i < reasons.length; i++) {
            if (String(reasons[i] || "").indexOf(needle) >= 0) {
                return true
            }
        }
        var reason = String(plan.decision_reason || plan.decisionReason || playerController.decisionReason || "")
        return reason.indexOf(needle) >= 0
    }

    function addDiagnosticLabel(labels, label) {
        for (var i = 0; i < labels.length; i++) {
            if (labels[i] === label) {
                return
            }
        }
        labels.push(label)
    }

    function playbackDiagnosticLabels() {
        var plan = playerController.planSummary || ({})
        var labels = []
        var mode = String(plan.mode || playerController.mode || "")
        var videoAction = String(plan.video_action || plan.videoAction || "")
        var audioAction = String(plan.audio_action || plan.audioAction || "")
        var subtitleAction = String(plan.subtitle_action || plan.subtitleAction || "")
        var hdrAction = String(plan.hdr_action || plan.hdrAction || "")

        if (mode === "direct_play") {
            addDiagnosticLabel(labels, "Original quality")
        }
        if (mode === "direct_stream") {
            addDiagnosticLabel(labels, "Direct Stream")
        }
        if (audioAction === "transcode" || mode === "audio_transcode") {
            addDiagnosticLabel(labels, "Converting audio")
        }
        if (subtitleAction === "convert_text_to_webvtt" || mode === "subtitle_transcode") {
            addDiagnosticLabel(labels, "Converting subtitles")
        }
        if (videoAction === "transcode" || mode === "video_transcode" || mode === "adaptive_transcode") {
            addDiagnosticLabel(labels, "Converting video")
        }
        if (mode === "adaptive_transcode" ||
                planReasonIncludes(plan, "bandwidth") ||
                planReasonIncludes(plan, "bitrate")) {
            addDiagnosticLabel(labels, "Reducing quality for bandwidth")
        }
        if (subtitleAction === "burn_in") {
            addDiagnosticLabel(labels, "Burning subtitles")
        }
        if (hdrAction === "tone_map_to_sdr" || hasObjectData(plan.tone_map || plan.toneMap)) {
            addDiagnosticLabel(labels, "Tone mapping HDR to SDR")
        }
        return labels
    }

    function playbackDiagnosticsText() {
        return playbackDiagnosticLabels().join(" · ")
    }

    function structuredErrorSummary() {
        var err = playerController.lastStructuredError || ({})
        var message = mapValue(err, "message")
        var code = mapValue(err, "code")
        var status = mapValue(err, "status")
        var parts = []
        if (code !== "") {
            parts.push(code)
        }
        if (status !== "") {
            parts.push(status)
        }
        if (message !== "") {
            parts.push(message)
        }
        return parts.join(" · ")
    }

    function objectValue(source, key) {
        if (!source || source[key] === undefined || source[key] === null) {
            return ({})
        }
        return (typeof source[key] === "object") ? source[key] : ({})
    }

    function arrayValue(source, key) {
        if (!source || source[key] === undefined || source[key] === null) {
            return []
        }
        var value = source[key]
        return (value && value.length !== undefined) ? value : []
    }

    function firstMapValue(source, keys) {
        if (!source) {
            return ""
        }
        for (var i = 0; i < keys.length; i++) {
            var value = source[keys[i]]
            if (value !== undefined && value !== null && String(value) !== "") {
                return value
            }
        }
        return ""
    }

    function upNextTitle() {
        var next = playerController.upNext || ({})
        var title = String(firstMapValue(next, ["title", "name"]) || "")
        return title !== "" ? title : "Next episode"
    }

    function upNextSubtitle() {
        var next = playerController.upNext || ({})
        var season = firstMapValue(next, ["season_number", "seasonNumber"])
        var episode = firstMapValue(next, ["episode_number", "episodeNumber"])
        var absolute = firstMapValue(next, ["absolute_episode_number", "absoluteEpisodeNumber"])
        var parts = []
        if (season !== "" && episode !== "") {
            parts.push("S" + Number(season) + " E" + Number(episode))
        } else if (episode !== "") {
            parts.push("Episode " + Number(episode))
        } else if (absolute !== "") {
            parts.push("Episode " + Number(absolute))
        }
        var reason = String(firstMapValue(next, ["reason"]) || "")
        if (reason !== "") {
            parts.push(titleCaseFromId(reason))
        }
        return parts.join(" · ")
    }

    function upNextStatusText() {
        if (!playerController.upNextPromptVisible) {
            return ""
        }
        if (playerController.upNextCountdownRemaining >= 0) {
            return "Playing in " + playerController.upNextCountdownRemaining + "s"
        }
        var next = playerController.upNext || ({})
        var autoplay = next.autoplay || ({})
        var blockReason = String(autoplay.block_reason || autoplay.blockReason || "")
        if (blockReason === "max_consecutive_reached" || blockReason === "max_consecutive_zero") {
            return "Autoplay limit reached"
        }
        if (blockReason === "max_elapsed_reached" || blockReason === "max_elapsed_zero") {
            return "Autoplay time limit reached"
        }
        if (blockReason === "disabled") {
            return "Autoplay off"
        }
        var prefs = playerController.playbackPreferences || ({})
        if (prefs.autoplay_enabled === false || prefs.autoplayEnabled === false) {
            return "Autoplay off"
        }
        return "Autoplay paused"
    }

    function preferredRemediation() {
        var err = playerController.lastStructuredError || ({})
        var details = objectValue(err, "details")
        var remediation = objectValue(details, "remediation")
        if (hasObjectData(remediation)) {
            return remediation
        }
        var plan = preferredPlanSummary(details)
        remediation = objectValue(plan, "feasibility_remediation")
        if (hasObjectData(remediation)) {
            return remediation
        }
        return ({})
    }

    function actionLabel(action) {
        var value = String(action || "")
        if (value === "try_original_quality") {
            return "Try Original Quality on this client."
        }
        if (value === "lower_quality") {
            return "Retry at a lower quality."
        }
        if (value === "update_gpu_driver") {
            return "Update the server GPU driver."
        }
        if (value === "allow_software_decode_or_lower_quality") {
            return "Allow software decode or choose a lower quality."
        }
        if (value === "allow_software_encode") {
            return "Allow software encode for this workload."
        }
        if (value === "use_software_filter_path") {
            return "Use a software filter path for this playback."
        }
        if (value === "use_hdr_capable_client") {
            return "Use an HDR-capable client or display."
        }
        if (value === "disable_subtitle_burn_in") {
            return "Disable subtitle burn-in for this playback."
        }
        if (value === "choose_text_subtitles") {
            return "Choose text subtitles instead of image subtitles."
        }
        if (value === "upgrade_server_hardware") {
            return "Use faster server hardware for this transcode."
        }
        if (value === "enable_certification_seed_or_probe") {
            return "Seed certification evidence or enable bounded server probes."
        }
        if (value === "retry_later") {
            return "Retry after other transcodes finish."
        }
        if (value === "increase_transcode_capacity") {
            return "Increase the server transcode capacity."
        }
        if (value === "check_server_playback_settings") {
            return "Check server playback settings."
        }
        return titleCaseFromId(value)
    }

    function titleCaseFromId(value) {
        var parts = String(value || "").split("_")
        for (var i = 0; i < parts.length; i++) {
            if (parts[i].length > 0) {
                parts[i] = parts[i].charAt(0).toUpperCase() + parts[i].substring(1)
            }
        }
        return parts.join(" ")
    }

    function remediationDetailsText() {
        var remediation = preferredRemediation()
        if (!hasObjectData(remediation)) {
            return ""
        }
        var lines = []
        var userMessage = String(firstMapValue(remediation, ["user_message", "userMessage"]) || "")
        var adminMessage = String(firstMapValue(remediation, ["admin_message", "adminMessage"]) || "")
        if (userMessage !== "" && userMessage !== sessionMessage) {
            lines.push(userMessage)
        }
        var actions = arrayValue(remediation, "suggested_actions")
        if (actions.length === 0) {
            actions = arrayValue(remediation, "suggestedActions")
        }
        if (actions.length > 0) {
            var labels = []
            for (var i = 0; i < actions.length; i++) {
                var label = actionLabel(actions[i])
                if (label !== "") {
                    labels.push(label)
                }
            }
            if (labels.length > 0) {
                lines.push("Actions: " + labels.join(" "))
            }
        }
        if (adminMessage !== "") {
            lines.push("Admin: " + adminMessage)
        }
        return lines.join("\n")
    }

    function joinArrayValues(value) {
        if (!value || value.length === undefined) {
            return ""
        }
        var out = []
        for (var i = 0; i < value.length; i++) {
            var text = String(value[i] || "")
            if (text !== "") {
                out.push(text)
            }
        }
        return out.join(", ")
    }

    function feasibilityDiagnosticsText() {
        var err = playerController.lastStructuredError || ({})
        var details = objectValue(err, "details")
        var plan = preferredPlanSummary(details)
        if (!hasObjectData(plan)) {
            return ""
        }
        var feasibility = objectValue(plan, "feasibility")
        if (!hasObjectData(feasibility)) {
            feasibility = objectValue(details, "feasibility")
        }
        if (!hasObjectData(feasibility)) {
            return ""
        }

        var lines = []
        var reason = String(firstMapValue(feasibility, ["reason"]) || "")
        if (reason !== "") {
            lines.push("Reason: " + reason)
        }
        var confidence = String(firstMapValue(feasibility, ["confidence"]) || "")
        var performance = String(firstMapValue(feasibility, ["performance_decision", "performanceDecision"]) || "")
        var support = String(firstMapValue(feasibility, ["support_decision", "supportDecision"]) || "")
        var envelopeParts = []
        if (support !== "") {
            envelopeParts.push("support " + support)
        }
        if (performance !== "") {
            envelopeParts.push("performance " + performance)
        }
        if (confidence !== "") {
            envelopeParts.push("confidence " + confidence)
        }
        var sampleCount = firstMapValue(feasibility, ["selected_envelope_sample_count", "selectedEnvelopeSampleCount"])
        var failureCount = firstMapValue(feasibility, ["selected_envelope_failure_count", "selectedEnvelopeFailureCount"])
        if (sampleCount !== "") {
            envelopeParts.push("samples " + sampleCount)
        }
        if (failureCount !== "") {
            envelopeParts.push("failures " + failureCount)
        }
        if (envelopeParts.length > 0) {
            lines.push("Envelope: " + envelopeParts.join(" · "))
        }

        var workload = objectValue(plan, "workload_class")
        if (hasObjectData(workload)) {
            var labels = joinArrayValues(workload.cost_labels || workload.costLabels)
            if (labels !== "") {
                lines.push("Workload: " + labels)
            }
            var stages = joinArrayValues(workload.pipeline_stages || workload.pipelineStages)
            if (stages !== "") {
                lines.push("Pipeline: " + stages)
            }
        }
        if (feasibility.background_probe_queued === true || feasibility.backgroundProbeQueued === true) {
            lines.push("Background probe: queued")
        }
        return lines.join("\n")
    }

    function preferredPlanSummary(details) {
        var plan = playerController.planSummary || ({})
        if (hasObjectData(plan)) {
            return plan
        }
        plan = objectValue(details, "plan_summary")
        if (hasObjectData(plan)) {
            return plan
        }
        return objectValue(details, "planSummary")
    }

    function errorDetailsText() {
        var summary = structuredErrorSummary()
        var remediation = remediationDetailsText()
        var feasibility = feasibilityDiagnosticsText()
        var logTail = playerController.ffmpegLogTail || ""
        var sections = []
        if (summary !== "") {
            sections.push(summary)
        }
        if (remediation !== "") {
            sections.push(remediation)
        }
        if (feasibility !== "") {
            sections.push(feasibility)
        }
        if (logTail !== "") {
            sections.push(logTail)
        }
        return sections.join("\n\n")
    }

    // ---- new words for the rebuilt controls ----

    // A time as the bar shows it. The body is the classic player's formatTime; a value that is not a finite
    // number, or is below zero, reads 0:00 instead of a broken text.
    function clock(seconds) {
        var s = Math.floor(seconds || 0)
        if (!isFinite(s) || s < 0) {
            s = 0
        }
        var m = Math.floor(s / 60)
        var h = Math.floor(m / 60)
        s = s % 60
        m = m % 60
        if (h > 0) {
            return h + ":" + (m < 10 ? "0" + m : m) + ":" + (s < 10 ? "0" + s : s)
        }
        return m + ":" + (s < 10 ? "0" + s : s)
    }

    // The line under the busy disc. "" when the page is not busy (a stall shows the disc alone).
    function busyWords(busy, target) {
        var kind = String(busy || "")
        if (kind === "starting") {
            return "Starting…"
        }
        if (kind === "seeking") {
            return "Moving to " + clock(target) + "…"
        }
        if (kind === "subtitles") {
            return "Changing subtitles…"
        }
        if (kind === "again") {
            return "Starting again…"
        }
        if (kind === "lower") {
            return "Trying a lower quality…"
        }
        if (kind === "next") {
            return "Starting the next episode…"
        }
        return ""
    }

    // The time beside Play and Pause: "18:20 / 48:00". With no length known, the place alone.
    function clockWords(position, duration) {
        var length = Number(duration)
        if (!isFinite(length) || length <= 0) {
            return clock(position)
        }
        return clock(position) + " / " + clock(length)
    }

    // "Try again from 1:12:40". Under one second there is no place to go back to (a start that
    // failed), and the client would send what "Try again" sends, so it is not offered: "".
    function retryFromWords(seconds) {
        var place = Number(seconds)
        if (!isFinite(place) || place < 1) {
            return ""
        }
        return "Try again from " + clock(place)
    }

    // The state panel's words for what the page shows when nothing plays: the film ran out, the
    // server ended the playback, or a busy state met the one-minute limit. "" for each part that
    // is not shown, and all four "" for any other state (a failure has its own panel).
    function stateWords(ended) {
        var kind = String(ended || "")
        if (kind === "finished") {
            return { title: "Finished", sentence: "", again: "", back: "Back" }
        }
        if (kind === "stopped") {
            return { title: "Playback stopped", sentence: "The server ended this playback.", again: "", back: "Back" }
        }
        if (kind === "noAnswer") {
            return { title: "No answer came from the server.", sentence: "", again: retryWords, back: "Back" }
        }
        return { title: "", sentence: "", again: "", back: "" }
    }

    // What the page says for six seconds when the server refused a seek.
    function seekNoticeWords(target) {
        return "Couldn't move to " + clock(target) + "."
    }

    // A language's name from its code: "en" and "eng" give "English", "und" gives "Unknown".
    // A region or script after the code is kept, as words where known and else as its code
    // ("pt-BR" gives "Portuguese (Brazil)", "zh-Hans" "Chinese (Simplified)"), since two tracks
    // can differ only there. A full name is kept; an unknown code is shown in capitals.
    function languageName(code) {
        var said = String(code === undefined || code === null ? "" : code).trim()
        if (said === "") {
            return ""
        }
        var key = said.toLowerCase()
        if (languageNames[key] !== undefined) {
            return languageNames[key]
        }
        var parts = said.split(/[-_]/)
        var base = parts[0].toLowerCase()
        if (parts.length > 1 && languageNames[base] !== undefined) {
            var extra = []
            for (var p = 1; p < parts.length; p++) {
                var part = parts[p]
                if (part === "") {
                    continue
                }
                if (/^[A-Za-z]{4}$/.test(part)) {
                    var script = scriptNames[part.toLowerCase()]
                    extra.push(script !== undefined ? script
                                                    : part.charAt(0).toUpperCase() + part.substring(1).toLowerCase())
                } else {
                    var region = regionNames[part.toUpperCase()]
                    extra.push(region !== undefined ? region : part.toUpperCase())
                }
            }
            return languageNames[base] + (extra.length > 0 ? " (" + extra.join(", ") + ")" : "")
        }
        for (var name in languageNames) {
            if (languageNames[name].toLowerCase() === key) {
                return languageNames[name]
            }
        }
        return said.toUpperCase()
    }

    // The channels as a person reads them; "" for a count with no everyday name.
    function channelWords(channels) {
        var count = Number(channels)
        if (count === 1) {
            return "Mono"
        }
        if (count === 2) {
            return "Stereo"
        }
        if (count === 6) {
            return "5.1"
        }
        if (count === 8) {
            return "7.1"
        }
        return ""
    }

    // True when a track's title tells more than its language and its channels do: "Commentary"
    // does, "English" or "English 5.1" does not.
    function titleSaysMore(title, lang, language) {
        var words = String(title || "").toLowerCase().split(/[\s,;:·•()\[\]\/_-]+/)
        var known = [String(lang || "").toLowerCase(), String(language || "").toLowerCase(),
                     "mono", "stereo", "surround", "5.1", "7.1", "2.0", "1.0"]
        for (var i = 0; i < words.length; i++) {
            if (words[i] !== "" && known.indexOf(words[i]) < 0) {
                return true
            }
        }
        return false
    }

    // A track's title without what only says its language again: "English Commentary" gives
    // "Commentary", "SDH [eng]" gives "SDH", "English (US)" on en-US gives "". Only whole runs go:
    // the language's names (in English and in itself), both forms of its code, the region's whole
    // name, and the region's code beside one of these. A run goes only at the edge of the title
    // or of a part of it (in brackets, after " - "), never inside a sentence, a compound or next
    // to a word such as "in" or "by", and a code in small letters stays where it is also a word.
    // Anything less certain is left as the title has it.
    function titleWithoutLanguage(title, lang, language) {
        var said = String(title || "").trim()
        var code = String(lang || "").trim()
        if (said === "") {
            return ""
        }
        if (said.toLowerCase().replace(/_/g, "-") === code.toLowerCase().replace(/_/g, "-")) {
            return ""
        }
        var cut = /[\s,;:·•()\[\]\/|_–—-]+/
        function wordsOf(text) {
            return String(text).toLowerCase().split(cut).filter(function(word) { return word !== "" })
        }

        // What the row already says, as runs of words.
        var runs = []
        function addRun(text, kind) {
            var words = wordsOf(text)
            if (words.length > 0) {
                runs.push({ words: words, kind: kind })
            }
        }
        var codeParts = code.split(/[-_]/)
        var base = codeParts[0].toLowerCase()
        var name = languageNames[base] !== undefined ? languageNames[base]
                                                     : String(language || "").replace(/\s*\(.*$/, "")
        var names = [name]
        for (var key in languageNames) {
            if (names.indexOf(languageNames[key]) < 0 && name.indexOf(languageNames[key] + " ") === 0) {
                names.push(languageNames[key])
            }
        }
        for (var n = 0; n < names.length; n++) {
            addRun(names[n], "name")
            var own = ownNames[names[n]] || []
            for (var o = 0; o < own.length; o++) {
                addRun(own[o], "name")
            }
        }
        for (var codeKey in languageNames) {
            if (codeKey.length <= 3 && ["und", "mul", "zxx"].indexOf(codeKey) < 0
                    && names.indexOf(languageNames[codeKey]) >= 0) {
                runs.push({ words: [codeKey], kind: "code" })
            }
        }
        if (base !== "" && languageNames[base] === undefined) {
            runs.push({ words: [base], kind: "code" })
        }
        for (var p = 1; p < codeParts.length; p++) {
            var part = codeParts[p]
            if (part === "") {
                continue
            }
            if (/^[A-Za-z]{4}$/.test(part)) {
                if (scriptNames[part.toLowerCase()] !== undefined) {
                    addRun(scriptNames[part.toLowerCase()], "name")
                }
                continue
            }
            var region = regionNames[part.toUpperCase()]
            runs.push({ words: [part.toLowerCase()], kind: "regionCode" })
            if (region !== undefined) {
                addRun(region, "name")
                for (var regionKey in regionNames) {
                    if (regionNames[regionKey] === region && regionKey !== part.toUpperCase()) {
                        runs.push({ words: [regionKey.toLowerCase()], kind: "regionCode" })
                    }
                }
            }
        }
        runs.sort(function(a, b) { return b.words.length - a.words.length })

        // The title's words, each with what stands before and after it. A full stop that ends a
        // word ("English.") is a gap, so the word still matches; the point in "5.1" is not. A full
        // stop after a closing bracket ("(English).") belongs to that bracket's gap.
        var tokens = said.split(/([\s,;:·•()\[\]\/|_–—-]+(?:\.(?=[\s,;:·•()\[\]\/|_–—-]|$)[\s,;:·•()\[\]\/|_–—-]*)*|\.(?=[\s,;:·•()\[\]\/|_–—-]|$)[\s,;:·•()\[\]\/|_–—-]*)/)
        var words = []
        var gap = ""
        for (var t = 0; t < tokens.length; t++) {
            if (t % 2 === 1 || tokens[t] === "") {
                gap += tokens[t]
                continue
            }
            if (words.length > 0) {
                words[words.length - 1].after = gap
            }
            words.push({ text: tokens[t], lower: tokens[t].toLowerCase(), at: t, before: gap, after: "" })
            gap = ""
        }
        if (words.length > 0) {
            words[words.length - 1].after = gap
        }
        var count = words.length
        var matches = []
        var known = []
        for (var w = 0; w < count; w++) {
            matches.push([])
            known.push(false)
        }
        for (var start = 0; start < count; start++) {
            for (var r = 0; r < runs.length; r++) {
                var length = runs[r].words.length
                var same = start + length <= count
                for (var k = 0; same && k < length; k++) {
                    same = words[start + k].lower === runs[r].words[k]
                }
                if (same) {
                    matches[start].push(runs[r])
                    for (var m = 0; m < length; m++) {
                        known[start + m] = true
                    }
                }
            }
        }

        // A negation or a joining mark beside the language makes it part of what the title says
        // ("Not English", "English & Spanish"), so it stays too.
        var linking = ["by", "with", "in", "from", "for", "of", "and", "or", "the", "a", "an", "to", "on",
                       "at", "en", "de", "del", "la", "le", "und", "mit", "con", "y", "et",
                       "no", "not", "non", "&", "+"]
        var dropped = []
        for (var d = 0; d < count; d++) {
            dropped.push(false)
        }
        function parts(gapText) {
            return /[,;:·•()\[\]\/|]/.test(gapText) || /\s[-–—]|[-–—]\s/.test(gapText)
        }
        function joined(gapText) {
            return /^[-_–]$/.test(gapText)
        }
        function droppable(run, first) {
            var last = first + run.words.length - 1
            for (var i = first; i <= last; i++) {
                if (dropped[i]) {
                    return false
                }
            }
            var edge = first === 0 || parts(words[first].before) || dropped[first - 1]
                    || last === count - 1 || parts(words[last].after) || dropped[last + 1]
            if (!edge) {
                return false
            }
            // A run joined by a hyphen to a word that stays is part of a compound ("English-speaking"),
            // unless that word is a region's code: "EN-US" and "English-US" name the language and
            // its region.
            function regionCode(i) {
                var text = words[i].text
                return regionNames[text.toUpperCase()] !== undefined && text === text.toUpperCase()
            }
            if ((first > 0 && joined(words[first].before) && !known[first - 1] && !regionCode(first - 1))
                    || (last < count - 1 && joined(words[last].after) && !known[last + 1] && !regionCode(last + 1))) {
                return false
            }
            // Next to "in", "by" and the like, the run is part of a sentence ("Commentary in English").
            if ((first > 0 && !parts(words[first].before) && !dropped[first - 1]
                    && linking.indexOf(words[first - 1].lower) >= 0)
                    || (last < count - 1 && !parts(words[last].after) && !dropped[last + 1]
                        && linking.indexOf(words[last + 1].lower) >= 0)) {
                return false
            }
            if (run.kind === "name") {
                return true
            }
            var text = words[first].text
            var capitals = text === text.toUpperCase() && text !== text.toLowerCase()
            var bracketed = /[(\[]\s*$/.test(words[first].before) && /^\s*[)\]]/.test(words[first].after)
            if (run.kind === "code") {
                return capitals || bracketed || count === 1
                        || (text.length === 3 && codesThatAreWords.indexOf(words[first].lower) < 0)
            }
            // A region's code goes only beside the language or the region's name, or alone.
            var beside = (first > 0 && dropped[first - 1]) || (first < count - 1 && dropped[first + 1])
            return (capitals || bracketed) && (beside || count === 1)
        }
        var changed = true
        var any = false
        while (changed) {
            changed = false
            for (var at = 0; at < count; at++) {
                for (var c = 0; c < matches[at].length; c++) {
                    if (droppable(matches[at][c], at)) {
                        for (var x = 0; x < matches[at][c].words.length; x++) {
                            dropped[at + x] = true
                        }
                        changed = true
                        any = true
                        break
                    }
                }
            }
        }
        if (!any) {
            return said
        }

        for (var y = 0; y < count; y++) {
            if (dropped[y]) {
                tokens[words[y].at] = ""
                // The full stop that ended a dropped word goes with it.
                var next = words[y].at + 1
                if (next < tokens.length && tokens[next].charAt(0) === ".") {
                    tokens[next] = tokens[next].substring(1)
                }
            }
        }
        var out = tokens.join("")
        // Brackets left empty go, then doubled marks, then the marks left at either end.
        var before = ""
        while (before !== out) {
            before = out
            out = out.replace(/[(\[][\s,;:·•\/|_–—-]*[)\]]/g, " ")
        }
        out = out.replace(/\s+/g, " ")
        out = out.replace(/\s*([,;:·•\/|–—-])(\s*[,;:·•\/|–—-])+\s*/g, " $1 ")
        out = out.replace(/^[\s,;:·•\/|_–—-]+/, "").replace(/[\s,;:·•\/|_–—-]+$/, "")
        // A full stop left with no word before it ("Commentary ." once "(English)" went) goes too.
        out = out.replace(/(^|\s)\.$/, "").replace(/[\s,;:·•\/|_–—-]+$/, "")
        out = out.replace(/([(\[])\s+/g, "$1").replace(/\s+([)\]])/g, "$1")
        // What is left in one pair of brackets, with or without a full stop after, is read
        // without them.
        var inside = /^[(\[]([^()\[\]]*)[)\]]\.?$/.exec(out)
        if (inside) {
            out = inside[1]
        }
        out = out.trim()
        // What is left is read on its own, so it begins with a capital ("English subtitles").
        var head = out.charAt(0)
        if (head !== head.toUpperCase() && head === head.toLowerCase()) {
            out = head.toUpperCase() + out.substring(1)
        }
        return out
    }

    // The channels a title names, for a track whose channel count mpv does not give.
    function titleChannels(title) {
        var words = String(title || "").toLowerCase().split(/[\s,;:·•()\[\]\/_-]+/)
        var named = [["7.1", "7.1"], ["5.1", "5.1"], ["2.0", "Stereo"], ["stereo", "Stereo"],
                     ["1.0", "Mono"], ["mono", "Mono"], ["surround", "Surround"]]
        for (var i = 0; i < named.length; i++) {
            if (words.indexOf(named[i][0]) >= 0) {
                return named[i][1]
            }
        }
        return ""
    }

    // One row's words, without looking at the rest of its list.
    function rowWords(row, channels) {
        if (!row) {
            return ""
        }
        var trackId = String(row.trackId === undefined || row.trackId === null ? "" : row.trackId)
        if (trackId === "auto") {
            return "Automatic"
        }
        if (trackId === "no") {
            return "Off"
        }
        var lang = String(row.lang || "")
        var title = String(row.title || "")
        var code = lang.trim().toLowerCase()
        var language = ""
        var rest = ""
        var titleCode = /^([A-Za-z]{2,3})([-_][A-Za-z0-9]{2,8})*$/.exec(title.trim())
        if ((code === "" || code === "und") && titleCode && languageNames[titleCode[1].toLowerCase()] !== undefined) {
            // With no language, or "und", a title that is only a code is read as that code.
            language = languageName(title.trim())
        } else if (code === "und" && title.trim() !== "") {
            // "Unknown" beside a title that names the language would contradict it: the title
            // alone, and "Unknown" when the title only says "und" again.
            rest = titleWithoutLanguage(title, lang, "")
            language = rest === "" ? languageName(lang) : ""
        } else {
            language = languageName(lang)
            rest = language === "" ? title.trim() : titleWithoutLanguage(title, lang, language)
        }
        var count = (channels === undefined || channels === null) ? row.channels : channels
        var parts = []
        if (language !== "") {
            parts.push(language)
        }
        var titleShown = rest !== "" && (language === "" || titleSaysMore(rest, lang, language))
        if (titleShown) {
            parts.push(rest)
        }
        if (parts.length === 0) {
            var label = String(row.label || "")
            parts.push(label !== "" ? label : ("Track " + trackId))
        }
        var sound = channelWords(count)
        if (sound === "" && !titleShown) {
            sound = titleChannels(title)
        }
        if (sound !== "" && !(titleShown && rest.toLowerCase().indexOf(sound.toLowerCase()) >= 0)) {
            parts.push(sound)
        }
        return parts.join(" · ")
    }

    // A row of the audio or subtitle list (label, trackId, lang, title, as the track lists hold
    // it) as it is shown: "English · 5.1", "English · Commentary", "Unknown". The row's label
    // stays the key the choice is matched by; only these words change. `channels` is mpv's
    // channel count when known (else the row's own `channels`, if it has one). `rows`, when
    // given, is the row's whole list (a list of rows or a list model): a row whose words another
    // row of it also reads gets its track number, so no two rows read the same.
    function trackWords(row, channels, rows) {
        var words = rowWords(row, channels)
        if (words === "" || rows === undefined || rows === null) {
            return words
        }
        var byNumber = rows.length === undefined && typeof rows.get === "function"
        var count = byNumber ? Number(rows.count) || 0 : Number(rows.length) || 0
        var id = String(row.trackId)
        for (var i = 0; i < count; i++) {
            var other = byNumber ? rows.get(i) : rows[i]
            if (!other || String(other.trackId) === id) {
                continue
            }
            // Words that differ only in capitals read the same to a person.
            if (rowWords(other, other.channels).toLowerCase() === words.toLowerCase()) {
                return words + " · Track " + id
            }
        }
        return words
    }

    // True when a text the server gave can be the main line for a person: a sentence, not a
    // code, and none of the words kept for "Technical details".
    function readableSentence(text) {
        var said = String(text === undefined || text === null ? "" : text).trim()
        if (said === "" || said.indexOf(" ") < 0) {
            return false
        }
        // A sentence begins with a capital of any alphabet, a digit ("4K files…") or a quotation mark.
        var first = said.charAt(0)
        var capital = first !== first.toLowerCase() && first === first.toUpperCase()
        if (!capital && !/^[0-9"“'‘«„]/.test(said)) {
            return false
        }
        if (/[A-Za-z0-9]_[A-Za-z0-9]/.test(said) || said.indexOf("://") >= 0) {
            return false
        }
        // An HTTP status is a code ("HTTP 502", "HTTP/1.1 503", "status 404").
        if (/\b(https?|status)\b[^!?]{0,16}?\b[0-9]{3}\b/i.test(said)) {
            return false
        }
        // A code: a CamelCase name ("InvalidRange"), a hex number, or a reason phrase of two
        // capitalised words ("Not Found").
        if (/[a-z][A-Z]/.test(said) || /\b0x[0-9a-f]+\b/i.test(said)
                || /\b(?=[0-9a-f]*[0-9])(?=[0-9a-f]*[a-f])[0-9a-f]{8,}\b/i.test(said)) {
            return false
        }
        var plainWords = said.replace(/[.!?]+$/, "").split(/\s+/)
        if (plainWords.length === 2 && plainWords.every(function(word) {
                var head = word.charAt(0)
                return head !== head.toLowerCase() && head === head.toUpperCase()
            })) {
            return false
        }
        // Whole words only, so that "upstream" is not taken for "stream".
        if (/\b(transcod\w*|remux\w*|bitrates?|codecs?|sessions?|streams?|streaming|streamed|mpv)\b/i.test(said)) {
            return false
        }
        // The names of the server's tools are kept for "Technical details" too.
        return !/ffmpeg|ffprobe|\bhls\b|vaapi|nvenc|\bqsv\b|videotoolbox|encoder|decoder|playlist|m3u8|libx26|\bh\.?26[45]\b|\bhevc\b/i.test(said)
    }

    // The main line of the failure panel: the server's sentence for people when it gives one
    // (its advice's user_message, else its message or the error text, put in the app's words
    // when the app knows what it means), else a plain sentence for a code the app knows, else one
    // general sentence. Never a raw code.
    function failureSentence() {
        var err = playerController.lastStructuredError || ({})
        var details = objectValue(err, "details")
        // The failure's own advice: its details' remediation, else the advice of the plan in its
        // details. The plan of the playback that was running speaks only when it says it cannot
        // play, since the server's poll carries advice even in a plan that plays.
        var remediation = objectValue(details, "remediation")
        if (!hasObjectData(remediation)) {
            var running = playerController.planSummary || ({})
            var plans = [objectValue(details, "plan_summary"), objectValue(details, "planSummary")]
            if (running.playable === false || mapValue(objectValue(running, "feasibility"), "action") === "reject") {
                plans.push(running)
            }
            for (var a = 0; a < plans.length && !hasObjectData(remediation); a++) {
                remediation = objectValue(plans[a], "feasibility_remediation")
            }
        }
        var ended = "The server ended this playback."
        // In the player, what reads as signed out (or as an "invalid session") is the playback
        // the server no longer holds, not the sign-in: the person is still signed in.
        function readsSignedOut(text) {
            return /invalid session/i.test(text) || Plain.signedOut(text)
                    || /sign-?in (has )?expired|sign in again/i.test(text)
        }
        // The server's advice goes through the same check as its message.
        var userMessage = String(firstMapValue(remediation, ["user_message", "userMessage"]) || "").trim()
        if (userMessage !== "" && readsSignedOut(userMessage)) {
            return ended
        }
        if (readableSentence(userMessage)) {
            return userMessage
        }
        // The server answered when the failure carries its status or its code, or when there is
        // no structured failure at all: every /play failure keeps at least its endpoint, so a
        // failure without one is what the server reported through its poll.
        var status = Number(mapValue(err, "status"))
        var answered = !hasObjectData(err) || (isFinite(status) && status > 0) || mapValue(err, "code").trim() !== ""
        var message = mapValue(err, "message").trim()
        var sessionError = String(playerController.sessionError || "").trim()
        var said = [message, sessionError]
        for (var s = 0; s < said.length; s++) {
            if (said[s] === "") {
                continue
            }
            // The C++'s own words for a failure with no text of its own say nothing about it.
            if (/^(playback|request) failed\.?$/i.test(said[s])) {
                continue
            }
            if (/invalid session/i.test(said[s])) {
                return ended
            }
            // "Did not answer" only when no answer came: no status, no code, and a text that is
            // not the server's own (its code before a colon, or a whole sentence of its). A wait
            // that ran out on the server's side came with the server's answer.
            if (Plain.noAnswer(said[s])) {
                var serversOwn = /^[A-Za-z0-9]+(_[A-Za-z0-9]+)+\s*:/.test(said[s])
                        || (readableSentence(said[s]) && /[.!?]$/.test(said[s]))
                if (!answered && !serversOwn) {
                    return "The server did not answer."
                }
                if (Plain.serverError(said[s])) {
                    return "Something went wrong on the server."
                }
                if (readsSignedOut(said[s])) {
                    return ended
                }
                // Words that read as no answer ("Connection refused") are the main line only as a
                // whole sentence of the server's; else the general sentence below says it.
                if (serversOwn && readableSentence(said[s])) {
                    return said[s]
                }
                continue
            }
            // The app's own words for a message it knows (no server address, not allowed…) come
            // before the message as it is.
            var plain = Plain.reason(said[s])
            if (plain === "You are signed out.") {
                return ended
            }
            if (plain !== "" && plain.indexOf("The server said:") !== 0) {
                return plain
            }
            if (readsSignedOut(said[s])) {
                return ended
            }
            if (readableSentence(said[s])) {
                return said[s]
            }
        }
        var codes = [mapValue(err, "code"), mapValue(details, "error_taxonomy"), mapValue(details, "errorTaxonomy")]
        for (var i = 0; i < codes.length; i++) {
            var code = codes[i].trim().toLowerCase()
            if (code !== "" && codeSentences[code] !== undefined) {
                return codeSentences[code]
            }
        }
        // Past the start (the same test as "Try again from …"), the film did not fail to start.
        if (retryFromWords(playerController.position) !== "") {
            return "Something went wrong while playing this."
        }
        return "Something went wrong while starting this."
    }

    // The next episode's title from a given map (a plain copy the core kept, or the logic's own
    // upNext), or from playerController.upNext when none is given. "" when it has none: the
    // card's own heading already says "Next episode".
    function nextTitle(next) {
        var source = next === undefined ? (playerController.upNext || ({})) : (next || ({}))
        return String(firstMapValue(source, ["title", "name"]) || "")
    }

    // The next episode's numbers as this look writes them (glasshouse/EpisodeNames.qml):
    // "S2 · E5", "Special · E2" for a season numbered 0, and "E25" for an episode with no number
    // in its season, which goes by its running number. "" when there are no numbers.
    function nextLine(next) {
        var source = next === undefined ? (playerController.upNext || ({})) : (next || ({}))
        var season = firstMapValue(source, ["season_number", "seasonNumber"])
        var episode = Number(firstMapValue(source, ["episode_number", "episodeNumber"])) || 0
        var absolute = Number(firstMapValue(source, ["absolute_episode_number", "absoluteEpisodeNumber"])) || 0
        if (episode > 0) {
            if (season === "" || !isFinite(Number(season))) {
                return "E" + episode
            }
            return (Number(season) > 0 ? "S" + Number(season) : "Special") + " · E" + episode
        }
        return absolute > 0 ? "E" + absolute : ""
    }

    // The next-episode card's status, from the same fields upNextStatusText reads. "" while the
    // card is not offered. Called with no arguments it reads playerController. Given a next
    // episode (the copy the core kept at the end of a film), it reads only what it is given: the
    // card is shown, and a missing countdown or pause is none, as after the end there is neither.
    function nextWords(next, preferences, promptVisible, countdown, paused) {
        var given = next !== undefined
        var shown = given ? promptVisible !== false : playerController.upNextPromptVisible
        if (!shown) {
            return ""
        }
        var remaining = Number(given ? (countdown === undefined || countdown === null ? -1 : countdown)
                                     : playerController.upNextCountdownRemaining)
        var held = given ? paused === true : playerController.paused
        if (remaining >= 0) {
            // The countdown does not run while the film is paused; its number would stand still.
            if (held) {
                return "Paused"
            }
            return "Plays in " + remaining + (remaining === 1 ? " second" : " seconds")
        }
        next = given ? (next || ({})) : (playerController.upNext || ({}))
        var autoplay = next.autoplay || ({})
        var blockReason = String(autoplay.block_reason || autoplay.blockReason || "")
        if (blockReason === "max_consecutive_reached") {
            var most = Number(firstMapValue(autoplay, ["max_consecutive", "maxConsecutive"]))
            if (most > 0) {
                return "Stopped after " + most + (most === 1 ? " episode" : " episodes") + " in a row"
            }
            return "Autoplay stopped"
        }
        if (blockReason === "max_elapsed_reached") {
            var minutes = Number(firstMapValue(autoplay, ["max_elapsed_minutes", "maxElapsedMinutes"]))
            if (minutes > 0 && minutes % 60 === 0) {
                var hours = minutes / 60
                return "Stopped after " + hours + (hours === 1 ? " hour" : " hours")
            }
            if (minutes > 0) {
                return "Stopped after " + minutes + (minutes === 1 ? " minute" : " minutes")
            }
            return "Autoplay stopped"
        }
        // A limit of none means autoplay never starts: to a person that is autoplay being off.
        if (blockReason === "disabled" || blockReason === "max_consecutive_zero" || blockReason === "max_elapsed_zero") {
            return "Autoplay is off"
        }
        var prefs = given ? (preferences || ({})) : (playerController.playbackPreferences || ({}))
        if (prefs.autoplay_enabled === false || prefs.autoplayEnabled === false) {
            return "Autoplay is off"
        }
        return "Autoplay is paused"
    }

    // The skip button's words in sentence case: "Skip Intro" from the C++ reads "Skip intro".
    function skipWords() {
        var label = String(playerController.activeSkipLabel || "").trim()
        if (label === "") {
            return ""
        }
        return label.charAt(0).toUpperCase() + label.substring(1).toLowerCase()
    }

    // One row of "Technical details", left out when it has nothing to say.
    function addTechnicalRow(rows, label, value, code, group) {
        var plainValue = String(value === undefined || value === null ? "" : value).trim()
        var serverWord = String(code === undefined || code === null ? "" : code).trim()
        if (plainValue === "" && serverWord === "") {
            return
        }
        rows.push({ label: label, value: plainValue, code: serverWord, group: group })
    }

    // The rows of "Technical details": a plain label first; `value` holds the plain words (or a
    // word of the C++'s own, such as "Original" or "Stream 1"), `code` the server's own word.
    // Every line the classic player wrote over the picture is here, and, while the classic notice
    // would have shown, everything it held. Rows after a failure carry the group "What went wrong".
    // `kept`, when given, is the next episode the core kept at the end of a film (nextAtEnd):
    // the logic's own is emptied then, so the reason it is next is read from the copy.
    function technicalRows(kept) {
        var rows = []
        var next = playerController.upNext || ({})
        if (!hasObjectData(next) && kept !== undefined && kept !== null) {
            next = kept
        }
        addTechnicalRow(rows, "How it plays", playbackDiagnosticsText(),
                        joinParts([String(playerController.mode || ""), String(playerController.delivery || "")]), "")
        addTechnicalRow(rows, "Picture quality", playerController.qualityLabel, "", "")
        addTechnicalRow(rows, "Audio the server planned", playerController.selectedAudioTrack, "", "")
        addTechnicalRow(rows, "Subtitles the server planned", playerController.selectedSubtitleTrack, "", "")
        addTechnicalRow(rows, "File", "", playerController.mediaFileId, "")
        addTechnicalRow(rows, "Why the server chose this", "", playerController.decisionReason, "")
        addTechnicalRow(rows, "Why this episode is next", "", firstMapValue(next, ["reason"]), "")
        addTechnicalRow(rows, "Server's work", "", diagnosticJobState(), "")
        addTechnicalRow(rows, "Playback state", "", playerController.sessionState, "")
        if (sessionMessage !== "") {
            var summary = structuredErrorSummary()
            var said = String(playerController.sessionError || "")
            var message = mapValue(playerController.lastStructuredError || ({}), "message")
            addTechnicalRow(rows, "The server's answer", "", summary, failureGroup)
            if (said !== message) {
                addTechnicalRow(rows, "What the server said", "", said, failureGroup)
            }
            addTechnicalRow(rows, "Advice for the server's owner", "", remediationDetailsText(), failureGroup)
            addTechnicalRow(rows, "The server's checks", "", feasibilityDiagnosticsText(), failureGroup)
            addTechnicalRow(rows, "Server log", "", playerController.ffmpegLogTail, failureGroup)
        }
        return rows
    }

    // "Technical details" as one text, for "Copy": a line for each row ("Label: words"), a row
    // of several lines under its label, and the name of a group before its rows. `kept` is
    // passed on to technicalRows.
    function technicalText(kept) {
        var rows = technicalRows(kept)
        var out = []
        var group = ""
        for (var i = 0; i < rows.length; i++) {
            if (rows[i].group !== group) {
                group = rows[i].group
                if (group !== "") {
                    out.push("")
                    out.push(group)
                }
            }
            var words = joinParts([rows[i].value, rows[i].code])
            out.push(words.indexOf("\n") >= 0 ? (rows[i].label + ":\n" + words) : (rows[i].label + ": " + words))
        }
        return out.join("\n")
    }
}
