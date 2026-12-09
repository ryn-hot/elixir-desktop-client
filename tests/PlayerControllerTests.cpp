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

#include <functional>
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

// A play answer with one intro, the person's setting for intros, and the place the stream starts at.
QVariantMap withIntro(QVariantMap info, double start, double end, const QString &behavior, double startAt,
                      const QString &id = QStringLiteral("intro-1")) {
    info.insert("logical_start_seconds", startAt);
    info.insert("segments", QVariantList{QVariantMap{
        {"id", id},
        {"segment_type", "intro"},
        {"start_seconds", start},
        {"end_seconds", end},
    }});
    info.insert("playback_preferences", QVariantMap{{"skip_intro_behavior", behavior}});
    return info;
}

// The play answer for a film the player seeks itself.
QVariantMap directPlayback() {
    return {
        {"session_id", kPlayback},
        {"mode", "direct_play"},
        {"delivery", "direct"},
        {"stream_url", "/stream/direct/file-1?sid=stream-token"},
        {"duration_seconds", 600.0},
        {"logical_start_seconds", 0.0},
        {"server_seek_required", false},
    };
}

// The "segment_skip" reports the server received.
QList<QJsonObject> skipReports(const LocalHttpServer &server) {
    QList<QJsonObject> reports;
    for (const QJsonObject &body : bodiesOf(server, sessionPath("progress"))) {
        if (body.value("eventType").toString() == QStringLiteral("segment_skip")) {
            reports.append(body);
        }
    }
    return reports;
}

// The targets of the seeks asked, in order, from the automation events.
QList<double> seekTargets(const QList<QJsonObject> &events) {
    QList<double> targets;
    for (const QJsonObject &event : events) {
        if (event.value("event").toString() == QStringLiteral("seek_requested")) {
            targets.append(event.value("position_seconds").toDouble());
        }
    }
    return targets;
}

// A play answer with an intro from 3 to 8 and a recap from 8 to 15, both set to skip by themselves.
QVariantMap withIntroAndRecap(QVariantMap info, double startAt) {
    info.insert("logical_start_seconds", startAt);
    info.insert("segments", QVariantList{
        QVariantMap{{"id", "intro-1"}, {"segment_type", "intro"}, {"start_seconds", 3.0}, {"end_seconds", 8.0}},
        QVariantMap{{"id", "recap-1"}, {"segment_type", "recap"}, {"start_seconds", 8.0}, {"end_seconds", 15.0}},
    });
    info.insert("playback_preferences", QVariantMap{{"skip_intro_behavior", "auto"},
                                                    {"skip_recap_behavior", "auto"}});
    return info;
}

// The "segment_skip_requested" events written, in order.
QList<QJsonObject> skipRequests(const QList<QJsonObject> &events) {
    QList<QJsonObject> requests;
    for (const QJsonObject &event : events) {
        if (event.value("event").toString() == QStringLiteral("segment_skip_requested")) {
            requests.append(event);
        }
    }
    return requests;
}

// A server that keeps every seek's answer, so that a test gives the answers itself, in its order.
void holdSeeks(LocalHttpServer &server) {
    server.setHandler([](const LocalHttpRequest &request) -> LocalHttpResponse {
        if (request.path == sessionPath("seek")) {
            return {200, R"({"ok":true})", 0, true};
        }
        return {200, "{}", 0};
    });
}

// A play answer with the given parts and settings, and the place the stream starts at.
QVariantMap withParts(QVariantMap info, double startAt, const QVariantList &segments, const QVariantMap &preferences) {
    info.insert("logical_start_seconds", startAt);
    info.insert("segments", segments);
    info.insert("playback_preferences", preferences);
    return info;
}

QVariantMap part(const QString &id, const QString &type, double start, double end) {
    return {{"id", id}, {"segment_type", type}, {"start_seconds", start}, {"end_seconds", end}};
}

// The last progress report the server received that was not a "segment_skip" or "seek" one.
QJsonObject lastPlainReport(const LocalHttpServer &server) {
    QJsonObject last;
    for (const QJsonObject &body : bodiesOf(server, sessionPath("progress"))) {
        if (body.value("eventType").toString() == QStringLiteral("progress")) {
            last = body;
        }
    }
    return last;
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
    void aFailedSubtitleReplacementRestoresThePausedPredecessor();
    void aStoredVolumeThatIsNotANumberReadsAsFull();
    void aPlaybackFoundGoneEndsItsSeeks();
    void aRefusedSeekKeepsTheReasonOfAFailedPlayback();
    void aRefusedSeekSendsNoReportOnceTheServerIsDone();
    void aConvertedStartInsideAnAutoPartSkipsAtTheFirstFedTime();
    void aDirectStartInsideAnAutoPartStillSkipsAtOnce();
    void aSeekBeforeAnyFedTimeEndsTheWait();
    void aRefusedSkipIsOfferedAgainAndReportedOnlyWhenItHappens();
    void aRefusedAutomaticSkipIsNotAskedAgain();
    void aSkipRefusedInsideTheCallSendsNoReport();
    void aSkipOvertakenByAnotherSeekSendsNoReport();
    void aSkipOutIsForgottenWithThePlayback();
    void aRunOfAutomaticPartsIsSkippedWithOneSeek();
    void aRefusedRunOfAutomaticPartsIsOfferedFromItsFirstPart();
    void aRunRefusedInsideTheCallEndsThere();
    void aRefusedAutomaticSkipShowsItsButton();
    void anOvertakenSkipWhoseNewerSeekIsRefusedIsOfferedAgain();
    void anOvertakenSkipThatSucceededAsAnOlderSeekStaysMarkedUnreported();
    void aSkipOvertakenByASeekToTheSamePlaceSendsNoReport();
    void aSingleSkipWritesItsRequestWithItsFields();
    void aNewPlaybackTriesARefusedSkipAgain();
    void aRunWhoseOwnSeekWasNeverAnsweredIsNotReported();
    void aSkipIsNotReportedWhenAnotherOlderSeekSucceeded();
    void aRefusalBeforeAnyFedTimeAsksNothingInsideIt();
    void aSkipAnsweredAfterTheServerIsDoneSendsNoReport();
    void aRetryDuringASkipLetsTheNewPlaybackSkipAgain();
    void aRetryDuringASkipThenTheNewSkipSendsOneReport();
    void aRunStopsBeforeAPartOfferedAsAButton();
    void aRunStopsBeforeARefusedPart();
    void aRunPassesOverADisabledPart();
    void twoPartsInARowOnADirectFilmSkipAndReportAtOnce();
    void twoRunsOutAtOnceAreEachDecidedByTheirOwnRule();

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

// A converted film resumed at 4, inside an intro from 3 to 8 set to skip by itself. Nothing is asked
// before the first picture: the clock is the server's start and the intro is offered. The first time
// fed sends one seek to 8; its answer loads a new address and the one "segment_skip" report.
// Then the same for an episode whose intro begins at 0 and that starts at 0.
void PlayerControllerTests::aConvertedStartInsideAnAutoPartSkipsAtTheFirstFedTime() {
    LocalHttpServer server;
    QVERIFY(server.start());
    server.setHandler([](const LocalHttpRequest &request) -> LocalHttpResponse {
        if (request.path == sessionPath("seek")) {
            return {200, R"({"ok":true})", 0, true};
        }
        return {200, "{}", 0};
    });
    connectTo(server);
    QSignalSpy completed(m_client.get(), &ApiClient::seekCompleted);

    m_player->beginPlayback(withIntro(convertedPlayback(), 3.0, 8.0, QStringLiteral("auto"), 4.0));
    QCOMPARE(seekTargets(automationEvents()), QList<double>());
    QCOMPARE(m_player->seekOffset(), 4.0);
    QCOMPARE(m_player->position(), 4.0);
    QCOMPARE(m_player->activeSkipSegment().value("id").toString(), QStringLiteral("intro-1"));
    const QString streamBefore = m_player->streamUrl();

    m_player->updateLocalPosition(0.2);
    QCOMPARE(seekTargets(automationEvents()), QList<double>{8.0});
    m_player->updateLocalPosition(0.4);     // the seek is out: the old stream's time is not taken
    QCOMPARE(seekTargets(automationEvents()), QList<double>{8.0});
    QTRY_COMPARE_WITH_TIMEOUT(server.held(), 1, kWait);
    QTest::qWait(100);
    QCOMPARE(skipReports(server).size(), 0);
    QCOMPARE(m_player->streamUrl(), streamBefore);

    server.release();
    QTRY_COMPARE_WITH_TIMEOUT(completed.count(), 1, kWait);
    QVERIFY(m_player->streamUrl() != streamBefore);
    QCOMPARE(m_player->position(), 8.0);
    QTRY_COMPARE_WITH_TIMEOUT(skipReports(server).size(), 1, kWait);
    QCOMPARE(skipReports(server).first().value("positionSeconds").toDouble(), 8.0);
    QCOMPARE(server.count(sessionPath("seek")), 1);
    m_player->updateLocalPosition(1.0);
    QCOMPARE(m_player->position(), 9.0);

    // An episode whose intro begins at 0, started at 0.
    QFile::remove(m_dir.filePath(QStringLiteral("automation.jsonl")));
    m_player->beginPlayback(withIntro(convertedPlayback(), 0.0, 8.0, QStringLiteral("auto"), 0.0,
                                      QStringLiteral("intro-2")));
    QCOMPARE(seekTargets(automationEvents()), QList<double>());
    QCOMPARE(m_player->position(), 0.0);
    QCOMPARE(m_player->activeSkipSegment().value("id").toString(), QStringLiteral("intro-2"));
    const QString episodeStream = m_player->streamUrl();
    m_player->updateLocalPosition(0.0);
    QCOMPARE(seekTargets(automationEvents()), QList<double>{8.0});
    QTRY_COMPARE_WITH_TIMEOUT(server.held(), 1, kWait);
    server.release();
    QTRY_COMPARE_WITH_TIMEOUT(completed.count(), 2, kWait);
    QVERIFY(m_player->streamUrl() != episodeStream);
    QCOMPARE(m_player->position(), 8.0);
    QTRY_COMPARE_WITH_TIMEOUT(skipReports(server).size(), 2, kWait);
}

// A film the player seeks itself still skips inside the start, and the report goes at once.
void PlayerControllerTests::aDirectStartInsideAnAutoPartStillSkipsAtOnce() {
    LocalHttpServer server;
    QVERIFY(server.start());
    server.setHandler([](const LocalHttpRequest &) -> LocalHttpResponse { return {200, "{}", 0}; });
    connectTo(server);

    m_player->beginPlayback(withIntro(directPlayback(), 3.0, 8.0, QStringLiteral("auto"), 4.0));
    QCOMPARE(m_player->position(), 8.0);
    QCOMPARE(seekTargets(automationEvents()), QList<double>());
    QTRY_COMPARE_WITH_TIMEOUT(skipReports(server).size(), 1, kWait);
    QCOMPARE(skipReports(server).first().value("positionSeconds").toDouble(), 8.0);
    QCOMPARE(server.count(sessionPath("seek")), 0);
}

// A seek asked before any time is fed ends the wait; one that lands inside the intro skips on at once.
void PlayerControllerTests::aSeekBeforeAnyFedTimeEndsTheWait() {
    LocalHttpServer server;
    QVERIFY(server.start());
    server.setHandler([](const LocalHttpRequest &) -> LocalHttpResponse { return {200, R"({"ok":true})", 0}; });
    connectTo(server);
    QSignalSpy completed(m_client.get(), &ApiClient::seekCompleted);

    m_player->beginPlayback(withIntro(convertedPlayback(), 3.0, 8.0, QStringLiteral("auto"), 4.0));
    m_player->seek(5.0);
    QCOMPARE(seekTargets(automationEvents()), (QList<double>{5.0, 8.0}));
    QCOMPARE(m_player->position(), 8.0);
    QTRY_COMPARE_WITH_TIMEOUT(completed.count(), 2, kWait);
    QTRY_COMPARE_WITH_TIMEOUT(skipReports(server).size(), 1, kWait);
}

// "Skip intro" pressed on a converted film and refused: the clock is back, the intro is offered
// again and no "segment_skip" report went out. A second press is asked again, and its success
// sends the one report.
void PlayerControllerTests::aRefusedSkipIsOfferedAgainAndReportedOnlyWhenItHappens() {
    LocalHttpServer server;
    QVERIFY(server.start());
    auto seeks = std::make_shared<int>(0);
    server.setHandler([seeks](const LocalHttpRequest &request) -> LocalHttpResponse {
        if (request.path == sessionPath("seek")) {
            *seeks += 1;
            if (*seeks == 1) {
                return {500, R"({"code":"seek_failed","message":"The server could not move there."})", 0, true};
            }
            return {200, R"({"ok":true})", 0};
        }
        return {200, "{}", 0};
    });
    connectTo(server);
    QSignalSpy failed(m_client.get(), &ApiClient::seekFailed);
    QSignalSpy completed(m_client.get(), &ApiClient::seekCompleted);

    m_player->beginPlayback(withIntro(convertedPlayback(), 3.0, 8.0, QStringLiteral("prompt"), 0.0));
    m_player->updateLocalPosition(4.0);
    QCOMPARE(m_player->activeSkipSegment().value("id").toString(), QStringLiteral("intro-1"));
    const QString streamBefore = m_player->streamUrl();

    m_player->skipActiveSegment();
    QCOMPARE(m_player->position(), 8.0);
    QTRY_COMPARE_WITH_TIMEOUT(server.held(), 1, kWait);
    QTest::qWait(100);
    QCOMPARE(skipReports(server).size(), 0);        // not before the answer

    server.release();
    QTRY_COMPARE_WITH_TIMEOUT(failed.count(), 1, kWait);
    QCOMPARE(m_player->position(), 4.0);
    QCOMPARE(m_player->sessionError(), QStringLiteral("The server could not move there."));
    QCOMPARE(m_player->activeSkipSegment().value("id").toString(), QStringLiteral("intro-1"));
    QCOMPARE(m_player->activeSkipLabel(), QStringLiteral("Skip Intro"));
    QTest::qWait(100);
    QCOMPARE(skipReports(server).size(), 0);        // never for a refused skip

    m_player->skipActiveSegment();
    QTRY_COMPARE_WITH_TIMEOUT(completed.count(), 1, kWait);
    QCOMPARE(m_player->position(), 8.0);
    QVERIFY(m_player->streamUrl() != streamBefore);
    QTRY_COMPARE_WITH_TIMEOUT(skipReports(server).size(), 1, kWait);
    QCOMPARE(skipReports(server).first().value("positionSeconds").toDouble(), 8.0);
    QCOMPARE(server.count(sessionPath("seek")), 2);
}

// An intro skipped by itself at a fed time and refused: it is offered, and later fed times do not
// ask the server again.
void PlayerControllerTests::aRefusedAutomaticSkipIsNotAskedAgain() {
    LocalHttpServer server;
    QVERIFY(server.start());
    server.setHandler([](const LocalHttpRequest &request) -> LocalHttpResponse {
        if (request.path == sessionPath("seek")) {
            return {500, R"({"code":"seek_failed","message":"The server could not move there."})", 0};
        }
        return {200, "{}", 0};
    });
    connectTo(server);
    QSignalSpy failed(m_client.get(), &ApiClient::seekFailed);

    m_player->beginPlayback(withIntro(convertedPlayback(), 3.0, 8.0, QStringLiteral("auto"), 0.0));
    m_player->updateLocalPosition(0.5);
    m_player->updateLocalPosition(4.0);
    QCOMPARE(seekTargets(automationEvents()), QList<double>{8.0});
    QTRY_COMPARE_WITH_TIMEOUT(failed.count(), 1, kWait);
    QCOMPARE(m_player->position(), 4.0);
    QCOMPARE(m_player->activeSkipSegment().value("id").toString(), QStringLiteral("intro-1"));

    m_player->updateLocalPosition(4.5);
    m_player->updateLocalPosition(5.0);
    QTest::qWait(200);
    QCOMPARE(seekTargets(automationEvents()), QList<double>{8.0});
    QCOMPARE(server.count(sessionPath("seek")), 1);
    QCOMPARE(m_player->activeSkipSegment().value("id").toString(), QStringLiteral("intro-1"));
    QCOMPARE(skipReports(server).size(), 0);
}

// The client refuses the skip's seek before seek() returns (no server address). That ends there:
// no second seek, no "segment_skip" report, and the intro is offered.
void PlayerControllerTests::aSkipRefusedInsideTheCallSendsNoReport() {
    m_client = std::make_unique<ApiClient>();       // no server address
    m_player = std::make_unique<PlayerController>();
    m_player->setApiClient(m_client.get());
    QSignalSpy failed(m_client.get(), &ApiClient::seekFailed);
    QSignalSpy refused(m_client.get(), &ApiClient::requestFailed);
    const auto reportsTried = [&refused]() {
        int reports = 0;
        for (const QList<QVariant> &call : std::as_const(refused)) {
            reports += call.at(0).toString().endsWith(QStringLiteral("/progress")) ? 1 : 0;
        }
        return reports;
    };

    m_player->beginPlayback(withIntro(convertedPlayback(), 3.0, 8.0, QStringLiteral("auto"), 0.0));
    m_player->updateLocalPosition(0.5);         // the first report is tried here
    const int before = reportsTried();
    m_player->updateLocalPosition(4.0);
    QCOMPARE(failed.count(), 1);
    QCOMPARE(seekTargets(automationEvents()), QList<double>{8.0});
    QCOMPARE(m_player->position(), 4.0);
    QCOMPARE(m_player->activeSkipSegment().value("id").toString(), QStringLiteral("intro-1"));
    QCOMPARE(reportsTried() - before, 1);       // the true place after the refusal; no "segment_skip"

    m_player->updateLocalPosition(5.0);
    QCOMPARE(failed.count(), 1);
    QCOMPARE(seekTargets(automationEvents()), QList<double>{8.0});
}

// A skip whose seek is overtaken by another seek is no longer waited for: no report, and the
// intro stays skipped.
void PlayerControllerTests::aSkipOvertakenByAnotherSeekSendsNoReport() {
    LocalHttpServer server;
    QVERIFY(server.start());
    server.setHandler([](const LocalHttpRequest &request) -> LocalHttpResponse {
        if (request.path == sessionPath("seek")) {
            return {200, R"({"ok":true})", 0, true};
        }
        return {200, "{}", 0};
    });
    connectTo(server);
    QSignalSpy completed(m_client.get(), &ApiClient::seekCompleted);

    m_player->beginPlayback(withIntro(convertedPlayback(), 3.0, 8.0, QStringLiteral("prompt"), 0.0));
    m_player->updateLocalPosition(4.0);
    m_player->skipActiveSegment();
    m_player->seek(20.0);
    QTRY_COMPARE_WITH_TIMEOUT(server.held(), 2, kWait);
    server.release();
    QTRY_COMPARE_WITH_TIMEOUT(completed.count(), 2, kWait);
    QCOMPARE(m_player->position(), 20.0);
    QTest::qWait(100);
    QCOMPARE(skipReports(server).size(), 0);

    m_player->seek(4.0);
    QCOMPARE(m_player->position(), 4.0);
    QVERIFY(m_player->activeSkipSegment().isEmpty());
}

// A skip out is forgotten with its playback (begun again, reset, tried again, found gone): a later
// seek to the same place in the next playback sends no "segment_skip" report.
void PlayerControllerTests::aSkipOutIsForgottenWithThePlayback() {
    LocalHttpServer server;
    QVERIFY(server.start());
    server.setHandler([](const LocalHttpRequest &request) -> LocalHttpResponse {
        if (request.path == sessionPath("seek")) {
            return {200, R"({"ok":true})", 0, true};    // the test gives the answers itself
        }
        return {200, "{}", 0};
    });
    connectTo(server);

    const QList<std::function<void()>> endings{
        []() {},
        [this]() { m_player->reset(); },
        [this]() { m_player->retrySamePlan(); },
        [this]() { emit m_client->playbackSessionGone(kPlayback); },
    };
    for (int i = 0; i < endings.size(); ++i) {
        m_player->beginPlayback(withIntro(convertedPlayback(), 3.0, 8.0, QStringLiteral("prompt"), 0.0,
                                          QStringLiteral("intro-%1").arg(i)));
        m_player->updateLocalPosition(4.0);
        m_player->skipActiveSegment();          // a skip to 8 is out
        endings.at(i)();
        m_player->beginPlayback(withIntro(convertedPlayback(), 3.0, 8.0, QStringLiteral("prompt"), 0.0,
                                          QStringLiteral("next-%1").arg(i)));
        m_player->updateLocalPosition(1.0);
        m_player->seek(8.0);                    // the person's own seek to the same place
        emit m_client->seekCompleted(kPlayback, 8.0);
        QCOMPARE(m_player->position(), 8.0);
    }
    QTest::qWait(200);
    QCOMPARE(skipReports(server).size(), 0);
}

// An intro and a recap that follow each other, both set to skip by themselves, on a converted
// film: one seek to the recap's end, a request written for each part, and after the success one
// report for each part, in order, at the place reached.
void PlayerControllerTests::aRunOfAutomaticPartsIsSkippedWithOneSeek() {
    LocalHttpServer server;
    QVERIFY(server.start());
    server.setHandler([](const LocalHttpRequest &request) -> LocalHttpResponse {
        if (request.path == sessionPath("seek") || request.path == sessionPath("heartbeat")) {
            return {200, R"({"ok":true})", 0, true};
        }
        return {200, "{}", 0};
    });
    connectTo(server);

    m_player->beginPlayback(withIntroAndRecap(convertedPlayback(), 0.0));
    m_player->updateLocalPosition(0.5);
    m_player->updateLocalPosition(4.0);
    QCOMPARE(seekTargets(automationEvents()), QList<double>{15.0});
    QCOMPARE(m_player->position(), 15.0);
    const QList<QJsonObject> requests = skipRequests(automationEvents());
    QCOMPARE(requests.size(), 2);
    QCOMPARE(requests.at(0).value("segment_id").toString(), QStringLiteral("intro-1"));
    QCOMPARE(requests.at(0).value("segment_type").toString(), QStringLiteral("intro"));
    QCOMPARE(requests.at(0).value("segment_behavior").toString(), QStringLiteral("auto"));
    QCOMPARE(requests.at(0).value("position_seconds").toDouble(), 4.0);
    QCOMPARE(requests.at(0).value("target_seconds").toDouble(), 8.0);
    QCOMPARE(requests.at(1).value("segment_id").toString(), QStringLiteral("recap-1"));
    QCOMPARE(requests.at(1).value("segment_type").toString(), QStringLiteral("recap"));
    QCOMPARE(requests.at(1).value("segment_behavior").toString(), QStringLiteral("auto"));
    QCOMPARE(requests.at(1).value("position_seconds").toDouble(), 8.0);
    QCOMPARE(requests.at(1).value("target_seconds").toDouble(), 15.0);
    QTRY_COMPARE_WITH_TIMEOUT(server.held(), 1, kWait);
    QTest::qWait(100);
    QCOMPARE(skipReports(server).size(), 0);

    // The client opens at most six connections to one server (Qt's default). With five held open
    // (the seek and four heartbeats), the two reports share the last one, one after the other, in
    // the order they were asked. Arriving on connections of their own, their order would be left
    // to chance, and time stamps cannot hold it: both are usually made in the same millisecond.
    for (int i = 0; i < 4; ++i) {
        m_client->heartbeatSession(kPlayback);
    }
    QTRY_COMPARE_WITH_TIMEOUT(server.held(), 5, kWait);
    emit m_client->seekCompleted(kPlayback, 15.0);
    QTRY_COMPARE_WITH_TIMEOUT(skipReports(server).size(), 2, kWait);
    const QList<QJsonObject> reports = skipReports(server);
    QCOMPARE(reports.at(0).value("segmentType").toString(), QStringLiteral("intro"));
    QCOMPARE(reports.at(1).value("segmentType").toString(), QStringLiteral("recap"));
    QCOMPARE(reports.at(0).value("positionSeconds").toDouble(), 15.0);
    QCOMPARE(reports.at(1).value("positionSeconds").toDouble(), 15.0);
}

// The same run refused: both parts are no longer marked and are not skipped by themselves again;
// the intro is the active part with its button, and the recap after it has its own.
void PlayerControllerTests::aRefusedRunOfAutomaticPartsIsOfferedFromItsFirstPart() {
    LocalHttpServer server;
    QVERIFY(server.start());
    holdSeeks(server);
    connectTo(server);

    m_player->beginPlayback(withIntroAndRecap(convertedPlayback(), 0.0));
    m_player->updateLocalPosition(0.5);
    m_player->updateLocalPosition(4.0);
    QCOMPARE(seekTargets(automationEvents()), QList<double>{15.0});
    emit m_client->seekFailed(kPlayback, QStringLiteral("The server could not move there."), 15.0);
    QCOMPARE(m_player->position(), 4.0);
    QCOMPARE(m_player->activeSkipSegment().value("id").toString(), QStringLiteral("intro-1"));
    QCOMPARE(m_player->activeSkipLabel(), QStringLiteral("Skip Intro"));

    m_player->updateLocalPosition(5.0);
    m_player->updateLocalPosition(9.0);
    QCOMPARE(m_player->activeSkipSegment().value("id").toString(), QStringLiteral("recap-1"));
    QCOMPARE(m_player->activeSkipLabel(), QStringLiteral("Skip Recap"));
    m_player->updateLocalPosition(10.0);
    QCOMPARE(seekTargets(automationEvents()), QList<double>{15.0});
    QTest::qWait(100);
    QCOMPARE(skipReports(server).size(), 0);
}

// The same run refused before seek() returns (no server address): one seek, nothing asked again,
// no "segment_skip" report, and both parts offered.
void PlayerControllerTests::aRunRefusedInsideTheCallEndsThere() {
    m_client = std::make_unique<ApiClient>();       // no server address
    m_player = std::make_unique<PlayerController>();
    m_player->setApiClient(m_client.get());
    QSignalSpy failed(m_client.get(), &ApiClient::seekFailed);
    QSignalSpy refused(m_client.get(), &ApiClient::requestFailed);
    const auto reportsTried = [&refused]() {
        int reports = 0;
        for (const QList<QVariant> &call : std::as_const(refused)) {
            reports += call.at(0).toString().endsWith(QStringLiteral("/progress")) ? 1 : 0;
        }
        return reports;
    };

    m_player->beginPlayback(withIntroAndRecap(convertedPlayback(), 0.0));
    m_player->updateLocalPosition(0.5);
    const int before = reportsTried();
    m_player->updateLocalPosition(4.0);
    QCOMPARE(failed.count(), 1);
    QCOMPARE(seekTargets(automationEvents()), QList<double>{15.0});
    QCOMPARE(m_player->position(), 4.0);
    QCOMPARE(m_player->activeSkipSegment().value("id").toString(), QStringLiteral("intro-1"));
    QCOMPARE(m_player->activeSkipLabel(), QStringLiteral("Skip Intro"));
    QCOMPARE(reportsTried() - before, 1);       // the true place after the refusal; no "segment_skip"

    m_player->updateLocalPosition(9.0);
    QCOMPARE(m_player->activeSkipSegment().value("id").toString(), QStringLiteral("recap-1"));
    QCOMPARE(m_player->activeSkipLabel(), QStringLiteral("Skip Recap"));
    QCOMPARE(failed.count(), 1);
    QCOMPARE(seekTargets(automationEvents()), QList<double>{15.0});
}

// A part set to skip by itself whose skip was refused shows its button, and the page is told,
// for a refusal that comes later and for one inside the call (where the part stays the same).
void PlayerControllerTests::aRefusedAutomaticSkipShowsItsButton() {
    QStringList labelsTold;
    {
        LocalHttpServer server;
        QVERIFY(server.start());
        holdSeeks(server);
        connectTo(server);
        connect(m_player.get(), &PlayerController::activeSkipSegmentChanged, this,
                [this, &labelsTold]() { labelsTold.append(m_player->activeSkipLabel()); });

        m_player->beginPlayback(withIntro(convertedPlayback(), 3.0, 8.0, QStringLiteral("auto"), 0.0));
        m_player->updateLocalPosition(0.5);
        m_player->updateLocalPosition(4.0);
        QCOMPARE(seekTargets(automationEvents()), QList<double>{8.0});
        QCOMPARE(m_player->activeSkipLabel(), QString());
        labelsTold.clear();
        emit m_client->seekFailed(kPlayback, QStringLiteral("The server could not move there."), 8.0);
        QCOMPARE(m_player->activeSkipSegment().value("id").toString(), QStringLiteral("intro-1"));
        QCOMPARE(m_player->activeSkipLabel(), QStringLiteral("Skip Intro"));
        QVERIFY(!labelsTold.isEmpty());
        QCOMPARE(labelsTold.last(), QStringLiteral("Skip Intro"));
        cleanup();
    }

    QFile::remove(m_dir.filePath(QStringLiteral("automation.jsonl")));
    m_client = std::make_unique<ApiClient>();       // no server address: refused inside the call
    m_player = std::make_unique<PlayerController>();
    m_player->setApiClient(m_client.get());
    connect(m_player.get(), &PlayerController::activeSkipSegmentChanged, this,
            [this, &labelsTold]() { labelsTold.append(m_player->activeSkipLabel()); });
    m_player->beginPlayback(withIntro(convertedPlayback(), 3.0, 8.0, QStringLiteral("auto"), 0.0));
    m_player->updateLocalPosition(0.5);
    labelsTold.clear();
    m_player->updateLocalPosition(4.0);
    QCOMPARE(seekTargets(automationEvents()), QList<double>{8.0});
    QCOMPARE(m_player->activeSkipSegment().value("id").toString(), QStringLiteral("intro-1"));
    QCOMPARE(m_player->activeSkipLabel(), QStringLiteral("Skip Intro"));
    QVERIFY(!labelsTold.isEmpty());
    QCOMPARE(labelsTold.last(), QStringLiteral("Skip Intro"));
}

// "Skip intro" pressed, then a seek to 20 before the skip's answer; the server refuses 20 before
// it answers 8. The clock is back inside the intro, so the skip did not happen: the intro is
// offered again and no report goes out.
void PlayerControllerTests::anOvertakenSkipWhoseNewerSeekIsRefusedIsOfferedAgain() {
    LocalHttpServer server;
    QVERIFY(server.start());
    holdSeeks(server);
    connectTo(server);

    m_player->beginPlayback(withIntro(convertedPlayback(), 3.0, 8.0, QStringLiteral("prompt"), 0.0));
    m_player->updateLocalPosition(4.0);
    m_player->skipActiveSegment();
    m_player->seek(20.0);
    emit m_client->seekFailed(kPlayback, QStringLiteral("The server could not move there."), 20.0);
    QCOMPARE(m_player->position(), 4.0);
    QCOMPARE(m_player->activeSkipSegment().value("id").toString(), QStringLiteral("intro-1"));
    QCOMPARE(m_player->activeSkipLabel(), QStringLiteral("Skip Intro"));
    emit m_client->seekCompleted(kPlayback, 8.0);      // too late: the run has ended
    QCOMPARE(m_player->position(), 4.0);
    QTest::qWait(100);
    QCOMPARE(skipReports(server).size(), 0);
}

// The same, but the skip's own seek to 8 succeeds as an older one before 20 is refused: the clock
// goes back to 8, so the skip happened and the intro stays skipped. The person's seek overtook it,
// so it is not reported, as it would not be had 20 succeeded.
void PlayerControllerTests::anOvertakenSkipThatSucceededAsAnOlderSeekStaysMarkedUnreported() {
    LocalHttpServer server;
    QVERIFY(server.start());
    holdSeeks(server);
    connectTo(server);

    m_player->beginPlayback(withIntro(convertedPlayback(), 3.0, 8.0, QStringLiteral("prompt"), 0.0));
    m_player->updateLocalPosition(4.0);
    m_player->skipActiveSegment();
    m_player->seek(20.0);
    emit m_client->seekCompleted(kPlayback, 8.0);
    emit m_client->seekFailed(kPlayback, QStringLiteral("The server could not move there."), 20.0);
    QCOMPARE(m_player->position(), 8.0);
    QTest::qWait(300);
    QCOMPARE(skipReports(server).size(), 0);

    m_player->seek(4.0);
    QCOMPARE(m_player->position(), 4.0);
    QVERIFY(m_player->activeSkipSegment().isEmpty());
    QTest::qWait(100);
    QCOMPARE(skipReports(server).size(), 0);
}

// A skip to 8, a seek to 20, then a seek back to 8; the newest seek succeeds at 8. The skip was
// overtaken though the place is the same, so no report goes out.
void PlayerControllerTests::aSkipOvertakenByASeekToTheSamePlaceSendsNoReport() {
    LocalHttpServer server;
    QVERIFY(server.start());
    holdSeeks(server);
    connectTo(server);

    m_player->beginPlayback(withIntro(convertedPlayback(), 3.0, 8.0, QStringLiteral("prompt"), 0.0));
    m_player->updateLocalPosition(4.0);
    m_player->skipActiveSegment();
    m_player->seek(20.0);
    m_player->seek(8.0);
    QCOMPARE(seekTargets(automationEvents()), (QList<double>{8.0, 20.0, 8.0}));
    emit m_client->seekCompleted(kPlayback, 8.0);
    QCOMPARE(m_player->position(), 8.0);
    QTest::qWait(200);
    QCOMPARE(skipReports(server).size(), 0);
}

// The request written when one skip is asked keeps its fields.
void PlayerControllerTests::aSingleSkipWritesItsRequestWithItsFields() {
    LocalHttpServer server;
    QVERIFY(server.start());
    holdSeeks(server);
    connectTo(server);

    m_player->beginPlayback(withIntro(convertedPlayback(), 3.0, 8.0, QStringLiteral("prompt"), 0.0));
    m_player->updateLocalPosition(4.0);
    m_player->skipActiveSegment();
    const QList<QJsonObject> requests = skipRequests(automationEvents());
    QCOMPARE(requests.size(), 1);
    QCOMPARE(requests.first().value("session_id").toString(), kPlayback);
    QCOMPARE(requests.first().value("segment_id").toString(), QStringLiteral("intro-1"));
    QCOMPARE(requests.first().value("segment_type").toString(), QStringLiteral("intro"));
    QCOMPARE(requests.first().value("segment_behavior").toString(), QStringLiteral("prompt"));
    QCOMPARE(requests.first().value("position_seconds").toDouble(), 4.0);
    QCOMPARE(requests.first().value("target_seconds").toDouble(), 8.0);
    QCOMPARE(seekTargets(automationEvents()), QList<double>{8.0});
}

// A skip refused in one playback is tried again in the next one ("Try again", a lower quality),
// even when the play answer brings the same parts: at its first fed time inside the intro.
void PlayerControllerTests::aNewPlaybackTriesARefusedSkipAgain() {
    LocalHttpServer server;
    QVERIFY(server.start());
    holdSeeks(server);
    connectTo(server);

    const QVariantMap info = withIntro(convertedPlayback(), 3.0, 8.0, QStringLiteral("auto"), 0.0);
    m_player->beginPlayback(info);
    m_player->updateLocalPosition(0.5);
    m_player->updateLocalPosition(4.0);
    emit m_client->seekFailed(kPlayback, QStringLiteral("The server could not move there."), 8.0);
    QCOMPARE(m_player->activeSkipLabel(), QStringLiteral("Skip Intro"));
    m_player->updateLocalPosition(4.5);
    QCOMPARE(seekTargets(automationEvents()), QList<double>{8.0});

    // Tried again from 4, inside the intro, with the same parts.
    QStringList labelsTold;
    connect(m_player.get(), &PlayerController::activeSkipSegmentChanged, this,
            [this, &labelsTold]() { labelsTold.append(m_player->activeSkipLabel()); });
    m_player->beginPlayback(withIntro(convertedPlayback(), 3.0, 8.0, QStringLiteral("auto"), 4.0));
    QCOMPARE(m_player->activeSkipSegment().value("id").toString(), QStringLiteral("intro-1"));
    QCOMPARE(m_player->activeSkipLabel(), QString());
    QVERIFY(!labelsTold.isEmpty());
    QCOMPARE(labelsTold.last(), QString());
    QCOMPARE(seekTargets(automationEvents()), QList<double>{8.0});
    m_player->updateLocalPosition(0.2);
    QCOMPARE(seekTargets(automationEvents()), (QList<double>{8.0, 8.0}));
}

// A converted film playing at 30.5, with an intro from 3 to 8 that skips by itself and was never
// skipped. The person seeks to 4; the logic skips on to 8; both are refused. The clock goes back to
// 30.5, past the intro, but the skip's own seek never succeeded: no report, and the intro is no
// longer marked and is refused, so a later seek to 4 offers it with its button.
void PlayerControllerTests::aRunWhoseOwnSeekWasNeverAnsweredIsNotReported() {
    LocalHttpServer server;
    QVERIFY(server.start());
    holdSeeks(server);
    connectTo(server);

    m_player->beginPlayback(withIntro(convertedPlayback(), 3.0, 8.0, QStringLiteral("auto"), 30.0));
    m_player->updateLocalPosition(0.5);
    QCOMPARE(m_player->position(), 30.5);
    m_player->seek(4.0);
    QCOMPARE(seekTargets(automationEvents()), (QList<double>{4.0, 8.0}));
    emit m_client->seekFailed(kPlayback, QStringLiteral("The server could not move there."), 4.0);
    emit m_client->seekFailed(kPlayback, QStringLiteral("The server could not move there."), 8.0);
    QCOMPARE(m_player->position(), 30.5);
    QTest::qWait(200);
    QCOMPARE(skipReports(server).size(), 0);

    m_player->seek(4.0);
    emit m_client->seekCompleted(kPlayback, 4.0);
    QCOMPARE(m_player->position(), 4.0);
    QCOMPARE(m_player->activeSkipSegment().value("id").toString(), QStringLiteral("intro-1"));
    QCOMPARE(m_player->activeSkipLabel(), QStringLiteral("Skip Intro"));
    QCOMPARE(seekTargets(automationEvents()), (QList<double>{4.0, 8.0, 4.0}));
}

// "Skip intro" to 8, then the person's seeks to 20 and 30. 20 succeeds as an older seek, 30 is
// refused: the clock goes to 20, past the intro, but the skip's own seek never succeeded. No
// report, and the intro is no longer marked.
void PlayerControllerTests::aSkipIsNotReportedWhenAnotherOlderSeekSucceeded() {
    LocalHttpServer server;
    QVERIFY(server.start());
    holdSeeks(server);
    connectTo(server);

    m_player->beginPlayback(withIntro(convertedPlayback(), 3.0, 8.0, QStringLiteral("prompt"), 0.0));
    m_player->updateLocalPosition(4.0);
    m_player->skipActiveSegment();
    m_player->seek(20.0);
    m_player->seek(30.0);
    emit m_client->seekCompleted(kPlayback, 20.0);
    emit m_client->seekFailed(kPlayback, QStringLiteral("The server could not move there."), 30.0);
    QCOMPARE(m_player->position(), 20.0);
    QTest::qWait(200);
    QCOMPARE(skipReports(server).size(), 0);

    m_player->seek(4.0);
    emit m_client->seekCompleted(kPlayback, 4.0);
    QCOMPARE(m_player->activeSkipSegment().value("id").toString(), QStringLiteral("intro-1"));
    QCOMPARE(m_player->activeSkipLabel(), QStringLiteral("Skip Intro"));
}

// A converted start at 4, inside an intro that skips by itself. Before any fed time the person
// seeks to 20, which is refused. The clock goes back inside the intro, but nothing is asked from
// inside the refusal: its event is the last one and its report carries the true clock. The next
// fed time sends the one seek to 8.
void PlayerControllerTests::aRefusalBeforeAnyFedTimeAsksNothingInsideIt() {
    LocalHttpServer server;
    QVERIFY(server.start());
    holdSeeks(server);
    connectTo(server);

    m_player->beginPlayback(withIntro(convertedPlayback(), 3.0, 8.0, QStringLiteral("auto"), 4.0));
    m_player->seek(20.0);
    QCOMPARE(seekTargets(automationEvents()), QList<double>{20.0});
    emit m_client->seekFailed(kPlayback, QStringLiteral("The server could not move there."), 20.0);
    QCOMPARE(seekTargets(automationEvents()), QList<double>{20.0});
    QCOMPARE(m_player->position(), 4.0);
    QCOMPARE(automationEvents().constLast().value("event").toString(), QStringLiteral("seek_failed"));
    QTRY_VERIFY_WITH_TIMEOUT(!lastPlainReport(server).isEmpty(), kWait);
    QTest::qWait(100);
    QCOMPARE(lastPlainReport(server).value("positionSeconds").toDouble(), 4.0);
    QCOMPARE(m_player->activeSkipSegment().value("id").toString(), QStringLiteral("intro-1"));

    m_player->updateLocalPosition(0.2);
    QCOMPARE(seekTargets(automationEvents()), (QList<double>{20.0, 8.0}));
}

// The server has said the playback ended, or failed, while a skip's seek is out. Whether the skip
// is then decided by the seek's success or by a refusal after an older success, no "segment_skip"
// report is sent: the server would refuse it.
void PlayerControllerTests::aSkipAnsweredAfterTheServerIsDoneSendsNoReport() {
    // Each case gets its own server and client: the answers held back take up the client's
    // connections, and a wrong report would otherwise wait behind them and never be seen.
    for (const QString &state : {QStringLiteral("ended"), QStringLiteral("error")}) {
        {
            // Decided by the seek's success.
            LocalHttpServer server;
            QVERIFY(server.start());
            holdSeeks(server);
            connectTo(server);
            m_player->beginPlayback(withIntro(convertedPlayback(), 3.0, 8.0, QStringLiteral("prompt"), 0.0));
            m_player->updateLocalPosition(4.0);
            m_player->skipActiveSegment();
            m_player->applySessionPoll({{"id", kPlayback}, {"state", state}});
            emit m_client->seekCompleted(kPlayback, 8.0);
            QCOMPARE(m_player->position(), 8.0);
            QTest::qWait(300);
            QVERIFY2(skipReports(server).isEmpty(), qPrintable(state + QStringLiteral(", at the success")));
            cleanup();
            QFile::remove(m_dir.filePath(QStringLiteral("automation.jsonl")));
        }
        {
            // Decided by a refusal after the skip's own seek succeeded as an older one. The newer
            // seek is the recap's own skip, so the intro's run is not overtaken: only the server
            // being done keeps its report back.
            LocalHttpServer server;
            QVERIFY(server.start());
            holdSeeks(server);
            connectTo(server);
            m_player->beginPlayback(withParts(convertedPlayback(), 0.0,
                                              {part("intro-1", "intro", 3.0, 8.0), part("recap-1", "recap", 8.0, 15.0)},
                                              {{"skip_intro_behavior", "prompt"}, {"skip_recap_behavior", "prompt"}}));
            m_player->updateLocalPosition(4.0);
            m_player->skipActiveSegment();
            QCOMPARE(m_player->activeSkipSegment().value("id").toString(), QStringLiteral("recap-1"));
            m_player->skipActiveSegment();
            QCOMPARE(seekTargets(automationEvents()), (QList<double>{8.0, 15.0}));
            emit m_client->seekCompleted(kPlayback, 8.0);
            m_player->applySessionPoll({{"id", kPlayback}, {"state", state}});
            emit m_client->seekFailed(kPlayback, QStringLiteral("The server could not move there."), 15.0);
            QCOMPARE(m_player->position(), 8.0);
            QTest::qWait(300);
            QVERIFY2(skipReports(server).isEmpty(), qPrintable(state + QStringLiteral(", at the refusal")));
            cleanup();
            QFile::remove(m_dir.filePath(QStringLiteral("automation.jsonl")));
        }
    }
}

// A converted film started at 4, inside an intro that skips by itself; its seek to 8 is out when
// the person presses "Try again". The run is forgotten unanswered, so the intro is no longer marked:
// the new playback, with the same parts and started at 4 again, skips it at the first fed time.
void PlayerControllerTests::aRetryDuringASkipLetsTheNewPlaybackSkipAgain() {
    LocalHttpServer server;
    QVERIFY(server.start());
    holdSeeks(server);
    connectTo(server);

    const QVariantMap info = withIntro(convertedPlayback(), 3.0, 8.0, QStringLiteral("auto"), 4.0);
    m_player->beginPlayback(info);
    m_player->updateLocalPosition(0.2);
    QCOMPARE(seekTargets(automationEvents()), QList<double>{8.0});

    m_player->retrySamePlan();
    m_player->beginPlayback(info);
    QCOMPARE(m_player->activeSkipSegment().value("id").toString(), QStringLiteral("intro-1"));
    m_player->updateLocalPosition(0.2);
    QCOMPARE(seekTargets(automationEvents()), (QList<double>{8.0, 8.0}));
}

// The same retry, and then the new playback's skip succeeds. The old run was forgotten with the old
// playback, so only the new one is decided by that answer: exactly one report.
void PlayerControllerTests::aRetryDuringASkipThenTheNewSkipSendsOneReport() {
    LocalHttpServer server;
    QVERIFY(server.start());
    holdSeeks(server);
    connectTo(server);

    const QVariantMap info = withIntro(convertedPlayback(), 3.0, 8.0, QStringLiteral("auto"), 4.0);
    m_player->beginPlayback(info);
    m_player->updateLocalPosition(0.2);
    QCOMPARE(seekTargets(automationEvents()), QList<double>{8.0});

    m_player->retrySamePlan();
    m_player->beginPlayback(info);
    m_player->updateLocalPosition(0.2);
    QCOMPARE(seekTargets(automationEvents()), (QList<double>{8.0, 8.0}));
    emit m_client->seekCompleted(kPlayback, 8.0);
    QCOMPARE(m_player->position(), 8.0);
    QTRY_COMPARE_WITH_TIMEOUT(skipReports(server).size(), 1, kWait);
    QTest::qWait(300);
    QCOMPARE(skipReports(server).size(), 1);
}

// An intro that skips by itself, then a recap offered as a button: the run stops before the recap.
// One seek to the intro's end, and the recap is then offered.
void PlayerControllerTests::aRunStopsBeforeAPartOfferedAsAButton() {
    LocalHttpServer server;
    QVERIFY(server.start());
    holdSeeks(server);
    connectTo(server);

    m_player->beginPlayback(withParts(convertedPlayback(), 0.0,
                                      {part("intro-1", "intro", 3.0, 8.0), part("recap-1", "recap", 8.0, 15.0)},
                                      {{"skip_intro_behavior", "auto"}, {"skip_recap_behavior", "prompt"}}));
    m_player->updateLocalPosition(0.5);
    m_player->updateLocalPosition(4.0);
    QCOMPARE(seekTargets(automationEvents()), QList<double>{8.0});
    QCOMPARE(skipRequests(automationEvents()).size(), 1);
    emit m_client->seekCompleted(kPlayback, 8.0);
    QCOMPARE(m_player->position(), 8.0);
    QCOMPARE(m_player->activeSkipSegment().value("id").toString(), QStringLiteral("recap-1"));
    QCOMPARE(m_player->activeSkipLabel(), QStringLiteral("Skip Recap"));
    QTRY_COMPARE_WITH_TIMEOUT(skipReports(server).size(), 1, kWait);
    QCOMPARE(skipReports(server).first().value("segmentType").toString(), QStringLiteral("intro"));
}

// Both parts skip by themselves, but the recap's skip was refused earlier: a run from the intro
// stops before it. One seek to the intro's end, and the recap is offered.
void PlayerControllerTests::aRunStopsBeforeARefusedPart() {
    LocalHttpServer server;
    QVERIFY(server.start());
    holdSeeks(server);
    connectTo(server);

    m_player->beginPlayback(withIntroAndRecap(convertedPlayback(), 0.0));
    m_player->updateLocalPosition(0.5);
    m_player->updateLocalPosition(9.0);         // inside the recap only
    QCOMPARE(seekTargets(automationEvents()), QList<double>{15.0});
    emit m_client->seekFailed(kPlayback, QStringLiteral("The server could not move there."), 15.0);
    QCOMPARE(m_player->activeSkipLabel(), QStringLiteral("Skip Recap"));

    m_player->seek(4.0);
    QCOMPARE(seekTargets(automationEvents()), (QList<double>{15.0, 4.0, 8.0}));
    const QList<QJsonObject> requests = skipRequests(automationEvents());
    QCOMPARE(requests.size(), 2);
    QCOMPARE(requests.at(1).value("segment_id").toString(), QStringLiteral("intro-1"));
    QCOMPARE(requests.at(1).value("target_seconds").toDouble(), 8.0);
    emit m_client->seekCompleted(kPlayback, 8.0);
    QCOMPARE(m_player->position(), 8.0);
    QCOMPARE(m_player->activeSkipSegment().value("id").toString(), QStringLiteral("recap-1"));
    QCOMPARE(m_player->activeSkipLabel(), QStringLiteral("Skip Recap"));
}

// At the intro's end a recap set to "disabled" is passed over, and a preview set to skip by itself
// that also holds that place is taken into the run: one seek, to the preview's end.
void PlayerControllerTests::aRunPassesOverADisabledPart() {
    LocalHttpServer server;
    QVERIFY(server.start());
    holdSeeks(server);
    connectTo(server);

    m_player->beginPlayback(withParts(convertedPlayback(), 0.0,
                                      {part("intro-1", "intro", 3.0, 8.0), part("recap-1", "recap", 8.0, 15.0),
                                       part("preview-1", "preview", 6.0, 12.0)},
                                      {{"skip_intro_behavior", "auto"}, {"skip_recap_behavior", "disabled"},
                                       {"skip_preview_behavior", "auto"}}));
    m_player->updateLocalPosition(0.5);
    m_player->updateLocalPosition(4.0);
    QCOMPARE(seekTargets(automationEvents()), QList<double>{12.0});
    const QList<QJsonObject> requests = skipRequests(automationEvents());
    QCOMPARE(requests.size(), 2);
    QCOMPARE(requests.at(0).value("segment_id").toString(), QStringLiteral("intro-1"));
    QCOMPARE(requests.at(1).value("segment_id").toString(), QStringLiteral("preview-1"));
    QCOMPARE(requests.at(1).value("position_seconds").toDouble(), 8.0);
    QCOMPARE(requests.at(1).value("target_seconds").toDouble(), 12.0);
    QCOMPARE(m_player->position(), 12.0);
}

// On a film the player seeks itself, two parts in a row that skip by themselves each skip and are
// reported at once, as before: no seek goes to the server.
void PlayerControllerTests::twoPartsInARowOnADirectFilmSkipAndReportAtOnce() {
    LocalHttpServer server;
    QVERIFY(server.start());
    server.setHandler([](const LocalHttpRequest &) -> LocalHttpResponse { return {200, "{}", 0}; });
    connectTo(server);

    m_player->beginPlayback(withIntroAndRecap(directPlayback(), 0.0));
    m_player->updateLocalPosition(4.0);
    QCOMPARE(m_player->position(), 15.0);
    QCOMPARE(seekTargets(automationEvents()), QList<double>());
    QCOMPARE(skipRequests(automationEvents()).size(), 2);
    QTRY_COMPARE_WITH_TIMEOUT(skipReports(server).size(), 2, kWait);
    QCOMPARE(server.count(sessionPath("seek")), 0);
}

// "Skip intro" (a run to 8), a seek to 21 inside the recap, and "Skip recap" (a run to 30) while
// the first run's seek is out. Each run is decided by its own rule:
// 8 succeeds as an older seek, 30 is refused: the intro was skipped and stays marked, but the seek
// to 21 overtook it, so it is not reported; the recap was not skipped and is offered again.
// 30 succeeds: the recap is reported; the intro's run was overtaken, so it is not, and stays marked.
// 21 succeeds as an older seek, 30 is refused: neither run's own seek succeeded, so neither is
// reported and both parts are offered again.
void PlayerControllerTests::twoRunsOutAtOnceAreEachDecidedByTheirOwnRule() {
    // Each way gets its own server and client: the answers held back take up the client's
    // connections, and a report would otherwise wait behind them.
    for (int way = 0; way < 3; ++way) {
        LocalHttpServer server;
        QVERIFY(server.start());
        holdSeeks(server);
        connectTo(server);

        m_player->beginPlayback(withParts(convertedPlayback(), 0.0,
                                          {part("intro-1", "intro", 3.0, 8.0), part("recap-1", "recap", 20.0, 30.0)},
                                          {{"skip_intro_behavior", "prompt"}, {"skip_recap_behavior", "prompt"}}));
        m_player->updateLocalPosition(4.0);
        m_player->skipActiveSegment();
        m_player->seek(21.0);
        QCOMPARE(m_player->activeSkipSegment().value("id").toString(), QStringLiteral("recap-1"));
        m_player->skipActiveSegment();
        QCOMPARE(m_player->position(), 30.0);
        QCOMPARE(seekTargets(automationEvents()), (QList<double>{8.0, 21.0, 30.0}));

        if (way == 0) {
            emit m_client->seekCompleted(kPlayback, 8.0);
            emit m_client->seekFailed(kPlayback, QStringLiteral("The server could not move there."), 30.0);
            QCOMPARE(m_player->position(), 8.0);
            QTest::qWait(300);
            QCOMPARE(skipReports(server).size(), 0);
            m_player->seek(25.0);
            QCOMPARE(m_player->activeSkipSegment().value("id").toString(), QStringLiteral("recap-1"));
            m_player->seek(4.0);
            QVERIFY(m_player->activeSkipSegment().isEmpty());
        } else if (way == 1) {
            emit m_client->seekCompleted(kPlayback, 30.0);
            QTRY_COMPARE_WITH_TIMEOUT(skipReports(server).size(), 1, kWait);
            QTest::qWait(200);
            QCOMPARE(skipReports(server).size(), 1);
            QCOMPARE(skipReports(server).at(0).value("segmentType").toString(), QStringLiteral("recap"));
            m_player->seek(4.0);
            QVERIFY(m_player->activeSkipSegment().isEmpty());
        } else {
            emit m_client->seekCompleted(kPlayback, 21.0);
            emit m_client->seekFailed(kPlayback, QStringLiteral("The server could not move there."), 30.0);
            QCOMPARE(m_player->position(), 21.0);
            QCOMPARE(m_player->activeSkipSegment().value("id").toString(), QStringLiteral("recap-1"));
            QTest::qWait(200);
            QCOMPARE(skipReports(server).size(), 0);
            m_player->seek(4.0);
            QCOMPARE(m_player->activeSkipSegment().value("id").toString(), QStringLiteral("intro-1"));
        }
        cleanup();
        QFile::remove(m_dir.filePath(QStringLiteral("automation.jsonl")));
    }
}

void PlayerControllerTests::aFailedSubtitleReplacementRestoresThePausedPredecessor() {
    LocalHttpServer server;
    QVERIFY(server.start());
    server.setHandler([](const LocalHttpRequest &) -> LocalHttpResponse { return {200, "{}", 0}; });
    connectTo(server);

    auto original = convertedPlayback();
    original.insert("media_file_id", "fixed-media");
    m_player->beginPlayback(original);
    m_player->updateLocalPosition(42.375);
    m_player->setPaused(true);
    const QString currentUrl = m_player->streamUrl();

    const QString child = QStringLiteral("88000000-0000-4000-8000-000000000008");
    auto replacement = original;
    replacement.insert("session_id", child);
    replacement.insert("stream_url", "/sessions/" + child + "/master.m3u8?session=new-token");
    replacement.insert("replaces_session_id", kPlayback);
    replacement.insert("logical_position_seconds", 42.375);
    replacement.insert("selected_id", "embedded:2");
    QVERIFY(m_player->beginSubtitleReplacement(kPlayback, replacement));
    QCOMPARE(m_player->position(), 42.375);
    QVERIFY(m_player->paused());
    QVERIFY(m_player->subtitleReplacementPending());
    QVERIFY(bodiesOf(server, sessionPath("end")).isEmpty());

    m_player->applySessionPoll({{"id", child}, {"state", "error"}, {"error", "Conversion stopped."}});
    QCOMPARE(m_player->sessionId(), kPlayback);
    QCOMPARE(m_player->streamUrl(), currentUrl);
    QCOMPARE(m_player->sessionState(), QStringLiteral("active"));
    QCOMPARE(m_player->subtitleRestoreStart(), 42.375);
    QCOMPARE(m_player->position(), 42.375);
    QVERIFY(m_player->sessionError().isEmpty());
    QVERIFY(m_player->active());
    QVERIFY(m_player->paused());
    QVERIFY(!m_player->subtitleReplacementPending());
    const QByteArray endChild = "/api/v1/sessions/" + child.toUtf8() + "/end";
    QTRY_COMPARE_WITH_TIMEOUT(bodiesOf(server, endChild).size(), 1, kWait);
    QCOMPARE(bodiesOf(server, endChild).front().value("eventType").toString(), QStringLiteral("subtitle_switch"));
    QVERIFY(bodiesOf(server, sessionPath("end")).isEmpty());
}

QTEST_GUILESS_MAIN(PlayerControllerTests)

#include "PlayerControllerTests.moc"
