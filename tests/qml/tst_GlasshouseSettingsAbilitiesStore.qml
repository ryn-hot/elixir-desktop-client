import QtQuick
import QtTest
import Elixir 1.0
import "../../src/qml/glasshouse/settings" as Settings
import "support" as Support

// The store behind "What this server can do": the graphics card and smarter anime matching, on
// a stand-in client. What it asks for and when, one request at a time, nothing when signed out;
// the words it has for every state the server can report; that the switch sends exactly what the
// server takes; and that a failed first load and a failed later refresh are told apart.
TestCase {
    id: testCase
    name: "GlasshouseSettingsAbilitiesStore"
    when: windowShown

    Support.TicketClient {
        id: apiClient
        property var playbackHardwareReadiness: ({})
        property var playbackHardwareWarnings: []
        property var animeInferenceSettings: ({})          // its change signal is animeInferenceSettingsChanged, as on the real client
        signal playbackHardwareChanged()
        function refreshPlaybackHardwareStatus(diagnostics) { note("refreshPlaybackHardwareStatus", [diagnostics]) }
        function fetchAnimeInferenceSettings() { note("fetchAnimeInferenceSettings", []) }
        function setAnimeInferenceSlowHardwareEnabled(enabled) { note("setAnimeInferenceSlowHardwareEnabled", [enabled]) }
        // The server's answers: its state as it now is, then the ticket's own answer.
        function hardwareSays(readiness, warnings) {
            playbackHardwareReadiness = readiness
            playbackHardwareWarnings = warnings || []
            playbackHardwareChanged()
            return answer()
        }
        function animeSays(settings) {
            animeInferenceSettings = settings
            return answer()
        }
    }

    Component { id: storeComponent; Settings.AbilitiesStore {} }

    // ---- shapes as the server sends them: the hardware, and the anime inference ----
    function nvidiaRecord() {
        return {
            id: "6d2a9f47-1c8e-5b30-a4d6-2e7b9c1f0a83", accelerator_id: "linux_nvidia_nvenc", api: "nvenc",
            status: "driver_runtime_incompatible", status_reason: "startup_probe_failed:driver_runtime_incompatible",
            user_message_code: "nvidia_driver_update_required", gpu_vendor: "nvidia", gpu_model: "NVIDIA GeForce GTX 1050",
            gpu_driver_version: "470.256.02", capabilities: {}, probe_report: {}, stale: false,
            last_checked_at: "2026-11-17T07:30:44.937502+00:00"
        }
    }
    function intelRecord() {
        return {
            id: "0b6e2f1c-3a49-5d87-9c12-7e4f8a0d6b35", accelerator_id: "linux_intel_vaapi_qsv", api: "vaapi",
            status: "available", status_reason: "startup_probe_passed", user_message_code: "hardware_acceleration_available",
            gpu_vendor: "intel", gpu_model: "Intel UHD Graphics 770", gpu_driver_version: "24.1.0",
            capabilities: {}, probe_report: {}, stale: false, last_checked_at: "2026-11-17T07:30:41.208114+00:00"
        }
    }
    function candidates() {
        return [
            { id: "macos_videotoolbox", api: "video_toolbox", applicable: false, reason: "os_not_applicable", gpu_index: null },
            { id: "linux_nvidia_nvenc", api: "nvenc", applicable: true, reason: null, gpu_index: 1 },
            { id: "linux_intel_vaapi_qsv", api: "vaapi", applicable: true, reason: null, gpu_index: 0 }
        ]
    }
    function readiness(records, apis) {
        return {
            enabled: true, warmed: true, host_fingerprint: "sha256:standin-host-living-room-server",
            candidates: candidates(), records: records === undefined ? [nvidiaRecord(), intelRecord()] : records,
            capabilities: { platform: "linux-x86_64", available_apis: apis === undefined ? ["vaapi"] : apis }
        }
    }
    function disabledReadiness() {
        return {
            enabled: false, warmed: false, host_fingerprint: null, candidates: [], records: [],
            capabilities: { platform: "linux-x86_64", ffmpeg_version: null, available_apis: [] }
        }
    }
    function nvidiaWarning() {
        return {
            accelerator_id: "linux_nvidia_nvenc", api: "nvenc", status: "driver_runtime_incompatible",
            user_message_code: "nvidia_driver_update_required", status_reason: "startup_probe_failed:driver_runtime_incompatible"
        }
    }
    readonly property string serverWarning: "Local anime AI did not meet the default speed target. Enabling it can greatly increase acquisition times and will use additional CPU, memory, or GPU resources."
    function anime(change) {
        return Object.assign({
            state: "deterministic_only", deterministicFallbackAvailable: true, performanceTier: "unavailable",
            automaticEnabled: false, slowHardwareEnabled: false, effectiveEnabled: false,
            measuredWarmLatencyMs: null, estimatedSecondsPerThousandCandidates: null, estimatedCandidatesPerSecond: null,
            defaultTargetSecondsPerThousandCandidates: 900, activationReason: "no_qualified_runtime_available",
            slowHardwareWarning: serverWarning, bundleVersion: null, modelId: null, backend: null,
            workerState: "inactive", playbackPriorityActive: false, resourceSuspended: false, lastError: null,
            updatedAt: "2026-11-17T07:31:40Z"
        }, change || ({}))
    }

    function init() {
        apiClient.forget()
        apiClient.authToken = "token"
        apiClient.capabilities = ["settings_view", "settings_manage", "library_scan", "live_manage"]
        apiClient.playbackHardwareReadiness = ({})
        apiClient.playbackHardwareWarnings = []
        apiClient.animeInferenceSettings = ({})
    }
    function cleanup() {
        // let any "not sent" answer of a test land before the next one forgets the calls
        wait(0)
    }

    function makeStore() {
        var store = createTemporaryObject(storeComponent, testCase)
        verify(store !== null)
        return store
    }
    function graphicsStore(said, warnings) {
        var store = makeStore()
        store.loadGraphics()
        apiClient.hardwareSays(said, warnings)
        verify(store.graphicsLoaded)
        return store
    }
    function animeStore(said) {
        var store = makeStore()
        store.loadAnime()
        apiClient.animeSays(said)
        verify(store.animeLoaded)
        return store
    }

    // ================= asking =================

    function test_nothing_is_asked_until_told() {
        var store = makeStore()
        wait(20)
        compare(apiClient.calls.length, 0)
        verify(!store.graphicsLoading)
        verify(!store.animeLoading)
        compare(store.graphicsStatus, "")
        compare(store.animeStatus, "")
    }

    function test_each_load_asks_only_for_its_own_part() {
        var store = makeStore()
        store.loadGraphics()
        compare(apiClient.sent("refreshPlaybackHardwareStatus"), 1)
        compare(JSON.stringify(apiClient.last("refreshPlaybackHardwareStatus").args), JSON.stringify([false]))
        compare(apiClient.sent("fetchAnimeInferenceSettings"), 0)
        verify(store.graphicsLoading)
        verify(!store.animeLoading)
        store.loadAnime()
        compare(apiClient.sent("fetchAnimeInferenceSettings"), 1)
        compare(apiClient.sent("refreshPlaybackHardwareStatus"), 1)
        compare(apiClient.outsideTickets, 0)               // both are inside their own tickets
        verify(apiClient.ticketOf("refreshPlaybackHardwareStatus") !== apiClient.ticketOf("fetchAnimeInferenceSettings"))
    }

    function test_one_request_of_a_kind_at_a_time() {
        var store = makeStore()
        store.loadGraphics()
        store.loadGraphics()
        store.loadAnime()
        store.loadAnime()
        compare(apiClient.sent("refreshPlaybackHardwareStatus"), 1)
        compare(apiClient.sent("fetchAnimeInferenceSettings"), 1)
        apiClient.hardwareSays(readiness(), [nvidiaWarning()])
        store.loadGraphics()                               // the answer is in: it may ask again
        compare(apiClient.sent("refreshPlaybackHardwareStatus"), 2)
        compare(apiClient.sent("fetchAnimeInferenceSettings"), 1)
    }

    function test_nothing_is_asked_when_signed_out() {
        apiClient.authToken = ""
        var store = makeStore()
        store.loadGraphics()
        store.loadAnime()
        compare(apiClient.calls.length, 0)
        verify(!store.graphicsLoading)
        verify(!store.animeLoading)
    }

    function test_anime_is_not_asked_for_by_someone_the_server_would_refuse() {
        apiClient.capabilities = ["settings_view", "library_scan"]
        var store = makeStore()
        verify(!store.mayAsk)
        store.loadAnime()
        compare(apiClient.sent("fetchAnimeInferenceSettings"), 0)
        store.loadGraphics()                               // the graphics card is anyone's to see
        compare(apiClient.sent("refreshPlaybackHardwareStatus"), 1)
    }

    function test_a_refusal_is_quiet() {
        var store = makeStore()
        store.loadAnime()
        apiClient.answer("principal lacks the required capability")
        verify(store.animeRefused)
        verify(!store.animeFailed)
        compare(store.animeFailure, "")
        verify(!store.animeLoaded)
        verify(!store.animeLoading)
        compare(store.animeStatus, "")
        verify(!store.anywayShown)
    }

    // ================= first load against a later refresh =================

    function test_a_failed_first_load_says_so_and_a_later_one_clears_it() {
        var store = makeStore()
        store.loadGraphics()
        verify(store.graphicsLoading)
        apiClient.answer("The server did not answer")
        verify(store.graphicsFailed)
        verify(!store.graphicsLoaded)
        verify(!store.graphicsLoading)
        compare(store.graphicsFailure, "The server did not answer")
        compare(store.graphicsStatus, "")                  // no made-up status in its place
        store.loadGraphics()
        verify(store.graphicsLoading)
        apiClient.hardwareSays(readiness([intelRecord()]), [])
        verify(store.graphicsLoaded)
        verify(!store.graphicsFailed)
        compare(store.graphicsFailure, "")
        compare(store.graphicsStatus, "Ready")
    }

    function test_a_failed_later_refresh_changes_nothing() {
        var store = graphicsStore(readiness([intelRecord()]), [])
        store.loadGraphics()
        verify(!store.graphicsLoading)                     // loading is only before the first answer
        apiClient.answer("The server did not answer")
        verify(store.graphicsLoaded)
        verify(!store.graphicsFailed)
        compare(store.graphicsFailure, "")
        compare(store.graphicsStatus, "Ready")
        compare(store.chipCount, 1)

        var other = animeStore(anime())
        other.loadAnime()
        apiClient.answer("The server did not answer")
        verify(other.animeLoaded)
        verify(!other.animeFailed)
        compare(other.animeStatus, "Not available on this server")
    }

    // The app's requests have no time limit of their own. A first look the server never answers
    // is let go and said to have failed, so "Try again" can be sent; a late answer to it is not
    // taken for the answer to the next one.
    function test_a_first_graphics_load_that_never_answers_fails_and_can_be_sent_again() {
        var store = makeStore()
        store.loadLimit = 50
        store.loadGraphics()
        var late = apiClient.ticketOf("refreshPlaybackHardwareStatus")
        verify(store.graphicsLoading)
        tryVerify(function() { return store.graphicsFailed }, 2000)
        verify(!store.graphicsLoading)
        compare(store.graphicsFailure, "The request timed out.")   // the part says "The server did not answer."
        compare(store.graphicsStatus, "")
        store.loadLimit = 60000
        store.loadGraphics()
        compare(apiClient.sent("refreshPlaybackHardwareStatus"), 2)
        verify(store.graphicsLoading)
        apiClient.answer("The server did not answer", late)          // the first, late: not the new look's answer
        verify(store.graphicsLoading)
        apiClient.hardwareSays(readiness([intelRecord()]), [])
        verify(store.graphicsLoaded)
        verify(!store.graphicsFailed)
        compare(store.graphicsStatus, "Ready")
    }

    function test_a_later_graphics_look_that_never_answers_changes_nothing() {
        var store = graphicsStore(readiness([intelRecord()]), [])
        store.loadLimit = 50
        store.loadGraphics()
        verify(store.graphicsTicket !== 0)
        tryCompare(store, "graphicsTicket", 0, 2000)
        verify(store.graphicsLoaded)
        verify(!store.graphicsFailed)
        compare(store.graphicsStatus, "Ready")
        store.loadGraphics()
        compare(apiClient.sent("refreshPlaybackHardwareStatus"), 3)  // the next look can be sent
    }

    function test_a_first_anime_load_that_never_answers_fails_and_can_be_sent_again() {
        var store = makeStore()
        store.loadLimit = 50
        store.loadAnime()
        verify(store.animeLoading)
        tryVerify(function() { return store.animeFailed }, 2000)
        verify(!store.animeLoading)
        verify(!store.animeRefused)
        compare(store.animeFailure, "The request timed out.")
        compare(store.animeStatus, "")
        store.loadAnime()
        compare(apiClient.sent("fetchAnimeInferenceSettings"), 2)
    }

    function test_a_failed_first_anime_load_says_so() {
        var store = makeStore()
        store.loadAnime()
        verify(store.animeLoading)
        apiClient.answer("Internal server error")
        verify(store.animeFailed)
        verify(!store.animeRefused)
        compare(store.animeFailure, "Internal server error")
        compare(store.animeStatus, "")
    }

    function test_a_load_cut_short_by_signing_out_reports_nothing() {
        var store = makeStore()
        store.loadGraphics()
        var ticket = apiClient.ticketOf("refreshPlaybackHardwareStatus")
        apiClient.waiting = []
        apiClient.requestFinished(ticket, false, { ticket: ticket, ok: false, requests: 1, failed: 0, failures: [], cancelled: true, notSent: false })
        verify(!store.graphicsFailed)
        verify(!store.graphicsLoading)
    }

    // ================= graphics card words =================

    function test_ready_with_a_chip_that_needs_a_newer_driver() {
        var store = graphicsStore(readiness(), [nvidiaWarning()])
        compare(store.graphicsStatus, "Ready, but one graphics card needs attention")
        compare(store.graphicsFix, "Update the NVIDIA graphics driver on the server, then restart the Elixir server.")
        compare(store.graphicsTone, "attention")
    }

    function test_two_chips_that_need_attention() {
        var second = Object.assign(nvidiaWarning(), { accelerator_id: "linux_amd_vaapi", api: "vaapi", user_message_code: "amd_driver_update_required" })
        var store = graphicsStore(readiness(), [nvidiaWarning(), second])
        compare(store.graphicsStatus, "Ready, but 2 graphics cards need attention")
    }

    function test_ready_and_nothing_to_fix() {
        var store = graphicsStore(readiness([intelRecord()]), [])
        compare(store.graphicsStatus, "Ready")
        compare(store.graphicsFix, "")
        compare(store.graphicsTone, "good")
        compare(store.chipsEmptyWords, "")
    }

    function test_not_in_use_because_the_only_chip_needs_attention() {
        var store = graphicsStore(readiness([nvidiaRecord()], []), [nvidiaWarning()])
        compare(store.graphicsStatus, "Not in use: the graphics card needs attention")
        compare(store.graphicsFix, "Update the NVIDIA graphics driver on the server, then restart the Elixir server.")
        compare(store.graphicsTone, "attention")
    }

    function test_not_in_use_with_nothing_to_fix() {
        var notHere = Object.assign(intelRecord(), { status: "not_applicable", user_message_code: "hardware_acceleration_not_applicable" })
        var store = graphicsStore(readiness([notHere], []), [])
        compare(store.graphicsStatus, "Not in use")
        compare(store.graphicsFix, "None of the server's graphics cards can help with video. Playback still works; the server's processor does the work.")
        compare(store.graphicsTone, "quiet")
    }

    function test_turned_off_on_the_server() {
        var store = graphicsStore(disabledReadiness(), [])
        compare(store.graphicsStatus, "Off on this server")
        compare(store.graphicsFix, "It is turned off in the server's settings. Playback still works; the server's processor does the work.")
        compare(store.graphicsTone, "quiet")
        compare(store.chipCount, 0)
        compare(store.chipsEmptyWords, "Nothing was tested: it is turned off in the server's settings.")
    }

    function test_still_being_checked() {
        var said = readiness([], [])
        said.warmed = false
        var store = graphicsStore(said, [])
        compare(store.graphicsStatus, "Still being checked")
        compare(store.graphicsFix, "The server tests its graphics card when it starts. Until then, playback uses its processor.")
        compare(store.chipsEmptyWords, "The server has not tested any graphics card yet.")
    }

    function test_not_tested_yet_after_the_server_started() {
        var store = graphicsStore(readiness([], []), [])
        compare(store.graphicsStatus, "Not tested yet")
        compare(store.graphicsFix, "The server tests its graphics card when it starts. Restart the Elixir server to test it now.")
        compare(store.graphicsTone, "attention")
    }

    function test_no_graphics_card_it_can_use() {
        var said = readiness([], [])
        said.candidates = [{ id: "linux_amd_vaapi", api: "vaapi", applicable: false, reason: "gpu_vendor_not_present", gpu_index: null }]
        var store = graphicsStore(said, [])
        compare(store.graphicsStatus, "No graphics card it can use")
        compare(store.graphicsFix, "Playback still works; the server's processor does the work.")
        compare(store.chipsEmptyWords, "The server found no graphics card it can use for video.")
    }

    function test_the_status_follows_a_new_answer() {
        var store = graphicsStore(readiness(), [nvidiaWarning()])
        apiClient.playbackHardwareReadiness = readiness([intelRecord()])
        apiClient.playbackHardwareWarnings = []
        apiClient.playbackHardwareChanged()
        compare(store.graphicsStatus, "Ready")
        compare(store.chipCount, 1)
    }

    // ================= the chip list =================

    function test_each_chip_has_ready_words_problems_first() {
        var store = graphicsStore(readiness([intelRecord(), nvidiaRecord()]), [nvidiaWarning()])
        compare(store.chips.count, 2)
        var first = store.chips.get(0)
        compare(first.key, "6d2a9f47-1c8e-5b30-a4d6-2e7b9c1f0a83")
        compare(first.name, "NVIDIA GeForce GTX 1050")
        var day = Qt.formatDate(new Date("2026-11-17T07:30:44.937502+00:00"), "d MMM yyyy")
        compare(first.how, "Tested with NVIDIA's video engine on " + day)   // "Tested" said once
        compare(first.result, "Needs a newer driver")
        compare(first.tone, "attention")
        compare(first.advice, "Update the NVIDIA graphics driver on the server, then restart the Elixir server.")
        compare(first.driver, "Driver 470.256.02")
        compare(first.checked, day)
        verify(first.checked !== "")
        compare(first.old, false)
        var second = store.chips.get(1)
        compare(second.name, "Intel UHD Graphics 770")
        compare(second.how, "Tested with the Linux video interface on " + Qt.formatDate(new Date("2026-11-17T07:30:41.208114+00:00"), "d MMM yyyy"))
        compare(second.result, "Working")
        compare(second.tone, "good")
        compare(second.advice, "")
    }

    function test_rows_on_screen_are_kept_across_a_refresh() {
        var store = graphicsStore(readiness(), [nvidiaWarning()])
        var removed = 0
        var reset = 0
        store.chips.rowsRemoved.connect(function() { removed += 1 })
        store.chips.modelReset.connect(function() { reset += 1 })
        var fixed = Object.assign(nvidiaRecord(), { status: "available", user_message_code: "hardware_acceleration_available" })
        store.loadGraphics()
        apiClient.hardwareSays(readiness([fixed, intelRecord()], ["nvenc", "vaapi"]), [])
        compare(removed, 0)
        compare(reset, 0)
        compare(store.chips.count, 2)
        compare(store.chips.get(store.chips.indexOfKey("6d2a9f47-1c8e-5b30-a4d6-2e7b9c1f0a83")).result, "Working")
    }

    function test_every_result_the_server_can_report_has_words() {
        var cases = [
            ["available", "", "Working", "good", ""],
            ["disabled_by_config", "hardware_acceleration_disabled", "Turned off", "quiet", "It is turned off in the server's settings."],
            ["not_applicable", "hardware_acceleration_not_applicable", "Not used here", "quiet", "Not used on this kind of computer."],
            ["driver_too_old", "hardware_driver_update_required", "Needs a newer driver", "attention", "Update the graphics driver on the server, then restart the Elixir server."],
            ["driver_runtime_incompatible", "amd_driver_update_required", "Needs a newer driver", "attention", "Update the AMD graphics driver on the server, then restart the Elixir server."],
            ["permission_denied", "linux_render_device_permission_denied", "Not allowed", "attention", "Elixir is not allowed to use this card. Give the account Elixir runs under access to the graphics card, then restart the Elixir server."],
            ["permission_denied", "hardware_device_permission_denied", "Not allowed", "attention", "Elixir is not allowed to use this card. Give the account Elixir runs under access to the graphics card, then restart the Elixir server."],
            ["ffmpeg_missing_support", "ffmpeg_hardware_support_missing", "Needs a look", "attention", "The server's video converter was built without support for this card."],
            ["unsupported_gpu", "hardware_acceleration_unsupported_gpu", "Cannot be used", "quiet", "This card cannot convert video in a way Elixir can use."],
            ["device_busy_or_session_limit", "hardware_device_busy", "Busy", "attention", "This card was busy, or already handling as many videos as it can."],
            ["probe_timeout", "hardware_probe_timeout", "Test took too long", "attention", "The test took too long. The server's processor is used until the next test."],
            ["probe_failed_unknown", "hardware_probe_failed", "Not working", "bad", "The test failed. The server's processor is used instead."],
            // a code this app does not know: the status decides
            ["permission_denied", "some_new_code", "Not allowed", "attention", "Elixir is not allowed to use this card. Give the account Elixir runs under access to the graphics card, then restart the Elixir server."],
            ["driver_runtime_incompatible", "", "Needs a newer driver", "attention", "Update the graphics driver on the server, then restart the Elixir server."],
            // neither is known
            ["some_new_status", "some_new_code", "Not working", "bad", "Elixir could not tell what went wrong with this card."]
        ]
        var records = []
        for (var i = 0; i < cases.length; ++i) {
            records.push(Object.assign(intelRecord(), { id: "chip-" + i, status: cases[i][0], user_message_code: cases[i][1] }))
        }
        var store = graphicsStore(readiness(records), [])
        compare(store.chips.count, cases.length)
        for (var j = 0; j < cases.length; ++j) {
            var row = store.chips.get(store.chips.indexOfKey("chip-" + j))
            compare(row.result, cases[j][2], "result for " + cases[j][0])
            compare(row.tone, cases[j][3], "tone for " + cases[j][0])
            compare(row.advice, cases[j][4], "advice for " + cases[j][0] + " / " + cases[j][1])
        }
    }

    function test_every_warning_code_becomes_the_fix() {
        var codes = {
            "nvidia_driver_update_required": "Update the NVIDIA graphics driver on the server, then restart the Elixir server.",
            "hardware_device_busy": "This card was busy, or already handling as many videos as it can.",
            "made_up_code": "Elixir could not tell what went wrong with this card."
        }
        var store = graphicsStore(readiness(), [nvidiaWarning()])
        for (var code in codes) {
            apiClient.playbackHardwareWarnings = [Object.assign(nvidiaWarning(), { user_message_code: code, status: "probe_failed_unknown" })]
            apiClient.playbackHardwareChanged()
            compare(store.graphicsFix, codes[code])
            verify(store.graphicsFix.indexOf("_") < 0)     // never a raw code
        }
    }

    function test_how_each_chip_was_tested_in_plain_words() {
        var apis = { nvenc: "NVIDIA's video engine", amf: "AMD's video engine", qsv: "Intel Quick Sync",
                     vaapi: "the Linux video interface", videotoolbox: "Apple's video engine", somethingelse: "another method" }
        var records = []
        for (var api in apis) {
            records.push(Object.assign(intelRecord(), { id: "api-" + api, api: api }))
        }
        var store = graphicsStore(readiness(records), [])
        for (var name in apis) {
            verify(store.chips.get(store.chips.indexOfKey("api-" + name)).how.indexOf("Tested with " + apis[name] + " on ") === 0)
        }
    }

    function test_a_chip_with_little_said_about_it() {
        var bare = { id: "bare-1", api: "amf", status: "available", stale: true }
        var vendorOnly = { id: "bare-2", api: "amf", status: "available", gpu_vendor: "amd" }
        var store = graphicsStore(readiness([bare, vendorOnly]), [])
        var first = store.chips.get(store.chips.indexOfKey("bare-1"))
        compare(first.name, "Unknown graphics card")
        compare(first.driver, "")
        compare(first.checked, "")
        compare(first.how, "Tested with AMD's video engine")   // no date given: none made up
        compare(first.old, true)
        compare(store.chips.get(store.chips.indexOfKey("bare-2")).name, "AMD graphics")
    }

    // ================= Check again =================

    function test_check_again_is_a_plain_sender_inside_the_rows_ticket() {
        var store = graphicsStore(readiness(), [nvidiaWarning()])
        apiClient.forget()
        var ticket = apiClient.beginRequestTicket()        // the row's Ask
        store.checkGraphics()
        apiClient.endRequestTicket(ticket)
        compare(apiClient.sent("refreshPlaybackHardwareStatus"), 1)
        compare(JSON.stringify(apiClient.last("refreshPlaybackHardwareStatus").args), JSON.stringify([false]))
        compare(apiClient.ticketOf("refreshPlaybackHardwareStatus"), ticket)
        verify(store.graphicsTicket === 0)                 // the store holds no ticket of its own for it
        apiClient.hardwareSays(readiness([intelRecord()]), [])
        compare(store.graphicsStatus, "Ready")
    }

    function test_check_again_after_a_failed_first_load_shows_the_answer() {
        var store = makeStore()
        store.loadGraphics()
        apiClient.answer("The server did not answer")
        verify(store.graphicsFailed)
        var ticket = apiClient.beginRequestTicket()
        store.checkGraphics()
        apiClient.endRequestTicket(ticket)
        apiClient.hardwareSays(readiness([intelRecord()]), [])
        verify(store.graphicsLoaded)
        verify(!store.graphicsFailed)
        compare(store.graphicsStatus, "Ready")
    }

    // ================= anime matching words =================

    function test_every_anime_state_has_words() {
        var cases = [
            [{ state: "active", performanceTier: "default_enabled", automaticEnabled: true, effectiveEnabled: true }, "On", "", "good", false],
            [{ state: "active", performanceTier: "opt_in_required", slowHardwareEnabled: true, effectiveEnabled: true }, "On", "On because you chose to use it on this slower server.", "good", false],
            [{ state: "bootstrapping", performanceTier: "pending" }, "Getting ready…", "Starting up.", "busy", true],
            [{ state: "downloading", performanceTier: "pending" }, "Getting ready…", "Downloading what it needs. This can take a while.", "busy", true],
            [{ state: "probing", performanceTier: "pending" }, "Getting ready…", "Testing how fast this server is.", "busy", true],
            [{ state: "inactive", performanceTier: "pending" }, "Getting ready…", "Testing how fast this server is.", "busy", true],
            [{ state: "shutting_down", performanceTier: "opt_in_required" }, "Turning off…", "", "busy", true],
            [{ state: "available_opt_in", performanceTier: "opt_in_required" }, "Off: this server is too slow", "Anime is still matched the usual way.", "quiet", false],
            [{ state: "deterministic_only", performanceTier: "opt_in_required" }, "Off: this server is too slow", "Anime is still matched the usual way.", "quiet", false],
            [{ state: "deterministic_only", performanceTier: "unavailable" }, "Not available on this server", "Anime is still matched the usual way.", "quiet", false],
            [{ state: "inactive", performanceTier: "default_enabled", playbackPriorityActive: true }, "Paused while videos play", "Anime is still matched the usual way.", "quiet", false],
            [{ state: "inactive", performanceTier: "default_enabled", resourceSuspended: true }, "Paused: the server is short of memory", "Anime is still matched the usual way.", "quiet", false],
            [{ state: "inactive", performanceTier: "default_enabled", lastError: "worker exited" }, "Not working right now", "Anime is still matched the usual way.", "attention", false],
            [{ state: "inactive", performanceTier: "opt_in_required", slowHardwareEnabled: true }, "Off", "Anime is still matched the usual way.", "quiet", false],
            [{ state: "something_new", performanceTier: "something_new" }, "Off", "Anime is still matched the usual way.", "quiet", false]
        ]
        var store = animeStore(anime())
        for (var i = 0; i < cases.length; ++i) {
            apiClient.animeInferenceSettings = anime(cases[i][0])
            compare(store.animeStatus, cases[i][1], "status for " + JSON.stringify(cases[i][0]))
            compare(store.animeDetail, cases[i][2], "detail for " + JSON.stringify(cases[i][0]))
            compare(store.animeTone, cases[i][3], "tone for " + JSON.stringify(cases[i][0]))
            compare(store.animeSettling, cases[i][4], "settling for " + JSON.stringify(cases[i][0]))
        }
    }

    // ================= Use it anyway =================

    function test_use_it_anyway_shows_only_when_too_slow_or_already_on() {
        var store = animeStore(anime())                     // not available, switch off (as the sample server answers)
        verify(!store.anywayShown)
        apiClient.animeInferenceSettings = anime({ state: "available_opt_in", performanceTier: "opt_in_required" })
        verify(store.anywayShown)
        verify(!store.anywayOn)
        compare(store.anywayWarning, serverWarning)         // the server's own warning
        compare(store.anywayNote, "")
        apiClient.animeInferenceSettings = anime({ slowHardwareEnabled: true })   // the slow-on fixture
        verify(store.anywayShown)                           // on: whoever turned it on can turn it off
        verify(store.anywayOn)
        compare(store.anywayNote, "This server has nothing to run it on, so this changes nothing for now.")
        apiClient.animeInferenceSettings = anime({ state: "active", performanceTier: "default_enabled", automaticEnabled: true, effectiveEnabled: true, slowHardwareEnabled: true })
        verify(store.anywayShown)
        compare(store.anywayNote, "This server is fast enough, so smarter anime matching is on either way.")
        apiClient.animeInferenceSettings = anime({ state: "active", performanceTier: "default_enabled", automaticEnabled: true, effectiveEnabled: true })
        verify(!store.anywayShown)
    }

    function test_use_it_anyway_has_plain_words_when_the_server_gives_none() {
        var store = animeStore(anime({ performanceTier: "opt_in_required", slowHardwareWarning: "" }))
        compare(store.anywayWarning, "Better anime matches, but downloads can take much longer and the server works harder.")
    }

    function test_the_switch_shows_what_the_server_says_and_nothing_else() {
        apiClient.animeInferenceSettings = anime({ performanceTier: "opt_in_required", slowHardwareEnabled: true })
        var store = makeStore()                             // a second visit: the server already has it on
        verify(store.anywayOn)
        verify(store.anywayShown)
        var ticket = apiClient.beginRequestTicket()
        store.setUseAnyway(false)
        apiClient.endRequestTicket(ticket)
        verify(store.anywayOn)                              // no pretending until the server answers
        apiClient.animeSays(anime({ performanceTier: "opt_in_required", slowHardwareEnabled: false }))
        verify(!store.anywayOn)
        verify(store.anywayShown)
    }

    function test_setting_use_it_anyway_sends_exactly_one_value() {
        var store = animeStore(anime({ state: "available_opt_in", performanceTier: "opt_in_required" }))
        apiClient.forget()
        var ticket = apiClient.beginRequestTicket()
        store.setUseAnyway(true)
        apiClient.endRequestTicket(ticket)
        compare(apiClient.sent("setAnimeInferenceSlowHardwareEnabled"), 1)
        compare(JSON.stringify(apiClient.last("setAnimeInferenceSlowHardwareEnabled").args), JSON.stringify([true]))
        compare(apiClient.ticketOf("setAnimeInferenceSlowHardwareEnabled"), ticket)
        compare(apiClient.calls.length, 1)                  // nothing else rides along
        verify(store.animeTicket === 0)
        apiClient.animeSays(anime({ state: "bootstrapping", performanceTier: "opt_in_required", slowHardwareEnabled: true }))
        compare(store.animeStatus, "Getting ready…")
        verify(store.anywayOn)
        store.setUseAnyway("yes")                           // anything but true is off
        compare(JSON.stringify(apiClient.last("setAnimeInferenceSlowHardwareEnabled").args), JSON.stringify([false]))
    }

    // ================= checking by itself =================

    function test_getting_ready_is_checked_again_only_while_active() {
        var store = animeStore(anime({ state: "downloading", performanceTier: "opt_in_required", slowHardwareEnabled: true }))
        store.recheckEvery = 500
        compare(apiClient.sent("fetchAnimeInferenceSettings"), 1)
        wait(800)
        compare(apiClient.sent("fetchAnimeInferenceSettings"), 1)   // not in sight: nothing
        store.active = true
        tryVerify(function() { return apiClient.sent("fetchAnimeInferenceSettings") === 2 }, 2000)
        wait(700)
        compare(apiClient.sent("fetchAnimeInferenceSettings"), 2)   // one at a time: the first is still out
        apiClient.animeSays(anime({ state: "probing", performanceTier: "opt_in_required", slowHardwareEnabled: true }))
        tryVerify(function() { return apiClient.sent("fetchAnimeInferenceSettings") === 3 }, 2000)
        apiClient.animeSays(anime({ state: "active", performanceTier: "opt_in_required", slowHardwareEnabled: true, effectiveEnabled: true }))
        compare(store.animeStatus, "On")
        verify(!store.animeSettling)
        wait(800)
        compare(apiClient.sent("fetchAnimeInferenceSettings"), 3)   // settled: no more
    }

    function test_nothing_is_checked_by_itself_once_out_of_sight() {
        var store = animeStore(anime({ state: "probing", performanceTier: "pending" }))
        store.recheckEvery = 500
        store.active = true
        tryVerify(function() { return apiClient.sent("fetchAnimeInferenceSettings") === 2 }, 2000)
        apiClient.animeSays(anime({ state: "downloading", performanceTier: "pending" }))
        verify(store.animeSettling)
        store.active = false
        wait(800)
        compare(apiClient.sent("fetchAnimeInferenceSettings"), 2)   // still getting ready, but not in sight
        // an answer to the switch that says it is getting ready starts nothing either
        apiClient.animeInferenceSettings = anime({ state: "bootstrapping", performanceTier: "opt_in_required", slowHardwareEnabled: true })
        verify(store.animeSettling)
        wait(800)
        compare(apiClient.sent("fetchAnimeInferenceSettings"), 2)
        store.active = true
        tryVerify(function() { return apiClient.sent("fetchAnimeInferenceSettings") === 3 }, 2000)
    }

    function test_each_result_word_has_one_tone() {
        var statuses = ["available", "disabled_by_config", "not_applicable", "driver_too_old", "driver_runtime_incompatible",
                        "permission_denied", "ffmpeg_missing_support", "unsupported_gpu", "device_busy_or_session_limit",
                        "probe_timeout", "probe_failed_unknown"]
        var store = graphicsStore(readiness(), [])
        var tones = {}
        for (var i = 0; i < statuses.length; ++i) {
            var said = store.resultWords(statuses[i])
            verify(tones[said.words] === undefined || tones[said.words] === said.tone, "two tones for " + said.words)
            tones[said.words] = said.tone
            verify(["Warning", "Look", "Not supported"].indexOf(said.words) < 0, "unsettled words: " + said.words)
        }
    }

    function test_a_settled_state_is_not_checked_again() {
        var store = animeStore(anime({ performanceTier: "opt_in_required" }))
        store.recheckEvery = 500
        store.active = true
        wait(800)
        compare(apiClient.sent("fetchAnimeInferenceSettings"), 1)
    }

    function test_checking_by_itself_stops_when_signed_out() {
        var store = animeStore(anime({ state: "probing", performanceTier: "pending" }))
        store.recheckEvery = 500
        apiClient.authToken = ""
        store.active = true
        wait(800)
        compare(apiClient.sent("fetchAnimeInferenceSettings"), 1)
    }

    function test_a_failed_check_by_itself_keeps_what_is_shown() {
        var store = animeStore(anime({ state: "probing", performanceTier: "pending" }))
        store.recheckEvery = 500
        store.active = true
        tryVerify(function() { return apiClient.sent("fetchAnimeInferenceSettings") === 2 }, 2000)
        store.active = false
        apiClient.answer("The server did not answer")
        verify(!store.animeFailed)
        compare(store.animeFailure, "")
        compare(store.animeStatus, "Getting ready…")
    }

    // A re-check the server never answers is let go, and the re-checks go on after it.
    function test_a_check_by_itself_that_never_answers_does_not_stop_the_next() {
        var store = animeStore(anime({ state: "probing", performanceTier: "pending" }))
        store.recheckEvery = 500
        store.loadLimit = 50
        store.active = true
        tryVerify(function() { return apiClient.sent("fetchAnimeInferenceSettings") === 2 }, 2000)
        tryCompare(store, "animeTicket", 0, 2000)
        verify(!store.animeFailed)                            // it had an answer: nothing changes
        compare(store.animeStatus, "Getting ready…")
        tryVerify(function() { return apiClient.sent("fetchAnimeInferenceSettings") === 3 }, 2000)
        store.loadLimit = 60000
        apiClient.animeSays(anime({ state: "active", performanceTier: "opt_in_required", slowHardwareEnabled: true, effectiveEnabled: true }))
        compare(store.animeStatus, "On")
        verify(!store.animeSettling)
        store.active = false
    }

    // ================= no codes on show =================

    function test_no_word_the_store_says_is_a_server_code() {
        var store = graphicsStore(readiness(), [nvidiaWarning()])
        apiClient.animeSays(anime())
        var said = [store.graphicsStatus, store.graphicsFix, store.animeStatus, store.animeDetail, store.chipsEmptyWords]
        var rows = store.chips.toList()
        for (var i = 0; i < rows.length; ++i) {
            said.push(rows[i].name, rows[i].how, rows[i].result, rows[i].advice)
        }
        for (var j = 0; j < said.length; ++j) {
            verify(!/_/.test(said[j]), "a code on show: " + said[j])
            verify(!/nvenc|vaapi|deterministic|inference|probe/i.test(said[j]), "jargon on show: " + said[j])
        }
    }
}
