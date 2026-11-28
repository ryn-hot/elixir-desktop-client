// Tests for request tickets: one "finished" signal for the requests one user action caused.
// They drive a real ApiClient against a small HTTP server on this computer.

#include "backend/ApiClient.h"
#include "support/LocalHttpServer.h"

#include <QDateTime>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QQmlComponent>
#include <QQmlContext>
#include <QQmlEngine>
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
    void aScreenGetsBackTheTicketNumberItWasGiven();
    void episodeNamesComeOnTheirOwnSignal();
    void aFailedAskForEpisodeNamesIsHeardOnlyByItsTicket();
    void episodeNamesOfTheWrongShapeFailQuietly();
    void aFailedAskForEpisodeNamesOutsideATicketIsHeardByNobody();
    void signingOutCancelsAnAskForEpisodeNames();
    void signingOutWhileAnAskForEpisodeNamesWaitsIsHeardByNobody();
    void aFailedRenewalFailsAnAskForEpisodeNamesQuietly();
    void aRouteChangeCanKeepTheRouteSettings();
    void aRouteChangeLeavesOutEmptyAndUnknownSettings();
    void theOlderRouteChangesSendOnlyWhatTheySentBefore();
    void aRouteChangeWithoutRouteOrKindSendsNothing();
    void aRouteChangeAndItsRefreshFinishATicketOnce();
    void replacingAWireGuardProfileSendsItsIdAndTakesTheAnswer();
    void replacingAnOpenVpnProfileSendsItsIdAndThePasswordAsTyped();
    void replacingWithoutAProfileIdSendsNothing();
    void aTicketAroundSigningOutTellingTheServerHasNothingInIt();
    void readingAWatchStateSendsAGetAndPassesTheStateOn();
    void readingAWatchStateWithoutAnIdOrForASeriesSendsNothing();
    void aWatchStateAnswerThatIsNotAnObjectFails();
    void applyingAMatchTakesTheServersPlainOk();
    void applyingAMatchThatTheServerRefusesFails();
    void aFinishedScanTakesTheServersPlainOk();
    void aScanThatTheServerRefusesFails();
    void theDownloadsAreAlsoGivenAsTexts();

private:
    QList<QJsonObject> routeBodies() const;
    QList<QJsonObject> bodiesSentTo(const QByteArray &path) const;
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

// A card that says which episode a series stopped in asks for the season's episodes quietly:
// the answer comes on a signal of its own, so a classic page that listens for episodes does not
// take it for its own.
void RequestTicketTests::episodeNamesComeOnTheirOwnSignal() {
    m_answers.byPath.insert("/api/v1/library/seasons/season-2/episodes",
                            {200, R"([{"id":"ep-3","season_number":2,"episode_number":3,"absolute_episode_number":null,"title":" Low Tide "},
                                      {"id":"ep-4","season_number":2,"episode_number":4,"absolute_episode_number":16,"title":"The Night Market","runtime_seconds":2760},
                                      {"season_number":2,"episode_number":5,"title":"No id"},
                                      {"id":"ep-6","season_number":2,"episode_number":6,"title":null},
                                      {"id":"ep-7","season_number":2,"episode_number":7,"title":"Part One\n  The Return"}])", 0});
    QSignalSpy names(m_client, &ApiClient::episodeNamesReceived);
    QSignalSpy episodes(m_client, &ApiClient::episodesReceived);
    QSignalSpy failures(m_client, &ApiClient::requestFailed);
    QSignalSpy finished(m_client, &ApiClient::requestFinished);

    const quint64 ticket = m_client->beginRequestTicket();
    m_client->fetchEpisodeNames(QStringLiteral("season-2"));
    m_client->endRequestTicket(ticket);
    QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 1, kWait);
    QCOMPARE(m_server->count("/api/v1/library/seasons/season-2/episodes"), 1);
    QCOMPARE(names.count(), 1);
    QCOMPARE(episodes.count(), 0);          // the shared signal stays silent
    QCOMPARE(failures.count(), 0);
    QCOMPARE(names.first().at(0).toString(), QStringLiteral("season-2"));
    const QVariantList rows = names.first().at(1).toList();
    QCOMPARE(rows.size(), 4);               // the row with no id is left out
    QCOMPARE(rows.at(3).toMap().value("title").toString(), QStringLiteral("Part One The Return"));   // on one line
    const QVariantMap fourth = rows.at(1).toMap();
    QCOMPARE(fourth.value("id").toString(), QStringLiteral("ep-4"));
    QCOMPARE(fourth.value("season").toInt(), 2);
    QCOMPARE(fourth.value("episode").toInt(), 4);
    QCOMPARE(fourth.value("absolute").toInt(), 16);
    QCOMPARE(fourth.value("title").toString(), QStringLiteral("The Night Market"));
    QCOMPARE(fourth.size(), 5);             // the five values a card needs and no more
    QCOMPARE(rows.at(0).toMap().value("absolute").toInt(), 0);
    QCOMPARE(rows.at(0).toMap().value("title").toString(), QStringLiteral("Low Tide"));
    QCOMPARE(rows.at(2).toMap().value("title").toString(), QString());
    QCOMPARE(ticketOf(finished), ticket);
    QCOMPARE(finished.first().at(1).toBool(), true);
    QCOMPARE(resultOf(finished).value("requests").toInt(), 1);

    // no season named: nothing is sent
    QSignalSpy later(m_client, &ApiClient::requestFinished);
    const quint64 empty = m_client->beginRequestTicket();
    m_client->fetchEpisodeNames(QStringLiteral("  "));
    m_client->endRequestTicket(empty);
    QTRY_COMPARE_WITH_TIMEOUT(later.count(), 1, kWait);
    QCOMPARE(resultOf(later).value("notSent").toBool(), true);
}

// The failure is the ticket's alone: no screen that listens to requestFailed hears of it.
void RequestTicketTests::aFailedAskForEpisodeNamesIsHeardOnlyByItsTicket() {
    m_answers.byPath.insert("/api/v1/library/seasons/season-2/episodes", {500, R"({"message":"The season could not be read."})", 0});
    QSignalSpy names(m_client, &ApiClient::episodeNamesReceived);
    QSignalSpy failures(m_client, &ApiClient::requestFailed);
    QSignalSpy detailed(m_client, &ApiClient::requestFailedDetailed);
    QSignalSpy finished(m_client, &ApiClient::requestFinished);

    const quint64 ticket = m_client->beginRequestTicket();
    m_client->fetchEpisodeNames(QStringLiteral("season-2"));
    m_client->endRequestTicket(ticket);
    QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 1, kWait);
    QCOMPARE(names.count(), 0);
    QCOMPARE(failures.count(), 0);
    QCOMPARE(detailed.count(), 0);
    QCOMPARE(finished.first().at(1).toBool(), false);
    QCOMPARE(resultOf(finished).value("failed").toInt(), 1);
    QCOMPARE(resultOf(finished).value("cancelled").toBool(), false);
    const QVariantMap failure = resultOf(finished).value("failures").toList().value(0).toMap();
    QCOMPARE(failure.value("endpoint").toString(), QStringLiteral("/api/v1/library/seasons/season-2/episodes"));
    QCOMPARE(failure.value("message").toString(), QStringLiteral("The season could not be read."));

    // The ordinary request for the same address still tells everyone, as it always has.
    QSignalSpy again(m_client, &ApiClient::requestFinished);
    const quint64 loud = m_client->beginRequestTicket();
    m_client->fetchEpisodes(QStringLiteral("season-2"));
    m_client->endRequestTicket(loud);
    QTRY_COMPARE_WITH_TIMEOUT(again.count(), 1, kWait);
    QCOMPARE(failures.count(), 1);
    QCOMPARE(detailed.count(), 1);
    QCOMPARE(resultOf(again).value("failed").toInt(), 1);
}

void RequestTicketTests::episodeNamesOfTheWrongShapeFailQuietly() {
    // the default answer for this address is an object, not a list
    QSignalSpy names(m_client, &ApiClient::episodeNamesReceived);
    QSignalSpy failures(m_client, &ApiClient::requestFailed);
    QSignalSpy finished(m_client, &ApiClient::requestFinished);
    const quint64 ticket = m_client->beginRequestTicket();
    m_client->fetchEpisodeNames(QStringLiteral("season-9"));
    m_client->endRequestTicket(ticket);
    QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 1, kWait);
    QCOMPARE(names.count(), 0);
    QCOMPARE(failures.count(), 0);
    QCOMPARE(finished.first().at(1).toBool(), false);
    const QVariantMap failure = resultOf(finished).value("failures").toList().value(0).toMap();
    QCOMPARE(failure.value("endpoint").toString(), QStringLiteral("/api/v1/library/seasons/:id/episodes"));
    QCOMPARE(failure.value("message").toString(), QStringLiteral("Episodes response was not a list."));
}

// What the client logs, so a test can wait until an answer has been handled without a signal
// to wait for: the client logs each answer in the same step in which it deals with it.
QStringList *g_logged = nullptr;
void keepLog(QtMsgType, const QMessageLogContext &, const QString &message) {
    if (g_logged) {
        g_logged->append(message);
    }
}

void RequestTicketTests::aFailedAskForEpisodeNamesOutsideATicketIsHeardByNobody() {
    m_answers.byPath.insert("/api/v1/library/seasons/season-2/episodes", {404, R"({"message":"season not found"})", 0});
    QSignalSpy names(m_client, &ApiClient::episodeNamesReceived);
    QSignalSpy failures(m_client, &ApiClient::requestFailed);
    QSignalSpy detailed(m_client, &ApiClient::requestFailedDetailed);
    QSignalSpy finished(m_client, &ApiClient::requestFinished);
    QStringList logged;
    g_logged = &logged;
    const QtMessageHandler before = qInstallMessageHandler(keepLog);
    m_client->fetchEpisodeNames(QStringLiteral("season-2"));
    const auto handled = [&logged]() {
        for (const QString &line : logged) {
            if (line.contains(QStringLiteral("API response")) && line.contains(QStringLiteral("seasons/season-2/episodes"))) {
                return true;
            }
        }
        return false;
    };
    const bool seen = QTest::qWaitFor(handled, kWait);
    qInstallMessageHandler(before);
    g_logged = nullptr;
    QVERIFY2(seen, "the client never logged the answer to the quiet request");
    // The answer has been dealt with: nobody was told.
    QCOMPARE(names.count(), 0);
    QCOMPARE(failures.count(), 0);
    QCOMPARE(detailed.count(), 0);
    QCOMPARE(finished.count(), 0);
}

void RequestTicketTests::signingOutCancelsAnAskForEpisodeNames() {
    m_answers.byPath.insert("/api/v1/library/seasons/season-2/episodes", {200, "[]", 0, true});
    QSignalSpy finished(m_client, &ApiClient::requestFinished);
    QSignalSpy names(m_client, &ApiClient::episodeNamesReceived);
    QSignalSpy failures(m_client, &ApiClient::requestFailed);

    const quint64 ticket = m_client->beginRequestTicket();
    m_client->fetchEpisodeNames(QStringLiteral("season-2"));
    m_client->endRequestTicket(ticket);
    QTRY_COMPARE_WITH_TIMEOUT(m_server->count("/api/v1/library/seasons/season-2/episodes"), 1, kWait);

    m_client->logout();
    QTRY_VERIFY_WITH_TIMEOUT(finished.count() >= 1, kWait);
    QHash<quint64, QVariantMap> results;
    for (int i = 0; i < finished.count(); ++i) {
        results.insert(ticketOf(finished, i), resultOf(finished, i));
    }
    QVERIFY(results.contains(ticket));
    QCOMPARE(results.value(ticket).value("cancelled").toBool(), true);
    QCOMPARE(results.value(ticket).value("failed").toInt(), 0);
    QCOMPARE(names.count(), 0);
    QCOMPARE(failures.count(), 0);
}

// The access token has run out, so the quiet request waits while the sign-in is renewed. The
// renewal never answers and the person signs out. A loud request in that place tells every
// screen "Signed out." (signingOutWhileARequestWaitsForARenewedSignInCancelsIt); this one tells nobody.
void RequestTicketTests::signingOutWhileAnAskForEpisodeNamesWaitsIsHeardByNobody() {
    m_answers.byPath.insert("/api/v1/auth/refresh", {200, renewedTokens(), 0, true});
    m_client->setRefreshToken(QStringLiteral("refresh-1"));
    m_client->setAccessTokenExpiresAt(QDateTime::currentDateTimeUtc().addSecs(-1).toString(Qt::ISODateWithMs));
    QSignalSpy finished(m_client, &ApiClient::requestFinished);
    QSignalSpy failures(m_client, &ApiClient::requestFailed);
    QSignalSpy detailed(m_client, &ApiClient::requestFailedDetailed);
    QSignalSpy names(m_client, &ApiClient::episodeNamesReceived);

    const quint64 ticket = m_client->beginRequestTicket();
    m_client->fetchEpisodeNames(QStringLiteral("season-2"));
    m_client->endRequestTicket(ticket);
    QTRY_COMPARE_WITH_TIMEOUT(m_server->held(), 1, kWait);   // the renewal is out, the quiet request waits
    QCOMPARE(m_server->count("/api/v1/library/seasons/season-2/episodes"), 0);

    m_client->logout();

    QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 1, kWait);
    QCOMPARE(ticketOf(finished), ticket);
    const QVariantMap result = resultOf(finished);
    QCOMPARE(result.value("cancelled").toBool(), true);
    QCOMPARE(result.value("failed").toInt(), 0);
    QCOMPARE(result.value("ok").toBool(), false);
    QCOMPARE(failures.count(), 0);          // the whole point: no screen hears "Signed out." for it
    QCOMPARE(detailed.count(), 0);
    QCOMPARE(names.count(), 0);
    m_server->release();
    QTest::qWait(100);
    QCOMPARE(finished.count(), 1);
    QCOMPARE(failures.count(), 0);
}

// The renewal is refused. A loud request then reports through requestFailed; the quiet one
// fails its ticket and tells no screen. Signing out happens all the same.
void RequestTicketTests::aFailedRenewalFailsAnAskForEpisodeNamesQuietly() {
    m_answers.byPath.insert("/api/v1/auth/refresh", {401, R"({"message":"Refresh token was revoked."})", 0});
    m_client->setRefreshToken(QStringLiteral("refresh-1"));
    m_client->setAccessTokenExpiresAt(QDateTime::currentDateTimeUtc().addSecs(-1).toString(Qt::ISODateWithMs));
    QSignalSpy finished(m_client, &ApiClient::requestFinished);
    QSignalSpy expired(m_client, &ApiClient::authExpired);
    QSignalSpy failures(m_client, &ApiClient::requestFailed);
    QSignalSpy detailed(m_client, &ApiClient::requestFailedDetailed);

    const quint64 ticket = m_client->beginRequestTicket();
    m_client->fetchEpisodeNames(QStringLiteral("season-2"));
    m_client->endRequestTicket(ticket);

    QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 1, kWait);
    QCOMPARE(finished.first().at(1).toBool(), false);
    const QVariantMap result = resultOf(finished);
    QCOMPARE(result.value("requests").toInt(), 1);
    QCOMPARE(result.value("failed").toInt(), 1);
    const QVariantMap failure = result.value("failures").toList().value(0).toMap();
    QCOMPARE(failure.value("endpoint").toString(), QStringLiteral("/api/v1/library/seasons/season-2/episodes"));
    QCOMPARE(failure.value("message").toString(), QStringLiteral("Refresh token was revoked."));
    QCOMPARE(expired.count(), 1);           // the sign-in is over for everyone, as before
    // The refused renewal is announced as it always was, under its own address. The quiet
    // request that was waiting for it is announced to no screen.
    for (const QList<QVariant> &told : failures) {
        QVERIFY2(!told.at(0).toString().contains(QStringLiteral("/library/seasons/")), qPrintable(told.at(0).toString()));
    }
    for (const QList<QVariant> &told : detailed) {
        QVERIFY2(!told.at(0).toString().contains(QStringLiteral("/library/seasons/")), qPrintable(told.at(0).toString()));
    }
    QCOMPARE(m_server->count("/api/v1/library/seasons/season-2/episodes"), 0);

    // The same with the ordinary request, to show the difference is the quiet one's: it is announced.
    m_client->setAuthToken(QStringLiteral("access-1"));
    m_client->setRefreshToken(QStringLiteral("refresh-1"));
    m_client->setAccessTokenExpiresAt(QDateTime::currentDateTimeUtc().addSecs(-1).toString(Qt::ISODateWithMs));
    failures.clear();
    QSignalSpy again(m_client, &ApiClient::requestFinished);
    const quint64 loud = m_client->beginRequestTicket();
    m_client->fetchEpisodes(QStringLiteral("season-2"));
    m_client->endRequestTicket(loud);
    QTRY_COMPARE_WITH_TIMEOUT(again.count(), 1, kWait);
    bool announced = false;
    for (const QList<QVariant> &told : failures) {
        announced = announced || told.at(0).toString() == QStringLiteral("/api/v1/library/seasons/season-2/episodes");
    }
    QVERIFY(announced);
}

// A screen keeps the number beginRequestTicket gave it and compares it with the one
// requestFinished carries. Both cross from C++ (a 64-bit count) into QML (a number), so the
// comparison is made here in QML, as a screen makes it.
void RequestTicketTests::aScreenGetsBackTheTicketNumberItWasGiven() {
    QQmlEngine engine;
    engine.rootContext()->setContextProperty(QStringLiteral("apiClient"), m_client);
    QQmlComponent component(&engine);
    component.setData(R"QML(
        import QtQml
        QtObject {
            id: screen
            property double mine: 0
            property int answers: 0
            property bool same: false
            property bool sameInResult: false
            function ask() {
                mine = apiClient.beginRequestTicket()
                apiClient.fetchLibrary()
                apiClient.endRequestTicket(mine)
            }
            property Connections listener: Connections {
                target: apiClient
                function onRequestFinished(ticket, ok, result) {
                    screen.answers += 1
                    screen.same = ticket === screen.mine
                    screen.sameInResult = result.ticket === screen.mine
                }
            }
        }
    )QML", QUrl(QStringLiteral("test:/a-screen.qml")));
    QTRY_VERIFY_WITH_TIMEOUT(component.status() != QQmlComponent::Loading, kWait);
    QVERIFY2(component.isReady(), qPrintable(component.errorString()));
    std::unique_ptr<QObject> screen(component.create());
    QVERIFY(screen);
    // not the first ticket of the run: a few have been given out before
    for (int i = 0; i < 3; ++i) {
        m_client->endRequestTicket(m_client->beginRequestTicket());
    }
    QVERIFY(QMetaObject::invokeMethod(screen.get(), "ask"));
    QVERIFY(screen->property("mine").toDouble() > 3.0);
    QTRY_VERIFY_WITH_TIMEOUT(screen->property("same").toBool(), kWait);
    QVERIFY(screen->property("sameInResult").toBool());
}

namespace {

const QByteArray kTorrentRoute = "/api/v1/download-broker/routes/downloaders.torrent.default";

}  // namespace

// The bodies of every route change sent so far, oldest first.
QList<QJsonObject> RequestTicketTests::routeBodies() const {
    QList<QJsonObject> bodies;
    for (const LocalHttpRequest &request : m_server->requests()) {
        if (request.method == "PUT" && request.path == kTorrentRoute) {
            bodies.append(QJsonDocument::fromJson(request.body).object());
        }
    }
    return bodies;
}

// The server replaces a route's whole binding on every change. A screen hands the route's own
// record back, so the folder, category, network profile and pinned provider survive.
void RequestTicketTests::aRouteChangeCanKeepTheRouteSettings() {
    const QVariantMap record{
        {"logicalId", "downloaders.torrent.default"},
        {"ownerId", "default"},
        {"bindingKind", "managed_protected"},
        {"providerId", "40000000-0000-4000-8000-000000000004"},
        {"profileId", "vpn-1"},
        {"category", "movies"},
        {"downloadPath", "/downloads/movies"},
        {"allowSharedPath", true},
        {"status", "selected"},
        {"blocker", QVariant()},
    };
    m_client->updateDownloadBrokerRouteKeeping(
        QStringLiteral("downloaders.torrent.default"), QStringLiteral("external"), QStringLiteral("default"), record);
    QTRY_COMPARE_WITH_TIMEOUT(m_server->count("/api/v1/download-broker/routes"), 1, kWait);
    const QList<QJsonObject> bodies = routeBodies();
    QCOMPARE(bodies.size(), 1);
    QCOMPARE(bodies.first(), (QJsonObject{
                                 {"bindingKind", "external"},
                                 {"providerId", "40000000-0000-4000-8000-000000000004"},
                                 {"profileId", "vpn-1"},
                                 {"category", "movies"},
                                 {"downloadPath", "/downloads/movies"},
                                 {"allowSharedPath", true},
                             }));

    // An extension's own route carries its owner; the owner in keep never wins.
    m_client->updateDownloadBrokerRouteKeeping(
        QStringLiteral("downloaders.torrent.default"), QStringLiteral(" debrid "), QStringLiteral(" ext.one "),
        QVariantMap{{"ownerId", "ext.other"}, {"bindingKind", "auto"}, {"category", "ext-one-torrent"}});
    QTRY_COMPARE_WITH_TIMEOUT(routeBodies().size(), 2, kWait);
    QCOMPARE(routeBodies().at(1), (QJsonObject{
                                      {"bindingKind", "debrid"},
                                      {"ownerId", "ext.one"},
                                      {"category", "ext-one-torrent"},
                                  }));
}

void RequestTicketTests::aRouteChangeLeavesOutEmptyAndUnknownSettings() {
    m_client->updateDownloadBrokerRouteKeeping(
        QStringLiteral("downloaders.torrent.default"), QStringLiteral("auto"), QStringLiteral("default"),
        QVariantMap{
            {"providerId", QVariant()},
            {"profileId", ""},
            {"category", "  "},
            {"allowSharedPath", false},
            {"somethingElse", "ignored"},
            {"candidates", QVariantList{1, 2}},
        });
    QTRY_COMPARE_WITH_TIMEOUT(routeBodies().size(), 1, kWait);
    QCOMPARE(routeBodies().first(), (QJsonObject{{"bindingKind", "auto"}}));

    m_client->updateDownloadBrokerRouteKeeping(
        QStringLiteral("downloaders.torrent.default"), QStringLiteral("auto"), QString(), QVariantMap());
    QTRY_COMPARE_WITH_TIMEOUT(routeBodies().size(), 2, kWait);
    QCOMPARE(routeBodies().at(1), (QJsonObject{{"bindingKind", "auto"}}));
}

void RequestTicketTests::theOlderRouteChangesSendOnlyWhatTheySentBefore() {
    m_client->updateDownloadBrokerRoute(QStringLiteral("downloaders.torrent.default"), QStringLiteral("external"));
    QTRY_COMPARE_WITH_TIMEOUT(routeBodies().size(), 1, kWait);
    m_client->updateDownloadBrokerRouteForOwner(
        QStringLiteral("downloaders.torrent.default"), QStringLiteral("external"), QStringLiteral("default"));
    QTRY_COMPARE_WITH_TIMEOUT(routeBodies().size(), 2, kWait);
    m_client->updateDownloadBrokerRouteForOwner(
        QStringLiteral("downloaders.torrent.default"), QStringLiteral("debrid"), QStringLiteral("ext.one"));
    QTRY_COMPARE_WITH_TIMEOUT(routeBodies().size(), 3, kWait);
    const QList<QJsonObject> bodies = routeBodies();
    QCOMPARE(bodies.at(0), (QJsonObject{{"bindingKind", "external"}}));
    QCOMPARE(bodies.at(1), (QJsonObject{{"bindingKind", "external"}}));
    QCOMPARE(bodies.at(2), (QJsonObject{{"bindingKind", "debrid"}, {"ownerId", "ext.one"}}));
}

void RequestTicketTests::aRouteChangeWithoutRouteOrKindSendsNothing() {
    QSignalSpy failures(m_client, &ApiClient::requestFailed);
    QSignalSpy finished(m_client, &ApiClient::requestFinished);
    const QVariantMap keep{{"category", "movies"}};
    const quint64 ticket = m_client->beginRequestTicket();
    m_client->updateDownloadBrokerRouteKeeping(QStringLiteral("  "), QStringLiteral("external"), QString(), keep);
    m_client->endRequestTicket(ticket);
    m_client->updateDownloadBrokerRouteKeeping(
        QStringLiteral("downloaders.torrent.default"), QString(), QString(), keep);
    // The older call, for comparison.
    m_client->updateDownloadBrokerRouteForOwner(QString(), QStringLiteral("external"), QString());

    QCOMPARE(failures.count(), 3);
    for (const QList<QVariant> &failure : failures) {
        QCOMPARE(failure.at(0).toString(), QStringLiteral("/api/v1/download-broker/routes"));
        QCOMPARE(failure.at(1).toString(), QStringLiteral("Route and binding kind are required."));
    }
    QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 1, kWait);
    const QVariantMap result = resultOf(finished);
    QCOMPARE(result.value("ok").toBool(), false);
    QCOMPARE(result.value("requests").toInt(), 0);
    QCOMPARE(result.value("failed").toInt(), 1);
    QTest::qWait(50);
    QCOMPARE(m_server->requests().size(), 0);
}

void RequestTicketTests::aRouteChangeAndItsRefreshFinishATicketOnce() {
    m_answers.byPath.insert("/api/v1/download-broker/routes", {200, R"({"routes":[]})", 0, true});
    QSignalSpy finished(m_client, &ApiClient::requestFinished);
    const quint64 ticket = m_client->beginRequestTicket();
    m_client->updateDownloadBrokerRouteKeeping(
        QStringLiteral("downloaders.torrent.default"), QStringLiteral("external"), QStringLiteral("default"),
        QVariantMap{{"category", "movies"}});
    m_client->endRequestTicket(ticket);

    QTRY_COMPARE_WITH_TIMEOUT(m_server->held(), 1, kWait);
    QTest::qWait(50);
    QCOMPARE(finished.count(), 0);  // the refreshed list is still on its way
    m_server->release();
    QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 1, kWait);
    QCOMPARE(ticketOf(finished), ticket);
    QCOMPARE(finished.first().at(1).toBool(), true);
    QCOMPARE(resultOf(finished).value("requests").toInt(), 2);
    QCOMPARE(m_server->count(kTorrentRoute), 1);
    QCOMPARE(m_server->count("/api/v1/download-broker/routes"), 1);
    QTest::qWait(100);
    QCOMPARE(finished.count(), 1);
}

namespace {
const QByteArray kWireGuardImport = "/api/v1/network/protection/import/wireguard";
const QByteArray kOpenVpnImport = "/api/v1/network/protection/import/openvpn";
const QByteArray kImportAnswer =
    R"({"profile":{"id":"vpn-1","name":"Home","status":"unknown"},"checks":[],"blocker":null})";
}  // namespace

QList<QJsonObject> RequestTicketTests::bodiesSentTo(const QByteArray &path) const {
    QList<QJsonObject> bodies;
    for (const LocalHttpRequest &request : m_server->requests()) {
        if (request.path == path) {
            bodies.append(QJsonDocument::fromJson(request.body).object());
        }
    }
    return bodies;
}

void RequestTicketTests::replacingAWireGuardProfileSendsItsIdAndTakesTheAnswer() {
    m_answers.byPath.insert(kWireGuardImport, {200, kImportAnswer, 0});
    QSignalSpy finished(m_client, &ApiClient::requestFinished);
    const quint64 ticket = m_client->beginRequestTicket();
    m_client->replaceWireGuardProfile(
        QStringLiteral(" vpn-1 "), QStringLiteral(" Home "), QStringLiteral(" [Interface]\nPrivateKey = x\n "),
        QStringLiteral(" mullvad "), 51413, QStringLiteral("UDP"), QString());
    m_client->endRequestTicket(ticket);
    QVERIFY(m_client->networkProtectionLoading());

    QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 1, kWait);
    QCOMPARE(finished.first().at(1).toBool(), true);
    QCOMPARE(resultOf(finished).value("requests").toInt(), 4);  // the import and its three follow-ups
    QVERIFY(!m_client->networkProtectionLoading());
    QCOMPARE(m_client->networkProtectionImportResult().value("profile").toMap().value("id").toString(),
             QStringLiteral("vpn-1"));
    QCOMPARE(m_server->count("/api/v1/network/protection/profiles"), 1);
    QCOMPARE(m_server->count("/api/v1/network/protection/status"), 1);
    QCOMPARE(m_server->count("/api/v1/network/protection/qbittorrent/listen-port-sync"), 1);
    const QJsonObject sent = bodiesSentTo(kWireGuardImport).value(0);
    QCOMPARE(sent, (QJsonObject{
                       {"profileId", "vpn-1"},
                       {"name", "Home"},
                       {"config", "[Interface]\nPrivateKey = x"},
                       {"provider", "mullvad"},
                       {"forwardedPort", QJsonObject{{"port", 51413}, {"protocol", "udp"}, {"source", "profile_config"}}},
                   }));

    // The old call with the same values sends the same body, without an id.
    m_client->importWireGuardProfileWithOptions(
        QStringLiteral(" Home "), QStringLiteral(" [Interface]\nPrivateKey = x\n "),
        QStringLiteral(" mullvad "), 51413, QStringLiteral("UDP"), QString());
    QTRY_COMPARE_WITH_TIMEOUT(bodiesSentTo(kWireGuardImport).size(), 2, kWait);
    QJsonObject withoutId = sent;
    withoutId.remove("profileId");
    QCOMPARE(bodiesSentTo(kWireGuardImport).at(1), withoutId);
}

void RequestTicketTests::replacingAnOpenVpnProfileSendsItsIdAndThePasswordAsTyped() {
    m_answers.byPath.insert(kOpenVpnImport, {200, kImportAnswer, 0});
    QSignalSpy finished(m_client, &ApiClient::requestFinished);
    const quint64 ticket = m_client->beginRequestTicket();
    m_client->replaceOpenVpnProfile(
        QStringLiteral("vpn-2"), QString(), QStringLiteral("client\nremote example.test 1194\n"),
        QStringLiteral(" person "), QStringLiteral(" secret pass "), QString(), 0, QString(), QString());
    m_client->endRequestTicket(ticket);

    QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 1, kWait);
    QCOMPARE(finished.first().at(1).toBool(), true);
    QCOMPARE(resultOf(finished).value("requests").toInt(), 4);
    QVERIFY(!m_client->networkProtectionLoading());
    QVERIFY(!m_client->networkProtectionImportResult().isEmpty());
    QCOMPARE(m_server->count("/api/v1/network/protection/qbittorrent/listen-port-sync"), 1);
    const QJsonObject sent = bodiesSentTo(kOpenVpnImport).value(0);
    QCOMPARE(sent, (QJsonObject{
                       {"profileId", "vpn-2"},
                       {"name", "Imported OpenVPN"},
                       {"config", "client\nremote example.test 1194"},
                       {"username", "person"},
                       {"password", " secret pass "},
                   }));

    // A password of only spaces counts as none.
    m_client->replaceOpenVpnProfile(
        QStringLiteral("vpn-2"), QStringLiteral("Work"), QStringLiteral("client"),
        QStringLiteral("person"), QStringLiteral("   "), QStringLiteral("proton"), 0, QString(), QString());
    QTRY_COMPARE_WITH_TIMEOUT(bodiesSentTo(kOpenVpnImport).size(), 2, kWait);
    QVERIFY(!bodiesSentTo(kOpenVpnImport).at(1).contains("password"));
    QCOMPARE(bodiesSentTo(kOpenVpnImport).at(1).value("provider").toString(), QStringLiteral("proton"));

    // The old call still trims the password and sends no id; everything else matches.
    m_client->importOpenVpnProfileWithOptions(
        QString(), QStringLiteral("client\nremote example.test 1194\n"),
        QStringLiteral(" person "), QStringLiteral(" secret pass "), QString(), 0, QString(), QString());
    QTRY_COMPARE_WITH_TIMEOUT(bodiesSentTo(kOpenVpnImport).size(), 3, kWait);
    QJsonObject expectedOld = sent;
    expectedOld.remove("profileId");
    expectedOld.insert("password", "secret pass");
    QCOMPARE(bodiesSentTo(kOpenVpnImport).at(2), expectedOld);
}

void RequestTicketTests::replacingWithoutAProfileIdSendsNothing() {
    QSignalSpy failures(m_client, &ApiClient::requestFailed);
    QSignalSpy finished(m_client, &ApiClient::requestFinished);
    const quint64 ticket = m_client->beginRequestTicket();
    m_client->replaceWireGuardProfile(
        QStringLiteral("  "), QStringLiteral("Home"), QStringLiteral("[Interface]"), QString(), 0, QString(), QString());
    m_client->endRequestTicket(ticket);
    m_client->replaceOpenVpnProfile(
        QString(), QStringLiteral("Work"), QStringLiteral("client"), QString(), QString(), QString(), 0, QString(), QString());

    QCOMPARE(failures.count(), 2);
    QCOMPARE(failures.at(0).at(0).toString(), QString::fromLatin1(kWireGuardImport));
    QCOMPARE(failures.at(0).at(1).toString(), QStringLiteral("Network profile id is required."));
    QCOMPARE(failures.at(1).at(0).toString(), QString::fromLatin1(kOpenVpnImport));
    QCOMPARE(failures.at(1).at(1).toString(), QStringLiteral("Network profile id is required."));
    QVERIFY(!m_client->networkProtectionLoading());
    QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 1, kWait);
    QCOMPARE(resultOf(finished).value("ok").toBool(), false);
    QCOMPARE(resultOf(finished).value("requests").toInt(), 0);
    QTest::qWait(50);
    QCOMPARE(m_server->requests().size(), 0);
}

// The log-out request goes outside tickets, so a ticket around the call has nothing in it.
void RequestTicketTests::aTicketAroundSigningOutTellingTheServerHasNothingInIt() {
    QSignalSpy finished(m_client, &ApiClient::requestFinished);
    QSignalSpy told(m_client, &ApiClient::serverToldOfSignOut);
    const quint64 ticket = m_client->beginRequestTicket();
    m_client->signOutTellingServer(5000);
    m_client->endRequestTicket(ticket);
    QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 1, kWait);
    QCOMPARE(resultOf(finished).value("requests").toInt(), 0);
    QCOMPARE(resultOf(finished).value("notSent").toBool(), true);
    QTRY_COMPARE_WITH_TIMEOUT(told.count(), 1, kWait);
    QCOMPARE(told.first().at(0).toBool(), true);
    QCOMPARE(m_server->count("/api/v1/auth/logout"), 1);
}

namespace {
QByteArray watchStateAnswer(const QString &type, const QString &id, bool watched) {
    return QJsonDocument(QJsonObject{
        {"ok", true},
        {"action", "get"},
        {"playback_state", QJsonObject{
            {"item_type", type},
            {"item_id", id},
            {"resume_seconds", 125.5},
            {"duration_seconds", 5400},
            {"watched", watched},
            {"watched_at", watched ? QJsonValue("2026-11-17T20:30:00+00:00") : QJsonValue()},
            {"last_played_at", QJsonValue()},
            {"state_source", QJsonValue()},
        }},
    }).toJson(QJsonDocument::Compact);
}
}  // namespace

void RequestTicketTests::readingAWatchStateSendsAGetAndPassesTheStateOn() {
    m_answers.byPath.insert("/api/v1/items/movie/film%201/watch-state",
                            {200, watchStateAnswer("movie", "film 1", true), 0});
    m_answers.byPath.insert("/api/v1/items/episode/ep-2/watch-state",
                            {200, watchStateAnswer("episode", "ep-2", false), 0});
    QSignalSpy received(m_client, &ApiClient::mediaWatchStateReceived);
    QSignalSpy finished(m_client, &ApiClient::requestFinished);
    QSignalSpy failures(m_client, &ApiClient::requestFailed);

    const quint64 ticket = m_client->beginRequestTicket();
    m_client->fetchMediaItemWatchState(QStringLiteral(" Movie "), QStringLiteral(" film 1 "));
    m_client->endRequestTicket(ticket);
    QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 1, kWait);
    QCOMPARE(ticketOf(finished), ticket);
    QCOMPARE(finished.first().at(1).toBool(), true);
    QCOMPARE(resultOf(finished).value("requests").toInt(), 1);  // no follow-up request
    QCOMPARE(received.count(), 1);
    QCOMPARE(received.first().at(0).toString(), QStringLiteral("film 1"));
    QCOMPARE(received.first().at(1).toString(), QStringLiteral("movie"));
    const QVariantMap movieState = received.first().at(2).toMap();
    QCOMPARE(movieState.value("watched").toBool(), true);
    QCOMPARE(movieState.value("item_id").toString(), QStringLiteral("film 1"));
    QCOMPARE(movieState.value("resume_seconds").toDouble(), 125.5);
    QCOMPARE(movieState.value("watched_at").toString(), QStringLiteral("2026-11-17T20:30:00+00:00"));
    QVERIFY(!movieState.contains("ok"));     // the state itself, not the wrapper

    m_client->fetchMediaItemWatchState(QStringLiteral("episode"), QStringLiteral("ep-2"));
    QTRY_COMPARE_WITH_TIMEOUT(received.count(), 2, kWait);
    QCOMPARE(received.at(1).at(0).toString(), QStringLiteral("ep-2"));
    QCOMPARE(received.at(1).at(1).toString(), QStringLiteral("episode"));
    QCOMPARE(received.at(1).at(2).toMap().value("watched").toBool(), false);

    QCOMPARE(m_server->requests().size(), 2);
    for (const LocalHttpRequest &request : m_server->requests()) {
        QCOMPARE(request.method, QByteArray("GET"));
        QCOMPARE(request.headers.value("authorization"), QByteArray("Bearer access-1"));
    }
    QCOMPARE(m_server->count("/api/v1/items/movie/film%201/watch-state"), 1);
    QCOMPARE(m_server->count("/api/v1/items/episode/ep-2/watch-state"), 1);
    QCOMPARE(failures.count(), 0);
}

void RequestTicketTests::readingAWatchStateWithoutAnIdOrForASeriesSendsNothing() {
    QSignalSpy failures(m_client, &ApiClient::requestFailed);
    QSignalSpy received(m_client, &ApiClient::mediaWatchStateReceived);
    m_client->fetchMediaItemWatchState(QStringLiteral("movie"), QStringLiteral("   "));
    m_client->fetchMediaItemWatchState(QStringLiteral("tv"), QStringLiteral("show-1"));
    m_client->fetchMediaItemWatchState(QString(), QStringLiteral("film-1"));
    QCOMPARE(failures.count(), 3);
    for (const QList<QVariant> &failure : failures) {
        QCOMPARE(failure.at(0).toString(), QStringLiteral("/api/v1/items/:item_type/:item_id/watch-state"));
        QVERIFY(!failure.at(1).toString().isEmpty());
    }
    QCOMPARE(failures.at(0).at(1).toString(), QStringLiteral("Media item id is required."));
    QTest::qWait(50);
    QCOMPARE(m_server->requests().size(), 0);
    QCOMPARE(received.count(), 0);
}

void RequestTicketTests::aWatchStateAnswerThatIsNotAnObjectFails() {
    m_answers.byPath.insert("/api/v1/items/movie/film-1/watch-state", {200, "[]", 0});
    QSignalSpy failures(m_client, &ApiClient::requestFailed);
    QSignalSpy received(m_client, &ApiClient::mediaWatchStateReceived);
    QSignalSpy finished(m_client, &ApiClient::requestFinished);
    const quint64 ticket = m_client->beginRequestTicket();
    m_client->fetchMediaItemWatchState(QStringLiteral("movie"), QStringLiteral("film-1"));
    m_client->endRequestTicket(ticket);
    QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 1, kWait);
    QCOMPARE(finished.first().at(1).toBool(), false);
    QCOMPARE(failures.count(), 1);
    QCOMPARE(failures.first().at(0).toString(), QStringLiteral("/api/v1/items/movie/film-1/watch-state"));
    QCOMPARE(failures.first().at(1).toString(), QStringLiteral("Watch state response was not an object."));
    QCOMPARE(received.count(), 0);
}

#include "RequestTicketTests.moc"

// The server answers a match that was applied with the JSON string "ok", not with an object.
void RequestTicketTests::applyingAMatchTakesTheServersPlainOk() {
    m_answers.byPath.insert("/api/v1/library/review/queue/review-1/apply", {200, "\"ok\"", 0});
    QSignalSpy applied(m_client, &ApiClient::reviewApplied);
    QSignalSpy finished(m_client, &ApiClient::requestFinished);
    QSignalSpy failures(m_client, &ApiClient::requestFailed);

    const quint64 ticket = m_client->beginRequestTicket();
    m_client->applyReviewMatch(QStringLiteral("review-1"), QStringLiteral("movie"),
                               QVariantMap{{"imdb", "tt0000001"}, {"tmdb", ""}}, QString());
    m_client->endRequestTicket(ticket);
    QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 1, kWait);
    QCOMPARE(ticketOf(finished), ticket);
    QCOMPARE(finished.first().at(1).toBool(), true);
    QCOMPARE(resultOf(finished).value("requests").toInt(), 1);  // no follow-up request
    QCOMPARE(applied.count(), 1);
    QCOMPARE(applied.first().at(0).toString(), QStringLiteral("review-1"));
    QCOMPARE(failures.count(), 0);

    const QList<QJsonObject> bodies = bodiesSentTo("/api/v1/library/review/queue/review-1/apply");
    QCOMPARE(bodies.size(), 1);
    QCOMPARE(bodies.first().value("library_type").toString(), QStringLiteral("movie"));
    const QJsonObject ids = bodies.first().value("external_ids").toObject();
    QCOMPARE(ids.value("imdb").toString(), QStringLiteral("tt0000001"));
    QVERIFY(!ids.contains("tmdb"));            // an empty id is left out, as before
    QVERIFY(!bodies.first().contains("normalized_key"));
}

void RequestTicketTests::applyingAMatchThatTheServerRefusesFails() {
    m_answers.byPath.insert("/api/v1/library/review/queue/review-2/apply",
                            {400, "{\"error\":\"invalid library_type\"}", 0});
    QSignalSpy applied(m_client, &ApiClient::reviewApplied);
    QSignalSpy finished(m_client, &ApiClient::requestFinished);

    const quint64 ticket = m_client->beginRequestTicket();
    m_client->applyReviewMatch(QStringLiteral("review-2"), QStringLiteral("film"), QVariantMap{{"imdb", "tt0000002"}}, QString());
    m_client->endRequestTicket(ticket);
    QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 1, kWait);
    QCOMPARE(finished.first().at(1).toBool(), false);
    QCOMPARE(applied.count(), 0);
}

// The server answers a scan that ran to its end with the JSON string "ok", as it answers an
// applied match. Read as a failure, "Look for new files" ended as failed after every scan.
void RequestTicketTests::aFinishedScanTakesTheServersPlainOk() {
    m_answers.byPath.insert("/api/v1/library/scan?force_metadata=false", {200, "\"ok\"", 0});
    QSignalSpy completed(m_client, &ApiClient::scanCompleted);
    QSignalSpy finished(m_client, &ApiClient::requestFinished);
    QSignalSpy failures(m_client, &ApiClient::requestFailed);

    const quint64 ticket = m_client->beginRequestTicket();
    m_client->runScan(false);
    m_client->endRequestTicket(ticket);
    QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 1, kWait);
    QCOMPARE(ticketOf(finished), ticket);
    QCOMPARE(finished.first().at(1).toBool(), true);
    QCOMPARE(completed.count(), 1);
    QCOMPARE(failures.count(), 0);
}

void RequestTicketTests::aScanThatTheServerRefusesFails() {
    m_answers.byPath.insert("/api/v1/library/scan?force_metadata=true",
                            {500, "{\"message\":\"database is locked\"}", 0});
    QSignalSpy completed(m_client, &ApiClient::scanCompleted);
    QSignalSpy finished(m_client, &ApiClient::requestFinished);
    QSignalSpy failures(m_client, &ApiClient::requestFailed);

    const quint64 ticket = m_client->beginRequestTicket();
    m_client->runScan(true);
    m_client->endRequestTicket(ticket);
    QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 1, kWait);
    QCOMPARE(finished.first().at(1).toBool(), false);
    QCOMPARE(completed.count(), 0);
    QCOMPARE(failures.count(), 1);
}

// Each download of the list is also offered as one line of compact JSON, in the list's order,
// so that a screen can tell an unchanged download by its text. The texts follow the list.
void RequestTicketTests::theDownloadsAreAlsoGivenAsTexts() {
    QCOMPARE(m_client->mediaAcquisitionItemTexts(), QStringList());
    m_answers.byPath.insert("/api/v1/find/acquisition?limit=12",
                            {200, R"({"updatedAt":"1","activeCount":2,"items":[)"
                                  R"({"intentId":"a","title":"Iron Meadow","progressPercent":10,"children":[{"targetKey":"MOVIE"}]},)"
                                  R"({"intentId":"b","title":"Salt Lines","year":null}]})", 0});
    QSignalSpy changed(m_client, &ApiClient::mediaAcquisitionChanged);
    m_client->fetchMediaAcquisition(12);
    QTRY_COMPARE_WITH_TIMEOUT(changed.count(), 1, kWait);

    const QStringList texts = m_client->mediaAcquisitionItemTexts();
    QCOMPARE(texts.size(), 2);
    const QJsonObject first = QJsonDocument::fromJson(texts.at(0).toUtf8()).object();
    QCOMPARE(first.value("intentId").toString(), QStringLiteral("a"));
    QCOMPARE(first.value("progressPercent").toInt(), 10);
    QCOMPARE(first.value("children").toArray().first().toObject().value("targetKey").toString(), QStringLiteral("MOVIE"));
    const QJsonObject second = QJsonDocument::fromJson(texts.at(1).toUtf8()).object();
    QCOMPARE(second.value("title").toString(), QStringLiteral("Salt Lines"));
    QVERIFY(second.value("year").isNull());
    QVERIFY(!texts.at(0).contains(QLatin1Char('\n')));     // one line each
    // The same list asked for again gives the same texts.
    QCOMPARE(m_client->mediaAcquisitionItemTexts(), texts);

    // A new list: the first download as it was, the second further on.
    m_answers.byPath.insert("/api/v1/find/acquisition?limit=12",
                            {200, R"({"updatedAt":"2","activeCount":2,"items":[)"
                                  R"({"intentId":"a","title":"Iron Meadow","progressPercent":10,"children":[{"targetKey":"MOVIE"}]},)"
                                  R"({"intentId":"b","title":"Salt Lines","year":2021}]})", 0});
    m_client->fetchMediaAcquisition(12);
    QTRY_COMPARE_WITH_TIMEOUT(changed.count(), 2, kWait);
    const QStringList next = m_client->mediaAcquisitionItemTexts();
    QCOMPARE(next.size(), 2);
    QCOMPARE(next.at(0), texts.at(0));                      // an unchanged download: the same text
    QVERIFY(next.at(1) != texts.at(1));
    QCOMPARE(QJsonDocument::fromJson(next.at(1).toUtf8()).object().value("year").toInt(), 2021);

    // A number that is not whole comes back as it was sent, and a list emptied gives no texts.
    m_answers.byPath.insert("/api/v1/find/acquisition?limit=12",
                            {200, R"({"updatedAt":"3","activeCount":1,"items":[)"
                                  R"({"intentId":"a","title":"Iron Meadow","progressPercent":12.5}]})", 0});
    m_client->fetchMediaAcquisition(12);
    QTRY_COMPARE_WITH_TIMEOUT(changed.count(), 3, kWait);
    const QStringList one = m_client->mediaAcquisitionItemTexts();
    QCOMPARE(one.size(), 1);
    QCOMPARE(QJsonDocument::fromJson(one.at(0).toUtf8()).object().value("progressPercent").toDouble(), 12.5);
    m_answers.byPath.insert("/api/v1/find/acquisition?limit=12", {200, R"({"updatedAt":"4","activeCount":0,"items":[]})", 0});
    m_client->fetchMediaAcquisition(12);
    QTRY_COMPARE_WITH_TIMEOUT(changed.count(), 4, kWait);
    QCOMPARE(m_client->mediaAcquisitionItemTexts(), QStringList());
}
