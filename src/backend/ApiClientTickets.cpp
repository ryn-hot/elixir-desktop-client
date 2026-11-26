// Request tickets: a way for a screen to learn when the requests one user action caused have
// all finished, and whether they worked.
//
// Before tickets a screen could only watch the signal of each address it asked for, the shared
// requestFailed signal and shared busy flags, so an answer could not be tied to the click that
// asked for it, and a background refresh looked the same as the user's own action.
//
// From QML:
//
//     const ticket = apiClient.beginRequestTicket()
//     apiClient.deleteEpisode(episodeId, false)        // any existing call, or several
//     apiClient.endRequestTicket(ticket)
//
//     Connections {
//         target: apiClient
//         function onRequestFinished(finished, ok, result) { if (finished === ticket) ... }
//     }
//
// What belongs to a ticket: every request started between begin and end, and every request those
// requests start from their own handlers (a sign-in that goes on to fetch the session, a delete
// that fetches the list again). The ticket finishes once it is ended and all of them have
// finished. requestFinished is sent once per ticket and never from inside the call that began
// it, so the caller always holds the ticket first.
//
// `ok` is true when at least one request went out, none failed and none was cancelled.
// `result` holds:
//     ticket     the ticket
//     ok         the same as the signal's second value
//     requests   how many requests were started. One the client turns away before sending (no
//                server address, a sign-out under way) counts, and is listed in failures
//     failed     how many failures were reported
//     failures   a list of { endpoint, message, followUp }, in the order they happened;
//                followUp is true for a request that another request's handler started
//     cancelled  true when a sign-out, profile change or server change dropped a request
//     notSent    true when nothing went out and nothing failed: the call did nothing
//
// No existing call changes. A request made outside a ticket behaves exactly as before.

#include "backend/ApiClient.h"

#include <QMetaObject>

quint64 ApiClient::beginRequestTicket() {
    if (!m_ticketFailuresWatched) {
        // Every failure goes through requestFailed, including the checks a call makes before
        // it sends anything, so one listener sees them all. The one exception is a quiet
        // request (fetchEpisodeNames), which tells noteTicketFailure itself and nobody else.
        m_ticketFailuresWatched = true;
        connect(this, &ApiClient::requestFailed, this, &ApiClient::noteTicketFailure);
    }
    const quint64 ticket = ++m_lastTicket;
    m_tickets.insert(ticket, TicketState());
    m_ticketScopes.append({ticket, false, false});
    // If the caller never ends the ticket (an exception between begin and end), end it once
    // control is back in the event loop, so later requests are not counted under it.
    QMetaObject::invokeMethod(
        this, [this, ticket]() { endRequestTicket(ticket); }, Qt::QueuedConnection);
    return ticket;
}

void ApiClient::endRequestTicket(quint64 ticket) {
    for (qsizetype i = m_ticketScopes.size() - 1; i >= 0; --i) {
        if (m_ticketScopes.at(i).ticket == ticket && !m_ticketScopes.at(i).handler) {
            m_ticketScopes.removeAt(i);
            break;
        }
    }
    const auto state = m_tickets.find(ticket);
    if (state == m_tickets.end() || !state->open) {
        return;
    }
    state->open = false;
    finishTicketIfDone(ticket);
}

// Called for every request as it starts: puts it under the ticket in force, if any.
void ApiClient::adoptTicket(PendingRequest &request) {
    if (m_ticketScopes.isEmpty()) {
        return;
    }
    const TicketScope &scope = m_ticketScopes.constLast();
    const auto state = m_tickets.find(scope.ticket);
    if (scope.ticket == 0 || state == m_tickets.end()) {
        return;
    }
    request.ticket = scope.ticket;
    request.ticketFollowUp = scope.handler;
    ++state->outstanding;
    ++state->requests;
}

// Runs a request's handlers, the last thing that happens to it. Requests the handlers start join
// the same ticket, and failures they report are counted against it.
void ApiClient::finishTicketRequest(const PendingRequest &request, const std::function<void()> &handlers) {
    // Pushed for requests without a ticket too, so their handlers' requests and failures are
    // not counted under a ticket that happens to be open.
    m_ticketScopes.append({request.ticket, request.ticketFollowUp, true});
    if (handlers) {
        handlers();
    }
    // Handlers nest like calls, so the last handler entry is the one pushed above. Anything a
    // screen opened inside the handlers and did not end goes with it.
    for (qsizetype i = m_ticketScopes.size() - 1; i >= 0; --i) {
        if (m_ticketScopes.at(i).handler) {
            m_ticketScopes.resize(i);
            break;
        }
    }
    settleTicketRequest(request, false);
}

// Marks one request of a ticket as finished. `cancelled` is for a request that was dropped.
void ApiClient::settleTicketRequest(const PendingRequest &request, bool cancelled) {
    if (request.ticket == 0) {
        return;
    }
    const auto state = m_tickets.find(request.ticket);
    if (state == m_tickets.end()) {
        return;
    }
    if (cancelled) {
        state->cancelled = true;
    }
    if (state->outstanding > 0) {
        --state->outstanding;
    }
    finishTicketIfDone(request.ticket);
}

void ApiClient::noteTicketFailure(const QString &endpoint, const QString &error) {
    if (m_ticketScopes.isEmpty()) {
        return;
    }
    const TicketScope &scope = m_ticketScopes.constLast();
    const auto state = m_tickets.find(scope.ticket);
    if (scope.ticket == 0 || state == m_tickets.end()) {
        return;
    }
    state->failures.append(QVariantMap{
        {QStringLiteral("endpoint"), endpoint},
        {QStringLiteral("message"), error},
        {QStringLiteral("followUp"), scope.followUp},
    });
}

void ApiClient::finishTicketIfDone(quint64 ticket) {
    const auto state = m_tickets.find(ticket);
    if (state == m_tickets.end() || state->open || state->outstanding > 0) {
        return;
    }
    const bool ok = state->requests > 0 && state->failures.isEmpty() && !state->cancelled;
    const QVariantMap result{
        {QStringLiteral("ticket"), ticket},
        {QStringLiteral("ok"), ok},
        {QStringLiteral("requests"), state->requests},
        {QStringLiteral("failed"), static_cast<int>(state->failures.size())},
        {QStringLiteral("failures"), state->failures},
        {QStringLiteral("cancelled"), state->cancelled},
        {QStringLiteral("notSent"), state->requests == 0 && state->failures.isEmpty()},
    };
    m_tickets.erase(state);
    QMetaObject::invokeMethod(
        this, [this, ticket, ok, result]() { emit requestFinished(ticket, ok, result); }, Qt::QueuedConnection);
}
