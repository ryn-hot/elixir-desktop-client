// Offline checks of the QML harness, and of a shipped page handed the real client while nobody
// is signed in. Its cases against a real server drove the classic marketplace screens and left
// with them.
#include "backend/ApiClient.h"
#include "support/LocalHttpServer.h"

#include <QColor>
#include <QElapsedTimer>
#include <QFont>
#include <QFontDatabase>
#include <QGuiApplication>
#include <QKeySequence>
#include <QLoggingCategory>
#include <QQmlComponent>
#include <QQmlContext>
#include <QQuickItem>
#include <QQuickStyle>
#include <QQuickView>
#include <QSettings>
#include <QStringList>
#include <QTemporaryDir>
#include <QTest>
#include <QtQml>

#include <cstdio>
#include <functional>

namespace {
bool until(const std::function<bool()> &predicate, int timeoutMs) {
  QElapsedTimer elapsed;
  elapsed.start();
  do {
    QCoreApplication::processEvents(QEventLoop::AllEvents, 10);
    if (predicate())
      return true;
    QTest::qWait(10);
  } while (elapsed.elapsed() < timeoutMs);
  return predicate();
}

QQuickItem *visualItem(QQuickItem *root, const QString &name) {
  if (!root)
    return nullptr;
  if (root->objectName() == name)
    return root;
  for (auto *child : root->childItems())
    if (auto *found = visualItem(child, name))
      return found;
  return nullptr;
}
} // namespace

class RealServerMarketplaceTests final : public QObject {
  Q_OBJECT

private slots:
  void initTestCase() {
    QVERIFY(m_settings.isValid());
    QVERIFY(!QLoggingCategory::defaultCategory()->isInfoEnabled());
    QCoreApplication::setOrganizationName("ElixirMarketplaceFixture");
    QCoreApplication::setApplicationName("ProtectedDesktopQualification");
    QSettings::setDefaultFormat(QSettings::IniFormat);
    QSettings::setPath(QSettings::IniFormat, QSettings::UserScope,
                       m_settings.path());
    QSettings().clear();
  }

  // The add-on store's page, loaded from the shipped resources and handed the real client while
  // nobody is signed in, gets no authority and starts nothing.
  //
  // The client is given a server of the test's own on this computer, so that whatever the page
  // asks really goes out: with no server address the client fails a request in the same call and
  // clears its loading marks at once, and those marks alone could not tell a page that asked from
  // one that did not. Nothing may arrive while the page is shown, nor for a while after.
  void store_page_has_no_authority_without_login() {
    LocalHttpServer server;
    QVERIFY(server.start());
    // An answer that never comes keeps a request that did go out in plain sight.
    server.setHandler([](const LocalHttpRequest &) {
      LocalHttpResponse response;
      response.hold = true;
      return response;
    });
    ApiClient client;
    client.setBaseUrl(server.baseUrl());
    QCOMPARE(client.baseUrl(), server.baseUrl());
    QVERIFY(client.authToken().isEmpty() && !client.hasRefreshToken());
    const auto asked = [&server] {
      QStringList paths;
      for (const auto &request : server.requests())
        paths << QString::fromLatin1(request.method + ' ' + request.path);
      return paths.join(", ");
    };
    QQuickView view;
    view.setColor(QColor("#151515"));
    view.resize(1100, 900);
    view.setResizeMode(QQuickView::SizeRootObjectToView);
    view.rootContext()->setContextProperty("apiClient", &client);
    view.setSource(QUrl("qrc:/qml/glasshouse/addons/StorePage.qml"));
    QVERIFY2(view.status() == QQuickView::Ready && view.rootObject(),
             qPrintable(view.errors().isEmpty() ? QString() : view.errors().first().toString()));
    view.show();
    QVERIFY(QTest::qWaitForWindowExposed(&view));
    QTest::qWait(100);                       // a turn for anything the page would start late
    QVERIFY2(server.requests().isEmpty(),
             qPrintable("a request arrived while nobody was signed in: " + asked()));
    auto *page = qobject_cast<QQuickItem *>(view.rootObject());
    QCOMPARE(page->objectName(), QString("communityMarketplaceView"));
    QVERIFY(!page->property("active").toBool());
    const auto state = page->property("shownState").toString();
    QVERIFY2(state.isEmpty() || state == "signedOut", qPrintable(state));
    QVERIFY(!page->property("showBody").toBool() && !page->property("canSearch").toBool());
    QVERIFY(!client.marketplaceSettingsLoading() && client.marketplaceSettings().isEmpty());
    QVERIFY(!client.marketplaceSearchLoading() && client.marketplaceSearchResults().isEmpty());
    QVERIFY(!client.marketplaceInstallationLoading());
    QVERIFY(!client.marketplaceDirectReferenceLoading());
    std::function<bool(QQuickItem *)> anyRow = [&](QQuickItem *item) {
      if (item->objectName().startsWith("storeRow:"))
        return true;
      for (auto *child : item->childItems())
        if (anyRow(child))
          return true;
      return false;
    };
    QVERIFY(!anyRow(page));
    QVERIFY(!view.grabWindow().isNull());
    // A while longer for anything started late by a timer.
    QTest::qWait(1500);
    QVERIFY2(server.requests().isEmpty(),
             qPrintable("a request arrived while nobody was signed in: " + asked()));
    QVERIFY(!client.marketplaceSettingsLoading() && !client.marketplaceSearchLoading());
    server.release();
  }

  void visual_lookup_does_not_depend_on_qobject_ownership() {
    QQuickItem root;
    QQuickItem delegate;
    delegate.setObjectName("delegate");
    delegate.setParentItem(&root);
    QVERIFY(delegate.parent() == nullptr);
    QVERIFY(root.findChild<QQuickItem *>("delegate") == nullptr);
    QCOMPARE(visualItem(&root, "delegate"), &delegate);
    QVERIFY(visualItem(&root, "absent") == nullptr);
  }

  void keyboard_input_replaces_existing_text() {
    QQuickView view;
    view.setColor(QColor("#151515"));
    view.resize(640, 160);
    view.setResizeMode(QQuickView::SizeRootObjectToView);
    QQmlComponent component(view.engine());
    component.setData("import QtQuick 6.5\nimport QtQuick.Controls "
                      "6.5\nTextField { text: 'prior text' }",
                      QUrl("qualification:/keyboard.qml"));
    QVERIFY(until([&] { return component.status() != QQmlComponent::Loading; },
                  5000));
    QVERIFY2(component.isReady(), qPrintable(component.errorString()));
    auto *field = qobject_cast<QQuickItem *>(component.create());
    QVERIFY(field);
    view.setContent(QUrl("qualification:/keyboard.qml"), &component, field);
    view.show();
    QVERIFY(QTest::qWaitForWindowExposed(&view));
    qint64 frame = -1;
    for (const auto &text : {QString("Elixir Cold-Page Fixture 01"),
                             QString("elx:example/cold-page-01"), QString()}) {
      QVERIFY(type(view, field, text, frame));
      QVERIFY(frame >= 0);
    }
  }

private:
  bool type(QQuickView &view, QQuickItem *field, const QString &text,
            qint64 &frameMs) {
    if (!field || !field->isEnabled())
      return false;
    QElapsedTimer elapsed;
    elapsed.start();
    field->forceActiveFocus();
    QTest::keySequence(&view, QKeySequence(QKeySequence::SelectAll));
    QTest::keyClick(&view, Qt::Key_Backspace, Qt::NoModifier, 0);
    for (const auto c : text)
      QTest::keyClick(&view, c.toLatin1(), Qt::NoModifier, 0);
    QCoreApplication::processEvents(QEventLoop::AllEvents, 10);
    if (field->property("text").toString() != text ||
        view.grabWindow().isNull())
      return false;
    frameMs = elapsed.elapsed();
    return true;
  }

  QTemporaryDir m_settings;
};

int main(int argc, char **argv) {
  qputenv("QT_QUICK_BACKEND", "software");
  // Per-request development chatter is kept out of the output; failures and warnings still
  // show.
  QLoggingCategory::setFilterRules(QStringLiteral("default.info=false"));
  QGuiApplication application(argc, argv);
  QQuickStyle::setStyle("Fusion");
  QFontDatabase::addApplicationFont(":/fonts/OpenSans.ttf");
  QFontDatabase::addApplicationFont(":/fonts/OpenSans-Italic.ttf");
  QGuiApplication::setFont(QFont("Open Sans"));
  qmlRegisterSingletonType(QUrl("qrc:/qml/Theme.qml"), "Elixir", 1, 0, "Theme");
  int result;
  {
    RealServerMarketplaceTests tests;
    // The server's hand-run tests start this program with no arguments and name their case in
    // ELIXIR_MARKETPLACE_DESKTOP_CASE. Every such case drove the classic marketplace screens,
    // which no longer exist, so it is refused in plain words rather than run against nothing.
    if (argc == 1 && !qgetenv("ELIXIR_MARKETPLACE_DESKTOP_CASE").isEmpty()) {
      std::fprintf(stderr, "That case drove the classic marketplace screens, which no longer "
                           "exist. It runs again once it is written for the new store.\n");
      result = 2;
    } else {
      result = QTest::qExec(&tests, argc, argv);
    }
  }
  // All engines/windows are gone before clearing the registrations they use.
  qmlClearTypeRegistrations();
  QFontDatabase::removeAllApplicationFonts();
  return result;
}

#include "RealServerMarketplaceTests.moc"
