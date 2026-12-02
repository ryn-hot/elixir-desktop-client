import QtQuick
import QtTest
import "../../src/qml/glasshouse/addons" as Addons
import "../../src/qml/glasshouse/Plain.js" as Plain

// The words of the add-on store's page, the install sheet, the store's rows in Settings and the
// first start (glasshouse/addons/StoreText.qml). What matters: each word has one name, and the
// names a page reads give exactly these words; the server's sentences and the client's own are
// matched by their exact text and turned into plain words, anything else said as the server's;
// an install's state gives the one line both pages show; and words both the add-on pages and the
// store use come from the add-on pages' words, never written twice.
TestCase {
    id: testCase
    name: "GlasshouseStoreText"
    when: windowShown

    Window {
        id: testWindow
        width: 400; height: 300
        visible: true
        Item { id: host; anchors.fill: parent }
    }

    Component { id: textComponent; Addons.StoreText {} }

    property var text: null

    function init() {
        text = createTemporaryObject(textComponent, host)
        verify(text !== null)
    }

    // A list made as the client's C++ makes one: it works as a list and `instanceof Array` is
    // true, but the engine's own "is this an array" question answers false for it.
    function cppList(values) {
        var out = Object.create(Array.prototype)
        for (var i = 0; i < values.length; ++i) {
            Object.defineProperty(out, String(i), { enumerable: true, value: values[i] })
        }
        Object.defineProperty(out, "length", { enumerable: false, value: values.length })
        return Object.freeze(out)
    }
    // A finished request ticket, as the client's requestFinished hands it over.
    function failed(message) {
        return { ticket: 7, ok: false, requests: 1, failed: 1, cancelled: false, notSent: false,
                 failures: [{ endpoint: "/api/v1/marketplace/search", message: message, followUp: false }] }
    }

    // ---- one name for each word ----

    function test_one_name_for_each_word() {
        compare(text.installWords, "Install")
        compare(text.installedWords, "Installed")
        compare(text.seeStepsWords, "See steps")
        compare(text.installingRowWords, "Installing…")
        compare(text.waitingRowWords, "Waiting for you")
        compare(text.loadingWords, "Checking the add-on store…")
        compare(text.failedWords, "Could not check the add-on store.")
        compare(text.installCouldNotCheck, "Could not check.")
        compare(text.continueWords, "Continue")
        compare(text.closeWords, "Close")
        compare(text.detailsOpenSpoken, "Open")
        compare(text.detailsClosedSpoken, "Closed")
        compare(text.byWords("Harbour Labs"), "by Harbour Labs")
        compare(text.byWords(""), "")
        compare(text.installFor("Subtitle Finder"), "Install Subtitle Finder")
        compare(text.unreadableWords, "The server's answer could not be read.")
        compare(text.storeReason("Marketplace settings were not a supported response. Reload before editing."), text.unreadableWords)
        compare(text.storeFailure("Marketplace settings were not a supported response. Reload before editing."), text.unreadableWords)
        compare(text.installNotice("Current installation response was not supported.").words, text.unreadableWords)
        var retired = ["seeSteps", "rowInstalling", "rowWaiting", "rowInstalled", "checkingStore", "couldNotCheck",
                       "firstCouldNotCheck", "installBy", "installTitle", "unreadable", "endedWords", "endedLine",
                       "lacksRightSaid", "serverCallsIt", "tagKeys", "downloadAppsLoading", "knownPreparationPhase"]
        for (var i = 0; i < retired.length; ++i) {
            verify(!(retired[i] in text), retired[i] + " is a member")
        }
        // The words both share are the add-on pages' own.
        verify(text.addons !== null)
        compare(text.addons.tryAgainWords, "Try again")
        compare(text.serverSaysLabel, text.addons.serverSaysLabel)
        compare(text.fileInstallWords, text.installWords)
    }

    // ---- the page ----

    function test_page_words() {
        compare(text.pageTitle, "Add-on store")
        compare(text.searchPlaceholder, "Search add-ons")
        compare(text.fromElixir, "From Elixir")
        compare(text.fromLists, "From your lists")
        compare(text.fromOthers, "From other people")
        compare(text.beforeTitle, "Before you install")
        compare(text.notes.length, 3)
        compare(text.notes[0].icon, "check-circle")
        compare(text.notes[0].text, "Nothing is installed without you. You see what it will be able to do first.")
        compare(text.notes[1].icon, "shield-check")
        compare(text.notes[1].text, "Checked against its public source when you install it.")
        compare(text.notes[2].icon, "info")
        compare(text.notes[2].text, "Popular is not the same as safe.")
        compare(text.narrowNote, "Nothing is installed without you. It is checked against its public source when you install it. Popular is not the same as safe.")
        compare(text.fileLink, "Have a file from a developer?")
        compare(text.othersWaitingWords, "Add-ons from other people show here once the store is connected.")
        compare(text.moreResultsWords, "More results")
        compare(text.storeOrderWords, "Show in the store's order")
        compare(text.showAllWords, "Show all")
        compare(text.filterShowing("Indexer connectors"), "Showing: Indexer connectors")
        compare(text.filterShowing(""), "Showing: add-ons for this")
        compare(text.filterNothingWords, "Nothing on your server's lists matches this.")
        compare(text.rowName("Subtitle Finder", "Installed"), "Subtitle Finder, Installed")
        compare(text.seeStepsFor("Subtitle Finder"), "See the steps of Subtitle Finder")
        compare(text.searchUnavailableWords, "Could not search the add-on store right now.")
        compare(text.tooLongWords, "That is too long to search for.")
        compare(text.setItUpWords, "Set it up")
        compare(text.seeSettingsWords, "See settings")
    }

    function test_tags() {
        compare(text.tagsLabel, "Kind of add-on")
        compare(text.tagLabels.length, 5)
        compare(text.tagInSentence.length, 5)
        var labels = ["All", "Movies", "TV shows", "Anime", "Live"]
        var inSentence = ["", "movies", "TV shows", "anime", "live TV"]
        for (var i = 0; i < 5; ++i) {
            compare(text.tagLabels[i], labels[i])
            compare(text.tagInSentence[i], inSentence[i])
        }
    }

    // ---- the status line ----

    function test_status_words_data() {
        return [
            { tag: "not set up", kind: "notSetUp", info: {}, tone: "quiet", mark: "", button: "",
              text: "The add-on store can't be used on this server. That is set up on the server's computer." },
            { tag: "not connected", kind: "notConnected", info: {}, tone: "quiet", mark: "", button: "Set it up",
              text: "The add-on store is not connected yet." },
            { tag: "connecting", kind: "connecting", info: { minutes: -1 }, tone: "busy", mark: "", button: "",
              text: "Connecting to the add-on store. This usually takes a minute or two." },
            { tag: "trying again, no time given", kind: "retrying", info: { minutes: -1 }, tone: "busy", mark: "", button: "",
              text: "The add-on store could not connect yet. It will try again." },
            { tag: "trying again within a minute", kind: "retrying", info: { minutes: 1 }, tone: "busy", mark: "", button: "",
              text: "The add-on store could not connect yet. It tries again within 1 minute." },
            { tag: "trying again within five minutes", kind: "retrying", info: { minutes: 5 }, tone: "busy", mark: "", button: "",
              text: "The add-on store could not connect yet. It tries again within 5 minutes." },
            { tag: "could not connect", kind: "couldNotConnect", info: {}, tone: "red", mark: "", button: "See settings",
              text: "The add-on store could not connect." },
            { tag: "searching", kind: "searching", info: {}, tone: "quiet", mark: "search", button: "",
              text: "Searching…" },
            { tag: "a search that failed", kind: "searchFailed", info: { why: "Could not search. The search ran out." },
              tone: "red", mark: "", button: "Try again", text: "Could not search. The search ran out." },
            { tag: "nothing to say", kind: "", info: {}, tone: "", mark: "", button: "", text: "" },
            { tag: "a kind it does not know", kind: "installing", info: {}, tone: "", mark: "", button: "", text: "" }
        ]
    }
    function test_status_words(data) {
        var line = text.status(data.kind, data.info)
        compare(line.tone, data.tone)
        compare(line.mark, data.mark)
        compare(line.text, data.text)
        compare(line.button, data.button)
    }
    function test_try_again_within() {
        compare(text.tryAgainWithin(1), "It tries again within 1 minute.")
        compare(text.tryAgainWithin(2), "It tries again within 2 minutes.")
        compare(text.tryAgainWithin(5), "It tries again within 5 minutes.")
        compare(text.tryAgainWithin(-1), "It will try again.")
        compare(text.tryAgainWithin(null), "It will try again.")
        compare(text.tryAgainWithin(undefined), "It will try again.")
        compare(text.status("retrying", null).text, "The add-on store could not connect yet. It will try again.")
    }

    // ---- search: empty and failed ----

    function test_nothing_found_words_data() {
        return [
            { tag: "words and a tag", words: "subtitles", label: "Movies", said: "Nothing found for “subtitles” in movies." },
            { tag: "words and the shows tag keeps its capitals", words: "subtitles", label: "TV shows", said: "Nothing found for “subtitles” in TV shows." },
            { tag: "words only", words: "subtitles", label: "", said: "Nothing found for “subtitles”." },
            { tag: "words and all", words: "subtitles", label: "All", said: "Nothing found for “subtitles”." },
            { tag: "words with spaces round them", words: "  subtitles ", label: "", said: "Nothing found for “subtitles”." },
            { tag: "a tag only", words: "", label: "Live", said: "Nothing in live TV yet." },
            { tag: "words and the live tag", words: "radio", label: "Live", said: "Nothing found for “radio” in live TV." },
            { tag: "a label it does not know", words: "radio", label: "Radio Plays", said: "Nothing found for “radio” in radio plays." },
            { tag: "the shows tag only", words: " ", label: "TV shows", said: "Nothing in TV shows yet." },
            { tag: "neither", words: "", label: "", said: "The add-on store has nothing to show yet." },
            { tag: "neither, all", words: "", label: "All", said: "The add-on store has nothing to show yet." }
        ]
    }
    function test_nothing_found_words(data) {
        compare(text.nothingFound(data.words, data.label), data.said)
    }

    function test_search_failure_words_data() {
        return [
            { tag: "not connected", message: "Protected marketplace search is not connected.",
              reason: "The add-on store is not connected right now." },
            { tag: "checks unavailable", message: "Marketplace search checks are unavailable.",
              reason: "The add-on store did not answer in time." },
            { tag: "replaced", message: "Marketplace search was replaced, expired, stopped or is busy. Retry the search.",
              reason: "The search ran out." },
            { tag: "a search it could not take", message: "invalid marketplace search request",
              reason: "The add-on store could not take that search." },
            { tag: "settings not read", message: "Marketplace settings were not a supported response. Reload before editing.",
              reason: "The server's answer could not be read." },
            { tag: "the client's own limit", message: "No answer in time.", reason: "The server did not answer." },
            { tag: "the store's refusal, not the owner", message: "current server owner authorization is required",
              reason: "Only the person who runs this server can do that." },
            { tag: "the store's refusal, not set up", message: "marketplace owner setup is ambiguous; trusted local setup is required",
              reason: "This server needs setting up on its own computer before this can be changed. Ask the person who runs it." },
            { tag: "no answer at all", message: "Connection refused", reason: "The server did not answer." },
            { tag: "a sentence it does not know", message: "something broke", reason: "The server said: “something broke”." },
            { tag: "a sentence with a word a person must not see", message: "The marketplace plugin failed.", reason: "" },
            { tag: "another such sentence", message: "The shop is closed.", reason: "" },
            { tag: "no message", message: "", reason: "" }
        ]
    }
    // The install routes' own sentences and the developer's file's are the app's, never quoted.
    function test_install_route_sentences_have_plain_words_data() {
        return [
            { tag: "the places to install it are busy",
              message: "Target choices are busy, unmanaged, changed or need recovery. Refresh before installing.",
              reason: "Your server is busy with another install, or the copy to install over changed. Check again in a moment." },
            { tag: "the step changed meanwhile",
              message: "Action input, owner, original mutation or current operation changed. Poll the original operation before retrying.",
              reason: "It changed on your server meanwhile." },
            { tag: "the developer's file could not be checked safely",
              message: "The reference could not be verified against protected networking and retained security state. Nothing was installed.",
              reason: "Your server could not reach the add-on store safely just now. Nothing was installed." }
        ]
    }
    function test_install_route_sentences_have_plain_words(data) {
        compare(text.storeReason(data.message), data.reason)
        verify(text.storeReason(data.message).indexOf("The server said") < 0)
        compare(text.storeSentences[data.message], data.reason)
    }
    function test_the_developers_file_says_why_in_the_apps_words() {
        compare(text.fileFailed(failed("The reference could not be verified against protected networking and retained security state. Nothing was installed.")),
                "Could not check it. Your server could not reach the add-on store safely just now. Nothing was installed.")
        compare(text.fileFailed(failed("The marketplace plugin failed.")), "Could not check it.")
    }
    function test_search_failure_words(data) {
        compare(text.storeReason(data.message), data.reason)
        compare(text.readReason(data.message), data.reason)
        compare(text.readReason(failed(data.message)), data.reason)
        compare(text.searchFailed(failed(data.message)), data.reason === "" ? "Could not search." : "Could not search. " + data.reason)
    }

    // ---- the developer's file ----

    function test_file_words_data() {
        return [
            { tag: "title", name: "fileTitle", said: "Install from a developer's file" },
            { tag: "intro", name: "fileIntro", said: "Paste the file the developer gave you (publication.json). Elixir checks its signature, but a signature does not make it safe." },
            { tag: "box label", name: "fileBoxLabel", said: "The developer's file" },
            { tag: "placeholder", name: "filePlaceholder", said: "Paste it here" },
            { tag: "check", name: "fileCheckWords", said: "Check it" },
            { tag: "clear", name: "fileClearWords", said: "Clear" },
            { tag: "slow", name: "fileSlowWords", said: "Still checking. This can take up to two and a half minutes." },
            { tag: "empty", name: "fileEmptyWords", said: "Paste the file first." },
            { tag: "too big", name: "fileTooBigWords", said: "That is too long. A developer's file is at most 64 KB." },
            { tag: "not a file", name: "fileNotFileWords", said: "That is not a developer's file. Paste the whole file, not a link." },
            { tag: "not started", name: "fileNotStartedWords", said: "Could not start the check. Try again in a moment." },
            { tag: "unreadable", name: "fileUnreadableWords", said: "Its check could not be read. Nothing was installed." },
            { tag: "expired", name: "fileExpiredWords", said: "This check has run out. Check it again." },
            { tag: "signed", name: "fileSignedWords", said: "Signature checked. Not reviewed by anyone yet." },
            { tag: "test version", name: "fileTestVersionWords", said: "This is a test version, not a finished one." },
            { tag: "not watched", name: "fileNotWatchedWords", said: "Nobody watches this one for safety problems." },
            { tag: "the server says", name: "serverSaysLabel", said: "What the server says" },
            { tag: "install", name: "fileInstallWords", said: "Install" }
        ]
    }
    function test_file_words(data) {
        compare(text[data.name], data.said)
    }
    function test_file_failures_and_preview_title() {
        compare(text.fileFailed(failed("invalid signed direct reference")), "Could not check it. The signature or the file is not right.")
        compare(text.fileFailed(failed("Marketplace search checks are unavailable.")), "Could not check it. The add-on store did not answer in time.")
        compare(text.fileFailed(failed("Connection refused")), "Could not check it. The server did not answer.")
        compare(text.fileFailed(failed("")), "Could not check it.")
        compare(text.filePreviewTitle({ name: "Subtitle Finder", version: "2.3.1" }), "Subtitle Finder 2.3.1")
        compare(text.filePreviewTitle({ name: "Subtitle Finder", version: "" }), "Subtitle Finder")
        compare(text.filePreviewTitle(null), "")
    }

    // ---- about this add-on ----

    function searchRow(extra) {
        var row = { source: "store", id: "elx:harbour-labs/subtitle-finder@ed25519:AbC", name: "Subtitle Finder", publisher: "Harbour Labs",
                    version: "2.3.1", description: "Finds subtitles for what you watch.\nIn many languages.",
                    tags: cppList(["anime", "movies", "tv"]), supporters: 12, score: 40, capped: false, releaseId: "r1",
                    state: "install", canInstall: true, dimmed: false }
        for (var key in extra) {
            row[key] = extra[key]
        }
        return row
    }
    function test_about_words_data() {
        return [
            { tag: "a search row", row: searchRow({}),
              title: "Subtitle Finder", subtitle: "by Harbour Labs",
              lines: ["Finds subtitles for what you watch.\nIn many languages.", "For movies, TV shows and anime.", "Version 2.3.1",
                      "Checked against its public source when you install it.", "Supported by 12 people who pay for it.",
                      "Its support score is 40. It counts only the servers the store reached."],
              idLabel: "Who signed it", id: "elx:harbour-labs/subtitle-finder@ed25519:AbC",
              idNote: "The name above is the publisher's own word. This long name is what really says who signed it.",
              button: "Install", buttonEnabled: true },
            { tag: "a search row, capped", row: searchRow({ supporters: 4096, capped: true, tags: [], description: "" }),
              title: "Subtitle Finder", subtitle: "by Harbour Labs",
              lines: ["Version 2.3.1", "Checked against its public source when you install it.",
                      "Supported by 4096 or more people who pay for it.",
                      "Its support score is 40. It counts only the servers the store reached."],
              idLabel: "Who signed it", id: "elx:harbour-labs/subtitle-finder@ed25519:AbC",
              idNote: "The name above is the publisher's own word. This long name is what really says who signed it.",
              button: "Install", buttonEnabled: true },
            { tag: "a search row for live TV, one supporter", row: searchRow({ tags: ["live"], supporters: 1, score: null }),
              title: "Subtitle Finder", subtitle: "by Harbour Labs",
              lines: ["Finds subtitles for what you watch.\nIn many languages.", "For live TV.", "Version 2.3.1",
                      "Checked against its public source when you install it.", "Supported by 1 person who pays for it."],
              idLabel: "Who signed it", id: "elx:harbour-labs/subtitle-finder@ed25519:AbC",
              idNote: "The name above is the publisher's own word. This long name is what really says who signed it.",
              button: "Install", buttonEnabled: true },
            { tag: "a dimmed row", row: searchRow({ tags: null, supporters: null, score: null, canInstall: false, dimmed: true, publisher: "" }),
              title: "Subtitle Finder", subtitle: "",
              lines: ["Finds subtitles for what you watch.\nIn many languages.", "Version 2.3.1",
                      "Checked against its public source when you install it.", "Search again to install it."],
              idLabel: "Who signed it", id: "elx:harbour-labs/subtitle-finder@ed25519:AbC",
              idNote: "The name above is the publisher's own word. This long name is what really says who signed it.",
              button: "Install", buttonEnabled: false },
            { tag: "a row installing", row: searchRow({ tags: [], supporters: null, score: null, state: "installing", canInstall: false }),
              title: "Subtitle Finder", subtitle: "by Harbour Labs",
              lines: ["Finds subtitles for what you watch.\nIn many languages.", "Version 2.3.1",
                      "Checked against its public source when you install it."],
              idLabel: "Who signed it", id: "elx:harbour-labs/subtitle-finder@ed25519:AbC",
              idNote: "The name above is the publisher's own word. This long name is what really says who signed it.",
              button: "See steps", buttonEnabled: true },
            { tag: "a list entry", row: { source: "list", id: "standin.registry.trailers", name: "Trailers", version: "1.4.0",
                                          trust: "community", isSet: false, state: "install", canInstall: true },
              title: "Trailers", subtitle: "From a list your server uses",
              lines: ["Version 1.4.0", "Trust: Community"],
              idLabel: "Its full name", id: "standin.registry.trailers", idNote: "",
              button: "Install", buttonEnabled: true },
            { tag: "a set from a list", row: { source: "list", id: "standin.blueprints.media_kit", name: "Media kit", version: "",
                                               trust: "", isSet: true, state: "waiting", canInstall: false },
              title: "Media kit", subtitle: "From a list your server uses",
              lines: ["A set of add-ons. Its plan is shown before anything is set up."],
              idLabel: "Its full name", id: "standin.blueprints.media_kit", idNote: "",
              button: "See steps", buttonEnabled: true },
            { tag: "a set got and not set up yet", row: { source: "list", id: "standin.blueprints.media_kit", name: "Media kit", version: "",
                                                          trust: "", isSet: true, state: "setUp", canInstall: false },
              title: "Media kit", subtitle: "From a list your server uses",
              lines: ["A set of add-ons. Its plan is shown before anything is set up.", "It is on your server, but not set up yet."],
              idLabel: "Its full name", id: "standin.blueprints.media_kit", idNote: "",
              button: "Set it up", buttonEnabled: true },
            { tag: "an entry of Elixir's own", row: { source: "elixir", id: "elixir.modules.nzbget", name: "Usenet downloader",
                                                      version: "1.0.0", isSet: false, state: "install", canInstall: true },
              title: "Usenet downloader", subtitle: "",
              lines: ["Version 1.0.0", "It comes with Elixir."],
              idLabel: "Its full name", id: "elixir.modules.nzbget", idNote: "",
              button: "Install", buttonEnabled: true },
            { tag: "an entry that cannot be installed from here", row: { source: "elixir", id: "elixir.modules.x", name: "X",
                                                      version: "", isSet: false, state: "install", canInstall: false },
              title: "X", subtitle: "", lines: ["It comes with Elixir."],
              idLabel: "Its full name", id: "elixir.modules.x", idNote: "",
              button: "Install", buttonEnabled: false }
        ]
    }
    function test_about_words(data) {
        var about = text.about(data.row)
        compare(about.title, data.title)
        compare(about.subtitle, data.subtitle)
        compare(JSON.stringify(about.lines), JSON.stringify(data.lines))
        compare(about.idLabel, data.idLabel)
        compare(about.id, data.id)
        compare(about.idNote, data.idNote)
        compare(about.button, data.button)
        compare(about.buttonEnabled, data.buttonEnabled)
    }
    function test_about_of_nothing() {
        var about = text.about(null)
        compare(about.title, "")
        compare(about.lines.length, 0)
        compare(about.buttonEnabled, false)
    }
    function test_about_helpers() {
        compare(text.kindsWords(["tv", "movies"]), "For movies and TV shows.")
        compare(text.kindsWords(cppList(["anime"])), "For anime.")
        compare(text.kindsWords(["live"]), "For live TV.")
        compare(text.kindsWords(["movies", "live"]), "For movies and live TV.")
        compare(text.kindsWords(["sports"]), "")
        compare(text.kindsWords([]), "")
        compare(text.kindsWords(null), "")
        compare(text.supportWords(3, false), "Supported by 3 people who pay for it.")
        compare(text.supportWords(1, false), "Supported by 1 person who pays for it.")
        compare(text.supportWords(4096, true), "Supported by 4096 or more people who pay for it.")
        compare(text.scoreWords(7.5), "Its support score is 7.5. It counts only the servers the store reached.")
        compare(text.aboutNotNowWords, "Search again to install it.")
    }

    // ---- small helpers ----

    function test_name_from_id_data() {
        return [
            { tag: "a list's entry", id: "standin.registry.trailers", name: "Trailers" },
            { tag: "underscores", id: "elixir.connectors.prowlarr_public_indexers", name: "Prowlarr public indexers" },
            { tag: "dashes", id: "community/subtitle-finder", name: "Subtitle finder" },
            { tag: "a bare word", id: "trailers", name: "Trailers" },
            { tag: "nothing", id: "", name: "" },
            { tag: "nothing at all", id: null, name: "" }
        ]
    }
    function test_name_from_id(data) {
        compare(text.nameFromId(data.id), data.name)
    }
    function test_list_line_and_set_id() {
        compare(text.listLine({ id: "standin.registry.trailers", version: "1.4.0" }), "Version 1.4.0")
        compare(text.listLine({ id: "standin.registry.trailers", version: "" }), "")
        compare(text.listLine({ id: "standin.blueprints.media_kit", version: "1.0.0" }), "A set of add-ons")
        compare(text.listLine({ id: "x", isSet: true }), "A set of add-ons")
        compare(text.listLine(null), "")
        verify(text.isSetId("standin.blueprints.media_kit"))
        verify(text.isSetId("blueprint.media"))
        verify(!text.isSetId("standin.registry.trailers"))
        verify(!text.isSetId("my.blueprint.x"))
        verify(!text.isSetId(null))
    }
    function test_byte_count() {
        compare(text.byteCount(""), 0)
        compare(text.byteCount("subtitles"), 9)
        compare(text.byteCount("日本"), 6)
        compare(text.byteCount("é"), 2)
        compare(text.byteCount("\uD83D"), 257)
        compare(text.byteCount(null), 0)
    }

    // ---- installing: the head and the steps ----

    function test_install_head_and_steps() {
        compare(text.stepNames.length, 4)
        compare(text.stepNames[0], "Get and check it")
        compare(text.stepNames[1], "Allow what it needs")
        compare(text.stepNames[2], "Set it up")
        compare(text.stepNames[3], "Turn it on")
        compare(text.stepSpoken(1, "done"), "Get and check it, done")
        compare(text.stepSpoken(2, "busy"), "Allow what it needs, working")
        compare(text.stepSpoken(3, "wait"), "Set it up, waits for you")
        compare(text.stepSpoken(4, "fail"), "Turn it on, did not work")
        compare(text.stepSpoken(4, "todo"), "Turn it on, to come")
        compare(text.stepSpoken(9, "todo"), "")
    }

    function views() {
        return {
            main: ["queued", "capturing_target", "selecting_source", "preparing", "awaiting_approval", "staging", "awaiting_setup",
                   "installing", "awaiting_commit", "activating", "cancelling", "activated", "cancelled", "stopped", "recovery_required"],
            preparation: ["preparing", "waiting_for_resources", "downloading", "checking_source", "checking_manifest", "awaiting_approval",
                          "approving", "permission_granted", "archiving", "source_archived", "cancelling", "cancelled", "failed",
                          "cleanup_failed"]
        }
    }
    function view(phase, preparationPhase, extra) {
        var out = { operation_id: "op-1", phase: phase, preparation: preparationPhase === null ? null : { phase: preparationPhase },
                    available_actions: cppList([]), initial_request: { extension_id: "elx:a/b" } }
        for (var key in extra) {
            out[key] = extra[key]
        }
        return out
    }
    function test_install_every_phase_has_words() {
        var all = views()
        compare(all.main.length, 15)
        compare(all.preparation.length, 14)
        for (var i = 0; i < all.main.length; ++i) {
            var said = text.phaseWords(view(all.main[i], null))
            verify(said !== "", all.main[i])
            verify(said.indexOf("_") < 0, all.main[i])
        }
        for (var p = 0; p < all.preparation.length; ++p) {
            var line = text.phaseWords(view("preparing", all.preparation[p]))
            verify(line !== "", all.preparation[p])
            verify(line.indexOf(all.preparation[p]) < 0, all.preparation[p])
        }
        compare(text.phaseWords(view("queued", null)), "Waiting its turn. This can take a few minutes.")
        compare(text.phaseWords(view("capturing_target", null)), "Getting ready. This can take a few minutes.")
        compare(text.phaseWords(view("selecting_source", null)), "Finding a server that shares it. This can take a few minutes.")
        compare(text.phaseWords(view("preparing", null)), "Getting it from another server and checking it. This can take a few minutes.")
        compare(text.phaseWords(view("preparing", "preparing")), "Getting it from another server and checking it. This can take a few minutes.")
        compare(text.phaseWords(view("preparing", "waiting_for_resources")), "Waiting until your server has room for it. This can take a few minutes.")
        compare(text.phaseWords(view("preparing", "downloading")), "Getting it from another server. This can take a few minutes.")
        compare(text.phaseWords(view("preparing", "checking_source")), "Checking it against its public source.")
        compare(text.phaseWords(view("preparing", "checking_source", { initial_request: { direct_reference: { x: 1 } } })), "Checking its signature.")
        compare(text.phaseWords(view("preparing", "checking_manifest")), "Checking what it says it needs.")
        compare(text.phaseWords(view("preparing", "approving")), "Allowed. Getting it ready to set up.")
        compare(text.phaseWords(view("awaiting_approval", "permission_granted")), "Allowed. Getting it ready to set up.")
        compare(text.phaseWords(view("staging", null)), "Getting it ready to set up.")
        compare(text.phaseWords(view("preparing", "archiving")), "Getting it ready to set up.")
        compare(text.phaseWords(view("preparing", "source_archived")), "Getting it ready to set up.")
        compare(text.phaseWords(view("awaiting_setup", null)), "Saving what you gave it.")
        compare(text.phaseWords(view("installing", null)), "Checking the install.")
        compare(text.phaseWords(view("awaiting_commit", null)), "Getting it ready to turn on.")
        compare(text.phaseWords(view("activating", null)), "Turning it on.")
        compare(text.phaseWords(view("cancelling", null)), "Stopping the install.")
        compare(text.phaseWords(view("staging", "cancelling")), "Stopping the install.")
        // A phase the app has no words for: the plain sentence, and the server's name only in Details.
        var odd = view("preparing", "warming_caches")
        compare(text.phaseWords(odd), "Working on a step. This can take a few minutes.")
        // The server's own name of a step is never shown, not even in Details.
        var details = text.detailsOf(odd, { version: "" })
        for (var d = 0; d < details.length; ++d) {
            verify(details[d].id !== "step", "a row for the step's name")
            verify(String(details[d].value).indexOf("warming_caches") < 0, details[d].id)
        }
        // A step that waits for the person has no sentence of progress: the sheet shows its question.
        compare(text.phaseWords(view("awaiting_setup", null, { available_actions: cppList(["setup", "cancel"]) })), "")
        compare(text.phaseWords(view("preparing", "awaiting_approval", { available_actions: cppList(["approve", "cancel"]) })), "")
        compare(text.phaseWords(view("awaiting_commit", null, { available_actions: cppList(["activate"]) })), "")
        compare(text.phaseWords(null), "")
        compare(text.openingWords, "Your server is checking this add-on. This takes a moment.")
        compare(text.stillWorking, "Still working. This can take a while.")
        compare(text.canClose, "You can close this. The install carries on.")
    }

    function test_install_every_permission_has_words() {
        var known = [
            ["network.egress", "Reach the internet", "globe"],
            ["runtime.manage_containers", "Run its own apps on your server", "grid"],
            ["drivers.configure.downloader.torrent", "Set up Elixir's torrent downloader", "download"],
            ["drivers.configure.downloader.nzb", "Set up Elixir's Usenet downloader", "download"],
            ["drivers.configure.indexer.registry", "Choose the sites Elixir searches for downloads", "search"],
            ["drivers.configure.media.manager.movies", "Look after your film library", "film"],
            ["drivers.configure.media.manager.tv", "Look after your TV library", "tv"],
            ["live.catalog.read", "Read live TV listings", "live"],
            ["live.stream.resolve", "Find live TV streams", "live"],
            ["live.artwork.fetch", "Get channel pictures", "live"],
            ["live.network.private", "Reach devices on your home network", "home"]
        ]
        for (var i = 0; i < known.length; ++i) {
            var one = text.permissionWords(known[i][0])
            compare(one.words, known[i][1])
            compare(one.icon, known[i][2])
        }
        var odd = text.permissionWords("telepathy.read")
        compare(odd.words, "Something Elixir has no words for")
        compare(odd.icon, "warning")
        compare(text.ableToLabel, "It will be able to:")
        compare(text.asksForLabel, "It asks for:")
        compare(text.nothingMore, "Nothing more than any add-on can do.")
        compare(text.asksForNothing, "Nothing.")
        compare(text.keyLabel("subtitle_service_key"), "Subtitle service key")
        compare(text.autoUpdates, "Update it by itself when there is a new version")
        compare(text.allowButton, "Allow and continue")
        compare(text.noKeysPermission, "Your account cannot save keys on this server, so it cannot allow this add-on.")
        compare(text.detailsWords, "Details")
        compare(text.detailsLine("2.3.1"), "Version 2.3.1 · the limits it asks for")
        compare(text.detailsLine(""), "The limits it asks for")
        compare(text.detailsFoot, "The limits are what it asks for, not what it uses.")
    }

    function test_install_stage_words_and_count() {
        compare(text.stageLine(3, 8, "start_runtimes"), "3 of 8: starting its apps")
        compare(text.stageLine(1, 8, "install_packages"), "1 of 8: getting its parts")
        compare(text.stageLine(0, 0, ""), "Getting started.")
        compare(text.stageLine(undefined, undefined, undefined), "Getting started.")
        var stages = [["install_packages", "getting its parts"], ["create_instances", "making its apps"],
                      ["start_runtimes", "starting its apps"], ["register_providers", "joining its apps to Elixir"],
                      ["wait_transport", "waiting for its apps to answer"],
                      ["bootstrap_managed_providers", "giving its apps their first settings"],
                      ["wait_runtime_health", "checking its apps are well"], ["apply_wiring", "joining its apps to each other"]]
        for (var i = 0; i < stages.length; ++i) {
            compare(text.stageWords(stages[i][0]), stages[i][1])
        }
        compare(text.stageWords("tune_antenna"), "a step")
        compare(text.stageWords("plan_validation"), "checking what it needs")
        compare(text.setStopped("wait_transport"), "It stopped at waiting for its apps to answer.")
        compare(text.setStopped("plan_validation"), "It stopped at checking what it needs.")
        // A stopped stage's reason: only from a code the app has words for; never the server's detail.
        compare(text.blockedReason("missing_required_secrets"), "A key it needs is missing.")
        compare(text.blockedReason("port_taken"), "")
        compare(text.blockedReason(""), "")
        compare(text.blockedReason(null), "")
        compare(text.blockedReason(undefined), "")
        compare(text.setFailed, "Could not set up its apps.")
        compare(text.setSettingUp("Media kit"), "Media kit is setting up its apps.")
        compare(text.setNote, "This can take a few minutes. You can close this.")
        compare(text.setByItself("Media kit"), "Media kit sets up its apps by itself. Its card on Add-ons shows how it goes.")
        compare(text.planApps, "It will set up these apps:")
        compare(text.planThen, "Then it starts them and joins them to Elixir and to each other.")
        compare(text.planCount(12, 8), "12 steps in 8 stages")
        compare(text.planCount(1, 1), "1 step in 1 stage")
        compare(text.planNeeds, "It needs these first:")
        compare(text.planNeedKey("NZBGeek"), "A key for NZBGeek")
        compare(text.planNeedOther, "Something it needs")
        compare(text.planNeedsLine, "Add them on its page, then try again.")
        compare(text.openItsPage, "Open its page")
    }

    function test_install_keys_and_turning_on_words() {
        compare(text.keysLine("Subtitle Finder", 1), "Subtitle Finder asks for one key.")
        compare(text.keysLine("Subtitle Finder", 3), "Subtitle Finder asks for 3 keys.")
        compare(text.keysLine("Subtitle Finder", 0), "Nothing needs setting up.")
        compare(text.keyPlaceholderNew, "Leave empty to skip")
        compare(text.keyPlaceholderKeep, "Leave empty to keep the saved key")
        compare(text.keyTooLong, "A key is too long. Paste it again.")
        compare(text.readyWords, "Ready to turn on.")
        compare(text.readyLine, "Nothing runs until you turn it on.")
        compare(text.turnOnWords, "Turn on")
    }

    function test_install_notice_table_data() {
        var owner = "Only the person who runs this server can do that."
        return [
            { tag: "not the owner", notice: "Only the current server owner can manage an installation.", kind: "owner", words: owner },
            { tag: "review not enabled", notice: "Installation review is not enabled for this checked listing on this server.", kind: "notReady",
              words: "Your server is not ready to install this." },
            { tag: "another install", notice: "Check or retry the original installation before starting another request.", kind: "oneAtATime",
              words: "One install at a time. This one is still going." },
            { tag: "the name", notice: "Refresh and choose an available target with a name of at most 128 UTF-8 bytes.", kind: "name",
              words: "Choose where to install it again." },
            { tag: "the list moved on", notice: "Search again and choose a checked listing before inspecting installation targets.", kind: "listChanged",
              words: "The store's list has changed since." },
            { tag: "not accepted", notice: "Review the exact developer reference and explicitly accept its unqualified adoption before installing.",
              kind: "consent", words: "Tick “I understand this version is not reviewed.” first." },
            { tag: "reconnect", notice: "Reconnect to the original operation before retrying.", kind: "checkFirst", words: "Check again first." },
            { tag: "reconnect an action", notice: "Reconnect to the original operation before retrying an action.", kind: "checkFirst",
              words: "Check again first." },
            { tag: "review first", notice: "Poll the original permission review before approving.", kind: "moved", words: "That step has moved on." },
            { tag: "keys right to approve", notice: "Secret-management permission is required to approve this extension.", kind: "keys",
              words: "Your account cannot save keys on this server, so it cannot allow this add-on." },
            { tag: "keys right to set up", notice: "Setup needs bounded inputs and current secret-management permission.", kind: "keys",
              words: "Your account cannot save keys on this server, so it cannot allow this add-on." },
            { tag: "a key outside", notice: "A setup key is outside the original permission review.", kind: "moved", words: "That step has moved on." },
            { tag: "a key too long", notice: "Each setup value must be a string of at most 64 KiB.", kind: "tooLong", words: "A key is too long. Paste it again." },
            { tag: "set-up too long", notice: "Setup exceeds the 1 MiB request bound.", kind: "tooLong", words: "A key is too long. Paste it again." },
            { tag: "set-up not offered", notice: "Setup is not available. Poll the original operation.", kind: "moved", words: "That step has moved on." },
            { tag: "action not offered", notice: "This action is not currently available. Poll the original operation.", kind: "moved",
              words: "That step has moved on." },
            { tag: "changed input", notice: "Retry the original decision or cancel before changing its input.", kind: "retryFirst",
              words: "Try the last step again first, or stop the install." },
            { tag: "set-up again", notice: "Check status, or re-enter the exact original setup values to retry. Secret values are not cached.",
              kind: "typeAgain", words: "Type the key again, then press Continue." },
            { tag: "targets unreadable", notice: "Installation targets were not supported. Refresh before choosing a target.", kind: "unreadable",
              words: "The server's answer could not be read." },
            { tag: "current unreadable", notice: "Current installation response was not supported.", kind: "unreadable",
              words: "The server's answer could not be read." },
            { tag: "status unreadable", notice: "Installation status was not supported. Retry the original operation.", kind: "unreadable",
              words: "The server's answer could not be read." },
            { tag: "start receipt unreadable", notice: "Start acknowledgement was not supported. Check the original operation before retrying.",
              kind: "unreadable", words: "The server's answer could not be read." },
            { tag: "action receipt unreadable", notice: "Action acknowledgement was not supported. Check the original operation before retrying.",
              kind: "unreadable", words: "The server's answer could not be read." },
            { tag: "status not confirmed", notice: "Installation status was not confirmed. The server operation may still be running.",
              kind: "failed", words: "" },
            { tag: "start not confirmed", notice: "Start was not confirmed. Check current status or retry the original request; it may already be running.",
              kind: "failed", words: "" },
            { tag: "action not confirmed", notice: "Action was not confirmed. Check status or retry the original request; it may already have been handled.",
              kind: "failed", words: "" },
            { tag: "targets not confirmed", notice: "Target checks were not confirmed. No installation was requested.", kind: "failed", words: "" },
            { tag: "a sentence it does not know", notice: "The moon is full.", kind: "other", words: "" },
            { tag: "no notice", notice: "", kind: "", words: "" }
        ]
    }
    function test_install_notice_table(data) {
        var said = text.installNotice(data.notice)
        compare(said.kind, data.kind)
        compare(said.words, data.words)
    }

    function test_install_done_lines() {
        var one = [{ name: "network.egress", words: "Reach the internet", icon: "globe" }]
        var two = cppList([one[0], { name: "live.catalog.read", words: "Read live TV listings", icon: "live" }])
        compare(text.doneLineOf(1, { kind: "store" }), "Checked against its public source")
        compare(text.doneLineOf(1, { kind: "direct" }), "Signature checked")
        compare(text.doneLineOf(1, { kind: "list" }), "Got it")
        compare(text.doneLineOf(1, { kind: "listSet" }), "Got it")
        compare(text.doneLineOf(2, { kind: "store", abilities: one }), "Allowed to reach the internet")
        compare(text.doneLineOf(2, { kind: "store", abilities: two }), "Allowed")
        // One thing the app has no words for is not put into a sentence.
        compare(text.doneLineOf(2, { kind: "store", abilities: [{ words: text.noWordsFor }] }), "Allowed")
        compare(text.doneLineOf(2, { kind: "store", abilities: [text.permissionWords("telepathy.read")] }), "Allowed")
        compare(text.doneLineOf(2, { kind: "store", abilities: [] }), "Nothing to allow")
        compare(text.doneLineOf(2, { kind: "store" }), "Nothing to allow")
        compare(text.doneLineOf(2, { kind: "listSet" }), "Allowed")
        compare(text.doneLineOf(3, { kind: "store", keysAsked: 0, keysTyped: 0 }), "Nothing to set up")
        compare(text.doneLineOf(3, { kind: "store", keysAsked: 1, keysTyped: 1 }), "Key saved")
        compare(text.doneLineOf(3, { kind: "store", keysAsked: 3, keysTyped: 3 }), "Keys saved")
        compare(text.doneLineOf(3, { kind: "store", keysAsked: 3, keysTyped: 1 }), "Some keys saved")
        compare(text.doneLineOf(3, { kind: "store", keysAsked: 2, keysTyped: 0 }), "No key given")
        compare(text.doneLineOf(3, { kind: "listSet" }), "Its apps are set up")
        compare(text.doneLineOf(4, { kind: "store" }), "On")
        compare(text.doneLineOf(5, { kind: "store" }), "")
        compare(text.doneLineOf(1, null), "Checked against its public source")
    }

    function test_install_details() {
        var full = view("awaiting_approval", "awaiting_approval", {
            review: { scope: { runtime_profile: "source-js-v1",
                               permissions: cppList(["network.egress", "telepathy.read"]), secret_keys: cppList([]),
                               runtime: { memory_bytes: 536870912, cpu_millicores: 500, pids: 64, state_bytes: 104857600,
                                          temporary_mounts: cppList([{ path: "/tmp", bytes: 67108864 }, { path: "/cache", bytes: 33554432 }]) } } }
        })
        var rows = text.detailsOf(full, { version: "2.3.1", previewId: "" })
        var byId = {}
        for (var i = 0; i < rows.length; ++i) {
            byId[rows[i].id] = rows[i]
        }
        compare(byId.version.label, "Version"); compare(byId.version.value, "2.3.1")
        compare(byId.kind.label, "What it is"); compare(byId.kind.value, "Runs its own code")
        compare(byId.memory.label, "Memory"); compare(byId.memory.value, "Up to 512 MB")
        compare(byId.processor.label, "Processor"); compare(byId.processor.value, "Up to 0.5 of one core")
        function processor(millicores) {
            var found = text.detailsOf(view("awaiting_approval", "awaiting_approval", {
                review: { scope: { runtime_profile: "source-js-v1", permissions: [], secret_keys: [],
                                   runtime: { cpu_millicores: millicores } } } }), {})
            for (var r = 0; r < found.length; ++r) {
                if (found[r].id === "processor") {
                    return found[r].value
                }
            }
            return ""
        }
        compare(processor(250), "Up to 0.25 of one core")
        compare(processor(1000), "Up to 1 core")
        compare(processor(1500), "Up to 1.5 cores")
        compare(processor(2000), "Up to 2 cores")
        compare(byId.savedData.label, "Saved data"); compare(byId.savedData.value, "Up to 100 MB")
        compare(byId.scratch.label, "Scratch space"); compare(byId.scratch.value, "Up to 96 MB")
        compare(byId.source.label, "Where it came from"); compare(byId.source.value, "The add-on store")
        compare(byId["unknown:telepathy.read"].label, "Your server calls it")
        compare(byId["unknown:telepathy.read"].value, "telepathy.read")
        verify(byId["unknown:network.egress"] === undefined)
        compare(rows[0].id, "version")

        // Settings only, a developer's file, no saved data, no version.
        var plain = view("preparing", "preparing", {
            initial_request: { direct_reference: { x: 1 } },
            review: { scope: { runtime_profile: "declarative-v1", permissions: [], secret_keys: [], runtime: null } }
        })
        var few = text.detailsOf(plain, { version: "", previewId: "p1" })
        var ids = few.map(function(row) { return row.id })
        compare(JSON.stringify(ids), JSON.stringify(["kind", "source"]))
        compare(few[0].value, "Settings only, no code of its own")
        compare(few[1].value, "A developer's file")
        compare(text.detailsOf(view("preparing", null, { review: { scope: { runtime_profile: "reproducible-v1" } } }), {})[0].value,
                "Runs its own code, built from its public source")
        compare(text.detailsOf(view("preparing", null, { review: { scope: { runtime_profile: "wasm-v9" } } }), {})[0].value,
                "Something Elixir has no words for")
        compare(text.detailsOf(null, null).length, 0)

        // A set's apps, without the words a person must not see.
        var set = view("awaiting_approval", null, {
            review: { scope: { runtime_profile: "reproducible-v1", permissions: [], secret_keys: [], runtime: null },
                      stack: cppList([
                          { member: "sonarr", name: "Sonarr", image: "ghcr.io/example/sonarr@sha256:0123456789abcdef0123", folders: cppList(["{downloads}", "{media}/tv"]), web_port: 8989 },
                          { member: "helper", name: "Helper", image: "docker.io/library/helper", folders: [], web_port: null }
                      ]) }
        })
        var apps = text.detailsOf(set, {}).filter(function(row) { return row.id.indexOf("app:") === 0 })
        compare(apps.length, 2)
        compare(apps[0].label, "Sonarr")
        compare(apps[0].value, "ghcr.io/example/sonarr · fingerprint 0123456789ab… · folders: Downloads, Media library: tv · its own web page, through Elixir")
        compare(apps[1].label, "Helper")
        compare(apps[1].value, "docker.io/library/helper · no folders")
        for (var a = 0; a < apps.length; ++a) {
            verify(!/container|runtime|image registry/i.test(apps[a].value), apps[a].value)
        }
    }

    function test_install_failed_and_refused_words() {
        compare(text.failWordsOf(1), "Could not get it.")
        compare(text.failWordsOf(2), "Could not allow it.")
        compare(text.failWordsOf(3), "Could not set it up.")
        compare(text.failWordsOf(4), "Could not turn it on.")
        compare(text.downloadFailedLine, "No server that shares it could be reached, or the copy did not match its public source. Nothing was installed.")
        compare(text.serverWentWrong, "Something went wrong on the server.")
        compare(text.stopThenRetry, "Something went wrong on the server. Stop the install, then try again.")
        // One wording with the app's own sentence for an error of the server.
        compare(text.serverWentWrong, Plain.reason("Service Unavailable"))
        compare(text.stopFailed, "Could not stop the install.")
        compare(text.mayStillWork, "It may still work. Turn it on, or stop the install.")
        compare(text.tryThisStep, "Try this step again")
        compare(text.startFailed, "Could not start the install.")
        compare(text.notTaking, "Your server is not taking installs right now.")
        compare(text.notTakingLine, "It may be busy with another one, or its add-on store has stopped until the server restarts.")
        compare(text.stillYou, "Your server could not confirm it is still you.")
        compare(text.stillYouLine, "Check again. If this stays, close this and open the install again from the add-on store.")
        compare(text.turnedDown(2), "Your server turned that down. Try again.")
        compare(text.turnedDown(3), "Your server turned that down. Type the key again, then press Continue.")
        compare(text.typeAgain, "Type the key again, then press Continue.")
        compare(text.movedOn, "That step has moved on.")
        compare(text.notSentWords, "Could not send that. Try again.")
        compare(text.notReady, "Your server is not ready to install this.")
        compare(text.notReadyLine, "It may need a minute more, or it is not set up to install from the add-on store.")
        compare(text.listChanged, "The store's list has changed since.")
        compare(text.listChangedLine, "Search again, then press Install.")
        compare(text.noSource, "It cannot be installed from here.")
        compare(text.noSourceLine, "The list gives no place to get it from.")
        compare(text.lostWords, "Your server no longer has this install.")
        compare(text.lostLine, "It may have restarted. Look at Add-ons to see what it holds.")
        var owner = text.refusedWords("owner")
        compare(owner.text, "Add-ons are looked after by the person who runs this server.")
        compare(owner.line, "Ask them if you want something added.")
        compare(owner.code, "")
        var setUp = text.refusedWords("setUp")
        compare(setUp.text, "This server cannot tell yet who runs it.")
        compare(setUp.code, "marketplace-owner-setup")
        compare(text.refusedWords("set-up").text, setUp.text)
        compare(text.refusedWords("other").text, "")
    }

    function test_install_stopped_words() {
        compare(text.stoppedWords, "This install was stopped.")
        compare(text.stoppedLine, "Nothing new was turned on.")
        verify(!("endedWords" in text))
        verify(!("endedLine" in text))
    }

    function test_install_question_buttons_and_choosing() {
        compare(text.cancelInstall, "Cancel install")
        compare(text.stopQuestion.title, "Stop this install?")
        compare(text.stopQuestion.message, "Anything already turned on stays.")
        compare(text.stopQuestion.cancelText, "Keep installing")
        compare(text.stopQuestion.confirmText, "Stop install")
        compare(text.stopQuestion.destructive, true)
        compare(text.doneWords, "Done")
        compare(text.openIt, "Open it")
        compare(text.installedTitle("Subtitle Finder"), "Subtitle Finder is installed.")
        compare(text.installedLine, "It shows with your other add-ons.")
        // An add-on from a list that still needs setting up, when its card gives no sentence.
        compare(text.needsSetUpLine, "It needs setting up. Open it to finish.")
        compare(text.whereLabel, "Where to install it")
        compare(text.asNew, "As a new add-on")
        compare(text.inPlaceOf("Subtitles"), "In place of Subtitles")
        compare(text.nameLabel, "Name")
        compare(text.nameEmpty, "Give it a name.")
        compare(text.nameLong, "Use a shorter name.")
        compare(text.nameOdd, "Use letters, numbers and spaces.")
        compare(text.moreCopies, "More copies")
        compare(text.firstCopies, "First copies")
        compare(text.consentWords, "I understand this version is not reviewed.")
        compare(text.consentLine, "A signature says who made it. It does not say the code is safe.")
        compare(text.oneAtATime, "One install at a time. This one is still going.")
        compare(text.trying, "Could not check. Trying again.")
    }

    // A copy to install over is said by its name; when another copy has the same name, by its
    // name with the first eight characters of its id, as the older install pane said every copy.
    function test_copy_words_data() {
        return [
            { tag: "one of its name", name: "Subtitles", id: "3f9a1c2e-77aa-4b1c-9d00-1234567890ab", tellApart: false,
              words: "Subtitles" },
            { tag: "told apart", name: "Subtitles", id: "3f9a1c2e-77aa-4b1c-9d00-1234567890ab", tellApart: true,
              words: "Subtitles · 3f9a1c2e" },
            { tag: "told apart, a short id", name: "Subtitles", id: "a1b2", tellApart: true, words: "Subtitles · a1b2" },
            { tag: "told apart, no id", name: "Subtitles", id: "", tellApart: true, words: "Subtitles" },
            { tag: "told apart, an id of nothing", name: "Subtitles", id: null, tellApart: true, words: "Subtitles" },
            { tag: "asked as not a yes", name: "Subtitles", id: "3f9a1c2e-77aa", tellApart: "yes", words: "Subtitles" },
            { tag: "no name, told apart", name: undefined, id: "3f9a1c2e-77aa", tellApart: true, words: "3f9a1c2e" },
            { tag: "a name of spaces, told apart", name: "  ", id: "3f9a1c2e-77aa", tellApart: true, words: "3f9a1c2e" }
        ]
    }
    function test_copy_words(data) {
        compare(text.copyWords(data.name, data.id, data.tellApart), data.words)
    }
    function test_copy_words_in_the_choice() {
        compare(text.inPlaceOf(text.copyWords("Subtitles", "3f9a1c2e-77aa-4b1c-9d00-1234567890ab", true)),
                "In place of Subtitles · 3f9a1c2e")
        compare(text.inPlaceOf(text.copyWords("Subtitles", "3f9a1c2e-77aa-4b1c-9d00-1234567890ab", false)),
                "In place of Subtitles")
    }

    // A set from a list that the server has got and that is not set up yet: its row offers
    // "Set it up", and says so to a screen reader; About offers the same.
    function test_a_row_got_and_not_set_up() {
        compare(text.setUpRowWords, "Set it up")
        compare(text.notSetUpRowWords, "Not set up yet")
        compare(text.setUpFor("Media kit"), "Set up Media kit")
        compare(text.rowName("Media kit", text.notSetUpRowWords), "Media kit, Not set up yet")
        compare(text.notSetUpLine, "It is on your server, but not set up yet.")
    }

    // The end of a set opened by "Set it up": it was set up, not installed.
    function test_set_up_words() {
        compare(text.setUpTitle("Media kit"), "Media kit is set up.")
        compare(text.setUpFor("Media kit"), "Set up Media kit")
        compare(text.installedLine, "It shows with your other add-ons.")
    }

    // ---- the one line of a running install ----

    function test_install_line_of_installs_data() {
        var rows = []
        var busy = ["opening", "readying", "starting", "working", "stopping", "setRun"]
        for (var i = 0; i < busy.length; ++i) {
            rows.push({ tag: busy[i], unfinished: true, endUnseen: false, state: busy[i], text: "Installing Subtitle Finder", tone: "busy" })
        }
        rows.push({ tag: "waiting", unfinished: true, endUnseen: false, state: "waiting", text: "Installing Subtitle Finder", tone: "needs" })
        rows.push({ tag: "choosing", unfinished: true, endUnseen: false, state: "choosing", text: "Installing Subtitle Finder", tone: "needs" })
        rows.push({ tag: "failed", unfinished: true, endUnseen: false, state: "failed", text: "Could not install Subtitle Finder", tone: "bad" })
        // Opened by "Set it up": a set already got is only set up, and the line says so.
        rows.push({ tag: "failed, set up only", unfinished: true, endUnseen: false, state: "failed", setUpOnly: true,
                    text: "Could not set up Subtitle Finder", tone: "bad" })
        // Failed, but no step is known to have failed: the install may still be going on, so the
        // line keeps saying it is being installed, in red.
        rows.push({ tag: "failed, may still go", unfinished: true, endUnseen: false, state: "failed", mayStillGo: true,
                    text: "Installing Subtitle Finder", tone: "bad" })
        rows.push({ tag: "failed, may still go, set up only", unfinished: true, endUnseen: false, state: "failed",
                    mayStillGo: true, setUpOnly: true, text: "Setting up Subtitle Finder", tone: "bad" })
        // A set's run that stopped did fail, whatever else is said.
        rows.push({ tag: "set run stopped, may still go", unfinished: true, endUnseen: false, state: "setRun", setFailed: true,
                    mayStillGo: true, text: "Could not set up Subtitle Finder", tone: "bad" })
        rows.push({ tag: "waiting, set up only", unfinished: true, endUnseen: false, state: "waiting", setUpOnly: true,
                    text: "Setting up Subtitle Finder", tone: "needs" })
        rows.push({ tag: "working, set up only", unfinished: true, endUnseen: false, state: "working", setUpOnly: true,
                    text: "Setting up Subtitle Finder", tone: "busy" })
        rows.push({ tag: "installed, unseen, set up only", unfinished: false, endUnseen: true, state: "installed", setUpOnly: true,
                    text: "Subtitle Finder is set up", tone: "good" })
        // A set's run that stopped keeps its state, and the line says it could not be set up.
        rows.push({ tag: "set run stopped", unfinished: true, endUnseen: false, state: "setRun", setFailed: true,
                    text: "Could not set up Subtitle Finder", tone: "bad" })
        rows.push({ tag: "set run going", unfinished: true, endUnseen: false, state: "setRun", setFailed: false,
                    text: "Installing Subtitle Finder", tone: "busy" })
        // A stopped run is only read while the set runs.
        rows.push({ tag: "set failed, not running", unfinished: true, endUnseen: false, state: "working", setFailed: true,
                    text: "Installing Subtitle Finder", tone: "busy" })
        rows.push({ tag: "installed, unseen", unfinished: false, endUnseen: true, state: "installed", text: "Subtitle Finder is installed", tone: "good" })
        rows.push({ tag: "stopped, unseen", unfinished: false, endUnseen: true, state: "stopped", text: "Subtitle Finder was not installed", tone: "quiet" })
        rows.push({ tag: "ended, unseen", unfinished: false, endUnseen: true, state: "ended", text: "Subtitle Finder was not installed", tone: "quiet" })
        rows.push({ tag: "not ready", unfinished: false, endUnseen: false, state: "notReady", text: "", tone: "" })
        rows.push({ tag: "lost", unfinished: false, endUnseen: false, state: "lost", text: "", tone: "" })
        rows.push({ tag: "an end already seen", unfinished: false, endUnseen: false, state: "installed", text: "", tone: "" })
        rows.push({ tag: "idle", unfinished: false, endUnseen: false, state: "idle", text: "", tone: "" })
        return rows
    }
    function test_install_line_of_installs(data) {
        var installs = { unfinished: data.unfinished, endUnseen: data.endUnseen, state: data.state, name: "Subtitle Finder",
                         setUpOnly: data.setUpOnly === true, setFailed: data.setFailed === true,
                         mayStillGo: data.mayStillGo === true }
        var line = text.lineOf(installs)
        compare(line.text, data.text)
        compare(line.tone, data.tone)
    }
    function test_install_line_of_nothing() {
        compare(text.lineOf(null).text, "")
        compare(text.lineOf(undefined).tone, "")
        // The add-on pages' own line of a card is another function, on another object.
        compare(text.addons.lineOf({ manifest_json: { description: "Finds subtitles." } }), "Finds subtitles.")
    }

    // ---- Settings: the rows and the status ----

    function test_settings_words() {
        compare(text.vpnTitle, "Connect the store safely")
        compare(text.firstVpnHelp, "Uses Cloudflare's free VPN, only for the add-on store. You agree to Cloudflare's terms when you turn it on.")
        compare(text.helpTitle, "Help run the store for others")
        compare(text.helpHelp, "Your server shares add-ons with other servers when your internet allows it.")
        compare(text.limitTitle, "Your internet has a data limit")
        compare(text.limitHelp, "With a limit, or if you are not sure, your server never helps by itself.")
        compare(text.whatThisMeans, "What this means")
        compare(JSON.stringify(text.helpChoices), JSON.stringify(["Off", "Automatic"]))
        compare(JSON.stringify(text.limitChoices), JSON.stringify(["Not sure", "No", "Yes"]))
        compare(text.alwaysOnLine, "Set to always on at the server.")
        compare(text.connectedWord, "Connected")
        compare(text.connectingWord, "Connecting")
        compare(text.agreeAgainWord, "Agree again")
        compare(text.helpingNowWord, "Helping now")
        compare(text.useFileButton, "Use your own VPN file…")
        compare(text.replaceFileButton, "Replace…")
        compare(text.fileSavedLine, "Your VPN file is saved.")
        compare(text.tryConnectingAgain, "Try connecting again")
        compare(text.tryingWords, "Trying…")
        compare(text.detailsOpen, "Hide details")
        compare(text.detailsClosed, "Show details")
        compare(text.notForThisAccount, "This account cannot change the add-on store's settings.")
        compare(text.couldNotCheckNow, "Could not check just now. This shows what it last knew.")
        compare(text.couldNotSave, "Could not save.")
        compare(text.stillSaving, "Still saving. This can take a moment.")
        compare(text.tryInAMoment, "Try again in a moment.")
        compare(text.changedElsewhere, "These choices were changed somewhere else. They show as they are now; change it again if you still want to.")
        compare(text.vpnCouldNot, "Could not change the safe connection.")
        compare(text.vpnNotConfirmed, "The server did not confirm the change. It shows as it is now.")
        compare(text.retryCouldNot, "Could not ask the server to connect again.")
        compare(text.retryNotConfirmed, "The server did not say whether it will try.")
        compare(text.nothingToRetry, "Nothing on the server is set to connect it right now. Check the server's computer.")
        compare(text.fileCouldNot, "Could not save the VPN file.")
        compare(text.fileNotConfirmed, "The server did not confirm the file. Check the server before you try again.")
        compare(text.fileEmpty, "Paste the VPN file first.")
        compare(text.fileTooLarge, "This file is too large to be a VPN file.")
        compare(text.fileCannotUse, "This file cannot be used.")
        // The status row's word when the first read failed. The download apps keep their own words.
        compare(text.couldNotCheckWord, "Could not check")
        verify(!("downloadAppsLoading" in text))
    }

    function test_the_others_row_of_a_store_that_is_not_set_up() {
        compare(text.othersWaitingWords, "Add-ons from other people show here once the store is connected.")
        compare(text.othersNotSetUpWords, "Add-ons from other people show here once the store is set up.")
    }

    // The minutes until the server tries again, counted one way for the store's page and Settings.
    function test_retry_minutes_data() {
        function startup(owner, seconds) {
            return { configured: true, retry_owner_present: owner, retry_after_seconds: seconds }
        }
        return [
            { tag: "failed, thirty seconds", status: "failed", startup: startup(true, 30), minutes: 1 },
            { tag: "stopped, ninety seconds", status: "stopped", startup: startup(true, 90), minutes: 2 },
            { tag: "failed, no wait", status: "failed", startup: startup(true, 0), minutes: 1 },
            { tag: "failed, five minutes", status: "failed", startup: startup(true, 300), minutes: 5 },
            { tag: "failed, longer than five minutes", status: "failed", startup: startup(true, 400), minutes: -1 },
            { tag: "failed, a time below nothing", status: "failed", startup: startup(true, -5), minutes: -1 },
            { tag: "failed, no time", status: "failed", startup: startup(true, null), minutes: -1 },
            { tag: "starting", status: "starting", startup: startup(true, 12), minutes: -1 },
            { tag: "not connected", status: "not_connected", startup: startup(true, 12), minutes: -1 },
            { tag: "no start-up block", status: "failed", startup: null, minutes: -1 },
            { tag: "a time that is not a number", status: "failed", startup: startup(true, "30"), minutes: -1 }
        ]
    }
    function test_retry_minutes(data) {
        compare(text.retryMinutes(data.status, data.startup), data.minutes)
    }

    function test_connection_words_data() {
        var conf = { configured: true, retry_owner_present: false, retry_after_seconds: null }
        function startup(owner, seconds) {
            return { configured: true, retry_owner_present: owner, retry_after_seconds: seconds }
        }
        return [
            { tag: "not set up here", view: { fresh: true, configured: false, running: "not_connected", startup: conf, revision: 0 },
              word: "Not set up here", tone: "quiet", line: "This server is not set up to run the add-on store. That is done on the server's computer." },
            { tag: "could not check", view: { fresh: false, configured: true, running: "unknown", startup: null, revision: 3 },
              word: "Could not check", tone: "quiet", line: "Could not check just now. This shows what it last knew." },
            { tag: "connected", view: { fresh: true, configured: true, running: "running", startup: conf, revision: 3 },
              word: "Connected", tone: "good", line: "" },
            { tag: "choices never saved", view: { fresh: true, configured: true, running: "not_connected", startup: startup(true, 30), revision: 0 },
              word: "Not connected", tone: "quiet", line: "It connects once your choices below are saved." },
            { tag: "starting", view: { fresh: true, configured: true, running: "starting", startup: conf, revision: 3 },
              word: "Connecting", tone: "busy", line: "Connecting to the other servers." },
            { tag: "applying", view: { fresh: true, configured: true, running: "applying", startup: conf, revision: 3 },
              word: "Connecting", tone: "busy", line: "Connecting to the other servers." },
            { tag: "waiting for protection", view: { fresh: true, configured: true, running: "waiting_for_protection", startup: conf, revision: 3 },
              word: "Connecting", tone: "busy", line: "Connecting to the other servers." },
            { tag: "failed, the server tries again in thirty seconds", view: { fresh: true, configured: true, running: "failed", startup: startup(true, 30), revision: 3 },
              word: "Connecting", tone: "busy", line: "It tries again within 1 minute." },
            { tag: "stopped, the server tries again in ninety seconds", view: { fresh: true, configured: true, running: "stopped", startup: startup(true, 90), revision: 3 },
              word: "Connecting", tone: "busy", line: "It tries again within 2 minutes." },
            { tag: "not connected, the server tries again, no time given", view: { fresh: true, configured: true, running: "not_connected", startup: startup(true, null), revision: 3 },
              word: "Connecting", tone: "busy", line: "It will try again." },
            { tag: "failed, the server tries again after more than five minutes", view: { fresh: true, configured: true, running: "failed", startup: startup(true, 400), revision: 3 },
              word: "Connecting", tone: "busy", line: "It will try again." },
            { tag: "starting, with a time to try again", view: { fresh: true, configured: true, running: "starting", startup: startup(true, 12), revision: 3 },
              word: "Connecting", tone: "busy", line: "Connecting to the other servers." },
            { tag: "not connected, the server tries again with a time", view: { fresh: true, configured: true, running: "not_connected", startup: startup(true, 12), revision: 3 },
              word: "Connecting", tone: "busy", line: "It will try again." },
            { tag: "not connected", view: { fresh: true, configured: true, running: "not_connected", startup: conf, revision: 3 },
              word: "Not connected", tone: "quiet", line: "Nothing on the server is trying to connect it. Check the server's computer." },
            { tag: "stopping", view: { fresh: true, configured: true, running: "stopping", startup: conf, revision: 3 },
              word: "Stopped", tone: "quiet", line: "The add-on store has stopped on the server." },
            { tag: "stopped", view: { fresh: true, configured: true, running: "stopped", startup: conf, revision: 3 },
              word: "Stopped", tone: "quiet", line: "The add-on store has stopped on the server." },
            { tag: "failed", view: { fresh: true, configured: true, running: "failed", startup: conf, revision: 3 },
              word: "Not working", tone: "bad", line: "The add-on store could not start its safe connection." },
            { tag: "anything else", view: { fresh: true, configured: true, running: "unknown", startup: conf, revision: 3 },
              word: "Not known", tone: "quiet", line: "" }
        ]
    }
    function test_connection_words(data) {
        var said = text.connectionWords(data.view)
        compare(said.word, data.word)
        compare(said.tone, data.tone)
        compare(said.line, data.line)
    }

    function test_vpn_status_data() {
        return [
            { tag: "not fresh", view: { vpnOn: true, vpnAgreed: true, running: "running", fresh: false }, word: "", tone: "quiet" },
            { tag: "connected", view: { vpnOn: true, vpnAgreed: true, running: "running", fresh: true }, word: "Connected", tone: "good" },
            { tag: "connecting", view: { vpnOn: true, vpnAgreed: true, running: "starting", fresh: true }, word: "Connecting", tone: "busy" },
            { tag: "agree again", view: { vpnOn: true, vpnAgreed: false, running: "stopped", fresh: true }, word: "Agree again", tone: "attention" },
            { tag: "off", view: { vpnOn: false, vpnAgreed: false, running: "running", fresh: true }, word: "", tone: "" }
        ]
    }
    function test_vpn_status(data) {
        var said = text.vpnStatus(data.view)
        compare(said.word, data.word)
        compare(said.tone, data.tone)
    }

    function participation(roles, sharing, catalog) {
        return { phase: "running", participation: { applied_roles: roles, package_sharing_active: sharing, catalog: catalog } }
    }
    function test_help_status_data() {
        var on = participation({ consumer: true, catalog: true, routing: false }, false, null)
        var routing = participation({ consumer: true, catalog: false, routing: true }, false, null)
        var sharing = participation({ consumer: true, catalog: false, routing: false }, true, null)
        var none = participation({ consumer: true, catalog: false, routing: false }, false, null)
        return [
            { tag: "helping with the list", view: { contribution: "auto", applied: true, runtime: on, fresh: true }, word: "Helping now", tone: "good" },
            { tag: "helping with requests", view: { contribution: "on", applied: true, runtime: routing, fresh: true }, word: "Helping now", tone: "good" },
            { tag: "helping with files", view: { contribution: "auto", applied: true, runtime: sharing, fresh: true }, word: "Helping now", tone: "good" },
            { tag: "off", view: { contribution: "off", applied: true, runtime: on, fresh: true }, word: "", tone: "" },
            { tag: "not applied", view: { contribution: "auto", applied: false, runtime: on, fresh: true }, word: "", tone: "" },
            { tag: "not fresh", view: { contribution: "auto", applied: true, runtime: on, fresh: false }, word: "", tone: "" },
            { tag: "only getting", view: { contribution: "auto", applied: true, runtime: none, fresh: true }, word: "", tone: "" },
            { tag: "not running", view: { contribution: "auto", applied: true, runtime: { participation: null }, fresh: true }, word: "", tone: "" }
        ]
    }
    function test_help_status(data) {
        var said = text.helpStatus(data.view)
        compare(said.word, data.word)
        compare(said.tone, data.tone)
    }

    function test_details_rows_data() {
        var roles = { consumer: true, catalog: false, routing: true }
        function catalog(phase, observed, lastPage) {
            return { phase: phase, observed_seconds: observed, last_peer_page_seconds: lastPage, last_peer_scan_seconds: null }
        }
        return [
            { tag: "refreshing", view: { runtime: participation(roles, false, catalog("refreshing", 4, 12)), applied: true, fresh: true },
              values: ["On", "Off", "On", "Off", "Yes", "Being brought up to date", "12 seconds ago"] },
            { tag: "waiting, one second", view: { runtime: participation(roles, true, catalog("waiting", 30, 1)), applied: false, fresh: true },
              values: ["On", "Off", "On", "On", "Not yet", "Up to date, waiting for the next look", "1 second ago"] },
            { tag: "waiting, not seen lately", view: { runtime: participation(roles, false, catalog("waiting", 31, null)), applied: true, fresh: true },
              values: ["On", "Off", "On", "Off", "Yes", "Not known right now", "None yet"] },
            { tag: "refreshing, never seen", view: { runtime: participation(roles, false, catalog("refreshing", null, null)), applied: true, fresh: true },
              values: ["On", "Off", "On", "Off", "Yes", "Not known right now", "None yet"] },
            { tag: "paused", view: { runtime: participation(roles, false, catalog("paused", 2, 3)), applied: true, fresh: true },
              values: ["On", "Off", "On", "Off", "Yes", "Paused for now", "3 seconds ago"] },
            { tag: "not started", view: { runtime: participation(roles, false, catalog("not_started", 2, null)), applied: true, fresh: true },
              values: ["On", "Off", "On", "Off", "Yes", "Not started yet", "None yet"] },
            { tag: "unavailable", view: { runtime: participation(roles, false, catalog("unavailable", 2, null)), applied: true, fresh: true },
              values: ["On", "Off", "On", "Off", "Yes", "Not known right now", "None yet"] },
            { tag: "unsupported", view: { runtime: participation(roles, false, catalog("unsupported", 2, null)), applied: true, fresh: true },
              values: ["On", "Off", "On", "Off", "Yes", "Not looked after here", "None yet"] },
            { tag: "no catalogue, no roles", view: { runtime: participation(null, false, null), applied: true, fresh: true },
              values: ["Not known", "Not known", "Not known", "Off", "Yes", "Not reported", "Not reported"] },
            { tag: "not running", view: { runtime: { phase: "stopped", participation: null }, applied: false, fresh: true },
              values: ["Not running", "Not running", "Not running", "Not running", "Not running", "Not running", "Not running"] },
            { tag: "nothing known", view: { runtime: null, applied: false, fresh: false },
              values: ["Not known", "Not known", "Not known", "Not known", "Not known", "Not known", "Not known"] }
        ]
    }
    function test_details_rows(data) {
        var rows = text.detailsRows(data.view)
        var ids = ["getting", "sharingList", "passing", "sharingFiles", "inUse", "list", "lastNews"]
        var labels = ["Getting add-ons from other servers", "Sharing the list of add-ons", "Passing on requests", "Sharing add-on files",
                      "Your choices in use", "The list of add-ons", "Last news from other servers"]
        compare(rows.length, 7)
        for (var i = 0; i < 7; ++i) {
            compare(rows[i].id, ids[i])
            compare(rows[i].label, labels[i])
            compare(rows[i].value, data.values[i], ids[i])
        }
    }

    function test_store_failure_data() {
        var unreadable = "The server's answer could not be read."
        return [
            { tag: "changed elsewhere", message: "marketplace preferences changed; reload before retrying",
              said: "These choices were changed somewhere else. They show as they are now; change it again if you still want to." },
            { tag: "no store VPN here", message: "The server has not selected customer marketplace provider setup.",
              said: "This server does not use Cloudflare's VPN for the add-on store." },
            { tag: "VPN settings unavailable", message: "Provider setup configuration is unavailable.",
              said: "The server could not get the store's VPN settings just now." },
            { tag: "VPN set-up unavailable", message: "Marketplace provider setup is unavailable. Reload before making changes.",
              said: "The server could not get the store's VPN settings just now." },
            { tag: "VPN choice not confirmed", message: "Provider choice was not confirmed. Reload current owner/settings before retrying.",
              said: "The server could not say whether it worked. This shows how it is now." },
            { tag: "VPN choice unknown", message: "Provider choice outcome is unconfirmed. Reload before retrying.",
              said: "The server could not say whether it worked. This shows how it is now." },
            { tag: "commit unknown", message: "marketplace settings commit outcome is unknown; reload before retrying",
              said: "The server could not say whether it worked. This shows how it is now." },
            { tag: "settings unreadable", message: "Marketplace settings were not a supported response. Reload before editing.", said: unreadable },
            { tag: "save not confirmed", message: "Save was not confirmed. Reload before retrying.", said: unreadable },
            { tag: "nothing to save on", message: "Reload valid marketplace settings and review the disclosures before saving.",
              said: "Try again in a moment." },
            { tag: "a missing right", message: "principal lacks the required capability", said: "You are not allowed to do this." },
            { tag: "no answer", message: "Connection refused", said: "The server did not answer." },
            { tag: "a sentence with a word a person must not see", message: "invalid marketplace preferences or disclosure version", said: "" },
            { tag: "another with such a word", message: "invalid provider setup choice or disclosure version", said: "" },
            { tag: "settings unavailable", message: "marketplace settings are unavailable", said: "" },
            { tag: "settings deadline", message: "marketplace settings deadline", said: "" },
            { tag: "a retry it could not take", message: "invalid marketplace connection retry", said: "" },
            { tag: "a retry not supported", message: "unsupported marketplace connection retry", said: "" },
            { tag: "a sentence that names a plugin", message: "The plugin could not start.", said: "" },
            { tag: "a sentence that names a shop", message: "The shop is closed.", said: "" },
            { tag: "a plain sentence it does not know", message: "Disk is full.", said: "The server said: “Disk is full”." },
            { tag: "the speed profile", message: "Downloader profile is required.", said: "The server said: “Downloader profile is required”." },
            { tag: "the speed profile unreadable", message: "Downloader profile response was not an object.", said: unreadable },
            { tag: "nothing", message: "", said: "" }
        ]
    }
    function test_store_failure(data) {
        compare(text.storeFailure(data.message), data.said)
    }

    // ---- Settings: the sheets and the question ----

    function test_terms_sheet_data() {
        return [
            { tag: "the safe connection", use: "vpn", server: "THE SERVER'S WORDS", title: "Connect the store safely",
              line: "Elixir gets a Cloudflare identity of its own for the add-on store, apart from your downloads.",
              heading: "What this means", links: 2, agree: "Agree and turn on", agreeFirst: "Agree" },
            { tag: "helping", use: "help", server: "The agreement, in full.", title: "Help run the store for others",
              line: "Your server helps only when your internet has no data limit and its checks pass. You can turn it off at any time; your own searches and downloads go on.",
              heading: "In the server's own words", links: 0, agree: "Agree and turn on", agreeFirst: "Agree and continue" },
            { tag: "paid support", use: "paid", server: "Who sees what.", title: "Optional paid support",
              line: "Paid accounts are not active here yet. Turning this on records that you would like it, and confirms that Elixir would see which account asks, and for which add-on.",
              heading: "In the server's own words", links: 0, agree: "Agree and turn on", agreeFirst: "" }
        ]
    }
    function test_terms_sheet(data) {
        var sheet = text.termsSheet(data.use, data.server)
        compare(sheet.title, data.title)
        compare(sheet.line, data.line)
        compare(sheet.heading, data.heading)
        compare(sheet.links.length, data.links)
        compare(sheet.agree, data.agree)
        compare(sheet.agreeFirst, data.agreeFirst)
        compare(sheet.close, "Close")
        compare(sheet.busy, "Saving…")
        if (data.use === "vpn") {
            verify(sheet.body.indexOf(data.server) < 0, "the safe connection's words are the app's own")
            verify(sheet.body.indexOf("By turning it on you agree to Cloudflare's terms and privacy policy.") > 0)
            compare(sheet.links[0].words, "Cloudflare's terms")
            compare(sheet.links[0].address, "https://www.cloudflare.com/application/terms/")
            compare(sheet.links[1].words, "Cloudflare's privacy policy")
            compare(sheet.links[1].address, "https://www.cloudflare.com/application/privacypolicy/")
        } else {
            compare(sheet.body, data.server)
        }
    }
    function test_terms_sheet_of_another_use_is_empty() {
        var sheet = text.termsSheet("other", "x")
        compare(sheet.title, "")
        compare(sheet.body, "")
        compare(sheet.links.length, 0)
    }
    function test_the_question_and_the_vpn_file_sheet() {
        compare(text.vpnOffQuestion.title, "Turn off the store's safe connection?")
        compare(text.vpnOffQuestion.message, "The add-on store stops until it is turned on again.")
        compare(text.vpnOffQuestion.confirmText, "Turn off")
        compare(text.vpnOffQuestion.destructive, false)
        compare(text.fileSheet.title, "Use your own VPN file")
        compare(text.fileSheet.line, "For the add-on store only. Your downloads keep their own VPN. It is used when your server is set up for your own file.")
        compare(text.fileSheet.label, "VPN file")
        compare(text.fileSheet.placeholder, "Paste the WireGuard file")
        compare(text.fileSheet.save, "Save")
        compare(text.fileSheet.busy, "Saving…")
        compare(text.fileSheet.cancel, "Cancel")
        compare(text.fileSheet.helper, "Kept on your server. It is never shown again.")
    }
    // The sheet says what kind of file the server takes, as the older settings form did: a
    // WireGuard file of its own, all IPv4 traffic through it, its VPN server at a public IP
    // address; the free VPN is not set up here; website names are looked up the store's own way.
    function test_the_vpn_file_sheet_says_what_kind_of_file() {
        compare(text.fileSheet.kind, "Use a WireGuard file made only for the store, not one your downloads or add-ons already use. It must send all IPv4 traffic through the VPN, to a VPN server at a public IP address.")
        compare(text.fileSheet.needs, "This is for people who run their own VPN. It does not set up the free VPN. Website names are looked up in the store's own safe way.")
        // The line that was there stays: it says when the server uses the file.
        compare(text.fileSheet.line, "For the add-on store only. Your downloads keep their own VPN. It is used when your server is set up for your own file.")
    }

    // ---- the first start ----

    function test_first_start_words() {
        compare(text.firstTitle, "Add-ons")
        compare(text.firstLine, "Elixir can find and download more with add-ons. Choose how the add-on store works for you. You can change this later in Settings.")
        compare(text.nothingInstalled, "Nothing is installed without you.")
        compare(text.continueWords, "Continue")
        compare(text.continueBusy, "Saving…")
        compare(text.continueWithout, "Continue without it")
        compare(text.notNow, "Not now")
        compare(text.lookAgain, "Look again")
        compare(text.firstChangedElsewhere, "Your choices were changed somewhere else. Look again before saving.")
        compare(text.failedWords, "Could not check the add-on store.")
    }

    // The part has no state: the same question always gives the same answer.
    function test_it_keeps_nothing() {
        var row = searchRow({})
        var one = JSON.stringify(text.about(row))
        text.about(searchRow({ state: "installing" }))
        text.lineOf({ unfinished: true, endUnseen: false, state: "failed", name: "X" })
        compare(JSON.stringify(text.about(row)), one)
        compare(row.state, "install")
    }
}
