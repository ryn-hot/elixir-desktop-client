#pragma once

// A small HTTP server on this computer for tests that drive ApiClient, which owns its network
// access and cannot be given a scripted one. It listens on 127.0.0.1 at a port the system picks,
// records each request and answers through a handler. The same idea as the server inside
// AuthTransportTests.cpp, kept separate so that file stays as it is.

#include <QByteArray>
#include <QHash>
#include <QHostAddress>
#include <QList>
#include <QPointer>
#include <QString>
#include <QTcpServer>
#include <QTcpSocket>
#include <QTimer>

#include <algorithm>
#include <functional>

struct LocalHttpRequest {
    QByteArray method;
    QByteArray path;
    QHash<QByteArray, QByteArray> headers;
    QByteArray body;
};

struct LocalHttpResponse {
    int status = 200;
    QByteArray body = "{}";
    int delayMs = 0;
    // True: the answer is kept until release() is called. A test can then check what is true
    // while a request is still out, without racing a timer.
    bool hold = false;
};

class LocalHttpServer final : public QTcpServer {
public:
    using Handler = std::function<LocalHttpResponse(const LocalHttpRequest &)>;

    explicit LocalHttpServer(QObject *parent = nullptr) : QTcpServer(parent) {
        connect(this, &QTcpServer::newConnection, this, [this]() {
            while (hasPendingConnections()) {
                QTcpSocket *socket = nextPendingConnection();
                m_buffers.insert(socket, QByteArray());
                connect(socket, &QTcpSocket::readyRead, this, [this, socket]() {
                    m_buffers[socket].append(socket->readAll());
                    answer(socket);
                });
                connect(socket, &QTcpSocket::disconnected, socket, &QObject::deleteLater);
                connect(socket, &QObject::destroyed, this, [this, socket]() { m_buffers.remove(socket); });
            }
        });
    }

    bool start() { return listen(QHostAddress::LocalHost, 0); }
    QString baseUrl() const { return QStringLiteral("http://127.0.0.1:%1").arg(serverPort()); }
    void setHandler(Handler handler) { m_handler = std::move(handler); }
    const QList<LocalHttpRequest> &requests() const { return m_requests; }
    int count(const QByteArray &path) const {
        return static_cast<int>(std::count_if(m_requests.cbegin(), m_requests.cend(),
                                              [&path](const LocalHttpRequest &request) { return request.path == path; }));
    }
    int held() const { return static_cast<int>(m_held.size()); }
    // Sends every answer that was held back.
    void release() {
        const QList<std::function<void()>> held = m_held;
        m_held.clear();
        for (const std::function<void()> &send : held) {
            send();
        }
    }

private:
    void answer(QTcpSocket *socket) {
        QByteArray &buffer = m_buffers[socket];
        const qsizetype headerEnd = buffer.indexOf("\r\n\r\n");
        if (headerEnd < 0) {
            return;
        }
        const QList<QByteArray> lines = buffer.left(headerEnd).split('\n');
        const QList<QByteArray> first = lines.value(0).trimmed().split(' ');
        if (first.size() < 2) {
            socket->disconnectFromHost();
            return;
        }
        LocalHttpRequest request;
        request.method = first.at(0);
        request.path = first.at(1);
        qsizetype length = 0;
        for (qsizetype i = 1; i < lines.size(); ++i) {
            const QByteArray line = lines.at(i).trimmed();
            const qsizetype colon = line.indexOf(':');
            if (colon <= 0) {
                continue;
            }
            const QByteArray name = line.left(colon).trimmed().toLower();
            const QByteArray value = line.mid(colon + 1).trimmed();
            request.headers.insert(name, value);
            if (name == "content-length") {
                length = value.toLongLong();
            }
        }
        if (buffer.size() < headerEnd + 4 + length) {
            return;
        }
        request.body = buffer.mid(headerEnd + 4, length);
        buffer.remove(0, headerEnd + 4 + length);
        m_requests.append(request);
        const LocalHttpResponse response = m_handler ? m_handler(request) : LocalHttpResponse{};
        QPointer<QTcpSocket> guarded(socket);
        const std::function<void()> send = [guarded, response]() {
            if (!guarded || guarded->state() == QAbstractSocket::UnconnectedState) {
                return;
            }
            QByteArray payload = "HTTP/1.1 " + QByteArray::number(response.status)
                                 + (response.status >= 200 && response.status < 300 ? " OK\r\n" : " Error\r\n");
            payload += "Content-Type: application/json\r\nCache-Control: no-store\r\nConnection: close\r\n";
            payload += "Content-Length: " + QByteArray::number(response.body.size()) + "\r\n\r\n";
            payload += response.body;
            guarded->write(payload);
            guarded->disconnectFromHost();
        };
        if (response.hold) {
            m_held.append(send);
            return;
        }
        QTimer::singleShot(response.delayMs, this, send);
    }

    QList<std::function<void()>> m_held;
    Handler m_handler;
    QHash<QTcpSocket *, QByteArray> m_buffers;
    QList<LocalHttpRequest> m_requests;
};
