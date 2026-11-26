.pragma library

// What to say about a failure, from the message the client reports for it.
//
// The message is the server's own English, or Qt's words about the network. Neither is written
// for the person using the app. So: when the message says the server could not be reached, or
// that the person is signed out or not allowed, that is said in the app's words. Anything else
// is given as what it is, the server's words, in quotation marks, so that nobody takes them
// for the app's.

function text(value) {
    return value === undefined || value === null ? "" : String(value).trim()
}

// True when nothing came back from the server at all.
function noAnswer(message) {
    return /connection (refused|closed|reset|timed out)|timed out|time-?out|host .*not found|network (is )?unreachable|network access is disabled|remote host closed|socket operation|unable to connect|could not connect|no route to host|ssl handshake|temporary failure|operation canceled|server replied: *$/i.test(text(message))
}

function signedOut(message) {
    return /missing authorization|invalid or expired token|invalid session|session (has )?expired|session is no longer valid|refresh token|membership is no longer active|no remembered session|no longer signed in|not signed in|signed out|unauthori[sz]ed/i.test(text(message))
}

// The client's own words for an answer it could not use, and Qt's for a reply that was an error
// with nothing readable in it. Neither is the server speaking, and Qt's carries the address.
function unreadable(message) {
    return /response was not an? (object|list|array)|^invalid json|could not be parsed|unexpected .*response/i.test(text(message))
}
function serverError(message) {
    return /^error transferring |server replied:|internal server error|bad gateway|service unavailable|gateway time-?out/i.test(text(message))
}
function busyWithSignIn(message) {
    return /sign-?out is in progress|is in progress\.$|waiting for authentication|authentication is being/i.test(text(message))
}

function notAllowed(message) {
    return /required capability|lacks the|forbidden|not allowed|permission/i.test(text(message))
}

// The reason, as a sentence. "" when there is no message.
function reason(message) {
    var said = text(message)
    if (said === "") {
        return ""
    }
    if (noAnswer(said)) {
        return "The server did not answer."
    }
    if (/base url is not set|no server address/i.test(said)) {
        return "The app has no server address."
    }
    if (busyWithSignIn(said)) {
        return "The app is signing in or out. Try again in a moment."
    }
    if (unreadable(said)) {
        return "The server's answer could not be read."
    }
    if (serverError(said)) {
        return "Something went wrong on the server."
    }
    if (/^request failed\.?$/i.test(said)) {
        return ""
    }
    if (signedOut(said)) {
        return "You are signed out."
    }
    if (notAllowed(said)) {
        return "You are not allowed to do this."
    }
    return "The server said: “" + said.replace(/[.\s]+$/, "") + "”."
}

// The first failure of a finished request ticket that is the request's own, not one of the
// requests the client sent by itself afterwards.
function firstMessage(result) {
    var failures = result && result.failures ? result.failures : []
    for (var i = 0; i < failures.length; ++i) {
        if (failures[i].followUp !== true) {
            return text(failures[i].message)
        }
    }
    return failures.length > 0 ? text(failures[0].message) : ""
}

// True when a ticket failed only in what the client asked for by itself after the request: the
// request the person made worked, and only a list fetched afterwards did not arrive.
function onlyFollowUps(result) {
    var failures = result && result.failures ? result.failures : []
    if (failures.length === 0 || !result || result.cancelled === true || result.notSent === true) {
        return false
    }
    for (var i = 0; i < failures.length; ++i) {
        if (failures[i].followUp !== true) {
            return false
        }
    }
    return true
}
