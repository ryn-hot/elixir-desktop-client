#include <QFile>
#include <QElapsedTimer>
#include <QFont>
#include <QFontDatabase>
#include <QGuiApplication>
#include <QJsonArray>
#include <QJsonDocument>
#include <QQmlContext>
#include <QQmlEngine>
#include <QQuickStyle>
#include <QSettings>
#include <QTemporaryDir>
#include <QUrl>
#include <QtQml>
#include <QtQuickTest/quicktest.h>

#include "backend/LibraryModel.h"

class QmlTestSetup final : public QObject {
  Q_OBJECT

public slots:
  void applicationAvailable() {
    // Settings of the suite's own, made before any QML is loaded: a name that is not the app's,
    // the INI format, and a folder made for this run. A Settings in a test that names no file,
    // as the app's own parts name none, then reads and writes a file in that folder, never this
    // computer's preferences. The folder goes when the run ends.
    if (!settingsFolder.isValid()) {
      qFatal("Unable to make a folder for the tests' settings");
    }
    QCoreApplication::setOrganizationName(QStringLiteral("ElixirClientTests"));
    QCoreApplication::setOrganizationDomain(QStringLiteral("tests.invalid"));
    QCoreApplication::setApplicationName(QStringLiteral("QmlTests"));
    QSettings::setDefaultFormat(QSettings::IniFormat);
    QSettings::setPath(QSettings::IniFormat, QSettings::UserScope,
                       settingsFolder.path());
    QSettings::setPath(QSettings::IniFormat, QSettings::SystemScope,
                       settingsFolder.path() + QStringLiteral("/system"));

    QQuickStyle::setStyle(QStringLiteral("Fusion"));
    QFontDatabase::addApplicationFont(QStringLiteral(":/fonts/OpenSans.ttf"));
    QFontDatabase::addApplicationFont(
        QStringLiteral(":/fonts/OpenSans-Italic.ttf"));
    QGuiApplication::setFont(QFont(QStringLiteral("Open Sans")));
    const QString themePath = QStringLiteral(QUICK_TEST_SOURCE_DIR) +
                              QStringLiteral("/../../src/qml/Theme.qml");
    qmlRegisterSingletonType(QUrl::fromLocalFile(themePath), "Elixir", 1, 0,
                             "Theme");
    // The app hands its one library model to QML by name. A test makes its own, so that the
    // real model, its sorted shelves and the real screens are tested together.
    // KeyedListModel needs no line here: it registers itself wherever it is built in.
    qmlRegisterType<LibraryModel>("Elixir.Testing", 1, 0, "LibraryModel");
  }

  void qmlEngineAvailable(QQmlEngine *engine) {
    QFile golden(QStringLiteral(QUICK_TEST_SOURCE_DIR) +
                 QStringLiteral("/../goldens/live-accessibility-tree.json"));
    if (!golden.open(QIODevice::ReadOnly)) {
      qFatal("Unable to open the Live accessibility golden");
    }
    QJsonParseError parseError;
    const QJsonDocument goldenDocument =
        QJsonDocument::fromJson(golden.readAll(), &parseError);
    if (parseError.error != QJsonParseError::NoError ||
        !goldenDocument.isObject()) {
      qFatal("Unable to parse the Live accessibility golden");
    }
    engine->rootContext()->setContextProperty(
        QStringLiteral("liveAccessibilityGolden"),
        goldenDocument.object().toVariantMap());
    // The folder made for this run, and the file in it where a Settings that names no file
    // keeps its values, so that a test can check them.
    engine->rootContext()->setContextProperty(
        QStringLiteral("testSettingsFolder"),
        QUrl::fromLocalFile(settingsFolder.path() + QStringLiteral("/")));
    engine->rootContext()->setContextProperty(
        QStringLiteral("testSettingsFile"),
        QUrl::fromLocalFile(QSettings().fileName()));
  }

private:
  QTemporaryDir settingsFolder;
};

QUICK_TEST_MAIN_WITH_SETUP(elixir_qml, QmlTestSetup)

#include "QmlTestRunner.moc"
