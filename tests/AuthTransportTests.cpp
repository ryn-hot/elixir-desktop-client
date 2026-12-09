#include "backend/ApiClient.h"
#include "backend/CredentialStore.h"
#include "backend/SessionManager.h"

#include <QDateTime>
#include <QElapsedTimer>
#include <QCoreApplication>
#include <QCryptographicHash>
#include <QFile>
#include <QHash>
#include <QHostAddress>
#include <QJsonDocument>
#include <QJsonObject>
#include <QJsonParseError>
#include <QNetworkRequest>
#include <QPointer>
#include <QSettings>
#include <QSignalSpy>
#include <QTcpServer>
#include <QTcpSocket>
#include <QTemporaryDir>
#include <QTest>
#include <QTimer>
#include <QUuid>
#include <algorithm>
#include <functional>
#include <utility>

namespace {
const QString kSessionId = QStringLiteral("10000000-0000-4000-8000-000000000001");
const QString kHomeId = QStringLiteral("20000000-0000-4000-8000-000000000002");
const QString kProfileId = QStringLiteral("30000000-0000-4000-8000-000000000003");
const QString kSecondProfileId = QStringLiteral("40000000-0000-4000-8000-000000000004");
const QString kPlaybackSessionId = QStringLiteral("80000000-0000-4000-8000-000000000008");

class MemoryCredentialStore final : public CredentialStore {
public:
    CredentialReadResult read(const QString &service, const QString &account) override {
        const QString key = service + '|' + account;
        if (!values.contains(key)) {
            return {CredentialStoreStatus::NotFound, QString(), QString()};
        }
        return {CredentialStoreStatus::Success, values.value(key), QString()};
    }

    CredentialStoreStatus write(
        const QString &service,
        const QString &account,
        const QString &value,
        QString *error) override {
        values.insert(service + '|' + account, value);
        if (error) {
            error->clear();
        }
        return CredentialStoreStatus::Success;
    }

    CredentialStoreStatus remove(
        const QString &service,
        const QString &account,
        QString *error) override {
        const bool removed = values.remove(service + '|' + account) > 0;
        if (error) {
            error->clear();
        }
        return removed ? CredentialStoreStatus::Success : CredentialStoreStatus::NotFound;
    }

    bool isSecure() const override {
        return true;
    }

    QHash<QString, QString> values;
};

struct HttpRequest {
    QByteArray method;
    QByteArray path;
    QHash<QByteArray, QByteArray> headers;
    QByteArray body;
};

struct HttpResponse {
    int status = 200;
    QByteArray body = "{}";
    int delayMs = 0;
    QHash<QByteArray, QByteArray> headers;
    bool hangUp = false;    // close the connection without any answer
};

class FakeHttpServer final : public QTcpServer {
public:
    using Handler = std::function<HttpResponse(const HttpRequest &)>;

    explicit FakeHttpServer(QObject *parent = nullptr)
        : QTcpServer(parent) {
        connect(this, &QTcpServer::newConnection, this, [this]() {
            while (hasPendingConnections()) {
                QTcpSocket *socket = nextPendingConnection();
                m_buffers.insert(socket, QByteArray());
                connect(socket, &QTcpSocket::readyRead, this, [this, socket]() {
                    m_buffers[socket].append(socket->readAll());
                    parseRequests(socket);
                });
                connect(socket, &QTcpSocket::disconnected, socket, &QObject::deleteLater);
                connect(socket, &QObject::destroyed, this, [this, socket]() {
                    m_buffers.remove(socket);
                });
            }
        });
    }

    bool start() {
        return listen(QHostAddress::LocalHost, 0);
    }

    bool startOn(quint16 port) {
        return listen(QHostAddress::LocalHost, port);
    }

    QString baseUrl() const {
        return QStringLiteral("http://127.0.0.1:%1").arg(serverPort());
    }

    void setHandler(Handler handler) {
        m_handler = std::move(handler);
    }

    const QList<HttpRequest> &requests() const {
        return m_requests;
    }

    int countPath(const QByteArray &path) const {
        return std::count_if(m_requests.cbegin(), m_requests.cend(), [&path](const HttpRequest &request) {
            return request.path == path;
        });
    }

private:
    void parseRequests(QTcpSocket *socket) {
        QByteArray &buffer = m_buffers[socket];
        const qsizetype headerEnd = buffer.indexOf("\r\n\r\n");
        if (headerEnd < 0) {
            return;
        }
        const QList<QByteArray> headerLines = buffer.left(headerEnd).split('\n');
        if (headerLines.isEmpty()) {
            socket->disconnectFromHost();
            return;
        }
        const QList<QByteArray> requestLine = headerLines.first().trimmed().split(' ');
        if (requestLine.size() < 2) {
            socket->disconnectFromHost();
            return;
        }
        HttpRequest request;
        request.method = requestLine.at(0);
        request.path = requestLine.at(1);
        int contentLength = 0;
        for (qsizetype index = 1; index < headerLines.size(); ++index) {
            const QByteArray line = headerLines.at(index).trimmed();
            const qsizetype separator = line.indexOf(':');
            if (separator <= 0) {
                continue;
            }
            const QByteArray name = line.left(separator).trimmed().toLower();
            const QByteArray value = line.mid(separator + 1).trimmed();
            request.headers.insert(name, value);
            if (name == "content-length") {
                contentLength = value.toInt();
            }
        }
        const qsizetype totalLength = headerEnd + 4 + contentLength;
        if (buffer.size() < totalLength) {
            return;
        }
        request.body = buffer.mid(headerEnd + 4, contentLength);
        buffer.remove(0, totalLength);
        m_requests.push_back(request);
        const HttpResponse response = m_handler ? m_handler(request) : HttpResponse{};
        QPointer<QTcpSocket> guardedSocket(socket);
        QTimer::singleShot(response.delayMs, this, [guardedSocket, response]() {
            if (!guardedSocket || guardedSocket->state() == QAbstractSocket::UnconnectedState) {
                return;
            }
            if (response.hangUp) {
                guardedSocket->abort();
                return;
            }
            const QByteArray reason = response.status >= 200 && response.status < 300
                ? QByteArray("OK")
                : QByteArray("Error");
            QByteArray payload;
            payload += "HTTP/1.1 " + QByteArray::number(response.status) + ' ' + reason + "\r\n";
            payload += "Content-Type: application/json\r\n";
            payload += "Cache-Control: no-store\r\n";
            payload += "Connection: close\r\n";
            for (auto it = response.headers.cbegin(); it != response.headers.cend(); ++it) {
                payload += it.key() + ": " + it.value() + "\r\n";
            }
            payload += "Content-Length: " + QByteArray::number(response.body.size()) + "\r\n\r\n";
            payload += response.body;
            guardedSocket->write(payload);
            guardedSocket->disconnectFromHost();
        });
    }

    Handler m_handler;
    QHash<QTcpSocket *, QByteArray> m_buffers;
    QList<HttpRequest> m_requests;
};

QByteArray jsonBody(const QJsonObject &object) {
    return QJsonDocument(object).toJson(QJsonDocument::Compact);
}

QString futureTimestamp() {
    return QDateTime::currentDateTimeUtc().addSecs(3600).toString(Qt::ISODateWithMs);
}

QJsonObject tokenResponse(
    const QString &accessToken,
    const QString &refreshToken,
    const QString &profileId = kProfileId,
    const QString &profileName = QStringLiteral("Owner")) {
    return {
        {"access_token", accessToken},
        {"access_expires_at", futureTimestamp()},
        {"refresh_token", refreshToken},
        {"refresh_expires_at", QDateTime::currentDateTimeUtc().addDays(30).toString(Qt::ISODateWithMs)},
        {"token_type", "bearer"},
        {"session_id", kSessionId},
        {"home_id", kHomeId},
        {"profile_id", profileId},
        {"role", "owner"},
        {"profile", QJsonObject{
            {"id", profileId},
            {"display_name", profileName},
            {"profile_type", "account"},
        }},
    };
}

QJsonObject sessionResponse(
    const QString &profileId = kProfileId,
    const QString &profileName = QStringLiteral("Owner"),
    qint64 revision = 1) {
    return {
        {"user_id", "50000000-0000-4000-8000-000000000005"},
        {"session_id", kSessionId},
        {"home_id", kHomeId},
        {"active_profile_id", profileId},
        {"role", "owner"},
        {"capability_revision", revision},
        {"capabilities", QJsonArray{"library_read", "live_browse", "live_play"}},
        {"profile", QJsonObject{
            {"id", profileId},
            {"display_name", profileName},
            {"profile_type", "account"},
        }},
        {"access_expires_at", futureTimestamp()},
        {"session_expires_at", QDateTime::currentDateTimeUtc().addDays(30).toString(Qt::ISODateWithMs)},
        {"remember_device", true},
    };
}

const HttpRequest *findRequest(const QList<HttpRequest> &requests, const QByteArray &path, int ordinal = 0) {
    int seen = 0;
    for (const HttpRequest &request : requests) {
        if (request.path == path && seen++ == ordinal) {
            return &request;
        }
    }
    return nullptr;
}

QJsonObject marketplacePreferences(const QString &mode = QStringLiteral("auto")) {
    return {{"schema_version",1},{"contribution",mode},{"metering","unknown"},
        {"contribution_disclosure_version",QJsonValue::Null},
        {"paid_support_consent",false},{"issuer_disclosure_version",QJsonValue::Null}};
}
QJsonObject marketplaceResponse(int revision = 0, const QJsonObject &preferences = marketplacePreferences()) {
    return {{"settings",QJsonObject{{"revision",revision},{"preferences",preferences}}},
        {"contribution_disclosure_version",1},{"contribution_disclosure","Bounded optional contribution."},
        {"issuer_disclosure_version",1},{"issuer_disclosure","Elixir sees the requesting account and extension."},
        {"runtime_status","not_connected"}};
}
const QString kMarketplaceQueryId = QStringLiteral("60000000-0000-4000-8000-000000000006");
QJsonObject marketplaceCard(int index = 0) {
    return {{"extension_id", "elx:" + QString(52, 'a') + "/extension-" + QString::number(index)},
        {"release_id", "sha256:" + QString(64, 'a')}, {"name", "Example " + QString::number(index)},
        {"publisher", "Example publisher"}, {"version", "1.0.0"}, {"description", "Public source extension"},
        {"media_tags", QJsonArray{"movies"}}, {"metadata_only", true}, {"ranking_partial", true},
        {"support", QJsonObject{{"verified_supporters",5},{"weighted_score",5},
            {"discovery_qualified",true},{"capped",false},{"is_global_total",false},
            {"valid_until", static_cast<double>(QDateTime::currentSecsSinceEpoch() + 3600)}}}};
}
QJsonObject marketplaceSearchResponse(const QJsonArray &cards = QJsonArray{marketplaceCard()}, int ttl = 120) {
    return {{"schema_version",1},{"query_id",kMarketplaceQueryId},{"phase","ready"},
        {"query",QJsonObject{{"text","example"},{"tags",QJsonArray{"movies"}},{"limit",20}}},
        {"results",cards},{"checked",cards.size()},{"omitted",0},{"pending",0},
        {"next_cursor",QJsonValue::Null},{"network_complete",false},
        {"ranking_partial",true},{"metadata_only",true},{"valid_for_seconds",ttl}};
}
HttpResponse marketplaceQueryAccepted() {
    return {200,QJsonDocument(QJsonObject{{"schema_version",1},{"query_id",kMarketplaceQueryId}}).toJson(),0};
}
QJsonObject marketplaceTargetResponse() {
    return {{"schema_version",1},{"extension_id",marketplaceCard().value("extension_id")},
        {"new_instance",QJsonObject{{"expected_revision",0},{"controls",QJsonObject{{"kind","absent"}}}}},
        {"instances",QJsonArray{}},{"next_cursor",QJsonValue::Null},{"installation_ready",false},{"review_available",false}};
}
const QString kMarketplaceOperationId = QStringLiteral("70000000-0000-4000-8000-000000000007");
QJsonObject marketplaceOriginalRequest() {
    return {{"schema_version",1},{"query_id",kMarketplaceQueryId},
        {"extension_id",marketplaceCard().value("extension_id")},{"release_id",marketplaceCard().value("release_id")},
        {"target",QJsonObject{{"kind","new"},{"name","Original target"}}},
        {"expected_revision",0},{"mutation_id","90000000-0000-4000-8000-000000000009"},
        {"controls",QJsonObject{{"kind","absent"}}}};
}
QJsonObject marketplaceOperationResponse() {
    return {{"schema_version",1},{"operation_id",kMarketplaceOperationId},
        {"release_id",marketplaceCard().value("release_id")},{"phase","queued"},
        {"review_id",QJsonValue::Null},{"approval_revision",QJsonValue::Null},
        {"preparation",QJsonValue::Null},{"review",QJsonValue::Null},
        {"configured_instance",QJsonValue::Null},{"revision",QJsonValue::Null},
        {"available_actions",QJsonArray{"cancel"}},{"latest_action",QJsonValue::Null},
        {"activation_request_id",QJsonValue::Null},{"cancellation_request_id",QJsonValue::Null},
        {"installation_ready",false},{"initial_request",marketplaceOriginalRequest()}};
}
QJsonObject marketplaceOwnerSession() {
    auto value=sessionResponse();
    value.insert("active_profile_type","account");
    value.insert("active_profile_name","Owner");
    value.insert("capabilities",QJsonArray{"settings_manage","extensions_manage","server_admin","secrets_manage"});
    return value;
}
QJsonObject marketplacePublication() {
    QFile file(QFINDTESTDATA("../../crates/elixir_marketplace/tests/fixtures/protocol-v1.json"));
    if (!file.open(QIODevice::ReadOnly)) return {};
    const auto fixture=QJsonDocument::fromJson(file.readAll()).object();
    return {{"schema_version",1},{"publisher",fixture.value("publisher")},{"release",fixture.value("release")},{"head",fixture.value("head")}};
}
QString marketplaceHash(const QJsonObject &value) {
    return "sha256:"+QString::fromLatin1(QCryptographicHash::hash(QJsonDocument(value).toJson(QJsonDocument::Compact),QCryptographicHash::Sha256).toHex());
}
QJsonObject marketplacePublicationPreview(const QJsonObject &publication,int ttl=120) {
    const auto p=publication.value("release").toObject().value("payload").toObject();
    return {{"schema_version",1},{"reference_id",marketplaceHash(publication)},{"extension_id",p.value("extension_id")},
        {"release_id",marketplaceHash(p)},{"publisher_id",p.value("extension_id").toString().mid(4,52)},
        {"name",p.value("display_name")},{"publisher",p.value("publisher_name")},{"version",p.value("version")},
        {"description",p.value("description")},{"media_tags",p.value("media_tags")},{"runtime_profile",p.value("runtime_profile")},
        {"stable",true},{"signatures_verified",true},{"security_tracked",false},{"metadata_only",true},
        {"discovery_qualified",false},{"source_verified",false},{"install_available",false},{"valid_for_seconds",ttl},
        {"warning","Signatures do not prove safe code. Nothing installed."}};
}
void marketplacePhase(QJsonObject &operation, const QString &phase, const QJsonArray &actions) {
    operation.insert("phase",phase); operation.insert("available_actions",actions);
}
void marketplaceReview(QJsonObject &operation) {
    operation.insert("review_id","sha256:"+QString(64,'b'));
    operation.insert("approval_revision",0);
    operation.insert("review",QJsonObject{{"release_id",operation.value("release_id")},
        {"manifest_sha256","sha256:"+QString(64,'c')},
        {"scope",QJsonObject{{"policy_version",1},
            {"extension_id",operation.value("initial_request").toObject().value("extension_id")},
            {"runtime_profile","source-js-v1"},{"permissions",QJsonArray{}},{"secret_keys",QJsonArray{"api_key"}},
            {"authority_contract","sha256:"+QString(64,'d')},
            {"runtime",QJsonObject{{"memory_bytes",128*1024*1024},{"cpu_millicores",100},{"pids",64},
                {"temporary_mounts",QJsonArray{QJsonObject{{"path","/tmp"},{"bytes",8*1024*1024}}}}}}}}});
}

// ---- for the sign-in card's calls ----

// A port on this computer that nothing listens on (taken, then let go).
quint16 freePort() {
    QTcpServer probe;
    if (!probe.listen(QHostAddress::LocalHost, 0)) {
        return 0;
    }
    const quint16 port = probe.serverPort();
    probe.close();
    return port;
}

HttpResponse serverError(int status, const char *code, const char *message, int delayMs = 0) {
    return {status, jsonBody(QJsonObject{{"code", code}, {"message", message}}), delayMs};
}

// The health answer of an Elixir server, with the keys its handler sends.
QJsonObject elixirHealth(const QJsonValue &mdnsName) {
    return {
        {"status", "ok"},
        {"environment", "development"},
        {"timestamp_utc", QDateTime::currentDateTimeUtc().toString(Qt::ISODateWithMs)},
        {"database", QJsonObject{{"status", "ok"}, {"driver", "sqlite"}, {"latency_ms", 1}, {"error", QJsonValue::Null}}},
        {"runtime", QJsonObject{{"state", "ready"}, {"status", "ok"}}},
        {"docker_runtime", QJsonObject{{"state", "ready"}, {"status", "ok"}}},
        {"mdns", QJsonObject{{"status", "ok"}, {"name", mdnsName}}},
        {"wan", QJsonObject{{"status", "disabled"}, {"wan_direct_endpoint", QJsonValue::Null}}},
        {"vpn", QJsonObject{{"status", "ok"}, {"host_vpn_detected", false}, {"host_vpn_interfaces", QJsonArray{}}}},
        {"anime_inference", QJsonObject{}},
    };
}

const QByteArray kWebPage = "<!doctype html><html><body><h1>Router</h1></body></html>";

// Everything Qt logs while it lives, so a test can say that no secret reached a log line.
class LogCapture {
public:
    LogCapture() {
        lines().clear();
        m_previous = qInstallMessageHandler(&LogCapture::handle);
    }
    ~LogCapture() {
        qInstallMessageHandler(m_previous);
    }
    bool contains(const QString &text) const {
        return std::any_of(lines().cbegin(), lines().cend(), [&text](const QString &line) {
            return line.contains(text);
        });
    }
    int count() const { return lines().size(); }

private:
    static QStringList &lines() {
        static QStringList captured;
        return captured;
    }
    static void handle(QtMsgType, const QMessageLogContext &, const QString &message) {
        lines().append(message);
    }
    QtMessageHandler m_previous = nullptr;
};

// The connections main.cpp makes between the two, for the parts a sign-in touches. The kept
// sign-in reaches the keychain's stand-in only through them, as in the app.
void wireLikeTheApp(SessionManager &manager, ApiClient &client) {
    QObject::connect(&manager, &SessionManager::baseUrlChanged, &client,
                     [&]() { client.setBaseUrl(manager.baseUrl()); });
    QObject::connect(&manager, &SessionManager::authTokenChanged, &client,
                     [&]() { client.setAuthToken(manager.authToken()); });
    QObject::connect(&manager, &SessionManager::accessTokenExpiresAtChanged, &client,
                     [&]() { client.setAccessTokenExpiresAt(manager.accessTokenExpiresAt()); });
    QObject::connect(&manager, &SessionManager::refreshTokenChanged, &client,
                     [&]() { client.setRefreshToken(manager.refreshToken()); });
    QObject::connect(&client, &ApiClient::authTokenChanged, &manager,
                     [&]() { manager.setAuthToken(client.authToken()); });
    QObject::connect(&client, &ApiClient::accessTokenExpiresAtChanged, &manager,
                     [&]() { manager.setAccessTokenExpiresAt(client.accessTokenExpiresAt()); });
    QObject::connect(&client, &ApiClient::refreshTokenChanged, &manager,
                     [&]() { manager.setRefreshToken(client.refreshToken()); });
    // What both frames do when told the sign-in is over.
    QObject::connect(&client, &ApiClient::authExpired, &manager, [&]() { manager.clearAuth(); });
}

bool storeHolds(const MemoryCredentialStore &store, const QString &value) {
    for (auto it = store.values.cbegin(); it != store.values.cend(); ++it) {
        if (it.value() == value) {
            return true;
        }
    }
    return false;
}

// The names of the signals one sign-in sends, in the order they came.
QStringList *recordAccountSignals(ApiClient &client) {
    auto *names = new QStringList;
    QObject::connect(&client, &ApiClient::loginSucceeded, &client, [names]() { names->append("loginSucceeded"); });
    QObject::connect(&client, &ApiClient::loginFailed, &client, [names]() { names->append("loginFailed"); });
    QObject::connect(&client, &ApiClient::passwordResetStarted, &client, [names]() { names->append("passwordResetStarted"); });
    QObject::connect(&client, &ApiClient::passwordResetCompleted, &client, [names]() { names->append("passwordResetCompleted"); });
    QObject::connect(&client, &ApiClient::passwordResetFailed, &client, [names]() { names->append("passwordResetFailed"); });
    QObject::connect(&client, &ApiClient::requestFailedDetailed, &client, [names]() { names->append("requestFailedDetailed"); });
    QObject::connect(&client, &ApiClient::requestFailed, &client, [names]() { names->append("requestFailed"); });
    QObject::connect(&client, &ApiClient::accountRequestFinished, &client, [names]() { names->append("accountRequestFinished"); });
    QObject::connect(&client, &QObject::destroyed, [names]() { delete names; });
    return names;
}

// ---- for the add-on pages' calls ----

const QString kKeyId = QStringLiteral("7a33ede5-ca9e-5aa3-b803-1802d2ef34e1");
const QByteArray kKeyPath = "/api/v1/extensions/secrets/7a33ede5-ca9e-5aa3-b803-1802d2ef34e1";
const QByteArray kStatusPath = "/api/v1/extensions/status-summary";
const QByteArray kProfilePath = "/api/v1/extensions/downloaders/profile";
const QString kAddOnId = QStringLiteral("example.addon");

QByteArray jsonBody(const QJsonArray &list) {
    return QJsonDocument(list).toJson(QJsonDocument::Compact);
}

// The record of a saved key as the server sends it: never its value.
QJsonObject savedKey(const QString &id, const QString &key) {
    return {{"secretId", id}, {"scope", "instance"}, {"scopeId", "instance-1"}, {"key", key},
            {"createdAt", "2026-11-30T10:00:00Z"}, {"rotatable", false}};
}

// The status summary whose one add-on says `state`.
QByteArray statusAnswer(const QString &state) {
    return jsonBody(QJsonObject{
        {"items", QJsonArray{QJsonObject{{"extensionId", kAddOnId}, {"state", state}}}},
        {"needsAttentionCount", 1},
        {"dockerRuntime", QJsonObject{{"state", "ready"}}},
    });
}

// One answer for every add-on read, so that every add-on slot of the client can be filled. The
// page of `example.addon.slow` and the removal of `example.addon` are held a while, so that the
// client is busy with them when a test signs out.
HttpResponse addOnSlotsAnswer(const HttpRequest &request) {
    const QByteArray &path = request.path;
    if (path == "/api/v1/extensions/catalog") {
        return {200, jsonBody(QJsonObject{
            {"installed", QJsonArray{QJsonObject{{"extension_id", kAddOnId}, {"name", "Example"}}}},
            {"available", QJsonArray{QJsonObject{{"extension_id", "example.more"}}}},
            {"core_extensions", QJsonArray{}},
            {"last_refreshed_at", "2026-11-30T09:00:00Z"},
            {"last_refresh_success_at", "2026-11-30T09:00:01Z"},
        }), 0};
    }
    if (path == "/api/v1/extensions/instances") {
        return {200, jsonBody(QJsonArray{QJsonObject{{"instance_id", "instance-1"}, {"extension_id", kAddOnId}}}), 0};
    }
    if (path == "/api/v1/extensions/secrets") {
        return {200, jsonBody(QJsonArray{savedKey(kKeyId, "api_key")}), 0};
    }
    if (path == "/api/v1/extensions/blueprints/apply") {
        return {200, jsonBody(QJsonObject{{"plan_id", "plan-1"}, {"conflicts", QJsonArray{QJsonObject{{"kind", "port"}}}}}), 0};
    }
    if (path == "/api/v1/extensions/runs/run-1") {
        return {200, jsonBody(QJsonObject{
            {"run", QJsonObject{{"run_id", "run-1"}, {"status", "running"}}},
            {"steps", QJsonArray{QJsonObject{{"step", "pull"}}}},
        }), 0};
    }
    if (path == "/api/v1/extensions/runs?limit=20") {
        return {200, jsonBody(QJsonArray{QJsonObject{{"run_id", "run-1"}}}), 0};
    }
    if (path == "/api/v1/extensions/reconcile/latest") {
        return {200, jsonBody(QJsonObject{{"run", QJsonObject{{"run_id", "reconcile-1"}}}}), 0};
    }
    if (path == "/api/v1/extensions/desired-blueprints") {
        return {200, jsonBody(QJsonArray{QJsonObject{{"blueprint_id", "bp-1"}}}), 0};
    }
    if (path == kStatusPath) {
        return {200, statusAnswer(QStringLiteral("ready")), 0};
    }
    if (path == "/api/v1/extensions/example.addon/control-surface") {
        return {200, jsonBody(QJsonObject{{"extensionId", kAddOnId}, {"sections", QJsonArray{}}}), 0};
    }
    if (path == "/api/v1/extensions/example.addon.slow/control-surface") {
        return {200, jsonBody(QJsonObject{{"extensionId", "example.addon.slow"}, {"sections", QJsonArray{}}}), 400};
    }
    if (path == "/api/v1/extensions/example.addon/uninstall") {
        return {200, R"({"deleted":true})", 400};
    }
    if (path == kProfilePath) {
        return {200, jsonBody(QJsonObject{
            {"profile", "balanced"}, {"defaultProfile", "balanced"}, {"source", "default"},
            {"updatedAt", "2026-11-30T09:30:00Z"}, {"pendingUpdateCount", 0},
            {"profiles", QJsonArray{QJsonObject{{"id", "balanced"}}}}, {"downloaders", QJsonArray{}},
        }), 0};
    }
    if (path == "/api/v1/auth/logout") {
        return {200, "{}", 0};
    }
    if (path == QByteArray("/api/v1/profiles/") + kSecondProfileId.toUtf8() + "/select") {
        return {200, jsonBody(sessionResponse(kSecondProfileId, "Guest", 2)), 0};
    }
    return {404, R"({"code":"not_found","message":"not found"})", 0};
}

// Asks for every add-on read and waits until every add-on slot holds something.
bool fillEveryAddOnSlot(ApiClient &client) {
    client.fetchExtensionsCatalog();
    client.fetchExtensionInstances();
    client.fetchInstanceSecrets();
    client.applyBlueprintPlan(QStringLiteral("bp-1"), QString());
    client.fetchExtensionRunDetail(QStringLiteral("run-1"));
    client.fetchExtensionRuns();
    client.fetchLatestReconcileRun();
    client.fetchDesiredBlueprints();
    client.fetchExtensionStatusSummary();
    client.fetchExtensionControlSurface(kAddOnId);
    return QTest::qWaitFor([&client]() {
        return !client.extensionsInstalled().isEmpty() && !client.extensionsAvailable().isEmpty()
            && !client.extensionsInstances().isEmpty() && !client.extensionsSecrets().isEmpty()
            && !client.extensionsPlan().isEmpty() && !client.extensionsPlanId().isEmpty()
            && !client.extensionsRun().isEmpty() && !client.extensionsRunSteps().isEmpty()
            && !client.extensionsRuns().isEmpty() && !client.extensionsReconcileRun().isEmpty()
            && !client.extensionsDesiredBlueprints().isEmpty() && !client.extensionsStatusItems().isEmpty()
            && !client.extensionControlSurface().isEmpty() && !client.extensionControlLoading();
    }, 5000);
}

// The names of the add-on signals and of authTokenChanged, in the order they came.
QStringList *recordAddOnSignals(ApiClient &client) {
    auto *names = new QStringList;
    const auto note = [&client, names](auto signal, const char *name) {
        QObject::connect(&client, signal, &client, [names, name]() { names->append(QString::fromLatin1(name)); });
    };
    note(&ApiClient::extensionsCatalogChanged, "extensionsCatalogChanged");
    note(&ApiClient::extensionsInstancesChanged, "extensionsInstancesChanged");
    note(&ApiClient::extensionsSecretsChanged, "extensionsSecretsChanged");
    note(&ApiClient::extensionsPlanChanged, "extensionsPlanChanged");
    note(&ApiClient::extensionsRunChanged, "extensionsRunChanged");
    note(&ApiClient::extensionsRunsChanged, "extensionsRunsChanged");
    note(&ApiClient::extensionsReconcileRunChanged, "extensionsReconcileRunChanged");
    note(&ApiClient::extensionsDesiredBlueprintsChanged, "extensionsDesiredBlueprintsChanged");
    note(&ApiClient::extensionsStatusSummaryChanged, "extensionsStatusSummaryChanged");
    note(&ApiClient::extensionControlSurfaceChanged, "extensionControlSurfaceChanged");
    note(&ApiClient::extensionControlLoadingChanged, "extensionControlLoadingChanged");
    note(&ApiClient::extensionUninstallingChanged, "extensionUninstallingChanged");
    note(&ApiClient::authTokenChanged, "authTokenChanged");
    QObject::connect(&client, &QObject::destroyed, [names]() { delete names; });
    return names;
}

const QStringList kAddOnSlotSignals{
    "extensionsCatalogChanged", "extensionsInstancesChanged", "extensionsSecretsChanged",
    "extensionsPlanChanged", "extensionsRunChanged", "extensionsRunsChanged",
    "extensionsReconcileRunChanged", "extensionsDesiredBlueprintsChanged",
    "extensionsStatusSummaryChanged", "extensionControlSurfaceChanged",
};

// ---- for the store pages' calls ----

const QByteArray kCurrentInstallPath = "/api/v1/marketplace/installations/current";
const QByteArray kInstallPath = QByteArray("/api/v1/marketplace/installations/") + kMarketplaceOperationId.toUtf8();
const QByteArray kStoreSettingsPath = "/api/v1/marketplace/settings";

// A store server for one install, walked as the server walks it: the search finds one card, its
// targets offer a new copy, a start is taken, the review asks for one key, and each decision moves
// the phase on. Every decision's request is kept, in the order it came.
class StoreWorld {
public:
    StoreWorld() {
        targets.insert("review_available", true);
        server.setHandler([this](const HttpRequest &request) { return answer(request); });
        started = server.start();
    }

    FakeHttpServer server;
    bool started = false;
    QJsonObject targets = marketplaceTargetResponse();
    QJsonObject operation = marketplaceOperationResponse();
    QList<QJsonObject> actions;
    bool holdsAnInstall = true;     // false: the current install read answers that there is none
    int statusCode = 200;           // the answer to an install read
    int statusDelay = 0;
    bool statusExtraField = false;  // an install read answers a view with one field too many
    int actionCode = 200;           // other than 200: a decision is answered so, and changes nothing
    bool setUpRejected = false;     // a set-up is answered "rejected" and the set-up stays offered
    int settingsDelay = 0;
    int targetsCode = 200;          // other than 200: a targets read is answered so
    bool receiptBroken = false;     // a decision's receipt names another request than the one sent

    HttpResponse answer(const HttpRequest &request) {
        const QByteArray &path = request.path;
        if (path == "/api/v1/marketplace/search") {
            return marketplaceQueryAccepted();
        }
        if (path.startsWith("/api/v1/marketplace/search/")) {
            return {200, jsonBody(marketplaceSearchResponse()), 0};
        }
        if (path == "/api/v1/marketplace/install/targets") {
            if (targetsCode != 200) {
                return {targetsCode, R"({"code":"internal","message":"targets failed"})", 0};
            }
            return {200, jsonBody(targets), 0};
        }
        if (path == kStoreSettingsPath) {
            return {200, jsonBody(marketplaceResponse(3)), settingsDelay};
        }
        if (path == "/api/v1/marketplace/connection/retry") {
            return {200, jsonBody(QJsonObject{{"schema_version", 1}, {"requested", true}}), 0};
        }
        if (path == "/api/v1/auth/logout") {
            return {200, "{}", 0};
        }
        if (path == QByteArray("/api/v1/profiles/") + kSecondProfileId.toUtf8() + "/select") {
            return {200, jsonBody(sessionResponse(kSecondProfileId, "Guest", 2)), 0};
        }
        if (path == "/api/v1/marketplace/installations" && request.method == "POST") {
            const QJsonObject start = QJsonDocument::fromJson(request.body).object();
            operation.insert("initial_request", start);
            marketplaceReview(operation);
            marketplacePhase(operation, "awaiting_approval", QJsonArray{"approve", "cancel"});
            operation.insert("latest_action", QJsonValue::Null);
            return {200, jsonBody(QJsonObject{{"schema_version", 1}, {"operation_id", kMarketplaceOperationId}}), 0};
        }
        if (request.method == "POST" && path.endsWith("/actions")) {
            const QJsonObject action = QJsonDocument::fromJson(request.body).object().value("request").toObject();
            actions.append(action);
            if (actionCode != 200) {
                return {actionCode, R"({"code":"unavailable","message":"try later"})", 0};
            }
            const QString kind = action.value("action").toString();
            QString status = QStringLiteral("acknowledged");
            if (kind == "approve") {
                marketplacePhase(operation, "awaiting_setup", QJsonArray{"setup", "cancel"});
            } else if (kind == "setup" && setUpRejected) {
                status = QStringLiteral("rejected");
                marketplacePhase(operation, "awaiting_setup", QJsonArray{"setup", "cancel"});
            } else if (kind == "setup") {
                marketplacePhase(operation, "awaiting_commit", QJsonArray{"activate", "cancel"});
            } else if (kind == "activate") {
                marketplacePhase(operation, "activated", QJsonArray{});
            } else if (kind == "cancel") {
                marketplacePhase(operation, "cancelled", QJsonArray{});
            }
            const QJsonValue requestId = receiptBroken
                ? QJsonValue(QStringLiteral("00000000-0000-4000-8000-0000000000ee"))
                : action.value("mutation_id");
            const QJsonObject receipt{{"request_id", requestId}, {"kind", kind}, {"status", status}};
            operation.insert("latest_action", receipt);
            return {200, jsonBody(QJsonObject{{"schema_version", 1}, {"operation_id", kMarketplaceOperationId}, {"receipt", receipt}}), 0};
        }
        if (path == kCurrentInstallPath || path == kInstallPath) {
            if (statusCode != 200) {
                return {statusCode, R"({"code":"internal","message":"status failed"})", statusDelay};
            }
            QJsonObject view = operation;
            if (statusExtraField) {
                view.insert("unexpected", true);
            }
            if (path == kInstallPath) {
                return {200, jsonBody(view), statusDelay};
            }
            return {200, jsonBody(QJsonObject{{"schema_version", 1},
                                              {"operation", holdsAnInstall ? QJsonValue(view) : QJsonValue()}}), statusDelay};
        }
        if (path == "/api/v1/library/items" && libraryRefused) {
            return serverError(401, "unauthorized", "device revoked");
        }
        return addOnSlotsAnswer(request);
    }

    bool libraryRefused = false;    // the library read is refused 401: the sign-in has ended
};

void signInTheOwner(ApiClient &client, const QString &baseUrl) {
    client.setBaseUrl(baseUrl);
    client.setAuthToken(QStringLiteral("owner-token"));
    client.setAccessTokenExpiresAt(futureTimestamp());
    client.setSessionState(marketplaceOwnerSession().toVariantMap());
}

// Finds the card and reads its targets: an install can then be started.
bool findTheCard(ApiClient &client) {
    client.startMarketplaceSearch(QStringLiteral("example"), {QStringLiteral("movies")});
    if (!QTest::qWaitFor([&client]() {
            return !client.marketplaceSearchLoading() && !client.marketplaceSearchResults().isEmpty();
        }, 5000)) {
        return false;
    }
    client.fetchMarketplaceInstallTargets(marketplaceCard().value("extension_id").toString());
    return QTest::qWaitFor([&client]() {
        return !client.marketplaceInstallationLoading() && !client.marketplaceInstallTargets().isEmpty();
    }, 5000);
}

bool installSettlesAt(ApiClient &client, const QString &phase) {
    return QTest::qWaitFor([&client, &phase]() {
        return !client.marketplaceInstallationLoading()
            && client.marketplaceInstallation().value("phase").toString() == phase;
    }, 5000);
}

bool startTheInstall(ApiClient &client) {
    client.startMarketplaceInstallation(marketplaceCard().value("extension_id").toString(),
                                        marketplaceCard().value("release_id").toString(),
                                        QStringLiteral("Exact target"));
    return installSettlesAt(client, QStringLiteral("awaiting_approval"));
}

// Signs in the owner, finds the card, starts the install and approves it: the set-up is offered.
bool walkToTheSetUp(ApiClient &client, StoreWorld &world) {
    signInTheOwner(client, world.server.baseUrl());
    if (!findTheCard(client) || !startTheInstall(client)) {
        return false;
    }
    client.approveMarketplaceInstallation(false);
    return installSettlesAt(client, QStringLiteral("awaiting_setup"));
}

QString mutationOf(const QJsonObject &action) {
    return action.value("mutation_id").toString();
}

// Waits until an install read (or decision) out has ended.
bool installSettles(ApiClient &client) {
    return QTest::qWaitFor([&client]() { return !client.marketplaceInstallationLoading(); }, 5000);
}

// Fills every store slot from the world: a search with its card, its targets, the install's view
// and its last good view, the connection's line and the settings; then leaves a page's check of
// the install out (answered after 400 ms), so that the read out is the app's own check.
bool fillEveryStoreSlot(ApiClient &client, StoreWorld &world) {
    if (!findTheCard(client)) {
        return false;
    }
    client.fetchCurrentMarketplaceInstallation();
    if (!installSettles(client) || client.marketplaceInstallation().isEmpty()) {
        return false;
    }
    client.retryMarketplaceConnection();
    if (!QTest::qWaitFor([&client]() {
            return !client.marketplaceConnectionSaving() && !client.marketplaceSettingsLoading();
        }, 5000)) {
        return false;
    }
    client.fetchMarketplaceSettings();
    if (!QTest::qWaitFor([&client]() {
            return !client.marketplaceSettingsLoading() && !client.marketplaceSettings().isEmpty();
        }, 5000)) {
        return false;
    }
    world.statusDelay = 400;
    client.pollMarketplaceInstallation();
    return client.marketplaceInstallationLoading() && !client.marketplaceConnectionNotice().isEmpty()
        && !client.marketplaceSearchResults().isEmpty() && !client.marketplaceInstallTargets().isEmpty();
}

const QStringList kStoreSignals{
    "marketplaceSettingsChanged", "marketplaceSettingsLoadingChanged", "marketplaceSettingsSaved",
    "marketplaceConnectionChanged", "marketplaceSearchChanged", "marketplaceSearchResultsChanged",
    "marketplaceInstallationChanged", "marketplaceInstallationViewChanged",
};

// The names of the store's signals, of the add-on slots' signals and of authTokenChanged, in the
// order they came.
QStringList *recordStoreSignals(ApiClient &client) {
    QStringList *names = recordAddOnSignals(client);
    const auto note = [&client, names](auto signal, const char *name) {
        QObject::connect(&client, signal, &client, [names, name]() { names->append(QString::fromLatin1(name)); });
    };
    note(&ApiClient::marketplaceSettingsChanged, "marketplaceSettingsChanged");
    note(&ApiClient::marketplaceSettingsLoadingChanged, "marketplaceSettingsLoadingChanged");
    note(&ApiClient::marketplaceSettingsSaved, "marketplaceSettingsSaved");
    note(&ApiClient::marketplaceConnectionChanged, "marketplaceConnectionChanged");
    note(&ApiClient::marketplaceSearchChanged, "marketplaceSearchChanged");
    note(&ApiClient::marketplaceSearchResultsChanged, "marketplaceSearchResultsChanged");
    note(&ApiClient::marketplaceInstallationChanged, "marketplaceInstallationChanged");
    note(&ApiClient::marketplaceInstallationViewChanged, "marketplaceInstallationViewChanged");
    return names;
}

QStringList storeSignalsIn(const QStringList &names) {
    QStringList store;
    for (const QString &name : names) {
        if (kStoreSignals.contains(name)) {
            store.append(name);
        }
    }
    return store;
}

// True when every store getter reads empty.
bool everyStoreSlotIsEmpty(const ApiClient &client) {
    return client.marketplaceSettings().isEmpty() && !client.marketplaceSettingsLoading()
        && !client.marketplaceSettingsPolling() && !client.marketplaceConnectionSaving()
        && client.marketplaceConnectionNotice().isEmpty() && client.marketplaceSearch().isEmpty()
        && client.marketplaceSearchResults().isEmpty() && !client.marketplaceSearchLoading()
        && client.marketplaceSearchAvailableCount() == 0 && client.marketplaceInstallTargets().isEmpty()
        && client.marketplaceDirectReference().isEmpty() && !client.marketplaceDirectReferenceLoading()
        && client.marketplaceInstallation().isEmpty() && !client.marketplaceInstallationLoading()
        && client.marketplaceInstallationNotice().isEmpty() && !client.marketplaceInstallationHasOriginalStart()
        && !client.marketplaceInstallationHasOriginalAction() && !client.marketplaceInstallationPolling()
        && client.marketplaceInstallationLastGood().isEmpty() && client.marketplaceInstallationLastGoodAt() == 0;
}

// "LP": an install request is out and it is the app's own check; "L-": a request is out that is
// not; "--": none is out. One entry each time the install's own notice is told.
QStringList *recordInstallViews(ApiClient &client) {
    auto *seen = new QStringList;
    QObject::connect(&client, &ApiClient::marketplaceInstallationViewChanged, &client, [&client, seen]() {
        seen->append(QString(client.marketplaceInstallationLoading() ? "L" : "-")
                     + QString(client.marketplaceInstallationPolling() ? "P" : "-"));
    });
    QObject::connect(&client, &QObject::destroyed, [seen]() { delete seen; });
    return seen;
}
} // namespace

class AuthTransportTests final : public QObject {
    Q_OBJECT

private slots:
    void marketplace_direct_reference_preserves_exact_publication_and_original_retry_without_search_promotion() {
        FakeHttpServer server; QVERIFY(server.start());
        const auto publication=marketplacePublication(); QVERIFY(!publication.isEmpty());
        const auto preview=marketplacePublicationPreview(publication); QJsonObject original,receivedPreview;
        QList<QJsonObject> starts;bool fail=true;
        server.setHandler([&](const HttpRequest &request)->HttpResponse {
            if (request.path=="/api/v1/marketplace/import") {
                receivedPreview=QJsonDocument::fromJson(request.body).object();return {200,QJsonDocument(preview).toJson(),0};
            }
            if (request.path=="/api/v1/marketplace/install/targets") {
                auto page=marketplaceTargetResponse();page.insert("extension_id",preview.value("extension_id"));page.insert("review_available",true);
                return {200,QJsonDocument(page).toJson(),0};
            }
            if (request.path=="/api/v1/marketplace/installations/direct") {
                original=QJsonDocument::fromJson(request.body).object();starts.append(original);
                if (fail) return {503,"{}",0};
                return {200,QJsonDocument(QJsonObject{{"schema_version",1},{"operation_id",kMarketplaceOperationId}}).toJson(),0};
            }
            auto initial=marketplaceOriginalRequest();initial.insert("query_id",original.value("request_id"));
            initial.insert("extension_id",preview.value("extension_id"));initial.insert("release_id",preview.value("release_id"));
            initial.insert("target",original.value("target"));initial.insert("mutation_id",original.value("mutation_id"));
            initial.insert("direct_reference",preview.value("reference_id"));
            auto operation=marketplaceOperationResponse();operation.insert("initial_request",initial);operation.insert("release_id",preview.value("release_id"));
            return {200,QJsonDocument(operation).toJson(),0};
        });
        ApiClient client;client.setBaseUrl(server.baseUrl());client.setAuthToken("owner-token");client.setSessionState(marketplaceOwnerSession().toVariantMap());
        client.previewMarketplaceDirectReference(QString::fromUtf8(QJsonDocument(publication).toJson(QJsonDocument::Compact)));
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceDirectReferenceLoading(),5000);
        QCOMPARE(receivedPreview,publication);QCOMPARE(client.marketplaceDirectReference().value("reference_id"),preview.value("reference_id").toVariant());
        QVERIFY(client.marketplaceSearchResults().isEmpty());client.fetchMarketplaceDirectInstallTargets();
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceInstallationLoading(),5000);
        QCOMPARE(client.marketplaceInstallTargets().value("extension_id"),preview.value("extension_id").toVariant());
        client.startMarketplaceDirectInstallation("Developer","",false);QCOMPARE(starts.size(),0);
        client.startMarketplaceDirectInstallation("Developer","",true);
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceInstallationLoading(),5000);
        QCOMPARE(starts.size(),1);QVERIFY(client.marketplaceInstallationHasOriginalStart());
        client.clearMarketplaceDirectReference();fail=false;client.retryMarketplaceInstallationStart();
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceInstallationLoading(),5000);
        QCOMPARE(starts.size(),2);QCOMPARE(starts[0],starts[1]);QCOMPARE(original.value("publication").toObject(),publication);
        QCOMPARE(original.value("accepted_reference"),preview.value("reference_id"));QCOMPARE(original.value("accept_unqualified"),QJsonValue(true));
        QVERIFY(!original.contains("query_id"));QVERIFY(!original.contains("upload_source"));
        QCOMPARE(client.marketplaceInstallation().value("initial_request").toMap().value("direct_reference"),preview.value("reference_id").toVariant());
        client.retryMarketplaceInstallationStart();QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceInstallationLoading(),5000);
        QCOMPARE(starts.size(),3);QCOMPARE(starts[0],starts[2]);
        QCOMPARE(server.countPath("/api/v1/marketplace/search"),0);QCOMPARE(server.countPath("/api/v1/marketplace/installations"),0);
    }
    void marketplace_direct_preview_rejects_promotion_and_cleared_or_expired_observations() {
        FakeHttpServer server;QVERIFY(server.start());const auto publication=marketplacePublication();QVERIFY(!publication.isEmpty());
        auto preview=marketplacePublicationPreview(publication);int delay=0;
        server.setHandler([&](const HttpRequest &)->HttpResponse{return {200,QJsonDocument(preview).toJson(),delay};});
        ApiClient client;client.setBaseUrl(server.baseUrl());client.setAuthToken("owner-token");client.setSessionState(marketplaceOwnerSession().toVariantMap());
        const auto bytes=QString::fromUtf8(QJsonDocument(publication).toJson(QJsonDocument::Compact));
        preview.insert("discovery_qualified",true);client.previewMarketplaceDirectReference(bytes);
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceDirectReferenceLoading(),5000);QVERIFY(client.marketplaceDirectReference().isEmpty());
        preview=marketplacePublicationPreview(publication);delay=150;client.previewMarketplaceDirectReference(bytes);client.clearMarketplaceDirectReference();
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceDirectReferenceLoading(),5000);QVERIFY(client.marketplaceDirectReference().isEmpty());
        delay=0;preview=marketplacePublicationPreview(publication,1);client.previewMarketplaceDirectReference(bytes);
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceDirectReferenceLoading(),5000);QVERIFY(!client.marketplaceDirectReference().isEmpty());
        QTRY_VERIFY_WITH_TIMEOUT(client.marketplaceDirectReference().isEmpty(),2000);
        const auto before=server.requests().size();client.previewMarketplaceDirectReference(QString(65537,'x'));QCOMPARE(server.requests().size(),before);
    }
    void initTestCase() {
        QVERIFY(m_settingsDirectory.isValid());
        QCoreApplication::setOrganizationName(QStringLiteral("ElixirA13Tests"));
        QCoreApplication::setApplicationName(QStringLiteral("ElixirAuthTransportTests"));
        QSettings::setDefaultFormat(QSettings::IniFormat);
        QSettings::setPath(QSettings::IniFormat, QSettings::UserScope, m_settingsDirectory.path());
    }

    void init() {
        QSettings settings;
        settings.clear();
        settings.sync();
    }

    void marketplace_search_is_authenticated_bounded_and_stable_until_explicit_refresh() {
        FakeHttpServer server; QVERIFY(server.start());
        int reads=0; QJsonObject body; QByteArray authorization;
        server.setHandler([&](const HttpRequest &request)->HttpResponse {
            authorization=request.headers.value("authorization");
            if(request.method=="POST") {
                body=QJsonDocument::fromJson(request.body).object();
                return marketplaceQueryAccepted();
            }
            const QJsonArray cards=++reads==1?QJsonArray{marketplaceCard(0)}
                :reads==2?QJsonArray{marketplaceCard(1),marketplaceCard(0)}:QJsonArray{marketplaceCard(1)};
            return {200,QJsonDocument(marketplaceSearchResponse(cards)).toJson(),20};
        });
        ApiClient client; client.setBaseUrl(server.baseUrl()); client.setAuthToken("owner-token");
        client.startMarketplaceSearch("example",{"movies"});
        client.startMarketplaceSearch("ignored while busy",{});
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceSearchLoading(),5000);
        QCOMPARE(authorization,QByteArray("Bearer owner-token"));
        QCOMPARE(body.value("query").toObject().value("limit").toInt(),20);
        QVERIFY(!body.contains("cursor"));
        QCOMPARE(server.countPath("/api/v1/marketplace/search"),1);
        QCOMPARE(client.marketplaceSearchResults().size(),1);
        client.pollMarketplaceSearch(); client.pollMarketplaceSearch();
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceSearchLoading(),5000);
        QCOMPARE(reads,2);
        QCOMPARE(client.marketplaceSearchAvailableCount(),2);
        QCOMPARE(client.marketplaceSearchResults().size(),2);
        QCOMPARE(client.marketplaceSearchResults()[0].toMap().value("name").toString(),QString("Example 0"));
        QCOMPARE(client.marketplaceSearchResults()[1].toMap().value("name").toString(),QString("Example 1"));
        client.acceptMarketplaceSearchResults();
        QCOMPARE(client.marketplaceSearchResults().size(),2);
        QCOMPARE(client.marketplaceSearchResults()[0].toMap().value("name").toString(),QString("Example 1"));
        client.pollMarketplaceSearch();
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceSearchLoading(),5000);
        QCOMPARE(client.marketplaceSearchResults().size(),1);
        QCOMPARE(client.marketplaceSearchResults()[0].toMap().value("name").toString(),QString("Example 1"));
    }

    void marketplace_search_result_notifications_ignore_progress_but_keep_row_and_clear_changes() {
        FakeHttpServer server; QVERIFY(server.start());
        auto page = marketplaceSearchResponse(QJsonArray{marketplaceCard()});
        server.setHandler([&](const HttpRequest &request)->HttpResponse {
            return request.method == "POST" ? marketplaceQueryAccepted()
                : HttpResponse{200, QJsonDocument(page).toJson(), 0};
        });
        ApiClient client; client.setBaseUrl(server.baseUrl()); client.setAuthToken("owner-token");
        QSignalSpy rows(&client, &ApiClient::marketplaceSearchResultsChanged);
        QSignalSpy status(&client, &ApiClient::marketplaceSearchChanged);
        client.startMarketplaceSearch("example", {});
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceSearchLoading(), 5000);
        QCOMPARE(client.marketplaceSearchResults().size(), 1);
        QCOMPARE(rows.count(), 1);
        rows.clear(); status.clear();
        for (int pass = 0; pass < 3; ++pass) {
            page.insert("phase", pass % 2 ? "ready" : "checking");
            page.insert("pending", pass % 2 ? 0 : 1);
            client.pollMarketplaceSearch();
            QVERIFY(client.marketplaceSearchLoading());
            QCOMPARE(rows.count(), 0); // Loading alone never resets cards.
            QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceSearchLoading(), 5000);
            QCOMPARE(client.marketplaceSearchResults().size(), 1);
            QCOMPARE(rows.count(), 0); // Same checked rows, changed progress.
        }
        QVERIFY(status.count() >= 6);
        client.acceptMarketplaceSearchResults();
        QCOMPARE(rows.count(), 0); // Unchanged explicit refresh is also cheap.
        auto changed = marketplaceCard();
        changed.insert("description", "Updated checked metadata");
        page = marketplaceSearchResponse(QJsonArray{changed});
        client.pollMarketplaceSearch();
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceSearchLoading(), 5000);
        QCOMPARE(rows.count(), 1);
        QCOMPARE(client.marketplaceSearchResults()[0].toMap().value("description").toString(),
                 QString("Updated checked metadata"));
        rows.clear();
        page = marketplaceSearchResponse(QJsonArray{});
        client.pollMarketplaceSearch();
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceSearchLoading(), 5000);
        QVERIFY(client.marketplaceSearchResults().isEmpty());
        QCOMPARE(rows.count(), 1); // Missing/withdrawn rows disappear promptly.
        page = marketplaceSearchResponse(QJsonArray{marketplaceCard()});
        client.pollMarketplaceSearch();
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceSearchLoading(), 5000);
        rows.clear();
        client.clearMarketplaceSearch();
        QVERIFY(client.marketplaceSearchResults().isEmpty());
        QCOMPARE(rows.count(), 1);
    }

    void marketplace_peer_discovery_progress_is_nonfinal_and_accepts_legacy_responses() {
        FakeHttpServer server; QVERIFY(server.start());
        auto page=marketplaceSearchResponse(QJsonArray{});
        page.insert("phase","checking"); page.insert("searching_peers",true);
        page.insert("local_page_complete",true);
        server.setHandler([&](const HttpRequest &request)->HttpResponse {
            return request.method=="POST"?marketplaceQueryAccepted():HttpResponse{200,QJsonDocument(page).toJson(),0};
        });
        ApiClient client; client.setBaseUrl(server.baseUrl()); client.setAuthToken("owner-token");
        client.startMarketplaceSearch("example",{});
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceSearchLoading(),5000);
        QCOMPARE(client.marketplaceSearch().value("phase").toString(),QString("checking"));
        QCOMPARE(client.marketplaceSearch().value("searching_peers").toBool(),true);
        QCOMPARE(client.marketplaceSearch().value("local_page_complete").toBool(),true);
        QCOMPARE(client.marketplaceSearch().value("network_complete").toBool(),false);
        QVERIFY(client.marketplaceSearchResults().isEmpty());
        page.insert("phase","ready"); page.insert("searching_peers",false);
        client.pollMarketplaceSearch();
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceSearchLoading(),5000);
        QCOMPARE(client.marketplaceSearch().value("phase").toString(),QString("ready"));
        QCOMPARE(client.marketplaceSearch().value("searching_peers").toBool(),false);
        // Existing servers need not send this presentation-only field.
        page.remove("searching_peers"); page.remove("local_page_complete"); client.pollMarketplaceSearch();
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceSearchLoading(),5000);
        QCOMPARE(client.marketplaceSearch().value("phase").toString(),QString("ready"));
    }

    void marketplace_catalog_preparation_is_independent_of_fresh_first_page_cards() {
        FakeHttpServer server; QVERIFY(server.start());
        QJsonObject requestBody; int reads=0;
        server.setHandler([&](const HttpRequest &request)->HttpResponse {
            if(request.method=="POST") { requestBody=QJsonDocument::fromJson(request.body).object(); return marketplaceQueryAccepted(); }
            const bool complete=++reads>2;
            auto page=marketplaceSearchResponse(QJsonArray{marketplaceCard()});
            page.insert("query",QJsonObject{{"text",""},{"tags",QJsonArray{}},{"limit",20}});
            page.insert("phase","ready");
            page.insert("preparation",QJsonObject{{"schema_version",1},{"phase",complete?"complete":"waiting"},
                {"scope","current_local_catalog"},{"examined",43},{"available",40},{"omitted",3},{"pages",3},
                {"received",60},{"local_pass_complete",complete},{"network_complete",false},{"metadata_only",true}});
            return {200,QJsonDocument(page).toJson(),0};
        });
        ApiClient client; client.setBaseUrl(server.baseUrl()); client.setAuthToken("owner-token");
        client.startMarketplaceSearch("",{},"",true);
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceSearchLoading(),5000);
        QCOMPARE(requestBody.value("prepare_catalog"),QJsonValue(true));
        QCOMPARE(client.marketplaceSearchResults().size(),1);
        QCOMPARE(client.marketplaceSearch().value("preparation").toMap().value("phase").toString(),QString("waiting"));
        client.pollMarketplaceSearch(); QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceSearchLoading(),5000);
        QCOMPARE(client.marketplaceSearchResults().size(),1);
        QCOMPARE(client.marketplaceSearch().value("preparation").toMap().value("examined").toInt(),43);
        QCOMPARE(client.marketplaceSearch().value("phase").toString(),QString("ready"));
        QCOMPARE(client.marketplaceSearch().value("preparation").toMap().value("local_pass_complete").toBool(),false);
        client.pollMarketplaceSearch(); QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceSearchLoading(),5000);
        QCOMPARE(client.marketplaceSearchResults().size(),1);
        QCOMPARE(client.marketplaceSearch().value("preparation").toMap().value("local_pass_complete").toBool(),true);
        client.startMarketplaceSearch("mixed",{},"",true);
        QCOMPARE(client.marketplaceSearch().value("phase").toString(),QString("unavailable"));
        QCOMPARE(server.countPath("/api/v1/marketplace/search"),1);
    }

    void marketplace_background_preparation_failure_does_not_erase_checked_cards() {
        FakeHttpServer server; QVERIFY(server.start());
        QString phase="limited";
        server.setHandler([&](const HttpRequest &request)->HttpResponse {
            if(request.method=="POST") return marketplaceQueryAccepted();
            auto page=marketplaceSearchResponse(QJsonArray{marketplaceCard()});
            page.insert("preparation",QJsonObject{{"schema_version",1},{"phase",phase},
                {"scope","current_local_catalog"},{"examined",0},{"available",0},{"omitted",0},{"pages",0},
                {"received",0},{"local_pass_complete",false},{"network_complete",false},{"metadata_only",true}});
            return {200,QJsonDocument(page).toJson(),0};
        });
        ApiClient client; client.setBaseUrl(server.baseUrl()); client.setAuthToken("owner-token");
        for(const auto &state:QStringList{"limited","unavailable","discovering","checking","waiting"}) {
            phase=state;
            client.startMarketplaceSearch("",{},"",true);
            QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceSearchLoading(),5000);
            QCOMPARE(client.marketplaceSearch().value("phase").toString(),QString("ready"));
            QCOMPARE(client.marketplaceSearchResults().size(),1);
            QCOMPARE(client.marketplaceSearch().value("preparation").toMap().value("local_pass_complete").toBool(),false);
        }
    }

    void marketplace_catalog_preparation_rejects_missing_forged_or_oversized_progress() {
        FakeHttpServer server; QVERIFY(server.start());
        auto reply=marketplaceSearchResponse();
        server.setHandler([&](const HttpRequest &request)->HttpResponse {
            if(request.method=="POST") return marketplaceQueryAccepted();
            return {200,QJsonDocument(reply).toJson(),0};
        });
        ApiClient client; client.setBaseUrl(server.baseUrl()); client.setAuthToken("owner-token");
        QJsonObject valid{{"schema_version",1},{"phase","complete"},{"scope","current_local_catalog"},
            {"examined",43},{"available",40},{"omitted",3},{"pages",3},{"local_pass_complete",true},
            {"received",60},{"network_complete",false},{"metadata_only",true}};
        QList<QJsonObject> cases{QJsonObject{}};
        for(const auto &change:QList<QPair<QString,QJsonValue>>{{"network_complete",true},{"examined",10001},
            {"pages",513},{"received",10241},{"available",41},{"local_pass_complete",false},{"phase","waiting"},{"scope","entire_network"}}) {
            auto invalid=valid; invalid.insert(change.first,change.second); cases.append(invalid);
        }
        for(const auto &progress:cases) {
            reply=marketplaceSearchResponse();
            if(!progress.isEmpty()) reply.insert("preparation",progress);
            client.startMarketplaceSearch("",{},"",true);
            QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceSearchLoading(),5000);
            QCOMPARE(client.marketplaceSearch().value("phase").toString(),QString("unavailable"));
            QVERIFY(client.marketplaceSearchResults().isEmpty());
        }
    }

    void marketplace_search_old_context_and_cleared_queries_cannot_restore_results() {
        FakeHttpServer server; QVERIFY(server.start());
        server.setHandler([](const HttpRequest &request)->HttpResponse {
            if(request.method=="POST") return marketplaceQueryAccepted();
            return {200,QJsonDocument(marketplaceSearchResponse()).toJson(),150};
        });
        ApiClient client;client.setBaseUrl(server.baseUrl());client.setAuthToken("owner-token");
        const auto path="/api/v1/marketplace/search/"+kMarketplaceQueryId;
        client.startMarketplaceSearch("example",{});
        QTRY_COMPARE_WITH_TIMEOUT(server.countPath(path.toUtf8()),1,5000);
        client.setSessionState(QVariantMap{{"session_id",kSessionId},{"home_id",kHomeId},{"active_profile_id",kProfileId}});
        QTest::qWait(200);
        QVERIFY(client.marketplaceSearchResults().isEmpty());
        QVERIFY(client.marketplaceSearch().isEmpty());
        QVERIFY(!client.marketplaceSearchLoading());
        client.startMarketplaceSearch("example",{});
        QTRY_COMPARE_WITH_TIMEOUT(server.countPath(path.toUtf8()),2,5000);
        client.clearMarketplaceSearch();
        QTest::qWait(200);
        QVERIFY(client.marketplaceSearchResults().isEmpty());
        QVERIFY(client.marketplaceSearch().isEmpty());
    }

    void marketplace_search_expiry_hides_cards_without_polling_and_counts_network_latency() {
        FakeHttpServer server;QVERIFY(server.start());
        int delay=0;
        server.setHandler([&](const HttpRequest &request)->HttpResponse {
            if(request.method=="POST")return marketplaceQueryAccepted();
            return {200,QJsonDocument(marketplaceSearchResponse(QJsonArray{marketplaceCard()},1)).toJson(),delay};
        });
        ApiClient client;client.setBaseUrl(server.baseUrl());client.setAuthToken("owner-token");
        QSignalSpy rows(&client, &ApiClient::marketplaceSearchResultsChanged);
        client.startMarketplaceSearch("example",{});
        QTRY_COMPARE_WITH_TIMEOUT(client.marketplaceSearchResults().size(),1,5000);
        const auto populatedSignals = rows.count();
        QTRY_VERIFY_WITH_TIMEOUT(client.marketplaceSearchResults().isEmpty(),2000);
        // The getter expires immediately; the queued Qt timer notification
        // arrives on the next event-loop turn, not necessarily the same one.
        QTRY_VERIFY_WITH_TIMEOUT(rows.count() > populatedSignals, 500);
        QCOMPARE(client.marketplaceSearchAvailableCount(),0);
        QCOMPARE(client.marketplaceSearch().value("phase").toString(),QString("stale"));
        QCOMPARE(server.requests().size(),2);
        delay=1100;
        client.startMarketplaceSearch("example",{});
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceSearchLoading(),5000);
        QVERIFY(client.marketplaceSearchResults().isEmpty());
        QCOMPARE(client.marketplaceSearch().value("phase").toString(),QString("stale"));
    }

    void marketplace_search_rejects_bad_scores_schema_filters_and_oversized_transport() {
        FakeHttpServer server;QVERIFY(server.start());
        QJsonObject page=marketplaceSearchResponse();
        server.setHandler([&](const HttpRequest &request)->HttpResponse {
            return request.method=="POST"?marketplaceQueryAccepted():HttpResponse{200,QJsonDocument(page).toJson(),0};
        });
        QList<QJsonObject> cases;
        const auto badCard=[&](const char *field,const QJsonValue &value) {
            auto card=marketplaceCard();card.insert(field,value);
            cases.append(marketplaceSearchResponse(QJsonArray{card}));
        };
        for(const auto &field:{"weighted_score","verified_supporters"}) {
            auto support=marketplaceCard().value("support").toObject();support.insert(field,999999);
            badCard("support",support);
        }
        auto support=marketplaceCard().value("support").toObject();support.insert("is_global_total",true);badCard("support",support);
        support.insert("is_global_total",false);support.insert("capped",true);badCard("support",support);
        badCard("metadata_only",false);badCard("name",QString());
        badCard("media_tags",QJsonArray{"movies","live"});
        cases.append(marketplaceSearchResponse(QJsonArray{marketplaceCard(),marketplaceCard()}));
        for(const auto &entry:QList<QPair<QString,QJsonValue>>{{"schema_version",1.5},{"query_id",kSessionId},
            {"valid_for_seconds",301},{"next_cursor",QString(129,'x')},{"network_complete",true},
            {"padding",QString(256*1024,'x')},{"searching_peers",1},{"searching_peers",true},
            {"local_page_complete",1},{"local_page_complete",QStringLiteral("true")}}) {
            auto invalid=marketplaceSearchResponse();invalid.insert(entry.first,entry.second);cases.append(invalid);
        }
        ApiClient client;client.setBaseUrl(server.baseUrl());client.setAuthToken("owner-token");
        for(const auto &invalid:cases) {
            page=invalid;client.startMarketplaceSearch("example",{});
            QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceSearchLoading(),5000);
            QCOMPARE(client.marketplaceSearch().value("phase").toString(),QString("unavailable"));
            QVERIFY(client.marketplaceSearchResults().isEmpty());
        }
        const auto before=server.requests().size();
        client.startMarketplaceSearch("example",{"live","movies"});
        client.startMarketplaceSearch(QString(257,'x'),{});
        client.startMarketplaceSearch("example",{},"bad/cursor");
        QCOMPARE(server.requests().size(),before);
        auto connector=marketplaceCard();connector.insert("media_tags",QJsonArray{});
        page=marketplaceSearchResponse(QJsonArray{connector});client.startMarketplaceSearch("example",{});
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceSearchLoading(),5000);
        QCOMPARE(client.marketplaceSearchResults().size(),1);
    }

    void marketplace_current_card_target_reads_do_not_wait_for_status_poll_but_disappear_on_withdrawal() {
        FakeHttpServer server; QVERIFY(server.start());
        bool refreshing=false;
        server.setHandler([&](const HttpRequest &request)->HttpResponse {
            if(request.path=="/api/v1/marketplace/search") return marketplaceQueryAccepted();
            if(request.path.startsWith("/api/v1/marketplace/search/"))
                return {200,QJsonDocument(marketplaceSearchResponse(refreshing?QJsonArray{}:QJsonArray{marketplaceCard()})).toJson(),refreshing?200:0};
            if(request.path=="/api/v1/marketplace/install/targets")
                return {200,QJsonDocument(marketplaceTargetResponse()).toJson(),0};
            return {400,"{}",0};
        });
        ApiClient client; client.setBaseUrl(server.baseUrl()); client.setAuthToken("owner-token");
        client.startMarketplaceSearch("example",{"movies"});
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceSearchLoading(),5000);
        QCOMPARE(client.marketplaceSearchResults().size(),1);
        refreshing=true;
        client.pollMarketplaceSearch();
        QVERIFY(client.marketplaceSearchLoading());
        client.fetchMarketplaceInstallTargets(marketplaceCard().value("extension_id").toString());
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceInstallationLoading(),1000);
        QVERIFY(client.marketplaceSearchLoading());
        QVERIFY(!client.marketplaceInstallTargets().isEmpty());
        QCOMPARE(server.countPath("/api/v1/marketplace/install/targets"),1);
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceSearchLoading(),5000);
        QVERIFY(client.marketplaceSearchResults().isEmpty());
        QVERIFY(client.marketplaceInstallTargets().isEmpty());
        QCOMPARE(server.countPath("/api/v1/marketplace/installations"),0);
    }

    void marketplace_target_reads_use_checked_cards_and_reject_changed_or_unbounded_control_snapshots() {
        FakeHttpServer server; QVERIFY(server.start());
        auto page = marketplaceTargetResponse();
        bool listed=true;
        QJsonObject requestBody; QByteArray authorization;
        server.setHandler([&](const HttpRequest &request)->HttpResponse {
            if (request.path == "/api/v1/marketplace/search") return marketplaceQueryAccepted();
            if (request.path.startsWith("/api/v1/marketplace/search/"))
                return {200,QJsonDocument(marketplaceSearchResponse(listed?QJsonArray{marketplaceCard()}:QJsonArray{})).toJson(),0};
            requestBody=QJsonDocument::fromJson(request.body).object();
            authorization=request.headers.value("authorization");
            return {200,QJsonDocument(page).toJson(),20};
        });
        ApiClient client; client.setBaseUrl(server.baseUrl()); client.setAuthToken("owner-token");
        const auto extension=marketplaceCard().value("extension_id").toString();
        client.fetchMarketplaceInstallTargets(extension);
        QCOMPARE(server.requests().size(),0);
        client.startMarketplaceSearch("example",{"movies"});
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceSearchLoading(),5000);
        client.fetchMarketplaceInstallTargets(extension); client.fetchMarketplaceInstallTargets(extension);
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceInstallationLoading(),5000);
        QCOMPARE(server.countPath("/api/v1/marketplace/install/targets"),1);
        QCOMPARE(authorization,QByteArray("Bearer owner-token"));
        QCOMPARE(requestBody,QJsonObject({{"schema_version",1},{"extension_id",extension}}));
        QCOMPARE(client.marketplaceInstallTargets().value("new_instance").toMap().value("expected_revision").toInt(),0);
        QCOMPARE(client.marketplaceInstallTargets().value("installation_ready").toBool(),false);
        // Existing, pending and paginated choices remain DATA; the client
        // echoes their observed cursor, never inventing a newer revision.
        page.insert("new_instance",QJsonObject{{"expected_revision",0},{"controls",QJsonObject{{"kind","new_instance"},{"extension_revision",7}}}});
        QJsonArray rows;
        for(int n=0;n<20;++n) {
            const auto id=QString("80000000-0000-4000-8000-%1").arg(n+1,12,16,QChar('0'));
            rows.append(QJsonObject{{"instance_id",id},{"name",QString("Target %1").arg(n)},
                {"enabled",false},{"expected_revision",2},{"pending",n==0},
                {"controls",n==0?QJsonValue(QJsonValue::Null):QJsonValue(QJsonObject{{"kind","existing"},{"extension_revision",7},{"instance_revision",9}})}});
        }
        const QJsonObject observedCursor{{"instance_id",rows.last().toObject().value("instance_id")},{"extension_revision",7}};
        page.insert("instances",rows); page.insert("next_cursor",observedCursor);
        client.fetchMarketplaceInstallTargets(extension);
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceInstallationLoading(),5000);
        QCOMPARE(client.marketplaceInstallTargets().value("instances").toList().size(),20);
        QCOMPARE(client.marketplaceInstallTargets().value("next_cursor").toMap(),observedCursor.toVariantMap());
        page.insert("instances",QJsonArray{rows.last()}); page.insert("next_cursor",QJsonValue::Null);
        client.fetchMarketplaceInstallTargets(extension,observedCursor.toVariantMap());
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceInstallationLoading(),5000);
        QCOMPARE(client.marketplaceInstallTargets().value("instances").toList().size(),1);
        QCOMPARE(requestBody.value("after").toObject(),observedCursor);
        for (const auto &fault : {QString("schema"),QString("unknown"),QString("control"),QString("revision"),QString("cursor"),QString("count"),QString("review_type"),QString("legacy_ready")}) {
            page=marketplaceTargetResponse();
            if(fault=="schema") page.insert("schema_version",2);
            if(fault=="unknown") page.insert("native_owner",true);
            if(fault=="control") page.insert("new_instance",QJsonObject{{"expected_revision",0},{"controls",QJsonObject{{"kind","absent"},{"revision",1}}}});
            if(fault=="revision") page.insert("new_instance",QJsonObject{{"expected_revision",1},{"controls",QJsonObject{{"kind","absent"}}}});
            if(fault=="cursor") page.insert("next_cursor",QJsonObject{{"instance_id",kMarketplaceOperationId},{"extension_revision",1}});
            if(fault=="count") { QJsonArray entries; for(int n=0;n<21;++n) entries.append(QJsonObject{}); page.insert("instances",entries); }
            if(fault=="review_type") page.insert("review_available","true");
            if(fault=="legacy_ready") page.insert("installation_ready",true);
            client.fetchMarketplaceInstallTargets(extension);
            QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceInstallationLoading(),5000);
            QVERIFY2(client.marketplaceInstallTargets().isEmpty(),qPrintable(fault));
            QVERIFY(!client.marketplaceInstallationNotice().isEmpty());
        }
        page=marketplaceTargetResponse(); client.fetchMarketplaceInstallTargets(extension);
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceInstallationLoading(),5000);
        listed=false; client.pollMarketplaceSearch();
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceSearchLoading(),5000);
        QVERIFY(client.marketplaceInstallTargets().isEmpty());
        client.clearMarketplaceSearch(); QVERIFY(client.marketplaceInstallTargets().isEmpty());
    }

    void marketplace_current_operation_reads_are_versioned_offline_capable_and_retain_only_the_original_id_after_errors() {
        FakeHttpServer server; QVERIFY(server.start());
        auto operation=marketplaceOperationResponse();
        QJsonValue current=operation; bool fail=false; QByteArray authorization;
        server.setHandler([&](const HttpRequest &request)->HttpResponse {
            authorization=request.headers.value("authorization");
            if(fail) return {503,"{}",0};
            if(request.path.endsWith("/current")) return {200,QJsonDocument(QJsonObject{{"schema_version",1},{"operation",current}}).toJson(),20};
            return {200,QJsonDocument(operation).toJson(),20};
        });
        ApiClient client; client.setBaseUrl(server.baseUrl()); client.setAuthToken("owner-token");
        client.fetchCurrentMarketplaceInstallation(); client.fetchCurrentMarketplaceInstallation();
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceInstallationLoading(),5000);
        QCOMPARE(server.countPath("/api/v1/marketplace/installations/current"),1);
        QCOMPARE(client.marketplaceInstallation().value("operation_id").toString(),kMarketplaceOperationId);
        QCOMPARE(authorization,QByteArray("Bearer owner-token"));
        client.clearMarketplaceSearch(); QVERIFY(!client.marketplaceInstallation().isEmpty());
        fail=true; client.pollMarketplaceInstallation();
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceInstallationLoading(),5000);
        QVERIFY(client.marketplaceInstallation().isEmpty());
        fail=false; client.pollMarketplaceInstallation();
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceInstallationLoading(),5000);
        QCOMPARE(client.marketplaceInstallation().value("operation_id").toString(),kMarketplaceOperationId);
        QCOMPARE(server.countPath(("/api/v1/marketplace/installations/"+kMarketplaceOperationId).toUtf8()),2);
        operation.insert("available_actions",QJsonArray{"activate","activate"}); client.pollMarketplaceInstallation();
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceInstallationLoading(),5000);
        QVERIFY(client.marketplaceInstallation().isEmpty());
        current=QJsonValue::Null; client.fetchCurrentMarketplaceInstallation();
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceInstallationLoading(),5000);
        const auto before=server.requests().size(); client.pollMarketplaceInstallation();
        QCOMPARE(server.requests().size(),before);
        for(const auto &request:server.requests()) QCOMPARE(request.method,QByteArray("GET"));
    }

    void marketplace_owner_reads_reject_late_context_responses_expired_cards_and_oversized_transport() {
        FakeHttpServer server; QVERIFY(server.start());
        bool huge=false; int delay=150;
        server.setHandler([&](const HttpRequest &request)->HttpResponse {
            if(huge) return {200,QByteArray(128*1024+1,'x'),0};
            if(request.path=="/api/v1/marketplace/search") return marketplaceQueryAccepted();
            if(request.path.startsWith("/api/v1/marketplace/search/")) return {200,QJsonDocument(marketplaceSearchResponse(QJsonArray{marketplaceCard()},1)).toJson(),0};
            if(request.path=="/api/v1/marketplace/install/targets") return {200,QJsonDocument(marketplaceTargetResponse()).toJson(),1200};
            return {200,QJsonDocument(QJsonObject{{"schema_version",1},{"operation",marketplaceOperationResponse()}}).toJson(),delay};
        });
        ApiClient client; client.setBaseUrl(server.baseUrl()); client.setAuthToken("owner-token");
        client.fetchCurrentMarketplaceInstallation(); client.clearMarketplaceInstallation();
        QTest::qWait(200); QVERIFY(client.marketplaceInstallation().isEmpty());
        delay=0; client.fetchCurrentMarketplaceInstallation();
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceInstallationLoading(),5000);
        QVERIFY(!client.marketplaceInstallation().isEmpty());
        huge=true; client.pollMarketplaceInstallation();
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceInstallationLoading(),5000);
        QVERIFY(client.marketplaceInstallation().isEmpty());
        huge=false; client.startMarketplaceSearch("example",{"movies"});
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceSearchLoading(),5000);
        client.fetchMarketplaceInstallTargets(marketplaceCard().value("extension_id").toString());
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceInstallationLoading(),5000);
        QVERIFY(client.marketplaceInstallTargets().isEmpty());
        client.fetchCurrentMarketplaceInstallation();
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceInstallationLoading(),5000);
        QVERIFY(!client.marketplaceInstallation().isEmpty());
        client.setBaseUrl("http://127.0.0.1:1");
        QVERIFY(client.marketplaceInstallation().isEmpty());
    }

    void marketplace_reviews_reject_unsupported_access_and_resource_shapes_before_actions() {
        FakeHttpServer server; QVERIFY(server.start());
        auto valid=marketplaceOperationResponse(); marketplaceReview(valid);
        marketplacePhase(valid,"awaiting_approval",QJsonArray{"approve","cancel"});
        auto response=valid;
        server.setHandler([&](const HttpRequest &request)->HttpResponse {
            if(request.method!="GET") return {503,"{}",0};
            return {200,QJsonDocument(QJsonObject{{"schema_version",1},{"operation",response}}).toJson(),0};
        });
        ApiClient client; client.setBaseUrl(server.baseUrl()); client.setAuthToken("owner-token");
        client.setSessionState(marketplaceOwnerSession().toVariantMap());
        client.fetchCurrentMarketplaceInstallation();
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceInstallationLoading(),5000);
        QVERIFY(!client.marketplaceInstallation().isEmpty());
        QList<QJsonObject> invalid;
        const auto review=valid.value("review").toObject(), scope=review.value("scope").toObject();
        const auto badScope=[&](const QString &field,const QJsonValue &value) {
            auto changed=scope; changed.insert(field,value); auto badReview=review; badReview.insert("scope",changed);
            auto bad=valid; bad.insert("review",badReview); invalid.append(bad);
        };
        badScope("policy_version",2); badScope("unexpected",true);
        badScope("extension_id","elx:"+QString(52,'b')+"/foreign");
        badScope("runtime_profile","source-js-v2"); badScope("runtime_profile","declarative-v1");
        badScope("authority_contract","unverified");
        badScope("permissions",QJsonArray{"unreviewed.permission"});
        badScope("permissions",QJsonArray{"network.egress","network.egress"});
        badScope("permissions",QJsonArray{"runtime.manage_containers","network.egress"});
        badScope("secret_keys","api_key"); badScope("secret_keys",QJsonArray{"bad/key"});
        badScope("secret_keys",QJsonArray{"api_key","api_key"});
        QJsonArray tooMany; for(int i=0;i<65;i++) tooMany.append("key"+QString::number(i));
        badScope("secret_keys",tooMany); badScope("runtime",QJsonValue::Null);
        const auto resource=scope.value("runtime").toObject();
        const auto badResource=[&](const QString &field,const QJsonValue &value) {
            auto changed=resource; changed.insert(field,value); badScope("runtime",changed);
        };
        badResource("memory_bytes",4097.0*1024*1024); badResource("memory_bytes",128*1024*1024+0.5);
        badResource("cpu_millicores",8001); badResource("pids",513); badResource("state_bytes",17*1024*1024);
        badResource("unexpected",true); badResource("temporary_mounts",QJsonArray{});
        badResource("temporary_mounts",QJsonArray{QJsonObject{{"path","/data"},{"bytes",8*1024*1024}}});
        badResource("temporary_mounts",QJsonArray{QJsonObject{{"path","/tmp"},{"bytes",128*1024*1024}}});
        auto extra=review; extra.insert("credentials",QJsonObject{});
        auto bad=valid; bad.insert("review",extra); invalid.append(bad);
        for(const auto &candidate:invalid) {
            response=candidate; client.fetchCurrentMarketplaceInstallation();
            QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceInstallationLoading(),5000);
            QVERIFY(client.marketplaceInstallation().isEmpty());
            client.approveMarketplaceInstallation(false); client.submitMarketplaceInstallationSetup({});
        }
        for(const auto &request:server.requests()) QCOMPARE(request.method,QByteArray("GET"));
        response=valid; client.fetchCurrentMarketplaceInstallation();
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceInstallationLoading(),5000);
        QVERIFY(!client.marketplaceInstallation().isEmpty());
    }

    void marketplace_reviews_accept_a_container_stack_and_reject_unsupported_stack_shapes() {
        // The server adds `stack` to a stack extension's review (Arr Stack).
        FakeHttpServer server; QVERIFY(server.start());
        auto valid=marketplaceOperationResponse(); marketplaceReview(valid);
        marketplacePhase(valid,"awaiting_approval",QJsonArray{"approve","cancel"});
        const auto container=[](const QString &member,const QString &name,const QString &image,
                                const QJsonArray &folders,const QJsonValue &port) {
            return QJsonObject{{"member",member},{"name",name},{"image",image},{"folders",folders},{"web_port",port}};
        };
        const QString digest="@sha256:"+QString(64,'f');
        const QJsonArray stack{
            container("sonarr","Sonarr","lscr.io/linuxserver/sonarr"+digest,QJsonArray{"{downloads}:/downloads","{media}/tv:/tv"},8989),
            container("radarr","Radarr","lscr.io/linuxserver/radarr"+digest,QJsonArray{"{downloads}:/downloads","{media}/movies:/movies"},7878),
            container("prowlarr","Prowlarr","lscr.io/linuxserver/prowlarr"+digest,QJsonArray{},QJsonValue::Null)};
        const auto withStack=[&](const QJsonValue &value) {
            auto review=valid.value("review").toObject(); review.insert("stack",value);
            auto operation=valid; operation.insert("review",review); return operation;
        };
        auto response=withStack(stack);
        server.setHandler([&](const HttpRequest &request)->HttpResponse {
            if(request.method!="GET") return {503,"{}",0};
            return {200,QJsonDocument(QJsonObject{{"schema_version",1},{"operation",response}}).toJson(),0};
        });
        ApiClient client; client.setBaseUrl(server.baseUrl()); client.setAuthToken("owner-token");
        client.setSessionState(marketplaceOwnerSession().toVariantMap());
        client.fetchCurrentMarketplaceInstallation();
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceInstallationLoading(),5000);
        const auto accepted=client.marketplaceInstallation();
        QCOMPARE(accepted.value("review").toMap().value("stack").toList().size(),3);
        QCOMPARE(accepted.value("review").toMap().value("stack").toList().first().toMap().value("member").toString(),QString("sonarr"));
        QList<QJsonObject> invalid;
        const auto badContainer=[&](const QString &field,const QJsonValue &value) {
            auto first=stack.first().toObject(); first.insert(field,value);
            auto changed=stack; changed.replace(0,first); invalid.append(withStack(changed));
        };
        invalid.append(withStack(QJsonArray{})); invalid.append(withStack(QJsonObject{}));
        QJsonArray nine; for(int i=0;i<9;i++) nine.append(container("m"+QString::number(i),"M","lscr.io/a/b"+digest,QJsonArray{},QJsonValue::Null));
        invalid.append(withStack(nine));
        invalid.append(withStack(QJsonArray{stack.first(),stack.first()}));
        badContainer("member","Sonarr"); badContainer("member","a--b"); badContainer("member",QString(33,'a'));
        badContainer("name",""); badContainer("name","bad\nname"); badContainer("unexpected",true);
        badContainer("image","lscr.io/linuxserver/sonarr:latest"); badContainer("image","evil.example/sonarr"+digest);
        badContainer("image","lscr.io/linuxserver/sonarr@sha256:"+QString(64,'F'));
        badContainer("folders",QJsonArray{"/srv/media:/tv"}); badContainer("folders",QJsonArray{"{downloads}:/config"});
        badContainer("folders",QJsonArray{"{media}/../x:/tv"}); badContainer("folders","{downloads}:/downloads");
        badContainer("web_port",65536); badContainer("web_port",-1); badContainer("web_port","8989");
        auto declarative=withStack(stack); auto review=declarative.value("review").toObject();
        auto scope=review.value("scope").toObject(); scope.insert("runtime_profile","reproducible-v1");
        review.insert("scope",scope); declarative.insert("review",review); invalid.append(declarative);
        for(const auto &candidate:invalid) {
            response=candidate; client.fetchCurrentMarketplaceInstallation();
            QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceInstallationLoading(),5000);
            QVERIFY(client.marketplaceInstallation().isEmpty());
        }
        for(const auto &request:server.requests()) QCOMPARE(request.method,QByteArray("GET"));
        response=valid; client.fetchCurrentMarketplaceInstallation();
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceInstallationLoading(),5000);
        QVERIFY(!client.marketplaceInstallation().isEmpty());
    }

    void marketplace_install_lifecycle_builds_only_observed_inputs_and_does_not_cache_setup_values() {
        // HTTP transport/schema fixture only, NOT native/permission authority.
        FakeHttpServer server; QVERIFY(server.start());
        auto page=marketplaceTargetResponse(); auto operation=marketplaceOperationResponse();
        QJsonObject start,approval,setup,activation; QJsonArray requests;
        server.setHandler([&](const HttpRequest &request)->HttpResponse {
            if(request.path=="/api/v1/marketplace/search") return marketplaceQueryAccepted();
            if(request.path.startsWith("/api/v1/marketplace/search/")) return {200,QJsonDocument(marketplaceSearchResponse()).toJson(),0};
            if(request.path=="/api/v1/marketplace/install/targets") return {200,QJsonDocument(page).toJson(),0};
            if(request.path=="/api/v1/marketplace/installations") {
                start=QJsonDocument::fromJson(request.body).object(); operation.insert("initial_request",start);
                marketplaceReview(operation); marketplacePhase(operation,"awaiting_approval",QJsonArray{"approve","cancel"});
                return {200,QJsonDocument(QJsonObject{{"schema_version",1},{"operation_id",kMarketplaceOperationId}}).toJson(),20};
            }
            if(request.method=="POST") {
                const auto action=QJsonDocument::fromJson(request.body).object().value("request").toObject();
                requests.append(action); const auto kind=action.value("action").toString();
                if(kind=="approve") { approval=action; marketplacePhase(operation,"awaiting_setup",QJsonArray{"setup","cancel"}); }
                if(kind=="setup") { setup=action; marketplacePhase(operation,"awaiting_commit",QJsonArray{"activate","cancel"}); }
                if(kind=="activate") { activation=action; operation.insert("activation_request_id",action.value("mutation_id")); marketplacePhase(operation,"activated",QJsonArray{}); }
                const QJsonObject receipt{{"request_id",action.value("mutation_id")},{"kind",kind},{"status","acknowledged"}};
                operation.insert("latest_action",receipt);
                return {200,QJsonDocument(QJsonObject{{"schema_version",1},{"operation_id",kMarketplaceOperationId},{"receipt",receipt}}).toJson(),20};
            }
            if(request.path.endsWith("/current")) return {200,QJsonDocument(QJsonObject{{"schema_version",1},{"operation",operation}}).toJson(),0};
            return {200,QJsonDocument(operation).toJson(),0};
        });
        ApiClient client; client.setBaseUrl(server.baseUrl()); client.setAuthToken("owner-token");
        client.setSessionState(marketplaceOwnerSession().toVariantMap());
        QCOMPARE(client.homeRole(),QString("owner")); QCOMPARE(client.activeProfileType(),QString("account"));
        const auto card=marketplaceCard(); const auto extension=card.value("extension_id").toString(), release=card.value("release_id").toString();
        client.startMarketplaceSearch("example",{"movies"});
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceSearchLoading(),5000);
        client.fetchMarketplaceInstallTargets(extension);
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceInstallationLoading(),5000);
        client.startMarketplaceInstallation(extension,release,"A");
        QCOMPARE(server.countPath("/api/v1/marketplace/installations"),0);
        page.remove("review_available"); client.fetchMarketplaceInstallTargets(extension);
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceInstallationLoading(),5000);
        QVERIFY(!client.marketplaceInstallTargets().isEmpty());
        client.startMarketplaceInstallation(extension,release,"Legacy read-only server");
        QCOMPARE(server.countPath("/api/v1/marketplace/installations"),0);
        page.insert("review_available",true); client.fetchMarketplaceInstallTargets(extension);
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceInstallationLoading(),5000);
        client.startMarketplaceInstallation(extension,release,QString(129,'x'));
        QCOMPARE(server.countPath("/api/v1/marketplace/installations"),0);
        client.startMarketplaceInstallation(extension,release,"Exact target");
        client.startMarketplaceInstallation(extension,release,"Do not queue another");
        // The server can accept the selected query before its browse receipt
        // expires. Removing the browse state while awaiting the response must
        // not replace or invalidate the original installation request.
        client.clearMarketplaceSearch();
        QVERIFY(client.marketplaceSearch().isEmpty());
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceInstallationLoading(),5000);
        QCOMPARE(server.countPath("/api/v1/marketplace/installations"),1);
        QCOMPARE(start.value("query_id").toString(),kMarketplaceQueryId);
        QCOMPARE(start.value("target").toObject().value("name").toString(),QString("Exact target"));
        QCOMPARE(start.value("expected_revision").toInt(),0);
        QCOMPARE(start.value("controls").toObject(),QJsonObject({{"kind","absent"}}));
        QVERIFY(!start.contains("review_available"));
        QVERIFY(!start.contains("installation_ready"));
        QCOMPARE(client.marketplaceInstallation().value("initial_request").toMap(),start.toVariantMap());
        client.approveMarketplaceInstallation(false);
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceInstallationLoading(),5000);
        QCOMPARE(approval.value("review_id"),operation.value("review_id"));
        QCOMPARE(approval.value("expected_revision").toInt(),0); QVERIFY(approval.value("automatic_updates").isBool());
        QVERIFY(!approval.value("automatic_updates").toBool());
        const auto before=requests.size();
        client.submitMarketplaceInstallationSetup({{"unapproved","never-send"}});
        client.submitMarketplaceInstallationSetup({{"api_key",QString(65537,'x')}});
        QCOMPARE(requests.size(),before);
        client.submitMarketplaceInstallationSetup({{"api_key","setup-private-lifecycle"}});
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceInstallationLoading(),5000);
        const auto change=setup.value("credentials").toArray().first().toObject();
        QCOMPARE(change.value("key").toString(),QString("api_key"));
        QCOMPARE(change.value("value").toString(),QString("setup-private-lifecycle"));
        QVERIFY(!QJsonDocument(QJsonObject::fromVariantMap(client.marketplaceInstallation())).toJson().contains("setup-private-lifecycle"));
        const auto count=requests.size(); client.retryMarketplaceInstallationAction(); QCOMPARE(requests.size(),count);
        QVERIFY(client.marketplaceInstallationNotice().contains("not cached"));
        client.activateMarketplaceInstallation();
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceInstallationLoading(),5000);
        const auto original=activation; client.retryMarketplaceInstallationAction();
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceInstallationLoading(),5000);
        QCOMPARE(activation,original);
        QCOMPARE(client.marketplaceInstallation().value("phase").toString(),QString("activated"));
    }

    void marketplace_unknown_start_and_reconnected_cancellation_retry_only_original_mutations() {
        FakeHttpServer server; QVERIFY(server.start());
        auto page=marketplaceTargetResponse(); page.insert("review_available",true);
        auto operation=marketplaceOperationResponse(); QJsonObject original; QJsonArray starts,cancels;
        const QString cancellation="a0000000-0000-4000-8000-00000000000a";
        bool accepted=false;
        server.setHandler([&](const HttpRequest &request)->HttpResponse {
            if(request.path=="/api/v1/marketplace/search") return marketplaceQueryAccepted();
            if(request.path.startsWith("/api/v1/marketplace/search/")) return {200,QJsonDocument(marketplaceSearchResponse()).toJson(),0};
            if(request.path=="/api/v1/marketplace/install/targets") return {200,QJsonDocument(page).toJson(),0};
            if(request.path=="/api/v1/marketplace/installations") {
                const auto body=QJsonDocument::fromJson(request.body).object(); starts.append(body);
                if(!accepted) { original=body; accepted=true; return {503,"{}",0}; }
                operation.insert("initial_request",original); marketplacePhase(operation,"preparing",QJsonArray{"cancel"});
                return {200,QJsonDocument(QJsonObject{{"schema_version",1},{"operation_id",kMarketplaceOperationId}}).toJson(),0};
            }
            if(request.method=="POST") {
                const auto action=QJsonDocument::fromJson(request.body).object().value("request").toObject(); cancels.append(action);
                marketplacePhase(operation,"cancelled",QJsonArray{});
                const QJsonObject receipt{{"request_id",action.value("mutation_id")},{"kind","cancel"},{"status","acknowledged"}};
                operation.insert("latest_action",receipt);
                return {200,QJsonDocument(QJsonObject{{"schema_version",1},{"operation_id",kMarketplaceOperationId},{"receipt",receipt}}).toJson(),0};
            }
            if(request.path.endsWith("/current")) return {200,QJsonDocument(QJsonObject{{"schema_version",1},{"operation",operation}}).toJson(),0};
            return {200,QJsonDocument(operation).toJson(),0};
        });
        ApiClient client; client.setBaseUrl(server.baseUrl()); client.setAuthToken("owner-token"); client.setSessionState(marketplaceOwnerSession().toVariantMap());
        const auto extension=marketplaceCard().value("extension_id").toString(), release=marketplaceCard().value("release_id").toString();
        client.startMarketplaceSearch("example",{"movies"}); QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceSearchLoading(),5000);
        client.fetchMarketplaceInstallTargets(extension); QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceInstallationLoading(),5000);
        client.startMarketplaceInstallation(extension,release,"Original"); QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceInstallationLoading(),5000);
        QVERIFY(client.marketplaceInstallationHasOriginalStart());
        client.startMarketplaceInstallation(extension,release,"Replacement is forbidden"); QCOMPARE(starts.size(),1);
        client.retryMarketplaceInstallationStart(); QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceInstallationLoading(),5000);
        QCOMPARE(starts.size(),2); QCOMPARE(starts[0],starts[1]);
        operation.insert("cancellation_request_id",cancellation); marketplacePhase(operation,"recovery_required",QJsonArray{"cancel"});
        ApiClient reconnected; reconnected.setBaseUrl(server.baseUrl()); reconnected.setAuthToken("owner-token"); reconnected.setSessionState(marketplaceOwnerSession().toVariantMap());
        reconnected.fetchCurrentMarketplaceInstallation(); QTRY_VERIFY_WITH_TIMEOUT(!reconnected.marketplaceInstallationLoading(),5000);
        QCOMPARE(reconnected.marketplaceInstallation().value("initial_request").toMap(),original.toVariantMap());
        reconnected.cancelMarketplaceInstallation(); QTRY_VERIFY_WITH_TIMEOUT(!reconnected.marketplaceInstallationLoading(),5000);
        QCOMPARE(cancels.first().toObject().value("mutation_id").toString(),cancellation);
        const auto request=cancels.first(); reconnected.retryMarketplaceInstallationAction();
        QTRY_VERIFY_WITH_TIMEOUT(!reconnected.marketplaceInstallationLoading(),5000);
        QCOMPARE(cancels.last(),request);
    }

    void marketplace_status_poll_keeps_preferences_but_never_failed_or_malformed_health() {
        FakeHttpServer server;QVERIFY(server.start());
        auto response=marketplaceResponse(7,marketplacePreferences("off"));
        response.insert("startup",QJsonObject{{"configured",true},{"retry_owner_present",true},{"retry_after_seconds",240}});
        int status=200,delay=0;
        server.setHandler([&](const HttpRequest &)->HttpResponse{return {status,QJsonDocument(response).toJson(),delay};});
        ApiClient client;client.setBaseUrl(server.baseUrl());client.setAuthToken("owner-token");
        client.setSessionState(marketplaceOwnerSession().toVariantMap());
        client.fetchMarketplaceSettings();QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceSettingsLoading(),5000);
        const auto settings=client.marketplaceSettings().value("settings");
        QCOMPARE(client.marketplaceSettings().value("startup").toMap().value("retry_after_seconds").toInt(),240);
        delay=80;
        const auto count=server.requests().size();
        client.pollMarketplaceSettings();client.pollMarketplaceSettings();
        QCOMPARE(client.marketplaceSettings().value("settings"),settings);
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceSettingsLoading(),5000);
        QCOMPARE(server.requests().size(),count+1);
        status=503;delay=0;
        client.pollMarketplaceSettings();QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceSettingsLoading(),5000);
        QCOMPARE(client.marketplaceSettings().value("settings"),settings);
        QVERIFY(!client.marketplaceSettings().value("runtime_fresh").toBool());
        QVERIFY(!client.marketplaceSettings().contains("startup"));
        QCOMPARE(client.marketplaceSettings().value("runtime_status").toString(),QString("unknown"));
        status=200;
        auto startup=response.value("startup").toObject();startup.insert("retry_after_seconds",301);response.insert("startup",startup);
        client.pollMarketplaceSettings();QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceSettingsLoading(),5000);
        QCOMPARE(client.marketplaceSettings().value("settings"),settings);
        QVERIFY(!client.marketplaceSettings().value("runtime_fresh").toBool());
        startup.insert("retry_after_seconds",10);response.insert("startup",startup);
        client.pollMarketplaceSettings();QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceSettingsLoading(),5000);
        QVERIFY(client.marketplaceSettings().value("runtime_fresh").toBool());
        QCOMPARE(client.marketplaceSettings().value("startup").toMap().value("retry_after_seconds").toInt(),10);
        delay=80;client.pollMarketplaceSettings();client.setAuthToken(QString());
        QTest::qWait(150);QVERIFY(client.marketplaceSettings().isEmpty());
    }

    void marketplace_status_poll_is_background_and_yields_to_owner_reloads_and_saves() {
        FakeHttpServer server;QVERIFY(server.start());
        int pollDelay=0;
        server.setHandler([&](const HttpRequest &request)->HttpResponse {
            if(request.method=="GET")return {200,QJsonDocument(marketplaceResponse(7,marketplacePreferences("off"))).toJson(),pollDelay};
            const auto body=QJsonDocument::fromJson(request.body).object();
            return {200,QJsonDocument(marketplaceResponse(8,body.value("preferences").toObject())).toJson(),0};
        });
        ApiClient client;client.setBaseUrl(server.baseUrl());client.setAuthToken("owner-token");
        client.setSessionState(marketplaceOwnerSession().toVariantMap());
        QSignalSpy saved(&client,&ApiClient::marketplaceSettingsSaved);
        client.fetchMarketplaceSettings();
        QVERIFY(client.marketplaceSettingsLoading());QVERIFY(!client.marketplaceSettingsPolling());
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceSettingsLoading(),5000);
        // A poll is in flight but marked as background work.
        pollDelay=300;client.pollMarketplaceSettings();
        QVERIFY(client.marketplaceSettingsLoading());QVERIFY(client.marketplaceSettingsPolling());
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceSettingsLoading(),5000);
        QVERIFY(!client.marketplaceSettingsPolling());
        // A save replaces an in-flight poll; the poll's late reply is ignored.
        auto requests=server.requests().size();
        client.pollMarketplaceSettings();QVERIFY(client.marketplaceSettingsPolling());
        client.saveMarketplaceSettings(marketplacePreferences("auto").toVariantMap());
        QVERIFY(client.marketplaceSettingsLoading());QVERIFY(!client.marketplaceSettingsPolling());
        QTRY_COMPARE_WITH_TIMEOUT(saved.count(),1,5000);
        QTRY_COMPARE_WITH_TIMEOUT(server.requests().size(),requests+2,5000);
        QTest::qWait(400);
        QCOMPARE(client.marketplaceSettings().value("settings").toMap().value("revision").toInt(),8);
        QCOMPARE(client.marketplaceSettings().value("settings").toMap().value("preferences").toMap().value("contribution").toString(),QString("auto"));
        QVERIFY(!client.marketplaceSettingsLoading());
        // A foreground reload replaces an in-flight poll too, but never another foreground read.
        requests=server.requests().size();
        client.pollMarketplaceSettings();client.fetchMarketplaceSettings();client.fetchMarketplaceSettings();
        QVERIFY(client.marketplaceSettingsLoading());QVERIFY(!client.marketplaceSettingsPolling());
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceSettingsLoading(),5000);
        QCOMPARE(server.requests().size(),requests+2);
        QCOMPARE(client.marketplaceSettings().value("settings").toMap().value("revision").toInt(),7);
    }

    void marketplace_provider_choice_requires_current_consent_and_sends_no_identity_or_native_configuration() {
        FakeHttpServer server; QVERIFY(server.start());
        auto response=marketplaceResponse(1,marketplacePreferences("off"));
        response.insert("provider_setup",QJsonObject{{"schema_version",1},{"revision",0},{"enabled",false},
            {"consent_current",false},{"consent_version","elixir-marketplace-warp-v1"}});
        QList<QJsonObject> submitted;
        server.setHandler([&](const HttpRequest &request)->HttpResponse {
            if(request.method=="GET")return {200,QJsonDocument(response).toJson(),0};
            if(request.method!="PATCH" || request.path!="/api/v1/marketplace/connection/provider")return {500,"{}",0};
            const auto body=QJsonDocument::fromJson(request.body).object(); submitted.append(body);
            auto setup=response.value("provider_setup").toObject();
            setup.insert("revision",setup.value("revision").toInt()+1);
            setup.insert("enabled",body.value("enabled"));setup.insert("consent_current",body.value("enabled"));
            response.insert("provider_setup",setup);
            return {200,QJsonDocument(response).toJson(),60};
        });
        ApiClient client; client.setBaseUrl(server.baseUrl()); client.setAuthToken("owner-token");
        client.saveMarketplaceProviderSetup(true,"elixir-marketplace-warp-v1"); QCOMPARE(submitted.size(),0);
        client.setSessionState(marketplaceOwnerSession().toVariantMap());
        client.fetchMarketplaceSettings();QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceSettingsLoading(),5000);
        client.saveMarketplaceProviderSetup(true,""); QCOMPARE(submitted.size(),0);
        client.saveMarketplaceProviderSetup(true,"elixir-marketplace-warp-v1");
        client.saveMarketplaceProviderSetup(true,"elixir-marketplace-warp-v1");
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceConnectionSaving(),5000);
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceSettingsLoading(),5000);
        QCOMPARE(submitted.size(),1);
        QCOMPARE(submitted[0].keys(),QStringList({"consent_version","enabled","expected_revision","mutation_id","schema_version"}));
        QCOMPARE(submitted[0].value("expected_revision"),QJsonValue(0));
        QVERIFY(!QUuid(submitted[0].value("mutation_id").toString()).isNull());
        QVERIFY(client.marketplaceSettings().value("provider_setup").toMap().value("enabled").toBool());
        QCOMPARE(client.marketplaceSettings().value("runtime_status").toString(),QString("not_connected"));
        client.saveMarketplaceProviderSetup(false,"");
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceConnectionSaving(),5000);
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceSettingsLoading(),5000);
        QCOMPARE(submitted.size(),2);
        QCOMPARE(submitted[1].value("expected_revision"),QJsonValue(1));
        QVERIFY(submitted[1].value("consent_version").isNull());
        QVERIFY(!client.marketplaceSettings().value("provider_setup").toMap().value("enabled").toBool());
    }

    void marketplace_provider_status_rejects_extra_authority_and_late_old_account_mutations() {
        FakeHttpServer server;QVERIFY(server.start());
        auto response=marketplaceResponse(1,marketplacePreferences("off"));
        auto setup=QJsonObject{{"schema_version",1},{"revision",0},{"enabled",false},
            {"consent_current",false},{"consent_version","elixir-marketplace-warp-v1"}};
        response.insert("provider_setup",setup);int mutations=0;
        server.setHandler([&](const HttpRequest &request)->HttpResponse {
            if(request.method=="GET")return {200,QJsonDocument(response).toJson(),0};
            mutations++;auto accepted=response;auto chosen=setup;chosen.insert("revision",1);
            chosen.insert("enabled",true);chosen.insert("consent_current",true);accepted.insert("provider_setup",chosen);
            return {200,QJsonDocument(accepted).toJson(),150};
        });
        ApiClient client;client.setBaseUrl(server.baseUrl());client.setAuthToken("owner-token");
        client.setSessionState(marketplaceOwnerSession().toVariantMap());
        client.fetchMarketplaceSettings();QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceSettingsLoading(),5000);
        QVERIFY(client.marketplaceSettings().value("runtime_fresh").toBool());
        auto invalid=setup;invalid.insert("protected",true);response.insert("provider_setup",invalid);
        client.pollMarketplaceSettings();QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceSettingsLoading(),5000);
        QVERIFY(!client.marketplaceSettings().value("runtime_fresh").toBool());
        QVERIFY(!client.marketplaceSettings().contains("provider_setup"));
        client.saveMarketplaceProviderSetup(true,"elixir-marketplace-warp-v1");QCOMPARE(mutations,0);
        response.insert("provider_setup",setup);client.pollMarketplaceSettings();
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceSettingsLoading(),5000);
        client.saveMarketplaceProviderSetup(true,"elixir-marketplace-warp-v1");
        QTRY_COMPARE_WITH_TIMEOUT(mutations,1,5000);
        client.setAuthToken(QString());QTest::qWait(200);
        QVERIFY(client.marketplaceSettings().isEmpty());QVERIFY(!client.marketplaceConnectionSaving());
    }

    void marketplace_connection_retry_is_authenticated_bounded_and_does_not_claim_readiness() {
        FakeHttpServer server;QVERIFY(server.start());QJsonObject submitted;QByteArray authorization;int posts=0;
        server.setHandler([&](const HttpRequest &request)->HttpResponse {
            if(request.method=="GET")return {200,QJsonDocument(marketplaceResponse()).toJson(),0};
            if(request.path!="/api/v1/marketplace/connection/retry")return {500,"{}",0};
            submitted=QJsonDocument::fromJson(request.body).object();authorization=request.headers.value("authorization");posts++;
            return {200,R"({"schema_version":1,"requested":true})",80};
        });
        ApiClient client;client.setBaseUrl(server.baseUrl());client.setAuthToken("owner-token");
        client.retryMarketplaceConnection();QCOMPARE(posts,0);
        client.setSessionState(marketplaceOwnerSession().toVariantMap());
        client.retryMarketplaceConnection();client.retryMarketplaceConnection();client.saveMarketplaceWireguard("must-not-send");
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceConnectionSaving(),5000);
        QCOMPARE(posts,1);QCOMPARE(submitted,QJsonObject({{"schema_version",1}}));
        QCOMPARE(authorization,QByteArray("Bearer owner-token"));
        QVERIFY(client.marketplaceConnectionNotice().contains("Retry requested"));
        QVERIFY(!client.marketplaceConnectionNotice().contains("protected connection confirmed"));
        client.retryMarketplaceConnection();client.setAuthToken(QString());
        QTest::qWait(150);QVERIFY(client.marketplaceConnectionNotice().isEmpty());
        QVERIFY(!client.marketplaceConnectionSaving());
    }

    void marketplace_settings_cas_is_bearer_authenticated_and_not_optimistic() {
        FakeHttpServer server; QVERIFY(server.start());
        QJsonObject body; QByteArray authorization;
        server.setHandler([&](const HttpRequest &request) -> HttpResponse {
            if (request.method=="GET") return {200,QJsonDocument(marketplaceResponse()).toJson(),0};
            body=QJsonDocument::fromJson(request.body).object(); authorization=request.headers.value("authorization");
            return {200,QJsonDocument(marketplaceResponse(1,body.value("preferences").toObject())).toJson(),100};
        });
        ApiClient client;client.setBaseUrl(server.baseUrl());client.setAuthToken("owner-token");
        QSignalSpy saved(&client,&ApiClient::marketplaceSettingsSaved);
        client.fetchMarketplaceSettings();client.fetchMarketplaceSettings();
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceSettingsLoading(),5000);
        QCOMPARE(server.requests().size(),1);
        client.saveMarketplaceSettings(marketplacePreferences("off").toVariantMap());
        QCOMPARE(saved.count(),0);
        QCOMPARE(client.marketplaceSettings().value("settings").toMap().value("revision").toInt(),0);
        QTRY_COMPARE_WITH_TIMEOUT(saved.count(),1,5000);
        QCOMPARE(authorization,QByteArray("Bearer owner-token"));
        QCOMPARE(body.value("expected_revision").toInt(),0);
        QVERIFY(!QUuid(body.value("mutation_id").toString()).isNull());
        QVERIFY(!body.value("preferences").toObject().value("paid_support_consent").toBool());
        QCOMPARE(client.marketplaceSettings().value("settings").toMap().value("revision").toInt(),1);
    }

    void marketplace_connection_import_is_purpose_bound_without_switching_or_caching_credentials() {
        FakeHttpServer server;QVERIFY(server.start());QJsonObject submitted;int posts=0;
        server.setHandler([&](const HttpRequest &request)->HttpResponse {
            if(request.method=="GET")return {200,QJsonDocument(marketplaceResponse()).toJson(),0};
            submitted=QJsonDocument::fromJson(request.body).object();posts++;
            return {200,R"({"profile":{"id":"marketplace-network","scope":"marketplace_network","kind":"wireguard_config","enabled":true,"strict":true},"checks":[],"blocker":null})",80};
        });
        ApiClient client;client.setBaseUrl(server.baseUrl());client.setAuthToken("owner-token");
        client.setSessionState(marketplaceOwnerSession().toVariantMap());
        client.saveMarketplaceWireguard(" dedicated-private-config ");client.saveMarketplaceWireguard("duplicate");
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceConnectionSaving(),5000);QCOMPARE(posts,1);
        QCOMPARE(submitted.value("purpose").toString(),QString("marketplace_network"));
        QCOMPARE(submitted.value("profileId").toString(),QString("marketplace-network"));
        QCOMPARE(submitted.value("config").toString(),QString("dedicated-private-config"));
        QVERIFY(!submitted.contains("gatewayImage"));QVERIFY(!submitted.contains("forwardedPort"));
        QVERIFY(client.marketplaceConnectionNotice().contains("Configuration saved"));
        QVERIFY(!client.marketplaceConnectionNotice().contains("dedicated-private-config"));
        for(const auto &request:server.requests())QVERIFY(!request.path.contains("switch"));
        client.setAuthToken(QString());QVERIFY(client.marketplaceConnectionNotice().isEmpty());
        client.saveMarketplaceWireguard("signed-out secret");QTest::qWait(20);QCOMPARE(posts,1);
    }

    void marketplace_connection_rejects_stale_context_and_wrong_purpose_success() {
        FakeHttpServer server;QVERIFY(server.start());
        server.setHandler([](const HttpRequest &request)->HttpResponse {
            if(request.method=="GET")return {200,QJsonDocument(marketplaceResponse()).toJson(),0};
            return {200,R"({"profile":{"id":"marketplace-network","scope":"managed_downloaders","kind":"wireguard_config","enabled":true,"strict":true},"blocker":null})",100};
        });
        ApiClient client;client.setBaseUrl(server.baseUrl());client.setAuthToken("owner-token");
        client.setSessionState(marketplaceOwnerSession().toVariantMap());
        client.saveMarketplaceWireguard("private-config");QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceConnectionSaving(),5000);
        QVERIFY(client.marketplaceConnectionNotice().contains("not confirmed"));
        client.saveMarketplaceWireguard("private-config");client.setAuthToken(QString());
        QTest::qWait(150);QVERIFY(client.marketplaceConnectionNotice().isEmpty());QVERIFY(!client.marketplaceConnectionSaving());
    }

    void marketplace_conflict_requires_reload_without_retry_or_positive_cached_state() {
        FakeHttpServer server;QVERIFY(server.start());
        server.setHandler([](const HttpRequest &request)->HttpResponse {
            if(request.method=="GET")return {200,QJsonDocument(marketplaceResponse()).toJson(),0};
            return {409,R"({"code":"conflict","message":"reload"})",0};
        });
        ApiClient client;client.setBaseUrl(server.baseUrl());client.setAuthToken("owner-token");
        QSignalSpy failures(&client,&ApiClient::requestFailed);
        client.fetchMarketplaceSettings();QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceSettingsLoading(),5000);
        client.saveMarketplaceSettings(marketplacePreferences("off").toVariantMap());
        QTRY_COMPARE_WITH_TIMEOUT(failures.count(),1,5000);
        QVERIFY(client.marketplaceSettings().isEmpty());
        client.saveMarketplaceSettings(marketplacePreferences("off").toVariantMap());
        QCOMPARE(server.requests().size(),2);
    }

    void marketplace_auth_retry_keeps_the_exact_mutation_id_and_preferences() {
        FakeHttpServer server;QVERIFY(server.start());
        QList<QByteArray> bodies;
        server.setHandler([&](const HttpRequest &request)->HttpResponse {
            if(request.path=="/api/v1/auth/refresh")
                return {200,QJsonDocument(tokenResponse("fresh-token","refresh-2")).toJson(),0};
            if(request.path=="/api/v1/auth/session")
                return {200,QJsonDocument(sessionResponse()).toJson(),0};
            if(request.method=="GET")return {200,QJsonDocument(marketplaceResponse()).toJson(),0};
            bodies.append(request.body);
            if(bodies.size()==1)return {401,R"({"message":"refresh"})",0};
            const auto preferences=QJsonDocument::fromJson(request.body).object().value("preferences").toObject();
            return {200,QJsonDocument(marketplaceResponse(1,preferences)).toJson(),0};
        });
        ApiClient client;client.setBaseUrl(server.baseUrl());client.setAuthToken("owner-token");
        client.setRefreshToken("refresh-1");client.setAccessTokenExpiresAt(futureTimestamp());
        client.setSessionState(QVariantMap{{"session_id",kSessionId},{"home_id",kHomeId},
            {"active_profile_id",kProfileId},{"active_profile_name","Owner"},{"active_profile_type","account"},
            {"role","owner"},{"capability_revision",1},
            {"capabilities",QStringList{"library_read","live_browse","live_play"}}});
        client.fetchMarketplaceSettings();QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceSettingsLoading(),5000);
        QSignalSpy saved(&client,&ApiClient::marketplaceSettingsSaved);
        client.saveMarketplaceSettings(marketplacePreferences("off").toVariantMap());
        QTRY_COMPARE_WITH_TIMEOUT(saved.count(),1,5000);
        QCOMPARE(bodies.size(),2);
        QCOMPARE(bodies[0],bodies[1]);
        QCOMPARE(server.countPath("/api/v1/auth/refresh"),1);
    }

    void marketplace_stale_context_reply_and_oversized_response_cannot_restore_settings() {
        FakeHttpServer server;QVERIFY(server.start());
        bool oversized=false;
        server.setHandler([&](const HttpRequest &)->HttpResponse {
            auto response=marketplaceResponse();
            if(oversized)response.insert("issuer_disclosure",QString(32000,'x'));
            return {200,QJsonDocument(response).toJson(),100};
        });
        ApiClient client;client.setBaseUrl(server.baseUrl());client.setAuthToken("owner-token");
        client.fetchMarketplaceSettings();
        client.setSessionState(QVariantMap{{"session_id",kSessionId},{"home_id",kHomeId},{"active_profile_id",kProfileId}});
        QTest::qWait(250);
        QVERIFY(client.marketplaceSettings().isEmpty());
        QVERIFY(!client.marketplaceSettingsLoading());
        oversized=true;QSignalSpy failures(&client,&ApiClient::requestFailed);
        client.fetchMarketplaceSettings();
        QTRY_VERIFY_WITH_TIMEOUT(failures.count()>0,5000);
        QVERIFY(client.marketplaceSettings().isEmpty());
        QVERIFY(!client.marketplaceSettingsLoading());
    }

    void marketplace_runtime_ack_requires_matching_revision_and_noncontributing_off_roles() {
        FakeHttpServer server;QVERIFY(server.start());
        const QJsonObject consumer{{"consumer",true},{"catalog",false},{"routing",false}};
        auto response=marketplaceResponse(1,marketplacePreferences("off"));
        response.insert("runtime_status","running");response.insert("participation_applied",true);
        QJsonObject state{{"phase","running"},{"preferences_revision",2},
            {"desired_roles",consumer},{"applied_roles",consumer},{"package_sharing_active",false}};
        response.insert("runtime",QJsonObject{{"phase","running"},{"participation",state}});
        server.setHandler([&](const HttpRequest &)->HttpResponse{return {200,QJsonDocument(response).toJson(),0};});
        ApiClient client;client.setBaseUrl(server.baseUrl());client.setAuthToken("owner-token");
        QSignalSpy failures(&client,&ApiClient::requestFailed);
        client.fetchMarketplaceSettings();QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceSettingsLoading(),5000);
        QCOMPARE(failures.count(),1);QVERIFY(client.marketplaceSettings().isEmpty());
        state.insert("preferences_revision",1);
        auto serving=consumer;serving.insert("catalog",true);
        state.insert("desired_roles",serving);state.insert("applied_roles",serving);
        response.insert("runtime",QJsonObject{{"phase","running"},{"participation",state}});
        client.fetchMarketplaceSettings();QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceSettingsLoading(),5000);
        QCOMPARE(failures.count(),2);QVERIFY(client.marketplaceSettings().isEmpty());
        state.insert("desired_roles",consumer);state.insert("applied_roles",consumer);
        response.insert("runtime",QJsonObject{{"phase","running"},{"participation",state}});
        client.fetchMarketplaceSettings();QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceSettingsLoading(),5000);
        QCOMPARE(failures.count(),2);QVERIFY(!client.marketplaceSettings().isEmpty());
        response.insert("runtime_status","stopped");response.insert("participation_applied",false);
        state.insert("phase","stopped");
        response.insert("runtime",QJsonObject{{"phase","stopped"},{"participation",state}});
        client.fetchMarketplaceSettings();QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceSettingsLoading(),5000);
        QCOMPARE(failures.count(),3);QVERIFY(client.marketplaceSettings().isEmpty());
    }

    void marketplace_catalog_progress_schema_and_age_validation_fail_closed() {
        FakeHttpServer server; QVERIFY(server.start());
        auto response = marketplaceResponse(1,marketplacePreferences("auto"));
        const QJsonObject consumer{{"consumer",true},{"catalog",false},{"routing",false}};
        QJsonObject progress{{"phase","waiting"},{"observed_seconds",0},{"last_peer_page_seconds",40},
            {"last_peer_scan_seconds",60},{"last_page_examined",0}};
        QJsonObject state{{"phase","running"},{"preferences_revision",1},{"desired_roles",consumer},
            {"applied_roles",consumer},{"package_sharing_active",false},{"catalog",progress}};
        response.insert("runtime_status","running"); response.insert("participation_applied",false);
        response.insert("runtime",QJsonObject{{"phase","running"},{"participation",state}});
        server.setHandler([&](const HttpRequest &)->HttpResponse {return {200,QJsonDocument(response).toJson(),0};});
        ApiClient client; client.setBaseUrl(server.baseUrl()); client.setAuthToken("owner-token");
        QSignalSpy failures(&client,&ApiClient::requestFailed);
        const auto read = [&]() {client.fetchMarketplaceSettings();};
        read(); QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceSettingsLoading(),5000);
        QCOMPARE(failures.count(),0); QVERIFY(!client.marketplaceSettings().isEmpty());
        QList<QJsonObject> invalid;
        auto bad = progress; bad.insert("ready",true); invalid.append(bad);
        bad = progress; bad.insert("last_page_examined",21); invalid.append(bad);
        bad = progress; bad.insert("observed_seconds",-1); invalid.append(bad);
        bad = progress; bad.insert("observed_seconds",QJsonValue::Null); invalid.append(bad);
        bad = progress; bad.insert("last_peer_page_seconds",QJsonValue::Null); invalid.append(bad);
        bad = progress; bad.insert("last_peer_scan_seconds",20); invalid.append(bad);
        bad = progress; bad.insert("phase","ready"); invalid.append(bad);
        bad = progress; bad.insert("observed_seconds",0.5); invalid.append(bad);
        bad = progress; bad.insert("peer","must-not-be-exposed"); invalid.append(bad);
        int rejected = 0;
        for (const auto &value : invalid) {
            state.insert("catalog",value);
            response.insert("runtime",QJsonObject{{"phase","running"},{"participation",state}});
            read(); QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceSettingsLoading(),5000);
            QCOMPARE(failures.count(),++rejected); QVERIFY(client.marketplaceSettings().isEmpty());
        }
        progress.insert("observed_seconds",31); state.insert("catalog",progress);
        response.insert("runtime",QJsonObject{{"phase","running"},{"participation",state}});
        read(); QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceSettingsLoading(),5000);
        QCOMPARE(failures.count(),rejected);
        QCOMPARE(client.marketplaceSettings().value("runtime").toMap().value("participation").toMap()
            .value("catalog").toMap().value("phase").toString(),QString("unavailable"));
    }

    void marketplace_runtime_progress_expires_without_erasing_preferences_or_crossing_sessions() {
        FakeHttpServer server; QVERIFY(server.start());
        auto response = marketplaceResponse(1,marketplacePreferences("auto"));
        const QJsonObject roles{{"consumer",true},{"catalog",false},{"routing",false}};
        const QJsonObject catalog{{"phase","waiting"},{"observed_seconds",0},{"last_peer_page_seconds",40},
            {"last_peer_scan_seconds",60},{"last_page_examined",5}};
        const QJsonObject state{{"phase","running"},{"preferences_revision",1},{"desired_roles",roles},
            {"applied_roles",roles},{"package_sharing_active",false},{"catalog",catalog}};
        response.insert("runtime_status","running"); response.insert("participation_applied",false);
        response.insert("runtime",QJsonObject{{"phase","running"},{"participation",state}});
        server.setHandler([&](const HttpRequest &)->HttpResponse {return {200,QJsonDocument(response).toJson(),80};});
        ApiClient client; client.setBaseUrl(server.baseUrl()); client.setAuthToken("owner-token");
        client.fetchMarketplaceSettings(); QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceSettingsLoading(),5000);
        QVERIFY(client.marketplaceSettings().value("runtime_fresh").toBool());
        const auto saved = client.marketplaceSettings().value("settings");
        QVERIFY(client.marketplaceSettings().value("runtime").toMap().value("participation").toMap()
            .value("catalog").toMap().value("last_peer_page_seconds").toDouble() >= 41);
        auto *expiry = client.findChild<QTimer *>("marketplaceRuntimeFreshness"); QVERIFY(expiry);
        QVERIFY(expiry->isActive()); QVERIFY(expiry->interval() <= 30000 && expiry->interval() > 29000);
        QCOMPARE(expiry->timerType(),Qt::PreciseTimer);
        expiry->start(1); // Exercise the real callback without a 30-second fixture sleep.
        QTRY_VERIFY(!client.marketplaceSettings().value("runtime_fresh").toBool());
        QCOMPARE(client.marketplaceSettings().value("settings"),saved);
        QVERIFY(!client.marketplaceSettings().contains("runtime"));
        client.fetchMarketplaceSettings(); QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceSettingsLoading(),5000);
        QVERIFY(expiry->isActive());
        client.setAuthToken(QString());
        QVERIFY(!expiry->isActive()); QVERIFY(client.marketplaceSettings().isEmpty());
        bool loggedOutDuringNotification = false;
        connect(&client,&ApiClient::marketplaceSettingsChanged,&client,[&]() {
            if (!loggedOutDuringNotification && client.marketplaceSettings().value("runtime_fresh").toBool()) {
                loggedOutDuringNotification = true; client.setAuthToken(QString());
            }
        });
        client.setAuthToken("replacement-token"); client.fetchMarketplaceSettings();
        QTRY_VERIFY_WITH_TIMEOUT(loggedOutDuringNotification,5000);
        QVERIFY(client.marketplaceSettings().isEmpty()); QVERIFY(!expiry->isActive());
    }

    // Settings offers a way back to the formats the built-in player can play.
    void built_in_playback_formats_can_be_restored() {
        auto store = std::make_shared<MemoryCredentialStore>();
        SessionManager manager(store);
        QVERIFY(manager.playbackFormatsAreBuiltIn());
        const QStringList builtInContainers = manager.playbackSupportedContainers();
        const QStringList builtInVideo = manager.playbackSupportedVideoCodecs();
        const QStringList builtInAudio = manager.playbackSupportedAudioCodecs();

        manager.setPlaybackSupportedVideoCodecs({QStringLiteral("h264")});
        QVERIFY(!manager.playbackFormatsAreBuiltIn());
        {
            // The changed list is stored, so the restore below has something to undo.
            SessionManager reread(store);
            QCOMPARE(reread.playbackSupportedVideoCodecs(), QStringList{QStringLiteral("h264")});
            QVERIFY(!reread.playbackFormatsAreBuiltIn());
        }

        // The same items in another order are not the built-in lists either.
        QStringList reordered = builtInAudio;
        std::reverse(reordered.begin(), reordered.end());
        manager.setPlaybackSupportedAudioCodecs(reordered);
        QVERIFY(!manager.playbackFormatsAreBuiltIn());

        QSignalSpy containers(&manager, &SessionManager::playbackSupportedContainersChanged);
        QSignalSpy video(&manager, &SessionManager::playbackSupportedVideoCodecsChanged);
        QSignalSpy audio(&manager, &SessionManager::playbackSupportedAudioCodecsChanged);
        manager.restoreBuiltInPlaybackFormats();
        QVERIFY(manager.playbackFormatsAreBuiltIn());
        QCOMPARE(manager.playbackSupportedContainers(), builtInContainers);
        QCOMPARE(manager.playbackSupportedVideoCodecs(), builtInVideo);
        QCOMPARE(manager.playbackSupportedAudioCodecs(), builtInAudio);
        QCOMPARE(containers.count(), 0);
        QCOMPARE(video.count(), 1);
        QCOMPARE(audio.count(), 1);

        SessionManager reread(store);
        QVERIFY(reread.playbackFormatsAreBuiltIn());
        QCOMPARE(reread.playbackSupportedVideoCodecs(), builtInVideo);
        QCOMPARE(reread.playbackSupportedAudioCodecs(), builtInAudio);

        // Restoring again changes nothing and says nothing.
        manager.restoreBuiltInPlaybackFormats();
        QCOMPARE(containers.count(), 0);
        QCOMPARE(video.count(), 1);
        QCOMPARE(audio.count(), 1);
    }

    void a13_refresh_token_is_vaulted_and_server_scoped() {
        auto store = std::make_shared<MemoryCredentialStore>();
        SessionManager manager(store);
        const QString serverA = QStringLiteral("http://127.0.0.1:41001");
        const QString serverB = QStringLiteral("http://127.0.0.1:41002");

        manager.setBaseUrl(serverA);
        manager.setRefreshToken(QStringLiteral("refresh-secret-a"));
        manager.setAuthToken(QStringLiteral("access-a"));
        manager.setAccessTokenExpiresAt(futureTimestamp());
        manager.setSessionId(kSessionId);
        manager.setHomeId(kHomeId);
        manager.setActiveProfileId(kProfileId);
        QVERIFY(manager.hasRefreshToken());
        QVERIFY(manager.secureCredentialStorage());

        QSettings settings;
        for (const QString &key : settings.allKeys()) {
            QVERIFY2(
                !settings.value(key).toString().contains(QStringLiteral("refresh-secret-a")),
                qPrintable(key));
        }
        QFile settingsFile(settings.fileName());
        if (settingsFile.open(QIODevice::ReadOnly)) {
            QVERIFY(!settingsFile.readAll().contains("refresh-secret-a"));
        }

        manager.setBaseUrl(serverB);
        QVERIFY(manager.authToken().isEmpty());
        QVERIFY(manager.sessionId().isEmpty());
        QVERIFY(!manager.hasRefreshToken());
        manager.setRefreshToken(QStringLiteral("refresh-secret-b"));
        manager.setBaseUrl(serverA);
        QCOMPARE(manager.refreshToken(), QStringLiteral("refresh-secret-a"));
        QVERIFY(manager.authToken().isEmpty());
        manager.clearAuth();
        QVERIFY(!manager.hasRefreshToken());

        manager.setBaseUrl(serverB);
        QCOMPARE(manager.refreshToken(), QStringLiteral("refresh-secret-b"));
    }

    void a13_expiry_queues_requests_behind_one_rotating_refresh() {
        FakeHttpServer server;
        QVERIFY(server.start());
        server.setHandler([](const HttpRequest &request) {
            if (request.path == "/api/v1/auth/refresh") {
                return HttpResponse{200, jsonBody(tokenResponse("access-2", "refresh-2")), 20};
            }
            if (request.path == "/api/v1/auth/session") {
                return HttpResponse{200, jsonBody(sessionResponse()), 0};
            }
            if (request.path == "/api/v1/library/items") {
                return HttpResponse{200, "[]", 0};
            }
            return HttpResponse{404, R"({"message":"not found"})", 0};
        });

        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        client.setAuthToken(QStringLiteral("access-1"));
        client.setAccessTokenExpiresAt(QDateTime::currentDateTimeUtc().addSecs(-1).toString(Qt::ISODateWithMs));
        client.setRefreshToken(QStringLiteral("refresh-1"));
        QSignalSpy libraries(&client, &ApiClient::libraryReceived);
        QSignalSpy expired(&client, &ApiClient::authExpired);

        client.fetchLibrary();
        client.fetchLibrary();
        client.fetchLibrary();
        QTRY_COMPARE_WITH_TIMEOUT(libraries.count(), 3, 5000);
        QCOMPARE(expired.count(), 0);
        QCOMPARE(server.countPath("/api/v1/auth/refresh"), 1);
        QCOMPARE(server.countPath("/api/v1/auth/session"), 1);
        QCOMPARE(server.countPath("/api/v1/library/items"), 3);
        QCOMPARE(client.authToken(), QStringLiteral("access-2"));
        QCOMPARE(client.refreshToken(), QStringLiteral("refresh-2"));
        for (int index = 0; index < 3; ++index) {
            const HttpRequest *request = findRequest(server.requests(), "/api/v1/library/items", index);
            QVERIFY(request);
            QCOMPARE(request->headers.value("authorization"), QByteArray("Bearer access-2"));
        }
        const HttpRequest *refresh = findRequest(server.requests(), "/api/v1/auth/refresh");
        QVERIFY(refresh);
        QCOMPARE(
            QJsonDocument::fromJson(refresh->body).object().value("refresh_token").toString(),
            QStringLiteral("refresh-1"));
    }

    void a13_unauthorized_request_refreshes_and_replays_once() {
        FakeHttpServer server;
        QVERIFY(server.start());
        int libraryAttempts = 0;
        server.setHandler([&libraryAttempts](const HttpRequest &request) {
            if (request.path == "/api/v1/library/items") {
                ++libraryAttempts;
                return libraryAttempts == 1
                    ? HttpResponse{401, R"({"message":"expired"})", 0}
                    : HttpResponse{200, "[]", 0};
            }
            if (request.path == "/api/v1/auth/refresh") {
                return HttpResponse{200, jsonBody(tokenResponse("access-2", "refresh-2")), 0};
            }
            if (request.path == "/api/v1/auth/session") {
                return HttpResponse{200, jsonBody(sessionResponse()), 0};
            }
            return HttpResponse{404, R"({"message":"not found"})", 0};
        });

        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        client.setAuthToken(QStringLiteral("access-1"));
        client.setAccessTokenExpiresAt(futureTimestamp());
        client.setRefreshToken(QStringLiteral("refresh-1"));
        QSignalSpy libraries(&client, &ApiClient::libraryReceived);
        QSignalSpy expired(&client, &ApiClient::authExpired);
        client.fetchLibrary();
        QTRY_COMPARE_WITH_TIMEOUT(libraries.count(), 1, 5000);
        QCOMPARE(expired.count(), 0);
        QCOMPARE(server.countPath("/api/v1/library/items"), 2);
        QCOMPARE(server.countPath("/api/v1/auth/refresh"), 1);
        QCOMPARE(findRequest(server.requests(), "/api/v1/library/items", 0)->headers.value("authorization"), QByteArray("Bearer access-1"));
        QCOMPARE(findRequest(server.requests(), "/api/v1/library/items", 1)->headers.value("authorization"), QByteArray("Bearer access-2"));
    }

    void a13_refresh_failure_clears_auth_and_fails_the_queue() {
        FakeHttpServer server;
        QVERIFY(server.start());
        server.setHandler([](const HttpRequest &request) {
            if (request.path == "/api/v1/auth/refresh") {
                return HttpResponse{401, R"({"message":"device revoked"})", 0};
            }
            return HttpResponse{500, R"({"message":"unexpected"})", 0};
        });

        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        client.setAuthToken(QStringLiteral("access-1"));
        client.setAccessTokenExpiresAt(QDateTime::currentDateTimeUtc().addSecs(-1).toString(Qt::ISODateWithMs));
        client.setRefreshToken(QStringLiteral("refresh-1"));
        QSignalSpy expired(&client, &ApiClient::authExpired);
        QSignalSpy failures(&client, &ApiClient::requestFailed);
        client.fetchLibrary();
        client.fetchLibrary();
        QTRY_COMPARE_WITH_TIMEOUT(expired.count(), 1, 5000);
        QVERIFY(failures.count() >= 3);
        QCOMPARE(server.countPath("/api/v1/auth/refresh"), 1);
        QCOMPARE(server.countPath("/api/v1/library/items"), 0);
        QVERIFY(client.authToken().isEmpty());
        QVERIFY(client.refreshToken().isEmpty());
    }

    void a13_replayed_unauthorized_request_does_not_refresh_twice() {
        FakeHttpServer server;
        QVERIFY(server.start());
        server.setHandler([](const HttpRequest &request) {
            if (request.path == "/api/v1/library/items") {
                return HttpResponse{401, R"({"message":"revoked"})", 0};
            }
            if (request.path == "/api/v1/auth/refresh") {
                return HttpResponse{200, jsonBody(tokenResponse("access-2", "refresh-2")), 0};
            }
            if (request.path == "/api/v1/auth/session") {
                return HttpResponse{200, jsonBody(sessionResponse()), 0};
            }
            return HttpResponse{404, R"({"message":"not found"})", 0};
        });

        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        client.setAuthToken(QStringLiteral("access-1"));
        client.setAccessTokenExpiresAt(futureTimestamp());
        client.setRefreshToken(QStringLiteral("refresh-1"));
        QSignalSpy expired(&client, &ApiClient::authExpired);
        client.fetchLibrary();
        QTRY_COMPARE_WITH_TIMEOUT(expired.count(), 1, 5000);
        QCOMPARE(server.countPath("/api/v1/library/items"), 2);
        QCOMPARE(server.countPath("/api/v1/auth/refresh"), 1);
        QVERIFY(client.authToken().isEmpty());
        QVERIFY(client.refreshToken().isEmpty());
    }

    void a13_authenticated_redirect_is_not_followed() {
        FakeHttpServer destination;
        FakeHttpServer origin;
        QVERIFY(destination.start());
        QVERIFY(origin.start());
        destination.setHandler([](const HttpRequest &) {
            return HttpResponse{200, "[]", 0};
        });
        const QByteArray location = (destination.baseUrl() + "/capture").toUtf8();
        origin.setHandler([location](const HttpRequest &) {
            return HttpResponse{
                302,
                R"({"message":"redirect"})",
                0,
                {{"Location", location}},
            };
        });

        ApiClient client;
        client.setBaseUrl(origin.baseUrl());
        client.setAuthToken(QStringLiteral("access-1"));
        client.setAccessTokenExpiresAt(futureTimestamp());
        QSignalSpy failures(&client, &ApiClient::requestFailed);
        client.fetchLibrary();
        QTRY_VERIFY_WITH_TIMEOUT(failures.count() >= 1, 5000);
        QCOMPARE(origin.countPath("/api/v1/library/items"), 1);
        QCOMPARE(destination.requests().size(), 0);
    }

    // The rebuilt Settings signs out by forgetting the sign-in and then calling logout(). With
    // no sign-in left that sends nothing to the server, so it cannot hang. It must also stop a
    // renewal of the sign-in that is under way, so that the renewal's answer cannot sign the
    // person in again.
    void sign_out_with_the_sign_in_forgotten_sends_nothing_and_stops_a_renewal() {
        FakeHttpServer server;
        QVERIFY(server.start());
        server.setHandler([](const HttpRequest &request) {
            if (request.path == "/api/v1/auth/refresh") {
                return HttpResponse{200, jsonBody(tokenResponse("access-2", "refresh-2")), 400};
            }
            if (request.path == "/api/v1/auth/session") {
                return HttpResponse{200, jsonBody(sessionResponse()), 0};
            }
            return HttpResponse{404, R"({"message":"not found"})", 0};
        });

        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        client.setAuthToken(QStringLiteral("access-1"));
        client.setAccessTokenExpiresAt(QDateTime::currentDateTimeUtc().addSecs(3600).toString(Qt::ISODateWithMs));
        client.setRefreshToken(QStringLiteral("refresh-1"));
        QSignalSpy expired(&client, &ApiClient::authExpired);

        client.refreshAuth();
        QVERIFY(client.refreshInFlight());
        QTRY_COMPARE_WITH_TIMEOUT(server.countPath("/api/v1/auth/refresh"), 1, 5000);

        // What Settings does: the sign-in is forgotten first, then everything under way is dropped.
        client.setRefreshToken(QString());
        client.setAuthToken(QString());
        client.logout();
        QVERIFY(!client.refreshInFlight());

        QTest::qWait(900);      // the renewal's answer comes back, and must change nothing
        QCOMPARE(client.authToken(), QString());
        QCOMPARE(client.refreshToken(), QString());
        QVERIFY(!client.refreshInFlight());
        QCOMPARE(server.countPath("/api/v1/auth/logout"), 0);
        QCOMPARE(server.countPath("/api/v1/auth/session"), 0);
        QCOMPARE(expired.count(), 0);
    }

    // The server answers 401 "invalid session" for a playback session it does not know. With a
    // sign-in that was just renewed, that is about the playback session, not the sign-in.
    void stopping_a_playback_session_the_server_has_forgotten_keeps_the_sign_in() {
        FakeHttpServer server;
        QVERIFY(server.start());
        const QByteArray endPath = "/api/v1/sessions/" + kPlaybackSessionId.toUtf8() + "/end";
        server.setHandler([endPath](const HttpRequest &request) {
            if (request.path == endPath) {
                return HttpResponse{401, R"({"code":"unauthorized","message":"invalid session"})", 0};
            }
            if (request.path == "/api/v1/auth/refresh") {
                return HttpResponse{200, jsonBody(tokenResponse("access-2", "refresh-2")), 0};
            }
            if (request.path == "/api/v1/auth/session") {
                return HttpResponse{200, jsonBody(sessionResponse()), 0};
            }
            if (request.path == "/api/v1/playback/admin/sessions") {
                return HttpResponse{200, R"({"generated_at":"2026-01-01T00:00:00Z","sessions":[]})", 0};
            }
            return HttpResponse{404, R"({"message":"not found"})", 0};
        });

        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        client.setAuthToken(QStringLiteral("access-1"));
        client.setAccessTokenExpiresAt(futureTimestamp());
        client.setRefreshToken(QStringLiteral("refresh-1"));
        QSignalSpy expired(&client, &ApiClient::authExpired);
        QSignalSpy ended(&client, &ApiClient::playbackSessionAlreadyEnded);
        QSignalSpy failures(&client, &ApiClient::requestFailed);
        QSignalSpy finished(&client, &ApiClient::requestFinished);

        const quint64 ticket = client.beginRequestTicket();
        client.stopPlaybackSessionIfStillThere(QStringLiteral(" ") + kPlaybackSessionId);
        client.endRequestTicket(ticket);

        QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 1, 5000);
        QCOMPARE(finished.first().at(0).toULongLong(), ticket);
        QCOMPARE(finished.first().at(1).toBool(), true);
        QCOMPARE(finished.first().at(2).toMap().value("requests").toInt(), 2);  // the stop and the list
        QCOMPARE(ended.count(), 1);
        QCOMPARE(ended.first().at(0).toString(), kPlaybackSessionId);
        QCOMPARE(expired.count(), 0);
        QCOMPARE(failures.count(), 0);
        QCOMPARE(client.authToken(), QStringLiteral("access-2"));
        QCOMPARE(client.refreshToken(), QStringLiteral("refresh-2"));
        QCOMPARE(server.countPath(endPath), 2);
        QCOMPARE(server.countPath("/api/v1/auth/refresh"), 1);
        QCOMPARE(server.countPath("/api/v1/playback/admin/sessions"), 1);
    }

    // An access token that had run out: renewed, replayed, and the stop goes through as usual.
    void stopping_a_playback_session_after_the_access_token_ran_out_stops_it() {
        FakeHttpServer server;
        QVERIFY(server.start());
        const QByteArray endPath = "/api/v1/sessions/" + kPlaybackSessionId.toUtf8() + "/end";
        int stops = 0;
        server.setHandler([endPath, &stops](const HttpRequest &request) {
            if (request.path == endPath) {
                return ++stops == 1
                    ? HttpResponse{401, R"({"code":"unauthorized","message":"invalid or expired token"})", 0}
                    : HttpResponse{200, R"({"ok":true,"playback_state":null})", 0};
            }
            if (request.path == "/api/v1/auth/refresh") {
                return HttpResponse{200, jsonBody(tokenResponse("access-2", "refresh-2")), 0};
            }
            if (request.path == "/api/v1/auth/session") {
                return HttpResponse{200, jsonBody(sessionResponse()), 0};
            }
            if (request.path == "/api/v1/playback/admin/sessions") {
                return HttpResponse{200, R"({"generated_at":"2026-01-01T00:00:00Z","sessions":[]})", 0};
            }
            return HttpResponse{404, R"({"message":"not found"})", 0};
        });

        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        client.setAuthToken(QStringLiteral("access-1"));
        client.setAccessTokenExpiresAt(futureTimestamp());
        client.setRefreshToken(QStringLiteral("refresh-1"));
        QSignalSpy expired(&client, &ApiClient::authExpired);
        QSignalSpy ended(&client, &ApiClient::playbackSessionAlreadyEnded);
        QSignalSpy finished(&client, &ApiClient::requestFinished);

        const quint64 ticket = client.beginRequestTicket();
        client.stopPlaybackSessionIfStillThere(kPlaybackSessionId);
        client.endRequestTicket(ticket);

        QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 1, 5000);
        QCOMPARE(finished.first().at(1).toBool(), true);
        QCOMPARE(ended.count(), 0);
        QCOMPARE(expired.count(), 0);
        QCOMPARE(server.countPath(endPath), 2);
        QCOMPARE(findRequest(server.requests(), endPath, 1)->headers.value("authorization"), QByteArray("Bearer access-2"));
        QCOMPARE(server.countPath("/api/v1/playback/admin/sessions"), 1);
        QCOMPARE(client.authToken(), QStringLiteral("access-2"));
    }

    // No way to renew the sign-in: an ordinary failure of this request, and the sign-in stays.
    void stopping_a_playback_session_without_a_refresh_token_fails_without_signing_out() {
        FakeHttpServer server;
        QVERIFY(server.start());
        const QByteArray endPath = "/api/v1/sessions/" + kPlaybackSessionId.toUtf8() + "/end";
        server.setHandler([endPath](const HttpRequest &request) {
            if (request.path == endPath) {
                return HttpResponse{401, R"({"code":"unauthorized","message":"invalid session"})", 0};
            }
            return HttpResponse{404, R"({"message":"not found"})", 0};
        });

        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        client.setAuthToken(QStringLiteral("access-1"));
        client.setAccessTokenExpiresAt(futureTimestamp());
        QSignalSpy expired(&client, &ApiClient::authExpired);
        QSignalSpy ended(&client, &ApiClient::playbackSessionAlreadyEnded);
        QSignalSpy failures(&client, &ApiClient::requestFailed);
        QSignalSpy detailed(&client, &ApiClient::requestFailedDetailed);
        QSignalSpy finished(&client, &ApiClient::requestFinished);

        const quint64 ticket = client.beginRequestTicket();
        client.stopPlaybackSessionIfStillThere(kPlaybackSessionId);
        client.endRequestTicket(ticket);

        QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 1, 5000);
        QCOMPARE(finished.first().at(1).toBool(), false);
        QCOMPARE(finished.first().at(2).toMap().value("failed").toInt(), 1);
        QCOMPARE(failures.count(), 1);
        QCOMPARE(failures.first().at(0).toString(), QString::fromLatin1(endPath));
        QCOMPARE(failures.first().at(1).toString(), QStringLiteral("invalid session"));
        QCOMPARE(detailed.count(), 1);
        QCOMPARE(detailed.first().at(1).toMap().value("status").toInt(), 401);
        QCOMPARE(expired.count(), 0);
        QCOMPARE(ended.count(), 0);
        QCOMPARE(client.authToken(), QStringLiteral("access-1"));
        QCOMPARE(server.countPath(endPath), 1);
        QCOMPARE(server.countPath("/api/v1/auth/refresh"), 0);
        QCOMPARE(server.countPath("/api/v1/playback/admin/sessions"), 0);
    }

    // The old call is unchanged: the same answers still sign the person out.
    void stopping_a_forgotten_playback_session_the_old_way_still_signs_out() {
        FakeHttpServer server;
        QVERIFY(server.start());
        const QByteArray endPath = "/api/v1/sessions/" + kPlaybackSessionId.toUtf8() + "/end";
        server.setHandler([endPath](const HttpRequest &request) {
            if (request.path == endPath) {
                return HttpResponse{401, R"({"code":"unauthorized","message":"invalid session"})", 0};
            }
            if (request.path == "/api/v1/auth/refresh") {
                return HttpResponse{200, jsonBody(tokenResponse("access-2", "refresh-2")), 0};
            }
            if (request.path == "/api/v1/auth/session") {
                return HttpResponse{200, jsonBody(sessionResponse()), 0};
            }
            return HttpResponse{404, R"({"message":"not found"})", 0};
        });

        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        client.setAuthToken(QStringLiteral("access-1"));
        client.setAccessTokenExpiresAt(futureTimestamp());
        client.setRefreshToken(QStringLiteral("refresh-1"));
        QSignalSpy expired(&client, &ApiClient::authExpired);
        QSignalSpy ended(&client, &ApiClient::playbackSessionAlreadyEnded);
        client.stopPlaybackAdminSession(kPlaybackSessionId);
        QTRY_COMPARE_WITH_TIMEOUT(expired.count(), 1, 5000);
        QCOMPARE(ended.count(), 0);
        QVERIFY(client.authToken().isEmpty());
        QVERIFY(client.refreshToken().isEmpty());
        QCOMPARE(server.countPath(endPath), 2);
    }

    // The three requests a playing film sends by itself have the same handling as the stop above:
    // refused again with a sign-in that was just renewed, the playback has ended, not the sign-in.
    void a_playing_films_requests_to_a_forgotten_playback_keep_the_sign_in_data() {
        QTest::addColumn<QString>("call");
        QTest::newRow("seek") << QStringLiteral("seek");
        QTest::newRow("heartbeat") << QStringLiteral("heartbeat");
        QTest::newRow("progress") << QStringLiteral("progress");
    }

    void a_playing_films_requests_to_a_forgotten_playback_keep_the_sign_in() {
        QFETCH(QString, call);
        FakeHttpServer server;
        QVERIFY(server.start());
        const QByteArray path = "/api/v1/sessions/" + kPlaybackSessionId.toUtf8() + "/" + call.toUtf8();
        const QByteArray pollPath = "/api/v1/sessions/" + kPlaybackSessionId.toUtf8() + "/poll";
        server.setHandler([path, pollPath](const HttpRequest &request) {
            if (request.path == path || request.path == pollPath) {
                return HttpResponse{401, R"({"code":"unauthorized","message":"invalid session"})", 0};
            }
            if (request.path == "/api/v1/auth/refresh") {
                return HttpResponse{200, jsonBody(tokenResponse("access-2", "refresh-2")), 0};
            }
            if (request.path == "/api/v1/auth/session") {
                return HttpResponse{200, jsonBody(sessionResponse()), 0};
            }
            return HttpResponse{404, R"({"message":"not found"})", 0};
        });

        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        client.setAuthToken(QStringLiteral("access-1"));
        client.setAccessTokenExpiresAt(futureTimestamp());
        client.setRefreshToken(QStringLiteral("refresh-1"));
        QSignalSpy expired(&client, &ApiClient::authExpired);
        QSignalSpy gone(&client, &ApiClient::playbackSessionGone);
        QSignalSpy failures(&client, &ApiClient::requestFailed);
        QSignalSpy seekFailed(&client, &ApiClient::seekFailed);
        QSignalSpy seekCompleted(&client, &ApiClient::seekCompleted);
        QSignalSpy finished(&client, &ApiClient::requestFinished);
        QStringList order;
        connect(&client, &ApiClient::playbackSessionGone, &client, [&order]() { order << QStringLiteral("gone"); });
        connect(&client, &ApiClient::seekFailed, &client, [&order]() { order << QStringLiteral("seekFailed"); });

        const quint64 ticket = client.beginRequestTicket();
        if (call == QStringLiteral("seek")) {
            client.seekPlayback(kPlaybackSessionId, 125.0);
        } else if (call == QStringLiteral("heartbeat")) {
            client.heartbeatSession(kPlaybackSessionId);
        } else {
            client.reportPlaybackProgress(kPlaybackSessionId, 125.0, 600.0, false, QStringLiteral("progress"));
        }
        client.endRequestTicket(ticket);

        QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 1, 5000);
        QCOMPARE(finished.first().at(1).toBool(), false);   // the request failed, as it did before
        QCOMPARE(finished.first().at(2).toMap().value("failed").toInt(), 1);
        QCOMPARE(gone.count(), 1);
        QCOMPARE(gone.first().at(0).toString(), kPlaybackSessionId);
        QCOMPARE(expired.count(), 0);
        QCOMPARE(failures.count(), 0);
        QCOMPARE(seekCompleted.count(), 0);
        QCOMPARE(client.authToken(), QStringLiteral("access-2"));
        QCOMPARE(client.refreshToken(), QStringLiteral("refresh-2"));
        QCOMPARE(server.countPath(path), 2);
        QCOMPARE(server.countPath("/api/v1/auth/refresh"), 1);
        if (call == QStringLiteral("seek")) {
            QCOMPARE(seekFailed.count(), 1);
            QCOMPARE(seekFailed.first().at(0).toString(), kPlaybackSessionId);
            QCOMPARE(seekFailed.first().at(1).toString(), QStringLiteral("The server ended this playback."));
            QCOMPARE(seekFailed.first().at(2).toDouble(), 125.0);
            QCOMPARE(order, (QStringList{QStringLiteral("gone"), QStringLiteral("seekFailed")}));
        } else {
            QCOMPARE(seekFailed.count(), 0);
        }

        // An ordinary request refused the same way still signs the person out.
        client.pollSession(kPlaybackSessionId);
        QTRY_COMPARE_WITH_TIMEOUT(expired.count(), 1, 5000);
        QCOMPARE(gone.count(), 1);
        QVERIFY(client.authToken().isEmpty());
        QVERIFY(client.refreshToken().isEmpty());
        QCOMPARE(server.countPath(pollPath), 2);
    }

    // A seek's other answers are as before: success is seekCompleted; a refusal for another reason
    // is seekFailed, now with its target, and requestFailed; and a 401 with no way to renew the
    // sign-in is such an ordinary failure, which signs nobody out.
    void a_seek_still_tells_its_success_and_its_ordinary_failures() {
        FakeHttpServer server;
        QVERIFY(server.start());
        const QByteArray seekPath = "/api/v1/sessions/" + kPlaybackSessionId.toUtf8() + "/seek";
        server.setHandler([seekPath](const HttpRequest &request) {
            if (request.path == seekPath) {
                const double target = QJsonDocument::fromJson(request.body).object().value("position_seconds").toDouble();
                if (target == 10.0) {
                    return HttpResponse{200, R"({"ok":true})", 0};
                }
                if (target == 20.0) {
                    return HttpResponse{500, R"({"code":"seek_failed","message":"could not seek"})", 0};
                }
                return HttpResponse{401, R"({"code":"unauthorized","message":"invalid session"})", 0};
            }
            return HttpResponse{404, R"({"message":"not found"})", 0};
        });

        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        client.setAuthToken(QStringLiteral("access-1"));
        client.setAccessTokenExpiresAt(futureTimestamp());
        QSignalSpy expired(&client, &ApiClient::authExpired);
        QSignalSpy gone(&client, &ApiClient::playbackSessionGone);
        QSignalSpy failures(&client, &ApiClient::requestFailed);
        QSignalSpy seekFailed(&client, &ApiClient::seekFailed);
        QSignalSpy seekCompleted(&client, &ApiClient::seekCompleted);

        client.seekPlayback(kPlaybackSessionId, 10.0);
        QTRY_COMPARE_WITH_TIMEOUT(seekCompleted.count(), 1, 5000);
        QCOMPARE(seekCompleted.first().at(0).toString(), kPlaybackSessionId);
        QCOMPARE(seekCompleted.first().at(1).toDouble(), 10.0);
        QCOMPARE(failures.count(), 0);

        client.seekPlayback(kPlaybackSessionId, 20.0);
        QTRY_COMPARE_WITH_TIMEOUT(seekFailed.count(), 1, 5000);
        QCOMPARE(seekFailed.at(0).at(1).toString(), QStringLiteral("could not seek"));
        QCOMPARE(seekFailed.at(0).at(2).toDouble(), 20.0);
        QTRY_COMPARE_WITH_TIMEOUT(failures.count(), 1, 5000);
        QCOMPARE(failures.at(0).at(0).toString(), QString::fromLatin1(seekPath));

        client.seekPlayback(kPlaybackSessionId, 30.0);
        QTRY_COMPARE_WITH_TIMEOUT(seekFailed.count(), 2, 5000);
        QCOMPARE(seekFailed.at(1).at(1).toString(), QStringLiteral("invalid session"));
        QCOMPARE(seekFailed.at(1).at(2).toDouble(), 30.0);
        QTRY_COMPARE_WITH_TIMEOUT(failures.count(), 2, 5000);
        QCOMPARE(expired.count(), 0);
        QCOMPARE(gone.count(), 0);
        QCOMPARE(client.authToken(), QStringLiteral("access-1"));
        QCOMPARE(seekCompleted.count(), 1);
    }

    void bitmap_preparation_is_reported_without_applying_a_seek_or_switch() {
        FakeHttpServer server;
        QVERIFY(server.start());
        const QByteArray sessionPath = "/api/v1/sessions/" + kPlaybackSessionId.toUtf8();
        server.setHandler([sessionPath, pendingSeek = true, evicted = true](const HttpRequest &request) mutable {
            const QJsonObject body = QJsonDocument::fromJson(request.body).object();
            const HttpResponse pending{409, R"({"code":"subtitle_preparing","message":"Preparing bitmap subtitles.","details":{"retry_after_ms":1250}})", 0};
            if (request.path == sessionPath + "/subtitles/select"
                && body.value("prepare_bitmap").toBool()) {
                return pending;
            }
            if (request.path == sessionPath + "/seek" && body.value("prepare_only").toBool()) {
                if (std::exchange(pendingSeek, false)) {
                    return pending;
                }
                return HttpResponse{200, R"({"ready":true})", 0};
            }
            if (request.path == sessionPath + "/seek" && body.value("prepare_bitmap").toBool()) {
                if (std::exchange(evicted, false)) {
                    return pending;
                }
                return HttpResponse{200, R"({"ok":true})", 0};
            }
            return HttpResponse{400, R"({"message":"missing preparation flag"})", 0};
        });

        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        client.setAuthToken(QStringLiteral("access-1"));
        client.setAccessTokenExpiresAt(futureTimestamp());
        QSignalSpy extras(&client, &ApiClient::playbackExtrasReceived);
        QSignalSpy failed(&client, &ApiClient::playbackExtrasFailed);
        QSignalSpy applied(&client, &ApiClient::seekCompleted);
        QSignalSpy prepareAgain(&client, &ApiClient::bitmapSeekPreparationRequired);
        client.selectPlaybackSubtitle(kPlaybackSessionId, QStringLiteral("embedded:2"),
                                      QString(64, QLatin1Char('a')), 18.5, true, -1, true);
        QTRY_COMPARE_WITH_TIMEOUT(extras.count(), 1, 5000);
        QCOMPARE(extras.at(0).at(1).toString(), QStringLiteral("subtitle-select"));
        const QVariantMap selection = extras.at(0).at(2).toMap();
        QCOMPARE(selection.value("status").toString(), QStringLiteral("preparing_bitmap"));
        QCOMPARE(selection.value("retry_after_ms").toInt(), 1250);
        QVERIFY(!selection.contains("session_id"));

        client.preparePlaybackBitmapSeek(kPlaybackSessionId, 18.5);
        QTRY_COMPARE_WITH_TIMEOUT(extras.count(), 2, 5000);
        QCOMPARE(extras.at(1).at(1).toString(), QStringLiteral("bitmap-seek-preparation"));
        const QVariantMap cold = extras.at(1).at(2).toMap();
        QCOMPARE(cold.value("status").toString(), QStringLiteral("preparing_bitmap"));
        QCOMPARE(cold.value("position_seconds").toDouble(), 18.5);
        client.preparePlaybackBitmapSeek(kPlaybackSessionId, 18.5);
        QTRY_COMPARE_WITH_TIMEOUT(extras.count(), 3, 5000);
        QVERIFY(extras.at(2).at(2).toMap().value("ready").toBool());
        QCOMPARE(applied.count(), 0);
        QCOMPARE(failed.count(), 0);

        client.seekPlayback(kPlaybackSessionId, 18.5, true);
        QTRY_COMPARE_WITH_TIMEOUT(prepareAgain.count(), 1, 5000);
        QCOMPARE(prepareAgain.first().at(1).toDouble(), 18.5);
        QCOMPARE(applied.count(), 0);
        client.seekPlayback(kPlaybackSessionId, 18.5, true);
        QTRY_COMPARE_WITH_TIMEOUT(applied.count(), 1, 5000);
        QCOMPARE(applied.at(0).at(1).toDouble(), 18.5);
    }

    // Signing out forgets the sign-in at once and tells the server with the old token. A change
    // of server meanwhile does not cancel or redirect the log-out request.
    void signing_out_telling_the_server_forgets_at_once_and_reports_the_answer() {
        FakeHttpServer server;
        QVERIFY(server.start());
        server.setHandler([](const HttpRequest &request) {
            if (request.path == "/api/v1/auth/logout") {
                return HttpResponse{200, R"({"ok":true})", 200};
            }
            return HttpResponse{404, R"({"message":"not found"})", 0};
        });

        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        client.setAuthToken(QStringLiteral("access-1"));
        client.setAccessTokenExpiresAt(futureTimestamp());
        client.setRefreshToken(QStringLiteral("refresh-1"));
        QSignalSpy expired(&client, &ApiClient::authExpired);
        QSignalSpy loggedOut(&client, &ApiClient::logoutCompleted);
        QSignalSpy told(&client, &ApiClient::serverToldOfSignOut);

        client.signOutTellingServer(5000);
        QVERIFY(client.authToken().isEmpty());
        QVERIFY(client.refreshToken().isEmpty());
        QCOMPARE(loggedOut.count(), 1);
        QCOMPARE(told.count(), 0);
        client.setBaseUrl(QStringLiteral("http://127.0.0.1:9"));

        QTRY_COMPARE_WITH_TIMEOUT(told.count(), 1, 5000);
        QCOMPARE(told.first().at(0).toBool(), true);
        QCOMPARE(told.first().at(1).toString(), QString());
        QCOMPARE(server.countPath("/api/v1/auth/logout"), 1);
        const HttpRequest *logout = findRequest(server.requests(), "/api/v1/auth/logout");
        QVERIFY(logout);
        QCOMPARE(logout->method, QByteArray("POST"));
        QCOMPARE(logout->headers.value("authorization"), QByteArray("Bearer access-1"));
        QCOMPARE(logout->headers.value("content-type"), QByteArray("application/json"));
        QJsonParseError parseError;
        const QJsonDocument body = QJsonDocument::fromJson(logout->body, &parseError);
        QCOMPARE(parseError.error, QJsonParseError::NoError);
        QVERIFY(body.isObject());
        QCOMPARE(expired.count(), 0);
        QCOMPARE(loggedOut.count(), 1);
    }

    // A server that answers too late: the request is given up after the limit and says so.
    void signing_out_telling_the_server_gives_up_after_the_limit() {
        FakeHttpServer server;
        QVERIFY(server.start());
        server.setHandler([](const HttpRequest &request) {
            if (request.path == "/api/v1/auth/logout") {
                return HttpResponse{200, R"({"ok":true})", 3000};
            }
            return HttpResponse{404, R"({"message":"not found"})", 0};
        });

        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        client.setAuthToken(QStringLiteral("access-1"));
        client.setAccessTokenExpiresAt(futureTimestamp());
        QSignalSpy told(&client, &ApiClient::serverToldOfSignOut);
        QSignalSpy failures(&client, &ApiClient::requestFailed);
        QElapsedTimer clock;
        clock.start();
        client.signOutTellingServer(10);    // raised to the least limit, 1000 ms
        QVERIFY(client.authToken().isEmpty());
        QTRY_COMPARE_WITH_TIMEOUT(told.count(), 1, 2500);
        const qint64 waited = clock.elapsed();
        QVERIFY2(waited >= 900 && waited < 2500, qPrintable(QString::number(waited)));
        QCOMPARE(told.first().at(0).toBool(), false);
        QVERIFY(!told.first().at(1).toString().isEmpty());
        QCOMPARE(failures.count(), 0);
    }

    // A renewal under way is dropped, and its late answer cannot sign the person in again.
    void signing_out_telling_the_server_drops_a_renewal_under_way() {
        FakeHttpServer server;
        QVERIFY(server.start());
        server.setHandler([](const HttpRequest &request) {
            if (request.path == "/api/v1/auth/refresh") {
                return HttpResponse{200, jsonBody(tokenResponse("access-2", "refresh-2")), 400};
            }
            if (request.path == "/api/v1/auth/session") {
                return HttpResponse{200, jsonBody(sessionResponse()), 0};
            }
            if (request.path == "/api/v1/auth/logout") {
                return HttpResponse{200, R"({"ok":true})", 0};
            }
            return HttpResponse{404, R"({"message":"not found"})", 0};
        });

        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        client.setAuthToken(QStringLiteral("access-1"));
        client.setAccessTokenExpiresAt(futureTimestamp());
        client.setRefreshToken(QStringLiteral("refresh-1"));
        QSignalSpy expired(&client, &ApiClient::authExpired);
        QSignalSpy told(&client, &ApiClient::serverToldOfSignOut);

        client.refreshAuth();
        QTRY_COMPARE_WITH_TIMEOUT(server.countPath("/api/v1/auth/refresh"), 1, 5000);
        client.signOutTellingServer(5000);
        QVERIFY(!client.refreshInFlight());
        QTRY_COMPARE_WITH_TIMEOUT(told.count(), 1, 5000);
        QTest::qWait(600);      // the renewal's answer comes back, and must change nothing
        QVERIFY(client.authToken().isEmpty());
        QVERIFY(client.refreshToken().isEmpty());
        QVERIFY(!client.refreshInFlight());
        QCOMPARE(server.countPath("/api/v1/auth/session"), 0);
        QCOMPARE(expired.count(), 0);
        QCOMPARE(findRequest(server.requests(), "/api/v1/auth/logout")->headers.value("authorization"),
                 QByteArray("Bearer access-1"));
    }

    // Signing in again while the log-out request is still out: its answer touches nothing.
    void signing_in_while_the_sign_out_is_still_out_stays_signed_in() {
        FakeHttpServer server;
        QVERIFY(server.start());
        server.setHandler([](const HttpRequest &request) {
            if (request.path == "/api/v1/auth/logout") {
                return HttpResponse{401, R"({"code":"unauthorized","message":"account session is no longer valid"})", 600};
            }
            if (request.path == "/api/v1/auth/login") {
                return HttpResponse{200, jsonBody(tokenResponse("access-3", "refresh-3")), 0};
            }
            if (request.path == "/api/v1/auth/session") {
                return HttpResponse{200, jsonBody(sessionResponse()), 0};
            }
            return HttpResponse{404, R"({"message":"not found"})", 0};
        });

        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        client.setAuthToken(QStringLiteral("access-1"));
        client.setAccessTokenExpiresAt(futureTimestamp());
        client.setRefreshToken(QStringLiteral("refresh-1"));
        QSignalSpy expired(&client, &ApiClient::authExpired);
        QSignalSpy told(&client, &ApiClient::serverToldOfSignOut);
        QSignalSpy loggedIn(&client, &ApiClient::loginSucceeded);
        QSignalSpy loggedOut(&client, &ApiClient::logoutCompleted);

        client.signOutTellingServer(5000);
        client.login(QStringLiteral("owner@example.test"), QStringLiteral("password"));
        QTRY_COMPARE_WITH_TIMEOUT(loggedIn.count(), 1, 5000);
        QCOMPARE(told.count(), 0);
        QTRY_COMPARE_WITH_TIMEOUT(told.count(), 1, 5000);
        QCOMPARE(told.first().at(0).toBool(), true);    // the server had already ended that sign-in
        QCOMPARE(client.authToken(), QStringLiteral("access-3"));
        QCOMPARE(client.refreshToken(), QStringLiteral("refresh-3"));
        QCOMPARE(client.activeProfileId(), kProfileId);
        QCOMPARE(loggedOut.count(), 1);
        QCOMPARE(expired.count(), 0);
    }

    // The server answers 401 both for a sign-in it has already ended and for an access token that
    // has merely run out. In the second case the sign-in is still alive there and was not ended,
    // so the client must not say that the server was told.
    void signing_out_with_an_access_token_that_ran_out_does_not_claim_the_server_was_told() {
        FakeHttpServer server;
        QVERIFY(server.start());
        server.setHandler([](const HttpRequest &request) {
            if (request.path == "/api/v1/auth/logout") {
                return HttpResponse{401, R"({"code":"unauthorized","message":"invalid or expired token"})", 0};
            }
            return HttpResponse{404, R"({"message":"not found"})", 0};
        });

        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        client.setAuthToken(QStringLiteral("access-1"));
        client.setAccessTokenExpiresAt(futureTimestamp());
        client.setRefreshToken(QStringLiteral("refresh-1"));
        QSignalSpy told(&client, &ApiClient::serverToldOfSignOut);

        client.signOutTellingServer(5000);
        QCOMPARE(client.authToken(), QString());        // signed out here all the same
        QTRY_COMPARE_WITH_TIMEOUT(told.count(), 1, 5000);
        QCOMPARE(told.first().at(0).toBool(), false);
        QVERIFY(!told.first().at(1).toString().isEmpty());
    }

    void signing_out_telling_the_server_with_no_sign_in_sends_nothing() {
        FakeHttpServer server;
        QVERIFY(server.start());
        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        QSignalSpy told(&client, &ApiClient::serverToldOfSignOut);
        QSignalSpy loggedOut(&client, &ApiClient::logoutCompleted);
        client.signOutTellingServer(5000);
        QCOMPARE(loggedOut.count(), 1);
        QTest::qWait(100);
        QCOMPARE(told.count(), 0);
        QCOMPARE(server.requests().size(), 0);
    }

    // logout() with a sign-in is unchanged: other requests are turned away until the server
    // answers, and only then is the sign-in forgotten.
    void logout_with_a_sign_in_still_waits_for_the_server() {
        FakeHttpServer server;
        QVERIFY(server.start());
        server.setHandler([](const HttpRequest &request) {
            if (request.path == "/api/v1/auth/logout") {
                return HttpResponse{200, R"({"ok":true})", 200};
            }
            return HttpResponse{200, "[]", 0};
        });

        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        client.setAuthToken(QStringLiteral("access-1"));
        client.setAccessTokenExpiresAt(futureTimestamp());
        client.setRefreshToken(QStringLiteral("refresh-1"));
        QSignalSpy loggedOut(&client, &ApiClient::logoutCompleted);
        QSignalSpy told(&client, &ApiClient::serverToldOfSignOut);
        QSignalSpy failures(&client, &ApiClient::requestFailed);
        client.logout();
        QCOMPARE(loggedOut.count(), 0);
        QCOMPARE(client.authToken(), QStringLiteral("access-1"));
        client.fetchLibrary();
        QCOMPARE(failures.count(), 1);
        QCOMPARE(failures.first().at(1).toString(), QStringLiteral("Sign-out is in progress."));
        QTRY_COMPARE_WITH_TIMEOUT(loggedOut.count(), 1, 5000);
        QVERIFY(client.authToken().isEmpty());
        QVERIFY(client.refreshToken().isEmpty());
        QCOMPARE(findRequest(server.requests(), "/api/v1/auth/logout")->headers.value("authorization"),
                 QByteArray("Bearer access-1"));
        QCOMPARE(server.countPath("/api/v1/library/items"), 0);
        QCOMPARE(told.count(), 0);
    }

    void a13_login_profile_switch_logout_and_server_switch_reset_state() {
        FakeHttpServer server;
        QVERIFY(server.start());
        server.setHandler([](const HttpRequest &request) {
            if (request.path == "/api/v1/auth/login") {
                return HttpResponse{200, jsonBody(tokenResponse("access-1", "refresh-1")), 0};
            }
            if (request.path == "/api/v1/auth/session") {
                return HttpResponse{200, jsonBody(sessionResponse()), 0};
            }
            if (request.path == "/api/v1/profiles") {
                return HttpResponse{200, jsonBody(QJsonObject{{"profiles", QJsonArray{
                    QJsonObject{{"id", kProfileId}, {"display_name", "Owner"}},
                    QJsonObject{{"id", kSecondProfileId}, {"display_name", "Guest"}},
                }}}), 0};
            }
            if (request.path == QByteArray("/api/v1/profiles/") + kSecondProfileId.toUtf8() + "/select") {
                return HttpResponse{200, jsonBody(sessionResponse(kSecondProfileId, "Guest", 2)), 50};
            }
            if (request.path == "/api/v1/auth/logout") {
                return HttpResponse{200, R"("ok")", 0};
            }
            if (request.path == "/api/v1/library/items") {
                return HttpResponse{200, "[]", 500};
            }
            return HttpResponse{404, R"({"message":"not found"})", 0};
        });

        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        client.setAuthToken(QStringLiteral("stale-access"));
        QSignalSpy loggedIn(&client, &ApiClient::loginSucceeded);
        QSignalSpy profiles(&client, &ApiClient::profilesReceived);
        QSignalSpy selected(&client, &ApiClient::profileSelected);
        QSignalSpy loggedOut(&client, &ApiClient::logoutCompleted);
        client.login(QStringLiteral("owner@example.test"), QStringLiteral("password"));
        QTRY_COMPARE_WITH_TIMEOUT(loggedIn.count(), 1, 5000);
        QCOMPARE(client.activeProfileId(), kProfileId);
        QCOMPARE(client.capabilityRevision(), 1);
        const HttpRequest *login = findRequest(server.requests(), "/api/v1/auth/login");
        QVERIFY(login);
        QVERIFY(!login->headers.contains("authorization"));

        client.fetchProfiles();
        QTRY_COMPARE_WITH_TIMEOUT(profiles.count(), 1, 5000);
        QCOMPARE(client.profiles().size(), 2);
        client.selectProfile(kSecondProfileId, QString());
        QSignalSpy transitionFailures(&client, &ApiClient::requestFailed);
        client.fetchLibrary();
        QTRY_VERIFY_WITH_TIMEOUT(transitionFailures.count() >= 1, 1000);
        QCOMPARE(server.countPath("/api/v1/library/items"), 0);
        QTRY_COMPARE_WITH_TIMEOUT(selected.count(), 1, 5000);
        QCOMPARE(client.activeProfileId(), kSecondProfileId);
        QCOMPARE(client.activeProfileName(), QStringLiteral("Guest"));

        client.logout();
        QTRY_COMPARE_WITH_TIMEOUT(loggedOut.count(), 1, 5000);
        QVERIFY(client.authToken().isEmpty());
        QVERIFY(client.refreshToken().isEmpty());

        client.setAuthToken(QStringLiteral("server-a-access"));
        client.setRefreshToken(QStringLiteral("server-a-refresh"));
        client.setAccessTokenExpiresAt(futureTimestamp());
        QSignalSpy libraries(&client, &ApiClient::libraryReceived);
        client.fetchLibrary();
        client.setBaseUrl(QStringLiteral("http://127.0.0.1:9"));
        QTest::qWait(650);
        QCOMPARE(libraries.count(), 0);
        QVERIFY(client.authToken().isEmpty());
        QVERIFY(client.refreshToken().isEmpty());
    }

    void n12_live_egress_status_and_cas_mutation_are_strict() {
        FakeHttpServer server;
        QVERIFY(server.start());
        const QJsonObject status{
            {"enabled", true},
            {"ready", true},
            {"activeBindings", 2},
            {"availableCapacity", 6},
            {"defaultPolicy", QJsonObject{
                {"mode", "off"},
                {"policyId", QJsonValue::Null},
                {"allowFallback", false},
            }},
            {"profiles", QJsonArray{
                QJsonObject{
                    {"id", "warp-default"},
                    {"name", "WARP"},
                    {"kind", "warp"},
                    {"selectableByProfiles", true},
                },
            }},
            {"assignments", QJsonArray{
                QJsonObject{
                    {"id", "70000000-0000-4000-8000-000000000007"},
                    {"scopeType", "profile"},
                    {"scopeKey", kProfileId},
                    {"mode", "prefer_protected"},
                    {"policyId", "warp-default"},
                    {"allowFallback", true},
                    {"revision", 7},
                },
            }},
        };
        server.setHandler([status](const HttpRequest &request) {
            if (request.path != "/api/v1/live/admin/egress") {
                return HttpResponse{404, R"({"message":"not found"})", 0};
            }
            if (request.method == "GET") {
                return HttpResponse{
                    200,
                    jsonBody(QJsonObject{{"data", status}}),
                    0,
                };
            }
            if (request.method == "PUT") {
                return HttpResponse{200, R"({"data":{"revision":8}})", 0};
            }
            return HttpResponse{405, R"({"message":"method not allowed"})", 0};
        });

        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        client.setAuthToken(QStringLiteral("live-admin-access"));
        client.setAccessTokenExpiresAt(futureTimestamp());
        QSignalSpy changed(&client, &ApiClient::liveEgressChanged);
        QSignalSpy failures(&client, &ApiClient::requestFailed);

        client.fetchLiveEgressStatus();
        QTRY_COMPARE_WITH_TIMEOUT(changed.count(), 1, 5000);
        QCOMPARE(client.liveEgressStatus().value("ready").toBool(), true);
        QCOMPARE(client.liveEgressStatus().value("availableCapacity").toInt(), 6);
        QCOMPARE(server.countPath("/api/v1/live/admin/egress"), 1);

        client.updateLiveEgressPolicy(
            QStringLiteral("profile"),
            kProfileId,
            QStringLiteral("prefer_protected"),
            QStringLiteral("warp-default"),
            true,
            7);
        QTRY_COMPARE_WITH_TIMEOUT(server.countPath("/api/v1/live/admin/egress"), 3, 5000);
        QCOMPARE(failures.count(), 0);
        const HttpRequest *mutation = findRequest(
            server.requests(), "/api/v1/live/admin/egress", 1);
        QVERIFY(mutation);
        QCOMPARE(mutation->method, QByteArray("PUT"));
        QCOMPARE(
            mutation->headers.value("authorization"),
            QByteArray("Bearer live-admin-access"));
        QCOMPARE(
            QJsonDocument::fromJson(mutation->body).object(),
            QJsonObject({
                {"scopeType", "profile"},
                {"scopeId", kProfileId},
                {"mode", "prefer_protected"},
                {"policyId", "warp-default"},
                {"allowFallback", true},
                {"expectedRevision", 7},
            }));

        client.updateLiveEgressPolicy(
            QStringLiteral("server_default"),
            QString(),
            QStringLiteral("require_protected"),
            QStringLiteral("warp-default"),
            true,
            0);
        QCOMPARE(failures.count(), 1);
        QCOMPARE(server.countPath("/api/v1/live/admin/egress"), 3);
    }

    void acquisition_polling_coalesces_overlapping_requests() {
        FakeHttpServer server;
        QVERIFY(server.start());
        const QByteArray acquisitionPath = "/api/v1/find/acquisition?limit=12";
        const QByteArray releasesPath =
            "/api/v1/acquisition/releases?state=review_required&limit=50";
        server.setHandler([acquisitionPath, releasesPath](const HttpRequest &request) {
            if (request.path == acquisitionPath && request.method == "GET") {
                return HttpResponse{
                    200,
                    jsonBody(QJsonObject{
                        {"items", QJsonArray{}},
                        {"activeCount", 0},
                        {"downloadingCount", 0},
                        {"needsAttentionCount", 0},
                    }),
                    150,
                };
            }
            if (request.path == releasesPath && request.method == "GET") {
                return HttpResponse{
                    200,
                    jsonBody(QJsonObject{{"releases", QJsonArray{}}}),
                    150,
                };
            }
            return HttpResponse{404, R"({"message":"not found"})", 0};
        });

        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        client.setAuthToken(QStringLiteral("owner-access"));
        client.setAccessTokenExpiresAt(futureTimestamp());
        QSignalSpy failures(&client, &ApiClient::requestFailed);

        for (int index = 0; index < 10; ++index) {
            client.fetchMediaAcquisition();
            client.fetchAcquisitionReleases(QStringLiteral("review_required"), QString(), 50);
        }

        QTRY_COMPARE_WITH_TIMEOUT(server.countPath(acquisitionPath), 1, 5000);
        QTRY_COMPARE_WITH_TIMEOUT(server.countPath(releasesPath), 1, 5000);
        QTest::qWait(75);
        QCOMPARE(server.countPath(acquisitionPath), 1);
        QCOMPARE(server.countPath(releasesPath), 1);

        QTRY_COMPARE_WITH_TIMEOUT(server.countPath(acquisitionPath), 2, 5000);
        QTRY_COMPARE_WITH_TIMEOUT(server.countPath(releasesPath), 2, 5000);
        QTest::qWait(225);
        QCOMPARE(server.countPath(acquisitionPath), 2);
        QCOMPARE(server.countPath(releasesPath), 2);
        QCOMPARE(failures.count(), 0);

        client.fetchMediaAcquisition();
        client.fetchAcquisitionReleases(QStringLiteral("review_required"), QString(), 50);
        QTRY_COMPARE_WITH_TIMEOUT(server.countPath(acquisitionPath), 3, 5000);
        QTRY_COMPARE_WITH_TIMEOUT(server.countPath(releasesPath), 3, 5000);
        QTest::qWait(175);
        QCOMPARE(failures.count(), 0);
    }

    void extension_uninstall_is_single_flight() {
        FakeHttpServer server;
        QVERIFY(server.start());
        const QString extensionId = QStringLiteral("elixir.live.sports_streams");
        const QByteArray catalogPath = "/api/v1/extensions/catalog";
        const QByteArray uninstallPath =
            "/api/v1/extensions/elixir.live.sports_streams/uninstall";
        int catalogRequestCount = 0;
        server.setHandler([
            &catalogRequestCount, catalogPath, uninstallPath, extensionId
        ](const HttpRequest &request) {
            if (request.path == catalogPath && request.method == "GET") {
                ++catalogRequestCount;
                const bool staleInstalledResponse = catalogRequestCount <= 2;
                const QJsonArray installed = staleInstalledResponse
                    ? QJsonArray{QJsonObject{
                        {"extension_id", extensionId},
                        {"name", "Sports Streams"},
                        {"version", "0.2.3"},
                        {"enabled", true},
                    }}
                    : QJsonArray{};
                return HttpResponse{
                    200,
                    jsonBody(QJsonObject{
                        {"installed", installed},
                        {"available", QJsonArray{}},
                        {"core_extensions", QJsonArray{}},
                    }),
                    catalogRequestCount == 2 ? 250 : 0,
                };
            }
            if (request.path == uninstallPath && request.method == "POST") {
                return HttpResponse{200, R"({"deleted":true})", 50};
            }
            if (request.path == "/api/v1/extensions/instances"
                && request.method == "GET") {
                return HttpResponse{200, "[]", 0};
            }
            if (request.path == "/api/v1/extensions/status-summary"
                && request.method == "GET") {
                return HttpResponse{200, "{}", 0};
            }
            return HttpResponse{404, R"({"message":"not found"})", 0};
        });

        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        client.setAuthToken(QStringLiteral("owner-access"));
        client.setAccessTokenExpiresAt(futureTimestamp());
        QSignalSpy uninstalled(&client, &ApiClient::extensionUninstalled);
        QSignalSpy failures(&client, &ApiClient::requestFailed);

        client.fetchExtensionsCatalog();
        QTRY_COMPARE_WITH_TIMEOUT(client.extensionsInstalled().size(), 1, 5000);

        client.fetchExtensionsCatalog();
        QTRY_COMPARE_WITH_TIMEOUT(server.countPath(catalogPath), 2, 5000);
        client.uninstallExtension(extensionId);
        client.uninstallExtension(extensionId);

        QCOMPARE(client.extensionUninstallingIds(), QStringList{extensionId});
        QTRY_COMPARE_WITH_TIMEOUT(server.countPath(uninstallPath), 1, 5000);
        QTRY_COMPARE_WITH_TIMEOUT(uninstalled.count(), 1, 5000);
        QCOMPARE(client.extensionUninstallingIds(), QStringList{});
        QCOMPARE(client.extensionsInstalled().size(), 0);
        QCOMPARE(uninstalled.first().at(0).toString(), extensionId);
        QCOMPARE(uninstalled.first().at(1).toString(), QStringLiteral("Sports Streams"));
        QTRY_COMPARE_WITH_TIMEOUT(server.countPath(catalogPath), 3, 5000);

        QTest::qWait(300);
        QCOMPARE(client.extensionsInstalled().size(), 0);
        QCOMPARE(server.countPath(uninstallPath), 1);
        QCOMPARE(failures.count(), 0);
    }

    void lpi2_extension_account_setup_uses_exact_instance_paths() {
        FakeHttpServer server;
        QVERIFY(server.start());
        const QString extensionId = QStringLiteral("example.live");
        const QString instanceId =
            QStringLiteral("80000000-0000-4000-8000-000000000008");
        const QString setupId =
            QStringLiteral("90000000-0000-4000-8000-000000000009");
        const QByteArray controlPath = QByteArray(
            "/api/v1/extensions/example.live/control-surface?instanceId=")
            + instanceId.toUtf8();
        const QByteArray actionPath = QByteArray(
            "/api/v1/extensions/example.live/control-surface/actions/disconnect_live_account?instanceId=")
            + instanceId.toUtf8();
        const QByteArray setupPath = QByteArray(
            "/api/v1/extensions/example.live/instances/")
            + instanceId.toUtf8() + "/account-setup";
        const QByteArray statusPath = setupPath + "/" + setupId.toUtf8();
        const QJsonObject surface{
            {"extensionId", extensionId},
            {"instanceId", instanceId},
            {"sections", QJsonArray{}},
            {"actions", QJsonArray{}},
        };
        server.setHandler([
            controlPath, actionPath, setupPath, statusPath, surface,
            extensionId, instanceId, setupId
        ](const HttpRequest &request) {
            if (request.path == controlPath && request.method == "GET") {
                return HttpResponse{200, jsonBody(surface), 0};
            }
            if (request.path == controlPath && request.method == "PUT") {
                return HttpResponse{200, jsonBody(surface), 0};
            }
            if (request.path == actionPath && request.method == "POST") {
                return HttpResponse{
                    200,
                    jsonBody(QJsonObject{
                        {"success", true},
                        {"message", "Account disconnected."},
                        {"controlSurface", surface},
                    }),
                    0,
                };
            }
            if (request.path == setupPath && request.method == "POST") {
                return HttpResponse{
                    200,
                    jsonBody(QJsonObject{
                        {"setupId", setupId},
                        {"extensionId", extensionId},
                        {"instanceId", instanceId},
                        {"configureUrl", "https://provider.example/configure"},
                    }),
                    0,
                };
            }
            if (request.path == statusPath && request.method == "GET") {
                return HttpResponse{
                    200,
                    jsonBody(QJsonObject{
                        {"setupId", setupId},
                        {"extensionId", extensionId},
                        {"instanceId", instanceId},
                        {"status", "completed"},
                        {"completed", true},
                    }),
                    0,
                };
            }
            return HttpResponse{404, R"({"message":"not found"})", 0};
        });

        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        client.setAuthToken(QStringLiteral("owner-access"));
        client.setAccessTokenExpiresAt(futureTimestamp());
        QSignalSpy surfaceChanged(&client, &ApiClient::extensionControlSurfaceChanged);
        QSignalSpy settingsUpdated(
            &client, &ApiClient::extensionControlSettingsUpdated);
        QSignalSpy actionCompleted(&client, &ApiClient::extensionControlActionCompleted);
        QSignalSpy setupStarted(&client, &ApiClient::extensionAccountSetupStarted);
        QSignalSpy setupStatus(&client, &ApiClient::extensionAccountSetupStatusReceived);
        QSignalSpy setupCompleted(&client, &ApiClient::extensionAccountSetupCompleted);
        QSignalSpy failures(&client, &ApiClient::requestFailed);

        client.fetchExtensionControlSurfaceForInstance(extensionId, instanceId);
        QTRY_COMPARE_WITH_TIMEOUT(surfaceChanged.count(), 1, 5000);
        client.updateExtensionControlSurfaceSettingsForInstance(
            extensionId,
            instanceId,
            QVariantMap{
                {"plutoPassword", "plain-password"},
                {"plutoUsername", "viewer@example.com"},
            });
        QTRY_COMPARE_WITH_TIMEOUT(settingsUpdated.count(), 1, 5000);
        QCOMPARE(settingsUpdated.first().at(0).toString(), extensionId);
        QCOMPARE(settingsUpdated.first().at(1).toString(), instanceId);
        QCOMPARE(
            settingsUpdated.first().at(2).toStringList(),
            QStringList({"plutoPassword", "plutoUsername"}));
        client.invokeExtensionControlActionForInstance(
            extensionId,
            instanceId,
            QStringLiteral("disconnect_live_account"));
        QTRY_COMPARE_WITH_TIMEOUT(actionCompleted.count(), 1, 5000);
        client.startExtensionAccountSetup(extensionId, instanceId);
        QTRY_COMPARE_WITH_TIMEOUT(setupStarted.count(), 1, 5000);
        QCOMPARE(setupStarted.first().at(2).toString(), setupId);
        client.checkExtensionAccountSetup(extensionId, instanceId, setupId);
        QTRY_COMPARE_WITH_TIMEOUT(setupStatus.count(), 1, 5000);
        QTRY_COMPARE_WITH_TIMEOUT(setupCompleted.count(), 1, 5000);
        QCOMPARE(setupStatus.first().at(3).toBool(), true);
        QCOMPARE(failures.count(), 0);

        QCOMPARE(server.countPath(controlPath), 2);
        QCOMPARE(server.countPath(actionPath), 1);
        QCOMPARE(server.countPath(setupPath), 1);
        QCOMPARE(server.countPath(statusPath), 1);
        for (const HttpRequest &request : server.requests()) {
            QCOMPARE(request.headers.value("authorization"),
                     QByteArray("Bearer owner-access"));
        }
        const HttpRequest *action = findRequest(server.requests(), actionPath);
        QVERIFY(action);
        QCOMPARE(QJsonDocument::fromJson(action->body).object(), QJsonObject{});
        const HttpRequest *settingsUpdate =
            findRequest(server.requests(), controlPath, 1);
        QVERIFY(settingsUpdate);
        const QJsonObject expectedSettingsUpdate{
            {
                "values",
                QJsonObject{
                    {"plutoPassword", "plain-password"},
                    {"plutoUsername", "viewer@example.com"},
                },
            },
        };
        QCOMPARE(
            QJsonDocument::fromJson(settingsUpdate->body).object(),
            expectedSettingsUpdate);
    }

    void lpi2_extension_control_ignores_stale_surface_after_account_save() {
        FakeHttpServer server;
        QVERIFY(server.start());
        const QString extensionId = QStringLiteral("example.live");
        const QString instanceId =
            QStringLiteral("80000000-0000-4000-8000-000000000008");
        const QByteArray controlPath = QByteArray(
            "/api/v1/extensions/example.live/control-surface?instanceId=")
            + instanceId.toUtf8();
        const QJsonObject staleSurface{
            {"extensionId", extensionId},
            {"instanceId", instanceId},
            {"status", QJsonObject{{"health", "needs_setup"}}},
            {"sections", QJsonArray{}},
        };
        const QJsonObject connectedSurface{
            {"extensionId", extensionId},
            {"instanceId", instanceId},
            {"status", QJsonObject{{"health", "healthy"}}},
            {"sections", QJsonArray{}},
        };
        server.setHandler(
            [controlPath, staleSurface, connectedSurface](const HttpRequest &request) {
                if (request.path != controlPath) {
                    return HttpResponse{404, R"({"message":"not found"})", 0};
                }
                if (request.method == "GET") {
                    return HttpResponse{200, jsonBody(staleSurface), 250};
                }
                if (request.method == "PUT") {
                    return HttpResponse{200, jsonBody(connectedSurface), 0};
                }
                return HttpResponse{405, R"({"message":"method not allowed"})", 0};
            });

        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        client.setAuthToken(QStringLiteral("owner-access"));
        client.setAccessTokenExpiresAt(futureTimestamp());
        QSignalSpy settingsUpdated(
            &client, &ApiClient::extensionControlSettingsUpdated);
        QSignalSpy failures(&client, &ApiClient::requestFailed);

        client.fetchExtensionControlSurfaceForInstance(extensionId, instanceId);
        QTRY_COMPARE_WITH_TIMEOUT(server.countPath(controlPath), 1, 5000);
        client.updateExtensionControlSurfaceSettingsForInstance(
            extensionId,
            instanceId,
            QVariantMap{
                {"plutoPassword", "plain-password"},
                {"plutoUsername", "viewer@example.com"},
            });

        QTRY_COMPARE_WITH_TIMEOUT(settingsUpdated.count(), 1, 5000);
        QCOMPARE(
            client.extensionControlSurface()
                .value("status").toMap()
                .value("health").toString(),
            QStringLiteral("healthy"));
        QTest::qWait(350);
        QCOMPARE(
            client.extensionControlSurface()
                .value("status").toMap()
                .value("health").toString(),
            QStringLiteral("healthy"));
        QCOMPARE(client.extensionControlLoading(), false);
        QCOMPARE(server.countPath(controlPath), 2);
        QCOMPARE(failures.count(), 0);
    }

    // ---- the sign-in card's calls ----

    void card_sign_in_that_works_tells_every_detail_after_the_old_signals() {
        FakeHttpServer server;
        QVERIFY(server.start());
        server.setHandler([](const HttpRequest &request) {
            if (request.path == "/api/v1/auth/login") {
                return HttpResponse{200, jsonBody(tokenResponse("access-1", "refresh-1")), 0};
            }
            if (request.path == "/api/v1/auth/session") {
                return HttpResponse{200, jsonBody(sessionResponse()), 0};
            }
            return HttpResponse{404, R"({"code":"not_found","message":"not found"})", 0};
        });
        LogCapture logs;
        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        QStringList *names = recordAccountSignals(client);
        QSignalSpy finished(&client, &ApiClient::accountRequestFinished);
        const quint64 id = client.signIn(QStringLiteral(" sam@example.test "), QStringLiteral("secret-password-1"));
        QVERIFY(id != 0);
        QCOMPARE(finished.count(), 0);      // never from inside the call
        QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 1, 5000);
        QCOMPARE(finished.at(0).at(0).toULongLong(), id);
        QCOMPARE(finished.at(0).at(1).toBool(), true);
        const QVariantMap detail = finished.at(0).at(2).toMap();
        QCOMPARE(detail.value("kind").toString(), QStringLiteral("signIn"));
        QCOMPARE(detail.value("stage").toString(), QStringLiteral("request"));
        QCOMPARE(detail.value("status").toInt(), 200);
        QCOMPARE(detail.value("code").toString(), QString());
        QCOMPARE(detail.value("message").toString(), QString());
        QCOMPARE(detail.value("answered").toBool(), true);
        QCOMPARE(detail.value("readable").toBool(), true);
        QCOMPARE(detail.value("cancelled").toBool(), false);
        QVERIFY(!detail.contains("resetCode"));
        QCOMPARE(*names, (QStringList{"loginSucceeded", "accountRequestFinished"}));
        QCOMPARE(client.authToken(), QStringLiteral("access-1"));
        // The same request as the older call sends.
        const QJsonObject body = QJsonDocument::fromJson(findRequest(server.requests(), "/api/v1/auth/login")->body).object();
        QCOMPARE(body.value("email").toString(), QStringLiteral("sam@example.test"));
        QCOMPARE(body.value("remember_device").toBool(), true);
        QVERIFY(!findRequest(server.requests(), "/api/v1/auth/login")->headers.contains("authorization"));
        QVERIFY(!logs.contains(QStringLiteral("secret-password-1")));
        // A new number for every call.
        const quint64 second = client.signIn(QStringLiteral("sam@example.test"), QStringLiteral("secret-password-1"));
        QVERIFY(second != 0 && second != id);
        QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 2, 5000);
        QCOMPARE(finished.at(1).at(0).toULongLong(), second);
    }

    void card_sign_in_refused_or_unanswered_tells_status_code_and_order() {
        FakeHttpServer server;
        QVERIFY(server.start());
        server.setHandler([](const HttpRequest &request) {
            const QJsonObject body = QJsonDocument::fromJson(request.body).object();
            if (body.value("password").toString().isEmpty()) {
                return serverError(400, "bad_request", "email and password are required");
            }
            return serverError(401, "unauthorized", "invalid credentials");
        });
        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        QStringList *names = recordAccountSignals(client);
        QSignalSpy finished(&client, &ApiClient::accountRequestFinished);

        const quint64 wrong = client.signIn(QStringLiteral("sam@example.test"), QStringLiteral("wrong-password"));
        QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 1, 5000);
        QCOMPARE(finished.at(0).at(0).toULongLong(), wrong);
        QCOMPARE(finished.at(0).at(1).toBool(), false);
        QVariantMap detail = finished.at(0).at(2).toMap();
        QCOMPARE(detail.value("status").toInt(), 401);
        QCOMPARE(detail.value("code").toString(), QStringLiteral("unauthorized"));
        QCOMPARE(detail.value("message").toString(), QStringLiteral("invalid credentials"));
        QCOMPARE(detail.value("stage").toString(), QStringLiteral("request"));
        QCOMPARE(detail.value("answered").toBool(), true);
        QCOMPARE(detail.value("readable").toBool(), true);
        QCOMPARE(detail.value("cancelled").toBool(), false);
        QCOMPARE(*names, (QStringList{"loginFailed", "requestFailedDetailed", "requestFailed", "accountRequestFinished"}));

        names->clear();
        client.signIn(QStringLiteral("sam@example.test"), QString());
        QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 2, 5000);
        detail = finished.at(1).at(2).toMap();
        QCOMPARE(detail.value("status").toInt(), 400);
        QCOMPARE(detail.value("code").toString(), QStringLiteral("bad_request"));
        QCOMPARE(*names, (QStringList{"loginFailed", "requestFailedDetailed", "requestFailed", "accountRequestFinished"}));

        // Nothing listening.
        names->clear();
        client.setBaseUrl(QStringLiteral("http://127.0.0.1:%1").arg(freePort()));
        client.signIn(QStringLiteral("sam@example.test"), QStringLiteral("password"));
        QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 3, 5000);
        detail = finished.at(2).at(2).toMap();
        QCOMPARE(detail.value("status").toInt(), 0);
        QCOMPARE(detail.value("answered").toBool(), false);
        QCOMPARE(detail.value("readable").toBool(), false);
        QCOMPARE(detail.value("code").toString(), QString());
        QVERIFY(!detail.value("message").toString().isEmpty());
        QCOMPARE(*names, (QStringList{"loginFailed", "requestFailedDetailed", "requestFailed", "accountRequestFinished"}));
    }

    void card_sign_in_to_a_web_page_that_is_not_elixir_is_not_readable() {
        FakeHttpServer server;
        QVERIFY(server.start());
        int status = 200;
        server.setHandler([&status](const HttpRequest &) { return HttpResponse{status, kWebPage, 0}; });
        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        QSignalSpy finished(&client, &ApiClient::accountRequestFinished);
        QSignalSpy loginFailed(&client, &ApiClient::loginFailed);
        client.signIn(QStringLiteral("sam@example.test"), QStringLiteral("password"));
        QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 1, 5000);
        QVariantMap detail = finished.at(0).at(2).toMap();
        QCOMPARE(finished.at(0).at(1).toBool(), false);
        QCOMPARE(detail.value("status").toInt(), 200);
        QCOMPARE(detail.value("answered").toBool(), true);
        QCOMPARE(detail.value("readable").toBool(), false);
        QCOMPARE(detail.value("code").toString(), QString());
        QCOMPARE(loginFailed.count(), 1);

        status = 404;
        client.signIn(QStringLiteral("sam@example.test"), QStringLiteral("password"));
        QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 2, 5000);
        detail = finished.at(1).at(2).toMap();
        QCOMPARE(detail.value("status").toInt(), 404);
        QCOMPARE(detail.value("answered").toBool(), true);
        QCOMPARE(detail.value("readable").toBool(), false);
        QCOMPARE(detail.value("code").toString(), QString());
        QCOMPARE(loginFailed.count(), 2);
    }

    void card_sign_in_whose_session_check_is_refused_says_stage_session() {
        FakeHttpServer server;
        QVERIFY(server.start());
        server.setHandler([](const HttpRequest &request) {
            if (request.path == "/api/v1/auth/login") {
                return HttpResponse{200, jsonBody(tokenResponse("access-1", "refresh-1")), 0};
            }
            if (request.path == "/api/v1/auth/session") {
                return serverError(401, "unauthorized", "account session is no longer valid");
            }
            if (request.path == "/api/v1/auth/refresh") {
                return serverError(401, "unauthorized", "invalid refresh token or account session");
            }
            return HttpResponse{404, R"({"code":"not_found","message":"not found"})", 0};
        });
        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        QSignalSpy finished(&client, &ApiClient::accountRequestFinished);
        QSignalSpy loginFailed(&client, &ApiClient::loginFailed);
        QSignalSpy loginSucceeded(&client, &ApiClient::loginSucceeded);
        client.signIn(QStringLiteral("sam@example.test"), QStringLiteral("password"));
        QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 1, 5000);
        QCOMPARE(finished.at(0).at(1).toBool(), false);
        const QVariantMap detail = finished.at(0).at(2).toMap();
        QCOMPARE(detail.value("stage").toString(), QStringLiteral("session"));
        QCOMPARE(detail.value("status").toInt(), 401);
        QCOMPARE(detail.value("code").toString(), QStringLiteral("unauthorized"));
        QCOMPARE(detail.value("answered").toBool(), true);
        QCOMPARE(detail.value("cancelled").toBool(), false);
        QCOMPARE(loginFailed.count(), 1);
        QCOMPARE(loginSucceeded.count(), 0);
        QVERIFY(client.authToken().isEmpty());
        QTest::qWait(100);
        QCOMPARE(finished.count(), 1);
    }

    void card_sign_in_dropped_by_a_change_of_server_is_told_cancelled() {
        FakeHttpServer server;
        QVERIFY(server.start());
        server.setHandler([](const HttpRequest &) {
            return HttpResponse{200, jsonBody(tokenResponse("access-1", "refresh-1")), 400};
        });
        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        QSignalSpy finished(&client, &ApiClient::accountRequestFinished);
        QSignalSpy loginFailed(&client, &ApiClient::loginFailed);
        const quint64 id = client.signIn(QStringLiteral("sam@example.test"), QStringLiteral("password"));
        QTRY_COMPARE_WITH_TIMEOUT(server.countPath("/api/v1/auth/login"), 1, 5000);
        client.setBaseUrl(QStringLiteral("http://127.0.0.1:%1").arg(freePort()));
        QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 1, 5000);
        QCOMPARE(finished.at(0).at(0).toULongLong(), id);
        QCOMPARE(finished.at(0).at(1).toBool(), false);
        const QVariantMap detail = finished.at(0).at(2).toMap();
        QCOMPARE(detail.value("cancelled").toBool(), true);
        QCOMPARE(detail.value("answered").toBool(), false);
        QCOMPARE(detail.value("status").toInt(), 0);
        QCOMPARE(loginFailed.count(), 0);       // as today: a dropped sign-in tells nothing old
        QTest::qWait(600);
        QCOMPARE(finished.count(), 1);
        QVERIFY(client.authToken().isEmpty());
    }

    void card_two_sign_ins_out_at_once_each_tell_their_own_number() {
        FakeHttpServer server;
        QVERIFY(server.start());
        server.setHandler([](const HttpRequest &request) {
            if (request.path == "/api/v1/auth/login") {
                const QJsonObject body = QJsonDocument::fromJson(request.body).object();
                if (body.value("password").toString() == QStringLiteral("late-and-wrong")) {
                    return serverError(401, "unauthorized", "invalid credentials", 400);
                }
                return HttpResponse{200, jsonBody(tokenResponse("access-1", "refresh-1")), 0};
            }
            if (request.path == "/api/v1/auth/session") {
                return HttpResponse{200, jsonBody(sessionResponse()), 0};
            }
            return HttpResponse{404, R"({"code":"not_found","message":"not found"})", 0};
        });
        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        QSignalSpy finished(&client, &ApiClient::accountRequestFinished);
        const quint64 first = client.signIn(QStringLiteral("sam@example.test"), QStringLiteral("late-and-wrong"));
        const quint64 second = client.signIn(QStringLiteral("sam@example.test"), QStringLiteral("right-password"));
        QVERIFY(first != second);
        QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 2, 5000);
        QCOMPARE(finished.at(0).at(0).toULongLong(), second);
        QCOMPARE(finished.at(0).at(1).toBool(), true);
        QCOMPARE(finished.at(1).at(0).toULongLong(), first);
        QCOMPARE(finished.at(1).at(1).toBool(), false);
        QCOMPARE(finished.at(1).at(2).toMap().value("status").toInt(), 401);
    }

    void card_create_account_tells_a_taken_email_and_a_short_password() {
        FakeHttpServer server;
        QVERIFY(server.start());
        server.setHandler([](const HttpRequest &request) {
            if (request.path != "/api/v1/auth/signup") {
                return HttpResponse{404, R"({"code":"not_found","message":"not found"})", 0};
            }
            const QJsonObject body = QJsonDocument::fromJson(request.body).object();
            if (body.value("password").toString().size() < 8) {
                return serverError(400, "bad_request", "email required and password must be at least 8 characters");
            }
            return serverError(409, "conflict", "email already registered");
        });
        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        QStringList *names = recordAccountSignals(client);
        QSignalSpy finished(&client, &ApiClient::accountRequestFinished);
        const quint64 taken = client.createAccount(QStringLiteral("sam@example.test"), QStringLiteral("long-enough"));
        QVERIFY(taken != 0);
        QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 1, 5000);
        QVariantMap detail = finished.at(0).at(2).toMap();
        QCOMPARE(finished.at(0).at(0).toULongLong(), taken);
        QCOMPARE(detail.value("kind").toString(), QStringLiteral("createAccount"));
        QCOMPARE(detail.value("status").toInt(), 409);
        QCOMPARE(detail.value("code").toString(), QStringLiteral("conflict"));
        QCOMPARE(detail.value("readable").toBool(), true);
        QCOMPARE(*names, (QStringList{"loginFailed", "requestFailedDetailed", "requestFailed", "accountRequestFinished"}));
        QCOMPARE(server.countPath("/api/v1/auth/signup"), 1);

        client.createAccount(QStringLiteral("alex@example.test"), QStringLiteral("short"));
        QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 2, 5000);
        detail = finished.at(1).at(2).toMap();
        QCOMPARE(detail.value("status").toInt(), 400);
        QCOMPARE(detail.value("code").toString(), QStringLiteral("bad_request"));
    }

    void card_reset_start_gives_the_code_in_detail_and_never_in_a_log() {
        FakeHttpServer server;
        QVERIFY(server.start());
        const QString code = QStringLiteral("5b9a2f10-1c2d-4e3f-8a9b-0c1d2e3f4a5b");
        const QString expires = QDateTime::currentDateTimeUtc().addSecs(900).toString(Qt::ISODateWithMs);
        server.setHandler([&](const HttpRequest &request) {
            const QJsonObject body = QJsonDocument::fromJson(request.body).object();
            if (body.value("email").toString().isEmpty()) {
                return serverError(400, "bad_request", "email is required");
            }
            return HttpResponse{200, jsonBody(QJsonObject{{"token", code}, {"expires_at", expires}}), 0};
        });
        LogCapture logs;
        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        QStringList *names = recordAccountSignals(client);
        QSignalSpy started(&client, &ApiClient::passwordResetStarted);
        QSignalSpy finished(&client, &ApiClient::accountRequestFinished);
        const quint64 id = client.askPasswordReset(QStringLiteral("sam@example.test"));
        QVERIFY(id != 0);
        QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 1, 5000);
        QCOMPARE(finished.at(0).at(1).toBool(), true);
        QVariantMap detail = finished.at(0).at(2).toMap();
        QCOMPARE(detail.value("kind").toString(), QStringLiteral("resetStart"));
        QCOMPARE(detail.value("resetCode").toString(), code);
        QCOMPARE(detail.value("expiresAt").toString(), expires);
        QCOMPARE(detail.value("status").toInt(), 200);
        QCOMPARE(detail.value("readable").toBool(), true);
        QCOMPARE(started.count(), 1);
        QCOMPARE(started.at(0).at(0).toString(), code);
        QCOMPARE(*names, (QStringList{"passwordResetStarted", "accountRequestFinished"}));
        QVERIFY(logs.count() > 0);      // the request was logged, but not the code
        QVERIFY(!logs.contains(code));

        client.askPasswordReset(QString());
        QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 2, 5000);
        detail = finished.at(1).at(2).toMap();
        QCOMPARE(finished.at(1).at(1).toBool(), false);
        QCOMPARE(detail.value("status").toInt(), 400);
        QVERIFY(!detail.contains("resetCode"));
    }

    // The server answers a reset that worked with the plain word "ok".
    void complete_password_reset_takes_the_servers_plain_ok() {
        FakeHttpServer server;
        QVERIFY(server.start());
        server.setHandler([](const HttpRequest &) { return HttpResponse{200, R"("ok")", 0}; });
        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        QSignalSpy completed(&client, &ApiClient::passwordResetCompleted);
        QSignalSpy failed(&client, &ApiClient::passwordResetFailed);
        QSignalSpy requestFailed(&client, &ApiClient::requestFailed);
        client.completePasswordReset(QStringLiteral("code"), QStringLiteral("new-password"));
        QTRY_COMPARE_WITH_TIMEOUT(completed.count() + failed.count(), 1, 5000);
        QCOMPARE(completed.count(), 1);
        QCOMPARE(failed.count(), 0);
        QCOMPARE(requestFailed.count(), 0);
    }

    void card_reset_complete_tells_ok_a_wrong_code_and_a_short_password() {
        FakeHttpServer server;
        QVERIFY(server.start());
        server.setHandler([](const HttpRequest &request) {
            const QJsonObject body = QJsonDocument::fromJson(request.body).object();
            if (body.value("new_password").toString().size() < 8) {
                return serverError(400, "bad_request", "new password must be at least 8 characters");
            }
            if (body.value("token").toString() != QStringLiteral("good-code")) {
                return serverError(400, "bad_request", "invalid token");
            }
            return HttpResponse{200, R"("ok")", 0};
        });
        LogCapture logs;
        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        QStringList *names = recordAccountSignals(client);
        QSignalSpy finished(&client, &ApiClient::accountRequestFinished);
        const quint64 id = client.finishPasswordReset(QStringLiteral("good-code"), QStringLiteral("new-password-1"));
        QVERIFY(id != 0);
        QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 1, 5000);
        QCOMPARE(finished.at(0).at(1).toBool(), true);
        QVariantMap detail = finished.at(0).at(2).toMap();
        QCOMPARE(detail.value("kind").toString(), QStringLiteral("resetComplete"));
        QCOMPARE(detail.value("status").toInt(), 200);
        QCOMPARE(detail.value("readable").toBool(), true);
        QCOMPARE(*names, (QStringList{"passwordResetCompleted", "accountRequestFinished"}));

        names->clear();
        client.finishPasswordReset(QStringLiteral("old-code"), QStringLiteral("new-password-1"));
        QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 2, 5000);
        detail = finished.at(1).at(2).toMap();
        QCOMPARE(finished.at(1).at(1).toBool(), false);
        QCOMPARE(detail.value("status").toInt(), 400);
        QCOMPARE(detail.value("code").toString(), QStringLiteral("bad_request"));
        QCOMPARE(detail.value("message").toString(), QStringLiteral("invalid token"));
        QCOMPARE(*names, (QStringList{"passwordResetFailed", "requestFailedDetailed", "requestFailed", "accountRequestFinished"}));

        client.finishPasswordReset(QStringLiteral("good-code"), QStringLiteral("short"));
        QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 3, 5000);
        detail = finished.at(2).at(2).toMap();
        QCOMPARE(detail.value("message").toString(), QStringLiteral("new password must be at least 8 characters"));
        QVERIFY(!logs.contains(QStringLiteral("good-code")));
        QVERIFY(!logs.contains(QStringLiteral("new-password-1")));

        // A web page that answers 200 is no reset that worked.
        server.setHandler([](const HttpRequest &) { return HttpResponse{200, kWebPage, 0}; });
        client.finishPasswordReset(QStringLiteral("good-code"), QStringLiteral("new-password-1"));
        QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 4, 5000);
        QCOMPARE(finished.at(3).at(1).toBool(), false);
        QCOMPARE(finished.at(3).at(2).toMap().value("readable").toBool(), false);
    }

    void old_sign_in_calls_keep_their_signals_and_their_order() {
        FakeHttpServer server;
        QVERIFY(server.start());
        server.setHandler([](const HttpRequest &request) {
            if (request.path == "/api/v1/auth/signup") {
                return serverError(409, "conflict", "email already registered");
            }
            return serverError(401, "unauthorized", "invalid credentials");
        });
        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        QStringList *names = recordAccountSignals(client);
        QSignalSpy failedText(&client, &ApiClient::loginFailed);
        client.login(QStringLiteral("sam@example.test"), QStringLiteral("wrong"));
        QTRY_COMPARE_WITH_TIMEOUT(names->size(), 3, 5000);
        QCOMPARE(*names, (QStringList{"loginFailed", "requestFailedDetailed", "requestFailed"}));
        QCOMPARE(failedText.at(0).at(0).toString(), QStringLiteral("invalid credentials"));
        names->clear();
        client.signup(QStringLiteral("sam@example.test"), QStringLiteral("long-enough"));
        QTRY_COMPARE_WITH_TIMEOUT(names->size(), 3, 5000);
        QCOMPARE(*names, (QStringList{"loginFailed", "requestFailedDetailed", "requestFailed"}));
        QCOMPARE(failedText.at(1).at(0).toString(), QStringLiteral("email already registered"));
        QTest::qWait(100);
        QCOMPARE(names->size(), 3);     // an older call tells nothing new
    }

    void check_server_reads_an_elixir_health_answer() {
        FakeHttpServer server;
        QVERIFY(server.start());
        QJsonValue name = QStringLiteral("Living Room Server");
        server.setHandler([&name](const HttpRequest &request) {
            if (request.path == "/health") {
                return HttpResponse{200, jsonBody(elixirHealth(name)), 0};
            }
            return HttpResponse{404, R"({"code":"not_found","message":"not found"})", 0};
        });
        ApiClient client;
        const QString kept = QStringLiteral("http://127.0.0.1:%1").arg(freePort());
        client.setBaseUrl(kept);
        client.setAuthToken(QStringLiteral("access-1"));
        QSignalSpy checked(&client, &ApiClient::serverChecked);
        const QString address = server.baseUrl();
        const quint64 id = client.checkServer(address);
        QVERIFY(id != 0);
        QCOMPARE(checked.count(), 0);
        QTRY_COMPARE_WITH_TIMEOUT(checked.count(), 1, 5000);
        QCOMPARE(checked.at(0).at(0).toULongLong(), id);
        QVariantMap result = checked.at(0).at(1).toMap();
        QCOMPARE(result.value("address").toString(), address);
        QCOMPARE(result.value("answered").toBool(), true);
        QCOMPARE(result.value("status").toInt(), 200);
        QCOMPARE(result.value("isElixir").toBool(), true);
        QCOMPARE(result.value("name").toString(), QStringLiteral("Living Room Server"));
        QCOMPARE(result.value("timedOut").toBool(), false);
        QVERIFY(!findRequest(server.requests(), "/health")->headers.contains("authorization"));
        QCOMPARE(client.baseUrl(), kept);
        QCOMPARE(client.authToken(), QStringLiteral("access-1"));

        name = QJsonValue::Null;
        client.checkServer(address + QStringLiteral("/"));
        QTRY_COMPARE_WITH_TIMEOUT(checked.count(), 2, 5000);
        result = checked.at(1).at(1).toMap();
        QCOMPARE(result.value("isElixir").toBool(), true);
        QCOMPARE(result.value("name").toString(), QString());
        QCOMPARE(result.value("address").toString(), address + QStringLiteral("/"));
    }

    void check_server_tells_a_page_that_is_not_elixir_and_nothing_listening() {
        FakeHttpServer server;
        QVERIFY(server.start());
        int status = 200;
        QByteArray body = kWebPage;
        server.setHandler([&](const HttpRequest &) { return HttpResponse{status, body, 0}; });
        ApiClient client;
        QSignalSpy checked(&client, &ApiClient::serverChecked);
        client.checkServer(server.baseUrl());
        QTRY_COMPARE_WITH_TIMEOUT(checked.count(), 1, 5000);
        QVariantMap result = checked.at(0).at(1).toMap();
        QCOMPARE(result.value("answered").toBool(), true);
        QCOMPARE(result.value("status").toInt(), 200);
        QCOMPARE(result.value("isElixir").toBool(), false);

        // JSON, but not the shape of an Elixir server's health answer.
        body = R"({"status":"ok"})";
        client.checkServer(server.baseUrl());
        QTRY_COMPARE_WITH_TIMEOUT(checked.count(), 2, 5000);
        QCOMPARE(checked.at(1).at(1).toMap().value("isElixir").toBool(), false);

        status = 404;
        body = kWebPage;
        client.checkServer(server.baseUrl());
        QTRY_COMPARE_WITH_TIMEOUT(checked.count(), 3, 5000);
        result = checked.at(2).at(1).toMap();
        QCOMPARE(result.value("answered").toBool(), true);
        QCOMPARE(result.value("status").toInt(), 404);
        QCOMPARE(result.value("isElixir").toBool(), false);

        client.checkServer(QStringLiteral("127.0.0.1:%1").arg(freePort()));
        QTRY_COMPARE_WITH_TIMEOUT(checked.count(), 4, 5000);
        result = checked.at(3).at(1).toMap();
        QCOMPARE(result.value("answered").toBool(), false);
        QCOMPARE(result.value("status").toInt(), 0);
        QCOMPARE(result.value("isElixir").toBool(), false);
        QVERIFY(!result.value("error").toString().isEmpty());
    }

    void check_server_gives_up_after_eight_seconds_and_runs_several_at_once() {
        FakeHttpServer silent;
        FakeHttpServer quick;
        QVERIFY(silent.start());
        QVERIFY(quick.start());
        silent.setHandler([](const HttpRequest &) { return HttpResponse{200, jsonBody(elixirHealth("Late")), 30000}; });
        quick.setHandler([](const HttpRequest &) { return HttpResponse{200, jsonBody(elixirHealth("Studio Server")), 0}; });
        ApiClient client;
        QSignalSpy checked(&client, &ApiClient::serverChecked);
        QElapsedTimer clock;
        clock.start();
        const quint64 slow = client.checkServer(silent.baseUrl());
        const quint64 fast = client.checkServer(quick.baseUrl());
        QVERIFY(slow != fast);
        QTRY_COMPARE_WITH_TIMEOUT(checked.count(), 1, 5000);
        QCOMPARE(checked.at(0).at(0).toULongLong(), fast);
        QCOMPARE(checked.at(0).at(1).toMap().value("name").toString(), QStringLiteral("Studio Server"));
        QTRY_COMPARE_WITH_TIMEOUT(checked.count(), 2, 12000);
        QVERIFY(clock.elapsed() >= 7500);
        QVERIFY(clock.elapsed() < 11000);
        QCOMPARE(checked.at(1).at(0).toULongLong(), slow);
        const QVariantMap result = checked.at(1).at(1).toMap();
        QCOMPARE(result.value("timedOut").toBool(), true);
        QCOMPARE(result.value("answered").toBool(), false);
        QCOMPARE(result.value("isElixir").toBool(), false);
    }

    // A renewal that nothing answers keeps the sign-in.
    void restore_with_nothing_listening_keeps_the_sign_in_until_the_server_is_back() {
        auto store = std::make_shared<MemoryCredentialStore>();
        SessionManager manager(store);
        ApiClient client;
        wireLikeTheApp(manager, client);
        const quint16 port = freePort();
        manager.setBaseUrl(QStringLiteral("http://127.0.0.1:%1").arg(port));
        manager.setRefreshToken(QStringLiteral("kept-refresh"));
        QCOMPARE(client.refreshToken(), QStringLiteral("kept-refresh"));
        QSignalSpy expired(&client, &ApiClient::authExpired);
        QSignalSpy restoreFailed(&client, &ApiClient::sessionRestoreFailed);
        QSignalSpy restored(&client, &ApiClient::sessionRestored);
        QSignalSpy unanswered(&client, &ApiClient::signInKeptUnansweredChanged);

        client.restoreSession();
        QTRY_COMPARE_WITH_TIMEOUT(restoreFailed.count(), 1, 5000);
        QCOMPARE(expired.count(), 0);
        QVERIFY(!client.refreshInFlight());
        QVERIFY(client.signInKeptUnanswered());
        QCOMPARE(unanswered.count(), 1);
        QVERIFY(client.hasRefreshToken());
        QCOMPARE(manager.refreshToken(), QStringLiteral("kept-refresh"));
        QVERIFY(storeHolds(*store, QStringLiteral("kept-refresh")));
        QVERIFY(client.authToken().isEmpty());

        // The server is back; the frame's half-minute check renews.
        FakeHttpServer server;
        QVERIFY(server.startOn(port));
        server.setHandler([](const HttpRequest &request) {
            if (request.path == "/api/v1/auth/refresh") {
                return HttpResponse{200, jsonBody(tokenResponse("access-2", "refresh-2")), 0};
            }
            if (request.path == "/api/v1/auth/session") {
                return HttpResponse{200, jsonBody(sessionResponse()), 0};
            }
            return HttpResponse{404, R"({"code":"not_found","message":"not found"})", 0};
        });
        client.refreshAuth();
        QTRY_COMPARE_WITH_TIMEOUT(restored.count(), 1, 5000);
        QVERIFY(!client.signInKeptUnanswered());
        QCOMPARE(client.authToken(), QStringLiteral("access-2"));
        QVERIFY(storeHolds(*store, QStringLiteral("refresh-2")));
        QTest::qWait(100);
        QCOMPARE(restored.count(), 1);
        QCOMPARE(expired.count(), 0);
        // An ordinary renewal later tells no restore.
        client.refreshAuth();
        QTRY_COMPARE_WITH_TIMEOUT(server.countPath("/api/v1/auth/session"), 2, 5000);
        QTRY_VERIFY_WITH_TIMEOUT(!client.refreshInFlight(), 5000);
        QCOMPARE(restored.count(), 1);
    }

    void renewal_answered_by_a_500_keeps_the_sign_in_and_the_next_success_tells_a_restore() {
        auto store = std::make_shared<MemoryCredentialStore>();
        SessionManager manager(store);
        ApiClient client;
        wireLikeTheApp(manager, client);
        FakeHttpServer server;
        QVERIFY(server.start());
        bool broken = true;
        server.setHandler([&broken](const HttpRequest &request) {
            if (request.path == "/api/v1/auth/refresh") {
                return broken
                    ? serverError(500, "internal_error", "authentication service unavailable")
                    : HttpResponse{200, jsonBody(tokenResponse("access-2", "refresh-2")), 0};
            }
            if (request.path == "/api/v1/auth/session") {
                return HttpResponse{200, jsonBody(sessionResponse()), 0};
            }
            return HttpResponse{404, R"({"code":"not_found","message":"not found"})", 0};
        });
        manager.setBaseUrl(server.baseUrl());
        manager.setRefreshToken(QStringLiteral("kept-refresh"));
        QSignalSpy expired(&client, &ApiClient::authExpired);
        QSignalSpy restored(&client, &ApiClient::sessionRestored);
        client.refreshAuth();
        QTRY_VERIFY_WITH_TIMEOUT(client.signInKeptUnanswered(), 5000);
        QVERIFY(!client.refreshInFlight());
        QCOMPARE(expired.count(), 0);
        QVERIFY(storeHolds(*store, QStringLiteral("kept-refresh")));
        QVERIFY(client.hasRefreshToken());

        broken = false;
        client.refreshAuth();
        QTRY_COMPARE_WITH_TIMEOUT(restored.count(), 1, 5000);
        QVERIFY(!client.signInKeptUnanswered());
        QCOMPARE(expired.count(), 0);
    }

    void renewal_refused_with_401_forgets_the_sign_in_as_before() {
        auto store = std::make_shared<MemoryCredentialStore>();
        SessionManager manager(store);
        ApiClient client;
        wireLikeTheApp(manager, client);
        FakeHttpServer server;
        QVERIFY(server.start());
        server.setHandler([](const HttpRequest &) {
            return serverError(401, "unauthorized", "invalid refresh token or account session");
        });
        manager.setBaseUrl(server.baseUrl());
        manager.setRefreshToken(QStringLiteral("kept-refresh"));
        QSignalSpy expired(&client, &ApiClient::authExpired);
        QSignalSpy restoreFailed(&client, &ApiClient::sessionRestoreFailed);
        client.restoreSession();
        QTRY_COMPARE_WITH_TIMEOUT(expired.count(), 1, 5000);
        QCOMPARE(restoreFailed.count(), 1);
        QVERIFY(!client.signInKeptUnanswered());
        QVERIFY(!client.hasRefreshToken());
        QVERIFY(!storeHolds(*store, QStringLiteral("kept-refresh")));
        QVERIFY(store->values.isEmpty());
    }

    void renewal_started_by_a_401_that_nothing_answers_keeps_the_sign_in() {
        auto store = std::make_shared<MemoryCredentialStore>();
        SessionManager manager(store);
        ApiClient client;
        wireLikeTheApp(manager, client);
        FakeHttpServer server;
        QVERIFY(server.start());
        server.setHandler([](const HttpRequest &request) {
            if (request.path == "/api/v1/library/items") {
                return serverError(401, "unauthorized", "invalid or expired token");
            }
            HttpResponse silent;
            silent.hangUp = true;
            return silent;
        });
        manager.setBaseUrl(server.baseUrl());
        manager.setRefreshToken(QStringLiteral("kept-refresh"));
        client.setAuthToken(QStringLiteral("access-1"));
        client.setAccessTokenExpiresAt(futureTimestamp());
        QSignalSpy expired(&client, &ApiClient::authExpired);
        QSignalSpy failures(&client, &ApiClient::requestFailedDetailed);
        client.fetchLibrary();
        // The library's failure (told from inside the renewal's), then the renewal's, as today.
        QTRY_COMPARE_WITH_TIMEOUT(failures.count(), 2, 5000);
        QCOMPARE(failures.at(0).at(0).toString(), QStringLiteral("/api/v1/library/items"));
        QCOMPARE(failures.at(0).at(1).toMap().value("code").toString(), QStringLiteral("auth_refresh_failed"));
        QCOMPARE(failures.at(1).at(0).toString(), QStringLiteral("/api/v1/auth/refresh"));
        QCOMPARE(server.countPath("/api/v1/auth/refresh"), 1);
        QCOMPARE(expired.count(), 0);
        QVERIFY(client.signInKeptUnanswered());
        QVERIFY(client.hasRefreshToken());
        QVERIFY(storeHolds(*store, QStringLiteral("kept-refresh")));
    }

    void sign_out_or_a_change_of_server_ends_the_unanswered_sign_in() {
        auto store = std::make_shared<MemoryCredentialStore>();
        SessionManager manager(store);
        ApiClient client;
        wireLikeTheApp(manager, client);
        manager.setBaseUrl(QStringLiteral("http://127.0.0.1:%1").arg(freePort()));
        manager.setRefreshToken(QStringLiteral("kept-refresh"));
        client.refreshAuth();
        QTRY_VERIFY_WITH_TIMEOUT(client.signInKeptUnanswered(), 5000);
        client.signOutTellingServer(1000);
        QVERIFY(!client.signInKeptUnanswered());
        QVERIFY(!client.hasRefreshToken());

        manager.setRefreshToken(QStringLiteral("kept-again"));
        client.refreshAuth();
        QTRY_VERIFY_WITH_TIMEOUT(client.signInKeptUnanswered(), 5000);
        QSignalSpy changed(&client, &ApiClient::signInKeptUnansweredChanged);
        manager.setBaseUrl(QStringLiteral("http://127.0.0.1:%1").arg(freePort()));
        QVERIFY(!client.signInKeptUnanswered());
        QCOMPARE(changed.count(), 1);
        // The first server's kept sign-in stays in the keychain, as a change of server leaves it.
        QVERIFY(storeHolds(*store, QStringLiteral("kept-again")));
    }

    void a_sign_in_by_hand_ends_the_unanswered_sign_in() {
        const quint16 port = freePort();
        ApiClient client;
        client.setBaseUrl(QStringLiteral("http://127.0.0.1:%1").arg(port));
        client.setRefreshToken(QStringLiteral("kept-refresh"));
        client.refreshAuth();
        QTRY_VERIFY_WITH_TIMEOUT(client.signInKeptUnanswered(), 5000);
        FakeHttpServer server;
        QVERIFY(server.startOn(port));
        server.setHandler([](const HttpRequest &request) {
            if (request.path == "/api/v1/auth/login") {
                return HttpResponse{200, jsonBody(tokenResponse("access-1", "refresh-1")), 0};
            }
            return HttpResponse{200, jsonBody(sessionResponse()), 0};
        });
        QSignalSpy succeeded(&client, &ApiClient::loginSucceeded);
        client.login(QStringLiteral("sam@example.test"), QStringLiteral("password"));
        QTRY_COMPARE_WITH_TIMEOUT(succeeded.count(), 1, 5000);
        QVERIFY(!client.signInKeptUnanswered());
    }

    // ---- A renewal has a time limit, and running out is "nothing answered" ----

    void a_renewal_that_is_never_answered_ends_as_no_answer_at_its_limit() {
        auto store = std::make_shared<MemoryCredentialStore>();
        SessionManager manager(store);
        ApiClient client;
        wireLikeTheApp(manager, client);
        QCOMPARE(client.renewalTimeLimitMs(), 20000);
        client.setRenewalTimeLimitForTests(300);
        FakeHttpServer server;
        QVERIFY(server.start());
        // It takes the connection and the request, and says nothing.
        server.setHandler([](const HttpRequest &request) {
            if (request.path == "/api/v1/library/items") {
                return serverError(401, "unauthorized", "invalid or expired token");
            }
            return HttpResponse{200, jsonBody(tokenResponse("late-access", "late-refresh")), 600000};
        });
        manager.setBaseUrl(server.baseUrl());
        manager.setRefreshToken(QStringLiteral("kept-refresh"));
        QSignalSpy expired(&client, &ApiClient::authExpired);
        QSignalSpy restoreFailed(&client, &ApiClient::sessionRestoreFailed);
        QSignalSpy restored(&client, &ApiClient::sessionRestored);

        // The start's restore.
        client.restoreSession();
        QVERIFY(client.refreshInFlight());
        QTRY_COMPARE_WITH_TIMEOUT(restoreFailed.count(), 1, 5000);
        QCOMPARE(server.countPath("/api/v1/auth/refresh"), 1);
        QVERIFY(!client.refreshInFlight());
        QVERIFY(client.signInKeptUnanswered());
        QCOMPARE(expired.count(), 0);
        QCOMPARE(restored.count(), 0);
        QVERIFY(client.hasRefreshToken());
        QVERIFY(storeHolds(*store, QStringLiteral("kept-refresh")));
        QVERIFY(client.authToken().isEmpty());

        // A renewal a request is waiting for (the frames' half-minute check, or a 401): the
        // request fails as on the road of a renewal nothing answered, and nothing is forgotten.
        client.setAuthToken(QStringLiteral("access-1"));
        client.setAccessTokenExpiresAt(futureTimestamp());
        QSignalSpy failures(&client, &ApiClient::requestFailedDetailed);
        client.fetchLibrary();
        QTRY_COMPARE_WITH_TIMEOUT(failures.count(), 2, 5000);
        QCOMPARE(failures.at(0).at(0).toString(), QStringLiteral("/api/v1/library/items"));
        QCOMPARE(failures.at(0).at(1).toMap().value("code").toString(), QStringLiteral("auth_refresh_failed"));
        QCOMPARE(failures.at(1).at(0).toString(), QStringLiteral("/api/v1/auth/refresh"));
        QCOMPARE(failures.at(1).at(1).toMap().value("status").toInt(), 0);
        QCOMPARE(server.countPath("/api/v1/auth/refresh"), 2);
        QVERIFY(!client.refreshInFlight());
        QVERIFY(client.signInKeptUnanswered());
        QCOMPARE(expired.count(), 0);
        QCOMPARE(restoreFailed.count(), 1);        // not a restore
        QVERIFY(storeHolds(*store, QStringLiteral("kept-refresh")));
    }

    void a_renewal_whose_session_check_is_never_answered_ends_as_no_answer_at_its_limit() {
        auto store = std::make_shared<MemoryCredentialStore>();
        SessionManager manager(store);
        ApiClient client;
        wireLikeTheApp(manager, client);
        client.setRenewalTimeLimitForTests(300);
        FakeHttpServer server;
        QVERIFY(server.start());
        server.setHandler([](const HttpRequest &request) {
            if (request.path == "/api/v1/auth/refresh") {
                return HttpResponse{200, jsonBody(tokenResponse("access-2", "refresh-2")), 0};
            }
            return HttpResponse{200, jsonBody(sessionResponse()), 600000};
        });
        manager.setBaseUrl(server.baseUrl());
        manager.setRefreshToken(QStringLiteral("kept-refresh"));
        QSignalSpy expired(&client, &ApiClient::authExpired);
        QSignalSpy restoreFailed(&client, &ApiClient::sessionRestoreFailed);
        QSignalSpy restored(&client, &ApiClient::sessionRestored);
        client.restoreSession();
        QTRY_COMPARE_WITH_TIMEOUT(restoreFailed.count(), 1, 5000);
        QCOMPARE(server.countPath("/api/v1/auth/session"), 1);
        QVERIFY(!client.refreshInFlight());
        QVERIFY(client.signInKeptUnanswered());
        QCOMPARE(expired.count(), 0);
        QCOMPARE(restored.count(), 0);
        QVERIFY(client.authToken().isEmpty());
        QVERIFY(client.hasRefreshToken());
        QVERIFY(storeHolds(*store, QStringLiteral("refresh-2")));     // the server's new one, kept
    }

    // The limit is the renewal's only, and a renewal dropped by a change of server or a sign-out
    // keeps its own road after the limit would have run out.
    void only_a_renewal_has_the_limit_and_a_dropped_renewal_stays_dropped() {
        auto store = std::make_shared<MemoryCredentialStore>();
        SessionManager manager(store);
        ApiClient client;
        wireLikeTheApp(manager, client);
        client.setRenewalTimeLimitForTests(300);
        FakeHttpServer server;
        QVERIFY(server.start());
        server.setHandler([](const HttpRequest &request) {
            if (request.path == "/api/v1/auth/login") {
                return HttpResponse{200, jsonBody(tokenResponse("access-1", "refresh-1")), 900};
            }
            if (request.path == "/api/v1/auth/session") {
                return HttpResponse{200, jsonBody(sessionResponse()), 0};
            }
            return HttpResponse{200, jsonBody(tokenResponse("late-access", "late-refresh")), 600000};
        });
        manager.setBaseUrl(server.baseUrl());
        QSignalSpy succeeded(&client, &ApiClient::loginSucceeded);
        client.login(QStringLiteral("sam@example.test"), QStringLiteral("password"));
        QTRY_COMPARE_WITH_TIMEOUT(succeeded.count(), 1, 5000);     // longer than the renewal's limit
        QCOMPARE(client.authToken(), QStringLiteral("access-1"));

        QSignalSpy expired(&client, &ApiClient::authExpired);
        QSignalSpy restoreFailed(&client, &ApiClient::sessionRestoreFailed);
        QSignalSpy unanswered(&client, &ApiClient::signInKeptUnansweredChanged);
        client.restoreSession();
        QTRY_COMPARE_WITH_TIMEOUT(server.countPath("/api/v1/auth/refresh"), 1, 5000);
        manager.setBaseUrl(QStringLiteral("http://127.0.0.1:%1").arg(freePort()));
        QVERIFY(!client.refreshInFlight());
        QTest::qWait(700);
        QCOMPARE(unanswered.count(), 0);
        QVERIFY(!client.signInKeptUnanswered());
        QCOMPARE(restoreFailed.count(), 0);
        QCOMPARE(expired.count(), 0);

        manager.setBaseUrl(server.baseUrl());
        manager.setRefreshToken(QStringLiteral("kept-again"));
        client.restoreSession();
        QTRY_COMPARE_WITH_TIMEOUT(server.countPath("/api/v1/auth/refresh"), 2, 5000);
        client.logout();
        QVERIFY(!client.refreshInFlight());
        QTest::qWait(700);
        QCOMPARE(unanswered.count(), 0);
        QVERIFY(!client.signInKeptUnanswered());
        QCOMPARE(restoreFailed.count(), 0);
        QCOMPARE(expired.count(), 0);
    }

    // ---- The parts of a renewal that nothing answers, and of the no-redirect rule, each held ----

    void a_renewal_answered_well_whose_session_check_is_refused_forgets_the_sign_in() {
        auto store = std::make_shared<MemoryCredentialStore>();
        SessionManager manager(store);
        ApiClient client;
        wireLikeTheApp(manager, client);
        FakeHttpServer server;
        QVERIFY(server.start());
        server.setHandler([](const HttpRequest &request) {
            if (request.path == "/api/v1/auth/refresh") {
                return HttpResponse{200, jsonBody(tokenResponse("access-2", "refresh-2")), 0};
            }
            return serverError(401, "unauthorized", "account session is no longer valid");
        });
        manager.setBaseUrl(server.baseUrl());
        manager.setRefreshToken(QStringLiteral("kept-refresh"));
        QSignalSpy expired(&client, &ApiClient::authExpired);
        QSignalSpy restoreFailed(&client, &ApiClient::sessionRestoreFailed);
        client.restoreSession();
        QTRY_COMPARE_WITH_TIMEOUT(expired.count(), 1, 5000);
        QCOMPARE(restoreFailed.count(), 1);
        QCOMPARE(server.countPath("/api/v1/auth/refresh"), 1);        // not asked again
        QCOMPARE(server.countPath("/api/v1/auth/session"), 1);
        QVERIFY(!client.signInKeptUnanswered());
        QVERIFY(!client.hasRefreshToken());
        QVERIFY(client.authToken().isEmpty());
        QVERIFY(store->values.isEmpty());
    }

    void a_change_of_address_alone_ends_the_unanswered_sign_in() {
        // Set on the client itself, as the session sets it, with a kept sign-in left unanswered.
        ApiClient client;
        client.setBaseUrl(QStringLiteral("http://127.0.0.1:%1").arg(freePort()));
        client.setRefreshToken(QStringLiteral("kept-refresh"));
        client.refreshAuth();
        QTRY_VERIFY_WITH_TIMEOUT(client.signInKeptUnanswered(), 5000);
        QSignalSpy changed(&client, &ApiClient::signInKeptUnansweredChanged);
        client.setBaseUrl(QStringLiteral("http://127.0.0.1:%1").arg(freePort()));
        QVERIFY(!client.signInKeptUnanswered());
        QCOMPARE(changed.count(), 1);

        // With no address before (a renewal asked of nobody gets no answer): only the change of
        // address ends it, since nothing is cut off and nothing forgotten.
        ApiClient fresh;
        fresh.setRefreshToken(QStringLiteral("kept-refresh"));
        fresh.refreshAuth();
        QTRY_VERIFY_WITH_TIMEOUT(fresh.signInKeptUnanswered(), 5000);
        QVERIFY(fresh.hasRefreshToken());
        fresh.setBaseUrl(QStringLiteral("http://127.0.0.1:%1").arg(freePort()));
        QVERIFY(fresh.hasRefreshToken());
        QVERIFY(!fresh.signInKeptUnanswered());
    }

    void a_redirect_is_not_followed_by_a_check_or_a_sign_in() {
        FakeHttpServer destination;
        FakeHttpServer origin;
        QVERIFY(destination.start());
        QVERIFY(origin.start());
        destination.setHandler([](const HttpRequest &request) {
            if (request.path == "/health") {
                return HttpResponse{200, jsonBody(elixirHealth("Elsewhere")), 0};
            }
            if (request.path == "/api/v1/auth/login") {
                return HttpResponse{200, jsonBody(tokenResponse("access-1", "refresh-1")), 0};
            }
            return HttpResponse{200, jsonBody(sessionResponse()), 0};
        });
        const QByteArray target = destination.baseUrl().toUtf8();
        origin.setHandler([&target](const HttpRequest &request) {
            HttpResponse moved{302, QByteArray(), 0};
            moved.headers.insert("Location", target + request.path);
            return moved;
        });
        ApiClient client;
        client.setBaseUrl(origin.baseUrl());
        QSignalSpy checked(&client, &ApiClient::serverChecked);
        client.checkServer(origin.baseUrl());
        QTRY_COMPARE_WITH_TIMEOUT(checked.count(), 1, 5000);
        const QVariantMap result = checked.at(0).at(1).toMap();
        QCOMPARE(result.value("answered").toBool(), true);
        QCOMPARE(result.value("status").toInt(), 302);
        QCOMPARE(result.value("isElixir").toBool(), false);
        QCOMPARE(result.value("name").toString(), QString());

        QSignalSpy finished(&client, &ApiClient::accountRequestFinished);
        client.signIn(QStringLiteral("sam@example.test"), QStringLiteral("password"));
        QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 1, 5000);
        QCOMPARE(finished.at(0).at(1).toBool(), false);
        const QVariantMap detail = finished.at(0).at(2).toMap();
        QCOMPARE(detail.value("status").toInt(), 302);
        QCOMPARE(detail.value("answered").toBool(), true);
        QCOMPARE(detail.value("readable").toBool(), false);
        QCOMPARE(detail.value("cancelled").toBool(), false);
        QVERIFY(client.authToken().isEmpty());
        QCOMPARE(destination.requests().size(), 0);       // nothing went where it pointed
        QCOMPARE(origin.countPath("/health"), 1);
        QCOMPARE(origin.countPath("/api/v1/auth/login"), 1);
    }

    void a_renewal_refused_with_400_or_403_forgets_the_sign_in_data() {
        QTest::addColumn<int>("status");
        QTest::newRow("400") << 400;
        QTest::newRow("403") << 403;
    }
    void a_renewal_refused_with_400_or_403_forgets_the_sign_in() {
        QFETCH(int, status);
        auto store = std::make_shared<MemoryCredentialStore>();
        SessionManager manager(store);
        ApiClient client;
        wireLikeTheApp(manager, client);
        FakeHttpServer server;
        QVERIFY(server.start());
        server.setHandler([status](const HttpRequest &) {
            return serverError(status, status == 400 ? "bad_request" : "forbidden", "refused");
        });
        manager.setBaseUrl(server.baseUrl());
        manager.setRefreshToken(QStringLiteral("kept-refresh"));
        QSignalSpy expired(&client, &ApiClient::authExpired);
        QSignalSpy restoreFailed(&client, &ApiClient::sessionRestoreFailed);
        client.restoreSession();
        QTRY_COMPARE_WITH_TIMEOUT(expired.count(), 1, 5000);
        QCOMPARE(restoreFailed.count(), 1);
        QVERIFY(!client.signInKeptUnanswered());
        QVERIFY(!client.hasRefreshToken());
        QVERIFY(store->values.isEmpty());
    }

    void a_renewal_answered_with_a_page_keeps_the_sign_in_data() {
        QTest::addColumn<int>("status");
        QTest::newRow("200 with a web page") << 200;
        QTest::newRow("404 with a web page") << 404;
    }
    void a_renewal_answered_with_a_page_keeps_the_sign_in() {
        QFETCH(int, status);
        auto store = std::make_shared<MemoryCredentialStore>();
        SessionManager manager(store);
        ApiClient client;
        wireLikeTheApp(manager, client);
        FakeHttpServer server;
        QVERIFY(server.start());
        server.setHandler([status](const HttpRequest &) { return HttpResponse{status, kWebPage, 0}; });
        manager.setBaseUrl(server.baseUrl());
        manager.setRefreshToken(QStringLiteral("kept-refresh"));
        QSignalSpy expired(&client, &ApiClient::authExpired);
        QSignalSpy restoreFailed(&client, &ApiClient::sessionRestoreFailed);
        client.restoreSession();
        QTRY_COMPARE_WITH_TIMEOUT(restoreFailed.count(), 1, 5000);
        QCOMPARE(expired.count(), 0);
        QVERIFY(client.signInKeptUnanswered());
        QVERIFY(client.hasRefreshToken());
        QVERIFY(storeHolds(*store, QStringLiteral("kept-refresh")));
    }

    // ---- a reset started without a code, the set-up code, too many tries, a right refused ----

    // A server that hands back no code ({"status": "accepted"}) has started the reset; the code
    // comes from the person who runs it.
    void card_reset_start_without_a_code_is_a_success_with_an_empty_code() {
        FakeHttpServer server;
        QVERIFY(server.start());
        server.setHandler([](const HttpRequest &) {
            return HttpResponse{200, jsonBody(QJsonObject{{"status", "accepted"}}), 0};
        });
        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        QStringList *names = recordAccountSignals(client);
        QSignalSpy started(&client, &ApiClient::passwordResetStarted);
        QSignalSpy finished(&client, &ApiClient::accountRequestFinished);
        const quint64 id = client.askPasswordReset(QStringLiteral("sam@example.test"));
        QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 1, 5000);
        QCOMPARE(finished.at(0).at(0).toULongLong(), id);
        QCOMPARE(finished.at(0).at(1).toBool(), true);
        const QVariantMap detail = finished.at(0).at(2).toMap();
        QCOMPARE(detail.value("kind").toString(), QStringLiteral("resetStart"));
        QCOMPARE(detail.value("status").toInt(), 200);
        QCOMPARE(detail.value("readable").toBool(), true);
        QVERIFY(detail.contains("resetCode"));
        QCOMPARE(detail.value("resetCode").toString(), QString());
        QCOMPARE(*names, (QStringList{"passwordResetStarted", "accountRequestFinished"}));
        QCOMPARE(started.at(0).at(0).toString(), QString());

        // The older call, which the classic look made: started with an empty code, nothing failed.
        names->clear();
        client.startPasswordReset(QStringLiteral("sam@example.test"));
        QTRY_COMPARE_WITH_TIMEOUT(started.count(), 2, 5000);
        QCOMPARE(started.at(1).at(0).toString(), QString());
        // a failure would have been told in the same answer, before this
        QCOMPARE(*names, (QStringList{"passwordResetStarted"}));
    }

    // A reset's start answered 2xx: started only with the answer {"status": "accepted"} or with
    // a code and its expiry. A code without its expiry, or any other answer, is not an Elixir
    // server's.
    void card_reset_start_is_started_only_by_an_elixir_answer_data() {
        QTest::addColumn<QByteArray>("body");
        QTest::addColumn<bool>("started");
        QTest::newRow("accepted") << QByteArray(R"({"status":"accepted"})") << true;
        QTest::newRow("a code with its expiry") << QByteArray(R"({"token":"x","expires_at":"2026-11-29T12:00:00Z"})") << true;
        QTest::newRow("a code without its expiry") << QByteArray(R"({"token":"x"})") << false;
        QTest::newRow("an empty object") << QByteArray("{}") << false;
        QTest::newRow("another status") << QByteArray(R"({"status":"ok"})") << false;
    }
    void card_reset_start_is_started_only_by_an_elixir_answer() {
        QFETCH(QByteArray, body);
        QFETCH(bool, started);
        FakeHttpServer server;
        QVERIFY(server.start());
        server.setHandler([body](const HttpRequest &) { return HttpResponse{200, body, 0}; });
        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        QSignalSpy finished(&client, &ApiClient::accountRequestFinished);
        const quint64 id = client.askPasswordReset(QStringLiteral("sam@example.test"));
        QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 1, 5000);
        QCOMPARE(finished.at(0).at(0).toULongLong(), id);
        QCOMPARE(finished.at(0).at(1).toBool(), started);
        const QVariantMap detail = finished.at(0).at(2).toMap();
        QCOMPARE(detail.value("status").toInt(), 200);
        QCOMPARE(detail.value("readable").toBool(), started);
        QCOMPARE(detail.contains("resetCode"), started);
    }

    // The first account's set-up code is sent only when there is one, and an empty one leaves
    // the request exactly as it was.
    void card_create_account_sends_a_setup_code_only_when_given() {
        FakeHttpServer server;
        QVERIFY(server.start());
        server.setHandler([](const HttpRequest &) {
            return serverError(403, "setup_code_required", "a set-up code is required");
        });
        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        QSignalSpy finished(&client, &ApiClient::accountRequestFinished);
        QSignalSpy failed(&client, &ApiClient::loginFailed);
        client.createAccount(QStringLiteral("sam@example.test"), QStringLiteral("long-enough"));
        client.createAccount(QStringLiteral("sam@example.test"), QStringLiteral("long-enough"), QString());
        client.createAccount(QStringLiteral("sam@example.test"), QStringLiteral("long-enough"), QStringLiteral("  "));
        client.signup(QStringLiteral("sam@example.test"), QStringLiteral("long-enough"));
        client.createAccount(QStringLiteral("sam@example.test"), QStringLiteral("long-enough"), QStringLiteral(" abcd-EFGH-jkmn "));
        client.signup(QStringLiteral("sam@example.test"), QStringLiteral("long-enough"), QStringLiteral("ABCD-EFGH-JKMN"));
        QTRY_COMPARE_WITH_TIMEOUT(server.countPath("/api/v1/auth/signup"), 6, 5000);
        QTRY_COMPARE_WITH_TIMEOUT(failed.count(), 6, 5000);
        // The six may arrive in any order: they are told apart by what they carry.
        QList<QByteArray> plainBodies;
        QStringList codes;
        QJsonObject typed;
        for (const HttpRequest &request : server.requests()) {
            const QJsonObject body = QJsonDocument::fromJson(request.body).object();
            if (!body.contains("setup_code")) {
                plainBodies.append(request.body);
                continue;
            }
            codes.append(body.value("setup_code").toString());
            typed = body;
        }
        QCOMPARE(plainBodies.size(), 4);
        const QByteArray plain = plainBodies.first();
        QVERIFY(!plain.contains("setup_code"));
        for (const QByteArray &body : plainBodies) {
            QCOMPARE(body, plain);      // byte for byte, whichever call sent it
        }
        codes.sort();
        QCOMPARE(codes, (QStringList{QStringLiteral("ABCD-EFGH-JKMN"), QStringLiteral("abcd-EFGH-jkmn")}));
        // Apart from the code, the same request.
        typed.remove("setup_code");
        QCOMPARE(typed, QJsonDocument::fromJson(plain).object());
        QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 4, 5000);
    }

    // Sign-up's three refusals reach the card by their code.
    void card_create_account_tells_the_three_refusals_by_code_data() {
        QTest::addColumn<QString>("code");
        QTest::newRow("signup_closed") << QStringLiteral("signup_closed");
        QTest::newRow("setup_code_required") << QStringLiteral("setup_code_required");
        QTest::newRow("setup_code_wrong") << QStringLiteral("setup_code_wrong");
    }
    void card_create_account_tells_the_three_refusals_by_code() {
        QFETCH(QString, code);
        FakeHttpServer server;
        QVERIFY(server.start());
        const QByteArray codeBytes = code.toUtf8();
        server.setHandler([codeBytes](const HttpRequest &) {
            return serverError(403, codeBytes.constData(), "refused");
        });
        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        QStringList *names = recordAccountSignals(client);
        QSignalSpy finished(&client, &ApiClient::accountRequestFinished);
        QSignalSpy detailed(&client, &ApiClient::requestFailedDetailed);
        QSignalSpy expired(&client, &ApiClient::authExpired);
        const quint64 id = client.createAccount(QStringLiteral("sam@example.test"), QStringLiteral("long-enough"), QStringLiteral("CODE-CODE-CODE"));
        QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 1, 5000);
        QCOMPARE(finished.at(0).at(0).toULongLong(), id);
        QCOMPARE(finished.at(0).at(1).toBool(), false);
        const QVariantMap detail = finished.at(0).at(2).toMap();
        QCOMPARE(detail.value("kind").toString(), QStringLiteral("createAccount"));
        QCOMPARE(detail.value("status").toInt(), 403);
        QCOMPARE(detail.value("code").toString(), code);
        QCOMPARE(detail.value("readable").toBool(), true);
        QCOMPARE(*names, (QStringList{"loginFailed", "requestFailedDetailed", "requestFailed", "accountRequestFinished"}));
        QCOMPARE(detailed.at(0).at(1).toMap().value("code").toString(), code);
        QCOMPARE(expired.count(), 0);
    }

    // Too many tries, with the wait the server gives in whole seconds.
    void too_many_tries_tells_the_wait_data() {
        QTest::addColumn<QString>("call");
        QTest::addColumn<QByteArray>("retryAfter");
        QTest::addColumn<int>("seconds");
        QTest::newRow("sign-in, 120 s") << QStringLiteral("signIn") << QByteArray("120") << 120;
        QTest::newRow("sign-in, no wait given") << QStringLiteral("signIn") << QByteArray() << 0;
        QTest::newRow("sign-in, a date") << QStringLiteral("signIn") << QByteArray("Wed, 21 Oct 2026 07:28:00 GMT") << 0;
        QTest::newRow("new account, 30 s") << QStringLiteral("createAccount") << QByteArray("30") << 30;
        QTest::newRow("reset's start, 900 s") << QStringLiteral("resetStart") << QByteArray(" 900 ") << 900;
        QTest::newRow("reset's end, 61 s") << QStringLiteral("resetComplete") << QByteArray("61") << 61;
    }
    void too_many_tries_tells_the_wait() {
        QFETCH(QString, call);
        QFETCH(QByteArray, retryAfter);
        QFETCH(int, seconds);
        FakeHttpServer server;
        QVERIFY(server.start());
        server.setHandler([retryAfter](const HttpRequest &) {
            HttpResponse response = serverError(429, "too_many_tries", "too many tries");
            if (!retryAfter.isEmpty()) {
                response.headers.insert("Retry-After", retryAfter);
            }
            return response;
        });
        // A kept sign-in on this computer, to show that it stays.
        auto store = std::make_shared<MemoryCredentialStore>();
        SessionManager manager(store);
        ApiClient client;
        wireLikeTheApp(manager, client);
        manager.setBaseUrl(server.baseUrl());
        manager.setRefreshToken(QStringLiteral("kept-refresh"));
        QSignalSpy finished(&client, &ApiClient::accountRequestFinished);
        QSignalSpy detailed(&client, &ApiClient::requestFailedDetailed);
        QSignalSpy expired(&client, &ApiClient::authExpired);
        const quint64 id = call == "signIn" ? client.signIn(QStringLiteral("sam@example.test"), QStringLiteral("password-1"))
            : call == "createAccount" ? client.createAccount(QStringLiteral("sam@example.test"), QStringLiteral("password-1"))
            : call == "resetStart" ? client.askPasswordReset(QStringLiteral("sam@example.test"))
            : client.finishPasswordReset(QStringLiteral("CODE-CODE-CODE"), QStringLiteral("password-1"));
        QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 1, 5000);
        QCOMPARE(finished.at(0).at(0).toULongLong(), id);
        QCOMPARE(finished.at(0).at(1).toBool(), false);
        const QVariantMap detail = finished.at(0).at(2).toMap();
        QCOMPARE(detail.value("kind").toString(), call);
        QCOMPARE(detail.value("status").toInt(), 429);
        QCOMPARE(detail.value("code").toString(), QStringLiteral("too_many_tries"));
        QVERIFY(detail.contains("retryAfterSeconds"));
        QCOMPARE(detail.value("retryAfterSeconds").toInt(), seconds);
        // The older calls' detailed signal carries the wait too, when there is one.
        const QVariantMap error = detailed.at(0).at(1).toMap();
        QCOMPARE(error.value("retryAfterSeconds").toInt(), seconds);
        // Never a sign-out: the kept sign-in and the keychain stay.
        QCOMPARE(expired.count(), 0);
        QVERIFY(client.hasRefreshToken());
        QVERIFY(storeHolds(*store, QStringLiteral("kept-refresh")));
        QCOMPARE(server.countPath("/api/v1/auth/refresh"), 0);
    }

    // Only a 401 ends a sign-in. A right refused (403) or too many tries (429) on an ordinary
    // request renews nothing, forgets nothing and tells nobody it is over.
    void an_ordinary_request_refused_signs_out_only_for_401_data() {
        QTest::addColumn<int>("status");
        QTest::addColumn<bool>("signsOut");
        QTest::newRow("401") << 401 << true;
        QTest::newRow("403") << 403 << false;
        QTest::newRow("429") << 429 << false;
    }
    void an_ordinary_request_refused_signs_out_only_for_401() {
        QFETCH(int, status);
        QFETCH(bool, signsOut);
        FakeHttpServer server;
        QVERIFY(server.start());
        server.setHandler([status](const HttpRequest &request) {
            if (request.path == "/api/v1/auth/refresh") {
                return serverError(401, "unauthorized", "invalid refresh token or account session");
            }
            HttpResponse response = serverError(
                status, status == 401 ? "unauthorized" : status == 403 ? "forbidden" : "too_many_tries", "refused");
            response.headers.insert("Retry-After", "30");
            return response;
        });
        auto store = std::make_shared<MemoryCredentialStore>();
        SessionManager manager(store);
        ApiClient client;
        wireLikeTheApp(manager, client);
        manager.setBaseUrl(server.baseUrl());
        manager.setAuthToken(QStringLiteral("access-1"));
        manager.setRefreshToken(QStringLiteral("kept-refresh"));
        QSignalSpy expired(&client, &ApiClient::authExpired);
        QSignalSpy failed(&client, &ApiClient::requestFailed);
        client.fetchLibrary();
        client.deleteLibraryItemWithAction(QStringLiteral("item-1"), QString(), false);
        // Both answered (a 401 also fails the renewal it started, on the shared signal).
        QTRY_VERIFY_WITH_TIMEOUT(failed.count() >= 2, 5000);
        if (signsOut) {
            QTRY_VERIFY_WITH_TIMEOUT(expired.count() >= 1, 5000);
            QVERIFY(!client.hasRefreshToken());
            QVERIFY(client.authToken().isEmpty());
            return;
        }
        QCOMPARE(expired.count(), 0);
        QCOMPARE(server.countPath("/api/v1/auth/refresh"), 0);
        QCOMPARE(client.authToken(), QStringLiteral("access-1"));
        QVERIFY(client.hasRefreshToken());
        QVERIFY(!client.signInKeptUnanswered());
        QVERIFY(storeHolds(*store, QStringLiteral("kept-refresh")));
    }

    // After the person's own sign-out nothing is held: no sign-in and no kept sign-in. A request
    // asked for then goes out with no sign-in, and the server refuses it with 401. That refusal
    // is about this request only, not the server ending a sign-in: it fails as an ordinary
    // request, with the server's words, nobody is told the sign-in ended, and nothing is cleared
    // a second time.
    void a_401_for_a_request_sent_with_no_sign_in_is_an_ordinary_failure() {
        FakeHttpServer server;
        QVERIFY(server.start());
        server.setHandler([](const HttpRequest &request) {
            if (request.path == "/api/v1/auth/logout") {
                return HttpResponse{200, R"({"ok":true})", 0};
            }
            if (request.path == "/api/v1/library/items") {
                return serverError(401, "unauthorized", "missing bearer token");
            }
            return HttpResponse{404, R"({"message":"not found"})", 0};
        });

        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        client.setAuthToken(QStringLiteral("access-1"));
        client.setAccessTokenExpiresAt(futureTimestamp());
        client.setRefreshToken(QStringLiteral("refresh-1"));
        QSignalSpy told(&client, &ApiClient::serverToldOfSignOut);
        client.signOutTellingServer(5000);
        QTRY_COMPARE_WITH_TIMEOUT(told.count(), 1, 5000);
        QVERIFY(client.authToken().isEmpty());
        QVERIFY(!client.hasRefreshToken());

        QSignalSpy expired(&client, &ApiClient::authExpired);
        QSignalSpy tokenChanged(&client, &ApiClient::authTokenChanged);
        QSignalSpy sessionChanged(&client, &ApiClient::sessionStateChanged);
        QSignalSpy settingsChanged(&client, &ApiClient::marketplaceSettingsChanged);
        QSignalSpy failed(&client, &ApiClient::requestFailed);
        QSignalSpy detailed(&client, &ApiClient::requestFailedDetailed);
        QSignalSpy finished(&client, &ApiClient::requestFinished);

        const quint64 ticket = client.beginRequestTicket();
        client.fetchLibrary();
        client.endRequestTicket(ticket);

        QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 1, 5000);
        QCOMPARE(server.countPath("/api/v1/library/items"), 1);
        const HttpRequest *library = findRequest(server.requests(), "/api/v1/library/items");
        QVERIFY(library);
        QVERIFY(!library->headers.contains("authorization"));
        QCOMPARE(expired.count(), 0);
        QCOMPARE(failed.count(), 1);
        QCOMPARE(failed.first().at(0).toString(), QStringLiteral("/api/v1/library/items"));
        QCOMPARE(failed.first().at(1).toString(), QStringLiteral("missing bearer token"));
        QCOMPARE(detailed.count(), 1);
        QCOMPARE(detailed.first().at(1).toMap().value("status").toInt(), 401);
        QCOMPARE(finished.first().at(1).toBool(), false);
        QCOMPARE(tokenChanged.count(), 0);
        QCOMPARE(sessionChanged.count(), 0);
        QCOMPARE(settingsChanged.count(), 0);
        QCOMPARE(server.countPath("/api/v1/auth/refresh"), 0);
    }

    // The same for a quiet request (the episode names of a season), asked for by a client that
    // never held a sign-in: only its ticket hears of the failure, and nobody is signed out.
    void a_401_for_a_quiet_request_sent_with_no_sign_in_is_an_ordinary_failure() {
        FakeHttpServer server;
        QVERIFY(server.start());
        server.setHandler([](const HttpRequest &request) {
            if (request.path == "/api/v1/library/seasons/season-1/episodes") {
                return serverError(401, "unauthorized", "missing bearer token");
            }
            return HttpResponse{404, R"({"message":"not found"})", 0};
        });

        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        QSignalSpy expired(&client, &ApiClient::authExpired);
        QSignalSpy tokenChanged(&client, &ApiClient::authTokenChanged);
        QSignalSpy sessionChanged(&client, &ApiClient::sessionStateChanged);
        QSignalSpy settingsChanged(&client, &ApiClient::marketplaceSettingsChanged);
        QSignalSpy failed(&client, &ApiClient::requestFailed);
        QSignalSpy names(&client, &ApiClient::episodeNamesReceived);
        QSignalSpy finished(&client, &ApiClient::requestFinished);

        const quint64 ticket = client.beginRequestTicket();
        client.fetchEpisodeNames(QStringLiteral("season-1"));
        client.endRequestTicket(ticket);

        QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 1, 5000);
        QCOMPARE(server.countPath("/api/v1/library/seasons/season-1/episodes"), 1);
        const HttpRequest *episodes =
            findRequest(server.requests(), "/api/v1/library/seasons/season-1/episodes");
        QVERIFY(episodes);
        QVERIFY(!episodes->headers.contains("authorization"));
        QCOMPARE(expired.count(), 0);
        QCOMPARE(finished.first().at(1).toBool(), false);
        QCOMPARE(finished.first().at(2).toMap().value("failed").toInt(), 1);
        QCOMPARE(failed.count(), 0);
        QCOMPARE(names.count(), 0);
        QCOMPARE(tokenChanged.count(), 0);
        QCOMPARE(sessionChanged.count(), 0);
        QCOMPARE(settingsChanged.count(), 0);
    }

    // A request that carried a sign-in, refused 401 with no kept sign-in to renew it by: the
    // server ended the sign-in. It is cleared and the client says so.
    void a_401_for_a_request_sent_with_a_sign_in_and_nothing_to_renew_signs_out() {
        FakeHttpServer server;
        QVERIFY(server.start());
        server.setHandler([](const HttpRequest &request) {
            if (request.path == "/api/v1/library/items") {
                return serverError(401, "unauthorized", "device revoked");
            }
            return HttpResponse{404, R"({"message":"not found"})", 0};
        });

        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        client.setAuthToken(QStringLiteral("access-1"));
        client.setAccessTokenExpiresAt(futureTimestamp());
        QSignalSpy expired(&client, &ApiClient::authExpired);
        QSignalSpy tokenChanged(&client, &ApiClient::authTokenChanged);
        QSignalSpy failed(&client, &ApiClient::requestFailed);

        client.fetchLibrary();
        QTRY_COMPARE_WITH_TIMEOUT(expired.count(), 1, 5000);
        QCOMPARE(expired.first().at(0).toString(), QStringLiteral("device revoked"));
        QCOMPARE(findRequest(server.requests(), "/api/v1/library/items")->headers.value("authorization"),
                 QByteArray("Bearer access-1"));
        QVERIFY(client.authToken().isEmpty());
        QCOMPARE(tokenChanged.count(), 1);
        QCOMPARE(failed.count(), 1);
        QCOMPARE(server.countPath("/api/v1/auth/refresh"), 0);
    }

    // Whether a request carried a sign-in is noted afresh each time it is sent, not once when it
    // is asked for. Here a request goes out with no sign-in and nothing kept to renew one by, so
    // it is sent at once and unsigned. While it is out the person signs in. Its 401 then finds a
    // kept sign-in and waits for a renewal; the renewal and the check of the account session
    // succeed, and the request is sent again, now carrying the renewed sign-in. That sending is
    // refused too, so the server has ended a sign-in the request really carried: it is cleared
    // and the client says so, once.
    void a_request_sent_unsigned_then_again_signed_in_is_judged_by_its_last_sending() {
        FakeHttpServer server;
        QVERIFY(server.start());
        int libraryAsked = 0;
        server.setHandler([&libraryAsked](const HttpRequest &request) {
            if (request.path == "/api/v1/library/items") {
                ++libraryAsked;
                // The first sending is held open long enough for the sign-in to arrive.
                return serverError(401, "unauthorized", "revoked", libraryAsked == 1 ? 1500 : 0);
            }
            if (request.path == "/api/v1/auth/refresh") {
                return HttpResponse{200, jsonBody(tokenResponse("access-2", "refresh-2")), 0};
            }
            if (request.path == "/api/v1/auth/session") {
                return HttpResponse{200, jsonBody(sessionResponse()), 0};
            }
            return HttpResponse{404, R"({"message":"not found"})", 0};
        });

        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        QSignalSpy expired(&client, &ApiClient::authExpired);
        QSignalSpy failed(&client, &ApiClient::requestFailed);

        client.fetchLibrary();
        QTRY_COMPARE_WITH_TIMEOUT(server.countPath("/api/v1/library/items"), 1, 5000);
        QVERIFY(!findRequest(server.requests(), "/api/v1/library/items")->headers.contains("authorization"));

        client.setAuthToken(QStringLiteral("access-1"));
        client.setAccessTokenExpiresAt(futureTimestamp());
        client.setRefreshToken(QStringLiteral("refresh-1"));

        QTRY_COMPARE_WITH_TIMEOUT(expired.count(), 1, 5000);
        QCOMPARE(expired.first().at(0).toString(), QStringLiteral("revoked"));
        QCOMPARE(server.countPath("/api/v1/auth/refresh"), 1);
        QCOMPARE(server.countPath("/api/v1/auth/session"), 1);
        QCOMPARE(server.countPath("/api/v1/library/items"), 2);
        QList<QByteArray> libraryHeaders;
        for (const HttpRequest &request : server.requests()) {
            if (request.path == "/api/v1/library/items") {
                libraryHeaders.append(request.headers.value("authorization"));
            }
        }
        QCOMPARE(libraryHeaders, (QList<QByteArray>{QByteArray(), QByteArray("Bearer access-2")}));
        QVERIFY(client.authToken().isEmpty());
        QVERIFY(client.refreshToken().isEmpty());
        QCOMPARE(failed.count(), 1);
        QCOMPARE(failed.first().at(0).toString(), QStringLiteral("/api/v1/library/items"));
        // Nothing more is said once the request has failed.
        QTest::qWait(100);
        QCOMPARE(expired.count(), 1);
        QCOMPARE(failed.count(), 1);
    }

    // A renewal answered "too many tries" was not turned down: the sign-in is kept.
    void a_renewal_answered_429_keeps_the_sign_in() {
        auto store = std::make_shared<MemoryCredentialStore>();
        SessionManager manager(store);
        ApiClient client;
        wireLikeTheApp(manager, client);
        FakeHttpServer server;
        QVERIFY(server.start());
        server.setHandler([](const HttpRequest &) {
            HttpResponse response = serverError(429, "too_many_tries", "too many tries");
            response.headers.insert("Retry-After", "60");
            return response;
        });
        manager.setBaseUrl(server.baseUrl());
        manager.setRefreshToken(QStringLiteral("kept-refresh"));
        QSignalSpy expired(&client, &ApiClient::authExpired);
        QSignalSpy restoreFailed(&client, &ApiClient::sessionRestoreFailed);
        client.restoreSession();
        QTRY_COMPARE_WITH_TIMEOUT(restoreFailed.count(), 1, 5000);
        QCOMPARE(expired.count(), 0);
        QVERIFY(client.signInKeptUnanswered());
        QVERIFY(client.hasRefreshToken());
        QVERIFY(storeHolds(*store, QStringLiteral("kept-refresh")));
    }

    // The add-on shop's "set-up needed" answer (409) is said in one plain line, never in the
    // server's words, on the add-on routes, network protection's routes and the library's delete
    // and restore routes; anywhere else it keeps the words it had. It signs nobody out.
    void the_shops_set_up_needed_answer_is_said_plainly_data() {
        QTest::addColumn<QString>("call");
        QTest::addColumn<bool>("plain");
        QTest::newRow("a library item's delete") << QStringLiteral("deleteItem") << true;
        QTest::newRow("an episode's delete") << QStringLiteral("deleteEpisode") << true;
        QTest::newRow("an episode's restore") << QStringLiteral("restoreEpisode") << true;
        QTest::newRow("an item's blocked episodes restored") << QStringLiteral("restoreBlocked") << true;
        QTest::newRow("an add-on enabled") << QStringLiteral("enableExtension") << true;
        QTest::newRow("an add-on's set-up retried") << QStringLiteral("retrySetup") << true;
        QTest::newRow("network protection's status") << QStringLiteral("protectionStatus") << true;
        QTest::newRow("a library item's details") << QStringLiteral("details") << false;
        QTest::newRow("the shop's own uninstall") << QStringLiteral("shopUninstall") << false;
        QTest::newRow("a saved key replaced") << QStringLiteral("updateSecret") << true;
        QTest::newRow("a saved key removed") << QStringLiteral("deleteSecret") << true;
    }
    void the_shops_set_up_needed_answer_is_said_plainly() {
        QFETCH(QString, call);
        QFETCH(bool, plain);
        FakeHttpServer server;
        QVERIFY(server.start());
        const QString shopSaid = QStringLiteral("marketplace owner setup is ambiguous; trusted local setup is required");
        server.setHandler([](const HttpRequest &request) {
            if (request.path.startsWith("/api/v1/auth/")) {
                return serverError(409, "conflict", "email already registered");
            }
            return serverError(409, "conflict", "marketplace owner setup is ambiguous; trusted local setup is required");
        });
        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        client.setAuthToken(QStringLiteral("access-1"));
        QSignalSpy failed(&client, &ApiClient::requestFailed);
        QSignalSpy detailed(&client, &ApiClient::requestFailedDetailed);
        QSignalSpy expired(&client, &ApiClient::authExpired);
        if (call == "deleteItem") client.deleteLibraryItemWithAction(QStringLiteral("item-1"), QString(), false);
        else if (call == "deleteEpisode") client.deleteEpisode(QStringLiteral("episode-1"));
        else if (call == "restoreEpisode") client.restoreEpisode(QStringLiteral("episode-1"));
        else if (call == "restoreBlocked") client.restoreBlockedEpisodes(QStringLiteral("item-1"));
        else if (call == "enableExtension") client.enableExtension(QStringLiteral("extension-1"));
        else if (call == "retrySetup") client.retryExtensionSetup(QStringLiteral("extension-1"));
        else if (call == "protectionStatus") client.fetchNetworkProtectionStatus();
        else if (call == "details") client.fetchMediaDetails(QStringLiteral("item-1"));
        else if (call == "updateSecret") client.updateSecret(kKeyId, QStringLiteral("new-value"));
        else if (call == "deleteSecret") client.deleteSecret(kKeyId);
        else client.uninstallMarketplaceExtension(QStringLiteral("extension-1"));
        QTRY_VERIFY_WITH_TIMEOUT(detailed.count() >= 1, 5000);
        QTRY_VERIFY_WITH_TIMEOUT(failed.count() >= 1, 5000);
        const QString expected = plain
            ? QStringLiteral("This server needs setting up on its own computer before this can be changed. Ask the person who runs it.")
            : shopSaid;
        const QVariantMap error = detailed.at(0).at(1).toMap();
        QCOMPARE(error.value("status").toInt(), 409);
        QCOMPARE(error.value("code").toString(), QStringLiteral("conflict"));
        QCOMPARE(error.value("message").toString(), expected);
        QCOMPARE(failed.at(0).at(1).toString(), expected);
        QCOMPARE(expired.count(), 0);
        QCOMPARE(client.authToken(), QStringLiteral("access-1"));
        // Any other 409 keeps its own words, as before. The sign-up's own failure is picked by its
        // endpoint: an add-on's set-up retried and the shop's uninstall ask for the add-ons'
        // status afterwards, and that request's failure may come before or after it.
        const QString signupEndpoint = QStringLiteral("/api/v1/auth/signup");
        const auto signupSaid = [&failed, &signupEndpoint]() {
            QStringList said;
            for (const QList<QVariant> &one : failed) {
                if (one.at(0).toString() == signupEndpoint) said << one.at(1).toString();
            }
            return said;
        };
        client.signup(QStringLiteral("sam@example.test"), QStringLiteral("long-enough"));
        QTRY_COMPARE_WITH_TIMEOUT(signupSaid().size(), 1, 5000);
        QCOMPARE(signupSaid().constFirst(), QStringLiteral("email already registered"));
    }

    // ---- the add-on pages' calls: a saved key replaced or removed ----

    void a_saved_key_is_replaced_and_the_keys_are_read_again() {
        FakeHttpServer server;
        QVERIFY(server.start());
        server.setHandler([](const HttpRequest &request) -> HttpResponse {
            if (request.path == kKeyPath && request.method == "PATCH") {
                return {200, jsonBody(savedKey(kKeyId, "api_key")), 0};
            }
            if (request.path == "/api/v1/extensions/secrets" && request.method == "GET") {
                return {200, jsonBody(QJsonArray{savedKey(kKeyId, "api_key")}), 0};
            }
            return {404, R"({"code":"not_found","message":"not found"})", 0};
        });
        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        client.setAuthToken(QStringLiteral("owner-access"));
        QSignalSpy finished(&client, &ApiClient::requestFinished);
        QSignalSpy failed(&client, &ApiClient::requestFailed);
        const quint64 ticket = client.beginRequestTicket();
        client.updateSecret(kKeyId, QStringLiteral("new-value"));
        client.endRequestTicket(ticket);
        QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 1, 5000);
        QCOMPARE(finished.first().at(0).toULongLong(), ticket);
        const QVariantMap result = finished.first().at(2).toMap();
        QCOMPARE(result.value("ok").toBool(), true);
        QCOMPARE(result.value("requests").toInt(), 2);
        QCOMPARE(failed.count(), 0);
        QCOMPARE(server.requests().size(), 2);
        QCOMPARE(server.requests().at(0).method, QByteArray("PATCH"));
        QCOMPARE(server.requests().at(0).path, kKeyPath);
        QCOMPARE(QJsonDocument::fromJson(server.requests().at(0).body).object(),
                 (QJsonObject{{"value", "new-value"}}));
        QCOMPARE(server.requests().at(0).headers.value("authorization"), QByteArray("Bearer owner-access"));
        QCOMPARE(server.requests().at(1).method, QByteArray("GET"));
        QCOMPARE(server.requests().at(1).path, QByteArray("/api/v1/extensions/secrets"));
        QCOMPARE(client.extensionsSecrets().size(), 1);
    }

    void a_saved_key_is_removed_and_the_keys_are_read_again() {
        FakeHttpServer server;
        QVERIFY(server.start());
        server.setHandler([](const HttpRequest &request) -> HttpResponse {
            if (request.path == kKeyPath && request.method == "DELETE") {
                return {200, R"({"status":"deleted"})", 0};
            }
            if (request.path == "/api/v1/extensions/secrets" && request.method == "GET") {
                return {200, jsonBody(QJsonArray{savedKey(QStringLiteral("other-key"), "username")}), 0};
            }
            return {404, R"({"code":"not_found","message":"not found"})", 0};
        });
        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        client.setAuthToken(QStringLiteral("owner-access"));
        QSignalSpy keys(&client, &ApiClient::extensionsSecretsChanged);
        QSignalSpy finished(&client, &ApiClient::requestFinished);
        const quint64 ticket = client.beginRequestTicket();
        client.deleteSecret(kKeyId);
        client.endRequestTicket(ticket);
        QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 1, 5000);
        QCOMPARE(finished.first().at(2).toMap().value("ok").toBool(), true);
        QCOMPARE(finished.first().at(2).toMap().value("requests").toInt(), 2);
        QCOMPARE(server.requests().size(), 2);
        QCOMPARE(server.requests().at(0).method, QByteArray("DELETE"));
        QCOMPARE(server.requests().at(0).path, kKeyPath);
        QCOMPARE(server.requests().at(1).path, QByteArray("/api/v1/extensions/secrets"));
        QCOMPARE(keys.count(), 1);
        QCOMPARE(client.extensionsSecrets().size(), 1);
        QCOMPARE(client.extensionsSecrets().first().toMap().value("secretId").toString(), QStringLiteral("other-key"));
    }

    // The key was replaced, but the keys could not be read again: the ticket ends not ok, with
    // its one failure marked as a follow-up, so a page can say "saved" and still read again.
    void a_refused_key_read_after_a_saved_key_counts_as_a_follow_up() {
        FakeHttpServer server;
        QVERIFY(server.start());
        server.setHandler([](const HttpRequest &request) -> HttpResponse {
            if (request.path == kKeyPath && request.method == "PATCH") {
                return {200, jsonBody(savedKey(kKeyId, "api_key")), 0};
            }
            if (request.path == "/api/v1/extensions/secrets" && request.method == "GET") {
                return {500, R"({"code":"internal","message":"keys could not be read"})", 0};
            }
            return {404, R"({"code":"not_found","message":"not found"})", 0};
        });
        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        client.setAuthToken(QStringLiteral("owner-access"));
        QSignalSpy finished(&client, &ApiClient::requestFinished);
        const quint64 ticket = client.beginRequestTicket();
        client.updateSecret(kKeyId, QStringLiteral("new-value"));
        client.endRequestTicket(ticket);
        QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 1, 5000);
        QCOMPARE(finished.first().at(0).toULongLong(), ticket);
        QCOMPARE(finished.first().at(1).toBool(), false);
        const QVariantMap result = finished.first().at(2).toMap();
        QCOMPARE(result.value("ok").toBool(), false);
        QCOMPARE(result.value("requests").toInt(), 2);
        QCOMPARE(result.value("failed").toInt(), 1);
        const QVariantMap failure = result.value("failures").toList().first().toMap();
        QCOMPARE(failure.value("followUp").toBool(), true);
        QCOMPARE(failure.value("endpoint").toString(), QStringLiteral("/api/v1/extensions/secrets"));
        QCOMPARE(server.countPath(kKeyPath), 1);
    }

    void a_key_value_is_never_written_to_the_log() {
        FakeHttpServer server;
        QVERIFY(server.start());
        server.setHandler([](const HttpRequest &request) -> HttpResponse {
            if (request.path == kKeyPath) {
                return {200, jsonBody(savedKey(kKeyId, "api_key")), 0};
            }
            return {200, jsonBody(QJsonArray{savedKey(kKeyId, "api_key")}), 0};
        });
        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        client.setAuthToken(QStringLiteral("owner-access"));
        const QString value = QStringLiteral("pv-7c1f-never-logged");
        LogCapture log;
        client.updateSecret(kKeyId, value);
        QTRY_COMPARE_WITH_TIMEOUT(server.countPath("/api/v1/extensions/secrets"), 1, 5000);
        QTest::qWait(50);
        QVERIFY(log.contains(QStringLiteral("keys QList(\"value\")")));
        QVERIFY(!log.contains(value));
        QCOMPARE(QJsonDocument::fromJson(findRequest(server.requests(), kKeyPath)->body).object().value("value").toString(), value);
    }

    void a_key_without_an_id_or_a_value_is_not_sent() {
        FakeHttpServer server;
        QVERIFY(server.start());
        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        client.setAuthToken(QStringLiteral("owner-access"));
        QSignalSpy finished(&client, &ApiClient::requestFinished);
        const QString label = QStringLiteral("/api/v1/extensions/secrets/:id");
        const QList<std::pair<std::function<void()>, QString>> calls{
            {[&client]() { client.updateSecret(QStringLiteral("  "), QStringLiteral("value")); }, QStringLiteral("Secret id is required.")},
            {[&client]() { client.deleteSecret(QString()); }, QStringLiteral("Secret id is required.")},
            {[&client]() { client.updateSecret(kKeyId, QStringLiteral("   ")); }, QStringLiteral("Secret value is required.")},
        };
        for (const auto &call : calls) {
            finished.clear();
            const quint64 ticket = client.beginRequestTicket();
            call.first();
            client.endRequestTicket(ticket);
            QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 1, 5000);
            const QVariantMap result = finished.first().at(2).toMap();
            QCOMPARE(result.value("ok").toBool(), false);
            QCOMPARE(result.value("requests").toInt(), 0);
            QCOMPARE(result.value("failed").toInt(), 1);
            QCOMPARE(result.value("notSent").toBool(), false);
            const QVariantMap failure = result.value("failures").toList().first().toMap();
            QCOMPARE(failure.value("endpoint").toString(), label);
            QCOMPARE(failure.value("message").toString(), call.second);
        }
        QTest::qWait(50);
        QCOMPARE(server.requests().size(), 0);
    }

    void the_id_of_a_key_goes_into_the_address_percent_encoded() {
        FakeHttpServer server;
        QVERIFY(server.start());
        server.setHandler([](const HttpRequest &request) -> HttpResponse {
            if (request.path == "/api/v1/extensions/secrets") {
                return {200, "[]", 0};
            }
            return {200, R"({"status":"deleted"})", 0};
        });
        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        client.setAuthToken(QStringLiteral("owner-access"));
        client.updateSecret(QStringLiteral("a/b c"), QStringLiteral("value"));
        client.deleteSecret(QStringLiteral(" a/b c "));
        QTRY_COMPARE_WITH_TIMEOUT(server.countPath("/api/v1/extensions/secrets"), 2, 5000);
        QCOMPARE(server.countPath("/api/v1/extensions/secrets/a%2Fb%20c"), 2);
    }

    void a_refused_key_change_is_told_with_the_servers_words_and_reads_nothing() {
        FakeHttpServer server;
        QVERIFY(server.start());
        server.setHandler([](const HttpRequest &request) -> HttpResponse {
            if (request.path == kKeyPath) {
                return serverError(404, "not_found", "secret not found");
            }
            return {200, "[]", 0};
        });
        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        client.setAuthToken(QStringLiteral("owner-access"));
        QSignalSpy failed(&client, &ApiClient::requestFailed);
        QSignalSpy detailed(&client, &ApiClient::requestFailedDetailed);
        QSignalSpy expired(&client, &ApiClient::authExpired);
        client.updateSecret(kKeyId, QStringLiteral("new-value"));
        QTRY_COMPARE_WITH_TIMEOUT(failed.count(), 1, 5000);
        client.deleteSecret(kKeyId);
        QTRY_COMPARE_WITH_TIMEOUT(failed.count(), 2, 5000);
        for (int index = 0; index < 2; ++index) {
            QCOMPARE(detailed.at(index).at(0).toString(), QString::fromUtf8(kKeyPath));
            QCOMPARE(detailed.at(index).at(1).toMap().value("status").toInt(), 404);
            QCOMPARE(detailed.at(index).at(1).toMap().value("code").toString(), QStringLiteral("not_found"));
            QCOMPARE(failed.at(index).at(0).toString(), QString::fromUtf8(kKeyPath));
            QCOMPARE(failed.at(index).at(1).toString(), QStringLiteral("secret not found"));
        }
        QTest::qWait(50);
        QCOMPARE(server.countPath("/api/v1/extensions/secrets"), 0);
        QCOMPARE(expired.count(), 0);
    }

    void an_answer_that_is_not_an_object_reads_nothing() {
        FakeHttpServer server;
        QVERIFY(server.start());
        server.setHandler([](const HttpRequest &) -> HttpResponse { return {200, "[]", 0}; });
        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        client.setAuthToken(QStringLiteral("owner-access"));
        QSignalSpy failed(&client, &ApiClient::requestFailed);
        client.updateSecret(kKeyId, QStringLiteral("new-value"));
        QTRY_COMPARE_WITH_TIMEOUT(failed.count(), 1, 5000);
        client.deleteSecret(kKeyId);
        QTRY_COMPARE_WITH_TIMEOUT(failed.count(), 2, 5000);
        QCOMPARE(failed.at(0).at(0).toString(), QStringLiteral("/api/v1/extensions/secrets/:id"));
        QCOMPARE(failed.at(0).at(1).toString(), QStringLiteral("Update secret response was not an object."));
        QCOMPARE(failed.at(1).at(1).toString(), QStringLiteral("Delete secret response was not an object."));
        QTest::qWait(50);
        QCOMPARE(server.countPath("/api/v1/extensions/secrets"), 0);
    }

    void a_key_change_dropped_by_a_change_of_server_tells_its_ticket_cancelled() {
        FakeHttpServer server;
        QVERIFY(server.start());
        server.setHandler([](const HttpRequest &request) -> HttpResponse {
            if (request.path == kKeyPath) {
                return {200, jsonBody(savedKey(kKeyId, "api_key")), 300};
            }
            return {200, "[]", 0};
        });
        FakeHttpServer elsewhere;
        QVERIFY(elsewhere.start());
        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        client.setAuthToken(QStringLiteral("owner-access"));
        QSignalSpy finished(&client, &ApiClient::requestFinished);
        const quint64 ticket = client.beginRequestTicket();
        client.updateSecret(kKeyId, QStringLiteral("new-value"));
        client.endRequestTicket(ticket);
        QTRY_COMPARE_WITH_TIMEOUT(server.countPath(kKeyPath), 1, 5000);
        client.setBaseUrl(elsewhere.baseUrl());
        QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 1, 5000);
        const QVariantMap result = finished.first().at(2).toMap();
        QCOMPARE(result.value("ok").toBool(), false);
        QCOMPARE(result.value("cancelled").toBool(), true);
        QCOMPARE(result.value("requests").toInt(), 1);
        QTest::qWait(400);
        QCOMPARE(server.countPath("/api/v1/extensions/secrets"), 0);
        QCOMPARE(elsewhere.requests().size(), 0);
    }

    // ---- the add-on slots emptied at a sign-out, a change of server or of profile ----

    void the_add_on_slots_are_emptied_at_a_sign_out() {
        checkTheAddOnSlotsEmptiedBy([](ApiClient &client, FakeHttpServer &) {
            QSignalSpy done(&client, &ApiClient::logoutCompleted);
            client.logout();
            QTRY_COMPARE_WITH_TIMEOUT(done.count(), 1, 5000);
        }, true);
    }

    void the_add_on_slots_are_emptied_at_a_sign_out_that_tells_the_server() {
        checkTheAddOnSlotsEmptiedBy([](ApiClient &client, FakeHttpServer &) {
            QSignalSpy told(&client, &ApiClient::serverToldOfSignOut);
            client.signOutTellingServer(5000);
            QTRY_COMPARE_WITH_TIMEOUT(told.count(), 1, 5000);
        }, true);
    }

    void the_add_on_slots_are_emptied_at_a_change_of_server() {
        checkTheAddOnSlotsEmptiedBy([](ApiClient &client, FakeHttpServer &elsewhere) {
            client.setBaseUrl(elsewhere.baseUrl());
        }, true);
    }

    void the_add_on_slots_are_emptied_when_the_sign_in_is_forgotten() {
        checkTheAddOnSlotsEmptiedBy([](ApiClient &client, FakeHttpServer &) {
            client.setAuthToken(QString());
        }, false);
    }

    void the_add_on_slots_are_emptied_at_a_change_of_profile() {
        checkTheAddOnSlotsEmptiedBy([](ApiClient &client, FakeHttpServer &) {
            QSignalSpy selected(&client, &ApiClient::profileSelected);
            client.selectProfile(kSecondProfileId, QString());
            QTRY_COMPARE_WITH_TIMEOUT(selected.count(), 1, 5000);
        }, true);
    }

    void empty_add_on_slots_tell_nothing_at_a_sign_out() {
        FakeHttpServer server;
        QVERIFY(server.start());
        server.setHandler(addOnSlotsAnswer);
        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        client.setAuthToken(QStringLiteral("access-1"));
        QStringList *told = recordAddOnSignals(client);
        QSignalSpy done(&client, &ApiClient::logoutCompleted);
        client.logout();
        QTRY_COMPARE_WITH_TIMEOUT(done.count(), 1, 5000);
        QCOMPARE(*told, QStringList{QStringLiteral("authTokenChanged")});
    }

    void a_request_asked_for_while_the_add_on_slots_empty_is_not_sent() {
        FakeHttpServer server;
        QVERIFY(server.start());
        server.setHandler(addOnSlotsAnswer);
        FakeHttpServer elsewhere;
        QVERIFY(elsewhere.start());
        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        client.setAuthToken(QStringLiteral("access-1"));
        // A caller that reads something else whenever the copies change.
        QObject::connect(&client, &ApiClient::extensionsInstancesChanged, &client,
                         [&client]() { client.fetchDownloaderProfile(); });
        QSignalSpy expired(&client, &ApiClient::authExpired);
        QSignalSpy failed(&client, &ApiClient::requestFailed);
        QSignalSpy detailed(&client, &ApiClient::requestFailedDetailed);

        client.fetchExtensionInstances();
        QTRY_COMPARE_WITH_TIMEOUT(server.countPath(kProfilePath), 1, 5000);
        QTRY_VERIFY_WITH_TIMEOUT(!client.extensionsDownloaderProfile().isEmpty(), 5000);
        client.setAuthToken(QString());
        QCOMPARE(failed.count(), 1);
        QCOMPARE(failed.first().at(0).toString(), QString::fromUtf8(kProfilePath));
        QCOMPARE(failed.first().at(1).toString(), QStringLiteral("Signed out."));
        QCOMPARE(detailed.first().at(1).toMap().value("code").toString(), QStringLiteral("auth_context_transition"));
        QTest::qWait(200);
        QCOMPARE(server.countPath(kProfilePath), 1);
        QCOMPARE(expired.count(), 0);

        // The same at a change of server: nothing reaches either server.
        client.setAuthToken(QStringLiteral("access-2"));
        client.fetchExtensionInstances();
        QTRY_COMPARE_WITH_TIMEOUT(server.countPath(kProfilePath), 2, 5000);
        QTest::qWait(100);
        failed.clear();
        const int before = server.requests().size();
        client.setBaseUrl(elsewhere.baseUrl());
        QCOMPARE(failed.count(), 1);
        QCOMPARE(failed.first().at(0).toString(), QString::fromUtf8(kProfilePath));
        QCOMPARE(failed.first().at(1).toString(), QStringLiteral("Server changed."));
        QTest::qWait(200);
        QCOMPARE(server.requests().size(), before);
        QCOMPARE(elsewhere.requests().size(), 0);
        QCOMPARE(expired.count(), 0);
    }

    void a_request_asked_for_while_the_add_on_slots_empty_counts_under_its_ticket() {
        FakeHttpServer server;
        QVERIFY(server.start());
        server.setHandler(addOnSlotsAnswer);
        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        client.setAuthToken(QStringLiteral("access-1"));
        QVERIFY(fillEveryAddOnSlot(client));
        QSignalSpy finished(&client, &ApiClient::requestFinished);
        quint64 ticket = 0;
        QObject::connect(&client, &ApiClient::extensionsStatusSummaryChanged, &client, [&client, &ticket]() {
            if (ticket == 0) {
                ticket = client.beginRequestTicket();
                client.fetchExtensionStatusSummary();
                client.endRequestTicket(ticket);
            }
        });
        const int before = server.countPath(kStatusPath);
        client.setAuthToken(QString());
        QVERIFY(ticket != 0);
        QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 1, 5000);
        const QVariantMap result = finished.first().at(2).toMap();
        QCOMPARE(result.value("requests").toInt(), 1);
        QCOMPARE(result.value("failed").toInt(), 1);
        QCOMPARE(result.value("failures").toList().first().toMap().value("message").toString(), QStringLiteral("Signed out."));
        QCOMPARE(server.countPath(kStatusPath), before);
    }

    void the_times_of_the_last_look_and_the_downloader_profile_are_kept_at_a_sign_out() {
        FakeHttpServer server;
        QVERIFY(server.start());
        server.setHandler(addOnSlotsAnswer);
        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        client.setAuthToken(QStringLiteral("access-1"));
        QVERIFY(fillEveryAddOnSlot(client));
        client.fetchDownloaderProfile();
        QTRY_VERIFY_WITH_TIMEOUT(!client.extensionsDownloaderProfile().isEmpty(), 5000);
        QSignalSpy done(&client, &ApiClient::logoutCompleted);
        client.logout();
        QTRY_COMPARE_WITH_TIMEOUT(done.count(), 1, 5000);
        QVERIFY(client.extensionsInstalled().isEmpty());
        QCOMPARE(client.extensionsLastRefreshedAt(), QStringLiteral("2026-11-30T09:00:00Z"));
        QCOMPARE(client.extensionsLastRefreshSuccessAt(), QStringLiteral("2026-11-30T09:00:01Z"));
        QCOMPARE(client.extensionsDownloaderProfile(), QStringLiteral("balanced"));
        QCOMPARE(client.extensionsDownloaderProfileOptions().size(), 1);
    }

    // ---- an older status answer after a newer one ----

    void an_older_status_answer_after_a_newer_one_is_thrown_away() {
        FakeHttpServer server;
        QVERIFY(server.start());
        const QList<HttpResponse> answers{{200, statusAnswer("first"), 300}, {200, statusAnswer("second"), 0}};
        int asked = 0;
        server.setHandler([&](const HttpRequest &request) {
            return request.path == kStatusPath ? answers.value(asked++) : addOnSlotsAnswer(request);
        });
        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        client.setAuthToken(QStringLiteral("owner-access"));
        QSignalSpy changed(&client, &ApiClient::extensionsStatusSummaryChanged);
        QSignalSpy failed(&client, &ApiClient::requestFailed);
        client.fetchExtensionStatusSummary();
        QTRY_COMPARE_WITH_TIMEOUT(asked, 1, 5000);
        client.fetchExtensionStatusSummary();
        QTRY_COMPARE_WITH_TIMEOUT(changed.count(), 1, 5000);
        QTest::qWait(500);
        QCOMPARE(changed.count(), 1);
        QCOMPARE(client.extensionsStatusItems().first().toMap().value("state").toString(), QStringLiteral("second"));
        QCOMPARE(failed.count(), 0);
    }

    void an_older_status_answer_that_comes_first_is_kept_until_the_newer_one() {
        FakeHttpServer server;
        QVERIFY(server.start());
        const QList<HttpResponse> answers{{200, statusAnswer("first"), 100}, {200, statusAnswer("second"), 300}};
        int asked = 0;
        server.setHandler([&](const HttpRequest &request) {
            return request.path == kStatusPath ? answers.value(asked++) : addOnSlotsAnswer(request);
        });
        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        client.setAuthToken(QStringLiteral("owner-access"));
        QSignalSpy changed(&client, &ApiClient::extensionsStatusSummaryChanged);
        QStringList seen;
        QObject::connect(&client, &ApiClient::extensionsStatusSummaryChanged, &client, [&client, &seen]() {
            seen << client.extensionsStatusItems().first().toMap().value("state").toString();
        });
        client.fetchExtensionStatusSummary();
        QTRY_COMPARE_WITH_TIMEOUT(asked, 1, 5000);
        client.fetchExtensionStatusSummary();
        QTRY_COMPARE_WITH_TIMEOUT(changed.count(), 2, 5000);
        QCOMPARE(seen, (QStringList{"first", "second"}));
        QTest::qWait(100);
        QCOMPARE(changed.count(), 2);
    }

    void an_older_status_answer_is_kept_when_the_newer_one_fails() {
        FakeHttpServer server;
        QVERIFY(server.start());
        const QList<HttpResponse> answers{{200, statusAnswer("first"), 300}, serverError(500, "internal", "broken")};
        int asked = 0;
        server.setHandler([&](const HttpRequest &request) {
            return request.path == kStatusPath ? answers.value(asked++) : addOnSlotsAnswer(request);
        });
        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        client.setAuthToken(QStringLiteral("owner-access"));
        QSignalSpy changed(&client, &ApiClient::extensionsStatusSummaryChanged);
        QSignalSpy failed(&client, &ApiClient::requestFailed);
        client.fetchExtensionStatusSummary();
        QTRY_COMPARE_WITH_TIMEOUT(asked, 1, 5000);
        client.fetchExtensionStatusSummary();
        QTRY_COMPARE_WITH_TIMEOUT(failed.count(), 1, 5000);
        QTRY_COMPARE_WITH_TIMEOUT(changed.count(), 1, 5000);
        QCOMPARE(client.extensionsStatusItems().first().toMap().value("state").toString(), QStringLiteral("first"));
    }

    void a_thrown_away_status_answer_still_ends_its_ticket_well() {
        FakeHttpServer server;
        QVERIFY(server.start());
        const QList<HttpResponse> answers{{200, statusAnswer("first"), 300}, {200, statusAnswer("second"), 0}};
        int asked = 0;
        server.setHandler([&](const HttpRequest &request) {
            return request.path == kStatusPath ? answers.value(asked++) : addOnSlotsAnswer(request);
        });
        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        client.setAuthToken(QStringLiteral("owner-access"));
        QSignalSpy finished(&client, &ApiClient::requestFinished);
        const quint64 ticket = client.beginRequestTicket();
        client.fetchExtensionStatusSummary();
        client.endRequestTicket(ticket);
        QTRY_COMPARE_WITH_TIMEOUT(asked, 1, 5000);
        client.fetchExtensionStatusSummary();
        QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 1, 5000);
        const QVariantMap result = finished.first().at(2).toMap();
        QCOMPARE(result.value("ok").toBool(), true);
        QCOMPARE(result.value("requests").toInt(), 1);
        QCOMPARE(result.value("failed").toInt(), 0);
        QCOMPARE(client.extensionsStatusItems().first().toMap().value("state").toString(), QStringLiteral("second"));
    }

    void the_status_read_after_a_press_counts_as_newer_than_a_slow_one() {
        FakeHttpServer server;
        QVERIFY(server.start());
        const QList<HttpResponse> answers{{200, statusAnswer("before the press"), 400}, {200, statusAnswer("after the press"), 0}};
        int asked = 0;
        server.setHandler([&](const HttpRequest &request) -> HttpResponse {
            if (request.path == "/api/v1/extensions/example.addon/enable") {
                return {200, R"({"enabled":true})", 0};
            }
            return request.path == kStatusPath ? answers.value(asked++) : addOnSlotsAnswer(request);
        });
        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        client.setAuthToken(QStringLiteral("owner-access"));
        QSignalSpy changed(&client, &ApiClient::extensionsStatusSummaryChanged);
        client.fetchExtensionStatusSummary();
        QTRY_COMPARE_WITH_TIMEOUT(asked, 1, 5000);
        client.enableExtension(kAddOnId);
        QTRY_COMPARE_WITH_TIMEOUT(changed.count(), 1, 5000);
        QCOMPARE(asked, 2);
        QTest::qWait(500);
        QCOMPARE(changed.count(), 1);
        QCOMPARE(client.extensionsStatusItems().first().toMap().value("state").toString(), QStringLiteral("after the press"));
    }

    // Holds the older rule that an answer to a request cut off by a sign-out is dropped by its
    // generation: the slot is empty before and after, so the emptying itself is not what it holds.
    void a_status_answer_out_at_a_sign_out_is_dropped_by_its_generation() {
        FakeHttpServer server;
        QVERIFY(server.start());
        server.setHandler([](const HttpRequest &request) -> HttpResponse {
            if (request.path == kStatusPath) {
                return {200, statusAnswer("late"), 300};
            }
            return addOnSlotsAnswer(request);
        });
        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        client.setAuthToken(QStringLiteral("owner-access"));
        QSignalSpy changed(&client, &ApiClient::extensionsStatusSummaryChanged);
        client.fetchExtensionStatusSummary();
        QTRY_COMPARE_WITH_TIMEOUT(server.countPath(kStatusPath), 1, 5000);
        QSignalSpy done(&client, &ApiClient::logoutCompleted);
        client.logout();
        QTRY_COMPARE_WITH_TIMEOUT(done.count(), 1, 5000);
        QTest::qWait(500);
        QCOMPARE(changed.count(), 0);
        QVERIFY(client.extensionsStatusItems().isEmpty());
    }

    void a_follow_up_asked_for_by_a_request_failed_in_a_cancel_is_turned_away_data() {
        QTest::addColumn<QString>("road");
        QTest::addColumn<QString>("words");
        QTest::addColumn<bool>("checksTheRenewal");
        QTest::newRow("logout") << QStringLiteral("logout") << QStringLiteral("Signed out.") << false;
        QTest::newRow("signOutTellingServer") << QStringLiteral("signOutTellingServer") << QStringLiteral("Signed out.") << true;
        QTest::newRow("setBaseUrl") << QStringLiteral("setBaseUrl") << QStringLiteral("Server changed.") << true;
        QTest::newRow("selectProfile") << QStringLiteral("selectProfile") << QStringLiteral("Profile changed.") << false;
    }

    // A store removal waits for a renewal of the sign-in when the road is taken. Failing it runs
    // its error handler inside the cancel, and that handler asks for the status again: the ask
    // must be turned away with the road's own words, not sent to the server just left, and it
    // must not start a renewal that would sign the person back in.
    void a_follow_up_asked_for_by_a_request_failed_in_a_cancel_is_turned_away() {
        QFETCH(QString, road);
        QFETCH(QString, words);
        QFETCH(bool, checksTheRenewal);
        const auto answer = [](const HttpRequest &request) -> HttpResponse {
            if (request.path == "/api/v1/auth/refresh") {
                return {200, jsonBody(tokenResponse("access-2", "refresh-2")), 500};
            }
            if (request.path == "/api/v1/auth/session") {
                return {200, jsonBody(sessionResponse()), 0};
            }
            if (request.path == "/api/v1/marketplace/installations/uninstall") {
                return {200, R"({"status":"removed"})", 0};
            }
            return addOnSlotsAnswer(request);
        };
        FakeHttpServer server;
        QVERIFY(server.start());
        server.setHandler(answer);
        FakeHttpServer elsewhere;
        QVERIFY(elsewhere.start());
        elsewhere.setHandler(answer);
        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        client.setAuthToken(QStringLiteral("access-1"));
        client.setRefreshToken(QStringLiteral("refresh-1"));
        client.setAccessTokenExpiresAt(QDateTime::currentDateTimeUtc().addSecs(-1).toString(Qt::ISODateWithMs));
        QSignalSpy failed(&client, &ApiClient::requestFailed);

        client.uninstallMarketplaceExtension(kAddOnId);
        QTRY_COMPARE_WITH_TIMEOUT(server.countPath("/api/v1/auth/refresh"), 1, 5000);
        QCOMPARE(server.countPath("/api/v1/marketplace/installations/uninstall"), 0);

        if (road == QStringLiteral("logout")) {
            client.logout();
        } else if (road == QStringLiteral("signOutTellingServer")) {
            client.signOutTellingServer(5000);
        } else if (road == QStringLiteral("setBaseUrl")) {
            client.setBaseUrl(elsewhere.baseUrl());
        } else {
            client.selectProfile(kSecondProfileId, QString());
        }
        QTest::qWait(800);

        QCOMPARE(server.countPath(kStatusPath), 0);
        QCOMPARE(elsewhere.countPath(kStatusPath), 0);
        QVERIFY(client.extensionsStatusItems().isEmpty());
        bool turnedAway = false;
        for (const QList<QVariant> &said : std::as_const(failed)) {
            if (said.at(0).toString() == QString::fromUtf8(kStatusPath) && said.at(1).toString() == words) {
                turnedAway = true;
            }
        }
        QVERIFY(turnedAway);
        if (checksTheRenewal) {
            QCOMPARE(server.countPath("/api/v1/auth/refresh"), 1);
            QCOMPARE(elsewhere.countPath("/api/v1/auth/refresh"), 0);
            QVERIFY(!client.refreshInFlight());
            QVERIFY(client.authToken().isEmpty());
        }
    }

    // ---- the store's removal of an add-on and its own limit ----

    void the_store_limits_are_fifteen_seconds_and_five_minutes() {
        ApiClient client;
        QCOMPARE(client.marketplaceUsualTimeLimitMs(), 15000);
        QCOMPARE(client.marketplaceRemovalTimeLimitMs(), 300000);
    }

    void the_store_removal_waits_past_the_usual_store_limit() {
        FakeHttpServer server;
        QVERIFY(server.start());
        bool removed = false;
        server.setHandler([&removed](const HttpRequest &request) -> HttpResponse {
            if (request.path == "/api/v1/marketplace/installations/uninstall") {
                removed = true;
                return {200, R"({"status":"uninstalled"})", 600};
            }
            if (request.path == "/api/v1/extensions/catalog") {
                const QJsonArray installed = removed ? QJsonArray{}
                    : QJsonArray{QJsonObject{{"extension_id", kAddOnId}, {"name", "Example"}}};
                return {200, jsonBody(QJsonObject{{"installed", installed}, {"available", QJsonArray{}}, {"core_extensions", QJsonArray{}}}), 0};
            }
            return addOnSlotsAnswer(request);
        });
        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        client.setAuthToken(QStringLiteral("owner-access"));
        client.setMarketplaceTimeLimitsForTests(200, 1500);
        client.fetchExtensionsCatalog();
        QTRY_COMPARE_WITH_TIMEOUT(client.extensionsInstalled().size(), 1, 5000);
        QSignalSpy uninstalled(&client, &ApiClient::extensionUninstalled);
        QSignalSpy failed(&client, &ApiClient::requestFailed);
        client.uninstallMarketplaceExtension(kAddOnId);
        QCOMPARE(client.extensionUninstallingIds(), QStringList{kAddOnId});
        QTRY_COMPARE_WITH_TIMEOUT(uninstalled.count() + failed.count(), 1, 5000);
        QCOMPARE(failed.count(), 0);
        QCOMPARE(uninstalled.first().at(0).toString(), kAddOnId);
        QCOMPARE(uninstalled.first().at(1).toString(), QStringLiteral("Example"));
        QVERIFY(client.extensionUninstallingIds().isEmpty());
        QVERIFY(client.extensionsInstalled().isEmpty());
    }

    void the_store_removal_ends_at_its_own_limit_as_unanswered() {
        FakeHttpServer server;
        QVERIFY(server.start());
        server.setHandler([](const HttpRequest &request) -> HttpResponse {
            if (request.path == "/api/v1/marketplace/installations/uninstall") {
                return {200, R"({"status":"uninstalled"})", 3000};
            }
            return addOnSlotsAnswer(request);
        });
        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        client.setAuthToken(QStringLiteral("owner-access"));
        client.setMarketplaceTimeLimitsForTests(200, 1500);
        QSignalSpy detailed(&client, &ApiClient::requestFailedDetailed);
        QSignalSpy failed(&client, &ApiClient::requestFailed);
        QSignalSpy uninstalled(&client, &ApiClient::extensionUninstalled);
        QElapsedTimer waited;
        waited.start();
        client.uninstallMarketplaceExtension(kAddOnId);
        QTRY_COMPARE_WITH_TIMEOUT(failed.count(), 1, 5000);
        QVERIFY(waited.elapsed() >= 1400);
        QCOMPARE(detailed.first().at(0).toString(), QStringLiteral("/api/v1/marketplace/installations/uninstall"));
        const QVariantMap error = detailed.first().at(1).toMap();
        QCOMPARE(error.value("code").toString(), QStringLiteral("timed_out"));
        QCOMPARE(error.value("status").toInt(), 0);
        QCOMPARE(error.value("message").toString(), QStringLiteral("No answer in time."));
        QCOMPARE(failed.first().at(1).toString(), QStringLiteral("No answer in time."));
        QVERIFY(client.extensionUninstallingIds().isEmpty());
        QTRY_COMPARE_WITH_TIMEOUT(server.countPath(kStatusPath), 1, 5000);
        QCOMPARE(uninstalled.count(), 0);
    }

    void the_other_store_requests_keep_the_usual_limit() {
        FakeHttpServer server;
        QVERIFY(server.start());
        server.setHandler([](const HttpRequest &) -> HttpResponse {
            return {200, R"({"schema_version":1,"operation":null})", 600};
        });
        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        client.setAuthToken(QStringLiteral("owner-access"));
        client.setMarketplaceTimeLimitsForTests(200, 1500);
        QSignalSpy detailed(&client, &ApiClient::requestFailedDetailed);
        QElapsedTimer waited;
        waited.start();
        client.fetchCurrentMarketplaceInstallation();
        QTRY_COMPARE_WITH_TIMEOUT(detailed.count(), 1, 5000);
        QVERIFY(waited.elapsed() < 550);
        QCOMPARE(detailed.first().at(0).toString(), QStringLiteral("/api/v1/marketplace/installations/current"));
        QCOMPARE(detailed.first().at(1).toMap().value("status").toInt(), 0);
        QVERIFY(detailed.first().at(1).toMap().value("code").toString() != QStringLiteral("timed_out"));
    }

    // ---- the install's own notice ----

    // The old signal is told at the same places, as often as before the install had its own.
    void the_old_signal_is_told_as_often_as_before() {
        StoreWorld world;
        QVERIFY(world.started);
        ApiClient client;
        signInTheOwner(client, world.server.baseUrl());
        QSignalSpy told(&client, &ApiClient::marketplaceInstallationChanged);
        QVERIFY(findTheCard(client));
        QVERIFY(startTheInstall(client));
        client.approveMarketplaceInstallation(false);
        QVERIFY(installSettlesAt(client, QStringLiteral("awaiting_setup")));
        client.submitMarketplaceInstallationSetup({{QStringLiteral("api_key"), QStringLiteral("first-value")}});
        QVERIFY(installSettlesAt(client, QStringLiteral("awaiting_commit")));
        client.activateMarketplaceInstallation();
        QVERIFY(installSettlesAt(client, QStringLiteral("activated")));
        client.pollMarketplaceInstallation();
        QVERIFY(installSettles(client));
        QCOMPARE(told.count(), 22);
    }

    void the_install_view_is_not_told_by_the_search() {
        StoreWorld world;
        QVERIFY(world.started);
        ApiClient client;
        signInTheOwner(client, world.server.baseUrl());
        QSignalSpy old(&client, &ApiClient::marketplaceInstallationChanged);
        QSignalSpy view(&client, &ApiClient::marketplaceInstallationViewChanged);
        client.startMarketplaceSearch(QStringLiteral("example"), {QStringLiteral("movies")});
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceSearchLoading() && !client.marketplaceSearchResults().isEmpty(), 5000);
        client.pollMarketplaceSearch();
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceSearchLoading(), 5000);
        client.pollMarketplaceSearch();
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceSearchLoading(), 5000);
        QCOMPARE(world.server.countPath(QByteArray("/api/v1/marketplace/search/") + kMarketplaceQueryId.toUtf8()), 3);
        QVERIFY(old.count() >= 4);
        QCOMPARE(view.count(), 0);
    }

    void a_status_read_tells_the_view_at_sending_and_at_its_answer() {
        StoreWorld world;
        QVERIFY(world.started);
        ApiClient client;
        signInTheOwner(client, world.server.baseUrl());
        client.fetchCurrentMarketplaceInstallation();
        QVERIFY(installSettles(client));
        QStringList order;
        QObject::connect(&client, &ApiClient::marketplaceInstallationChanged, &client, [&order]() { order.append("changed"); });
        QObject::connect(&client, &ApiClient::marketplaceInstallationViewChanged, &client, [&order]() { order.append("view"); });
        client.pollMarketplaceInstallation();
        QVERIFY(installSettles(client));
        QCOMPARE(order, (QStringList{"changed", "view", "changed", "view"}));
    }

    void a_targets_read_tells_the_view_only_through_its_busy_flag() {
        StoreWorld world;
        QVERIFY(world.started);
        ApiClient client;
        signInTheOwner(client, world.server.baseUrl());
        client.startMarketplaceSearch(QStringLiteral("example"), {QStringLiteral("movies")});
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceSearchLoading() && !client.marketplaceSearchResults().isEmpty(), 5000);
        QSignalSpy view(&client, &ApiClient::marketplaceInstallationViewChanged);
        client.fetchMarketplaceInstallTargets(marketplaceCard().value("extension_id").toString());
        QVERIFY(installSettles(client));
        QVERIFY(!client.marketplaceInstallTargets().isEmpty());
        QCOMPARE(view.count(), 2);
    }

    void an_unchanged_view_is_not_told_again() {
        StoreWorld world;
        QVERIFY(world.started);
        ApiClient client;
        signInTheOwner(client, world.server.baseUrl());
        QSignalSpy old(&client, &ApiClient::marketplaceInstallationChanged);
        QSignalSpy view(&client, &ApiClient::marketplaceInstallationViewChanged);
        client.approveMarketplaceInstallation(false);
        client.approveMarketplaceInstallation(false);
        QCOMPARE(client.marketplaceInstallationNotice(), QStringLiteral("Poll the original permission review before approving."));
        QCOMPARE(old.count(), 2);
        QCOMPARE(view.count(), 1);
    }

    void the_developers_file_running_out_tells_the_view() {
        FakeHttpServer server;
        QVERIFY(server.start());
        const QJsonObject publication = marketplacePublication();
        QVERIFY(!publication.isEmpty());
        server.setHandler([&publication](const HttpRequest &) -> HttpResponse {
            return {200, jsonBody(marketplacePublicationPreview(publication, 1)), 0};
        });
        ApiClient client;
        signInTheOwner(client, server.baseUrl());
        client.previewMarketplaceDirectReference(QString::fromUtf8(QJsonDocument(publication).toJson(QJsonDocument::Compact)));
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceDirectReferenceLoading(), 5000);
        QVERIFY(!client.marketplaceDirectReference().isEmpty());
        QSignalSpy view(&client, &ApiClient::marketplaceInstallationViewChanged);
        QTRY_VERIFY_WITH_TIMEOUT(client.marketplaceDirectReference().isEmpty(), 5000);
        QTest::qWait(1200);
        QCOMPARE(view.count(), 1);
    }

    // ---- a set-up sent again: the same values keep their request number, other values get a new one ----

    void a_set_up_sent_again_with_other_values_goes_under_a_new_number() {
        StoreWorld world;
        QVERIFY(world.started);
        world.setUpRejected = true;
        ApiClient client;
        QVERIFY(walkToTheSetUp(client, world));
        const int before = world.actions.size();
        client.submitMarketplaceInstallationSetup({{QStringLiteral("api_key"), QStringLiteral("first-value")}});
        QVERIFY(installSettles(client));
        QCOMPARE(client.marketplaceInstallation().value("latest_action").toMap().value("status").toString(), QStringLiteral("rejected"));
        client.submitMarketplaceInstallationSetup({{QStringLiteral("api_key"), QStringLiteral("corrected-value")}});
        QVERIFY(installSettles(client));
        QCOMPARE(world.actions.size(), before + 2);
        QVERIFY(mutationOf(world.actions.at(before)) != mutationOf(world.actions.at(before + 1)));
        QVERIFY(!client.marketplaceInstallationNotice().contains(QStringLiteral("acknowledgement")));
        QCOMPARE(client.marketplaceInstallation().value("latest_action").toMap().value("request_id").toString(),
                 mutationOf(world.actions.at(before + 1)));
    }

    void the_same_set_up_values_after_a_refused_one_keep_their_number() {
        StoreWorld world;
        QVERIFY(world.started);
        world.setUpRejected = true;
        ApiClient client;
        QVERIFY(walkToTheSetUp(client, world));
        const int before = world.actions.size();
        client.submitMarketplaceInstallationSetup({{QStringLiteral("api_key"), QStringLiteral("first-value")}});
        QVERIFY(installSettles(client));
        client.submitMarketplaceInstallationSetup({{QStringLiteral("api_key"), QStringLiteral("first-value")}});
        QVERIFY(installSettles(client));
        QCOMPARE(world.actions.size(), before + 2);
        QCOMPARE(mutationOf(world.actions.at(before + 1)), mutationOf(world.actions.at(before)));
    }

    void the_very_same_set_up_values_keep_their_number() {
        StoreWorld world;
        QVERIFY(world.started);
        ApiClient client;
        QVERIFY(walkToTheSetUp(client, world));
        const int before = world.actions.size();
        world.actionCode = 503;
        client.submitMarketplaceInstallationSetup({{QStringLiteral("api_key"), QStringLiteral("first-value")}});
        QVERIFY(installSettles(client));
        QVERIFY(client.marketplaceInstallationNotice().startsWith(QStringLiteral("Action was not confirmed.")));
        world.actionCode = 200;
        client.pollMarketplaceInstallation();
        QVERIFY(installSettlesAt(client, QStringLiteral("awaiting_setup")));
        client.submitMarketplaceInstallationSetup({{QStringLiteral("api_key"), QStringLiteral("first-value")}});
        QVERIFY(installSettlesAt(client, QStringLiteral("awaiting_commit")));
        QCOMPARE(world.actions.size(), before + 2);
        QCOMPARE(mutationOf(world.actions.at(before + 1)), mutationOf(world.actions.at(before)));
    }

    void other_set_up_values_after_a_lost_answer_go_under_a_new_number() {
        StoreWorld world;
        QVERIFY(world.started);
        ApiClient client;
        QVERIFY(walkToTheSetUp(client, world));
        const int before = world.actions.size();
        world.actionCode = 503;
        client.submitMarketplaceInstallationSetup({{QStringLiteral("api_key"), QStringLiteral("first-value")}});
        QVERIFY(installSettles(client));
        world.actionCode = 200;
        client.pollMarketplaceInstallation();
        QVERIFY(installSettlesAt(client, QStringLiteral("awaiting_setup")));
        client.submitMarketplaceInstallationSetup({{QStringLiteral("api_key"), QStringLiteral("corrected-value")}});
        QVERIFY(installSettlesAt(client, QStringLiteral("awaiting_commit")));
        QCOMPARE(world.actions.size(), before + 2);
        QVERIFY(mutationOf(world.actions.at(before + 1)) != mutationOf(world.actions.at(before)));
    }

    void values_sent_back_after_other_values_go_under_a_newer_number() {
        StoreWorld world;
        QVERIFY(world.started);
        world.setUpRejected = true;
        ApiClient client;
        QVERIFY(walkToTheSetUp(client, world));
        const int before = world.actions.size();
        for (const QString &value : {QStringLiteral("value-a"), QStringLiteral("value-b"), QStringLiteral("value-a")}) {
            client.submitMarketplaceInstallationSetup({{QStringLiteral("api_key"), value}});
            QVERIFY(installSettles(client));
        }
        QCOMPARE(world.actions.size(), before + 3);
        const QString first = mutationOf(world.actions.at(before));
        const QString second = mutationOf(world.actions.at(before + 1));
        const QString third = mutationOf(world.actions.at(before + 2));
        QVERIFY(first != second);
        QVERIFY(second != third);
        QVERIFY(first != third);
    }

    void a_set_up_value_is_never_written_to_the_log_or_a_property() {
        const QString secret = QStringLiteral("set-up-value-never-kept-7Q2");
        LogCapture log;
        StoreWorld world;
        QVERIFY(world.started);
        world.setUpRejected = true;
        ApiClient client;
        QVERIFY(walkToTheSetUp(client, world));
        client.submitMarketplaceInstallationSetup({{QStringLiteral("api_key"), secret}});
        QVERIFY(installSettles(client));
        client.submitMarketplaceInstallationSetup({{QStringLiteral("api_key"), secret}});
        QVERIFY(installSettles(client));
        QCOMPARE(world.actions.last().value("credentials").toArray().first().toObject().value("value").toString(), secret);
        QVERIFY(log.count() > 0);
        QVERIFY(!log.contains(secret));
        QVERIFY(!QJsonDocument(QJsonObject::fromVariantMap(client.marketplaceInstallation())).toJson().contains(secret.toUtf8()));
        QVERIFY(!QJsonDocument(QJsonObject::fromVariantMap(client.marketplaceInstallationLastGood())).toJson().contains(secret.toUtf8()));
        const QMetaObject *meta = client.metaObject();
        for (int index = meta->propertyOffset(); index < meta->propertyCount(); ++index) {
            const QMetaProperty property = meta->property(index);
            const QByteArray text = QJsonDocument(QJsonArray{QJsonValue::fromVariant(property.read(&client))}).toJson();
            QVERIFY2(!text.contains(secret.toUtf8()), property.name());
        }
    }

    void other_decisions_keep_their_first_number_and_refuse_changed_input() {
        StoreWorld world;
        QVERIFY(world.started);
        ApiClient client;
        signInTheOwner(client, world.server.baseUrl());
        QVERIFY(findTheCard(client));
        QVERIFY(startTheInstall(client));
        world.actionCode = 503;
        client.approveMarketplaceInstallation(false);
        QVERIFY(installSettles(client));
        world.actionCode = 200;
        client.pollMarketplaceInstallation();
        QVERIFY(installSettlesAt(client, QStringLiteral("awaiting_approval")));
        client.approveMarketplaceInstallation(true);
        QCOMPARE(client.marketplaceInstallationNotice(), QStringLiteral("Retry the original decision or cancel before changing its input."));
        QCOMPARE(world.actions.size(), 1);
        client.approveMarketplaceInstallation(false);
        QVERIFY(installSettlesAt(client, QStringLiteral("awaiting_setup")));
        QCOMPARE(world.actions.size(), 2);
        QCOMPARE(mutationOf(world.actions.at(1)), mutationOf(world.actions.at(0)));
        const QString cancellation = QStringLiteral("a0000000-0000-4000-8000-00000000000a");
        world.operation.insert("cancellation_request_id", cancellation);
        client.pollMarketplaceInstallation();
        QVERIFY(installSettles(client));
        client.cancelMarketplaceInstallation();
        QVERIFY(installSettlesAt(client, QStringLiteral("cancelled")));
        QCOMPARE(mutationOf(world.actions.last()), cancellation);
    }

    // ---- the last good view of an install, kept when a check fails ----

    void a_failed_check_keeps_the_last_good_view_with_its_time() {
        StoreWorld world;
        QVERIFY(world.started);
        ApiClient client;
        signInTheOwner(client, world.server.baseUrl());
        const qint64 before = QDateTime::currentMSecsSinceEpoch();
        client.fetchCurrentMarketplaceInstallation();
        QVERIFY(installSettles(client));
        const qint64 after = QDateTime::currentMSecsSinceEpoch();
        const QVariantMap first = client.marketplaceInstallation();
        QVERIFY(!first.isEmpty());
        QCOMPARE(client.marketplaceInstallationLastGood(), first);
        const qint64 at = client.marketplaceInstallationLastGoodAt();
        QVERIFY(at >= before && at <= after);
        world.statusCode = 500;
        client.pollMarketplaceInstallation();
        QVERIFY(installSettles(client));
        QVERIFY(client.marketplaceInstallation().isEmpty());
        QVERIFY(!client.marketplaceInstallationNotice().isEmpty());
        QCOMPARE(client.marketplaceInstallationLastGood(), first);
        QCOMPARE(client.marketplaceInstallationLastGoodAt(), at);
    }

    void an_unreadable_check_keeps_the_last_good_view() {
        StoreWorld world;
        QVERIFY(world.started);
        ApiClient client;
        signInTheOwner(client, world.server.baseUrl());
        client.fetchCurrentMarketplaceInstallation();
        QVERIFY(installSettles(client));
        const QVariantMap first = client.marketplaceInstallation();
        const qint64 at = client.marketplaceInstallationLastGoodAt();
        QVERIFY(at > 0);
        world.statusExtraField = true;
        client.pollMarketplaceInstallation();
        QVERIFY(installSettles(client));
        QVERIFY(client.marketplaceInstallation().isEmpty());
        QCOMPARE(client.marketplaceInstallationNotice(), QStringLiteral("Installation status was not supported. Retry the original operation."));
        QCOMPARE(client.marketplaceInstallationLastGood(), first);
        QCOMPARE(client.marketplaceInstallationLastGoodAt(), at);
    }

    void a_check_after_a_failure_brings_its_own_view() {
        StoreWorld world;
        QVERIFY(world.started);
        ApiClient client;
        signInTheOwner(client, world.server.baseUrl());
        world.statusCode = 500;
        client.fetchCurrentMarketplaceInstallation();
        QVERIFY(installSettles(client));
        QVERIFY(client.marketplaceInstallationLastGood().isEmpty());
        QCOMPARE(client.marketplaceInstallationLastGoodAt(), qint64(0));
        world.statusCode = 200;
        const qint64 before = QDateTime::currentMSecsSinceEpoch();
        client.fetchCurrentMarketplaceInstallation();
        QVERIFY(installSettles(client));
        const qint64 after = QDateTime::currentMSecsSinceEpoch();
        QVERIFY(!client.marketplaceInstallation().isEmpty());
        QCOMPARE(client.marketplaceInstallationLastGood(), client.marketplaceInstallation());
        QVERIFY(client.marketplaceInstallationLastGoodAt() >= before && client.marketplaceInstallationLastGoodAt() <= after);
    }

    void a_check_that_finds_no_install_empties_the_last_good_view() {
        StoreWorld world;
        QVERIFY(world.started);
        ApiClient client;
        signInTheOwner(client, world.server.baseUrl());
        client.fetchCurrentMarketplaceInstallation();
        QVERIFY(installSettles(client));
        QVERIFY(!client.marketplaceInstallationLastGood().isEmpty());
        world.holdsAnInstall = false;
        client.fetchCurrentMarketplaceInstallation();
        QVERIFY(installSettles(client));
        QVERIFY(client.marketplaceInstallation().isEmpty());
        QVERIFY(client.marketplaceInstallationLastGood().isEmpty());
        QCOMPARE(client.marketplaceInstallationLastGoodAt(), qint64(0));
    }

    void a_new_start_empties_the_last_good_view() {
        StoreWorld world;
        QVERIFY(world.started);
        marketplacePhase(world.operation, QStringLiteral("activated"), QJsonArray{});
        ApiClient client;
        signInTheOwner(client, world.server.baseUrl());
        QVERIFY(findTheCard(client));
        client.fetchCurrentMarketplaceInstallation();
        QVERIFY(installSettles(client));
        QVERIFY(!client.marketplaceInstallationLastGood().isEmpty());
        client.startMarketplaceInstallation(marketplaceCard().value("extension_id").toString(),
                                            marketplaceCard().value("release_id").toString(),
                                            QStringLiteral("Exact target"));
        QVERIFY(client.marketplaceInstallationLoading());
        QVERIFY(client.marketplaceInstallationLastGood().isEmpty());
        QCOMPARE(client.marketplaceInstallationLastGoodAt(), qint64(0));
        QVERIFY(installSettlesAt(client, QStringLiteral("awaiting_approval")));
        QCOMPARE(client.marketplaceInstallationLastGood(), client.marketplaceInstallation());
    }

    void a_session_change_of_the_same_person_keeps_the_last_good_view() {
        StoreWorld world;
        QVERIFY(world.started);
        ApiClient client;
        signInTheOwner(client, world.server.baseUrl());
        client.fetchCurrentMarketplaceInstallation();
        QVERIFY(installSettles(client));
        const QVariantMap first = client.marketplaceInstallationLastGood();
        const qint64 at = client.marketplaceInstallationLastGoodAt();
        QVERIFY(!first.isEmpty());
        QVariantMap state = marketplaceOwnerSession().toVariantMap();
        state.insert("capability_revision", 2);
        state.insert("session_id", "10000000-0000-4000-8000-0000000000aa");
        client.setSessionState(state);
        QVERIFY(client.marketplaceInstallation().isEmpty());
        QCOMPARE(client.marketplaceInstallationLastGood(), first);
        QCOMPARE(client.marketplaceInstallationLastGoodAt(), at);
    }

    void a_session_change_to_another_profile_empties_the_last_good_view() {
        StoreWorld world;
        QVERIFY(world.started);
        ApiClient client;
        signInTheOwner(client, world.server.baseUrl());
        client.fetchCurrentMarketplaceInstallation();
        QVERIFY(installSettles(client));
        QVERIFY(!client.marketplaceInstallationLastGood().isEmpty());
        QVariantMap state = marketplaceOwnerSession().toVariantMap();
        state.insert("active_profile_id", kSecondProfileId);
        client.setSessionState(state);
        QVERIFY(client.marketplaceInstallationLastGood().isEmpty());
        QCOMPARE(client.marketplaceInstallationLastGoodAt(), qint64(0));
    }

    // ---- the app's own check told from a follow-up ----

    void a_read_a_page_asks_for_is_polling() {
        StoreWorld world;
        QVERIFY(world.started);
        ApiClient client;
        signInTheOwner(client, world.server.baseUrl());
        QStringList *seen = recordInstallViews(client);
        client.fetchCurrentMarketplaceInstallation();
        QCOMPARE(*seen, QStringList{"LP"});
        QVERIFY(installSettles(client));
        QCOMPARE(*seen, (QStringList{"LP", "--"}));
        seen->clear();
        client.pollMarketplaceInstallation();
        QVERIFY(installSettles(client));
        QCOMPARE(*seen, (QStringList{"LP", "--"}));
    }

    void a_follow_up_read_after_a_decision_is_not_polling() {
        StoreWorld world;
        QVERIFY(world.started);
        ApiClient client;
        signInTheOwner(client, world.server.baseUrl());
        QVERIFY(findTheCard(client));
        QVERIFY(startTheInstall(client));
        QStringList *seen = recordInstallViews(client);
        client.approveMarketplaceInstallation(false);
        QVERIFY(installSettlesAt(client, QStringLiteral("awaiting_setup")));
        QCOMPARE(world.server.countPath(kInstallPath), 2);
        QCOMPARE(*seen, (QStringList{"L-", "--", "L-", "--"}));
    }

    void a_follow_up_read_after_a_start_is_not_polling() {
        StoreWorld world;
        QVERIFY(world.started);
        ApiClient client;
        signInTheOwner(client, world.server.baseUrl());
        QVERIFY(findTheCard(client));
        QStringList *seen = recordInstallViews(client);
        QVERIFY(startTheInstall(client));
        QCOMPARE(world.server.countPath(kInstallPath), 1);
        QCOMPARE(*seen, (QStringList{"L-", "--", "L-", "--"}));
    }

    void polling_goes_down_before_the_failure_signals() {
        StoreWorld world;
        QVERIFY(world.started);
        ApiClient client;
        signInTheOwner(client, world.server.baseUrl());
        client.fetchCurrentMarketplaceInstallation();
        QVERIFY(installSettles(client));
        QStringList *seen = recordInstallViews(client);
        QStringList atFailure;
        QObject::connect(&client, &ApiClient::requestFailedDetailed, &client, [&client, &atFailure]() {
            atFailure.append(QString(client.marketplaceInstallationLoading() ? "L" : "-")
                             + QString(client.marketplaceInstallationPolling() ? "P" : "-"));
        });
        world.statusCode = 500;
        client.pollMarketplaceInstallation();
        QVERIFY(installSettles(client));
        QCOMPARE(*seen, (QStringList{"LP", "--"}));
        QCOMPARE(atFailure, QStringList{"--"});
        // An answer that cannot be read is no failure of the request: the view tells it, with
        // the flag already down.
        seen->clear();
        atFailure.clear();
        world.statusCode = 200;
        world.statusExtraField = true;
        client.pollMarketplaceInstallation();
        QVERIFY(installSettles(client));
        QCOMPARE(*seen, (QStringList{"LP", "--"}));
        QVERIFY(!client.marketplaceInstallationNotice().isEmpty());
        QCOMPARE(atFailure, QStringList{});
    }

    void a_read_that_returns_at_once_leaves_polling_as_it_was() {
        StoreWorld world;
        QVERIFY(world.started);
        ApiClient client;
        signInTheOwner(client, world.server.baseUrl());
        client.fetchCurrentMarketplaceInstallation();
        QVERIFY(installSettles(client));
        world.statusDelay = 300;
        client.pollMarketplaceInstallation();
        QVERIFY(client.marketplaceInstallationPolling());
        QSignalSpy old(&client, &ApiClient::marketplaceInstallationChanged);
        QSignalSpy view(&client, &ApiClient::marketplaceInstallationViewChanged);
        client.fetchCurrentMarketplaceInstallation();
        client.pollMarketplaceInstallation();
        QCOMPARE(old.count(), 0);
        QCOMPARE(view.count(), 0);
        QVERIFY(client.marketplaceInstallationPolling());
        QVERIFY(installSettles(client));
        QVERIFY(!client.marketplaceInstallationPolling());
    }

    void a_press_during_a_check_is_dropped_by_the_client_as_today() {
        StoreWorld world;
        QVERIFY(world.started);
        ApiClient client;
        signInTheOwner(client, world.server.baseUrl());
        QVERIFY(findTheCard(client));
        QVERIFY(startTheInstall(client));
        world.statusDelay = 300;
        client.pollMarketplaceInstallation();
        QVERIFY(client.marketplaceInstallationPolling());
        QSignalSpy finished(&client, &ApiClient::requestFinished);
        QSignalSpy failed(&client, &ApiClient::requestFailed);
        const quint64 ticket = client.beginRequestTicket();
        client.approveMarketplaceInstallation(false);
        client.endRequestTicket(ticket);
        QVERIFY(client.marketplaceInstallationPolling());
        QTRY_COMPARE_WITH_TIMEOUT(finished.count(), 1, 5000);
        const QVariantMap result = finished.first().at(2).toMap();
        QCOMPARE(result.value("notSent").toBool(), true);
        QCOMPARE(result.value("requests").toInt(), 0);
        QCOMPARE(failed.count(), 0);
        QVERIFY(installSettles(client));
        QVERIFY(world.actions.isEmpty());
    }

    // ---- the store's slots emptied inside the window that turns requests away ----

    void the_store_slots_are_emptied_inside_the_window_at_a_sign_out() {
        checkTheStoreSlotsEmptiedBy([](ApiClient &client, StoreWorld &, FakeHttpServer &) {
            QSignalSpy done(&client, &ApiClient::logoutCompleted);
            client.logout();
            QTRY_COMPARE_WITH_TIMEOUT(done.count(), 1, 5000);
        }, QStringLiteral("Signed out."), true, 0);
    }

    void the_store_slots_are_emptied_inside_the_window_at_a_sign_out_that_tells_the_server() {
        checkTheStoreSlotsEmptiedBy([](ApiClient &client, StoreWorld &, FakeHttpServer &) {
            QSignalSpy told(&client, &ApiClient::serverToldOfSignOut);
            client.signOutTellingServer(5000);
            QTRY_COMPARE_WITH_TIMEOUT(told.count(), 1, 5000);
        }, QStringLiteral("Signed out."), true, 0);
    }

    void the_store_slots_are_emptied_inside_the_window_at_a_change_of_server() {
        checkTheStoreSlotsEmptiedBy([](ApiClient &client, StoreWorld &, FakeHttpServer &elsewhere) {
            client.setBaseUrl(elsewhere.baseUrl());
        }, QStringLiteral("Server changed."), true, 0);
    }

    void the_store_slots_are_emptied_inside_the_window_when_the_sign_in_is_forgotten() {
        // With the sign-in already gone a poll of the settings is not even asked for.
        checkTheStoreSlotsEmptiedBy([](ApiClient &client, StoreWorld &, FakeHttpServer &) {
            client.setAuthToken(QString());
        }, QStringLiteral("Signed out."), false, 0);
    }

    void the_store_slots_are_emptied_inside_the_window_at_a_change_of_profile() {
        checkTheStoreSlotsEmptiedBy([](ApiClient &client, StoreWorld &, FakeHttpServer &) {
            QSignalSpy selected(&client, &ApiClient::profileSelected);
            client.selectProfile(kSecondProfileId, QString());
            QTRY_COMPARE_WITH_TIMEOUT(selected.count(), 1, 5000);
        }, QStringLiteral("Profile changed."), true, 0);
    }

    void the_store_slots_are_emptied_inside_the_window_when_the_sign_in_runs_out() {
        checkTheStoreSlotsEmptiedBy([](ApiClient &client, StoreWorld &world, FakeHttpServer &) {
            QSignalSpy expired(&client, &ApiClient::authExpired);
            world.libraryRefused = true;
            client.fetchLibrary();
            QTRY_COMPARE_WITH_TIMEOUT(expired.count(), 1, 5000);
        }, QStringLiteral("Signed out."), true, 1);
    }

    void every_store_slot_is_empty_before_the_first_store_signal() {
        StoreWorld world;
        QVERIFY(world.started);
        ApiClient client;
        signInTheOwner(client, world.server.baseUrl());
        QVERIFY(fillEveryStoreSlot(client, world));
        int heard = 0;
        bool empty = true;
        for (const auto signal : {&ApiClient::marketplaceSettingsChanged, &ApiClient::marketplaceSettingsLoadingChanged,
                                  &ApiClient::marketplaceConnectionChanged, &ApiClient::marketplaceSearchChanged,
                                  &ApiClient::marketplaceSearchResultsChanged, &ApiClient::marketplaceInstallationChanged,
                                  &ApiClient::marketplaceInstallationViewChanged}) {
            QObject::connect(&client, signal, &client, [&client, &heard, &empty]() {
                ++heard;
                empty = empty && everyStoreSlotIsEmpty(client);
            });
        }
        QSignalSpy done(&client, &ApiClient::logoutCompleted);
        client.logout();
        QTRY_COMPARE_WITH_TIMEOUT(done.count(), 1, 5000);
        QVERIFY(heard > 0);
        QVERIFY(empty);
        QVERIFY(everyStoreSlotIsEmpty(client));
    }

    void each_store_signal_is_told_at_most_once_and_only_when_held() {
        StoreWorld world;
        QVERIFY(world.started);
        ApiClient client;
        signInTheOwner(client, world.server.baseUrl());
        client.fetchMarketplaceSettings();
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceSettingsLoading() && !client.marketplaceSettings().isEmpty(), 5000);
        const QStringList *told = recordStoreSignals(client);
        QSignalSpy done(&client, &ApiClient::logoutCompleted);
        client.logout();
        QTRY_COMPARE_WITH_TIMEOUT(done.count(), 1, 5000);
        QCOMPARE(storeSignalsIn(*told), QStringList{"marketplaceSettingsChanged"});
    }

    void empty_store_slots_tell_nothing_at_a_sign_out() {
        StoreWorld world;
        QVERIFY(world.started);
        ApiClient client;
        signInTheOwner(client, world.server.baseUrl());
        const QStringList *told = recordStoreSignals(client);
        QSignalSpy done(&client, &ApiClient::logoutCompleted);
        client.logout();
        QTRY_COMPARE_WITH_TIMEOUT(done.count(), 1, 5000);
        QCOMPARE(storeSignalsIn(*told), QStringList{});
    }

    void the_store_is_emptied_before_the_add_on_slots_and_before_the_sign_in_goes() {
        StoreWorld world;
        QVERIFY(world.started);
        ApiClient client;
        signInTheOwner(client, world.server.baseUrl());
        QVERIFY(fillEveryAddOnSlot(client));
        QVERIFY(fillEveryStoreSlot(client, world));
        const QStringList *told = recordStoreSignals(client);
        QSignalSpy done(&client, &ApiClient::logoutCompleted);
        client.logout();
        QTRY_COMPARE_WITH_TIMEOUT(done.count(), 1, 5000);
        qsizetype lastStore = -1;
        qsizetype firstAddOn = -1;
        for (qsizetype index = 0; index < told->size(); ++index) {
            if (kStoreSignals.contains(told->at(index))) {
                lastStore = index;
            } else if (kAddOnSlotSignals.contains(told->at(index)) && firstAddOn < 0) {
                firstAddOn = index;
            }
        }
        const qsizetype tokenAt = told->indexOf(QStringLiteral("authTokenChanged"));
        QVERIFY(lastStore >= 0);
        QVERIFY(firstAddOn >= 0);
        QVERIFY(tokenAt >= 0);
        QVERIFY(lastStore < firstAddOn);
        QVERIFY(firstAddOn < tokenAt);
    }

    void a_session_change_empties_the_store_and_turns_nothing_away() {
        StoreWorld world;
        QVERIFY(world.started);
        ApiClient client;
        signInTheOwner(client, world.server.baseUrl());
        client.fetchMarketplaceSettings();
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceSettingsLoading() && !client.marketplaceSettings().isEmpty(), 5000);
        bool asked = false;
        QObject::connect(&client, &ApiClient::marketplaceSettingsChanged, &client, [&client, &asked]() {
            if (!asked) {
                asked = true;
                client.pollMarketplaceSettings();
            }
        });
        QSignalSpy failed(&client, &ApiClient::requestFailed);
        const int before = world.server.countPath(kStoreSettingsPath);
        QVariantMap state = marketplaceOwnerSession().toVariantMap();
        state.insert("capability_revision", 2);
        client.setSessionState(state);
        QVERIFY(asked);
        QTRY_COMPARE_WITH_TIMEOUT(world.server.countPath(kStoreSettingsPath), before + 1, 5000);
        QTRY_VERIFY_WITH_TIMEOUT(!client.marketplaceSettings().isEmpty(), 5000);
        QCOMPARE(failed.count(), 0);
    }

    void polling_goes_down_in_the_emptying() {
        StoreWorld world;
        QVERIFY(world.started);
        ApiClient client;
        signInTheOwner(client, world.server.baseUrl());
        QVERIFY(fillEveryStoreSlot(client, world));
        QStringList atFirst;
        QObject::connect(&client, &ApiClient::marketplaceInstallationChanged, &client, [&client, &atFirst]() {
            if (atFirst.isEmpty()) {
                atFirst.append(QString(client.marketplaceInstallationLoading() ? "L" : "-")
                               + QString(client.marketplaceInstallationPolling() ? "P" : "-"));
            }
        });
        QSignalSpy done(&client, &ApiClient::logoutCompleted);
        client.logout();
        QCOMPARE(atFirst, QStringList{"--"});
        QTRY_COMPARE_WITH_TIMEOUT(done.count(), 1, 5000);
        QTest::qWait(600);
        QVERIFY(!client.marketplaceInstallationPolling());
        QVERIFY(client.marketplaceInstallation().isEmpty());
        QVERIFY(client.marketplaceInstallationLastGood().isEmpty());
    }

    // ---- a read asked inside the emptying ----

    void a_read_asked_at_every_install_signal_in_the_emptying_ends() {
        StoreWorld world;
        QVERIFY(world.started);
        ApiClient client;
        signInTheOwner(client, world.server.baseUrl());
        QVERIFY(fillEveryStoreSlot(client, world));
        int asked = 0;
        // The cap keeps a run that loops from overflowing the stack.
        QObject::connect(&client, &ApiClient::marketplaceInstallationChanged, &client, [&client, &asked]() {
            if (++asked < 50) {
                client.fetchCurrentMarketplaceInstallation();
            }
        });
        const int before = world.server.countPath(kCurrentInstallPath);
        QSignalSpy done(&client, &ApiClient::logoutCompleted);
        client.logout();
        QTRY_COMPARE_WITH_TIMEOUT(done.count(), 1, 5000);
        QVERIFY2(asked < 5, qPrintable(QStringLiteral("asked %1 times").arg(asked)));
        QTest::qWait(600);
        QCOMPARE(world.server.countPath(kCurrentInstallPath), before);
        QVERIFY(everyStoreSlotIsEmpty(client));
    }

    // ---- a check that finds no install forgets the set-up ----

    void a_check_that_finds_no_install_forgets_the_set_up() {
        StoreWorld world;
        QVERIFY(world.started);
        ApiClient client;
        QVERIFY(walkToTheSetUp(client, world));
        world.actionCode = 503;
        client.submitMarketplaceInstallationSetup({{QStringLiteral("api_key"), QStringLiteral("first-value")}});
        QVERIFY(installSettles(client));
        QVERIFY(client.marketplaceInstallationHasOriginalAction());
        world.actionCode = 200;
        world.holdsAnInstall = false;
        client.fetchCurrentMarketplaceInstallation();
        QVERIFY(installSettles(client));
        QVERIFY(client.marketplaceInstallation().isEmpty());
        QVERIFY(!client.marketplaceInstallationHasOriginalAction());
        // Found again: the same values go out under a new number, as a set-up never sent.
        world.holdsAnInstall = true;
        client.fetchCurrentMarketplaceInstallation();
        QVERIFY(installSettlesAt(client, QStringLiteral("awaiting_setup")));
        const int before = world.actions.size();
        client.submitMarketplaceInstallationSetup({{QStringLiteral("api_key"), QStringLiteral("first-value")}});
        QVERIFY(installSettles(client));
        QCOMPARE(world.actions.size(), before + 1);
        QVERIFY(mutationOf(world.actions.at(before)) != mutationOf(world.actions.at(before - 1)));
    }

    // ---- the last good view and the app's own check, on the other roads ----

    void a_failed_targets_read_keeps_the_last_good_view() {
        StoreWorld world;
        QVERIFY(world.started);
        ApiClient client;
        signInTheOwner(client, world.server.baseUrl());
        QVERIFY(findTheCard(client));
        client.fetchCurrentMarketplaceInstallation();
        QVERIFY(installSettles(client));
        const QVariantMap first = client.marketplaceInstallationLastGood();
        const qint64 at = client.marketplaceInstallationLastGoodAt();
        QVERIFY(!first.isEmpty());
        world.targetsCode = 500;
        client.fetchMarketplaceInstallTargets(marketplaceCard().value("extension_id").toString());
        QVERIFY(installSettles(client));
        QCOMPARE(client.marketplaceInstallationNotice(),
                 QStringLiteral("Target checks were not confirmed. No installation was requested."));
        QCOMPARE(client.marketplaceInstallationLastGood(), first);
        QCOMPARE(client.marketplaceInstallationLastGoodAt(), at);
    }

    void an_unreadable_receipt_keeps_the_last_good_view() {
        StoreWorld world;
        QVERIFY(world.started);
        ApiClient client;
        signInTheOwner(client, world.server.baseUrl());
        QVERIFY(findTheCard(client));
        QVERIFY(startTheInstall(client));
        const QVariantMap first = client.marketplaceInstallationLastGood();
        const qint64 at = client.marketplaceInstallationLastGoodAt();
        QVERIFY(!first.isEmpty());
        world.receiptBroken = true;
        client.approveMarketplaceInstallation(false);
        QVERIFY(installSettles(client));
        QCOMPARE(client.marketplaceInstallationNotice(),
                 QStringLiteral("Action acknowledgement was not supported. Check the original operation before retrying."));
        QCOMPARE(client.marketplaceInstallationLastGood(), first);
        QCOMPARE(client.marketplaceInstallationLastGoodAt(), at);
    }

    void a_check_cut_at_the_limit_lowers_polling() {
        StoreWorld world;
        QVERIFY(world.started);
        ApiClient client;
        signInTheOwner(client, world.server.baseUrl());
        client.fetchCurrentMarketplaceInstallation();
        QVERIFY(installSettles(client));
        client.setMarketplaceTimeLimitsForTests(200, 300000);
        world.statusDelay = 1000;
        client.pollMarketplaceInstallation();
        QVERIFY(client.marketplaceInstallationPolling());
        QVERIFY(installSettles(client));
        QVERIFY(!client.marketplaceInstallationPolling());
        QVERIFY(!client.marketplaceInstallationNotice().isEmpty());
    }

    void a_check_refused_during_a_sign_out_lowers_polling() {
        StoreWorld world;
        QVERIFY(world.started);
        ApiClient client;
        signInTheOwner(client, world.server.baseUrl());
        client.fetchCurrentMarketplaceInstallation();
        QVERIFY(installSettles(client));
        QSignalSpy done(&client, &ApiClient::logoutCompleted);
        client.logout();
        QSignalSpy failed(&client, &ApiClient::requestFailed);
        // The sign-out is out and not yet answered: the check is refused at once.
        client.fetchCurrentMarketplaceInstallation();
        QVERIFY(!client.marketplaceInstallationPolling());
        QVERIFY(!client.marketplaceInstallationLoading());
        QCOMPARE(failed.count(), 1);
        QCOMPARE(failed.first().at(0).toString(), QString::fromUtf8(kCurrentInstallPath));
        QCOMPARE(failed.first().at(1).toString(), QStringLiteral("Sign-out is in progress."));
        QTRY_COMPARE_WITH_TIMEOUT(done.count(), 1, 5000);
        QVERIFY(!client.marketplaceInstallationPolling());
    }

    void a_late_check_after_a_same_person_session_change_is_dropped() {
        StoreWorld world;
        QVERIFY(world.started);
        ApiClient client;
        signInTheOwner(client, world.server.baseUrl());
        client.fetchCurrentMarketplaceInstallation();
        QVERIFY(installSettles(client));
        const QVariantMap first = client.marketplaceInstallationLastGood();
        const qint64 at = client.marketplaceInstallationLastGoodAt();
        QVERIFY(!first.isEmpty());
        world.statusDelay = 400;
        // The answer is another view, so a late answer taken would show.
        marketplacePhase(world.operation, QStringLiteral("activated"), QJsonArray{});
        client.pollMarketplaceInstallation();
        QVERIFY(client.marketplaceInstallationPolling());
        QVariantMap state = marketplaceOwnerSession().toVariantMap();
        state.insert("capability_revision", 2);
        client.setSessionState(state);
        QVERIFY(!client.marketplaceInstallationPolling());
        QTest::qWait(600);
        QVERIFY(client.marketplaceInstallation().isEmpty());
        QVERIFY(!client.marketplaceInstallationLoading());
        QVERIFY(!client.marketplaceInstallationPolling());
        QCOMPARE(client.marketplaceInstallationLastGood(), first);
        QCOMPARE(client.marketplaceInstallationLastGoodAt(), at);
    }

    void a_same_person_session_change_with_only_a_last_good_view_tells_nothing() {
        StoreWorld world;
        QVERIFY(world.started);
        ApiClient client;
        signInTheOwner(client, world.server.baseUrl());
        client.fetchCurrentMarketplaceInstallation();
        QVERIFY(installSettles(client));
        QVariantMap state = marketplaceOwnerSession().toVariantMap();
        state.insert("capability_revision", 2);
        client.setSessionState(state);
        QVERIFY(client.marketplaceInstallation().isEmpty());
        QVERIFY(!client.marketplaceInstallationLastGood().isEmpty());
        QSignalSpy old(&client, &ApiClient::marketplaceInstallationChanged);
        QSignalSpy view(&client, &ApiClient::marketplaceInstallationViewChanged);
        state.insert("capability_revision", 3);
        client.setSessionState(state);
        QCOMPARE(old.count(), 0);
        QCOMPARE(view.count(), 0);
        QVERIFY(!client.marketplaceInstallationLastGood().isEmpty());
    }

    void a_change_of_home_with_the_same_profile_empties_the_last_good_view() {
        StoreWorld world;
        QVERIFY(world.started);
        ApiClient client;
        signInTheOwner(client, world.server.baseUrl());
        client.fetchCurrentMarketplaceInstallation();
        QVERIFY(installSettles(client));
        QVERIFY(!client.marketplaceInstallationLastGood().isEmpty());
        QVariantMap state = marketplaceOwnerSession().toVariantMap();
        QVERIFY(state.value("home_id").toString() != QStringLiteral("60000000-0000-4000-8000-0000000000ff"));
        state.insert("home_id", QStringLiteral("60000000-0000-4000-8000-0000000000ff"));
        client.setSessionState(state);
        QVERIFY(client.marketplaceInstallationLastGood().isEmpty());
        QCOMPARE(client.marketplaceInstallationLastGoodAt(), qint64(0));
    }

    // ---- Live's network settings: a refusal in Live's own form, and emptied with the sign-in ----

    void a_refusal_of_lives_network_settings_says_the_servers_words() {
        FakeHttpServer server;
        QVERIFY(server.start());
        int puts = 0;
        server.setHandler([&puts](const HttpRequest &request) -> HttpResponse {
            if (request.path != "/api/v1/live/admin/egress") {
                return {404, R"({"message":"not found"})", 0};
            }
            if (request.method == "GET") {
                return {404, liveRefusal("LIVE_PROVIDER_NOT_FOUND", "The Live resource was not found.", false), 0};
            }
            ++puts;
            if (puts == 1) {
                return {403, liveRefusal("LIVE_CAPABILITY_REQUIRED",
                                         "Only an authorized home owner may manage Live destination rules.", false), 0};
            }
            return {409, liveRefusal("LIVE_SESSION_CONFLICT",
                                     "The Live egress policy changed. Refresh and retry.", true), 0};
        });
        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        client.setAuthToken(QStringLiteral("live-admin-access"));
        client.setAccessTokenExpiresAt(futureTimestamp());
        QSignalSpy failed(&client, &ApiClient::requestFailed);
        QSignalSpy detailed(&client, &ApiClient::requestFailedDetailed);
        QSignalSpy expired(&client, &ApiClient::authExpired);

        client.fetchLiveEgressStatus();
        QTRY_COMPARE_WITH_TIMEOUT(failed.count(), 1, 5000);
        QCOMPARE(failed.first().at(0).toString(), QStringLiteral("/api/v1/live/admin/egress"));
        QCOMPARE(failed.first().at(1).toString(), QStringLiteral("The Live resource was not found."));
        QCOMPARE(detailed.count(), 1);
        QVariantMap error = detailed.first().at(1).toMap();
        QCOMPARE(error.value("endpoint").toString(), QStringLiteral("/api/v1/live/admin/egress"));
        QCOMPARE(error.value("status").toInt(), 404);
        QCOMPARE(error.value("code").toString(), QStringLiteral("LIVE_PROVIDER_NOT_FOUND"));
        QCOMPARE(error.value("message").toString(), QStringLiteral("The Live resource was not found."));
        QCOMPARE(error.value("retryable"), QVariant(false));
        QVERIFY(!error.contains("rawText"));
        QVERIFY(!client.liveEgressLoading());

        client.updateLiveEgressPolicy(QStringLiteral("server_default"), QString(),
                                      QStringLiteral("off"), QString(), false, 7);
        QTRY_COMPARE_WITH_TIMEOUT(failed.count(), 2, 5000);
        QCOMPARE(failed.at(1).at(1).toString(),
                 QStringLiteral("Only an authorized home owner may manage Live destination rules."));
        error = detailed.at(1).at(1).toMap();
        QCOMPARE(error.value("status").toInt(), 403);
        QCOMPARE(error.value("code").toString(), QStringLiteral("LIVE_CAPABILITY_REQUIRED"));
        QVERIFY(!error.contains("rawText"));

        client.updateLiveEgressPolicy(QStringLiteral("server_default"), QString(),
                                      QStringLiteral("off"), QString(), false, 7);
        QTRY_COMPARE_WITH_TIMEOUT(failed.count(), 3, 5000);
        QCOMPARE(failed.at(2).at(1).toString(),
                 QStringLiteral("The Live egress policy changed. Refresh and retry."));
        error = detailed.at(2).at(1).toMap();
        QCOMPARE(error.value("status").toInt(), 409);
        QCOMPARE(error.value("code").toString(), QStringLiteral("LIVE_SESSION_CONFLICT"));
        QCOMPARE(error.value("retryable"), QVariant(true));
        QVERIFY(!error.contains("rawText"));
        QVERIFY(!client.liveEgressLoading());
        QCOMPARE(expired.count(), 0);
        QCOMPARE(client.authToken(), QStringLiteral("live-admin-access"));
    }

    // A code the app does not know comes through the app's own client as itself: Live's set-up
    // words it there. Nothing on this road turns it into another failure.
    void an_unknown_code_of_lives_network_settings_comes_as_itself() {
        FakeHttpServer server;
        QVERIFY(server.start());
        server.setHandler([](const HttpRequest &request) -> HttpResponse {
            if (request.path != "/api/v1/live/admin/egress") {
                return {404, R"({"message":"not found"})", 0};
            }
            return {request.method == "GET" ? 503 : 409,
                    liveRefusal("LIVE_NOT_YET_KNOWN", "A Live answer this app does not know.", true), 0};
        });
        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        client.setAuthToken(QStringLiteral("live-admin-access"));
        client.setAccessTokenExpiresAt(futureTimestamp());
        QSignalSpy failed(&client, &ApiClient::requestFailed);
        QSignalSpy detailed(&client, &ApiClient::requestFailedDetailed);

        client.fetchLiveEgressStatus();
        QTRY_COMPARE_WITH_TIMEOUT(failed.count(), 1, 5000);
        QCOMPARE(detailed.count(), 1);
        QCOMPARE(detailed.first().at(1).toMap(),
                 (QVariantMap{{"endpoint", QStringLiteral("/api/v1/live/admin/egress")},
                              {"status", 503},
                              {"code", QStringLiteral("LIVE_NOT_YET_KNOWN")},
                              {"message", QStringLiteral("A Live answer this app does not know.")},
                              {"retryable", true}}));
        QVERIFY(!client.liveEgressLoading());

        client.updateLiveEgressPolicy(QStringLiteral("server_default"), QString(),
                                      QStringLiteral("off"), QString(), false, 7);
        QTRY_COMPARE_WITH_TIMEOUT(failed.count(), 2, 5000);
        QCOMPARE(detailed.at(1).at(1).toMap(),
                 (QVariantMap{{"endpoint", QStringLiteral("/api/v1/live/admin/egress")},
                              {"status", 409},
                              {"code", QStringLiteral("LIVE_NOT_YET_KNOWN")},
                              {"message", QStringLiteral("A Live answer this app does not know.")},
                              {"retryable", true}}));
        QVERIFY(!client.liveEgressLoading());
    }

    void lives_form_is_read_only_on_lives_routes() {
        FakeHttpServer server;
        QVERIFY(server.start());
        const QByteArray body = liveRefusal("LIVE_INTERNAL_ERROR", "Something broke.", true);
        server.setHandler([body](const HttpRequest &) -> HttpResponse { return {500, body, 0}; });
        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        client.setAuthToken(QStringLiteral("owner-access"));
        QSignalSpy failed(&client, &ApiClient::requestFailed);
        QSignalSpy detailed(&client, &ApiClient::requestFailedDetailed);

        client.fetchLibrary();
        QTRY_COMPARE_WITH_TIMEOUT(failed.count(), 1, 5000);
        const QVariantMap error = detailed.first().at(1).toMap();
        QCOMPARE(error.value("rawText").toString(), QString::fromUtf8(body));
        QCOMPARE(error.value("message").toString(), QString::fromUtf8(body));
        QVERIFY(!error.contains("code"));
    }

    void a_live_refusal_that_ends_the_sign_in_says_the_servers_words() {
        FakeHttpServer server;
        QVERIFY(server.start());
        server.setHandler([](const HttpRequest &) -> HttpResponse {
            return {401, liveRefusal("LIVE_AUTH_REQUIRED", "Account authentication is required.", false), 0};
        });
        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        client.setAuthToken(QStringLiteral("owner-access"));
        client.setAccessTokenExpiresAt(futureTimestamp());
        QSignalSpy expired(&client, &ApiClient::authExpired);
        QSignalSpy failed(&client, &ApiClient::requestFailed);

        client.fetchLiveEgressStatus();
        QTRY_COMPARE_WITH_TIMEOUT(expired.count(), 1, 5000);
        QCOMPARE(expired.first().at(0).toString(), QStringLiteral("Account authentication is required."));
        QTRY_COMPARE_WITH_TIMEOUT(failed.count(), 1, 5000);
        QCOMPARE(failed.first().at(1).toString(), QStringLiteral("Account authentication is required."));
        QVERIFY(client.authToken().isEmpty());
        QVERIFY(!client.liveEgressLoading());
    }

    void lives_network_settings_are_emptied_at_a_sign_out() {
        checkLiveNetworkSettingsEmptiedBy([](ApiClient &client, FakeHttpServer &) {
            QSignalSpy done(&client, &ApiClient::logoutCompleted);
            client.logout();
            QTRY_COMPARE_WITH_TIMEOUT(done.count(), 1, 5000);
        });
    }

    void lives_network_settings_are_emptied_at_a_sign_out_that_tells_the_server() {
        checkLiveNetworkSettingsEmptiedBy([](ApiClient &client, FakeHttpServer &) {
            QSignalSpy told(&client, &ApiClient::serverToldOfSignOut);
            client.signOutTellingServer(5000);
            QTRY_COMPARE_WITH_TIMEOUT(told.count(), 1, 5000);
        });
    }

    void lives_network_settings_are_emptied_at_a_change_of_server() {
        checkLiveNetworkSettingsEmptiedBy([](ApiClient &client, FakeHttpServer &elsewhere) {
            client.setBaseUrl(elsewhere.baseUrl());
        });
    }

    void lives_network_settings_are_emptied_when_the_sign_in_is_forgotten() {
        checkLiveNetworkSettingsEmptiedBy([](ApiClient &client, FakeHttpServer &) {
            client.setAuthToken(QString());
        });
    }

    void lives_network_settings_are_emptied_at_a_change_of_profile() {
        checkLiveNetworkSettingsEmptiedBy([](ApiClient &client, FakeHttpServer &) {
            QSignalSpy selected(&client, &ApiClient::profileSelected);
            client.selectProfile(kSecondProfileId, QString());
            QTRY_COMPARE_WITH_TIMEOUT(selected.count(), 1, 5000);
        });
    }

    void lives_network_settings_busy_mark_is_not_left_on_by_a_change_of_server() {
        FakeHttpServer server;
        QVERIFY(server.start());
        server.setHandler([](const HttpRequest &request) -> HttpResponse {
            if (request.path == "/api/v1/live/admin/egress") {
                return {200, jsonBody(QJsonObject{{"data", liveEgressStatusValue()}}), 3000};
            }
            return {404, R"({"message":"not found"})", 0};
        });
        FakeHttpServer elsewhere;
        QVERIFY(elsewhere.start());
        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        client.setAuthToken(QStringLiteral("owner-access"));
        client.setAccessTokenExpiresAt(futureTimestamp());
        QSignalSpy busy(&client, &ApiClient::liveEgressLoadingChanged);

        client.fetchLiveEgressStatus();
        QVERIFY(client.liveEgressLoading());
        QTRY_COMPARE_WITH_TIMEOUT(server.countPath("/api/v1/live/admin/egress"), 1, 5000);
        client.setBaseUrl(elsewhere.baseUrl());
        QVERIFY(!client.liveEgressLoading());
        QCOMPARE(busy.count(), 2);
        QVERIFY(client.liveEgressStatus().isEmpty());
        QCOMPARE(elsewhere.requests().size(), 0);
    }

    void a_read_of_lives_network_settings_asked_for_while_they_empty_is_not_sent() {
        FakeHttpServer server;
        QVERIFY(server.start());
        server.setHandler(liveEgressAnswer);
        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        client.setAuthToken(QStringLiteral("owner-access"));
        client.setAccessTokenExpiresAt(futureTimestamp());
        client.fetchLiveEgressStatus();
        QTRY_VERIFY_WITH_TIMEOUT(!client.liveEgressStatus().isEmpty(), 5000);
        // What a page that reads the settings again whenever they change would do.
        QObject::connect(&client, &ApiClient::liveEgressChanged, &client,
                         [&client]() { client.fetchLiveEgressStatus(); });
        QSignalSpy failed(&client, &ApiClient::requestFailed);
        QSignalSpy detailed(&client, &ApiClient::requestFailedDetailed);
        QSignalSpy expired(&client, &ApiClient::authExpired);

        client.setAuthToken(QString());
        QCOMPARE(failed.count(), 1);
        QCOMPARE(failed.first().at(0).toString(), QStringLiteral("/api/v1/live/admin/egress"));
        QCOMPARE(failed.first().at(1).toString(), QStringLiteral("Signed out."));
        QCOMPARE(detailed.first().at(1).toMap().value("code").toString(),
                 QStringLiteral("auth_context_transition"));
        QVERIFY(!client.liveEgressLoading());
        QVERIFY(client.liveEgressStatus().isEmpty());
        QTest::qWait(200);
        QCOMPARE(server.countPath("/api/v1/live/admin/egress"), 1);
        QCOMPARE(expired.count(), 0);
    }

    void empty_network_settings_tell_nothing_at_a_sign_out() {
        FakeHttpServer server;
        QVERIFY(server.start());
        server.setHandler(liveEgressAnswer);
        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        client.setAuthToken(QStringLiteral("owner-access"));
        QStringList *told = recordLiveEgressSignals(client);
        QSignalSpy done(&client, &ApiClient::logoutCompleted);
        client.logout();
        QTRY_COMPARE_WITH_TIMEOUT(done.count(), 1, 5000);
        QCOMPARE(*told, QStringList{QStringLiteral("authTokenChanged")});
    }

    // ---- the sign-in that is ending, told while it still holds ----

    void the_sign_in_ending_is_told_while_the_sign_in_still_holds_data() {
        QTest::addColumn<QString>("road");
        QTest::addColumn<int>("atOnce");
        QTest::addColumn<int>("inAll");
        // logout() tells at its start and again when the server's answer clears the sign-in.
        QTest::newRow("logout") << QStringLiteral("logout") << 1 << 2;
        QTest::newRow("signOutTellingServer") << QStringLiteral("signOutTellingServer") << 1 << 1;
        QTest::newRow("setBaseUrl") << QStringLiteral("setBaseUrl") << 1 << 1;
        QTest::newRow("setAuthToken") << QStringLiteral("setAuthToken") << 1 << 1;
        QTest::newRow("selectProfile") << QStringLiteral("selectProfile") << 1 << 1;
    }

    void the_sign_in_ending_is_told_while_the_sign_in_still_holds() {
        QFETCH(QString, road);
        QFETCH(int, atOnce);
        QFETCH(int, inAll);
        FakeHttpServer server;
        QVERIFY(server.start());
        server.setHandler(addOnSlotsAnswer);
        FakeHttpServer elsewhere;
        QVERIFY(elsewhere.start());
        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        client.setAuthToken(QStringLiteral("access-1"));
        client.setAccessTokenExpiresAt(futureTimestamp());
        QStringList seen;
        QObject::connect(&client, &ApiClient::signInEnding, &client, [&client, &seen]() {
            seen.append(client.authToken() + QStringLiteral(" ") + client.baseUrl());
        });
        QSignalSpy logoutDone(&client, &ApiClient::logoutCompleted);
        QSignalSpy told(&client, &ApiClient::serverToldOfSignOut);
        QSignalSpy selected(&client, &ApiClient::profileSelected);

        if (road == QStringLiteral("logout")) {
            client.logout();
        } else if (road == QStringLiteral("signOutTellingServer")) {
            client.signOutTellingServer(5000);
        } else if (road == QStringLiteral("setBaseUrl")) {
            client.setBaseUrl(elsewhere.baseUrl());
        } else if (road == QStringLiteral("setAuthToken")) {
            client.setAuthToken(QString());
        } else {
            client.selectProfile(kSecondProfileId, QString());
        }
        QCOMPARE(int(seen.size()), atOnce);
        if (road == QStringLiteral("logout")) {
            QTRY_COMPARE_WITH_TIMEOUT(logoutDone.count(), 1, 5000);
        } else if (road == QStringLiteral("signOutTellingServer")) {
            QTRY_COMPARE_WITH_TIMEOUT(told.count(), 1, 5000);
        } else if (road == QStringLiteral("selectProfile")) {
            QTRY_COMPARE_WITH_TIMEOUT(selected.count(), 1, 5000);
        }
        QCOMPARE(int(seen.size()), inAll);
        const QString holding = QStringLiteral("access-1 ") + server.baseUrl();
        for (const QString &moment : std::as_const(seen)) {
            QCOMPARE(moment, holding);
        }
    }

    void the_sign_in_ending_is_not_told_when_nobody_is_signed_in() {
        FakeHttpServer server;
        QVERIFY(server.start());
        server.setHandler(addOnSlotsAnswer);
        FakeHttpServer elsewhere;
        QVERIFY(elsewhere.start());
        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        QSignalSpy ending(&client, &ApiClient::signInEnding);
        QSignalSpy logoutDone(&client, &ApiClient::logoutCompleted);

        client.setAuthToken(QString());
        client.logout();
        client.signOutTellingServer(1000);
        client.setBaseUrl(elsewhere.baseUrl());
        QTRY_COMPARE_WITH_TIMEOUT(logoutDone.count(), 2, 5000);
        QCOMPARE(ending.count(), 0);
        // A new sign-in or a renewed one is not an ending either.
        client.setAuthToken(QStringLiteral("access-1"));
        client.setAuthToken(QStringLiteral("access-2"));
        QCOMPARE(ending.count(), 0);
    }

private:
    // Fills every store slot and leaves a page's check of the install out, makes one page ask for
    // a read of the install from the first install signal it hears, another from the first view
    // signal, and a third for a poll of the settings, takes `road`, and checks that no request
    // reached a server, that each was turned away with `reason` (the settings' poll only when
    // `settingsAsked`), that the late answer of the check fills nothing, and that every slot,
    // the install's notice with them, is empty at the end.
    void checkTheStoreSlotsEmptiedBy(const std::function<void(ApiClient &, StoreWorld &, FakeHttpServer &)> &road,
                                     const QString &reason, bool settingsAsked, int expiredCount) {
        StoreWorld world;
        QVERIFY(world.started);
        FakeHttpServer elsewhere;
        QVERIFY(elsewhere.start());
        ApiClient client;
        signInTheOwner(client, world.server.baseUrl());
        QVERIFY(fillEveryStoreSlot(client, world));
        QVERIFY(client.marketplaceInstallationPolling());
        QVERIFY(!client.marketplaceInstallationLastGood().isEmpty());
        bool askedInstall = false;
        bool askedView = false;
        bool askedSettings = false;
        QObject::connect(&client, &ApiClient::marketplaceInstallationChanged, &client, [&client, &askedInstall]() {
            if (!askedInstall) {
                askedInstall = true;
                client.fetchCurrentMarketplaceInstallation();
            }
        });
        QObject::connect(&client, &ApiClient::marketplaceInstallationViewChanged, &client, [&client, &askedView]() {
            if (!askedView) {
                askedView = true;
                client.fetchCurrentMarketplaceInstallation();
            }
        });
        QObject::connect(&client, &ApiClient::marketplaceSettingsChanged, &client, [&client, &askedSettings]() {
            if (!askedSettings) {
                askedSettings = true;
                client.pollMarketplaceSettings();
            }
        });
        QSignalSpy failed(&client, &ApiClient::requestFailed);
        QSignalSpy expired(&client, &ApiClient::authExpired);
        const int currentBefore = world.server.countPath(kCurrentInstallPath);
        const int settingsBefore = world.server.countPath(kStoreSettingsPath);

        road(client, world, elsewhere);
        if (QTest::currentTestFailed()) {
            return;
        }
        QVERIFY(askedInstall);
        QVERIFY(askedView);
        QVERIFY(askedSettings);
        QTest::qWait(600);
        QCOMPARE(world.server.countPath(kCurrentInstallPath), currentBefore);
        QCOMPARE(world.server.countPath(kStoreSettingsPath), settingsBefore);
        QCOMPARE(elsewhere.requests().size(), 0);
        QStringList storeFailures;
        for (const QList<QVariant> &failure : failed) {
            const QString path = failure.at(0).toString();
            if (path.startsWith(QStringLiteral("/api/v1/marketplace/"))) {
                storeFailures.append(path + QStringLiteral(" ") + failure.at(1).toString());
            }
        }
        // One for the read asked from the install signal, one for the read asked from the view's.
        QStringList expected{QString::fromUtf8(kCurrentInstallPath) + QStringLiteral(" ") + reason,
                             QString::fromUtf8(kCurrentInstallPath) + QStringLiteral(" ") + reason};
        if (settingsAsked) {
            expected.append(QString::fromUtf8(kStoreSettingsPath) + QStringLiteral(" ") + reason);
        }
        storeFailures.sort();
        expected.sort();
        QCOMPARE(storeFailures, expected);
        QCOMPARE(expired.count(), expiredCount);
        QVERIFY(!client.marketplaceInstallationPolling());
        QVERIFY(!client.marketplaceInstallationLoading());
        QVERIFY(client.marketplaceInstallation().isEmpty());
        QVERIFY(client.marketplaceInstallationLastGood().isEmpty());
        QCOMPARE(client.marketplaceInstallationLastGoodAt(), qint64(0));
        QVERIFY(client.marketplaceInstallTargets().isEmpty());
        QVERIFY(client.marketplaceSearchResults().isEmpty());
        QVERIFY(client.marketplaceSearch().isEmpty());
        QVERIFY(client.marketplaceSettings().isEmpty());
        QVERIFY(client.marketplaceConnectionNotice().isEmpty());
        QCOMPARE(client.marketplaceInstallationNotice(), QString());
        QVERIFY(everyStoreSlotIsEmpty(client));
    }

    // Fills every add-on slot, leaves an add-on's page read and a removal out, takes `road`,
    // and checks that every slot is then empty and told its change exactly once, before
    // authTokenChanged. `cancels`: the road drops what is under way first, which clears the two
    // busy marks before the slots.
    void checkTheAddOnSlotsEmptiedBy(const std::function<void(ApiClient &, FakeHttpServer &)> &road, bool cancels) {
        FakeHttpServer server;
        QVERIFY(server.start());
        server.setHandler(addOnSlotsAnswer);
        FakeHttpServer elsewhere;
        QVERIFY(elsewhere.start());
        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        client.setAuthToken(QStringLiteral("access-1"));
        client.setAccessTokenExpiresAt(futureTimestamp());
        QVERIFY(fillEveryAddOnSlot(client));
        client.fetchExtensionControlSurface(QStringLiteral("example.addon.slow"));
        client.uninstallExtension(kAddOnId);
        QVERIFY(client.extensionControlLoading());
        QCOMPARE(client.extensionUninstallingIds(), QStringList{kAddOnId});
        const QStringList *told = recordAddOnSignals(client);

        road(client, elsewhere);
        if (QTest::currentTestFailed()) {
            return;
        }
        const QStringList busy{QStringLiteral("extensionControlLoadingChanged"), QStringLiteral("extensionUninstallingChanged")};
        const QStringList expected = cancels ? busy + kAddOnSlotSignals : kAddOnSlotSignals + busy;
        QStringList addOnSignals = *told;
        addOnSignals.removeAll(QStringLiteral("authTokenChanged"));
        QCOMPARE(addOnSignals, expected);
        const qsizetype tokenAt = told->indexOf(QStringLiteral("authTokenChanged"));
        if (tokenAt >= 0) {
            QCOMPARE(tokenAt, expected.size());
        }
        QVERIFY(client.extensionsInstalled().isEmpty());
        QVERIFY(client.extensionsAvailable().isEmpty());
        QVERIFY(client.extensionsCore().isEmpty());
        QVERIFY(client.extensionsInstances().isEmpty());
        QVERIFY(client.extensionsSecrets().isEmpty());
        QVERIFY(client.extensionsPlan().isEmpty());
        QVERIFY(client.extensionsPlanConflicts().isEmpty());
        QVERIFY(client.extensionsPlanId().isEmpty());
        QVERIFY(client.extensionsRun().isEmpty());
        QVERIFY(client.extensionsRunSteps().isEmpty());
        QVERIFY(client.extensionsRunId().isEmpty());
        QVERIFY(client.extensionsRuns().isEmpty());
        QVERIFY(client.extensionsReconcileRun().isEmpty());
        QVERIFY(client.extensionsDesiredBlueprints().isEmpty());
        QVERIFY(client.extensionsStatusItems().isEmpty());
        QCOMPARE(client.extensionsNeedsAttentionCount(), 0);
        QVERIFY(client.extensionsRuntimeStatus().isEmpty());
        QVERIFY(client.extensionControlSurface().isEmpty());
        QVERIFY(!client.extensionControlLoading());
        QVERIFY(client.extensionUninstallingIds().isEmpty());
        // Let the held answers come where nothing dropped them, before the client goes.
        QTest::qWait(600);
        if (cancels) {
            // The held answers were cut off by the cancel and do not fill the slots again. A
            // guard: it holds by the generation drop, so it passed before the turning away in the
            // cancel too. The road with no cancel may be filled again, as decided.
            QVERIFY(client.extensionsStatusItems().isEmpty());
            QVERIFY(client.extensionControlSurface().isEmpty());
            QVERIFY(client.extensionsInstalled().isEmpty());
        }
    }

    static QByteArray liveRefusal(const char *code, const char *message, bool retryable) {
        return jsonBody(QJsonObject{
            {"data", QJsonValue::Null},
            {"meta", QJsonObject{
                {"requestId", "c0206f86-88ee-44b3-9ef9-a89c20149fb7"},
                {"generatedAt", "2026-12-02T10:00:00Z"},
                {"cacheState", "none"},
                {"partial", false},
            }},
            {"errors", QJsonArray{QJsonObject{
                {"code", code},
                {"message", message},
                {"retryable", retryable},
            }}},
        });
    }

    static QJsonObject liveEgressStatusValue() {
        return {
            {"enabled", true},
            {"ready", true},
            {"activeBindings", 1},
            {"availableCapacity", 4},
            {"defaultPolicy", QJsonObject{{"mode", "off"}, {"policyId", QJsonValue::Null}, {"allowFallback", false}}},
            {"profiles", QJsonArray{}},
            {"assignments", QJsonArray{}},
        };
    }

    // Live's network settings for the owner, and every other answer as the add-on slot tests give it.
    static HttpResponse liveEgressAnswer(const HttpRequest &request) {
        if (request.path == "/api/v1/live/admin/egress" && request.method == "GET") {
            return {200, jsonBody(QJsonObject{{"data", liveEgressStatusValue()}}), 0};
        }
        return addOnSlotsAnswer(request);
    }

    // The names of Live's network-settings signals and of authTokenChanged, in the order they came.
    static QStringList *recordLiveEgressSignals(ApiClient &client) {
        auto *names = new QStringList;
        const auto note = [&client, names](auto signal, const char *name) {
            QObject::connect(&client, signal, &client, [names, name]() { names->append(QString::fromLatin1(name)); });
        };
        note(&ApiClient::liveEgressChanged, "liveEgressChanged");
        note(&ApiClient::liveEgressLoadingChanged, "liveEgressLoadingChanged");
        note(&ApiClient::authTokenChanged, "authTokenChanged");
        QObject::connect(&client, &QObject::destroyed, [names]() { delete names; });
        return names;
    }

    // Fills Live's network settings by one read, takes `road`, and checks that they are empty
    // afterwards, told once, and told before authTokenChanged where that is told.
    void checkLiveNetworkSettingsEmptiedBy(const std::function<void(ApiClient &, FakeHttpServer &)> &road) {
        FakeHttpServer server;
        QVERIFY(server.start());
        server.setHandler(liveEgressAnswer);
        FakeHttpServer elsewhere;
        QVERIFY(elsewhere.start());
        ApiClient client;
        client.setBaseUrl(server.baseUrl());
        client.setAuthToken(QStringLiteral("access-1"));
        client.setAccessTokenExpiresAt(futureTimestamp());
        client.fetchLiveEgressStatus();
        QTRY_VERIFY_WITH_TIMEOUT(!client.liveEgressStatus().isEmpty(), 5000);
        QVERIFY(!client.liveEgressLoading());
        const QStringList *told = recordLiveEgressSignals(client);

        road(client, elsewhere);
        if (QTest::currentTestFailed()) {
            return;
        }
        QVERIFY(client.liveEgressStatus().isEmpty());
        QVERIFY(!client.liveEgressLoading());
        QCOMPARE(int(told->count(QStringLiteral("liveEgressChanged"))), 1);
        QCOMPARE(int(told->count(QStringLiteral("liveEgressLoadingChanged"))), 0);
        const qsizetype tokenAt = told->indexOf(QStringLiteral("authTokenChanged"));
        if (tokenAt >= 0) {
            QVERIFY(told->indexOf(QStringLiteral("liveEgressChanged")) < tokenAt);
        }
    }

    QTemporaryDir m_settingsDirectory;
};

QTEST_GUILESS_MAIN(AuthTransportTests)

#include "AuthTransportTests.moc"
