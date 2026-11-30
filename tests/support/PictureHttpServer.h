#pragma once

// A small HTTP listener on this computer for the tests of the library's pictures. It listens on
// 127.0.0.1 at a port the system picks, keeps every request it was sent (with its headers, names
// in lower case) and answers each one as the test's handler says: any status, any headers (a
// Location for a redirect, a picture's own type), a body, an answer held back until release(),
// or a connection dropped without a word. LocalHttpServer cannot do these, as it always answers
// JSON and sets its own headers.

#include <QByteArray>
#include <QHash>
#include <QHostAddress>
#include <QList>
#include <QPair>
#include <QPointer>
#include <QTcpServer>
#include <QTcpSocket>

#include <functional>

struct PictureHttpRequest {
  QByteArray method;
  QByteArray path;
  QHash<QByteArray, QByteArray> headers;
};

struct PictureHttpAnswer {
  int status = 200;
  QByteArray reason = "OK";
  QList<QPair<QByteArray, QByteArray>> headers;
  QByteArray body;
  // True: the connection is closed with no answer at all.
  bool drop = false;
  // True: the answer is kept until release() is called.
  bool hold = false;
};

class PictureHttpServer final : public QTcpServer {
public:
  using Handler = std::function<PictureHttpAnswer(const PictureHttpRequest &)>;

  explicit PictureHttpServer(QObject *parent = nullptr) : QTcpServer(parent) {
    connect(this, &QTcpServer::newConnection, this, [this]() {
      while (hasPendingConnections()) {
        QTcpSocket *socket = nextPendingConnection();
        m_buffers.insert(socket, QByteArray());
        connect(socket, &QTcpSocket::readyRead, this,
                [this, socket]() { read(socket); });
        connect(socket, &QTcpSocket::disconnected, this, [this, socket]() {
          ++m_closed;
          m_buffers.remove(socket);
          socket->deleteLater();
        });
      }
    });
  }

  bool start() { return listen(QHostAddress::LocalHost, 0); }
  QByteArray baseUrl() const {
    return "http://127.0.0.1:" + QByteArray::number(serverPort());
  }
  void setHandler(Handler handler) { m_handler = std::move(handler); }
  const QList<PictureHttpRequest> &requests() const { return m_requests; }
  // How many connections have been closed, by either side.
  int closed() const { return m_closed; }
  int held() const { return static_cast<int>(m_held.size()); }
  void release() {
    const QList<std::function<void()>> held = m_held;
    m_held.clear();
    for (const std::function<void()> &send : held) {
      send();
    }
  }

private:
  void read(QTcpSocket *socket) {
    QByteArray &buffer = m_buffers[socket];
    buffer.append(socket->readAll());
    const qsizetype headerEnd = buffer.indexOf("\r\n\r\n");
    if (headerEnd < 0) {
      return;
    }
    const QList<QByteArray> lines = buffer.left(headerEnd).split('\n');
    buffer.remove(0, headerEnd + 4);
    const QList<QByteArray> first = lines.value(0).trimmed().split(' ');
    PictureHttpRequest request;
    request.method = first.value(0);
    request.path = first.value(1);
    for (qsizetype i = 1; i < lines.size(); ++i) {
      const QByteArray line = lines.at(i).trimmed();
      const qsizetype colon = line.indexOf(':');
      if (colon > 0) {
        request.headers.insert(line.left(colon).trimmed().toLower(),
                               line.mid(colon + 1).trimmed());
      }
    }
    m_requests.append(request);
    const PictureHttpAnswer answer =
        m_handler ? m_handler(request) : PictureHttpAnswer{};
    QPointer<QTcpSocket> guarded(socket);
    const std::function<void()> send = [guarded, answer]() {
      if (!guarded || guarded->state() != QAbstractSocket::ConnectedState) {
        return;
      }
      if (answer.drop) {
        guarded->abort();
        return;
      }
      QByteArray payload = "HTTP/1.1 " + QByteArray::number(answer.status) +
                           " " + answer.reason + "\r\n";
      for (const auto &header : answer.headers) {
        payload += header.first + ": " + header.second + "\r\n";
      }
      payload += "Content-Length: " + QByteArray::number(answer.body.size()) +
                 "\r\nConnection: close\r\n\r\n" + answer.body;
      guarded->write(payload);
      guarded->disconnectFromHost();
    };
    if (answer.hold) {
      m_held.append(send);
      return;
    }
    send();
  }

  Handler m_handler;
  QHash<QTcpSocket *, QByteArray> m_buffers;
  QList<PictureHttpRequest> m_requests;
  QList<std::function<void()>> m_held;
  int m_closed = 0;
};
