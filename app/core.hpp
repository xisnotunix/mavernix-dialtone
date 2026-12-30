// The window's side of dialtone-core: runs it, writes its commands and reads its events,
// one JSON object a line, and starts it again if it stops (the window keeps its state;
// the core signs in again with the saved session).

#pragma once

#include <QObject>
#include <QProcess>
#include <QTemporaryDir>
#include <QVariantMap>

#include <memory>

// the folder with app/qml, assets, chat-style and data: DIALTONE_DATA (an AppImage's, unpacked
// where it was started), else the one it was built for
QString dataFolder();

class Core : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.mavernix.Dialtone")
    Q_PROPERTY(bool running READ running NOTIFY runningChanged)

  public:
    explicit Core(QObject* parent = nullptr);
    ~Core() override;

    bool running() const { return process.state() == QProcess::Running; }

    // {"cmd": "...", ...}
    Q_INVOKABLE void send(const QVariantMap& command);
    // a file of the project as text (chat templates), or "" if it can't be read
    Q_INVOKABLE QString readText(const QString& relativePath) const;
    // a notification of the desktop (Notification Center), with a picture file if given
    Q_INVOKABLE void notify(const QString& title, const QString& body, const QString& iconPath) const;
    // says it aloud (speech-dispatcher), for Notifications › Details
    Q_INVOKABLE void speak(const QString& text) const;
    // moves a panel held to the screen's top right corner (layer shell) to this distance from
    // the right and top edges: how the incoming call panel is dragged about
    Q_INVOKABLE void placeLayer(QObject* window, int right, int top) const;
    Q_INVOKABLE void copy(const QString& text) const;
    // a picture on the clipboard (a screenshot, "Copy Image"), written as a PNG into a folder only
    // this user can read: its path, or "" when there is none or there is text to paste.
    // dropPicture takes it away again; what is left goes when Skype ends
    Q_INVOKABLE QString clipboardPicture();
    Q_INVOKABLE void dropPicture(const QString& path);
    Q_INVOKABLE QString logPath() const;
    // the desktop's own Open dialog (Mavernix's Finder, through the file chooser portal);
    // filesChosen carries the paths, nothing if it was cancelled
    Q_INVOKABLE void chooseFiles(const QString& title);
    // the name and icon the user chose to see: on notifications, and on the launcher and the
    // autostart entry where they exist (the Dock shows the launcher's)
    Q_INVOKABLE void showAs(const QString& name, const QString& iconPath);
    // Start Skype when the computer starts: ~/.config/autostart/dialtone.desktop
    Q_INVOKABLE bool autostart() const;
    Q_INVOKABLE void setAutostart(bool on) const;
    // the Echo / Sound Test Service: seconds from the microphone kept in memory, then played
    // back; echoLevel says how loud it is meanwhile (0..1), for the speaking frame
    Q_INVOKABLE void echoRecord(int milliseconds);
    Q_INVOKABLE void echoPlay();
    Q_INVOKABLE void echoStop();
    // the number on Skype's tile in the Dock (Unity's LauncherEntry, which the Dock reads)
    Q_INVOKABLE void setBadge(int count) const;
public slots:
    // a second Skype started (from the Dock) asks this one to show its window
    Q_SCRIPTABLE void Activate();
signals:
    void filesChosen(const QStringList& paths);
    void echoRecorded(double loudest);
    void echoPlayed();
    void echoLevel(double level);
    void activateRequested();
private:
    class QAudioSource* echoSource = nullptr;
    class QAudioSink* echoSink = nullptr;
    class QBuffer* echoBuffer = nullptr;
    QByteArray echoSound;
    double echoLoudest = 0;
private slots:
    void portalResponse(uint response, const QVariantMap& results);
public:

  signals:
    void event(const QVariantMap& event);
    void runningChanged();

  private:
    QString shownName = QStringLiteral("Dialtone");
    QString shownIcon;
    void start();
    void readLines();

    std::unique_ptr<QTemporaryDir> pictureFolder;
    QProcess process;
    QByteArray unread;
    int restarts = 0;
    bool closing = false;
};
