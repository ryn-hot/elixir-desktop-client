import QtQuick
import QtQuick.Window
import QtTest
import Elixir 1.0
import "../../src/qml/glasshouse" as Glasshouse
import "../../src/qml/glasshouse/settings" as Settings
import "support" as Support

// "Download apps" in Settings > Downloads & privacy: Elixir's own download apps, how hard they
// work and how each is doing. First the store alone: it reads only in sight, one read at a time,
// again 15 seconds after the last one ended; it stops at a refusal; a change of speed is one
// request under the pressed control's own ticket, heard by that ticket; the apps keep their rows
// in place. Then its two rows on the real Settings page, on the Settings stand-in client: the
// owner's only, the server's own speed choices, one line for each app, a refusal of the person
// said in one line, a server that cannot tell who runs it shown with the add-on store's panel.
// Every timer is triggered by hand.
TestCase {
    id: testCase
    name: "GlasshouseSettingsDownloadApps"
    when: windowShown

    property var apiClient: null
    property var store: null
    property var page: null

    // The add-on pages' stand-in with the client's two calls for the download apps, written from
    // the client (fetchDownloaderProfile, updateDownloaderProfile, updateDownloaderProfileState):
    // the seven values are told by one extensionsDownloaderSettingsChanged, only when one of them
    // differs; an empty profile is refused before sending; no follow-up read; lists handed out as
    // the client hands them.
    Component {
        id: clientMaker
        Support.AddonsClient {
            id: client
            property string extensionsDownloaderProfile: ""
            property string extensionsDownloaderDefaultProfile: ""
            property string extensionsDownloaderProfileSource: ""
            property string extensionsDownloaderProfileUpdatedAt: ""
            property int extensionsDownloaderPendingUpdateCount: 0
            property var extensionsDownloaderProfileOptions: []
            property var extensionsDownloaderTelemetry: []
            signal extensionsDownloaderSettingsChanged()
            readonly property string profilePath: "/api/v1/extensions/downloaders/profile"

            function fetchDownloaderProfile() {
                record("fetchDownloaderProfile", [])
                send("downloaders", "GET", profilePath, ({}), { key: "downloaders" })
            }
            function updateDownloaderProfile(profile) {
                record("updateDownloaderProfile", [text(profile)])
                var trimmed = text(profile).trim().toLowerCase()
                if (trimmed === "") {
                    requestFailed(profilePath, "Downloader profile is required.")
                    return
                }
                send("downloaderSave", "PATCH", profilePath, { profile: trimmed }, { key: "save" })
            }
            function takeDownloaders(body) {
                var changed = false
                var values = { extensionsDownloaderProfile: text(body.profile),
                               extensionsDownloaderDefaultProfile: text(body.defaultProfile),
                               extensionsDownloaderProfileSource: text(body.source),
                               extensionsDownloaderProfileUpdatedAt: text(body.updatedAt),
                               extensionsDownloaderPendingUpdateCount: whole(body.pendingUpdateCount) }
                for (var name in values) {
                    if (client[name] !== values[name]) {
                        client[name] = values[name]
                        changed = true
                    }
                }
                if (hold("extensionsDownloaderProfileOptions", (body.profiles instanceof Array) ? body.profiles : [])) {
                    changed = true
                }
                if (hold("extensionsDownloaderTelemetry", (body.downloaders instanceof Array) ? body.downloaders : [])) {
                    changed = true
                }
                if (changed) {
                    extensionsDownloaderSettingsChanged()
                }
            }
            function downloadersArrive(body, which) {
                var request = pick(["downloaders", "downloaderSave"], which)
                if (request === null) {
                    return 0
                }
                runAnswer(request, function() {
                    if (!client.isObject(body)) {
                        client.requestFailed(client.profilePath, "Downloader profile response was not an object.")
                    } else {
                        client.takeDownloaders(body)
                    }
                })
                return settle(request, false)
            }
            function downloadersFail(words, which, detail) {
                return fail(pick(["downloaders", "downloaderSave"], which), words, detail)
            }
        }
    }
    Component { id: storeMaker; Settings.DownloadAppsStore {} }

    // The rows on the real page, on the Settings screen's own stand-in client.
    Component { id: settingsClientMaker; Support.SettingsClient {} }
    Support.SettingsSession { id: sessionManager }
    Support.SettingsDiscovery { id: serverDiscovery }
    Support.SettingsOnline { id: controlPlaneClient }
    Component {
        id: privacyGroup
        Settings.SettingsPane {
            groupId: "privacy"
            Settings.PrivacyDownloadAppsPart {}
        }
    }
    Component { id: emptyGroup; Settings.SettingsPane {} }
    Component {
        id: pageComponent
        Settings.SettingsPage {
            anchors.fill: parent
            open: "privacy"
            groupSources: ({
                "library": emptyGroup, "playback": emptyGroup, "privacy": privacyGroup, "sources": emptyGroup,
                "people": emptyGroup, "server": emptyGroup, "advanced": emptyGroup
            })
        }
    }
    Component { id: askMaker; Glasshouse.Ask { failWords: "Could not change the speed." } }

    Window {
        id: testWindow
        width: 1280; height: 800
        visible: true
        Item { id: host; anchors.fill: parent }
    }

    SignalSpy { id: insertedSpy; signalName: "rowsInserted" }
    SignalSpy { id: removedSpy; signalName: "rowsRemoved" }
    SignalSpy { id: changedSpy; signalName: "dataChanged" }

    function init() {
        failOnWarning(/.?/)
        apiClient = createTemporaryObject(clientMaker, testCase)
    }
    function cleanup() {
        store = null
        // The page goes before its client, so that nothing it shows reads a client that is gone.
        if (page !== null) {
            page.destroy()
            page = null
            wait(0)
        }
    }

    // ---- helpers ----

    function make(props) {
        store = createTemporaryObject(storeMaker, host, props || ({}))
        return store
    }
    function open(props) {
        make(props)
        store.active = true
        pass()
        return store
    }
    function pass() {
        apiClient.turn()
        wait(0)
        apiClient.turn()
        wait(0)
        apiClient.turn()
        wait(0)
    }
    function shown(answer) {
        open()
        verify(apiClient.downloadersArrive(answer === undefined ? sample() : answer) !== 0)
        pass()
        compare(store.phase, "shown")
        return store
    }
    function timer(name) {
        var found = findChild(store, name)
        verify(found !== null, name)
        return found
    }
    function count(kind) {
        return apiClient.requests.filter(function(one) { return one.kind === kind }).length
    }
    function ask() {
        return createTemporaryObject(askMaker, testCase)
    }
    // The sample server's answer, trimmed to what the store reads.
    function app(id, name, change) {
        var one = { name: name, extensionId: "elixir.modules." + name.toLowerCase(), instanceId: id, instanceName: "default",
                    healthState: "healthy", syncState: "up_to_date", downloadRateBps: null, activeItems: null,
                    telemetryError: null }
        for (var key in change) {
            one[key] = change[key]
        }
        return one
    }
    function sample(change) {
        var answer = {
            profile: "balanced", defaultProfile: "balanced", source: "config", updatedAt: null, pendingUpdateCount: 1,
            profiles: [
                { id: "balanced", label: "Balanced",
                  description: "Current default tuning. Strong throughput without pushing CPU, disk, or network limits as hard." },
                { id: "aggressive", label: "Aggressive",
                  description: "Higher concurrency and cache sizes for faster downloading on stronger hardware and networks." }],
            downloaders: [
                app("85c34e30", "NZBGet", { healthState: "unhealthy", syncState: "pending_bootstrap" }),
                app("25dc0b1c", "qBittorrent", { downloadRateBps: 15800000, activeItems: 3 })]
        }
        if (typeof change === "function") {
            change(answer)
        }
        return answer
    }

    // ---- reading ----

    function test_reads_every_fifteen_seconds_only_in_sight() {
        make()
        pass()
        compare(store.phase, "loading")
        compare(apiClient.sent("fetchDownloaderProfile"), 0)
        store.active = true
        pass()
        compare(count("downloaders"), 1)
        verify(store.readTicket !== 0)
        compare(apiClient.lastRequest("downloaders").ticket, store.readTicket)
        var clock = timer("downloadAppsTimer")
        clock.triggered()
        pass()
        compare(count("downloaders"), 1, "one read at a time")
        verify(apiClient.downloadersArrive(sample()) !== 0)
        pass()
        compare(clock.interval, 15000)
        verify(clock.running)
        clock.triggered()
        pass()
        compare(count("downloaders"), 2)
        verify(apiClient.downloadersArrive(sample()) !== 0)
        pass()
        store.active = false
        pass()
        verify(!clock.running)
        clock.triggered()
        pass()
        compare(count("downloaders"), 2)
        store.active = true
        pass()
        compare(count("downloaders"), 3)
    }

    function test_speed_shows_the_servers_choices_and_sends_one_change() {
        shown()
        compare(store.profile, "balanced")
        compare(store.labels.length, 2)
        compare(store.labels[0], "Balanced")
        compare(store.labels[1], "Aggressive")
        compare(store.index, 0)
        compare(store.options[1].id, "aggressive")
        compare(store.speedLine("balanced"),
                "Current default tuning. Strong throughput without pushing CPU, disk, or network limits as hard.")
        compare(store.speedLine("nothing"), "")
        compare(store.pending, 1)
        compare(store.pendingLine, "1 download app is changing to it.")
        var pressed = ask()
        verify(!store.setSpeed(pressed, "balanced"), "the same speed sends nothing")
        verify(store.setSpeed(pressed, "aggressive"))
        compare(count("downloaderSave"), 1)
        compare(apiClient.lastRequest("downloaderSave").body.profile, "aggressive")
        compare(apiClient.lastRequest("downloaderSave").ticket, pressed.ticket)
        verify(!store.setSpeed(ask(), "balanced"), "one change at a time")
        compare(count("downloaderSave"), 1)
        verify(apiClient.downloadersArrive(sample(function(answer) {
            answer.profile = "aggressive"
            answer.pendingUpdateCount = 2
        })) !== 0)
        pass()
        compare(store.profile, "aggressive")
        compare(store.index, 1)
        compare(store.pendingLine, "2 download apps are changing to it.")
        compare(count("downloaders"), 1, "no read follows a change")
    }

    function test_a_speed_that_holds_a_word_the_app_never_says_is_not_shown() {
        shown(sample(function(answer) {
            answer.profiles[0].description = "Tuned for every extension container."
        }))
        compare(store.speedLine("balanced"), "")
    }

    function test_each_app_says_how_it_is_doing_data() {
        return [
            { tag: "working", change: {}, word: "Working", tone: "good", line: "" },
            { tag: "having trouble", change: { healthState: "degraded" }, word: "Having trouble", tone: "attention", line: "" },
            { tag: "not working", change: { healthState: "unhealthy" }, word: "Not working", tone: "bad", line: "" },
            { tag: "not checked", change: { healthState: "unknown" }, word: "Not checked yet", tone: "quiet", line: "" },
            { tag: "no word", change: { healthState: "" }, word: "Not checked yet", tone: "quiet", line: "" },
            { tag: "off", change: { healthState: "disabled" }, word: "Off", tone: "quiet", line: "" },
            { tag: "a state Elixir does not know", change: { healthState: "sleepy" }, word: "Not known", tone: "quiet", line: "" },
            { tag: "downloading", change: { downloadRateBps: 2100000, activeItems: 3 }, word: "Working", tone: "good",
              line: "↓ 2.1 MB/s  ·  3 downloading" },
            { tag: "slow", change: { downloadRateBps: 640 }, word: "Working", tone: "good", line: "↓ 640 B/s" },
            { tag: "kilobytes", change: { downloadRateBps: 52300 }, word: "Working", tone: "good", line: "↓ 52.3 KB/s" },
            { tag: "changing speed", change: { syncState: "pending_update" }, word: "Working", tone: "good",
              line: "Changing to the new speed" },
            { tag: "never given a speed", change: { syncState: "pending_bootstrap" }, word: "Working", tone: "good",
              line: "Not given a speed yet" },
            { tag: "a sync state Elixir does not know", change: { syncState: "sleepy" }, word: "Working", tone: "good",
              line: "" },
            { tag: "no sync state", change: { syncState: null }, word: "Working", tone: "good", line: "" },
            { tag: "its numbers could not be read", change: { telemetryError: "socket closed by qbittorrent api" },
              word: "Working", tone: "good", line: "Could not read how it is doing" }
        ]
    }
    function test_each_app_says_how_it_is_doing(data) {
        shown(sample(function(answer) {
            answer.downloaders = [app("25dc0b1c", "qBittorrent", data.change)]
        }))
        compare(store.count, 1)
        var row = store.apps.get(0)
        compare(row.instanceId, "25dc0b1c")
        compare(row.name, "qBittorrent")
        compare(row.word, data.word)
        compare(row.tone, data.tone)
        compare(row.line, data.line)
    }

    function test_the_apps_keep_their_rows_in_place() {
        shown()
        compare(store.count, 2)
        insertedSpy.target = store.apps
        removedSpy.target = store.apps
        changedSpy.target = store.apps
        insertedSpy.clear()
        removedSpy.clear()
        changedSpy.clear()
        timer("downloadAppsTimer").triggered()
        pass()
        verify(apiClient.downloadersArrive(sample(function(answer) {
            answer.downloaders[1].activeItems = 5
        })) !== 0)
        pass()
        compare(insertedSpy.count, 0)
        compare(removedSpy.count, 0)
        verify(changedSpy.count >= 1)
        compare(store.apps.get(store.apps.indexOfKey("25dc0b1c")).line, "↓ 15.8 MB/s  ·  5 downloading")
    }

    function test_no_apps_yet() {
        shown(sample(function(answer) { answer.downloaders = [] }))
        compare(store.count, 0)
        compare(store.emptyWords, "No download apps yet.")
    }

    function test_a_refusal_is_said_once_and_stops_data() {
        return [
            { tag: "not the one who runs it", status: 403, phase: "notOwner" },
            { tag: "a server that cannot tell who runs it", status: 409, phase: "ownerNotTold" }
        ]
    }
    function test_a_refusal_is_said_once_and_stops(data) {
        open()
        if (data.status === 403) {
            verify(apiClient.refuseNotOwner("downloaders") !== 0)
        } else {
            verify(apiClient.refuseOwnerNotTold("downloaders") !== 0)
        }
        pass()
        compare(store.phase, data.phase)
        var clock = timer("downloadAppsTimer")
        verify(!clock.running)
        clock.triggered()
        pass()
        store.active = false
        pass()
        store.active = true
        pass()
        compare(count("downloaders"), 1)
    }

    function test_a_failed_first_read_says_why_and_a_later_one_keeps_what_is_shown() {
        open()
        verify(apiClient.downloadersFail("Operation canceled", undefined, { status: 0 }) !== 0)
        pass()
        compare(store.phase, "failed")
        compare(store.failedWords, "Could not check the download apps.")
        compare(store.failure, "The server did not answer.")
        verify(store.checkAgain())
        pass()
        verify(apiClient.downloadersArrive(sample()) !== 0)
        pass()
        compare(store.phase, "shown")
        timer("downloadAppsTimer").triggered()
        pass()
        verify(apiClient.downloadersFail("database is locked", undefined, { status: 500 }) !== 0)
        pass()
        compare(store.phase, "stale")
        compare(store.count, 2)
    }

    function test_a_change_ends_by_its_ticket() {
        shown()
        var pressed = ask()
        verify(store.setSpeed(pressed, "aggressive"))
        verify(store.writing)
        verify(apiClient.downloadersArrive(sample(function(answer) { answer.profile = "aggressive" })) !== 0)
        verify(store.writing, "heard by its ticket, a turn later")
        pass()
        compare(store.writing, false)
        verify(pressed.done)
        // A refused change says so on its control.
        var second = ask()
        verify(store.setSpeed(second, "balanced"))
        verify(apiClient.downloadersFail("database is locked", undefined, { status: 500 }) !== 0)
        pass()
        compare(store.writing, false)
        compare(second.error, store.couldNotChange + " The server said: “database is locked”.")
    }

    function test_a_change_that_never_answers_ends_at_its_limit() {
        shown()
        var pressed = ask()
        verify(store.setSpeed(pressed, "aggressive"))
        var watch = timer("downloadAppsWriteWatch")
        compare(watch.ticket, store.writeTicket)
        watch.triggered()
        pass()
        compare(store.writing, false)
        var watchRead = timer("downloadAppsReadWatch")
        compare(watchRead.limit, 20000)
    }

    function test_a_read_that_never_answers_is_let_go_at_its_limit() {
        open()
        var watch = timer("downloadAppsReadWatch")
        compare(watch.ticket, store.readTicket)
        watch.triggered()
        pass()
        compare(store.readTicket, 0)
        compare(store.phase, "failed")
        compare(store.failure, "The server did not answer.")
    }

    function test_a_sign_out_forgets_and_a_sign_in_starts_anew() {
        shown()
        apiClient.signOut()
        pass()
        compare(store.phase, "signedOut")
        compare(store.count, 0)
        compare(store.profile, "")
        apiClient.changeSession({ session_id: "s2", home_id: "home-1", active_profile_id: "profile-1",
                                  active_profile_name: "Sam", active_profile_type: "account", role: "owner",
                                  capabilities: ["settings_manage", "extensions_manage", "server_admin"] })
        apiClient.authToken = "token-2"
        pass()
        compare(store.phase, "loading")
        compare(count("downloaders"), 2)
    }

    // The person changes (here: another role, with no cancel of what is out) while a change of
    // speed is out: the store forgets that change and reads again for the new person.
    function test_a_change_of_person_while_a_change_is_out_reads_again() {
        shown()
        verify(store.setSpeed(ask(), "aggressive"))
        verify(store.writing)
        apiClient.changeSession({ session_id: "s1", home_id: "home-1", active_profile_id: "profile-1",
                                  active_profile_type: "account", active_profile_name: "Sam", role: "admin",
                                  capabilities: ["settings_manage", "extensions_manage"] })
        pass()
        verify(!store.writing)
        compare(count("downloaders"), 2)
        verify(apiClient.downloadersArrive(sample(function(answer) { answer.profile = "aggressive" }), "downloaderSave") !== 0)
        verify(apiClient.downloadersArrive(sample(), "downloaders") !== 0)
        pass()
        compare(store.phase, "shown")
    }

    // A read let go at its limit before a change of person: its late answer is not shown while
    // the new person's own first read is out.
    function test_a_read_let_go_before_a_change_of_person_is_not_shown() {
        open()
        var first = apiClient.lastRequest("downloaders").id
        timer("downloadAppsReadWatch").triggered()
        pass()
        compare(store.phase, "failed")
        apiClient.changeSession({ session_id: "s1", home_id: "home-1", active_profile_id: "profile-1",
                                  active_profile_type: "account", active_profile_name: "Sam", role: "admin",
                                  capabilities: ["settings_manage", "extensions_manage"] })
        pass()
        compare(store.phase, "loading")
        compare(count("downloaders"), 2)
        verify(apiClient.downloadersArrive(sample(), first) !== 0)
        pass()
        compare(store.phase, "loading")
        compare(store.count, 0)
    }

    // A read sent before a change of speed and answered after it holds the old speed: it does not
    // move the control back, and a fresh read follows at once.
    function test_an_older_read_does_not_undo_a_change() {
        shown()
        timer("downloadAppsTimer").triggered()
        pass()
        compare(count("downloaders"), 2)
        verify(store.setSpeed(ask(), "aggressive"))
        verify(apiClient.downloadersArrive(sample(function(answer) { answer.profile = "aggressive" }), "downloaderSave") !== 0)
        pass()
        compare(store.index, 1)
        verify(apiClient.downloadersArrive(sample(), "downloaders") !== 0)
        pass()
        compare(store.index, 1)
        compare(store.profile, "aggressive")
        compare(count("downloaders"), 3)
        verify(apiClient.downloadersArrive(sample(function(answer) { answer.profile = "aggressive" }), "downloaders") !== 0)
        pass()
        compare(store.index, 1)
        verify(timer("downloadAppsTimer").running)
    }

    // A server that cannot tell yet who runs it is asked again by "Check again" alone; the
    // refusal stays said while that read is out.
    function test_check_again_asks_a_server_that_cannot_tell_who_runs_it() {
        open()
        verify(apiClient.refuseOwnerNotTold("downloaders") !== 0)
        pass()
        compare(store.phase, "ownerNotTold")
        verify(store.checkAgain())
        compare(count("downloaders"), 2)
        compare(store.phase, "ownerNotTold")
        verify(store.readTicket !== 0)
        verify(apiClient.downloadersArrive(sample()) !== 0)
        pass()
        compare(store.phase, "shown")
    }
    function test_check_again_never_asks_again_for_someone_who_does_not_run_it() {
        open()
        verify(apiClient.refuseNotOwner("downloaders") !== 0)
        pass()
        verify(!store.checkAgain())
        compare(count("downloaders"), 1)
    }

    // The store's own words, and the one filter of server sentences the app shares.
    function test_the_store_keeps_its_own_words_and_the_shared_filter() {
        make()
        compare(store.loadingWords, "Checking the download apps…")
        compare(store.neverSaid, undefined, "the store keeps no filter of its own")
        compare(store.reason("The plugin could not start."), "")
        compare(store.reason("The shop is closed."), "")
        compare(store.reason("database is locked"), "The server said: “database is locked”.")
    }

    // ---- the rows ----

    // The page with Downloads & privacy open, on the Settings stand-in client, as `who`.
    function rowsPage(who) {
        apiClient = createTemporaryObject(settingsClientMaker, testCase)
        apiClient.homeRole = who === undefined ? "owner" : who
        page = createTemporaryObject(pageComponent, host)
        verify(page !== null)
        apiClient.settleFacts()
        waitForRendering(page)
        wait(0)
        return page
    }
    function rows() { return findChild(page, "settingsLoader:privacy").item }
    function rowOf(name) {
        var found = findChild(rows(), "setting:" + name)
        verify(found !== null, name)
        return found
    }
    function inRows(name) {
        var found = findChild(rows(), name)
        verify(found !== null, "nothing called " + name)
        return found
    }
    // The server's answer to the download apps' read or change that is out.
    function answered(answer) {
        verify(apiClient.answerDownloaders(answer === undefined ? sample() : answer) !== 0)
        tryVerify(function() { return page.downloadApps.readTicket === 0 && page.downloadApps.writeTicket === 0 })
        wait(0)
        waitForRendering(page)
    }

    function test_the_download_apps_are_the_owners() {
        rowsPage("owner")
        compare(page.index.row("privacy.speed").who, "owner")
        compare(page.index.row("privacy.download-apps").who, "owner")
        compare(apiClient.sent("fetchDownloaderProfile"), 1)
        answered()
        verify(rowOf("privacy.speed").visible)
        verify(rowOf("privacy.download-apps").visible)
        compare(inRows("sectionTitle").text, "Download apps")
        compare(rowOf("privacy.speed").title, "Download speed")
        compare(rowOf("privacy.download-apps").title, "How each is doing")
        // An admin who is not the owner: no rows, no section, nothing asked.
        page.destroy()
        page = null
        wait(0)
        rowsPage("admin")
        verify(!rowOf("privacy.speed").visible)
        verify(!rowOf("privacy.download-apps").visible)
        verify(!inRows("section:download-apps").visible)
        verify(!inRows("downloadAppsNotice").visible)
        compare(apiClient.sent("fetchDownloaderProfile"), 0)
    }

    function test_the_speed_row_shows_the_servers_choices_and_sends_one_change() {
        rowsPage()
        answered()
        var speed = rowOf("privacy.speed")
        var choice = inRows("downloadSpeedChoice")
        compare(choice.options, ["Balanced", "Aggressive"])
        compare(choice.index, 0)
        compare(speed.detail, "Current default tuning. Strong throughput without pushing CPU, disk, or network limits as hard."
                              + " 1 download app is changing to it.")
        choice.picked(0)
        compare(apiClient.sent("updateDownloaderProfile"), 0, "the speed already in use sends nothing")
        choice.picked(1)
        compare(apiClient.sent("updateDownloaderProfile"), 1)
        compare(apiClient.last("updateDownloaderProfile").args, ["aggressive"])
        verify(apiClient.last("updateDownloaderProfile").ticket !== 0)
        compare(choice.index, 0, "busy on its old value")
        verify(choice.busy)
        answered(sample(function(answer) { answer.profile = "aggressive"; answer.pendingUpdateCount = 2 }))
        compare(choice.index, 1)
        verify(!choice.busy)
        verify(inRows("rowSaved").visible)
        compare(speed.detail, "Higher concurrency and cache sizes for faster downloading on stronger hardware and networks."
                              + " 2 download apps are changing to it.")
        compare(apiClient.sent("fetchDownloaderProfile"), 1, "no read follows a change")
    }

    function test_a_change_of_speed_that_fails_is_said_on_its_row() {
        rowsPage()
        answered()
        inRows("downloadSpeedChoice").picked(1)
        apiClient.answer("database is locked", apiClient.ticketOf("updateDownloaderProfile"))
        wait(0)
        compare(rowOf("privacy.speed").problem, "Could not change the speed. The server said: “database is locked”.")
        compare(inRows("downloadSpeedChoice").index, 0)
    }

    function test_each_app_has_its_line_with_how_it_is_doing() {
        rowsPage()
        answered()
        var nzb = inRows("downloadApp:85c34e30")
        compare(findChild(nzb, "subRowTitle").text, "NZBGet")
        compare(findChild(nzb, "statusWord").text, "Not working")
        compare(findChild(nzb, "statusWord").parent.tone, "bad")
        compare(findChild(nzb, "subRowDetail").text, "Not given a speed yet")
        var torrent = inRows("downloadApp:25dc0b1c")
        compare(findChild(torrent, "subRowTitle").text, "qBittorrent")
        compare(findChild(torrent, "statusWord").text, "Working")
        compare(findChild(torrent, "subRowDetail").text, "↓ 15.8 MB/s  ·  3 downloading")
        verify(!inRows("downloadAppsEmpty").visible)
    }

    function test_no_download_apps_yet_says_so() {
        rowsPage()
        answered(sample(function(answer) { answer.downloaders = [] }))
        verify(inRows("downloadAppsEmpty").visible)
        compare(inRows("downloadAppsEmpty").text, "No download apps yet.")
    }

    // Someone who does not run the server: one line on both rows, and nothing more is asked.
    function test_a_refusal_of_this_person_is_one_line_on_both_rows() {
        rowsPage()
        apiClient.answer("Only the person who runs this server can do that.", apiClient.ticketOf("fetchDownloaderProfile"))
        wait(0)
        waitForRendering(page)
        verify(rowOf("privacy.speed").visible)
        verify(rowOf("privacy.download-apps").visible)
        verify(rowOf("privacy.speed").detail !== "")
        compare(rowOf("privacy.download-apps").detail, rowOf("privacy.speed").detail)
        verify(!inRows("downloadSpeedChoice").visible)
        verify(!inRows("downloadAppsList").visible)
        var panel = findChild(rows(), "addonsPanel")
        verify(panel === null || !panel.visible, "one line, not a panel")
        verify(!inRows("downloadAppsNotice").visible)
        findChild(page.downloadApps, "downloadAppsTimer").triggered()
        wait(0)
        compare(apiClient.sent("fetchDownloaderProfile"), 1)
    }

    // A server that cannot tell yet who runs it: the same orange panel the add-on store's rows
    // show, with its command and "Check again", which reads again.
    function test_a_server_that_cannot_tell_who_runs_it_shows_the_panel_with_check_again() {
        rowsPage()
        apiClient.answer("This server needs setting up on its own computer before this can be changed. Ask the person who runs it.",
                         apiClient.ticketOf("fetchDownloaderProfile"))
        wait(0)
        waitForRendering(page)
        compare(page.downloadApps.phase, "ownerNotTold")
        verify(rowOf("privacy.speed").visible)
        verify(!rowOf("privacy.download-apps").visible)
        verify(!inRows("downloadSpeedChoice").visible)
        var panel = inRows("addonsPanel")
        verify(panel.visible)
        compare(panel.kind, "ownerNotTold")
        compare(findChild(panel, "addonsPanelCode").text, "marketplace-owner-setup")
        verify(!inRows("downloadAppsNotice").visible)
        var again = findChild(panel, "downloadAppsPanelButton")
        verify(again !== null && again.visible)
        mouseClick(again)
        compare(apiClient.sent("fetchDownloaderProfile"), 2)
        answered()
        verify(!panel.visible)
        verify(rowOf("privacy.download-apps").visible)
        verify(inRows("downloadSpeedChoice").visible)
    }

    function test_the_rows_wait_and_a_failed_first_read_can_be_tried_again() {
        rowsPage()
        var notice = inRows("downloadAppsNotice")
        tryVerify(function() { return notice.visible })
        compare(inRows("loadNoticeLoading").text, "Checking the download apps…")
        verify(!rowOf("privacy.speed").visible)
        apiClient.answer("Connection refused", apiClient.ticketOf("fetchDownloaderProfile"))
        wait(0)
        verify(notice.failed)
        compare(inRows("loadNoticeFailed").text, "Could not check the download apps. The server did not answer.")
        waitForRendering(page)
        mouseClick(inRows("loadNoticeAgain"))
        compare(apiClient.sent("fetchDownloaderProfile"), 2)
        answered()
        verify(!notice.visible)
        verify(rowOf("privacy.speed").visible)
    }

    function test_the_stand_in_refuses_an_empty_speed_before_sending() {
        apiClient = createTemporaryObject(settingsClientMaker, testCase)
        var ticket = apiClient.beginRequestTicket()
        apiClient.updateDownloaderProfile("  ")
        apiClient.endRequestTicket(ticket)
        var ended = null
        apiClient.requestFinished.connect(function(which, ok, result) { if (which === ticket) ended = result })
        tryVerify(function() { return ended !== null })
        compare(ended.ok, false)
        compare(ended.failures[0].message, "Downloader profile is required.")
    }
}
