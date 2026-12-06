import QtQuick
import QtQuick.Controls
import QtTest
import Elixir 1.0
import "../../src/qml/glasshouse" as Glasshouse
import "../../src/qml/glasshouse/settings" as Settings
import "support" as Support

// The Playback group of the rebuilt Settings screen, with its real store, on a stand-in client.
// What it asks the server for and when, that each change sends only what changed and sends it
// once, that a control waits for the server before it moves, and that "Saved" or what went wrong
// is said beside the row that was changed.
TestCase {
    id: testCase
    name: "GlasshouseSettingsPlayback"
    when: windowShown

    Support.SettingsClient {
        id: apiClient
        // The server's answer: its settings as they now are, then the ticket's own answer.
        function serverSays(change) {
            playbackInteractionPreferences = Object.assign({}, playbackInteractionPreferences, change || ({}))
            return answer()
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

    Component { id: emptyGroup; Settings.SettingsPane {} }
    Component {
        id: pageComponent
        Settings.SettingsPage {
            anchors.fill: parent
            open: "playback"
            groupSources: ({
                "library": emptyGroup, "playback": "PlaybackGroup.qml", "privacy": emptyGroup, "sources": emptyGroup,
                "people": emptyGroup, "server": emptyGroup, "advanced": emptyGroup
            })
        }
    }

    // What a new account has on the server.
    function fresh() {
        return {
            skip_intro_behavior: "prompt", skip_recap_behavior: "prompt", skip_preview_behavior: "prompt",
            skip_credits_behavior: "prompt", skip_outro_behavior: "prompt",
            autoplay_enabled: true, autoplay_countdown_seconds: 10, autoplay_max_consecutive: 3, autoplay_max_elapsed_minutes: 180,
            segment_provider_settings: {
                theintrodb: { enabled: true, kind: "remote", label: "TheIntroDB" },
                aniskip: { enabled: true, kind: "remote", label: "AniSkip" },
                local_audio_recurring: { enabled: false, min_repeat_count: 3, min_season_files: 4 },
                local_visual_recurring: { enabled: false, min_frame_count: 5 }
            }
        }
    }

    function init() {
        apiClient.forget()
        apiClient.authToken = "token"
        apiClient.homeRole = "owner"
        apiClient.capabilities = ["settings_view", "settings_manage", "library_scan", "live_manage"]
        apiClient.playbackInteractionPreferences = ({})
        sessionManager.reset()
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
    }

    // The page with the Playback group open and, unless `waiting`, the server's first answer in.
    function makePage(saved, waiting) {
        var page = createTemporaryObject(pageComponent, host)
        verify(page !== null)
        apiClient.settleFacts()                              // what the page asks for its own list
        compare(apiClient.sent("fetchPlaybackInteractionPreferences"), 1)
        if (waiting !== true) {
            apiClient.serverSays(saved === undefined ? fresh() : saved)
        }
        waitForRendering(page)
        return page
    }
    function child(item, name) {
        var found = findChild(item, name)
        verify(found !== null, "nothing called " + name)
        return found
    }
    function group(page) { return findChild(page, "settingsLoader:playback").item }
    function row(page, name) { return child(group(page), "setting:" + name) }
    function change() { return apiClient.last("updatePlaybackInteractionPreferences").args[0] }
    // Brings a row into the window, as a person would scroll to it before using it.
    function bring(page, name) {
        verify(group(page).reveal(name))
        waitForRendering(page)
    }
    function pick(select, value) {
        select.openMenu()
        tryVerify(function() { return select.open })
        var panel = findChild(select.Overlay.overlay, "selectPanel")
        verify(panel !== null)
        panel.picked(select.indexOfValue(value))
        tryVerify(function() { return !select.menuShowing })
    }

    function test_the_group_asks_once_and_shows_the_servers_settings() {
        var page = makePage(undefined, true)
        compare(apiClient.outsideTickets, 0)                 // the request is the group's own
        // what is kept on this computer is there at once; the rest waits for the server
        verify(row(page, "playback.quality").visible)
        verify(!row(page, "playback.skip-intro").visible)
        verify(!child(group(page), "section:skipping").visible)
        var notice = child(group(page), "loadNotice")
        verify(notice.loading)
        verify(!notice.visible)                              // a quick answer shows no "Loading" at all
        compare(notice.height, 0)                            // and it holds no room open meanwhile
        tryVerify(function() { return notice.visible })      // a slow one does, after a moment
        apiClient.serverSays(Object.assign(fresh(), { skip_intro_behavior: "auto", skip_credits_behavior: "disabled", autoplay_countdown_seconds: 25 }))
        verify(!notice.visible)
        verify(child(group(page), "section:skipping").visible)
        compare(child(row(page, "playback.skip-intro"), "selectValue").text, "Skip by itself")
        compare(child(row(page, "playback.skip-recap"), "selectValue").text, "Show a Skip button")
        compare(child(row(page, "playback.skip-credits"), "selectValue").text, "Do nothing")
        verify(child(group(page), "autoplaySwitch").checked)
        compare(child(child(group(page), "autoplayWait"), "numberInput").text, "25")
        compare(child(child(group(page), "autoplayTime"), "numberWords").text, "3 h")
        verify(child(group(page), "lookupShowsSwitch").checked)
        compare(row(page, "playback.skip-outro").title, "Ending songs")
        compare(row(page, "playback.skip-outro").help, "The closing song of an episode, common in anime.")
        compare(apiClient.sent("fetchPlaybackInteractionPreferences"), 1)
        compare(apiClient.sent("updatePlaybackInteractionPreferences"), 0)   // showing the settings saves nothing
    }

    function test_a_first_load_that_fails_says_so_and_can_be_tried_again() {
        var page = makePage(undefined, true)
        apiClient.answer("Connection refused")              // Qt's words for a server that is not there
        var notice = child(group(page), "loadNotice")
        verify(notice.failed)
        compare(child(notice, "loadNoticeFailed").text, "Could not load your skipping and next-episode settings. The server did not answer.")
        verify(!row(page, "playback.skip-intro").visible)    // no made-up settings in their place
        verify(row(page, "playback.quality").visible)        // what is kept on this computer still works
        waitForRendering(page)
        mouseClick(child(notice, "loadNoticeAgain"))
        compare(apiClient.sent("fetchPlaybackInteractionPreferences"), 2)
        verify(child(notice, "loadNoticeAgain").busy)
        mouseClick(child(notice, "loadNoticeAgain"))         // busy: a second press asks for nothing
        compare(apiClient.sent("fetchPlaybackInteractionPreferences"), 2)
        apiClient.serverSays(fresh())
        verify(!notice.visible)
        verify(row(page, "playback.skip-intro").visible)
    }

    // The app's requests have no time limit of their own: a first look the server never answers
    // ends in the failed notice, and "Try again" can be pressed.
    function test_a_first_load_that_never_answers_says_so_and_can_be_tried_again() {
        var page = makePage(undefined, true)
        page.playback.loadLimit = 50
        var notice = child(group(page), "loadNotice")
        tryVerify(function() { return notice.failed }, 2000)
        compare(child(notice, "loadNoticeFailed").text, "Could not load your skipping and next-episode settings. The server did not answer.")
        verify(!row(page, "playback.skip-intro").visible)
        waitForRendering(page)
        page.playback.loadLimit = 60000
        var late = apiClient.ticketOf("fetchPlaybackInteractionPreferences")
        mouseClick(child(notice, "loadNoticeAgain"))
        compare(apiClient.sent("fetchPlaybackInteractionPreferences"), 2)
        // the first answer still comes, late: it is not taken for the new look's answer
        apiClient.answer("Connection refused", late)
        verify(child(notice, "loadNoticeAgain").busy)
        apiClient.serverSays(fresh())
        verify(!notice.visible)
        verify(row(page, "playback.skip-intro").visible)
    }

    // A later look that never answers keeps what is shown, and the next look can be sent.
    function test_a_later_look_that_never_answers_changes_nothing() {
        var page = makePage()
        page.playback.loadLimit = 50
        page.visible = false
        page.visible = true
        compare(apiClient.sent("fetchPlaybackInteractionPreferences"), 2)
        tryCompare(page.playback, "loadTicket", 0, 2000)
        verify(row(page, "playback.skip-intro").visible)
        verify(!child(group(page), "loadNotice").visible)
        verify(!page.playback.failed)
        page.visible = false
        page.visible = true
        compare(apiClient.sent("fetchPlaybackInteractionPreferences"), 3)
    }

    function test_changing_a_skip_choice_sends_only_that_and_says_saved() {
        var page = makePage()
        var intro = row(page, "playback.skip-intro")
        var select = child(intro, "skipChoice:intro")
        pick(select, "auto")
        compare(apiClient.sent("updatePlaybackInteractionPreferences"), 1)
        compare(JSON.stringify(change()), JSON.stringify({ skipIntroBehavior: "auto" }))   // nothing else rides along
        compare(apiClient.outsideTickets, 0)
        verify(select.busy)
        compare(child(intro, "selectValue").text, "Show a Skip button")     // it waits for the server
        select.openMenu()                                                   // and offers nothing meanwhile
        wait(20)
        verify(!select.open)
        verify(!child(intro, "rowSaved").visible)
        apiClient.serverSays({ skip_intro_behavior: "auto" })
        compare(child(intro, "selectValue").text, "Skip by itself")
        verify(child(intro, "rowSaved").visible)
        verify(!child(row(page, "playback.skip-recap"), "rowSaved").visible)   // "Saved" beside the row that changed, and only there
        compare(apiClient.sent("fetchPlaybackInteractionPreferences"), 1)   // a save asks for nothing again
    }

    function test_each_kind_of_part_has_its_own_choice() {
        var page = makePage()
        var kinds = { "recap": "skipRecapBehavior", "preview": "skipPreviewBehavior", "credits": "skipCreditsBehavior", "outro": "skipOutroBehavior" }
        for (var kind in kinds) {
            pick(child(group(page), "skipChoice:" + kind), "disabled")
            var sent = ({})
            sent[kinds[kind]] = "disabled"
            compare(JSON.stringify(change()), JSON.stringify(sent))
            var saved = ({})
            saved["skip_" + kind + "_behavior"] = "disabled"
            apiClient.serverSays(saved)
        }
        compare(apiClient.sent("updatePlaybackInteractionPreferences"), 4)
    }

    function test_a_refused_change_is_said_beside_its_row_and_can_be_sent_again() {
        var page = makePage()
        var credits = row(page, "playback.skip-credits")
        pick(child(credits, "skipChoice:credits"), "auto")
        apiClient.answer("The server is busy")
        compare(child(credits, "selectValue").text, "Show a Skip button")   // still what the server has
        verify(child(credits, "rowProblem").visible)
        compare(child(credits, "rowProblemText").text, "Could not save. The server said: \u201CThe server is busy\u201D.")
        verify(!child(row(page, "playback.skip-intro"), "rowProblem").visible)
        waitForRendering(page)
        mouseClick(child(credits, "rowTryAgain"))
        compare(apiClient.sent("updatePlaybackInteractionPreferences"), 2)
        compare(JSON.stringify(change()), JSON.stringify({ skipCreditsBehavior: "auto" }))
        apiClient.serverSays({ skip_credits_behavior: "auto" })
        verify(!child(credits, "rowProblem").visible)
        compare(child(credits, "selectValue").text, "Skip by itself")
    }

    function test_the_servers_fourth_skip_choice_is_shown_and_left_alone() {
        var page = makePage(Object.assign(fresh(), { skip_recap_behavior: "ask_each_time" }))
        var recap = child(group(page), "skipChoice:recap")
        compare(child(row(page, "playback.skip-recap"), "selectValue").text, "Show a Skip button")
        compare(recap.current, -1)                           // shown in those words, with none of the three marked
        pick(child(group(page), "skipChoice:intro"), "disabled")
        compare(JSON.stringify(change()), JSON.stringify({ skipIntroBehavior: "disabled" }))   // the recap's value is not rewritten
        apiClient.serverSays({ skip_intro_behavior: "disabled" })
        compare(apiClient.playbackInteractionPreferences.skip_recap_behavior, "ask_each_time")
        // and it can be changed to any of the three, the Skip button included
        pick(recap, "prompt")
        compare(JSON.stringify(change()), JSON.stringify({ skipRecapBehavior: "prompt" }))
        apiClient.serverSays({ skip_recap_behavior: "prompt" })
        compare(recap.current, 0)
    }

    function test_the_next_episode_switch_waits_for_the_server() {
        var page = makePage()
        var toggle = child(group(page), "autoplaySwitch")
        bring(page, "playback.autoplay")
        mouseClick(toggle)
        compare(JSON.stringify(change()), JSON.stringify({ autoplayEnabled: false }))
        verify(toggle.checked)                               // not flipped by the click
        verify(toggle.busy)
        mouseClick(toggle)
        compare(apiClient.sent("updatePlaybackInteractionPreferences"), 1)
        apiClient.serverSays({ autoplay_enabled: false })
        verify(!toggle.checked)
        verify(child(row(page, "playback.autoplay"), "rowSaved").visible)
        mouseClick(toggle)
        compare(JSON.stringify(change()), JSON.stringify({ autoplayEnabled: true }))
    }

    function test_a_number_is_saved_once_when_the_person_stops_changing_it() {
        var page = makePage()
        var box = child(group(page), "autoplayWait")
        box.pause = 80
        bring(page, "playback.autoplay-wait")
        var plus = child(box, "numberPlus")
        mouseClick(plus); mouseClick(plus); mouseClick(plus); mouseClick(plus); mouseClick(plus)
        compare(apiClient.sent("updatePlaybackInteractionPreferences"), 0)   // not at every step
        tryCompare(box, "busy", true)
        compare(apiClient.sent("updatePlaybackInteractionPreferences"), 1)
        compare(JSON.stringify(change()), JSON.stringify({ autoplayCountdownSeconds: 15 }))
        compare(child(box, "numberInput").text, "15")
        apiClient.serverSays({ autoplay_countdown_seconds: 15 })
        compare(child(box, "numberInput").text, "15")
        verify(child(row(page, "playback.autoplay-wait"), "rowSaved").visible)
        // a refused number goes back to what the server has
        mouseClick(plus)
        tryCompare(box, "busy", true)
        apiClient.answer("No")
        compare(child(box, "numberInput").text, "15")
        compare(child(row(page, "playback.autoplay-wait"), "rowProblemText").text, "Could not save. The server said: \u201CNo\u201D.")
    }

    function test_the_two_limits_send_their_own_field() {
        var page = makePage()
        var count = child(group(page), "autoplayCount"), time = child(group(page), "autoplayTime")
        count.pause = 40; time.pause = 40
        bring(page, "playback.autoplay-time")
        mouseClick(child(count, "numberMinus"))
        tryCompare(count, "busy", true)
        compare(JSON.stringify(change()), JSON.stringify({ autoplayMaxConsecutive: 2 }))
        apiClient.serverSays({ autoplay_max_consecutive: 2 })
        mouseClick(child(time, "numberPlus"))
        tryCompare(time, "busy", true)
        compare(JSON.stringify(change()), JSON.stringify({ autoplayMaxElapsedMinutes: 195 }))
        apiClient.serverSays({ autoplay_max_elapsed_minutes: 195 })
        compare(child(time, "numberWords").text, "3 h 15 min")
    }

    function test_a_saved_zero_is_shown_as_it_is_and_explained() {
        var page = makePage(Object.assign(fresh(), { autoplay_max_consecutive: 0 }))
        var count = child(group(page), "autoplayCount")
        compare(child(count, "numberWords").text, "0: none")
        var autoplay = row(page, "playback.autoplay")
        compare(child(autoplay, "rowDetail").text, "The next episode will not start by itself, because a limit below is set to 0.")
        verify(child(autoplay, "rowDetail").visible)
        compare(apiClient.sent("updatePlaybackInteractionPreferences"), 0)   // left as it is until the person changes it
        count.pause = 40
        bring(page, "playback.autoplay-count")
        mouseClick(child(count, "numberPlus"))
        tryCompare(count, "busy", true)
        compare(JSON.stringify(change()), JSON.stringify({ autoplayMaxConsecutive: 1 }))   // the box itself starts at 1
        apiClient.serverSays({ autoplay_max_consecutive: 1 })
        verify(!child(autoplay, "rowDetail").visible)
        // the same for the time limit
        apiClient.playbackInteractionPreferences = Object.assign(fresh(), { autoplay_max_elapsed_minutes: 0 })
        compare(child(child(group(page), "autoplayTime"), "numberWords").text, "0: none")
        verify(child(autoplay, "rowDetail").visible)
    }

    function test_a_look_up_switch_changes_only_its_own_service() {
        var page = makePage()
        var shows = child(group(page), "lookupShowsSwitch"), anime = child(group(page), "lookupAnimeSwitch")
        bring(page, "playback.lookup-anime")
        mouseClick(shows)
        compare(JSON.stringify(change()), JSON.stringify({ segmentProviderSettings: { theintrodb: { enabled: false } } }))
        var saved = fresh().segment_provider_settings
        saved.theintrodb.enabled = false
        apiClient.serverSays({ segment_provider_settings: saved })
        verify(!shows.checked)
        verify(anime.checked)
        mouseClick(anime)
        // the server's own finders and their tuning numbers are never sent back
        compare(JSON.stringify(change()), JSON.stringify({ segmentProviderSettings: { aniskip: { enabled: false } } }))
    }

    function test_what_is_kept_on_this_computer_is_saved_at_once_without_a_request() {
        var page = makePage()
        var quality = row(page, "playback.quality")
        compare(child(quality, "selectValue").text, "Original (best picture)")
        pick(child(quality, "qualityChoice"), "automatic")
        compare(sessionManager.playbackQualityMode, "automatic")
        compare(child(quality, "selectValue").text, "Automatic")
        verify(child(quality, "rowSaved").visible)
        pick(child(group(page), "sizeChoice"), "1080p")
        compare(sessionManager.playbackMaxResolution, "1080p")
        pick(child(group(page), "speedChoice"), 8000000)
        compare(sessionManager.playbackMaxBitrateBps, 8000000)
        compare(child(row(page, "playback.max-speed"), "selectValue").text, "8 Mbps")
        compare(apiClient.sent("updatePlaybackInteractionPreferences"), 0)
        compare(apiClient.calls.length, 1)                   // only the first load
    }

    function test_a_streaming_speed_that_is_none_of_the_steps_is_kept_and_shown() {
        sessionManager.playbackMaxBitrateBps = 12500000
        var page = makePage()
        var speed = row(page, "playback.max-speed")
        compare(child(speed, "selectValue").text, "12.5 Mbps")
        compare(child(speed, "speedChoice").options.length, 6)   // the five steps and the one that is saved
        compare(sessionManager.playbackMaxBitrateBps, 12500000)
    }

    function test_a_limit_says_when_original_sets_it_aside() {
        var page = makePage()
        var size = row(page, "playback.max-size")
        verify(!child(size, "rowDetail").visible)            // no limit: nothing to say
        sessionManager.playbackMaxResolution = "720p"
        compare(child(size, "rowDetail").text, "With Original, this applies only when you are away from home.")
        verify(child(size, "rowDetail").visible)
        sessionManager.playbackQualityMode = "fixed"
        verify(!child(size, "rowDetail").visible)
    }

    function test_a_hidden_group_asks_for_nothing_and_asks_again_when_shown() {
        var page = makePage()
        compare(apiClient.sent("fetchPlaybackInteractionPreferences"), 1)
        page.visible = false
        apiClient.playbackInteractionPreferences = Object.assign(fresh(), { skip_intro_behavior: "auto" })   // something changed elsewhere
        compare(apiClient.sent("fetchPlaybackInteractionPreferences"), 1)
        page.visible = true
        compare(apiClient.sent("fetchPlaybackInteractionPreferences"), 2)   // back in sight: it asks again
        verify(row(page, "playback.skip-intro").visible)     // and keeps showing what it has meanwhile
        verify(!child(group(page), "loadNotice").visible)
        // a later refresh that fails takes nothing away (the page asked for its own list's facts
        // too when it came back, so the group's ticket is answered by name)
        apiClient.answer("The server did not answer", apiClient.ticketOf("fetchPlaybackInteractionPreferences"))
        verify(row(page, "playback.skip-intro").visible)
        verify(!child(group(page), "loadNotice").visible)
        // leaving for another group and coming back asks again too, once
        page.openGroup("people")
        compare(apiClient.sent("fetchPlaybackInteractionPreferences"), 2)
        page.openGroup("playback")
        compare(apiClient.sent("fetchPlaybackInteractionPreferences"), 3)
        page.openGroup("playback")
        compare(apiClient.sent("fetchPlaybackInteractionPreferences"), 3)
    }

    function test_the_rows_carry_the_words_of_the_index() {
        var page = makePage()
        var names = ["playback.quality", "playback.max-size", "playback.max-speed", "playback.skip-intro", "playback.skip-recap",
                     "playback.skip-preview", "playback.skip-credits", "playback.skip-outro", "playback.autoplay", "playback.autoplay-wait",
                     "playback.autoplay-count", "playback.autoplay-time", "playback.lookup-shows", "playback.lookup-anime"]
        var listed = []
        var sections = page.index.group("playback").sections
        for (var s = 0; s < sections.length; ++s) {
            listed = listed.concat(sections[s].rows)
        }
        compare(listed, names)                               // every row the index lists for the group is built
        for (var i = 0; i < names.length; ++i) {
            var one = row(page, names[i])
            verify(one.visible, names[i] + " is shown")
            compare(one.title, page.index.row(names[i]).title)
            compare(one.help, page.index.row(names[i]).help)
        }
        compare(child(group(page), "paneTitle").text, "Playback")
        verify(child(group(page), "paneFoot").visible)       // "Changes are saved as you make them."
    }

    // In the narrowest window the page is 728 px wide (960 less the sidebar). Every row keeps at
    // least 180 px for its words, and the drop-downs go under them; at the usual width they stay
    // on the right.
    function test_in_the_narrowest_window_every_row_keeps_room_for_its_words() {
        var page = makePage()
        var quality = row(page, "playback.quality"), choice = child(quality, "qualityChoice")
        verify(!quality.under)
        compare(Math.round(choice.mapToItem(quality, 0, 0).x + choice.width), quality.width - 18)
        page.anchors.fill = undefined
        page.width = 728
        waitForRendering(page)
        var names = ["playback.quality", "playback.max-size", "playback.max-speed", "playback.skip-intro", "playback.skip-recap",
                     "playback.skip-preview", "playback.skip-credits", "playback.skip-outro", "playback.autoplay", "playback.autoplay-wait",
                     "playback.autoplay-count", "playback.autoplay-time", "playback.lookup-shows", "playback.lookup-anime"]
        for (var i = 0; i < names.length; ++i) {
            verify(child(row(page, names[i]), "rowHelp").width >= 180, names[i] + " has room for its words")
        }
        verify(quality.under)
        var help = child(quality, "rowHelp")
        compare(choice.mapToItem(quality, 0, 0).x, 18)
        verify(choice.mapToItem(quality, 0, 0).y >= help.mapToItem(quality, 0, 0).y + help.height)
    }
}
