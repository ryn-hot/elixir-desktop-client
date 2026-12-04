import QtQuick
import QtQuick.Controls
import QtTest
import Elixir 1.0
import "../../src/qml/glasshouse" as Glasshouse
import "../../src/qml/glasshouse/settings" as Settings
import "support" as Support

// The parts of the rebuilt Settings screen that say what the server's hardware can do, the two
// Live TV rows, and the graphics card check under Advanced, with their real store, on a stand-in
// client. What they ask for and when, that nothing made up is shown before the server answers,
// that a press sends once and the switch waits for the server, "Saved" or what went wrong beside
// the right row, who sees which row, and that the two Live TV rows open Live TV set-up and ask
// for the state of Live TV's protection when the classic screen asked for it.
TestCase {
    id: testCase
    name: "GlasshouseSettingsAbilitiesParts"
    when: windowShown

    Support.SettingsClient {
        id: apiClient
        function answerGraphics(message) { return answer(message, ticketOf("refreshPlaybackHardwareStatus")) }
        function answerAnime(message) { return answer(message, ticketOf("fetchAnimeInferenceSettings")) }
    }
    Support.SettingsSession { id: sessionManager }
    Support.SettingsDiscovery { id: serverDiscovery }
    Support.SettingsOnline { id: controlPlaneClient }

    // A stand-in for the app's page stack: it notes what was pushed and makes nothing.
    QtObject {
        id: stack
        property var pushed: []
        function push(url, properties) {
            var all = pushed.slice()
            all.push({ url: String(url), properties: properties })
            pushed = all
        }
    }

    Window {
        id: testWindow
        width: 1280; height: 900
        visible: true
        Item { id: host; anchors.fill: parent }
    }

    // Stands in for Live TV set-up: it keeps what it was handed and the groups it was asked to show.
    Component {
        id: setUpStandIn
        Item {
            objectName: "liveSetupStandIn"
            property var stackView
            property string group
            property var keeper
            property var shown: []
            function showGroup(g) { var all = shown.slice(); all.push(g); shown = all }
        }
    }

    Component {
        id: serverGroup
        Settings.SettingsPane {
            groupId: "server"
            Settings.ServerAbilitiesPart {}
            Settings.ServerLivePart {}
        }
    }
    Component { id: advancedGroup; Settings.SettingsPane { groupId: "advanced"; Settings.AdvancedGraphicsPart {} } }
    Component { id: emptyGroup; Settings.SettingsPane {} }
    Component {
        id: pageComponent
        Settings.SettingsPage {
            anchors.fill: parent
            open: "server"
            liveSetupSource: setUpStandIn
            groupSources: ({
                "library": emptyGroup, "playback": emptyGroup, "privacy": emptyGroup, "sources": emptyGroup,
                "people": emptyGroup, "server": serverGroup, "advanced": advancedGroup
            })
        }
    }
    // The same page as the app's own stack holds it: sized by the stack, not anchored.
    Component {
        id: stackedPageComponent
        Settings.SettingsPage {
            open: "server"
            liveSetupSource: setUpStandIn
            groupSources: ({
                "library": emptyGroup, "playback": emptyGroup, "privacy": emptyGroup, "sources": emptyGroup,
                "people": emptyGroup, "server": serverGroup, "advanced": advancedGroup
            })
        }
    }
    Component { id: realStack; StackView { anchors.fill: parent } }
    // Something of the window outside the Settings page that can hold the keyboard.
    Component { id: outsider; Item { width: 20; height: 20 } }
    Component { id: lonePart; Settings.ServerLivePart {} }

    // ---- the server's answers, in their real shapes (stand-in fixtures S13 and S01) ----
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
    function readiness(records, apis) {
        return {
            enabled: true, warmed: true, host_fingerprint: "sha256:standin-host-living-room-server",
            candidates: [
                { id: "macos_videotoolbox", api: "video_toolbox", applicable: false, reason: "os_not_applicable", gpu_index: null },
                { id: "linux_nvidia_nvenc", api: "nvenc", applicable: true, reason: null, gpu_index: 1 },
                { id: "linux_intel_vaapi_qsv", api: "vaapi", applicable: true, reason: null, gpu_index: 0 }
            ],
            records: records === undefined ? [intelRecord(), nvidiaRecord()] : records,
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
    function tooSlow(change) {
        return anime(Object.assign({ state: "available_opt_in", performanceTier: "opt_in_required", activationReason: "opt_in_required" }, change || ({})))
    }

    function init() {
        apiClient.forget()
        apiClient.authToken = "token"
        apiClient.homeRole = "owner"
        apiClient.capabilities = ["settings_view", "settings_manage", "library_scan", "live_manage"]
        apiClient.playbackHardwareReadiness = ({})
        apiClient.playbackHardwareWarnings = []
        apiClient.animeInferenceSettings = ({})
        apiClient.liveEgressStatus = ({})
        apiClient.liveEgressLoading = false
        apiClient.egressReadsOut = 0
        stack.pushed = []
        sessionManager.reset()
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
    }
    function cleanup() {
        wait(0)                                              // let any "not sent" answer land first
    }

    // The page with a group open; unless `waiting`, the server's first answers are in.
    function makePage(open, waiting, said) {
        var page = createTemporaryObject(pageComponent, host, { open: open === undefined ? "server" : open, stackView: stack })
        verify(page !== null)
        apiClient.settleFacts()
        wait(0)                                              // the parts ask on the next turn
        if (waiting !== true) {
            var answers = said || ({})
            if (apiClient.ticketOf("refreshPlaybackHardwareStatus") !== 0) {
                apiClient.says({ playbackHardwareReadiness: answers.readiness || readiness(), playbackHardwareWarnings: answers.warnings || [nvidiaWarning()] })
                apiClient.answerGraphics()
            }
            if (apiClient.ticketOf("fetchAnimeInferenceSettings") !== 0) {
                apiClient.says({ animeInferenceSettings: answers.anime || anime() })
                apiClient.answerAnime()
            }
        }
        waitForRendering(page, 1000)
        return page
    }
    function child(item, name) {
        var found = findChild(item, name)
        verify(found !== null, "nothing called " + name)
        return found
    }
    function group(page, id) { return findChild(page, "settingsLoader:" + (id || "server")).item }
    function row(page, name, id) { return child(group(page, id), "setting:" + name) }
    function bring(page, name, id) {
        verify(group(page, id).reveal(name))
        waitForRendering(page, 1000)
    }
    function args(name) { return JSON.stringify(apiClient.last(name).args) }

    // ================= what the server can do =================

    function test_the_part_asks_when_shown_and_shows_nothing_made_up_meanwhile() {
        var page = makePage("server", true)
        compare(apiClient.sent("refreshPlaybackHardwareStatus"), 1)
        compare(args("refreshPlaybackHardwareStatus"), "[false]")
        compare(apiClient.sent("fetchAnimeInferenceSettings"), 1)
        verify(apiClient.ticketOf("refreshPlaybackHardwareStatus") !== 0)   // each in a ticket of its own
        verify(apiClient.ticketOf("refreshPlaybackHardwareStatus") !== apiClient.ticketOf("fetchAnimeInferenceSettings"))
        verify(!row(page, "server.graphics").visible)
        verify(!row(page, "server.anime").visible)
        verify(!row(page, "server.anime-anyway").visible)
        var graphicsNotice = child(group(page), "graphicsLoadNotice"), animeNotice = child(group(page), "animeLoadNotice")
        tryCompare(graphicsNotice, "shown", true)
        compare(child(graphicsNotice, "loadNoticeLoading").text, "Checking the server's graphics card…")
        compare(child(animeNotice, "loadNoticeLoading").text, "Checking smarter anime matching…")
        apiClient.says({ playbackHardwareReadiness: readiness(), playbackHardwareWarnings: [nvidiaWarning()] })
        apiClient.answerGraphics()
        verify(!graphicsNotice.visible)
        var graphics = row(page, "server.graphics")
        verify(graphics.visible)
        // a status that is a whole sentence goes under the row's words, before what to fix,
        // so it does not squeeze them; a word or two would sit beside the button
        verify(!child(graphics, "graphicsStatus").visible)
        compare(child(graphics, "rowDetail").text, "Ready, but one graphics card needs attention. Update the NVIDIA graphics driver on the server, then restart the Elixir server.")
        compare(graphics.detailTone, "attention")
        verify(!row(page, "server.anime").visible)          // the anime answer is not in yet
        verify(animeNotice.visible)
        apiClient.says({ animeInferenceSettings: anime() })
        apiClient.answerAnime()
        verify(!animeNotice.visible)
        var matching = row(page, "server.anime")
        verify(matching.visible)
        compare(child(matching, "animeStatus").text, "Not available on this server")
        compare(child(matching, "rowDetail").text, "Anime is still matched the usual way.")
        verify(!row(page, "server.anime-anyway").visible)   // not too slow, not on: nothing to switch
        compare(apiClient.sent("setAnimeInferenceSlowHardwareEnabled"), 0)   // showing changes nothing
    }

    function test_a_failed_first_check_says_so_and_can_be_tried_again() {
        var page = makePage("server", true)
        apiClient.answerGraphics("Connection refused")
        var notice = child(group(page), "graphicsLoadNotice")
        verify(notice.failed)
        compare(child(notice, "loadNoticeFailed").text, "Could not check the server's graphics card. The server did not answer.")
        verify(!row(page, "server.graphics").visible)
        apiClient.answerAnime("The server is busy")
        compare(child(child(group(page), "animeLoadNotice"), "loadNoticeFailed").text, "Could not check smarter anime matching. The server said: \u201CThe server is busy\u201D.")
        verify(!row(page, "server.anime").visible)
        waitForRendering(page, 1000)
        mouseClick(child(notice, "loadNoticeAgain"))
        compare(apiClient.sent("refreshPlaybackHardwareStatus"), 2)
        mouseClick(child(notice, "loadNoticeAgain"))         // busy: a second press asks for nothing
        compare(apiClient.sent("refreshPlaybackHardwareStatus"), 2)
        apiClient.says({ playbackHardwareReadiness: readiness(undefined, ["vaapi"]), playbackHardwareWarnings: [] })
        apiClient.answerGraphics()
        verify(!notice.visible)
        compare(child(row(page, "server.graphics"), "graphicsStatus").text, "Ready")
        verify(!child(row(page, "server.graphics"), "rowDetail").visible)   // nothing to fix
    }

    function test_check_again_asks_once_and_waits_for_the_answer() {
        var page = makePage()
        var graphics = row(page, "server.graphics")
        var button = child(graphics, "graphicsCheckAgain")
        bring(page, "server.graphics")
        var outside = apiClient.outsideTickets               // the Live TV block's own load, as today
        mouseClick(button)
        compare(apiClient.sent("refreshPlaybackHardwareStatus"), 2)
        compare(args("refreshPlaybackHardwareStatus"), "[false]")
        compare(apiClient.outsideTickets, outside)           // the check is in a ticket of its own
        verify(button.busy)
        compare(button.text, "Checking…")
        mouseClick(button)
        compare(apiClient.sent("refreshPlaybackHardwareStatus"), 2)   // a second press sends nothing
        compare(child(graphics, "graphicsStatus").text, "Ready, but one graphics card needs attention")
        apiClient.says({ playbackHardwareReadiness: readiness([intelRecord()]), playbackHardwareWarnings: [] })
        apiClient.answerGraphics()
        compare(child(graphics, "graphicsStatus").text, "Ready")
        compare(child(graphics, "graphicsStatus").tone, "good")
        verify(button.done)                                  // the button shows it worked itself
        verify(!button.busy)
        verify(!child(graphics, "rowSaved").visible)
        // a failure is said beside the row, and can be tried again
        waitForRendering(page, 1000)
        tryCompare(button, "done", false)
        mouseClick(button)
        apiClient.answerGraphics("No")
        verify(child(graphics, "rowProblem").visible)
        compare(child(graphics, "rowProblemText").text, "Could not check. The server said: \u201CNo\u201D.")
        compare(child(graphics, "graphicsStatus").text, "Ready")   // what the server said before stays
        verify(!child(row(page, "server.anime"), "rowProblem").visible)
        waitForRendering(page, 1000)
        mouseClick(child(graphics, "rowTryAgain"))
        compare(apiClient.sent("refreshPlaybackHardwareStatus"), 4)
        apiClient.answerGraphics()
        verify(!child(graphics, "rowProblem").visible)
    }

    function test_a_slow_check_says_it_is_still_going_and_stays_busy() {
        var page = makePage()
        var graphics = row(page, "server.graphics")
        graphics.ask.patience = 60
        bring(page, "server.graphics")
        mouseClick(child(graphics, "graphicsCheckAgain"))
        tryCompare(graphics.ask, "waiting", true)
        verify(child(graphics, "rowWaiting").visible)
        compare(child(graphics, "rowWaiting").text, "The server is still checking its graphics card.")
        verify(child(graphics, "graphicsCheckAgain").busy)
        apiClient.answerGraphics()
        verify(!child(graphics, "rowWaiting").visible)
    }

    function test_check_again_keeps_one_width_while_it_checks() {
        var page = makePage()
        var button = child(row(page, "server.graphics"), "graphicsCheckAgain")
        bring(page, "server.graphics")
        verify(button.steadyWidth > 0)                       // sized for its longest words
        var before = button.width
        mouseClick(button)
        compare(button.text, "Checking…")
        compare(button.width, before)                        // the row does not shift as the words change
        apiClient.answerGraphics()
        compare(button.width, before)
    }

    function test_anime_is_not_checked_again_while_advanced_is_open() {
        var page = makePage("server", false, { anime: anime({ state: "probing", performanceTier: "pending" }) })
        compare(child(row(page, "server.anime"), "animeStatus").text, "Getting ready…")
        page.abilities.recheckEvery = 500
        page.openGroup("advanced")
        verify(!page.abilities.active)
        var asked = apiClient.sent("fetchAnimeInferenceSettings")
        wait(800)
        compare(apiClient.sent("fetchAnimeInferenceSettings"), asked)   // not shown here: never asked
        page.openGroup("server")
        verify(page.abilities.active)
        tryVerify(function() { return apiClient.sent("fetchAnimeInferenceSettings") > asked }, 2000)
    }

    function test_every_graphics_state_has_its_words() {
        var page = makePage("server", false, { readiness: disabledReadiness(), warnings: [] })
        var graphics = row(page, "server.graphics")
        compare(child(graphics, "graphicsStatus").text, "Off on this server")
        compare(child(graphics, "graphicsStatus").tone, "quiet")
        compare(child(graphics, "rowDetail").text, "It is turned off in the server's settings. Playback still works; the server's processor does the work.")
        compare(graphics.detailTone, "")
        apiClient.says({ playbackHardwareReadiness: Object.assign(readiness([]), { warmed: false }), playbackHardwareWarnings: [] })
        compare(child(graphics, "graphicsStatus").text, "Still being checked")
        apiClient.says({ playbackHardwareReadiness: readiness([]), playbackHardwareWarnings: [] })
        compare(child(graphics, "graphicsStatus").text, "Not tested yet")
        compare(graphics.detailTone, "attention")
        compare(child(graphics, "rowDetail").text, "The server tests its graphics card when it starts. Restart the Elixir server to test it now.")
        apiClient.says({ playbackHardwareReadiness: readiness([nvidiaRecord()], []), playbackHardwareWarnings: [nvidiaWarning()] })
        compare(child(graphics, "graphicsStatus").text, "Not in use: the graphics card needs attention")
    }

    function test_anime_matching_states_and_the_check_while_getting_ready() {
        var page = makePage("server", false, { anime: anime({ state: "downloading", performanceTier: "pending" }) })
        var matching = row(page, "server.anime")
        compare(child(matching, "animeStatus").text, "Getting ready…")
        compare(child(matching, "animeStatus").tone, "busy")
        compare(child(matching, "rowDetail").text, "Downloading what it needs. This can take a while.")
        verify(findChild(matching, "graphicsCheckAgain") === null)   // no button: it checks by itself
        compare(apiClient.sent("fetchAnimeInferenceSettings"), 1)
        page.abilities.recheckEvery = 500
        tryVerify(function() { return apiClient.sent("fetchAnimeInferenceSettings") === 2 }, 3000)
        verify(matching.visible)                             // shown while it asks again
        apiClient.says({ animeInferenceSettings: anime({ state: "ready", performanceTier: "default_enabled", automaticEnabled: true, effectiveEnabled: true }) })
        apiClient.answerAnime()
        compare(child(matching, "animeStatus").text, "On")
        compare(child(matching, "animeStatus").tone, "good")
        verify(!child(matching, "rowDetail").visible)
        wait(700)
        compare(apiClient.sent("fetchAnimeInferenceSettings"), 2)   // settled: no more checks
        apiClient.says({ animeInferenceSettings: tooSlow() })
        compare(child(matching, "animeStatus").text, "Off: this server is too slow")
        apiClient.says({ animeInferenceSettings: anime({ state: "deterministic_only", performanceTier: "default_enabled", playbackPriorityActive: true }) })
        compare(child(matching, "animeStatus").text, "Paused while videos play")
    }

    function test_no_checks_while_the_page_is_hidden() {
        var page = makePage("server", false, { anime: anime({ state: "probing", performanceTier: "pending" }) })
        page.abilities.recheckEvery = 500
        page.visible = false
        wait(800)
        compare(apiClient.sent("fetchAnimeInferenceSettings"), 1)
        compare(apiClient.sent("refreshPlaybackHardwareStatus"), 1)
        page.visible = true                                  // back in sight: each asks again, once
        wait(0)
        compare(apiClient.sent("refreshPlaybackHardwareStatus"), 2)
        compare(apiClient.sent("fetchAnimeInferenceSettings"), 2)
        verify(row(page, "server.graphics").visible)
        verify(row(page, "server.anime").visible)
        // a refresh that fails takes nothing away
        apiClient.answerGraphics("The server did not answer")
        verify(row(page, "server.graphics").visible)
        verify(!child(group(page), "graphicsLoadNotice").visible)
    }

    function test_use_it_anyway_waits_for_the_server_and_asks_nothing_first() {
        var page = makePage("server", false, { anime: tooSlow() })
        var anyway = row(page, "server.anime-anyway")
        verify(anyway.visible)
        var toggle = child(anyway, "animeAnywaySwitch")
        verify(!toggle.checked)
        compare(child(anyway, "rowDetail").text, serverWarning)   // the server's own warning under it
        bring(page, "server.anime-anyway")
        var outside = apiClient.outsideTickets
        mouseClick(toggle)
        verify(!page.sheet.visible)                          // no question first
        compare(apiClient.sent("setAnimeInferenceSlowHardwareEnabled"), 1)
        compare(args("setAnimeInferenceSlowHardwareEnabled"), "[true]")
        compare(apiClient.outsideTickets, outside)
        verify(!toggle.checked)                              // not flipped by the click
        verify(toggle.busy)
        mouseClick(toggle)
        compare(apiClient.sent("setAnimeInferenceSlowHardwareEnabled"), 1)
        apiClient.says({ animeInferenceSettings: tooSlow({ state: "bootstrapping", slowHardwareEnabled: true }) })
        apiClient.answer()
        verify(toggle.checked)
        verify(child(anyway, "rowSaved").visible)
        compare(child(row(page, "server.anime"), "animeStatus").text, "Getting ready…")
        verify(!child(row(page, "server.anime"), "rowSaved").visible)   // "Saved" only beside the switch
        // and off again
        tryCompare(child(anyway, "rowSaved"), "visible", false, 4000)
        mouseClick(toggle)
        compare(args("setAnimeInferenceSlowHardwareEnabled"), "[false]")
        apiClient.says({ animeInferenceSettings: tooSlow() })
        apiClient.answer()
        verify(!toggle.checked)
        verify(anyway.visible)                               // too slow: still there to turn on
    }

    function test_use_it_anyway_says_when_the_server_did_not_change_it_or_failed() {
        var page = makePage("server", false, { anime: tooSlow() })
        var anyway = row(page, "server.anime-anyway")
        var toggle = child(anyway, "animeAnywaySwitch")
        bring(page, "server.anime-anyway")
        mouseClick(toggle)
        apiClient.says({ animeInferenceSettings: tooSlow() })   // a good answer, but still off
        apiClient.answer()
        verify(!toggle.checked)
        compare(child(anyway, "rowProblemText").text, "The server did not change it.")
        verify(!child(anyway, "rowSaved").visible)
        waitForRendering(page, 1000)
        mouseClick(child(anyway, "rowTryAgain"))
        compare(apiClient.sent("setAnimeInferenceSlowHardwareEnabled"), 2)
        compare(args("setAnimeInferenceSlowHardwareEnabled"), "[true]")
        apiClient.answer("principal lacks the required capability")
        compare(child(anyway, "rowProblemText").text, "Could not save. You are not allowed to do this.")
        verify(!toggle.checked)
    }

    function test_use_it_anyway_shows_when_on_and_says_when_it_makes_no_difference() {
        var page = makePage("server", false, { anime: anime({ slowHardwareEnabled: true }) })
        var anyway = row(page, "server.anime-anyway")
        verify(anyway.visible)                               // on: whoever turned it on can turn it off
        verify(child(anyway, "animeAnywaySwitch").checked)
        compare(child(anyway, "rowDetail").text, serverWarning + " This server has nothing to run it on, so this changes nothing for now.")
        var slow = row(page, "server.anime-anyway")
        apiClient.says({ animeInferenceSettings: anime({ slowHardwareWarning: "" , performanceTier: "opt_in_required", state: "available_opt_in" }) })
        compare(child(slow, "rowDetail").text, "Better anime matches, but downloads can take much longer and the server works harder.")
    }

    function test_a_patient_switch_says_it_is_still_going() {
        var page = makePage("server", false, { anime: tooSlow() })
        var anyway = row(page, "server.anime-anyway")
        anyway.ask.patience = 60
        bring(page, "server.anime-anyway")
        mouseClick(child(anyway, "animeAnywaySwitch"))
        tryCompare(anyway.ask, "waiting", true)
        compare(child(anyway, "rowWaiting").text, "The server is still switching it. This can take a while.")
        verify(child(anyway, "animeAnywaySwitch").busy)
        apiClient.says({ animeInferenceSettings: tooSlow({ slowHardwareEnabled: true }) })
        apiClient.answer()
        verify(child(anyway, "animeAnywaySwitch").checked)
    }

    // ================= Live TV =================

    function test_set_up_live_tv_opens_live_tv_set_up() {
        var page = makePage()
        var setup = row(page, "server.live-setup")
        verify(setup.pressable)                              // the whole row is the button
        compare(findChild(setup, "liveSetupOpen"), null)
        compare(setup.help, "Where Live TV comes from, who can watch it and who is watching.")
        verify(child(setup, "rowChevron").visible)
        verify(!child(setup, "rowStatus").visible)
        bring(page, "server.live-setup")
        mouseClick(setup)
        compare(stack.pushed.length, 1)
        compare(stack.pushed[0].url, String(setUpStandIn))
        var given = stack.pushed[0].properties
        verify(given.stackView === stack)                    // no frame here: the page pushes it itself
        compare(given.group, "")
        verify(given.keeper === page.liveSetupKeeper)        // the Settings page's own keeper
        // by the keyboard too, once for each press
        setup.forceActiveFocus()
        verify(child(setup, "rowRing").visible)
        keyClick(Qt.Key_Return)
        compare(stack.pushed.length, 2)
        keyClick(Qt.Key_Space)
        compare(stack.pushed.length, 3)
    }

    function test_protect_live_tv_asks_the_keeper_as_the_block_was_loaded_and_opens_its_group() {
        var page = makePage()
        var keeper = page.liveSetupKeeper
        compare(apiClient.sent("fetchLiveEgressStatus"), 1)  // when the classic screen asked for it
        var protect = row(page, "server.live-protect")
        verify(protect.visible)
        verify(protect.pressable)
        compare(protect.help, "Whether this server fetches Live TV through the VPN.")
        compare(findChild(protect, "keptLoader"), null)      // no classic block any more
        compare(findChild(protect, "liveProtectFrame"), null)
        verify(keeper.reading)
        compare(child(protect, "rowStatus").text, "Checking…")
        compare(protect.statusTone, "busy")
        apiClient.egressAnswer(apiClient.egressStatus("prefer_protected"))
        compare(child(protect, "rowStatus").text, "Use the VPN when it works")
        compare(protect.statusTone, "good")
        verify(child(protect, "rowChevron").visible)
        page.visible = false
        compare(apiClient.sent("fetchLiveEgressStatus"), 1)
        page.visible = true
        wait(0)
        compare(apiClient.sent("fetchLiveEgressStatus"), 2)
        // leaving for another group and coming back asks again, once
        page.openGroup("advanced")
        page.openGroup("server")
        wait(0)
        compare(apiClient.sent("fetchLiveEgressStatus"), 3)
        // and as today, when the session changes
        apiClient.answerAnime()
        var anime = apiClient.sent("fetchAnimeInferenceSettings")
        apiClient.sessionStateChanged()
        compare(apiClient.sent("fetchLiveEgressStatus"), 4)
        compare(apiClient.sent("fetchAnimeInferenceSettings"), anime + 1)   // the anime state again, too
        // a stronger rule saved for everyone wins over the server's own default
        apiClient.egressAnswer(apiClient.egressStatus("off", "require_protected"))
        compare(child(protect, "rowStatus").text, "Always use the VPN")
        // and a weaker one does not: the server's own default stands
        apiClient.egressAnswer(apiClient.egressStatus("prefer_protected", "off"))
        compare(child(protect, "rowStatus").text, "Use the VPN when it works")
        compare(protect.statusTone, "good")
        apiClient.egressAnswer(apiClient.egressStatus("off"))
        compare(child(protect, "rowStatus").text, "Off")
        compare(protect.statusTone, "quiet")
        // a rule for everyone that needs the VPN while the server says it is not ready needs you
        var notReady = apiClient.egressStatus("require_protected")
        notReady.ready = false
        apiClient.egressAnswer(notReady)
        compare(child(protect, "rowStatus").text, "Always use the VPN")
        compare(protect.statusTone, "attention")
        compare(child(protect, "rowStatus").tone, "attention")
        notReady = apiClient.egressStatus("off")
        notReady.ready = false
        apiClient.egressAnswer(notReady)
        compare(child(protect, "rowStatus").text, "Off")
        compare(protect.statusTone, "quiet", "Off needs no VPN")
        // a press opens Live TV set-up at its protection
        bring(page, "server.live-protect")
        mouseClick(protect)
        compare(stack.pushed.length, 1)
        compare(stack.pushed[0].properties.group, "protect")
        verify(stack.pushed[0].properties.keeper === keeper)
    }

    function test_signing_in_again_loads_everything_again() {
        var page = makePage()
        compare(apiClient.sent("refreshPlaybackHardwareStatus"), 1)
        apiClient.authToken = ""
        apiClient.authToken = "token2"
        compare(apiClient.sent("refreshPlaybackHardwareStatus"), 2)
        compare(apiClient.sent("fetchAnimeInferenceSettings"), 2)
        compare(apiClient.sent("fetchLiveEgressStatus"), 2)
    }

    function test_the_live_tv_part_holds_no_classic_file() {
        var part = createTemporaryObject(lonePart, testCase)
        verify(part !== null)
        compare(part.liveSetupSource, undefined)
        compare(part.liveBlockSource, undefined)
        compare(findChild(part, "liveProtectFrame"), null)
        compare(findChild(part, "liveSetupOpen"), null)
        compare(apiClient.sent("fetchLiveEgressStatus"), 0)  // not in a pane: never in sight, asks nothing
    }

    function test_live_switched_off_reads_as_on_live_tv() {
        var page = makePage()
        var setup = row(page, "server.live-setup")
        var protect = row(page, "server.live-protect")
        // the keeper's first read is answered; the next is refused as a server with Live TV
        // switched off refuses it, and the client keeps its old answer
        apiClient.egressAnswer(apiClient.egressStatus("off"))
        compare(child(protect, "rowStatus").text, "Off")
        apiClient.sessionStateChanged()                      // the part reads again
        compare(apiClient.sent("fetchLiveEgressStatus"), 2)
        apiClient.egressFail()
        wait(0)
        verify(page.liveSetupKeeper.liveOff)
        compare(setup.help, "Live TV is switched off on this server. It is switched on in the server's own settings, not from the app.")
        verify(setup.pressable)                              // it still opens set-up, which says the same
        compare(protect.help, "Live TV is switched off on this server.")
        verify(!protect.pressable)                           // it opens nothing
        verify(!child(protect, "rowChevron").visible)
        verify(!child(protect, "rowStatus").visible)
        verify(!protect.activeFocusOnTab)
        bring(page, "server.live-protect")
        mouseClick(protect)
        compare(stack.pushed.length, 0)
        // Live TV switched on again: the next read answers what the client already holds, so the
        // client tells no change; the read that ended well says Live TV is on again
        var told = 0
        apiClient.liveEgressChanged.connect(function() { told += 1 })
        apiClient.sessionStateChanged()
        compare(apiClient.sent("fetchLiveEgressStatus"), 3)
        apiClient.egressAnswer(apiClient.egressStatus("off"))
        wait(0)
        compare(told, 0)
        verify(!page.liveSetupKeeper.liveOff)
        compare(setup.help, "Where Live TV comes from, who can watch it and who is watching.")
        compare(protect.help, "Whether this server fetches Live TV through the VPN.")
        verify(protect.pressable)
        compare(child(protect, "rowStatus").text, "Off")
        // to anyone but the owner, the first sentence alone
        page.liveSetupKeeper.liveFound(true)
        apiClient.homeRole = "admin"
        apiClient.sessionStateChanged()
        compare(setup.help, "Live TV is switched off on this server.")
        verify(!protect.visible)
    }

    // "Protect Live TV" can hold the keyboard while its read is out and stop being pressable when
    // the answer says Live TV is switched off: the Settings page takes the keyboard, with no
    // control ringed, as after Back. A row that stays pressable keeps it.
    function test_protect_that_stops_being_pressable_hands_the_keyboard_to_the_page() {
        var page = makePage()
        var protect = row(page, "server.live-protect")
        verify(page.liveSetupKeeper.reading)
        verify(protect.pressable)
        bring(page, "server.live-protect")
        protect.forceActiveFocus(Qt.TabFocusReason)
        verify(protect.activeFocus)
        verify(child(protect, "rowRing").visible)
        apiClient.egressAnswer(apiClient.egressStatus("off"))
        wait(0)
        verify(protect.activeFocus, "a row that stays pressable keeps the keyboard")
        apiClient.sessionStateChanged()                      // the part reads again
        apiClient.egressFail()
        wait(0)
        verify(!protect.pressable)
        tryVerify(function() { return testWindow.activeFocusItem === page }, 1000, "the Settings page holds the keyboard itself")
        verify(!protect.activeFocus)
        verify(!child(protect, "rowRing").visible)
        // Live TV switched off while something else holds the keyboard: it stays there
        apiClient.sessionStateChanged()
        apiClient.egressAnswer(apiClient.egressStatus("off"))
        wait(0)
        verify(protect.pressable)
        var setup = row(page, "server.live-setup")
        setup.forceActiveFocus(Qt.TabFocusReason)
        apiClient.sessionStateChanged()
        apiClient.egressFail()
        wait(0)
        verify(!protect.pressable)
        verify(setup.activeFocus, "only the row that held it hands it on")
    }

    function test_back_from_live_tv_set_up_gives_the_settings_page_the_keyboard_only_when_nobody_holds_it() {
        var view = createTemporaryObject(realStack, host)
        verify(view !== null)
        var page = view.push(stackedPageComponent, { stackView: view }, StackView.Immediate)
        verify(page !== null)
        apiClient.settleFacts()
        wait(0)
        apiClient.says({ playbackHardwareReadiness: readiness(), playbackHardwareWarnings: [nvidiaWarning()] })
        apiClient.answerGraphics()
        apiClient.says({ animeInferenceSettings: anime() })
        apiClient.answerAnime()
        waitForRendering(page, 1000)
        var setup = row(page, "server.live-setup")
        bring(page, "server.live-setup")
        mouseClick(setup)
        tryCompare(view, "busy", false)
        compare(view.depth, 2)
        var standIn = view.currentItem
        compare(standIn.objectName, "liveSetupStandIn")
        compare(standIn.group, "")
        compare(standIn.shown, [""])                         // shown at the group asked
        verify(standIn.keeper === page.liveSetupKeeper)
        // Back with the keyboard on nothing: the Settings page takes it, no control ringed
        testWindow.contentItem.forceActiveFocus()
        view.pop(StackView.Immediate)
        compare(view.depth, 1)
        tryVerify(function() { return testWindow.activeFocusItem === page }, 1000, "the Settings page holds the keyboard itself")
        verify(!setup.activeFocus)
        // Back with the keyboard on the stack: the same
        page.openLiveSetup("protect")
        tryCompare(view, "busy", false)
        compare(view.currentItem.shown, ["protect"])
        view.forceActiveFocus()
        view.pop(StackView.Immediate)
        tryVerify(function() { return testWindow.activeFocusItem === page }, 1000)
        // Back while something outside the page holds the keyboard: it stays there
        var other = createTemporaryObject(outsider, host)
        page.openLiveSetup("")
        tryCompare(view, "busy", false)
        other.forceActiveFocus()
        verify(other.activeFocus)
        view.pop(StackView.Immediate)
        wait(50)
        verify(other.activeFocus)
        verify(!page.activeFocus)
    }

    // ================= who sees what =================

    function test_an_admin_who_is_not_the_owner_sees_set_up_and_not_protect() {
        apiClient.homeRole = "admin"
        var page = makePage()
        verify(row(page, "server.graphics").visible)
        verify(row(page, "server.anime").visible)
        verify(row(page, "server.live-setup").visible)
        verify(!row(page, "server.live-protect").visible)
        compare(apiClient.sent("fetchLiveEgressStatus"), 0)
    }

    function test_a_person_with_only_the_right_for_secrets_sees_set_up_and_nothing_is_asked() {
        apiClient.homeRole = "admin"
        apiClient.capabilities = ["settings_view", "secrets_manage"]
        var page = makePage("server", true)
        compare(page.opened, "server")
        verify(row(page, "server.live-setup").visible)       // Live TV set-up's security keys are theirs
        verify(!row(page, "server.live-protect").visible)
        verify(child(group(page), "section:live-tv").visible)
        wait(50)
        compare(apiClient.sent("fetchLiveEgressStatus"), 0)
    }

    function test_an_owner_without_live_tv_rights_sees_no_live_tv() {
        apiClient.capabilities = ["settings_view", "settings_manage", "library_scan"]
        var page = makePage()
        verify(row(page, "server.graphics").visible)
        verify(!row(page, "server.live-setup").visible)
        verify(!row(page, "server.live-protect").visible)
        verify(!child(group(page), "section:live-tv").visible)
        compare(apiClient.sent("fetchLiveEgressStatus"), 0)
    }

    function test_a_viewer_who_may_manage_live_tv_sees_only_its_set_up() {
        apiClient.homeRole = "member"
        apiClient.capabilities = ["settings_view", "live_manage"]
        var page = makePage("server", true)
        compare(page.opened, "server")
        verify(row(page, "server.live-setup").visible)
        verify(!row(page, "server.graphics").visible)
        verify(!row(page, "server.anime").visible)
        verify(!row(page, "server.anime-anyway").visible)
        verify(!row(page, "server.live-protect").visible)
        verify(!child(group(page), "section:what-this-server-can-do").visible)
        verify(!child(group(page), "graphicsLoadNotice").visible)
        wait(300)
        compare(apiClient.sent("refreshPlaybackHardwareStatus"), 0)   // nothing asked for rows they cannot see
        compare(apiClient.sent("fetchAnimeInferenceSettings"), 0)
        compare(apiClient.sent("fetchLiveEgressStatus"), 0)
        verify(!child(group(page), "graphicsLoadNotice").visible)
    }

    function test_a_viewer_sees_none_of_these_and_nothing_is_asked() {
        apiClient.homeRole = "member"
        apiClient.capabilities = ["settings_view"]
        var page = makePage("advanced", true)
        compare(apiClient.sent("refreshPlaybackHardwareStatus"), 0)
        compare(apiClient.sent("fetchAnimeInferenceSettings"), 0)
        compare(apiClient.sent("fetchLiveEgressStatus"), 0)
        var advanced = findChild(page, "settingsLoader:advanced").item
        if (advanced !== null) {
            verify(!child(advanced, "setting:advanced.graphics-check").visible)
        }
        var server = findChild(page, "settingsLoader:server").item
        if (server !== null) {
            verify(!child(server, "setting:server.graphics").visible)
        }
    }

    function test_a_refused_anime_read_shows_nothing_for_it() {
        var page = makePage("server", true)
        apiClient.says({ playbackHardwareReadiness: readiness(), playbackHardwareWarnings: [] })
        apiClient.answerGraphics()
        apiClient.answerAnime("principal lacks the required capability")
        verify(!row(page, "server.anime").visible)
        verify(!row(page, "server.anime-anyway").visible)
        verify(!child(group(page), "animeLoadNotice").visible)   // a refusal is not a failure to show
        verify(row(page, "server.graphics").visible)
    }

    // ================= the graphics card check =================

    function test_the_check_lists_each_chip_problems_first() {
        var page = makePage("advanced")
        compare(apiClient.sent("refreshPlaybackHardwareStatus"), 1)
        compare(apiClient.sent("fetchAnimeInferenceSettings"), 0)   // this part shows no anime
        var check = row(page, "advanced.graphics-check", "advanced")
        verify(check.visible)
        verify(check.stacked)
        var nvidia = child(check, "chip:6d2a9f47-1c8e-5b30-a4d6-2e7b9c1f0a83")
        var intel = child(check, "chip:0b6e2f1c-3a49-5d87-9c12-7e4f8a0d6b35")
        verify(nvidia.y < intel.y)                           // the one that needs attention comes first
        verify(nvidia.first)
        verify(!intel.first)
        compare(nvidia.title, "NVIDIA GeForce GTX 1050")
        // what to do first; how and when it was tested in the small grey line, "Tested" once
        compare(nvidia.detail, "Update the NVIDIA graphics driver on the server, then restart the Elixir server.")
        compare(nvidia.fine, "Tested with NVIDIA's video engine on 17 Nov 2026 · Driver 470.256.02")
        compare(child(nvidia, "subRowFine").text, nvidia.fine)
        verify(child(nvidia, "subRowFine").visible)
        var result = child(nvidia, "chipResult:6d2a9f47-1c8e-5b30-a4d6-2e7b9c1f0a83")
        compare(result.text, "Needs a newer driver")
        compare(result.tone, "attention")
        compare(intel.title, "Intel UHD Graphics 770")
        compare(intel.detail, "")                            // works: nothing to do
        compare(intel.fine, "Tested with the Linux video interface on 17 Nov 2026 · Driver 24.1.0")
        compare(child(intel, "chipResult:0b6e2f1c-3a49-5d87-9c12-7e4f8a0d6b35").text, "Working")
        verify(!child(check, "chipsEmpty").visible)
        // a later answer updates the lines in place
        var old = intelRecord()
        old.stale = true
        apiClient.says({ playbackHardwareReadiness: readiness([nvidiaRecord(), old]), playbackHardwareWarnings: [nvidiaWarning()] })
        verify(child(check, "chip:0b6e2f1c-3a49-5d87-9c12-7e4f8a0d6b35") === intel)
        compare(intel.detail, "This result may be out of date.")
        compare(intel.fine, "Tested with the Linux video interface on 17 Nov 2026 · Driver 24.1.0")
    }

    function test_the_check_loads_when_the_rights_arrive_while_it_is_open() {
        apiClient.capabilities = ["settings_view", "library_scan"]
        var page = makePage("advanced", true)
        compare(page.opened, "advanced")
        verify(!row(page, "advanced.graphics-check", "advanced").allowed)
        wait(50)
        compare(apiClient.sent("refreshPlaybackHardwareStatus"), 0)   // not theirs to see: nothing asked
        apiClient.capabilities = ["settings_view", "settings_manage", "library_scan", "live_manage"]
        tryCompare(row(page, "advanced.graphics-check", "advanced"), "allowed", true)
        compare(apiClient.sent("refreshPlaybackHardwareStatus"), 1)
        compare(apiClient.sent("fetchAnimeInferenceSettings"), 0)   // this part shows no anime
        apiClient.says({ playbackHardwareReadiness: readiness(), playbackHardwareWarnings: [nvidiaWarning()] })
        apiClient.answerGraphics()
        verify(row(page, "advanced.graphics-check", "advanced").visible)
    }

    function test_this_server_asks_for_the_graphics_card_when_the_rights_arrive_while_it_is_open() {
        apiClient.capabilities = ["settings_view", "library_scan"]
        var page = makePage("server", true)
        compare(page.opened, "server")
        var graphics = row(page, "server.graphics")
        verify(!graphics.allowed)
        wait(50)
        compare(apiClient.sent("refreshPlaybackHardwareStatus"), 0)   // not theirs to see: nothing asked
        apiClient.capabilities = ["settings_view", "settings_manage", "library_scan", "live_manage"]
        tryCompare(graphics, "allowed", true)
        compare(apiClient.sent("refreshPlaybackHardwareStatus"), 1)
        apiClient.says({ playbackHardwareReadiness: readiness(), playbackHardwareWarnings: [nvidiaWarning()] })
        apiClient.answerGraphics()
        verify(graphics.visible)
        compare(child(graphics, "graphicsStatus").text, "Ready, but one graphics card needs attention")
    }

    function test_the_check_says_when_there_is_nothing_to_list() {
        var page = makePage("advanced", true)
        var notice = child(group(page, "advanced"), "chipsLoadNotice")
        verify(notice.loading)
        tryCompare(notice, "shown", true)                    // said after a moment
        verify(!row(page, "advanced.graphics-check", "advanced").visible)
        apiClient.says({ playbackHardwareReadiness: disabledReadiness(), playbackHardwareWarnings: [] })
        apiClient.answerGraphics()
        var check = row(page, "advanced.graphics-check", "advanced")
        verify(check.visible)
        verify(!notice.visible)
        compare(child(check, "chipsEmpty").text, "Nothing was tested: it is turned off in the server's settings.")
        verify(child(check, "chipsEmpty").visible)
        compare(findChild(check, "chip:6d2a9f47-1c8e-5b30-a4d6-2e7b9c1f0a83"), null)
    }

    function test_a_failed_check_list_says_so_and_can_be_tried_again() {
        var page = makePage("advanced", true)
        apiClient.answerGraphics("Connection refused")
        var notice = child(group(page, "advanced"), "chipsLoadNotice")
        compare(child(notice, "loadNoticeFailed").text, "Could not check the server's graphics card. The server did not answer.")
        waitForRendering(page, 1000)
        mouseClick(child(notice, "loadNoticeAgain"))
        compare(apiClient.sent("refreshPlaybackHardwareStatus"), 2)
    }

    // ================= the words =================

    function test_the_rows_carry_the_words_of_the_index() {
        var page = makePage("server", false, { anime: tooSlow() })
        var wanted = { "what-this-server-can-do": ["server.graphics", "server.anime", "server.anime-anyway"], "live-tv": ["server.live-setup", "server.live-protect"] }
        var sections = page.index.group("server").sections
        var seen = 0
        for (var s = 0; s < sections.length; ++s) {
            var names = wanted[sections[s].id]
            if (names === undefined) {
                continue
            }
            seen += 1
            compare(sections[s].rows, names)                 // every row the index lists for these sections is built
            verify(child(group(page), "section:" + sections[s].id).visible)
            for (var i = 0; i < names.length; ++i) {
                var one = row(page, names[i])
                verify(one.visible, names[i] + " is shown")
                compare(one.title, page.index.row(names[i]).title)
                compare(one.help, page.index.row(names[i]).help)
                compare(child(one, "rowTitle").text, page.index.row(names[i]).title)
            }
        }
        compare(seen, 2)
        page.openGroup("advanced")
        var advancedSections = page.index.group("advanced").sections
        for (var a = 0; a < advancedSections.length; ++a) {
            if (advancedSections[a].id === "graphics-card") {
                compare(advancedSections[a].rows, ["advanced.graphics-check"])
            }
        }
        tryVerify(function() { return row(page, "advanced.graphics-check", "advanced").visible })
        var check = row(page, "advanced.graphics-check", "advanced")
        compare(check.title, page.index.row("advanced.graphics-check").title)
        compare(check.help, page.index.row("advanced.graphics-check").help)
    }
}
