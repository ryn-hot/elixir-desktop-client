import QtQuick

// The Welcome card's words. Not visual and keeps nothing: every function gives text from what it
// is handed, and the one place that turns a finished account request into a field and a sentence
// is said().
//
// Where the card says what Settings says (an address as a person reads it, a server's row), the
// words are asked of Settings' own store, handed in as `serverStore` (a settings/ServerStore), so
// the two screens never differ. Settings' checks of a typed address and its choices of how to
// reach the server are taken from that store directly by whoever needs them; they are not here.
//
// The server's own text and Qt's are never given back: an answer is read by its status and code,
// and by the server's message only where two of its refusals share both. Those messages are the
// ones the pinned server sends (elixir-server src/http/handlers/auth.rs), matched exactly.
Item {
    id: root
    visible: false

    // Settings' store, for its words. Without it an address is shown as it was given and a row
    // has no words.
    property var serverStore: null

    // ---- the sign-in face ----
    readonly property string welcomeBack: "Welcome back."
    readonly property string emailLabel: "Email"
    readonly property string emailPlaceholder: "name@example.com"
    readonly property string passwordLabel: "Password"
    readonly property string showPassword: "Show password"
    readonly property string hidePassword: "Hide password"
    readonly property string forgot: "Forgot password?"
    readonly property string createLink: "Create an account"
    readonly property string differentServer: "Use a different server"
    readonly property string enterEmail: "Enter your email."
    readonly property string enterPassword: "Enter your password."
    readonly property string wrongPassword: "That email and password don't match."
    readonly property string notElixir: "That address doesn't look like an Elixir server."
    readonly property string serverChanged: "The server changed. Sign in again."

    // ---- the create face ----
    readonly property string atLeast8: "At least 8 characters"
    readonly property string tooShort: "Use at least 8 characters."
    readonly property string emailTaken: "This email already has an account."
    readonly property string alreadyHave: "I already have an account"

    // ---- the new-password face ----
    readonly property string newPasswordTitle: "Choose a new password."
    readonly property string newPasswordLabel: "New password"
    readonly property string haveCode: "Have a reset code?"
    readonly property string codeLabel: "Reset code"
    readonly property string codePlaceholder: "Type or paste the code"
    readonly property string resetFailed: "That reset didn't work. Start again."
    readonly property string resetRanOut: "This reset ran out. Start again."
    readonly property string passwordChanged: "Password changed. Sign in with your new password."

    // ---- the server face ----
    readonly property string back: "Back"
    readonly property string chooseServer: "Choose a server."
    readonly property string findServer: "Find your Elixir server."
    readonly property string homeGroup: "Servers at home"
    readonly property string accountGroup: "Servers on your online account"
    readonly property string thisComputer: "This computer"
    readonly property string inUse: "In use"
    readonly property string lookAgain: "Look again"
    readonly property string typeAddress: "Or type its address"
    readonly property string addressLabel: "Server address"
    readonly property string addressPlaceholder: "192.168.1.10:44301"
    // The home list's two lines that the card says by its own timer, as Settings' store says them
    // (its homeEmptyWords comes from its own timer, so it cannot be asked for one by one). Its
    // other lines are shown as Settings' store gives them.
    readonly property string homeLooking: "Looking for servers at home…"
    readonly property string homeNone: "No servers found at home."
    // The online account's list: the card's own words where Settings' send the person to a place
    // the card does not have.
    readonly property string accountRanOut: "Your sign-in to the online account has run out. Sign in to it again under More options."
    readonly property string accountNoAddress: "The online account's address is not set. It is under More options."
    // Settings' sentences that the two above stand in for, matched exactly (settings/ServerStore.qml,
    // take() and askAccount(); the tests make Settings' store say each of them).
    readonly property var settingsAccountLines: ({
        "Your sign-in to the online account has run out. Sign in to it again on the sign-in page, under More options.": "ranOut",
        "The online account's address is not set. It is in Advanced.": "noAddress"
    })

    // ---- more options ----
    readonly property string moreOptions: "More options"
    readonly property string fewerOptions: "Fewer options"
    readonly property string reachTitle: "How to reach the server"
    readonly property string reachHelp: "Automatic works at home and away."
    readonly property string onlineTitle: "Sign in to your online account"
    readonly property string onlineHelp: "It finds your servers when you are away from home."
    readonly property string onlineAddressLabel: "Online account address"
    readonly property string onlineNotAnswering: "Your online account isn't answering."
    readonly property string onlineRefusedSignIn: "Your online account couldn't sign you in."
    readonly property string onlineRefusedCreate: "Your online account couldn't create the account."
    readonly property string onlineDone: "Signed in to your online account."

    // The server's refusals that share a status and a code, by their message
    // (elixir-server src/http/handlers/auth.rs; the line of each is in the tests).
    readonly property var resetCompleteMessages: ({
        "token expired": "ranOut",
        "invalid token": "failed",
        "token already used": "failed",
        "new password must be at least 8 characters": "newPassword"
    })
    readonly property string signupShortMessage: "email required and password must be at least 8 characters"
    readonly property string resetStartEmptyMessage: "email is required"

    // ---- the server, in a sentence ----

    // The address as a person reads it: Settings' hostWords (no http://, no :44301).
    function addressWords(address) {
        var text = String(address === undefined || address === null ? "" : address).trim()
        return serverStore ? String(serverStore.hostWords(text)) : text
    }
    function nameWords(name) {
        return String(name === undefined || name === null ? "" : name).trim()
    }
    // "Living Room Server", "the server at 192.168.1.10" or "the server".
    function serverObject(name, address) {
        var named = nameWords(name)
        if (named !== "") {
            return named
        }
        var where = addressWords(address)
        return where !== "" ? "the server at " + where : "the server"
    }
    // The same at the start of a sentence.
    function serverSubject(name, address) {
        var words = serverObject(name, address)
        return nameWords(name) !== "" ? words : words.charAt(0).toUpperCase() + words.slice(1)
    }

    // ---- the line of welcome ----

    function welcomeLine(keptEmail, name, address) {
        var kept = String(keptEmail === undefined || keptEmail === null ? "" : keptEmail).trim() !== ""
        return (kept ? welcomeBack + " " : "") + "Sign in to " + serverObject(name, address) + "."
    }
    // The line under "Elixir" for each face.
    function faceLine(face, keptEmail, name, address, firstStart) {
        if (face === "server") {
            return firstStart ? findServer : chooseServer
        }
        if (face === "create") {
            return "Create an account on " + serverObject(name, address) + "."
        }
        if (face === "password") {
            return newPasswordTitle
        }
        return welcomeLine(keptEmail, name, address)
    }
    // While a kept sign-in is brought back.
    function restoring(name, address) {
        return nameWords(name) === "" && addressWords(address) === ""
            ? "Signing in…" : "Signing in to " + serverObject(name, address) + "…"
    }
    function keptUnanswered(name, address) {
        return serverSubject(name, address) + " isn't answering. Elixir will sign you in when it is back."
    }

    // ---- the notice, by its kind; the frame's text is never shown ----

    function noticeWords(kind) {
        if (kind === "signedOut") {
            return "You were signed out. Sign in again to carry on."
        }
        if (kind === "online") {
            return "Your online account signed you out. Servers at home still work."
        }
        if (kind === "passwordChanged") {
            return passwordChanged
        }
        return ""
    }

    // ---- the big buttons: `state` is "", "busy" or "done" ----

    readonly property var buttons: ({
        signIn: ["Sign in", "Signing in…", "Signed in"],
        create: ["Create account", "Creating account…", "Account created"],
        resetStart: ["Continue", "One moment…", "Continue"],
        resetComplete: ["Save new password", "Saving…", "Password saved"],
        "continue": ["Continue", "Checking…", "Continue"],
        onlineSignIn: ["Sign in", "Signing in…", "Signed in"],
        onlineCreate: ["Create online account", "Creating…", "Account created"]
    })
    function buttonWords(button, state) {
        var row = Object.prototype.hasOwnProperty.call(buttons, button) ? buttons[button] : null
        if (row === null) {
            return ""
        }
        return state === "busy" ? row[1] : state === "done" ? row[2] : row[0]
    }

    // ---- what a line's button does, and its words ----

    function actionWords(action) {
        return action === "tryAgain" ? "Try again"
            : action === "differentServer" ? differentServer
            : action === "signInInstead" ? "Sign in instead"
            : ""
    }
    function line(field, words, action) {
        var act = action === undefined ? "" : action
        return { field: field, words: words, action: act, actionWords: actionWords(act) }
    }

    // ---- a finished account request ----

    // The server's message as it sent it. The C++ may hand over the whole body; then its
    // "message" is read.
    function messageOf(text) {
        var message = String(text === undefined || text === null ? "" : text)
        if (message.charAt(0) === "{") {
            try {
                var body = JSON.parse(message)
                if (body !== null && typeof body === "object" && typeof body.message === "string") {
                    return body.message
                }
            } catch (error) {
            }
        }
        return message
    }
    // The line for a refusal the table does not name.
    function plainLine(kind, name, address) {
        var who = serverSubject(name, address)
        if (kind === "signIn") {
            return line("", who + " couldn't sign you in. Try again.")
        }
        if (kind === "createAccount") {
            return line("", who + " couldn't create the account. Try again.")
        }
        if (kind === "resetStart") {
            return line("", who + " couldn't start a new password. Try again.")
        }
        if (kind === "resetComplete") {
            return line("", resetFailed)
        }
        return line("", "Something went wrong. Try again.")
    }

    // `detail` is accountRequestFinished's map; `name` and `address` are the server it was sent
    // to. Gives { field, words, action, actionWords }: field is "email", "password", "address",
    // "code", "newPassword", "setupCode" or "" (the line that belongs to no field); "setupCode"
    // with no words asks for that field (its line is setupCodeLine); action is "tryAgain",
    // "differentServer", "signInInstead" or "". A request that worked gives empty words.
    function said(detail, name, address) {
        if (detail === undefined || detail === null || typeof detail !== "object") {
            return plainLine("", name, address)
        }
        var kind = String(detail.kind || "")
        var status = Number(detail.status) || 0
        var code = String(detail.code || "")
        var message = messageOf(detail.message)
        var who = serverSubject(name, address)

        if (detail.cancelled === true) {
            return line("", serverChanged)
        }
        if (String(detail.stage || "") === "session") {
            return line("", who + " wouldn't finish signing you in. Try again.")
        }
        if (detail.answered !== true) {
            return line("", who + " isn't answering.", "tryAgain")
        }
        // What a proxy says when the server behind it does not answer (Settings' proxyNoAnswer).
        if (status === 502 || status === 503 || status === 504) {
            return line("", who + " isn't answering.", "tryAgain")
        }
        if (status >= 500) {
            return line("", who + " has a problem. Try again in a moment.")
        }
        if (status === 429) {
            return line("", tooManyTries(detail.retryAfterSeconds))
        }
        if (detail.readable !== true || status === 404 || (status >= 300 && status < 400)) {
            // A server whose name is known answered as Elixir before: not denied here.
            return nameWords(name) !== "" ? line("", nameWords(name) + " sent an answer Elixir couldn't read.", "differentServer")
                : line("", notElixir, "differentServer")
        }
        if (status >= 200 && status < 300) {
            return line("", "")
        }

        if (kind === "signIn" && status === 401 && code === "unauthorized") {
            return line("password", wrongPassword)
        }
        if (kind === "createAccount" && status === 409 && code === "conflict") {
            return line("email", emailTaken, "signInInstead")
        }
        if (kind === "createAccount" && status === 400 && code === "bad_request" && message === signupShortMessage) {
            return line("password", tooShort)
        }
        if (kind === "createAccount" && Object.prototype.hasOwnProperty.call(setupRefusals, code)) {
            return setupRefusals[code] === "closed" ? line("", signupClosed)
                : line("setupCode", setupRefusals[code] === "wrong" ? setupCodeWrong : "")
        }
        if (kind === "resetStart" && status === 400 && code === "bad_request" && message === resetStartEmptyMessage) {
            return line("email", enterEmail)
        }
        if (kind === "resetComplete" && status === 400 && code === "bad_request") {
            var which = Object.prototype.hasOwnProperty.call(resetCompleteMessages, message) ? resetCompleteMessages[message] : "failed"
            return which === "ranOut" ? line("code", resetRanOut)
                : which === "newPassword" ? line("newPassword", tooShort)
                : line("code", resetFailed)
        }
        return plainLine(kind, name, address)
    }

    // After the give-up without any answer.
    function gaveUp(name, address) {
        return line("", "No answer from " + serverObject(name, address) + " yet.", "tryAgain")
    }

    // ---- an address checked (serverChecked's `result`) ----

    function nothingAnsweredAt(address) {
        return "Nothing answered at " + addressWords(address) + "."
    }
    // Gives { field, words }: "address" with the words, or "" and "" for an Elixir server.
    function checkSaid(result) {
        if (result === undefined || result === null || typeof result !== "object" || result.isElixir === true) {
            return { field: "", words: "" }
        }
        if (result.answered !== true) {
            return { field: "address", words: nothingAnsweredAt(result.address) }
        }
        return { field: "address", words: notElixir }
    }

    // ---- the servers' rows: Settings' words, asked of its store ----

    // `state` is a row's: "answers", "checking", "notAnswering" or "noAddress".
    function settingsAnswer(state) {
        if (!serverStore) {
            return null
        }
        var row = state === "answers" ? { selectedEndpoint: "-", selectedReachable: true }
            : state === "checking" ? { selectedEndpoint: "-", selectedReachable: false, selectedDetail: "" }
            : state === "notAnswering" ? { selectedEndpoint: "-", selectedReachable: false, selectedDetail: "-" }
            : state === "noAddress" ? { selectedEndpoint: "" }
            : null
        return row === null ? null : serverStore.answerOf(row)
    }
    function stateWords(state) {
        var answer = settingsAnswer(state)
        return answer ? String(answer.words) : ""
    }
    // The tone as StatusWord takes it.
    function stateTone(state) {
        var answer = settingsAnswer(state)
        return answer ? String(answer.tone) : ""
    }
    // `network` is "lan" or "wan", as the lists say it.
    function whereWords(network) {
        return serverStore ? String(serverStore.whereOf({ selectedNetwork: String(network || "") })) : ""
    }
    // "192.0.2.10 · At home"; either part may be missing.
    function rowDetail(address, network) {
        var parts = [addressWords(address), whereWords(network)].filter(function(part) { return part !== "" })
        return parts.join(" · ")
    }

    // ---- the online account: its errors are the raw body of its answer ----

    // `action` is the press: "signIn" or "create". Gives { field, words }. A body with the
    // account's own code is an answer from it; anything else (Qt's words, the client's own, a
    // web page) is not.
    function onlineSaid(error, action) {
        var text = String(error === undefined || error === null ? "" : error)
        var code = ""
        try {
            var body = JSON.parse(text)
            if (body !== null && typeof body === "object" && typeof body.code === "string") {
                code = body.code.trim()
            }
        } catch (problem) {
        }
        if (code === "unauthorized") {
            return { field: "password", words: wrongPassword }
        }
        if (code === "conflict") {
            return { field: "email", words: emailTaken }
        }
        if (code === "signup_closed" && action === "create") {
            return { field: "", words: signupClosed }
        }
        if (code === "too_many_tries") {
            // The online account's answers come as their body alone: no wait is known.
            return { field: "", words: tooManyTries(0) }
        }
        if (code !== "") {
            return { field: "", words: action === "create" ? onlineRefusedCreate : onlineRefusedSignIn }
        }
        return { field: "", words: onlineNotAnswering }
    }
    // A line of Settings' online list (its accountEmptyWords), as the card shows it.
    function accountLine(settingsWords) {
        var said = String(settingsWords === undefined || settingsWords === null ? "" : settingsWords)
        var which = Object.prototype.hasOwnProperty.call(settingsAccountLines, said) ? settingsAccountLines[said] : ""
        return which === "ranOut" ? accountRanOut : which === "noAddress" ? accountNoAddress : said
    }

    // ---- a reset started without a code, the set-up code, too many tries ----

    // A reset's start that handed back no code: the line under the Reset code field.
    readonly property string resetCodeAsk: "Ask the person who runs this server for a reset code."
    // The first account's set-up code, asked for by the server on the create face.
    readonly property string setupCodeLabel: "Set-up code"
    readonly property string setupCodeLine: "This server has no account yet. Type the set-up code shown on the server's computer when it starts."
    readonly property string setupCodeWrong: "That set-up code isn't right."
    readonly property string setupCodeEmpty: "Type the set-up code."
    readonly property string signupClosed: "This server isn't taking new accounts. Ask the person who runs it."
    // The classic look's "Create account" cannot send a set-up code: its line says where to go.
    readonly property string classicFirstAccount: "Switch to the new look to make the first account."
    // The codes the server's sign-up refuses with.
    readonly property var setupRefusals: ({
        "signup_closed": "closed",
        "setup_code_required": "asked",
        "setup_code_wrong": "wrong"
    })

    // Too many tries (429), with the wait the server gave in whole seconds when it gave one.
    function waitWords(seconds) {
        var n = Number(seconds)
        if (!(n > 0) || Math.floor(n) !== n) {
            return "Wait a moment and try again."
        }
        if (n < 60) {
            return "Wait " + n + (n === 1 ? " second" : " seconds") + " and try again."
        }
        if (n >= 86400) {
            return "Wait a day and try again."
        }
        var minutes = Math.ceil(n / 60)
        if (minutes <= 60) {
            return "Wait " + minutes + (minutes === 1 ? " minute" : " minutes") + " and try again."
        }
        var hours = Math.ceil(n / 3600)
        return "Wait " + hours + (hours === 1 ? " hour" : " hours") + " and try again."
    }
    function tooManyTries(seconds) {
        return "Too many tries. " + waitWords(seconds)
    }
}
