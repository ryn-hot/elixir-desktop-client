// Tests for request tickets: one "finished" signal for the requests one user action caused.
// They drive a real ApiClient against a small HTTP server on this computer.

#include "backend/ApiClient.h"
#include "support/LocalHttpServer.h"

#include <QDateTime>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSignalSpy>
#include <QTest>

namespace {

const int kWait = 5000;

// Answers the addresses these tests use. Each test can override an address.
struct Answers {
    QHash<QByteArray, LocalHttpResponse> byPath;
    LocalHttpResponse operator()(const LocalHttpRequest &request) const {
        const auto found = byPath.constFind(request.path);
        if (found != byPath.constEnd()) {
            return found.value();
        }
        if (request.path == "/api/v1/library/items") {
            return {200, "[]", 0};
        }
        if (request.path.startsWith("/api/v1/library/series/")) {
            return {200, "[]", 0};
        }
        return {200, "{}", 0};
    }
};

// What the server answers when a sign-in is renewed, and when the renewed session is read.
QByteArray renewedTokens() {
    const QString later = QDateTime::currentDateTimeUtc().addSecs(3600).toString(Qt::ISODateWithMs);
    const QString muchLater = QDateTime::currentDateTimeUtc().addDays(30).toString(Qt::ISODateWithMs);
    const QJsonObject profile{{"id", "30000000-0000-4000-8000-000000000003"},
                              {"display_name", "Owner"},
                              {"profile_type", "account"}};
    return QJsonDocument(QJsonObject{
        {"access_token", "access-2"},
        {"access_expires_at", later},
        {"refresh_token", "refresh-2"},
        {"refresh_expires_at", muchLater},
        {"token_type", "bearer"},
        {"session_id", "10000000-0000-4000-8000-000000000001"},
        {"home_id", "20000000-0000-4000-8000-000000000002"},
        {"profile_id", "30000000-0000-4000-8000-000000000003"},
        {"role", "owner"},
        {"profile", profile},
    }).toJson(QJsonDocument::Compact);
}

QByteArray renewedSession() {
    const QString later = QDateTime::currentDateTimeUtc().addSecs(3600).toString(Qt::ISODateWithMs);
    const QString muchLater = QDateTime::currentDateTimeUtc().addDays(30).toString(Qt::ISODateWithMs);
    return QJsonDocument(QJsonObject{
        {"user_id", "50000000-0000-4000-8000-000000000005"},
        {"session_id", "10000000-0000-4000-8000-000000000001"},
        {"home_id", "20000000-0000-4000-8000-000000000002"},
        {"active_profile_id", "30000000-0000-4000-8000-000000000003"},
        {"role", "owner"},
        {"capability_revision", 1},
        {"capabilities", QJsonArray{"library_read"}},
        {"profile", QJsonObject{{"id", "30000000-0000-4000-8000-000000000003"},
                                {"display_name", "Owner"},
                                {"profile_type", "account"}}},
        {"access_expires_at", later},
        {"session_expires_at", muchLater},
        {"remember_device", true},
    }).toJson(QJsonDocument::Compact);
}

QVariantMap resultOf(const QSignalSpy &finished, int index = 0) {
    return finished.at(index).at(2).toMap();
}

quint64 ticketOf(const QSignalSpy &finished, int index = 0) {
    return finished.at(index).at(0).toULongLong();
}

}  // namespace

class RequestTicketTests final : public QObject {
    Q_OBJECT

private slots:
    void init();
    void cleanup();

    void oneRequestFinishesOnceAndAfterItsOwnSignal();
    void finishedIsNeverSentFromInsideTheCall();
    void requestsOutsideATicketSendNoFinished();
    void severalRequestsFinishTogether();
    void aFailedRequestIsReportedWithItsAddress();
    void anAnswerOfTheWrongShapeCountsAsAFailure();
    void aCheckThatFailsBeforeSendingIsReported();
    void aCallThatDoesNothingIsReportedAsNotSent();
    void aMissingServerAddressIsAFailure();
    void followUpRequestsBelongToTheTicket();
    void aFailingFollowUpIsMarkedAsOne();
    void requestsAScreenStartsFromASignalBelongToTheTicket();
    void aRefreshedSignInKeepsTheTicket();
    void aFailedRefreshFailsTheTicket();
    void signingOutCancelsATicket();
    void signingOutWhileARequestWaitsForARenewedSignInCancelsIt();
    void changingTheServerCancelsATicket();
    void aTicketThatIsNeverEndedEndsItself();
    void ticketsInsideTicketsKeepTheirOwnRequests();
    void endingTwiceOrEndingAnUnknownTicketIsHarmless();
    void existingSignalsAreUnchanged();

private:
    LocalHttpServer *m_server = nullptr;
    ApiClient *m_client = nullptr;
    Answers m_answers;
};

void RequestTicketTests::init() {
    m_answers = Answers();
    m_server = new LocalHttpServer(this);
    QVERIFY(m_server->start());
    m_server->setHandler([this](const LocalHttpRequest &request) { return m_answers(request); });
    m_client = new ApiClient(this);
    m_client->setBaseUrl(m_server->baseUrl());
    m_client->setAuthToken(QStringLiteral("access-1"));
}

void RequestTicketTests::cleanup() {
    delete m_client;
    m_client = nullptr;
    delete m_server;
    m_server = nullptr;
}

void RequestTicketTests::oneRequestFinishesOnceAndAfterItsOwnSignal() {
    QSignalSpy finished(m_client, &ApiClient::requestFinished);
    QStringList order;
    connect(m_client, &ApiClient::libraryReceived, this, [&order] { order.append(QStringLiteral("library")); });
    connect(m_client, &ApiClient::requestFinished, this, [&order] { order.append(QStringLiteral("finished")); });

    const quint64 ticket = m_client->beginRequestTicket();
    QVERIFY(ticket > 0);
    m_client->fetchLibrary();
    m_client->endRequestTicket(ticket);

    QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 1, kWait);
    QCOMPARE(ticketOf(finished), ticket);
    QCOMPARE(finished.first().at(1).toBool(), true);
    const QVariantMap result = resultOf(finished);
    QCOMPARE(result.value("ticket").toULongLong(), ticket);
    QCOMPARE(result.value("ok").toBool(), true);
    QCOMPARE(result.value("requests").toInt(), 1);
    QCOMPARE(result.value("failed").toInt(), 0);
    QCOMPARE(result.value("failures").toList().size(), 0);
    QCOMPARE(result.value("cancelled").toBool(), false);
    QCOMPARE(result.value("notSent").toBool(), false);
    QCOMPARE(order, (QStringList{"library", "finished"}));

    QTest::qWait(100);
    QCOMPARE(finished.count(), 1);
}

void RequestTicketTests::finishedIsNeverSentFromInsideTheCall() {
    QSignalSpy finished(m_client, &ApiClient::requestFinished);
    const quint64 ticket = m_client->beginRequestTicket();
    m_client->endRequestTicket(ticket);  // nothing was asked for
    QCOMPARE(finished.count(), 0);       // the caller is still running
    QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 1, kWait);
    QCOMPARE(ticketOf(finished), ticket);
    QCOMPARE(resultOf(finished).value("notSent").toBool(), true);

    // The same when a check fails before anything is sent.
    finished.clear();
    const quint64 second = m_client->beginRequestTicket();
    m_client->deleteEpisode(QString(), false);
    m_client->endRequestTicket(second);
    QCOMPARE(finished.count(), 0);
    QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 1, kWait);
    QVERIFY(second > ticket);
}

void RequestTicketTests::requestsOutsideATicketSendNoFinished() {
    QSignalSpy finished(m_client, &ApiClient::requestFinished);
    QSignalSpy libraries(m_client, &ApiClient::libraryReceived);
    m_client->fetchLibrary();
    m_client->fetchLibrary();
    QTRY_COMPARE_WITH_TIMEOUT(libraries.count(), 2, kWait);
    QTest::qWait(100);
    QCOMPARE(finished.count(), 0);

    // A ticket taken earlier and already finished does not catch later requests.
    const quint64 ticket = m_client->beginRequestTicket();
    m_client->fetchLibrary();
    m_client->endRequestTicket(ticket);
    QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 1, kWait);
    m_client->fetchLibrary();
    QTRY_COMPARE_WITH_TIMEOUT(libraries.count(), 4, kWait);
    QTest::qWait(100);
    QCOMPARE(finished.count(), 1);
    QCOMPARE(resultOf(finished).value("requests").toInt(), 1);
}

void RequestTicketTests::severalRequestsFinishTogether() {
    m_answers.byPath.insert("/api/v1/library/items", {200, "[]", 0, true});
    QSignalSpy finished(m_client, &ApiClient::requestFinished);
    QSignalSpy libraries(m_client, &ApiClient::libraryReceived);
    QSignalSpy seasons(m_client, &ApiClient::seasonsReceived);

    const quint64 ticket = m_client->beginRequestTicket();
    m_client->fetchLibrary();               // its answer is held back
    m_client->fetchSeasons(QStringLiteral("series-1"));  // answered at once
    m_client->endRequestTicket(ticket);

    QTRY_COMPARE_WITH_TIMEOUT(seasons.count(), 1, kWait);
    QTRY_COMPARE_WITH_TIMEOUT(m_server->held(), 1, kWait);
    QTest::qWait(50);
    QCOMPARE(finished.count(), 0);  // one request is still out
    m_server->release();
    QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 1, kWait);
    QCOMPARE(libraries.count(), 1);
    QCOMPARE(resultOf(finished).value("requests").toInt(), 2);
    QCOMPARE(finished.first().at(1).toBool(), true);

    // One call that sends two requests.
    finished.clear();
    m_answers.byPath.remove("/api/v1/library/items");
    const int before = m_server->requests().size();
    const quint64 second = m_client->beginRequestTicket();
    m_client->refreshPlaybackHardwareStatus(false);
    m_client->endRequestTicket(second);
    QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 1, kWait);
    QCOMPARE(resultOf(finished).value("requests").toInt(), 2);
    QCOMPARE(m_server->requests().size() - before, 2);
}

void RequestTicketTests::aFailedRequestIsReportedWithItsAddress() {
    m_answers.byPath.insert("/api/v1/library/items", {500, R"({"message":"The library is unavailable."})", 0});
    QSignalSpy finished(m_client, &ApiClient::requestFinished);
    QSignalSpy failures(m_client, &ApiClient::requestFailed);

    const quint64 ticket = m_client->beginRequestTicket();
    m_client->fetchLibrary();
    m_client->endRequestTicket(ticket);

    QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 1, kWait);
    QCOMPARE(finished.first().at(1).toBool(), false);
    const QVariantMap result = resultOf(finished);
    QCOMPARE(result.value("ok").toBool(), false);
    QCOMPARE(result.value("requests").toInt(), 1);
    QCOMPARE(result.value("failed").toInt(), 1);
    QCOMPARE(result.value("cancelled").toBool(), false);
    const QVariantMap failure = result.value("failures").toList().value(0).toMap();
    QCOMPARE(failure.value("endpoint").toString(), QStringLiteral("/api/v1/library/items"));
    QCOMPARE(failure.value("message").toString(), QStringLiteral("The library is unavailable."));
    QCOMPARE(failure.value("followUp").toBool(), false);
    QCOMPARE(failures.count(), 1);  // the old signal still fires, once
}

void RequestTicketTests::anAnswerOfTheWrongShapeCountsAsAFailure() {
    m_answers.byPath.insert("/api/v1/library/items", {200, "{}", 0});
    QSignalSpy finished(m_client, &ApiClient::requestFinished);
    QSignalSpy libraries(m_client, &ApiClient::libraryReceived);

    const quint64 ticket = m_client->beginRequestTicket();
    m_client->fetchLibrary();
    m_client->endRequestTicket(ticket);

    QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 1, kWait);
    QCOMPARE(finished.first().at(1).toBool(), false);
    const QVariantMap failure = resultOf(finished).value("failures").toList().value(0).toMap();
    QCOMPARE(failure.value("endpoint").toString(), QStringLiteral("/api/v1/library/items"));
    QCOMPARE(failure.value("message").toString(), QStringLiteral("Library response was not a list."));
    QCOMPARE(failure.value("followUp").toBool(), false);
    QCOMPARE(resultOf(finished).value("requests").toInt(), 1);
    QCOMPARE(libraries.count(), 0);
}

void RequestTicketTests::aCheckThatFailsBeforeSendingIsReported() {
    QSignalSpy finished(m_client, &ApiClient::requestFinished);
    const int before = m_server->requests().size();
    const quint64 ticket = m_client->beginRequestTicket();
    m_client->deleteEpisode(QStringLiteral("  "), false);
    m_client->endRequestTicket(ticket);

    QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 1, kWait);
    const QVariantMap result = resultOf(finished);
    QCOMPARE(result.value("ok").toBool(), false);
    QCOMPARE(result.value("requests").toInt(), 0);
    QCOMPARE(result.value("failed").toInt(), 1);
    QCOMPARE(result.value("notSent").toBool(), false);
    QCOMPARE(result.value("failures").toList().value(0).toMap().value("message").toString(),
             QStringLiteral("Episode id is required."));
    QCOMPARE(m_server->requests().size(), before);
}

void RequestTicketTests::aCallThatDoesNothingIsReportedAsNotSent() {
    QSignalSpy finished(m_client, &ApiClient::requestFinished);
    const quint64 ticket = m_client->beginRequestTicket();
    m_client->fetchSeasons(QString());  // returns without asking and without a failure
    m_client->endRequestTicket(ticket);

    QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 1, kWait);
    QCOMPARE(finished.first().at(1).toBool(), false);
    const QVariantMap result = resultOf(finished);
    QCOMPARE(result.value("notSent").toBool(), true);
    QCOMPARE(result.value("requests").toInt(), 0);
    QCOMPARE(result.value("failed").toInt(), 0);
    QCOMPARE(result.value("cancelled").toBool(), false);
}

void RequestTicketTests::aMissingServerAddressIsAFailure() {
    ApiClient client;
    client.setAuthToken(QStringLiteral("access-1"));
    QSignalSpy finished(&client, &ApiClient::requestFinished);
    const quint64 ticket = client.beginRequestTicket();
    client.fetchLibrary();
    client.endRequestTicket(ticket);
    QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 1, kWait);
    const QVariantMap result = resultOf(finished);
    QCOMPARE(result.value("ok").toBool(), false);
    QCOMPARE(result.value("requests").toInt(), 1);
    QCOMPARE(result.value("failed").toInt(), 1);
    QCOMPARE(result.value("failures").toList().value(0).toMap().value("message").toString(),
             QStringLiteral("Base URL is not set."));
}

void RequestTicketTests::followUpRequestsBelongToTheTicket() {
    // Deleting an item fetches the library again from the delete's own handler.
    m_answers.byPath.insert("/api/v1/library/items", {200, "[]", 0, true});
    QSignalSpy finished(m_client, &ApiClient::requestFinished);
    QSignalSpy deleted(m_client, &ApiClient::mediaItemDeleted);
    QSignalSpy libraries(m_client, &ApiClient::libraryReceived);

    const quint64 ticket = m_client->beginRequestTicket();
    m_client->deleteLibraryItemWithAction(QStringLiteral("item-1"), QString(), false);
    m_client->endRequestTicket(ticket);

    QTRY_COMPARE_WITH_TIMEOUT(deleted.count(), 1, kWait);
    QTRY_COMPARE_WITH_TIMEOUT(m_server->held(), 1, kWait);
    QTest::qWait(50);
    QCOMPARE(finished.count(), 0);  // the list is still on its way
    m_server->release();
    QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 1, kWait);
    QCOMPARE(libraries.count(), 1);
    QCOMPARE(finished.first().at(1).toBool(), true);
    QCOMPARE(resultOf(finished).value("requests").toInt(), 2);
    QCOMPARE(m_server->count("/api/v1/library/items/item-1"), 1);
    QCOMPARE(m_server->count("/api/v1/library/items"), 1);
}

void RequestTicketTests::aFailingFollowUpIsMarkedAsOne() {
    m_answers.byPath.insert("/api/v1/library/items", {503, R"({"message":"Busy."})", 0});
    QSignalSpy finished(m_client, &ApiClient::requestFinished);
    QSignalSpy deleted(m_client, &ApiClient::mediaItemDeleted);

    const quint64 ticket = m_client->beginRequestTicket();
    m_client->deleteLibraryItemWithAction(QStringLiteral("item-1"), QString(), false);
    m_client->endRequestTicket(ticket);

    QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 1, kWait);
    QCOMPARE(deleted.count(), 1);  // the delete itself worked
    QCOMPARE(finished.first().at(1).toBool(), false);
    const QVariantMap result = resultOf(finished);
    QCOMPARE(result.value("requests").toInt(), 2);
    QCOMPARE(result.value("failed").toInt(), 1);
    const QVariantMap failure = result.value("failures").toList().value(0).toMap();
    QCOMPARE(failure.value("endpoint").toString(), QStringLiteral("/api/v1/library/items"));
    QCOMPARE(failure.value("followUp").toBool(), true);
}

void RequestTicketTests::requestsAScreenStartsFromASignalBelongToTheTicket() {
    // Home fetches the library again when a scan completes. That fetch is part of the scan.
    connect(m_client, &ApiClient::scanCompleted, this, [this] { m_client->fetchLibrary(); });
    QSignalSpy finished(m_client, &ApiClient::requestFinished);
    QSignalSpy libraries(m_client, &ApiClient::libraryReceived);

    const quint64 ticket = m_client->beginRequestTicket();
    m_client->runScan(false);
    m_client->endRequestTicket(ticket);

    QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 1, kWait);
    QCOMPARE(libraries.count(), 1);
    QCOMPARE(resultOf(finished).value("requests").toInt(), 2);
    QCOMPARE(finished.first().at(1).toBool(), true);
}

void RequestTicketTests::aRefreshedSignInKeepsTheTicket() {
    // The access token has run out. The request waits while the sign-in is renewed and is then
    // sent with the new token: still one request, one ticket, one finished signal.
    m_answers.byPath.insert("/api/v1/auth/refresh", {200, renewedTokens(), 0});
    m_answers.byPath.insert("/api/v1/auth/session", {200, renewedSession(), 0});
    m_client->setRefreshToken(QStringLiteral("refresh-1"));
    m_client->setAccessTokenExpiresAt(QDateTime::currentDateTimeUtc().addSecs(-1).toString(Qt::ISODateWithMs));
    QSignalSpy finished(m_client, &ApiClient::requestFinished);
    QSignalSpy libraries(m_client, &ApiClient::libraryReceived);
    QSignalSpy expired(m_client, &ApiClient::authExpired);

    const quint64 ticket = m_client->beginRequestTicket();
    m_client->fetchLibrary();
    m_client->endRequestTicket(ticket);

    QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 1, kWait);
    QCOMPARE(expired.count(), 0);
    QCOMPARE(libraries.count(), 1);
    QCOMPARE(finished.first().at(1).toBool(), true);
    const QVariantMap result = resultOf(finished);
    QCOMPARE(result.value("requests").toInt(), 1);  // the renewal itself is not the screen's request
    QCOMPARE(result.value("failed").toInt(), 0);
    QCOMPARE(m_server->count("/api/v1/auth/refresh"), 1);
    QCOMPARE(m_server->count("/api/v1/auth/session"), 1);
    QCOMPARE(m_server->count("/api/v1/library/items"), 1);
    QCOMPARE(m_client->authToken(), QStringLiteral("access-2"));

    // A request the server turns away with 401 is renewed and sent again under the same ticket.
    finished.clear();
    int libraryAsks = 0;
    m_server->setHandler([this, &libraryAsks](const LocalHttpRequest &request) {
        if (request.path == "/api/v1/library/items" && libraryAsks++ == 0) {
            return LocalHttpResponse{401, R"({"message":"Expired."})", 0};
        }
        return m_answers(request);
    });
    const quint64 second = m_client->beginRequestTicket();
    m_client->fetchLibrary();
    m_client->endRequestTicket(second);
    QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 1, kWait);
    QCOMPARE(ticketOf(finished), second);
    QCOMPARE(finished.first().at(1).toBool(), true);
    QCOMPARE(resultOf(finished).value("requests").toInt(), 1);
    QCOMPARE(libraryAsks, 2);
    QCOMPARE(libraries.count(), 2);
    QCOMPARE(expired.count(), 0);
}

void RequestTicketTests::aFailedRefreshFailsTheTicket() {
    m_answers.byPath.insert("/api/v1/auth/refresh", {401, R"({"message":"Refresh token was revoked."})", 0});
    m_client->setRefreshToken(QStringLiteral("refresh-1"));
    m_client->setAccessTokenExpiresAt(QDateTime::currentDateTimeUtc().addSecs(-1).toString(Qt::ISODateWithMs));
    QSignalSpy finished(m_client, &ApiClient::requestFinished);
    QSignalSpy expired(m_client, &ApiClient::authExpired);

    const quint64 ticket = m_client->beginRequestTicket();
    m_client->fetchLibrary();
    m_client->endRequestTicket(ticket);

    QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 1, kWait);
    QCOMPARE(finished.first().at(1).toBool(), false);
    const QVariantMap result = resultOf(finished);
    QCOMPARE(result.value("requests").toInt(), 1);
    QCOMPARE(result.value("failed").toInt(), 1);
    const QVariantMap failure = result.value("failures").toList().value(0).toMap();
    QCOMPARE(failure.value("endpoint").toString(), QStringLiteral("/api/v1/library/items"));
    QCOMPARE(failure.value("message").toString(), QStringLiteral("Refresh token was revoked."));
    QCOMPARE(expired.count(), 1);
    QCOMPARE(m_server->count("/api/v1/library/items"), 0);
}

void RequestTicketTests::signingOutCancelsATicket() {
    m_answers.byPath.insert("/api/v1/library/items", {200, "[]", 0, true});
    QSignalSpy finished(m_client, &ApiClient::requestFinished);
    QSignalSpy libraries(m_client, &ApiClient::libraryReceived);
    QSignalSpy loggedOut(m_client, &ApiClient::logoutCompleted);

    const quint64 ticket = m_client->beginRequestTicket();
    m_client->fetchLibrary();
    m_client->endRequestTicket(ticket);
    QTRY_COMPARE_WITH_TIMEOUT(m_server->count("/api/v1/library/items"), 1, kWait);

    const quint64 signOut = m_client->beginRequestTicket();
    m_client->logout();
    m_client->endRequestTicket(signOut);

    QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 2, kWait);
    QCOMPARE(loggedOut.count(), 1);
    QCOMPARE(libraries.count(), 0);
    QHash<quint64, QVariantMap> results;
    for (int i = 0; i < finished.count(); ++i) {
        results.insert(ticketOf(finished, i), resultOf(finished, i));
    }
    QCOMPARE(results.value(ticket).value("cancelled").toBool(), true);
    QCOMPARE(results.value(ticket).value("ok").toBool(), false);
    QCOMPARE(results.value(ticket).value("failed").toInt(), 0);  // dropped, not failed
    QCOMPARE(results.value(signOut).value("ok").toBool(), true);
    QCOMPARE(results.value(signOut).value("requests").toInt(), 1);
    QCOMPARE(results.value(signOut).value("cancelled").toBool(), false);
}

void RequestTicketTests::signingOutWhileARequestWaitsForARenewedSignInCancelsIt() {
    // The access token has run out, so the request waits while the sign-in is renewed. The
    // renewal never answers, and the person signs out.
    m_answers.byPath.insert("/api/v1/auth/refresh", {200, renewedTokens(), 0, true});
    m_client->setRefreshToken(QStringLiteral("refresh-1"));
    m_client->setAccessTokenExpiresAt(QDateTime::currentDateTimeUtc().addSecs(-1).toString(Qt::ISODateWithMs));
    QSignalSpy finished(m_client, &ApiClient::requestFinished);
    QSignalSpy failures(m_client, &ApiClient::requestFailed);
    QSignalSpy libraries(m_client, &ApiClient::libraryReceived);

    const quint64 ticket = m_client->beginRequestTicket();
    m_client->fetchLibrary();
    m_client->endRequestTicket(ticket);
    QTRY_COMPARE_WITH_TIMEOUT(m_server->held(), 1, kWait);   // the renewal is out, the library request waits
    QCOMPARE(m_server->count("/api/v1/library/items"), 0);

    m_client->logout();

    QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 1, kWait);
    QCOMPARE(ticketOf(finished), ticket);
    const QVariantMap result = resultOf(finished);
    QCOMPARE(result.value("cancelled").toBool(), true);
    QCOMPARE(result.value("failed").toInt(), 0);   // dropped, as a request already on its way would be
    QCOMPARE(result.value("ok").toBool(), false);
    QCOMPARE(result.value("requests").toInt(), 1);
    // Whoever listens to the old signal hears what it heard before.
    QCOMPARE(failures.count(), 1);
    QCOMPARE(failures.first().at(0).toString(), QStringLiteral("/api/v1/library/items"));
    QCOMPARE(failures.first().at(1).toString(), QStringLiteral("Signed out."));
    QCOMPARE(libraries.count(), 0);
    m_server->release();
    QTest::qWait(100);
    QCOMPARE(finished.count(), 1);
    QCOMPARE(m_server->count("/api/v1/library/items"), 0);
}

void RequestTicketTests::changingTheServerCancelsATicket() {
    m_answers.byPath.insert("/api/v1/library/items", {200, "[]", 0, true});
    QSignalSpy finished(m_client, &ApiClient::requestFinished);
    const quint64 ticket = m_client->beginRequestTicket();
    m_client->fetchLibrary();
    m_client->endRequestTicket(ticket);
    QTRY_COMPARE_WITH_TIMEOUT(m_server->count("/api/v1/library/items"), 1, kWait);

    m_client->setBaseUrl(QStringLiteral("http://127.0.0.1:9"));
    QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 1, kWait);
    QCOMPARE(resultOf(finished).value("cancelled").toBool(), true);
    QCOMPARE(finished.first().at(1).toBool(), false);
}

void RequestTicketTests::aTicketThatIsNeverEndedEndsItself() {
    QSignalSpy finished(m_client, &ApiClient::requestFinished);
    QSignalSpy libraries(m_client, &ApiClient::libraryReceived);
    const quint64 ticket = m_client->beginRequestTicket();
    m_client->fetchLibrary();
    // No endRequestTicket: a screen's code threw, say.

    QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 1, kWait);
    QCOMPARE(ticketOf(finished), ticket);
    QCOMPARE(resultOf(finished).value("requests").toInt(), 1);

    // A request made later is not counted under the forgotten ticket.
    m_client->fetchLibrary();
    QTRY_COMPARE_WITH_TIMEOUT(libraries.count(), 2, kWait);
    QTest::qWait(100);
    QCOMPARE(finished.count(), 1);
}

void RequestTicketTests::ticketsInsideTicketsKeepTheirOwnRequests() {
    QSignalSpy finished(m_client, &ApiClient::requestFinished);
    const quint64 outer = m_client->beginRequestTicket();
    m_client->fetchLibrary();
    const quint64 inner = m_client->beginRequestTicket();
    m_client->fetchSeasons(QStringLiteral("series-1"));
    m_client->endRequestTicket(inner);
    m_client->fetchSeasons(QStringLiteral("series-2"));
    m_client->endRequestTicket(outer);

    QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 2, kWait);
    QHash<quint64, QVariantMap> results;
    for (int i = 0; i < finished.count(); ++i) {
        results.insert(ticketOf(finished, i), resultOf(finished, i));
    }
    QVERIFY(inner > outer);
    QCOMPARE(results.value(outer).value("requests").toInt(), 2);
    QCOMPARE(results.value(inner).value("requests").toInt(), 1);
    QCOMPARE(results.value(outer).value("ok").toBool(), true);
    QCOMPARE(results.value(inner).value("ok").toBool(), true);
}

void RequestTicketTests::endingTwiceOrEndingAnUnknownTicketIsHarmless() {
    QSignalSpy finished(m_client, &ApiClient::requestFinished);
    m_client->endRequestTicket(0);
    m_client->endRequestTicket(987654);
    const quint64 ticket = m_client->beginRequestTicket();
    m_client->fetchLibrary();
    m_client->endRequestTicket(ticket);
    m_client->endRequestTicket(ticket);
    QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 1, kWait);
    m_client->endRequestTicket(ticket);
    QTest::qWait(100);
    QCOMPARE(finished.count(), 1);
}

void RequestTicketTests::existingSignalsAreUnchanged() {
    // The same calls with and without tickets give the same old signals, in the same order, and
    // the same requests. One call at a time, so the order does not depend on the network.
    m_answers.byPath.insert("/api/v1/library/series/bad/seasons", {404, R"({"message":"No such series."})", 0});
    auto run = [this](bool withTickets) {
        ApiClient client;
        client.setBaseUrl(m_server->baseUrl());
        client.setAuthToken(QStringLiteral("access-1"));
        QStringList heard;
        connect(&client, &ApiClient::libraryReceived, this, [&heard] { heard.append(QStringLiteral("library")); });
        connect(&client, &ApiClient::seasonsReceived, this,
                [&heard](const QString &id) { heard.append(QStringLiteral("seasons ") + id); });
        connect(&client, &ApiClient::mediaItemDeleted, this,
                [&heard](const QString &id) { heard.append(QStringLiteral("deleted ") + id); });
        connect(&client, &ApiClient::requestFailedDetailed, this,
                [&heard](const QString &endpoint) { heard.append(QStringLiteral("failed in detail ") + endpoint); });
        connect(&client, &ApiClient::requestFailed, this, [&heard](const QString &endpoint, const QString &error) {
            heard.append(QStringLiteral("failed ") + endpoint + QStringLiteral(": ") + error);
        });
        const int before = m_server->requests().size();
        const QList<std::function<void()>> calls{
            [&client] { client.fetchLibrary(); },
            [&client] { client.fetchSeasons(QStringLiteral("good")); },
            [&client] { client.fetchSeasons(QStringLiteral("bad")); },
            [&client] { client.deleteEpisode(QString(), false); },
            [&client] { client.deleteLibraryItemWithAction(QStringLiteral("item-9"), QString(), false); },
        };
        const QList<int> heardAfter{1, 2, 4, 5, 7};
        for (int i = 0; i < calls.size(); ++i) {
            const quint64 ticket = withTickets ? client.beginRequestTicket() : 0;
            calls.at(i)();
            if (withTickets) {
                client.endRequestTicket(ticket);
            }
            [&] { QTRY_COMPARE_WITH_TIMEOUT(static_cast<int>(heard.size()), heardAfter.at(i), kWait); }();
        }
        QTest::qWait(50);
        heard.append(QStringLiteral("%1 requests").arg(m_server->requests().size() - before));
        return heard;
    };
    const QStringList plain = run(false);
    const QStringList ticketed = run(true);
    QCOMPARE(plain, (QStringList{
                        "library",
                        "seasons good",
                        "failed in detail /api/v1/library/series/bad/seasons",
                        "failed /api/v1/library/series/bad/seasons: No such series.",
                        "failed /api/v1/library/episodes/:id: Episode id is required.",
                        "deleted item-9",
                        "library",
                        "5 requests",
                    }));
    QCOMPARE(ticketed, plain);
}

QTEST_GUILESS_MAIN(RequestTicketTests)

#include "RequestTicketTests.moc"
