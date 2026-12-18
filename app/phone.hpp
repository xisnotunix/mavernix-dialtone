#pragma once

// The phone, through KDE Connect (its daemon's D-Bus API): calls placed from here ring out
// on the phone, its incoming calls show here, and its text messages (SMS) are read and sent.
// The talking itself stays on the phone: KDE Connect carries no call audio.

#include <QDBusMessage>
#include <QHash>
#include <QObject>
#include <QVariantList>
#include <QVariantMap>

class Phone : public QObject
{
    Q_OBJECT
    // the paired phone that can be reached now: {id, name}, empty if none
    Q_PROPERTY(QVariantMap device READ device NOTIFY deviceChanged)
    // whether KDE Connect's daemon is there at all
    Q_PROPERTY(bool available READ available NOTIFY deviceChanged)
    // the phone connected over Bluetooth as a headset's phone (PipeWire's telephony): calls
    // are answered, made and heard here
    Q_PROPERTY(bool bluetooth READ bluetooth NOTIFY bluetoothChanged)
    // its call now: {path, state (incoming, dialing, alerting, active, held), number, name}, or empty
    Q_PROPERTY(QVariantMap btCall READ btCall NOTIFY btCallChanged)

public:
    explicit Phone(QObject* parent = nullptr);

    QVariantMap device() const { return current; }
    bool available() const { return daemon; }

    // the phone dials this number (its dialer opens with it, ready to call)
    Q_INVOKABLE void dial(const QString& number);
    // a text message to a number, or an answer in a conversation (thread)
    Q_INVOKABLE void sendSms(const QString& number, const QString& text);
    Q_INVOKABLE void reply(qint64 thread, const QString& text);
    // the conversations, then each one's messages, come back through the signals below
    Q_INVOKABLE void loadThreads();
    Q_INVOKABLE void loadThread(qint64 thread);
    // quiets the phone's ringing
    Q_INVOKABLE void muteRinger();
    Q_INVOKABLE void refresh();
    // the name a number has in the phone's contacts (synced by KDE Connect), or ""
    Q_INVOKABLE QString nameOf(const QString& number);
    bool bluetooth() const { return !gateway.isEmpty(); }
    QVariantMap btCall() const { return call_; }
    Q_INVOKABLE void answer();
    Q_INVOKABLE void hangUp();
    Q_INVOKABLE void sendTones(const QString& tones);

signals:
    void deviceChanged();
    void bluetoothChanged();
    void btCallChanged();
    // {thread, id, body, address, date (ms), sent (bool), read (bool)}
    void message(const QVariantMap& message);
    // event: "ringing", "talking", "missedCall", "sms"; the number; the name in the phone's contacts
    void call(const QString& event, const QString& number, const QString& name);

private slots:
    void findGateway();
    void callAdded(const QDBusMessage& signal);
    void callRemoved(const QDBusMessage& signal);
    void callPropertiesChanged(const QDBusMessage& signal);
    void conversationChanged(const QDBusMessage& signal);
    void callReceived(const QString& event, const QString& number, const QString& name);

private:
    QString path(const QString& plugin = QString()) const;
    const bool madeUp;   // a test picture's phone
    QVariantMap current;
    bool daemon = false;
    QHash<QString, QString> names;   // digits of a number -> its contact's name
    void readContacts();
    QString gateway;      // PipeWire's object for the phone, "" when none is connected
    QVariantMap call_;
    void takeCall(const QString& path, const QVariantMap& properties);
};
