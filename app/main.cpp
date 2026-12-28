// Skype 6 for Mac, again: a Qt Quick window over dialtone-core (Serein's Discord core).
// The pictures, sounds, fonts and the chat style come from the user's own copy of Skype 6.1
// (../assets, ../chat-style, put there by setup.sh; not part of this repository).

#include "core.hpp"
#include "phone.hpp"

#include <QDir>
#include <QFile>
#include <QFontDatabase>
#include <QGuiApplication>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QIcon>
#include <QQuickImageProvider>
#include <QQuickWindow>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QUrl>
#ifdef DIALTONE_WEB_CHAT
#include <QtWebEngineQuick/qtwebenginequickglobal.h>
#endif

// "image://theme/NAME": the desktop's icon theme (Sea Lion's set), e.g. for the Preferences panes
class ThemeIconProvider : public QQuickImageProvider
{
  public:
    ThemeIconProvider() : QQuickImageProvider(QQuickImageProvider::Pixmap) {}
    QPixmap requestPixmap(const QString& name, QSize* size, const QSize& requested) override
    {
        const QSize wanted = requested.isEmpty() ? QSize(64, 64) : requested;
        const QPixmap drawn = QIcon::fromTheme(name).pixmap(wanted);
        if (size)
            *size = drawn.size();
        return drawn;
    }
};

int main(int argc, char** argv)
{
#ifdef DIALTONE_WEB_CHAT
    // must come before the application exists
    QtWebEngineQuick::initialize();
    const bool webChat = true;
#else
    const bool webChat = false;
#endif
    QGuiApplication app(argc, argv);
    // letters drawn by the system (FreeType) and not from the scaled shapes Qt Quick keeps for the
    // graphics card: those come out soft at 11 to 13 pixels
    QQuickWindow::setTextRenderType(QQuickWindow::NativeTextRendering);
    // closing the window leaves Skype in the menu bar; Quit (or the status item) ends it
    QGuiApplication::setQuitOnLastWindowClosed(false);
    QGuiApplication::setApplicationName(QStringLiteral("Dialtone"));
    QGuiApplication::setOrganizationName(QStringLiteral("Mavernix"));
    QGuiApplication::setDesktopFileName(QStringLiteral("dialtone"));

    // one Skype: started again (from the Dock, with this one in the menu bar), it shows the
    // running one's window and leaves. Test pictures (DIALTONE_SHOT) run alongside.
    const bool testing = !qEnvironmentVariableIsEmpty("DIALTONE_SHOT");
    QDBusConnection bus = QDBusConnection::sessionBus();
    if (!testing && !bus.registerService(QStringLiteral("org.mavernix.Dialtone")))
    {
        bus.call(QDBusMessage::createMethodCall(QStringLiteral("org.mavernix.Dialtone"), QStringLiteral("/Dialtone"),
                     QStringLiteral("org.mavernix.Dialtone"), QStringLiteral("Activate")),
            QDBus::Block, 3000);
        return 0;
    }

    const QDir project(dataFolder());
    for (const QString& font : QDir(project.filePath(QStringLiteral("assets/fonts"))).entryList({QStringLiteral("*.ttf"), QStringLiteral("*.ttc"), QStringLiteral("*.dfont")}))
        QFontDatabase::addApplicationFont(project.filePath(QStringLiteral("assets/fonts/") + font));

    // the desktop theme's icons when nothing has chosen a theme (testing outside the session)
    const QDir mavernixIcons(QDir::homePath() + QStringLiteral("/.local/share/mavernix/themes/sea-lion/share/icons"));
    // (always Sea Lion's: Skype's Preferences take its General/Advanced pictures from it)
    if (mavernixIcons.exists())
    {
        QIcon::setThemeSearchPaths(QIcon::themeSearchPaths() << mavernixIcons.path());
        QIcon::setThemeName(QStringLiteral("SeaLion"));
    }

    Core core;
    // (made before the engine, so it outlives the QML that reads it)
    Phone phone;
    QQmlApplicationEngine engine;
    if (!testing)
        bus.registerObject(QStringLiteral("/Dialtone"), &core, QDBusConnection::ExportScriptableSlots);
    // Qt.quit() (Quit Skype, and the test pictures) ends it, now that closing windows does not
    // (exit, not quit: quit asks the windows first, and the main window only hides)
    QObject::connect(&engine, &QQmlApplicationEngine::quit, &app, [] { QCoreApplication::exit(0); }, Qt::QueuedConnection);
    engine.addImageProvider(QStringLiteral("theme"), new ThemeIconProvider);
    engine.rootContext()->setContextProperty(QStringLiteral("core"), &core);
    engine.rootContext()->setContextProperty(QStringLiteral("phone"), &phone);
    engine.rootContext()->setContextProperty(QStringLiteral("projectUrl"),
                                             QUrl::fromLocalFile(project.absolutePath() + QLatin1Char('/')));
    engine.rootContext()->setContextProperty(QStringLiteral("webChat"), webChat);
#ifdef DIALTONE_SKYPE_NAME
    engine.rootContext()->setContextProperty(QStringLiteral("skypeBuild"), true);
#else
    engine.rootContext()->setContextProperty(QStringLiteral("skypeBuild"), false);
#endif
    // for trying things out: DIALTONE_SHOT=file saves the window a few seconds after it opens
    engine.rootContext()->setContextProperty(QStringLiteral("shotPath"), qEnvironmentVariable("DIALTONE_SHOT"));
    // and DIALTONE_OPEN=channel opens that conversation once signed in
    engine.rootContext()->setContextProperty(QStringLiteral("openOnStart"), qEnvironmentVariable("DIALTONE_OPEN"));
    // DIALTONE_PAGE=home|contacts|history opens that page; DIALTONE_SHOT_WINDOW=prefs|incoming|notification
    // makes DIALTONE_SHOT picture that window instead (with made-up content for the latter two)
    engine.rootContext()->setContextProperty(QStringLiteral("startPage"), qEnvironmentVariable("DIALTONE_PAGE"));
    engine.rootContext()->setContextProperty(QStringLiteral("shotWindow"), qEnvironmentVariable("DIALTONE_SHOT_WINDOW"));
    // without the pictures setup.sh takes from Skype there is nothing to show: say what to do
    if (!QFile::exists(project.filePath(QStringLiteral("assets/emoticons.json"))))
    {
        engine.load(QUrl::fromLocalFile(project.filePath(QStringLiteral("app/qml/Missing.qml"))));
        return engine.rootObjects().isEmpty() ? 1 : app.exec();
    }
    engine.load(QUrl::fromLocalFile(project.filePath(QStringLiteral("app/qml/Main.qml"))));
    if (engine.rootObjects().isEmpty())
        return 1;
    core.send({{QStringLiteral("cmd"), QStringLiteral("restore")}});
    return app.exec();
}
