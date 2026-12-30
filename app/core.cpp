#include "core.hpp"

#include <LayerShellQt/Window>
#include <QWindow>
#include <QAudioSink>
#include <QAudioSource>
#include <QBuffer>
#include <QMediaDevices>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusObjectPath>
#include <QRandomGenerator>
#include <QUrl>
#include <QClipboard>
#include <QGuiApplication>
#include <QImage>
#include <QMimeData>

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSaveFile>
#include <QStandardPaths>
#include <QTimer>
#include <QDateTime>
#include <cstdio>
#include <cmath>

// what the core says, for finding out why something didn't work: ~/.cache/dialtone/core.log
// (its events, with the QR picture left out, and its own messages; never what is typed)
static void note(const QByteArray& text)
{
    static QFile file;
    if (!file.isOpen())
    {
        const QString folder = QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + QStringLiteral("/dialtone");
        QDir().mkpath(folder);
        file.setFileName(folder + QStringLiteral("/core.log"));
        if (!file.open(QIODevice::Append | QIODevice::Text))
            return;
    }
    QByteArray line = text;
    const qsizetype svg = line.indexOf("\"svg\"");
    if (svg >= 0)
        line = line.left(svg) + "\"svg\":\"…\"}";
    // enough to see what happened, not whole conversations
    if (line.size() > 300)
        line = line.left(300) + "…";
    file.write(QDateTime::currentDateTime().toString(QStringLiteral("HH:mm:ss ")).toUtf8() + line.trimmed() + '\n');
    file.flush();
}

QString dataFolder()
{
    const QString chosen = qEnvironmentVariable("DIALTONE_DATA");
    if (!chosen.isEmpty())
        return chosen;
    // a package without Skype's files: dialtone-setup put them in the user's own folder, beside
    // links to the package's app and data
    const QString made = QStringLiteral("/assets/emoticons.json");
    const QString own = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/dialtone");
    if (!QFile::exists(QStringLiteral(DIALTONE_PROJECT_DIR) + made) && QFile::exists(own + made))
        return own;
    return QStringLiteral(DIALTONE_PROJECT_DIR);
}

// dialtone-core: DIALTONE_CORE if set, else the release build in the project's Serein tree,
// else one on PATH
static QString corePath()
{
    const QString chosen = qEnvironmentVariable("DIALTONE_CORE");
    if (!chosen.isEmpty())
        return chosen;
    if (QFile::exists(QStringLiteral(DIALTONE_CORE_FILE)))
        return QStringLiteral(DIALTONE_CORE_FILE);
    // the newer of the quick development build (profile "fast") and the release build
    QString newest;
    for (const char* profile : {"fast", "release"})
    {
        const QString built = QStringLiteral(DIALTONE_PROJECT_DIR "/core/serein/target/") + QLatin1String(profile) + QStringLiteral("/dialtone-core");
        if (QFile::exists(built) && (newest.isEmpty() || QFileInfo(built).lastModified() > QFileInfo(newest).lastModified()))
            newest = built;
    }
    if (!newest.isEmpty())
        return newest;
    return QStandardPaths::findExecutable(QStringLiteral("dialtone-core"));
}

Core::Core(QObject* parent) : QObject(parent)
{
    // what the core says on stderr goes to the log
    connect(&process, &QProcess::readyReadStandardError, this, [this]() {
        for (const QByteArray& line : process.readAllStandardError().split('\n'))
            if (!line.trimmed().isEmpty())
                note("core: " + line);
    });
    connect(&process, &QProcess::readyReadStandardOutput, this, &Core::readLines);
    connect(&process, &QProcess::stateChanged, this, &Core::runningChanged);
    connect(&process, &QProcess::finished, this, [this](int code, QProcess::ExitStatus status) {
        if (closing)
            return;
        std::fprintf(stderr, "dialtone: the core stopped (%d, %s)\n", code,
                     status == QProcess::CrashExit ? "crashed" : "exited");
        note(QByteArray("the core stopped: ") + (status == QProcess::CrashExit ? "crashed" : "exited ") + QByteArray::number(code));
        emit event({{QStringLiteral("event"), QStringLiteral("core_stopped")}});
        // started again after a moment, a little later each time it keeps stopping
        const int delay = qMin(30000, 1000 * (1 << qMin(restarts, 5)));
        ++restarts;
        QTimer::singleShot(delay, this, [this]() {
            start();
            send({{QStringLiteral("cmd"), QStringLiteral("restore")}});
        });
    });
    start();
}

Core::~Core()
{
    closing = true;
    process.closeWriteChannel();
    if (!process.waitForFinished(2000))
        process.kill();
}

void Core::start()
{
    const QString path = corePath();
    if (path.isEmpty())
    {
        std::fprintf(stderr, "dialtone: dialtone-core was not found (set DIALTONE_CORE)\n");
        return;
    }
    process.start(path, {});
    process.waitForStarted(5000);
}

void Core::send(const QVariantMap& command)
{
    if (process.state() != QProcess::Running)
        return;
    process.write(QJsonDocument(QJsonObject::fromVariantMap(command)).toJson(QJsonDocument::Compact) + '\n');
}

void Core::readLines()
{
    unread += process.readAllStandardOutput();
    qsizetype end;
    while ((end = unread.indexOf('\n')) >= 0)
    {
        const QByteArray line = unread.left(end);
        unread.remove(0, end + 1);
        note(line);
        const QJsonDocument document = QJsonDocument::fromJson(line);
        if (document.isObject())
        {
            const QVariantMap map = document.object().toVariantMap();
            // a core that got as far as a session is a working one again
            if (map.value(QStringLiteral("event")) == QLatin1String("ready"))
                restarts = 0;
            emit event(map);
        }
    }
}

QString Core::readText(const QString& relativePath) const
{
    QFile file(QDir(dataFolder()).filePath(relativePath));
    if (!file.open(QIODevice::ReadOnly))
        return {};
    return QString::fromUtf8(file.readAll());
}

void Core::notify(const QString& title, const QString& body, const QString& iconPath) const
{
    QStringList arguments{QStringLiteral("-a"), shownName};
    if (!iconPath.isEmpty())
        arguments << QStringLiteral("-i") << iconPath;
    arguments << title << body;
    QProcess::startDetached(QStringLiteral("notify-send"), arguments);
}

void Core::speak(const QString& text) const
{
    if (!text.trimmed().isEmpty())
        QProcess::startDetached(QStringLiteral("spd-say"), {QStringLiteral("--"), text.left(200)});
}

void Core::placeLayer(QObject* window, int right, int top) const
{
    auto* surface = qobject_cast<QWindow*>(window);
    if (surface == nullptr)
        return;
    if (auto* layer = LayerShellQt::Window::get(surface))
        layer->setMargins(QMargins(0, qMax(0, top), qMax(0, right), 0));
}

void Core::copy(const QString& text) const
{
    QGuiApplication::clipboard()->setText(text);
}

QString Core::clipboardPicture()
{
    const QMimeData* held = QGuiApplication::clipboard()->mimeData();
    if (held == nullptr || !held->hasImage() || !held->text().trimmed().isEmpty())
        return {};
    const QImage picture = qvariant_cast<QImage>(held->imageData());
    if (picture.isNull())
        return {};
    if (!pictureFolder)
        pictureFolder = std::make_unique<QTemporaryDir>();
    if (!pictureFolder->isValid())
    {
        note("pasted picture: " + pictureFolder->errorString().toUtf8());
        return {};
    }
    const QString path = pictureFolder->filePath(QStringLiteral("picture-%1.png")
        .arg(QDateTime::currentDateTime().toString(QStringLiteral("yyyyMMdd-HHmmss-zzz"))));
    return picture.save(path, "PNG") ? path : QString();
}

void Core::dropPicture(const QString& path)
{
    // only what clipboardPicture made
    if (pictureFolder && QFileInfo(path).path() == pictureFolder->path())
        QFile::remove(path);
}

QString Core::logPath() const
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + QStringLiteral("/dialtone/core.log");
}

void Core::chooseFiles(const QString& title)
{
    QDBusConnection bus = QDBusConnection::sessionBus();
    // the answer comes on a Request object named from this token: listen before asking
    const QString token = QStringLiteral("dialtone%1").arg(QRandomGenerator::global()->generate());
    QString sender = bus.baseService().mid(1).replace(QLatin1Char('.'), QLatin1Char('_'));
    const QString requestPath = QStringLiteral("/org/freedesktop/portal/desktop/request/%1/%2").arg(sender, token);
    bus.connect(QStringLiteral("org.freedesktop.portal.Desktop"), requestPath,
                QStringLiteral("org.freedesktop.portal.Request"), QStringLiteral("Response"),
                this, SLOT(portalResponse(uint, QVariantMap)));
    QDBusMessage call = QDBusMessage::createMethodCall(
        QStringLiteral("org.freedesktop.portal.Desktop"), QStringLiteral("/org/freedesktop/portal/desktop"),
        QStringLiteral("org.freedesktop.portal.FileChooser"), QStringLiteral("OpenFile"));
    QVariantMap options;
    options.insert(QStringLiteral("handle_token"), token);
    options.insert(QStringLiteral("multiple"), true);
    options.insert(QStringLiteral("accept_label"), QStringLiteral("Send"));
    call << QString() << title << options;
    const QDBusMessage reply = bus.call(call, QDBus::Block, 5000);
    if (reply.type() == QDBusMessage::ErrorMessage)
    {
        note("file chooser portal: " + reply.errorMessage().toUtf8());
        emit filesChosen({QStringLiteral("!portal")});
    }
}

void Core::portalResponse(uint response, const QVariantMap& results)
{
    QStringList paths;
    if (response == 0)
    {
        for (const QString& uri : results.value(QStringLiteral("uris")).toStringList())
            paths << QUrl(uri).toLocalFile();
    }
    emit filesChosen(paths);
}

static QString autostartFile()
{
    return QStandardPaths::writableLocation(QStandardPaths::ConfigLocation) + QStringLiteral("/autostart/dialtone.desktop");
}

// Name and Icon of a desktop entry's main group, the rest left as it is. Only a file that is
// there is changed, and only when it says something else.
static void renameEntry(const QString& path, const QString& name, const QString& icon)
{
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly))
        return;
    const QString before = QString::fromUtf8(file.readAll());
    file.close();
    QStringList lines = before.split(QLatin1Char('\n'));
    bool main = false;
    for (QString& line : lines)
    {
        if (line.startsWith(QLatin1Char('[')))
            main = line.trimmed() == QLatin1String("[Desktop Entry]");
        else if (main && line.startsWith(QLatin1String("Name=")))
            line = QStringLiteral("Name=") + name;
        else if (main && line.startsWith(QLatin1String("Icon=")))
            line = QStringLiteral("Icon=") + icon;
    }
    const QString after = lines.join(QLatin1Char('\n'));
    if (after == before)
        return;
    QSaveFile out(path);
    if (out.open(QIODevice::WriteOnly))
    {
        out.write(after.toUtf8());
        out.commit();
    }
}

void Core::showAs(const QString& name, const QString& iconPath)
{
    shownName = name;
    shownIcon = iconPath;
    // an AppImage's pictures are gone once it closes, so the desktop's entries stay as they are;
    // a test run (DIALTONE_SHOT) has settings of its own and must not rename the user's launcher
    if (!qEnvironmentVariableIsEmpty("APPIMAGE") || !qEnvironmentVariableIsEmpty("DIALTONE_SHOT"))
        return;
    renameEntry(QStandardPaths::writableLocation(QStandardPaths::ApplicationsLocation) + QStringLiteral("/dialtone.desktop"), name, iconPath);
    renameEntry(autostartFile(), name, iconPath);
}

bool Core::autostart() const
{
    return QFileInfo::exists(autostartFile());
}

void Core::setAutostart(bool on) const
{
    if (!on)
    {
        QFile::remove(autostartFile());
        return;
    }
    QDir().mkpath(QFileInfo(autostartFile()).path());
    // an AppImage starts itself, from wherever it is kept
    const QString image = qEnvironmentVariable("APPIMAGE");
    if (!image.isEmpty())
    {
        QFile file(autostartFile());
        if (file.open(QIODevice::WriteOnly | QIODevice::Text | QIODevice::Truncate))
            file.write(QStringLiteral("[Desktop Entry]\nType=Application\nName=%1\nExec=\"%2\"\n").arg(shownName, image).toUtf8());
        return;
    }
    // the launcher's own entry, so it starts the same program
    const QString launcher = QStandardPaths::locate(QStandardPaths::ApplicationsLocation, QStringLiteral("dialtone.desktop"));
    QFile::remove(autostartFile());
    if (launcher.isEmpty() || !QFile::copy(launcher, autostartFile()))
    {
        QFile file(autostartFile());
        if (file.open(QIODevice::WriteOnly | QIODevice::Text))
            file.write(QStringLiteral("[Desktop Entry]\nType=Application\nName=%1\nExec=%2\n")
                           .arg(shownName, QCoreApplication::applicationFilePath()).toUtf8());
    }
}

// mono 16-bit 48 kHz, the same both ways
static QAudioFormat echoFormat()
{
    QAudioFormat format;
    format.setSampleRate(48000);
    format.setChannelCount(1);
    format.setSampleFormat(QAudioFormat::Int16);
    return format;
}

void Core::echoRecord(int milliseconds)
{
    echoStop();
    echoSound.clear();
    echoLoudest = 0;
    echoSource = new QAudioSource(QMediaDevices::defaultAudioInput(), echoFormat(), this);
    QIODevice* input = echoSource->start();
    if (input == nullptr)
    {
        emit echoRecorded(0);
        return;
    }
    connect(input, &QIODevice::readyRead, this, [this, input] {
        const QByteArray chunk = input->readAll();
        echoSound += chunk;
        const auto* samples = reinterpret_cast<const qint16*>(chunk.constData());
        const qsizetype count = chunk.size() / 2;
        double sum = 0;
        for (qsizetype i = 0; i < count; i++)
            sum += double(samples[i]) * samples[i];
        const double level = count ? qMin(1.0, std::sqrt(sum / count) / 6000.0) : 0;
        echoLoudest = qMax(echoLoudest, level);
        emit echoLevel(level);
    });
    QTimer::singleShot(milliseconds, this, [this] {
        if (echoSource == nullptr)
            return;
        echoSource->stop();
        echoSource->deleteLater();
        echoSource = nullptr;
        emit echoLevel(0);
        emit echoRecorded(echoLoudest);
    });
}

void Core::echoPlay()
{
    if (echoSink != nullptr)
        echoSink->deleteLater();
    delete echoBuffer;
    echoBuffer = new QBuffer(&echoSound, this);
    echoBuffer->open(QIODevice::ReadOnly);
    echoSink = new QAudioSink(QMediaDevices::defaultAudioOutput(), echoFormat(), this);
    connect(echoSink, &QAudioSink::stateChanged, this, [this](QAudio::State state) {
        if (state == QAudio::IdleState && echoSink != nullptr)
        {
            echoSink->stop();
            emit echoPlayed();
        }
    });
    echoSink->start(echoBuffer);
}

void Core::echoStop()
{
    if (echoSource != nullptr)
    {
        echoSource->stop();
        echoSource->deleteLater();
        echoSource = nullptr;
    }
    if (echoSink != nullptr)
    {
        echoSink->disconnect(this);
        echoSink->stop();
        echoSink->deleteLater();
        echoSink = nullptr;
    }
    echoSound.clear();
}

void Core::setBadge(int count) const
{
    QDBusMessage signal = QDBusMessage::createSignal(QStringLiteral("/com/canonical/unity/launcherentry/dialtone"),
        QStringLiteral("com.canonical.Unity.LauncherEntry"), QStringLiteral("Update"));
    QVariantMap properties;
    properties.insert(QStringLiteral("count"), qint64(count));
    properties.insert(QStringLiteral("count-visible"), count > 0);
    signal << QStringLiteral("application://dialtone.desktop") << properties;
    QDBusConnection::sessionBus().send(signal);
}

void Core::Activate()
{
    emit activateRequested();
}
