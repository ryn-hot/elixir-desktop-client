#include "support/DeterministicScheduler.h"
#include "support/LocalHttpServer.h"
#include "support/ScriptedNetworkAccessManager.h"

#include <QBuffer>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QSignalSpy>
#include <QTest>

#include <stdexcept>
#include <vector>

class TestFoundationTests final : public QObject {
    Q_OBJECT

private slots:
    void schedulerOrdersEqualDeadlinesAndNestedEvents();
    void schedulerRejectsBackwardTimeAndCancelsEvents();
    void scriptedReplyIsDelayedCapturesRequestAndReturnsMetadata();
    void scriptedReplyCancellationIsTerminalAndIdempotent();
    void missingScriptFailsDeterministically();
    void scriptedTableIsQtsOwn();
    void scriptedHttpRefusalCarriesQtsErrorAndKeepsItsBody();
    void scriptedTransportFailureStillDropsItsBody();
};

void TestFoundationTests::schedulerOrdersEqualDeadlinesAndNestedEvents() {
    DeterministicScheduler scheduler;
    std::vector<int> order;
    scheduler.schedule(20, [&]() { order.push_back(3); });
    scheduler.schedule(10, [&]() {
        order.push_back(1);
        scheduler.schedule(0, [&]() { order.push_back(2); });
    });
    scheduler.advance(9);
    QCOMPARE(order.size(), std::size_t{0});
    scheduler.advance(1);
    QCOMPARE(order, std::vector<int>({1, 2}));
    scheduler.advance(10);
    QCOMPARE(order, std::vector<int>({1, 2, 3}));
    QCOMPARE(scheduler.nowMs(), std::int64_t{20});
    QCOMPARE(scheduler.pendingCount(), std::size_t{0});
}

void TestFoundationTests::schedulerRejectsBackwardTimeAndCancelsEvents() {
    DeterministicScheduler scheduler;
    bool called = false;
    const auto event = scheduler.schedule(1, [&]() { called = true; });
    QVERIFY(scheduler.cancel(event));
    QVERIFY(!scheduler.cancel(event));
    scheduler.advance(1);
    QVERIFY(!called);
    QVERIFY_THROWS_EXCEPTION(std::invalid_argument, scheduler.advance(-1));
}

void TestFoundationTests::scriptedReplyIsDelayedCapturesRequestAndReturnsMetadata() {
    DeterministicScheduler scheduler;
    ScriptedNetworkAccessManager network(scheduler);
    ScriptedHttpResponse scripted;
    scripted.statusCode = 206;
    scripted.headers.append(
        qMakePair(QByteArrayLiteral("content-type"), QByteArrayLiteral("application/json")));
    scripted.body = R"({"ok":true})";
    scripted.delayMs = 25;
    network.enqueue(scripted);

    QNetworkRequest request(QUrl(QStringLiteral("https://fixture.invalid/live?page=1")));
    request.setRawHeader("authorization", "Bearer test-only");
    auto *reply = network.get(request);
    QSignalSpy finished(reply, &QNetworkReply::finished);
    scheduler.advance(24);
    QCOMPARE(finished.count(), 0);
    scheduler.advance(1);
    QCOMPARE(finished.count(), 1);
    QCOMPARE(reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt(), 206);
    QCOMPARE(reply->header(QNetworkRequest::ContentTypeHeader).toString(), QStringLiteral("application/json"));
    QCOMPARE(reply->readAll(), QByteArray(R"({"ok":true})"));
    QCOMPARE(network.pendingResponseCount(), std::size_t{0});
    QCOMPARE(network.capturedRequests().size(), 1);
    QCOMPARE(network.capturedRequests().constFirst().url, request.url());
    QCOMPARE(network.capturedRequests().constFirst().operation, QNetworkAccessManager::GetOperation);
}

void TestFoundationTests::scriptedReplyCancellationIsTerminalAndIdempotent() {
    DeterministicScheduler scheduler;
    ScriptedNetworkAccessManager network(scheduler);
    ScriptedHttpResponse scripted;
    scripted.body = "late";
    scripted.delayMs = 100;
    network.enqueue(scripted);
    auto *reply = network.get(QNetworkRequest(QUrl(QStringLiteral("https://fixture.invalid/slow"))));
    QSignalSpy finished(reply, &QNetworkReply::finished);
    QSignalSpy errors(reply, &QNetworkReply::errorOccurred);
    reply->abort();
    reply->abort();
    QCOMPARE(finished.count(), 1);
    QCOMPARE(errors.count(), 1);
    QCOMPARE(reply->error(), QNetworkReply::OperationCanceledError);
    scheduler.advance(100);
    QCOMPARE(finished.count(), 1);
    QCOMPARE(reply->readAll(), QByteArray());
}

void TestFoundationTests::missingScriptFailsDeterministically() {
    DeterministicScheduler scheduler;
    ScriptedNetworkAccessManager network(scheduler);
    auto *reply = network.get(QNetworkRequest(QUrl(QStringLiteral("https://fixture.invalid/missing"))));
    QSignalSpy finished(reply, &QNetworkReply::finished);
    scheduler.runDue();
    QCOMPARE(finished.count(), 1);
    QCOMPARE(reply->error(), QNetworkReply::ProtocolUnknownError);
    QCOMPARE(network.capturedRequests().size(), 1);
}

namespace {

// What Qt itself reports for each refused HTTP status. The scripted network must report the same,
// or a test would prove a road the app never takes.
const QList<QPair<int, QNetworkReply::NetworkError>> &qtErrorsForHttpStatus() {
    static const QList<QPair<int, QNetworkReply::NetworkError>> table{
        {302, QNetworkReply::NoError},
        {400, QNetworkReply::ProtocolInvalidOperationError},
        {401, QNetworkReply::AuthenticationRequiredError},
        {403, QNetworkReply::ContentAccessDenied},
        {404, QNetworkReply::ContentNotFoundError},
        {405, QNetworkReply::ContentOperationNotPermittedError},
        {407, QNetworkReply::ProxyAuthenticationRequiredError},
        {409, QNetworkReply::ContentConflictError},
        {410, QNetworkReply::ContentGoneError},
        {418, QNetworkReply::ProtocolInvalidOperationError},
        {422, QNetworkReply::UnknownContentError},
        {429, QNetworkReply::UnknownContentError},
        {500, QNetworkReply::InternalServerError},
        {501, QNetworkReply::OperationNotImplementedError},
        {502, QNetworkReply::UnknownServerError},
        {503, QNetworkReply::ServiceUnavailableError},
        {504, QNetworkReply::UnknownServerError},
    };
    return table;
}

} // namespace

// Real Qt against a small server on this computer: every refusal of 400 and over is reported as
// an error, and its body can still be read.
void TestFoundationTests::scriptedTableIsQtsOwn() {
    LocalHttpServer server;
    QVERIFY(server.start());
    server.setHandler([](const LocalHttpRequest &request) {
        LocalHttpResponse response;
        response.status = request.path.mid(1).toInt();
        response.body = R"({"refused":)" + request.path.mid(1) + "}";
        return response;
    });
    QNetworkAccessManager network;
    for (const auto &[status, expected] : qtErrorsForHttpStatus()) {
        QNetworkRequest request(QUrl(server.baseUrl() + QStringLiteral("/%1").arg(status)));
        request.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::ManualRedirectPolicy);
        QNetworkReply *reply = network.get(request);
        QSignalSpy finished(reply, &QNetworkReply::finished);
        QVERIFY2(finished.wait(5000), qPrintable(QStringLiteral("no answer for %1").arg(status)));
        QCOMPARE(reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt(), status);
        if (reply->error() != expected) {
            qWarning("status %d: real Qt reports %d, the table says %d", status, int(reply->error()), int(expected));
        }
        QCOMPARE(reply->error(), expected);
        QCOMPARE(scriptedErrorForHttpStatus(status), expected);
        QCOMPARE(reply->readAll(), QByteArray(R"({"refused":)" + QByteArray::number(status) + "}"));
        reply->deleteLater();
    }
}

// A scripted refusal reports what real Qt reports: the error of its status, the body kept, and
// the signals in Qt's order. The message it is checked for below is the script's own wording,
// pinned so that it does not drift; it is not proven to be Qt's (Qt is thought to name the
// status's reason phrase there).
void TestFoundationTests::scriptedHttpRefusalCarriesQtsErrorAndKeepsItsBody() {
    for (const auto &[status, expected] : qtErrorsForHttpStatus()) {
        DeterministicScheduler scheduler;
        ScriptedNetworkAccessManager network(scheduler);
        ScriptedHttpResponse scripted;
        scripted.statusCode = status;
        scripted.body = R"({"refused":true})";
        network.enqueue(scripted);
        auto *reply = network.get(QNetworkRequest(QUrl(QStringLiteral("https://fixture.invalid/refused"))));
        QList<QByteArray> order;
        connect(reply, &QNetworkReply::errorOccurred, reply, [&order]() { order.append("errorOccurred"); });
        connect(reply, &QNetworkReply::finished, reply, [&order, reply]() {
            order.append("finished");
            QVERIFY(reply->isFinished());
        });
        scheduler.runDue();
        QCOMPARE(reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt(), status);
        QCOMPARE(reply->error(), expected);
        QCOMPARE(reply->readAll(), QByteArray(R"({"refused":true})"));
        QCOMPARE(order, expected == QNetworkReply::NoError
                            ? QList<QByteArray>({"finished"})
                            : QList<QByteArray>({"errorOccurred", "finished"}));
        if (expected != QNetworkReply::NoError) {
            QCOMPARE(reply->errorString(),
                     QStringLiteral("Error transferring https://fixture.invalid/refused - server replied: %1").arg(status));
        }
    }

    // An error the test names itself is kept, and so is the body.
    DeterministicScheduler scheduler;
    ScriptedNetworkAccessManager network(scheduler);
    ScriptedHttpResponse scripted;
    scripted.statusCode = 503;
    scripted.body = "unavailable";
    scripted.networkError = QNetworkReply::TemporaryNetworkFailureError;
    scripted.errorString = QStringLiteral("named by the test");
    network.enqueue(scripted);
    auto *reply = network.get(QNetworkRequest(QUrl(QStringLiteral("https://fixture.invalid/named"))));
    scheduler.runDue();
    QCOMPARE(reply->error(), QNetworkReply::TemporaryNetworkFailureError);
    QCOMPARE(reply->errorString(), QStringLiteral("named by the test"));
    QCOMPARE(reply->readAll(), QByteArray("unavailable"));
}

// A failure with no HTTP status (no answer, a dropped connection) still has no body to read.
void TestFoundationTests::scriptedTransportFailureStillDropsItsBody() {
    DeterministicScheduler scheduler;
    ScriptedNetworkAccessManager network(scheduler);
    ScriptedHttpResponse scripted;
    scripted.statusCode = 0;
    scripted.body = "never read";
    scripted.networkError = QNetworkReply::TemporaryNetworkFailureError;
    network.enqueue(scripted);
    auto *reply = network.get(QNetworkRequest(QUrl(QStringLiteral("https://fixture.invalid/dropped"))));
    QSignalSpy errors(reply, &QNetworkReply::errorOccurred);
    QSignalSpy finished(reply, &QNetworkReply::finished);
    scheduler.runDue();
    QCOMPARE(errors.count(), 1);
    QCOMPARE(finished.count(), 1);
    QCOMPARE(reply->error(), QNetworkReply::TemporaryNetworkFailureError);
    QCOMPARE(reply->readAll(), QByteArray());
}

QTEST_GUILESS_MAIN(TestFoundationTests)

#include "TestFoundationTests.moc"
