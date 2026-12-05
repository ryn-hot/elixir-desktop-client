// Run the production bootstrap, real models and main.qml. Only the explicitly
// injected volatile vault/private settings/log paths differ. No fake API,
// session, permissions, listing, verification or install result is supplied.
#include "ClientApplication.h"
#include "backend/ApiClient.h"
#include "backend/CredentialStore.h"
#include "backend/SessionManager.h"

#include <QDir>
#include <QElapsedTimer>
#include <QFile>
#include <QFileInfo>
#include <QGuiApplication>
#include <QImage>
#include <QJsonDocument>
#include <QJsonObject>
#include <QMap>
#include <QProcessEnvironment>
#include <QQmlComponent>
#include <QQmlContext>
#include <QQmlEngine>
#include <QQuickItem>
#include <QQuickWindow>
#include <QSettings>
#include <QSignalSpy>
#include <QTemporaryDir>
#include <QTest>
#include <QTimer>
#include <QUrl>
#include <QtQml>

#include <algorithm>
#include <cstdio>
#include <functional>
#include <memory>
#ifdef Q_OS_UNIX
#include <sys/stat.h>
#include <unistd.h>
#endif

namespace {
class VolatileFixtureVault final : public CredentialStore {
public:
  CredentialReadResult read(const QString &service,
                            const QString &account) override {
    ++reads;
    const auto key = service + '\n' + account;
    if (!values.contains(key))
      return {CredentialStoreStatus::NotFound, {}, {}};
    return {CredentialStoreStatus::Success, values.value(key), {}};
  }
  CredentialStoreStatus write(const QString &service, const QString &account,
                              const QString &value, QString *) override {
    values.insert(service + '\n' + account, value);
    return CredentialStoreStatus::Success;
  }
  CredentialStoreStatus remove(const QString &service, const QString &account,
                               QString *) override {
    values.remove(service + '\n' + account);
    return CredentialStoreStatus::Success;
  }
  // Test-only, process-local storage. This does NOT qualify the OS vault.
  bool isSecure() const override { return true; }
  int reads = 0;
  QMap<QString, QString> values;
};
struct Fixture {
  // Start with the classic look kept from an earlier version / with no look kept at all.
  bool keptClassic = false, defaultLook = false;
  QString server = QStringLiteral("http://127.0.0.1:1");
  QString privateRoot;
  std::shared_ptr<VolatileFixtureVault> vault =
      std::make_shared<VolatileFixtureVault>();
  // Started just before the app is, so a test can say how long after the start it looked.
  QElapsedTimer sinceStart;
} fixture;

bool until(const std::function<bool()> &predicate, int milliseconds) {
  QElapsedTimer elapsed;
  elapsed.start();
  do {
    QCoreApplication::processEvents(QEventLoop::AllEvents, 10);
    if (predicate())
      return true;
    QTest::qWait(10);
  } while (elapsed.elapsed() < milliseconds);
  return predicate();
}
// Private qualification data only: finite states/counts, never response bodies,
// query/publisher IDs, addresses, credentials, paths or peer-supplied errors.
QJsonObject setupState(const QVariantMap &search, const QVariantMap &settings,
                       int checked) {
  const auto closed = [](const QVariant &value, const QStringList &allowed) {
    const auto text = value.toString();
    return allowed.contains(text) ? text : QStringLiteral("unknown");
  };
  const auto preparation = search.value("preparation").toMap();
  const auto startup = settings.value("startup").toMap();
  return {
      {"phase", closed(search.value("phase"),
                       {"checking", "ready", "unavailable", "stale"})},
      {"preparation_phase", closed(preparation.value("phase"),
                                   {"checking", "discovering", "waiting",
                                    "complete", "limited", "unavailable"})},
      {"runtime_status",
       closed(settings.value("runtime_status"),
              {"running", "not_connected", "starting", "failed", "stopped"})},
      {"runtime_fresh", settings.value("runtime_fresh").toBool()},
      {"startup_configured", startup.value("configured").toBool()},
      {"startup_retry_owner", startup.value("retry_owner_present").toBool()},
      {"startup_retry_after_seconds",
       startup.value("retry_after_seconds").isNull()
           ? -1
           : std::clamp(startup.value("retry_after_seconds").toInt(), 0, 300)},
      {"checked_listings", std::clamp(checked, 0, 20)},
      {"pending", std::clamp(search.value("pending").toInt(), 0, 20)},
      {"omitted", std::clamp(search.value("omitted").toInt(), 0, 20)},
      {"examined", std::clamp(preparation.value("examined").toInt(), 0, 10000)},
      {"received",
       std::clamp(preparation.value("received").toInt(), 0, 10240)}};
}
QQuickItem *visual(QQuickItem *root, const QString &name) {
  if (!root)
    return nullptr;
  if (root->objectName() == name)
    return root;
  for (auto *child : root->childItems())
    if (auto *found = visual(child, name))
      return found;
  return nullptr;
}
bool privateDirectory(const QString &path) {
  const QFileInfo info(path);
  if (!info.isAbsolute() || !info.isDir() || info.isSymLink() ||
      info.canonicalFilePath() != QDir::cleanPath(path))
    return false;
#ifdef Q_OS_UNIX
  struct stat status{};
  const auto bytes = QFile::encodeName(path);
  return ::lstat(bytes.constData(), &status) == 0 && S_ISDIR(status.st_mode) &&
         status.st_uid == ::getuid() && (status.st_mode & 0077) == 0;
#else
  return true; // Unix ownership gates are separately exercised on Unix runners.
#endif
}
// The kept look as the settings file holds it: the text after "glasshouse=" in its
// [appearance] group, or "" when there is none. The file itself, read as text, so a value
// still held only in memory does not count. It needs no running app, so main can read it again
// after the app has quit.
QString keptLookOnDisk() {
  QSettings where(QSettings::IniFormat, QSettings::UserScope, "ElixirMedia",
                  "Elixir");
  QFile file(where.fileName());
  if (!file.open(QIODevice::ReadOnly | QIODevice::Text))
    return QString();
  bool inGroup = false;
  for (const auto &raw : QString::fromUtf8(file.readAll()).split('\n')) {
    const auto line = raw.trimmed();
    if (line.startsWith('['))
      inGroup = line == "[appearance]";
    else if (inGroup && line.startsWith("glasshouse="))
      return line.mid(QString("glasshouse=").size());
  }
  return QString();
}
} // namespace

class FullApplicationMarketplaceTests final : public QObject {
  Q_OBJECT
private slots:
  void initTestCase() {
    QVERIFY(until(
        [&] {
          for (auto *candidate : QGuiApplication::topLevelWindows())
            if (candidate->objectName() == "elixirApplication")
              window = qobject_cast<QQuickWindow *>(candidate);
          return window != nullptr;
        },
        5000));
    window->resize(1280, 1000);
    window->requestActivate();
    QVERIFY(QTest::qWaitForWindowExposed(window));
    QVERIFY(QTest::qWaitForWindowActive(window));
    auto *engine = qmlEngine(window);
    QVERIFY(engine && engine->rootContext());
    const auto context = engine->rootContext();
    client = qobject_cast<ApiClient *>(
        context->contextProperty("apiClient").value<QObject *>());
    session = qobject_cast<SessionManager *>(
        context->contextProperty("sessionManager").value<QObject *>());
    QVERIFY(client && session);
    // These MUST be the objects assembled by main.cpp, not replacements.
    for (const auto *name :
         {"controlPlaneClient", "libraryModel", "playerController",
          "serverDiscovery", "liveApiClient", "liveCatalogModel",
          "livePlayerController"})
      QVERIFY(context->contextProperty(QString::fromLatin1(name))
                  .value<QObject *>());
    QCOMPARE(client->baseUrl(), fixture.server);
    QCOMPARE(session->baseUrl(), fixture.server);
    QVERIFY(client->authToken().isEmpty() && !client->hasRefreshToken());
    QVERIFY(session->authToken().isEmpty() && !session->hasRefreshToken());
    QVERIFY(fixture.vault->reads > 0 && fixture.vault->values.isEmpty());
    QVERIFY(privateDirectory(fixture.privateRoot));
    QCOMPARE(currentPage(), QString("connectView"));
    QVERIFY(item("connectAccountEmail") && item("connectAccountPassword") &&
            item("connectSignIn"));
    QVERIFY(client->marketplaceSearchResults().isEmpty());
    QVERIFY(!item("communityMarketplaceCard"));
  }

  void offline_real_bootstrap_is_credential_isolated() {
    QVERIFY(until([&] { return !window->grabWindow().isNull(); }, 5000));
    // Observe an actual event-loop turn, rather than approving startup solely
    // from successful QML construction before deferred work runs.
    QTest::qWait(100);
    QCOMPARE(currentPage(), QString("connectView"));
    QVERIFY(client->authToken().isEmpty() && !client->hasRefreshToken());
    QVERIFY(client->marketplaceSearchResults().isEmpty());
    QVERIFY(fixture.vault->values.isEmpty());
    QVERIFY(until([&] { return navigationIdle(); }, 5000));
    const auto diagnostic = setupState(
        {{"phase", "https://private.invalid/secret"},
         {"preparation",
          QVariantMap{{"phase", "credential"}, {"examined", -9}}},
         {"token", "private-token"},
         {"pending", 999999}},
        {{"runtime_status", "192.0.2.1"}, {"credentials", "private-token"}},
        99);
    QCOMPARE(diagnostic.value("phase").toString(), QString("unknown"));
    QCOMPARE(diagnostic.value("preparation_phase").toString(),
             QString("unknown"));
    QCOMPARE(diagnostic.value("runtime_status").toString(), QString("unknown"));
    QCOMPARE(diagnostic.value("examined").toInt(), 0);
    QCOMPARE(diagnostic.value("pending").toInt(), 20);
    QCOMPARE(diagnostic.value("checked_listings").toInt(), 20);
    const auto serialized =
        QJsonDocument(diagnostic).toJson(QJsonDocument::Compact);
    QVERIFY(!serialized.contains("private") &&
            !serialized.contains("192.0.2.1"));
    // Test the click helper against pending Layout polish in the real window,
    // without credentials, fake marketplace authority or network actions.
    QQmlComponent geometry(qmlEngine(window));
    geometry.setData(R"QML(
      import QtQuick 6.5
      import QtQuick.Controls 6.5
      import QtQuick.Layouts 6.5
      Item {
        anchors.fill: parent
        property int presses: 0
        ColumnLayout {
          anchors.fill: parent
          Item { Layout.fillHeight: true }
          RowLayout {
            Layout.fillWidth: true
            Item { Layout.fillWidth: true }
            Button {
              objectName: "fixtureGeometryButton"; text: "Geometry fixture"
              onClicked: parent.parent.parent.presses++
            }
            Item { Layout.fillWidth: true }
          }
          Item { Layout.fillHeight: true }
        }
      }
    )QML",
                     QUrl("qualification:/click-geometry.qml"));
    QVERIFY(until([&] { return geometry.status() != QQmlComponent::Loading; },
                  5000));
    QVERIFY2(geometry.isReady(), qPrintable(geometry.errorString()));
    auto *geometryRoot =
        qobject_cast<QQuickItem *>(geometry.createWithInitialProperties(
            {{"parent", QVariant::fromValue(currentPageItem())}}));
    QVERIFY(geometryRoot);
    // A resize invalidates Layout coordinates. The helper must paint BEFORE
    // mapping the new click point, then receive the actual button signal.
    window->resize(960, 720);
    QVERIFY(click("fixtureGeometryButton"));
    QCOMPARE(geometryRoot->property("presses").toInt(), 1);
    delete geometryRoot;
  }

  // Started with nothing kept: the new look, one frame, nothing said, and nothing written
  // that could name the classic look. (The window's settings store their own default, the new
  // look, about half a second after a start with nothing kept; that is all that may appear.)
  void offline_no_stored_look_starts_in_the_new_look() {
    QVERIFY(fixture.defaultLook);
    auto *frame = window->property("frame").value<QObject *>();
    QVERIFY(frame);
    QCOMPARE(frame->objectName(), QString("glasshouseFrame"));
    QCOMPARE(window->property("framesBuilt").toInt(), 1);
    QCOMPARE(currentPage(), QString("connectView"));
    QVERIFY(!window->property("lookRetired").toBool());
    QVERIFY(toastText(frame) != retiredSentence());
    QTest::qWait(100);
    QCOMPARE(window->property("framesBuilt").toInt(), 1);
    // Past the half second in which the settings store what they hold.
    QTest::qWait(700);
    const auto kept = keptOnDisk();
    QVERIFY2(kept.isEmpty() || kept == "true", qPrintable(kept));
    QVERIFY(!stored().isValid() || stored().toBool());
    QVERIFY(toastText(frame) != retiredSentence());
  }

  // Started with the classic look still kept from an earlier version: the new look is built,
  // once, the person is told the classic look has been retired, and the kept value is written
  // back as the new look so that the next start says nothing.
  void offline_kept_classic_starts_the_new_look_and_says_so_once() {
    QVERIFY(fixture.keptClassic);
    // The settings file first, before anything in this test waits: the value written back
    // must already be in the file, not held in memory to be stored later.
    const auto kept = keptOnDisk();
    auto *frame = window->property("frame").value<QObject *>();
    QVERIFY(frame);
    QCOMPARE(frame->objectName(), QString("glasshouseFrame"));
    QCOMPARE(window->property("framesBuilt").toInt(), 1);
    QCOMPARE(currentPage(), QString("connectView"));
    QVERIFY(window->property("lookRetired").toBool());
    QCOMPARE(kept, QString("true"));
    // The person is signed out, so the sign-in page is in front. The sentence must be SEEN
    // there: the toast showing, visible, fully risen and wholly inside the window, while the
    // sign-in page is still in front. Its text alone is not enough, as the text stays after
    // the toast has left. Checked before this test waits for anything else, because the toast
    // stays seven seconds from when the frame was told, at the start; the time since the start
    // is in every message, so a test that came too late fails and says so rather than passing.
    expectRetiredSentenceSeenOverSignIn(frame);
    QTest::qWait(100);
    QCOMPARE(window->property("framesBuilt").toInt(), 1);
    // What the frame was handed, and what it said. The toast's text stays after the toast
    // has left, so this does not race the time it is shown.
    QVERIFY(frame->property("lookRetired").toBool());
    QCOMPARE(toastText(frame), retiredSentence());
  }

  // Started with the new look kept, as the start after the one that told the person: the
  // new look, one frame, and not a word about the classic look.
  void offline_kept_new_look_starts_without_a_word() {
    QVERIFY(!fixture.keptClassic && !fixture.defaultLook);
    auto *frame = window->property("frame").value<QObject *>();
    QVERIFY(frame);
    QCOMPARE(frame->objectName(), QString("glasshouseFrame"));
    QCOMPARE(window->property("framesBuilt").toInt(), 1);
    QVERIFY(!window->property("lookRetired").toBool());
    QVERIFY(!frame->property("lookRetired").toBool());
    QVERIFY(toastText(frame) != retiredSentence());
    QCOMPARE(keptOnDisk(), QString("true"));
  }

  // The frame cannot be built: the window says so in plain words, clear of the title strip,
  // can still be moved, stays open, and writes nothing, so that a person who still had the
  // classic look kept is told at the next start whose frame is built.
  void offline_a_frame_that_cannot_be_built_says_so() {
    QVERIFY(!fixture.keptClassic && !fixture.defaultLook);
    auto *engine = qmlEngine(window);
    QVERIFY(engine);
    QSignalSpy exits(engine, &QQmlEngine::exit);
    QSignalSpy quits(engine, &QQmlEngine::quit);
    auto *loader = visual(window->contentItem(), "frameLoader");
    QVERIFY(loader);
    // As a start that found the classic look kept would stand.
    {
      QSettings preferences(QSettings::IniFormat, QSettings::UserScope,
                            "ElixirMedia", "Elixir");
      preferences.setFallbacksEnabled(false);
      preferences.setValue("appearance/glasshouse", false);
      preferences.sync();
      QCOMPARE(preferences.status(), QSettings::NoError);
    }
    QCOMPARE(keptOnDisk(), QString("false"));
    QVERIFY(window->setProperty("lookRetired", true));
    // A frame file that is not among the app's resources.
    QVERIFY(loader->setProperty(
        "source", QUrl("qrc:/qml/glasshouse/NoSuchFrame.qml")));
    QVERIFY(until([&] { return window->property("frameFailed").toBool(); },
                  5000));
    QVERIFY(!window->property("frame").value<QObject *>());
    auto *words = visual(window->contentItem(), "frameFaultWords");
    QVERIFY(words);
    QVERIFY(words->isVisible());
    QCOMPARE(words->property("text").toString(),
             QString("Elixir can't open its window. Install Elixir again."));
    auto *detail = visual(window->contentItem(), "frameFaultDetail");
    QVERIFY(detail);
    QVERIFY(detail->isVisible());
    QVERIFY2(detail->property("text").toString().contains("NoSuchFrame.qml"),
             qPrintable(detail->property("text").toString()));
    const auto inset = window->property("titleBarInset").toReal();
    QVERIFY(words->mapToScene(QPointF(0, 0)).y() >= inset);
    QCOMPARE(window->title(), QString("Elixir"));
    auto *drag = visual(window->contentItem(), "frameFaultDrag");
    QVERIFY(drag);
    QVERIFY(drag->isVisible());
    QCOMPARE(drag->height(), inset);
    // Past the half second in which a cached settings write would be stored.
    QTest::qWait(700);
    QVERIFY(window->isVisible());
    QVERIFY(exits.isEmpty() && quits.isEmpty());
    QCOMPARE(keptOnDisk(), QString("false"));
  }

private:
  static QString retiredSentence() {
    return QStringLiteral("The classic look has been retired.");
  }
  // The frame's toast holds the sentence and can be seen over the sign-in page: showing,
  // visible, fully risen (wholly opaque and no longer moving) and wholly inside the window.
  void expectRetiredSentenceSeenOverSignIn(QObject *frame) {
    const auto late = [] {
      return QByteArray("; looked ") +
             QByteArray::number(fixture.sinceStart.elapsed()) +
             " ms after the app was started, and the toast stays 7000 ms";
    };
    auto *host = frame->property("toastHost").value<QObject *>();
    QVERIFY(host);
    QVERIFY2(host->property("showing").toBool(),
             (QByteArray("the toast is not showing") + late()).constData());
    auto *hostItem = qobject_cast<QQuickItem *>(host);
    QVERIFY(hostItem);
    auto *toast = visual(hostItem, "glasshouseToast");
    QVERIFY(toast);
    QCOMPARE(toast->property("text").toString(), retiredSentence());
    // Fully risen: wholly opaque, inside the window, and in the same place on two looks a
    // frame apart (its rise is animated, and the window was resized at the start).
    qreal lastY = -1e9;
    const auto risen = [&] {
      const auto box = toast->mapRectToScene(
          QRectF(0, 0, toast->width(), toast->height()));
      const bool still = qFuzzyCompare(1.0 + box.y(), 1.0 + lastY);
      lastY = box.y();
      return toast->isVisible() && toast->opacity() == 1.0 && still &&
             box.width() > 0 && box.height() > 0 && box.left() >= 0 &&
             box.top() >= 0 && box.right() <= window->width() &&
             box.bottom() <= window->height();
    };
    const bool seen = until(risen, 2000);
    const auto box = toast->mapRectToScene(
        QRectF(0, 0, toast->width(), toast->height()));
    const auto where = QByteArray(" (visible ") +
                       (toast->isVisible() ? "yes" : "no") + ", opacity " +
                       QByteArray::number(toast->opacity()) + ", at " +
                       QByteArray::number(box.x()) + "," +
                       QByteArray::number(box.y()) + " size " +
                       QByteArray::number(box.width()) + "x" +
                       QByteArray::number(box.height()) + " in a window " +
                       QByteArray::number(window->width()) + "x" +
                       QByteArray::number(window->height()) + ")";
    QVERIFY2(seen, (QByteArray("the toast with the sentence never stood fully "
                               "risen and wholly inside the window") +
                    where + late())
                       .constData());
    QVERIFY2(host->property("showing").toBool(),
             (QByteArray("the toast left before it was seen") + late())
                 .constData());
    QCOMPARE(currentPage(), QString("connectView"));
  }
  // The words of the frame's toast, shown or last shown.
  static QString toastText(QObject *frame) {
    auto *host = frame ? frame->property("toastHost").value<QObject *>() : nullptr;
    return host ? host->property("text").toString() : QString();
  }
  // The kept look as this process's settings reader sees it.
  static QVariant stored() {
    QSettings preferences(QSettings::IniFormat, QSettings::UserScope,
                          "ElixirMedia", "Elixir");
    preferences.setFallbacksEnabled(false);
    return preferences.value("appearance/glasshouse");
  }
  // The kept look as the settings file holds it, read as text (keptLookOnDisk above).
  QString keptOnDisk() const { return keptLookOnDisk(); }
  bool navigationIdle() const {
    const auto *stack = window->property("navigationStack").value<QObject *>();
    return stack && !stack->property("busy").toBool();
  }
  QQuickItem *currentPageItem() const {
    auto *stack = window->property("navigationStack").value<QObject *>();
    return stack ? qobject_cast<QQuickItem *>(
                       stack->property("currentItem").value<QObject *>())
                 : nullptr;
  }
  QQuickItem *item(const QString &name) const {
    // StackView retains earlier pages, sometimes during transitions. Resolve
    // page controls only inside the actual current page, never a duplicate in
    // an inactive Extensions/Settings instance behind it. Sidebar is shared.
    return visual(name.startsWith("navigation_") ? window->contentItem()
                                                 : currentPageItem(),
                  name);
  }
  QString currentPage() const {
    auto *page = currentPageItem();
    return page ? page->objectName() : QString();
  }
  bool click(const QString &name) {
    // Session replies can precede Qt.callLater/polish in the real setup parent.
    // Wait for the SAME control to become interactive; do not invoke its signal
    // directly or change its enabled/visible state to manufacture a click.
    QQuickItem *target = nullptr;
    if (!until(
            [&] {
              target = item(name);
              return navigationIdle() && target && target->isVisible() &&
                     target->isEnabled() && target->width() > 0 &&
                     target->height() > 0;
            },
            5000)) {
      const auto *setup = item("marketplaceSetupView");
      qWarning().noquote()
          << QJsonDocument(
                 QJsonObject{{"stage", "full_app_control_not_interactive"},
                             {"control", name},
                             {"navigation_idle", navigationIdle()},
                             {"present", target != nullptr},
                             {"visible", target && target->isVisible()},
                             {"enabled", target && target->isEnabled()},
                             {"application_active",
                              QGuiApplication::applicationState() ==
                                  Qt::ApplicationActive},
                             {"setup_offered",
                              setup && setup->property("offered").toBool()},
                             {"setup_active",
                              setup && setup->property("active").toBool()},
                             {"setup_can_manage",
                              setup && setup->property("canManage").toBool()}})
                 .toJson(QJsonDocument::Compact);
      return false;
    }
    int depth = 0;
    for (auto *parent = target->parentItem(); parent && depth++ < 32;
         parent = parent->parentItem()) {
      if (!parent->property("contentY").isValid() ||
          !parent->property("contentHeight").isValid())
        continue;
      const auto rect = target->mapRectToItem(parent, target->boundingRect());
      if (rect.top() < 0 || rect.bottom() > parent->height()) {
        const auto maximum =
            std::max(0.0, parent->property("contentHeight").toDouble() -
                              parent->height());
        parent->setProperty("contentY",
                            std::clamp(parent->property("contentY").toDouble() +
                                           rect.top() - 24.0,
                                       0.0, maximum));
        QCoreApplication::processEvents(QEventLoop::AllEvents, 10);
      }
    }
    // Layout polish may move the target; never map before this actual paint.
    if (window->grabWindow().isNull())
      return false;
    const auto point =
        target->mapToScene(QPointF(target->width() / 2, target->height() / 2))
            .toPoint();
    if (!QRect(QPoint(), window->size()).contains(point))
      return false;
    QSignalSpy clicked(target, SIGNAL(clicked()));
    if (!clicked.isValid())
      return false;
    QTest::mouseClick(window, Qt::LeftButton, Qt::NoModifier, point, 0);
    if (until([&] { return !clicked.isEmpty(); }, 1000))
      return true;
    return false;
  }
  QQuickWindow *window = nullptr;
  ApiClient *client = nullptr;
  SessionManager *session = nullptr;
};

namespace {
void scheduleTests() {
  QTimer::singleShot(0, QCoreApplication::instance(), [] {
    FullApplicationMarketplaceTests tests;
    QStringList arguments{QStringLiteral("elixir-marketplace-full-app-tests")};
    if (fixture.keptClassic)
      arguments << QStringLiteral(
          "offline_kept_classic_starts_the_new_look_and_says_so_once");
    else if (fixture.defaultLook)
      arguments << QStringLiteral(
          "offline_no_stored_look_starts_in_the_new_look");
    else
      arguments << QStringLiteral("offline_real_bootstrap_is_credential_isolated")
                << QStringLiteral("offline_kept_new_look_starts_without_a_word")
                << QStringLiteral("offline_a_frame_that_cannot_be_built_says_so");
    QCoreApplication::exit(QTest::qExec(&tests, arguments));
  });
}
} // namespace
Q_COREAPP_STARTUP_FUNCTION(scheduleTests)

int main(int argc, char *argv[]) {
  if (argc != 2 || (QByteArray(argv[1]) != "--offline" &&
                    QByteArray(argv[1]) != "--offline-kept-classic" &&
                    QByteArray(argv[1]) != "--offline-default-look"))
    return 2;
  // --offline-kept-classic is --offline with the classic look kept from an earlier version;
  // --offline-default-look is --offline with no look kept, so the app's own default shows.
  fixture.keptClassic = QByteArray(argv[1]) == "--offline-kept-classic";
  fixture.defaultLook = QByteArray(argv[1]) == "--offline-default-look";
  // Inherited production automation must never override the explicit fixture
  // URL or introduce real credentials/playback into this test process.
  const auto environment = QProcessEnvironment::systemEnvironment();
  for (const auto &key : environment.keys())
    if ((key.startsWith("ELIXIR_CLIENT_") ||
         key.startsWith("ELIXIR_PLAYBACK_")) &&
        !environment.value(key).isEmpty())
      return 2;
#ifdef Q_OS_UNIX
  ::umask(0077);
#endif
  QTemporaryDir settings;
  if (!settings.isValid())
    return 2;
  settings.setAutoRemove(false); // Retain diagnostics, including failed runs.
  fixture.privateRoot = QFileInfo(settings.path()).canonicalFilePath();
  if (!privateDirectory(fixture.privateRoot))
    return 2;
  QSettings::setDefaultFormat(QSettings::IniFormat);
  QSettings::setPath(QSettings::IniFormat, QSettings::UserScope,
                     fixture.privateRoot);
  QSettings::setPath(QSettings::IniFormat, QSettings::SystemScope,
                     fixture.privateRoot + "/system");
  QSettings preferences(QSettings::IniFormat, QSettings::UserScope,
                        "ElixirMedia", "Elixir");
  preferences.setFallbacksEnabled(false);
  preferences.setValue("session/baseUrl", fixture.server);
  preferences.setValue("session/registryUrl", fixture.server);
  // Every run but the default-look one keeps what an earlier version would have kept: the new
  // look for --offline, the classic look for --offline-kept-classic.
  if (!fixture.defaultLook)
    preferences.setValue("appearance/glasshouse", !fixture.keptClassic);
  preferences.sync();
  if (preferences.status() != QSettings::NoError)
    return 2;
  std::fprintf(stdout, "ELIXIR_MARKETPLACE_FULL_APPLICATION_DIAGNOSTICS %s\n",
               QFile::encodeName(fixture.privateRoot).constData());
  std::fflush(stdout);
  int applicationArgc = 1;
  char *applicationArgv[] = {argv[0], nullptr};
  fixture.sinceStart.start();
  const int result = runClientApplication(applicationArgc, applicationArgv,
                                          {fixture.vault, fixture.privateRoot});
  // A start that found the classic look kept tells the person once, and writes the new look
  // back. The test slot saw that write straight after the frame was built; the file must still
  // say the new look now that the app has quit and everything it held in memory is gone, or the
  // next start would tell the person again.
  if (fixture.keptClassic) {
    const auto kept = keptLookOnDisk();
    if (kept != QStringLiteral("true")) {
      std::fprintf(stderr,
                   "FAIL: after the app quit, the settings file keeps the look as "
                   "\"%s\" instead of \"true\", so the next start would say "
                   "\"The classic look has been retired.\" again.\n",
                   kept.isEmpty() ? "(nothing)" : kept.toUtf8().constData());
      std::fflush(stderr);
      return result != 0 ? result : 1;
    }
  }
  return result;
}

#include "FullApplicationMarketplaceTests.moc"
