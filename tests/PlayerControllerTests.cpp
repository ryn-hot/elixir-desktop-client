// Tests for the corrections in the player's C++: a failure's details kept as texts and lists, a
// seek the server refuses, a playback the server no longer holds, and the volume kept on this
// computer. They drive a real ApiClient and PlayerController against a small HTTP server on this
// computer, so each answer arrives the way it does in the app.

#include "backend/ApiClient.h"
#include "backend/CredentialStore.h"
#include "backend/PlayerController.h"
#include "backend/SessionManager.h"
#include "support/LocalHttpServer.h"

#include <QCoreApplication>
#include <QDateTime>
#include <QFile>
#include <QHash>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSettings>
#include <QSignalSpy>
#include <QTemporaryDir>
#include <QTest>
#include <QThread>
#include <QUrl>
#include <QUrlQuery>

#include <memory>

namespace {

const int kWait = 5000;
const QString kPlayback = QStringLiteral("80000000-0000-4000-8000-000000000008");

QByteArray sessionPath(const char *what) {
    return "/api/v1/sessions/" + kPlayback.toUtf8() + "/" + what;
}

QByteArray json(const QJsonObject &object) {
    return QJsonDocument(object).toJson(QJsonDocument::Compact);
}

// What the server answers when a sign-in is renewed, and when the renewed session is read.
QByteArray renewedTokens() {
    const QString later = QDateTime::currentDateTimeUtc().addSecs(3600).toString(Qt::ISODateWithMs);
    const QString muchLater = QDateTime::currentDateTimeUtc().addDays(30).toString(Qt::ISODateWithMs);
    return json({
        {"access_token", "access-2"},
        {"access_expires_at", later},
        {"refresh_token", "refresh-2"},
        {"refresh_expires_at", muchLater},
        {"token_type", "bearer"},
        {"session_id", "10000000-0000-4000-8000-000000000001"},
        {"home_id", "20000000-0000-4000-8000-000000000002"},
        {"profile_id", "30000000-0000-4000-8000-000000000003"},
        {"role", "owner"},
        {"profile", QJsonObject{{"id", "30000000-0000-4000-8000-000000000003"},
                                {"display_name", "Owner"},
                                {"profile_type", "account"}}},
    });
}

QByteArray renewedSession() {
    const QString later = QDateTime::currentDateTimeUtc().addSecs(3600).toString(Qt::ISODateWithMs);
    const QString muchLater = QDateTime::currentDateTimeUtc().addDays(30).toString(Qt::ISODateWithMs);
    return json({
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
    });
}

// The play answer for a stream the server converts, so that a seek goes to the server.
QVariantMap convertedPlayback() {
    return {
        {"session_id", kPlayback},
        {"mode", "video_transcode"},
        {"delivery", "hls_fmp4"},
        {"stream_url", "/sessions/" + kPlayback + "/master.m3u8?session=stream-token"},
        {"duration_seconds", 600.0},
        {"logical_start_seconds", 0.0},
        {"server_seek_required", true},
    };
}

// The time a stream address was made at (its "ts"), or -1 when it has none.
qint64 addressMadeAt(const QString &address) {
    const QString ts = QUrlQuery(QUrl(address)).queryItemValue(QStringLiteral("ts"));
    return ts.isEmpty() ? -1 : ts.toLongLong();
}

QList<QJsonObject> bodiesOf(const LocalHttpServer &server, const QByteArray &path) {
    QList<QJsonObject> bodies;
    for (const LocalHttpRequest &request : server.requests()) {
        if (request.path == path) {
            bodies.append(QJsonDocument::fromJson(request.body).object());
        }
    }
    return bodies;
}

class MemoryCredentialStore final : public CredentialStore {
public:
    CredentialReadResult read(const QString &service, const QString &account) override {
        const QString key = service + '|' + account;
        if (!values.contains(key)) {
            return {CredentialStoreStatus::NotFound, QString(), QString()};
        }
        return {CredentialStoreStatus::Success, values.value(key), QString()};
    }
    CredentialStoreStatus write(const QString &service, const QString &account, const QString &value,
                                QString *error) override {
        values.insert(service + '|' + account, value);
        if (error) {
            error->clear();
        }
        return CredentialStoreStatus::Success;
    }
    CredentialStoreStatus remove(const QString &service, const QString &account, QString *error) override {
        const bool removed = values.remove(service + '|' + account) > 0;
        if (error) {
            error->clear();
        }
        return removed ? CredentialStoreStatus::Success : CredentialStoreStatus::NotFound;
    }
    bool isSecure() const override { return true; }

    QHash<QString, QString> values;
};

}  // namespace

class PlayerControllerTests final : public QObject {
    Q_OBJECT

private slots:
    void initTestCase();
    void init();
    void cleanup();

    void aFailuresDetailsKeepTheirTextsAndLists();
    void secretsInAFailuresDetailsAreStillRedacted();
    void aRefusedSeekPutsTheClockBackAndReportsTheTruePlace();
    void anOlderSeeksFailureLeavesANewerSeekToFinish();
    void aSeekRefusedBeforeItIsSentLeavesTheClock();
    void aPlaybackTheServerNoLongerHoldsEndsTheAsking();
    void theVolumeIsKeptOnThisComputer();
    void anOlderSeeksSuccessIsWhereARefusedNewerSeekGoesBack();
    void threeSeeksAnsweredOutOfOrder();
    void aSeekAnswerAfterThePlaybackChangedIsIgnored();
    void aFailedPlaybackFoundGoneStaysFailed();
    void aStoredVolumeThatIsNotANumberReadsAsFull();
    void aPlaybackFoundGoneEndsItsSeeks();
    void aRefusedSeekKeepsTheReasonOfAFailedPlayback();
    void aRefusedSeekSendsNoReportOnceTheServerIsDone();

private:
    // A client pointed at the server and signed in, with a controller listening to it.
    void connectTo(const LocalHttpServer &server, bool renewable = false);
    QList<QJsonObject> automationEvents() const;

    QTemporaryDir m_dir;
    std::unique_ptr<ApiClient> m_client;
    std::unique_ptr<PlayerController> m_player;
};

void PlayerControllerTests::initTestCase() {
    QVERIFY(m_dir.isValid());
    QCoreApplication::setOrganizationName(QStringLiteral("ElixirPlayerControllerTests"));
    QCoreApplication::setApplicationName(QStringLiteral("ElixirPlayerControllerTests"));
    QSettings::setDefaultFormat(QSettings::IniFormat);
    QSettings::setPath(QSettings::IniFormat, QSettings::UserScope, m_dir.path());
    qputenv("ELIXIR_PLAYBACK_AUTOMATION_LOG", m_dir.filePath(QStringLiteral("automation.jsonl")).toUtf8());
}

void PlayerControllerTests::init() {
    QSettings settings;
    settings.clear();
    settings.sync();
    QFile::remove(m_dir.filePath(QStringLiteral("automation.jsonl")));
    m_player.reset();
    m_client.reset();
}

void PlayerControllerTests::cleanup() {
    m_player.reset();       // before the client it listens to
    m_client.reset();
}

void PlayerControllerTests::connectTo(const LocalHttpServer &server, bool renewable) {
    m_client = std::make_unique<ApiClient>();
    m_client->setBaseUrl(server.baseUrl());
    m_client->setAuthToken(QStringLiteral("access-1"));
    m_client->setAccessTokenExpiresAt(QDateTime::currentDateTimeUtc().addSecs(3600).toString(Qt::ISODateWithMs));
    if (renewable) {
        m_client->setRefreshToken(QStringLiteral("refresh-1"));
    }
    m_player = std::make_unique<PlayerController>();
    m_player->setApiClient(m_client.get());
}

QList<QJsonObject> PlayerControllerTests::automationEvents() const {
    QList<QJsonObject> events;
    QFile file(m_dir.filePath(QStringLiteral("automation.jsonl")));
    if (!file.open(QIODevice::ReadOnly | QIODevice::Text)) {
        return events;
    }
    for (const QByteArray &line : file.readAll().split('\n')) {
        if (!line.trimmed().isEmpty()) {
            events.append(QJsonDocument::fromJson(line).object());
        }
    }
    return events;
}

// The failure comes the way it does in the app: the server's answer to "play", through the
// client's playbackFailed. Every text stays one text, every list stays a list of texts, and the
// main line is the server's own message.
void PlayerControllerTests::aFailuresDetailsKeepTheirTextsAndLists() {
    LocalHttpServer server;
    QVERIFY(server.start());
    const QString message = QStringLiteral("This server cannot play this item with the requested settings.");
    server.setHandler([message](const LocalHttpRequest &request) -> LocalHttpResponse {
        if (request.path == "/api/v1/play") {
            return {503, json({
                {"code", "transcode_capacity_exhausted"},
                {"message", message},
                {"details", QJsonObject{
                    {"reason", "transcode_capacity_exhausted"},
                    {"reasons", QJsonArray{"capacity", "no_hardware_encoder"}},
                    {"plan_summary", QJsonObject{
                        {"mode", "video_transcode"},
                        {"decision_reasons", QJsonArray{"video codec", "bitrate"}},
                    }},
                    {"job_snapshot", QJsonObject{{"state", "failed"}, {"delivery", "hls_fmp4"}}},
                }},
            }), 0};
        }
        return {404, R"({"message":"not found"})", 0};
    });
    connectTo(server);

    m_client->startPlayback(QStringLiteral("media-1"), QString());
    QTRY_COMPARE_WITH_TIMEOUT(m_player->sessionState(), QStringLiteral("error"), kWait);

    QCOMPARE(m_player->sessionError(), message);
    QCOMPARE(m_player->decisionReason(), QStringLiteral("transcode_capacity_exhausted"));
    const QVariantMap error = m_player->lastStructuredError();
    QCOMPARE(error.value("code").typeId(), int(QMetaType::QString));
    QCOMPARE(error.value("code").toString(), QStringLiteral("transcode_capacity_exhausted"));
    QCOMPARE(error.value("message").toString(), message);
    QCOMPARE(error.value("endpoint").toString(), QStringLiteral("/api/v1/play"));
    QCOMPARE(error.value("status").toInt(), 503);
    const QVariantMap details = error.value("details").toMap();
    QCOMPARE(details.value("reason").typeId(), int(QMetaType::QString));
    QCOMPARE(details.value("reason").toString(), QStringLiteral("transcode_capacity_exhausted"));
    QCOMPARE(details.value("reasons").typeId(), int(QMetaType::QVariantList));
    const QVariantList reasons = details.value("reasons").toList();
    QCOMPARE(reasons.size(), 2);
    QCOMPARE(reasons.at(0).typeId(), int(QMetaType::QString));
    QCOMPARE(reasons.at(0).toString(), QStringLiteral("capacity"));
    QCOMPARE(reasons.at(1).toString(), QStringLiteral("no_hardware_encoder"));

    const QVariantMap plan = m_player->planSummary();
    QCOMPARE(plan.value("mode").toString(), QStringLiteral("video_transcode"));
    const QVariantList planReasons = plan.value("decision_reasons").toList();
    QCOMPARE(planReasons.size(), 2);
    QCOMPARE(planReasons.at(0).toString(), QStringLiteral("video codec"));
    QCOMPARE(m_player->jobState().value("state").toString(), QStringLiteral("failed"));
    QCOMPARE(m_player->jobState().value("delivery").toString(), QStringLiteral("hls_fmp4"));
}

// Texts of every kind (a QString, a QByteArray, inside a QStringList or a QJsonArray) are still
// cleaned of the secrets they carry, and stay texts.
void PlayerControllerTests::secretsInAFailuresDetailsAreStillRedacted() {
    PlayerController player;
    QVariantMap details{
        {"stream_url", QStringLiteral("/sessions/s1/master.m3u8?session=SECRET-ONE")},
        {"raw", QByteArray("GET /stream/direct/f?sid=SECRET-TWO")},
        {"notes", QStringList{QStringLiteral("token=SECRET-THREE"), QStringLiteral("plain")}},
        {"headers", QVariant::fromValue(QJsonArray{QStringLiteral("Authorization: Bearer SECRET-FOUR")})},
        {"plan_summary", QVariantMap{{"stream_url", QStringLiteral("/x?access_token=SECRET-FIVE")}}},
        {"ffmpeg_log_tail", QStringLiteral("opening https://host/x?token=SECRET-SIX")},
    };
    player.applyPlaybackFailure({
        {"message", QStringLiteral("Playback stopped at /stream/direct/f?sid=SECRET-SEVEN")},
        {"details", details},
    });

    QCOMPARE(player.sessionError(), QStringLiteral("Playback stopped at /stream/direct/f?sid=[redacted]"));
    const QVariantMap kept = player.lastStructuredError().value("details").toMap();
    QCOMPARE(kept.value("stream_url").toString(), QStringLiteral("/sessions/s1/master.m3u8?session=[redacted]"));
    QCOMPARE(kept.value("raw").typeId(), int(QMetaType::QString));
    QCOMPARE(kept.value("raw").toString(), QStringLiteral("GET /stream/direct/f?sid=[redacted]"));
    QCOMPARE(kept.value("notes").toList(),
             (QVariantList{QStringLiteral("token=[redacted]"), QStringLiteral("plain")}));
    QCOMPARE(kept.value("headers").toList(), (QVariantList{QStringLiteral("Authorization: Bearer [redacted]")}));
    QCOMPARE(player.planSummary().value("stream_url").toString(), QStringLiteral("/x?access_token=[redacted]"));
    QCOMPARE(player.ffmpegLogTail(), QStringLiteral("opening https://host/x?token=[redacted]"));
    const QString everything = QString::fromUtf8(
        QJsonDocument(QJsonObject::fromVariantMap(player.lastStructuredError())).toJson());
    QVERIFY2(!everything.contains(QStringLiteral("SECRET")), qPrintable(everything));
}

// The server refuses the seek. The picture never moved, so the clock goes back to where it was,
// and one progress report puts the saved place there too.
void PlayerControllerTests::aRefusedSeekPutsTheClockBackAndReportsTheTruePlace() {
    LocalHttpServer server;
    QVERIFY(server.start());
    server.setHandler([](const LocalHttpRequest &request) -> LocalHttpResponse {
        if (request.path == sessionPath("seek")) {
            return {500, R"({"code":"seek_failed","message":"The server could not move there."})", 0, true};
        }
        return {200, "{}", 0};
    });
    connectTo(server);
    QSignalSpy failed(m_client.get(), &ApiClient::seekFailed);

    m_player->beginPlayback(convertedPlayback());
    m_player->updateLocalPosition(100.0);
    m_player->seek(300.0);
    QCOMPARE(m_player->position(), 300.0);      // the clock goes to the target at once, as before
    QTRY_COMPARE_WITH_TIMEOUT(server.held(), 1, kWait);
    QTRY_COMPARE_WITH_TIMEOUT(server.count(sessionPath("progress")), 2, kWait);    // the place, then "seek"
    const QString streamBefore = m_player->streamUrl();

    server.release();
    QTRY_COMPARE_WITH_TIMEOUT(failed.count(), 1, kWait);
    QCOMPARE(failed.first().at(0).toString(), kPlayback);
    QCOMPARE(failed.first().at(1).toString(), QStringLiteral("The server could not move there."));
    QCOMPARE(failed.first().at(2).toDouble(), 300.0);

    QCOMPARE(m_player->seekOffset(), 0.0);
    QCOMPARE(m_player->localPosition(), 100.0);
    QCOMPARE(m_player->position(), 100.0);
    QCOMPARE(m_player->sessionError(), QStringLiteral("The server could not move there."));
    QCOMPARE(m_player->streamUrl(), streamBefore);
    QVERIFY(m_player->active());

    QTRY_COMPARE_WITH_TIMEOUT(server.count(sessionPath("progress")), 3, kWait);
    QTest::qWait(200);
    QCOMPARE(server.count(sessionPath("progress")), 3);     // one report, not more
    const QJsonObject last = bodiesOf(server, sessionPath("progress")).constLast();
    QCOMPARE(last.value("positionSeconds").toDouble(), 100.0);
    QCOMPARE(last.value("eventType").toString(), QStringLiteral("progress"));

    m_player->updateLocalPosition(101.0);       // the clock follows the picture again
    QCOMPARE(m_player->position(), 101.0);
}

// The client refuses a request at once when it has no server address (and while a sign-out is
// under way): the failure arrives before seek() has moved the clock, which then must not move.
void PlayerControllerTests::aSeekRefusedBeforeItIsSentLeavesTheClock() {
    m_client = std::make_unique<ApiClient>();       // no server address
    m_player = std::make_unique<PlayerController>();
    m_player->setApiClient(m_client.get());
    QSignalSpy failed(m_client.get(), &ApiClient::seekFailed);

    m_player->beginPlayback(convertedPlayback());
    m_player->updateLocalPosition(100.0);
    m_player->seek(300.0);
    QCOMPARE(failed.count(), 1);                    // told before seek() returned
    QCOMPARE(failed.first().at(2).toDouble(), 300.0);
    QCOMPARE(m_player->seekOffset(), 0.0);
    QCOMPARE(m_player->position(), 100.0);

    m_player->updateLocalPosition(101.0);           // the clock follows the picture again
    QCOMPARE(m_player->position(), 101.0);
}

// Two seeks out at once: the older one fails while the newer one is still out. That changes
// nothing; the newer one's success then restarts the stream at its place.
void PlayerControllerTests::anOlderSeeksFailureLeavesANewerSeekToFinish() {
    LocalHttpServer server;
    QVERIFY(server.start());
    server.setHandler([](const LocalHttpRequest &request) -> LocalHttpResponse {
        if (request.path == sessionPath("seek")) {
            const double target = QJsonDocument::fromJson(request.body).object().value("position_seconds").toDouble();
            if (target == 200.0) {
                return {500, R"({"message":"superseded"})", 0};
            }
            return {200, R"({"ok":true})", 0, true};
        }
        return {200, "{}", 0};
    });
    connectTo(server);
    QSignalSpy failed(m_client.get(), &ApiClient::seekFailed);
    QSignalSpy completed(m_client.get(), &ApiClient::seekCompleted);

    m_player->beginPlayback(convertedPlayback());
    const QString streamBefore = m_player->streamUrl();
    m_player->updateLocalPosition(100.0);
    m_player->seek(200.0);
    m_player->seek(300.0);

    QTRY_COMPARE_WITH_TIMEOUT(failed.count(), 1, kWait);
    QCOMPARE(failed.first().at(2).toDouble(), 200.0);
    QCOMPARE(m_player->position(), 300.0);
    QCOMPARE(m_player->sessionError(), QString());
    m_player->updateLocalPosition(5.0);         // still waiting for the newer seek: the old stream's time is not taken
    QCOMPARE(m_player->position(), 300.0);
    QCOMPARE(m_player->streamUrl(), streamBefore);

    QTRY_COMPARE_WITH_TIMEOUT(server.held(), 1, kWait);
    server.release();
    QTRY_COMPARE_WITH_TIMEOUT(completed.count(), 1, kWait);
    QCOMPARE(completed.first().at(1).toDouble(), 300.0);
    QVERIFY(m_player->streamUrl() != streamBefore);
    QVERIFY(m_player->streamUrl().contains(QStringLiteral("ts=")));
    QCOMPARE(m_player->position(), 300.0);
    m_player->updateLocalPosition(2.0);         // the new stream starts at the target
    QCOMPARE(m_player->position(), 302.0);
}

// The server no longer holds the playback: its heartbeat is refused, the sign-in is renewed, and
// it is refused again. The playback ends and nothing more is asked about it, but its id stays so
// that leaving still tells the server, and nobody is signed out.
void PlayerControllerTests::aPlaybackTheServerNoLongerHoldsEndsTheAsking() {
    LocalHttpServer server;
    QVERIFY(server.start());
    server.setHandler([](const LocalHttpRequest &request) -> LocalHttpResponse {
        if (request.path == sessionPath("heartbeat")) {
            return {401, R"({"code":"unauthorized","message":"invalid session"})", 0};
        }
        if (request.path == "/api/v1/auth/refresh") {
            return {200, renewedTokens(), 0};
        }
        if (request.path == "/api/v1/auth/session") {
            return {200, renewedSession(), 0};
        }
        return {200, "{}", 0};
    });
    connectTo(server, true);
    QSignalSpy expired(m_client.get(), &ApiClient::authExpired);
    QSignalSpy gone(m_client.get(), &ApiClient::playbackSessionGone);

    m_player->beginPlayback(convertedPlayback());
    m_player->updateLocalPosition(100.0);
    emit m_client->playbackSessionGone(QStringLiteral("another-playback"));    // not this one: nothing changes
    QVERIFY(m_player->active());
    QCOMPARE(m_player->sessionState(), QStringLiteral("active"));

    m_player->setPaused(true);
    m_client->heartbeatSession(m_player->sessionId());
    QTRY_COMPARE_WITH_TIMEOUT(gone.count(), 2, kWait);
    QCOMPARE(gone.at(1).at(0).toString(), kPlayback);
    QCOMPARE(m_player->active(), false);
    QCOMPARE(m_player->sessionState(), QStringLiteral("ended"));
    QCOMPARE(m_player->sessionId(), kPlayback);
    QCOMPARE(expired.count(), 0);
    QCOMPARE(m_client->authToken(), QStringLiteral("access-2"));
    QCOMPARE(server.count(sessionPath("heartbeat")), 2);

    bool told = false;
    for (const QJsonObject &event : automationEvents()) {
        if (event.value("event").toString() == QStringLiteral("session_gone")) {
            QCOMPARE(event.value("session_id").toString(), kPlayback);
            told = true;
        }
    }
    QVERIFY(told);

    // Nothing more is sent for it: no progress, no seek.
    const qsizetype sent = server.requests().size();
    m_player->updateLocalPosition(130.0);
    m_player->setPaused(false);
    m_player->seek(400.0);
    QTest::qWait(300);
    QCOMPARE(server.requests().size(), sent);

    // Leaving still tells the server, with the playback's own id.
    m_player->endSession();
    QTRY_COMPARE_WITH_TIMEOUT(server.count(sessionPath("end")), 1, kWait);
    QCOMPARE(m_player->sessionId(), QString());
}

void PlayerControllerTests::theVolumeIsKeptOnThisComputer() {
    auto store = std::make_shared<MemoryCredentialStore>();
    {
        SessionManager session(store);
        QCOMPARE(session.playbackVolume(), 100);
        QCOMPARE(session.playbackMuted(), false);
        QSignalSpy volume(&session, &SessionManager::playbackVolumeChanged);
        QSignalSpy muted(&session, &SessionManager::playbackMutedChanged);

        session.setPlaybackVolume(40);
        session.setPlaybackVolume(40);
        QCOMPARE(volume.count(), 1);
        session.setPlaybackVolume(150);
        QCOMPARE(session.playbackVolume(), 100);
        session.setPlaybackVolume(-5);
        QCOMPARE(session.playbackVolume(), 0);
        QCOMPARE(volume.count(), 3);
        session.setPlaybackMuted(true);
        session.setPlaybackMuted(true);
        QCOMPARE(muted.count(), 1);
        session.setPlaybackVolume(35);
    }
    QSettings settings;
    QCOMPARE(settings.value(QStringLiteral("playback/volume")).toInt(), 35);
    QCOMPARE(settings.value(QStringLiteral("playback/muted")).toBool(), true);
    SessionManager again(store);
    QCOMPARE(again.playbackVolume(), 35);
    QCOMPARE(again.playbackMuted(), true);
}

// The person seeks to 300 and, while the server restarts the stream there, to 500. The server
// carries out the 300 seek, then refuses the 500 one. The stream now runs from 300, so the clock
// goes there and the 300 seek's address is loaded, not the place before both seeks.
void PlayerControllerTests::anOlderSeeksSuccessIsWhereARefusedNewerSeekGoesBack() {
    LocalHttpServer server;
    QVERIFY(server.start());
    server.setHandler([](const LocalHttpRequest &request) -> LocalHttpResponse {
        if (request.path == sessionPath("seek")) {
            const double target = QJsonDocument::fromJson(request.body).object().value("position_seconds").toDouble();
            if (target == 300.0) {
                return {200, R"({"ok":true})", 0};
            }
            return {500, R"({"code":"seek_failed","message":"The server could not move there."})", 0, true};
        }
        return {200, "{}", 0};
    });
    connectTo(server);
    QSignalSpy failed(m_client.get(), &ApiClient::seekFailed);
    QSignalSpy completed(m_client.get(), &ApiClient::seekCompleted);

    m_player->beginPlayback(convertedPlayback());
    const QString streamBefore = m_player->streamUrl();
    m_player->updateLocalPosition(100.0);
    const qint64 beforeFirst = QDateTime::currentMSecsSinceEpoch();
    m_player->seek(300.0);
    const qint64 afterFirst = QDateTime::currentMSecsSinceEpoch();
    QThread::msleep(5);         // so the second seek's address is made later (no answer is read meanwhile)
    m_player->seek(500.0);

    QTRY_COMPARE_WITH_TIMEOUT(completed.count(), 1, kWait);
    QCOMPARE(completed.first().at(1).toDouble(), 300.0);
    QCOMPARE(m_player->position(), 500.0);         // the newest seek is still out
    QCOMPARE(m_player->streamUrl(), streamBefore);
    QTRY_COMPARE_WITH_TIMEOUT(server.held(), 1, kWait);
    QTRY_COMPARE_WITH_TIMEOUT(server.count(sessionPath("progress")), 3, kWait);    // the place, then two "seek"

    server.release();
    QTRY_COMPARE_WITH_TIMEOUT(failed.count(), 1, kWait);
    QCOMPARE(failed.first().at(2).toDouble(), 500.0);
    QCOMPARE(m_player->seekOffset(), 300.0);
    QCOMPARE(m_player->localPosition(), 0.0);
    QCOMPARE(m_player->position(), 300.0);
    QVERIFY(m_player->streamUrl() != streamBefore);
    const qint64 madeAt = addressMadeAt(m_player->streamUrl());
    QVERIFY2(madeAt >= beforeFirst && madeAt <= afterFirst, qPrintable(m_player->streamUrl()));
    QCOMPARE(m_player->sessionError(), QStringLiteral("The server could not move there."));

    QTRY_COMPARE_WITH_TIMEOUT(server.count(sessionPath("progress")), 4, kWait);
    QTest::qWait(200);
    QCOMPARE(server.count(sessionPath("progress")), 4);     // one report, not more
    const QJsonObject last = bodiesOf(server, sessionPath("progress")).constLast();
    QCOMPARE(last.value("positionSeconds").toDouble(), 300.0);
    QCOMPARE(last.value("eventType").toString(), QStringLiteral("progress"));

    m_player->updateLocalPosition(2.0);         // the 300 stream's own time
    QCOMPARE(m_player->position(), 302.0);
}

// Seeks to 200, 300 and 400, answered in other orders. The server's answers are held; the test
// gives them itself, in the order it wants. The last older success to arrive is the restart the
// server finished last, so that is where a refused newest seek goes back to.
void PlayerControllerTests::threeSeeksAnsweredOutOfOrder() {
    LocalHttpServer server;
    QVERIFY(server.start());
    server.setHandler([](const LocalHttpRequest &request) -> LocalHttpResponse {
        if (request.path == sessionPath("seek")) {
            return {200, R"({"ok":true})", 0, true};
        }
        return {200, "{}", 0};
    });
    connectTo(server);
    const auto threeSeeks = [this](qint64 *madeAt200, qint64 *madeAt300) {
        m_player->beginPlayback(convertedPlayback());
        m_player->updateLocalPosition(100.0);
        const qint64 t0 = QDateTime::currentMSecsSinceEpoch();
        m_player->seek(200.0);
        const qint64 t1 = QDateTime::currentMSecsSinceEpoch();
        QThread::msleep(5);
        m_player->seek(300.0);
        const qint64 t2 = QDateTime::currentMSecsSinceEpoch();
        QThread::msleep(5);
        m_player->seek(400.0);
        madeAt200[0] = t0; madeAt200[1] = t1;
        madeAt300[0] = t1 + 1; madeAt300[1] = t2;
    };
    qint64 at200[2];
    qint64 at300[2];

    // 300 succeeds, 200 is refused (an older seek's failure changes nothing), 400 is refused.
    threeSeeks(at200, at300);
    QString streamBefore = m_player->streamUrl();
    emit m_client->seekCompleted(kPlayback, 300.0);
    QCOMPARE(m_player->position(), 400.0);
    QCOMPARE(m_player->streamUrl(), streamBefore);
    emit m_client->seekFailed(kPlayback, QStringLiteral("superseded"), 200.0);
    QCOMPARE(m_player->position(), 400.0);
    emit m_client->seekFailed(kPlayback, QStringLiteral("refused"), 400.0);
    QCOMPARE(m_player->seekOffset(), 300.0);
    QCOMPARE(m_player->position(), 300.0);
    qint64 madeAt = addressMadeAt(m_player->streamUrl());
    QVERIFY2(madeAt >= at300[0] && madeAt <= at300[1], qPrintable(m_player->streamUrl()));

    // 300 succeeds, then 200 succeeds, then 400 is refused: the clock goes to 200, with its address.
    threeSeeks(at200, at300);
    emit m_client->seekCompleted(kPlayback, 300.0);
    emit m_client->seekCompleted(kPlayback, 200.0);
    QCOMPARE(m_player->position(), 400.0);
    emit m_client->seekFailed(kPlayback, QStringLiteral("refused"), 400.0);
    QCOMPARE(m_player->position(), 200.0);
    madeAt = addressMadeAt(m_player->streamUrl());
    QVERIFY2(madeAt >= at200[0] && madeAt <= at200[1], qPrintable(m_player->streamUrl()));

    // 200 succeeds, then the newest, 400, succeeds: nothing of the older success is used.
    threeSeeks(at200, at300);
    emit m_client->seekCompleted(kPlayback, 200.0);
    emit m_client->seekCompleted(kPlayback, 400.0);
    QCOMPARE(m_player->position(), 400.0);
    madeAt = addressMadeAt(m_player->streamUrl());
    QVERIFY2(madeAt > at300[1], qPrintable(m_player->streamUrl()));
    m_player->updateLocalPosition(3.0);
    QCOMPARE(m_player->position(), 403.0);

    // Two seeks to the same place: the first answer for it settles it, and a later one changes nothing.
    m_player->beginPlayback(convertedPlayback());
    streamBefore = m_player->streamUrl();
    m_player->updateLocalPosition(100.0);
    m_player->seek(300.0);
    m_player->seek(300.0);
    emit m_client->seekFailed(kPlayback, QStringLiteral("refused"), 300.0);
    QCOMPARE(m_player->position(), 100.0);
    emit m_client->seekCompleted(kPlayback, 300.0);
    QCOMPARE(m_player->position(), 100.0);
    QCOMPARE(m_player->streamUrl(), streamBefore);
}

// An answer that arrives after the playback changed (another playback, or the same one begun
// again) belongs to seeks that are no longer out: it is ignored.
void PlayerControllerTests::aSeekAnswerAfterThePlaybackChangedIsIgnored() {
    LocalHttpServer server;
    QVERIFY(server.start());
    server.setHandler([](const LocalHttpRequest &request) -> LocalHttpResponse {
        if (request.path.endsWith("/seek")) {
            return {200, R"({"ok":true})", 0, true};
        }
        return {200, "{}", 0};
    });
    connectTo(server);

    m_player->beginPlayback(convertedPlayback());
    m_player->updateLocalPosition(100.0);
    m_player->seek(200.0);
    m_player->seek(300.0);
    QVariantMap other = convertedPlayback();
    other.insert("session_id", QStringLiteral("90000000-0000-4000-8000-000000000009"));
    other.insert("stream_url", QStringLiteral("/sessions/other/master.m3u8?session=stream-token"));
    m_player->beginPlayback(other);
    const QString otherStream = m_player->streamUrl();
    m_player->updateLocalPosition(10.0);
    emit m_client->seekCompleted(kPlayback, 200.0);
    emit m_client->seekCompleted(kPlayback, 300.0);
    QCOMPARE(m_player->streamUrl(), otherStream);
    QCOMPARE(m_player->position(), 10.0);

    // The same playback begun again: an old seek's success is not taken for the new run of seeks.
    m_player->beginPlayback(convertedPlayback());
    const QString again = m_player->streamUrl();
    m_player->updateLocalPosition(50.0);
    m_player->seek(200.0);
    m_player->seek(400.0);
    emit m_client->seekCompleted(kPlayback, 300.0);        // from the first run: not out now
    emit m_client->seekFailed(kPlayback, QStringLiteral("refused"), 400.0);
    QCOMPARE(m_player->position(), 50.0);
    QCOMPARE(m_player->streamUrl(), again);
}

// A playback the server has already reported as failed, found gone afterwards: it stays failed,
// so "Try again" is still offered, but nothing more is asked about it.
void PlayerControllerTests::aFailedPlaybackFoundGoneStaysFailed() {
    LocalHttpServer server;
    QVERIFY(server.start());
    server.setHandler([](const LocalHttpRequest &) -> LocalHttpResponse { return {200, "{}", 0}; });
    connectTo(server);

    m_player->beginPlayback(convertedPlayback());
    m_player->updateLocalPosition(100.0);
    m_player->applySessionPoll({{"id", kPlayback}, {"state", "error"}, {"error", "The conversion stopped."}});
    QCOMPARE(m_player->sessionState(), QStringLiteral("error"));
    QVERIFY(m_player->active());

    emit m_client->playbackSessionGone(kPlayback);
    QCOMPARE(m_player->sessionState(), QStringLiteral("error"));
    QCOMPARE(m_player->active(), false);
    QVERIFY(m_player->retryAvailable());
    QCOMPARE(m_player->sessionId(), kPlayback);
    bool told = false;
    for (const QJsonObject &event : automationEvents()) {
        told = told || event.value("event").toString() == QStringLiteral("session_gone");
    }
    QVERIFY(told);
}

// A stored volume that is not a number (a damaged or hand-edited settings file) reads as full,
// not as silence.
void PlayerControllerTests::aStoredVolumeThatIsNotANumberReadsAsFull() {
    {
        QSettings settings;
        settings.setValue(QStringLiteral("playback/volume"), QStringLiteral("loud"));
        settings.sync();
    }
    auto store = std::make_shared<MemoryCredentialStore>();
    SessionManager session(store);
    QCOMPARE(session.playbackVolume(), 100);
}

// The playback is found gone while seeks are out. The run ends there, the clock back where the picture
// is; an answer that arrives later, a refusal or a success, moves no clock, sets no text, loads no address.
void PlayerControllerTests::aPlaybackFoundGoneEndsItsSeeks() {
    LocalHttpServer server;
    QVERIFY(server.start());
    server.setHandler([](const LocalHttpRequest &request) -> LocalHttpResponse {
        if (request.path == sessionPath("seek")) {
            return {200, R"({"ok":true})", 0, true};     // the test gives the answers itself
        }
        return {200, "{}", 0};
    });
    connectTo(server);
    const auto answersAfterGone = [this]() {
        int answers = 0;
        bool afterGone = false;
        for (const QJsonObject &event : automationEvents()) {
            const QString name = event.value("event").toString();
            afterGone = afterGone || name == QStringLiteral("session_gone");
            if (afterGone && (name == QStringLiteral("seek_completed") || name == QStringLiteral("seek_failed"))) {
                ++answers;
            }
        }
        return answers;
    };

    // Seek 300 succeeds while seek 500 is out, so 300's address is kept; then the playback is gone,
    // and the 500 seek is refused after it.
    m_player->beginPlayback(convertedPlayback());
    m_player->updateLocalPosition(100.0);
    m_player->seek(300.0);
    m_player->seek(500.0);
    QTRY_COMPARE_WITH_TIMEOUT(server.held(), 2, kWait);
    emit m_client->seekCompleted(kPlayback, 300.0);
    QTest::qWait(200);      // the reports of the two seeks have arrived
    const QString streamBeforeGone = m_player->streamUrl();
    const int reportsBeforeGone = server.count(sessionPath("progress"));
    emit m_client->playbackSessionGone(kPlayback);
    QCOMPARE(m_player->active(), false);
    QCOMPARE(m_player->sessionState(), QStringLiteral("ended"));
    // The clock goes back to the older success, where the picture is: no address, no report.
    QCOMPARE(m_player->seekOffset(), 300.0);
    QCOMPARE(m_player->localPosition(), 0.0);
    QCOMPARE(m_player->position(), 300.0);
    QCOMPARE(m_player->streamUrl(), streamBeforeGone);
    QTest::qWait(200);
    QCOMPARE(server.count(sessionPath("progress")), reportsBeforeGone);
    const QString stream = m_player->streamUrl();
    const double place = m_player->position();
    const QString text = m_player->sessionError();
    const qsizetype sent = server.requests().size();

    emit m_client->seekFailed(kPlayback, QStringLiteral("The server ended this playback."), 500.0);
    QCOMPARE(m_player->streamUrl(), stream);
    QCOMPARE(m_player->position(), place);
    QCOMPARE(m_player->seekOffset(), 300.0);
    QCOMPARE(m_player->sessionError(), text);
    // A success for it, late, is not taken either.
    emit m_client->seekCompleted(kPlayback, 500.0);
    QCOMPARE(m_player->streamUrl(), stream);
    QCOMPARE(m_player->position(), place);
    QTest::qWait(200);
    QCOMPARE(server.requests().size(), sent);
    QCOMPARE(answersAfterGone(), 0);

    // Gone found by a heartbeat while one seek is out; that seek's success arrives afterwards.
    QFile::remove(m_dir.filePath(QStringLiteral("automation.jsonl")));
    m_player->beginPlayback(convertedPlayback());
    m_player->updateLocalPosition(100.0);
    m_player->seek(300.0);
    QTRY_COMPARE_WITH_TIMEOUT(server.held(), 3, kWait);
    const QString streamBefore = m_player->streamUrl();
    emit m_client->playbackSessionGone(kPlayback);
    const QString streamThen = m_player->streamUrl();
    QCOMPARE(streamThen, streamBefore);
    QCOMPARE(m_player->seekOffset(), 0.0);          // the place before the run
    QCOMPARE(m_player->localPosition(), 100.0);
    QCOMPARE(m_player->position(), 100.0);
    emit m_client->seekCompleted(kPlayback, 300.0);
    QCOMPARE(m_player->streamUrl(), streamThen);
    QCOMPARE(m_player->position(), 100.0);
    QCOMPARE(answersAfterGone(), 0);

    // The seek itself finds the playback gone: 401, a renewed sign-in, 401 again. The client tells
    // playbackSessionGone first and seekFailed second; the clock is back at 100 all the same, and
    // leaving tells the server 100, the place the picture was at, not the target it never reached.
    m_player.reset();       // before the client it listens to
    m_client.reset();
    QFile::remove(m_dir.filePath(QStringLiteral("automation.jsonl")));
    LocalHttpServer goneServer;
    QVERIFY(goneServer.start());
    goneServer.setHandler([](const LocalHttpRequest &request) -> LocalHttpResponse {
        if (request.path == sessionPath("seek")) {
            return {401, R"({"code":"unauthorized","message":"invalid session"})", 0};
        }
        if (request.path == "/api/v1/auth/refresh") {
            return {200, renewedTokens(), 0};
        }
        if (request.path == "/api/v1/auth/session") {
            return {200, renewedSession(), 0};
        }
        return {200, "{}", 0};
    });
    connectTo(goneServer, true);
    QSignalSpy gone(m_client.get(), &ApiClient::playbackSessionGone);
    QSignalSpy failed(m_client.get(), &ApiClient::seekFailed);
    m_player->beginPlayback(convertedPlayback());
    m_player->updateLocalPosition(100.0);
    m_player->seek(300.0);
    QCOMPARE(m_player->position(), 300.0);
    QTRY_COMPARE_WITH_TIMEOUT(failed.count(), 1, kWait);
    QCOMPARE(gone.count(), 1);
    QCOMPARE(goneServer.count(sessionPath("seek")), 2);
    QCOMPARE(m_player->sessionState(), QStringLiteral("ended"));
    QCOMPARE(m_player->active(), false);
    QCOMPARE(m_player->seekOffset(), 0.0);
    QCOMPARE(m_player->localPosition(), 100.0);
    QCOMPARE(m_player->position(), 100.0);
    QCOMPARE(answersAfterGone(), 0);
    m_player->endSession();
    QTRY_COMPARE_WITH_TIMEOUT(goneServer.count(sessionPath("end")), 1, kWait);
    QCOMPARE(bodiesOf(goneServer, sessionPath("end")).constLast().value("positionSeconds").toDouble(), 100.0);
}

// The server has told this playback as failed, and the person seeks before it is found gone. The
// seek is refused: the clock goes back, but the failure's own reason stays the text shown.
void PlayerControllerTests::aRefusedSeekKeepsTheReasonOfAFailedPlayback() {
    LocalHttpServer server;
    QVERIFY(server.start());
    server.setHandler([](const LocalHttpRequest &request) -> LocalHttpResponse {
        if (request.path == sessionPath("seek")) {
            return {500, R"({"code":"seek_failed","message":"The server could not move there."})", 0, true};
        }
        return {200, "{}", 0};
    });
    connectTo(server);
    QSignalSpy failed(m_client.get(), &ApiClient::seekFailed);

    m_player->beginPlayback(convertedPlayback());
    m_player->updateLocalPosition(100.0);
    m_player->applySessionPoll({{"id", kPlayback}, {"state", "error"}, {"error", "The conversion stopped."}});
    QVERIFY(m_player->active());
    m_player->seek(300.0);
    QTRY_COMPARE_WITH_TIMEOUT(server.held(), 1, kWait);
    server.release();
    QTRY_COMPARE_WITH_TIMEOUT(failed.count(), 1, kWait);
    QCOMPARE(m_player->position(), 100.0);
    QCOMPARE(m_player->sessionState(), QStringLiteral("error"));
    QCOMPARE(m_player->sessionError(), QStringLiteral("The conversion stopped."));
    QVERIFY(m_player->retryAvailable());

    // On a playback that has not failed, the refusal's own text is still shown.
    m_player->beginPlayback(convertedPlayback());
    m_player->updateLocalPosition(100.0);
    m_player->seek(300.0);
    QTRY_COMPARE_WITH_TIMEOUT(server.held(), 1, kWait);
    server.release();
    QTRY_COMPARE_WITH_TIMEOUT(failed.count(), 2, kWait);
    QCOMPARE(m_player->sessionError(), QStringLiteral("The server could not move there."));
}

// The server has already said the playback ended, or failed, while it is still active here; then
// a seek is refused. No progress report follows: the server would refuse it, at the cost of a
// renewed sign-in.
void PlayerControllerTests::aRefusedSeekSendsNoReportOnceTheServerIsDone() {
    LocalHttpServer server;
    QVERIFY(server.start());
    server.setHandler([](const LocalHttpRequest &request) -> LocalHttpResponse {
        if (request.path == sessionPath("seek")) {
            return {500, R"({"code":"seek_failed","message":"The server could not move there."})", 0, true};
        }
        return {200, "{}", 0};
    });
    connectTo(server);
    QSignalSpy failed(m_client.get(), &ApiClient::seekFailed);

    int answered = 0;
    for (const QString &state : {QStringLiteral("ended"), QStringLiteral("error")}) {
        m_player->beginPlayback(convertedPlayback());
        m_player->updateLocalPosition(100.0);
        m_player->seek(300.0);
        QTRY_COMPARE_WITH_TIMEOUT(server.held(), 1, kWait);
        m_player->applySessionPoll({{"id", kPlayback}, {"state", state}});
        QVERIFY(m_player->active());
        QTest::qWait(100);      // every report sent so far has arrived
        const int reports = server.count(sessionPath("progress"));

        server.release();
        ++answered;
        QTRY_COMPARE_WITH_TIMEOUT(failed.count(), answered, kWait);
        QCOMPARE(m_player->position(), 100.0);
        QTest::qWait(200);
        QVERIFY2(server.count(sessionPath("progress")) == reports, qPrintable(state));
    }
}

QTEST_GUILESS_MAIN(PlayerControllerTests)

#include "PlayerControllerTests.moc"
