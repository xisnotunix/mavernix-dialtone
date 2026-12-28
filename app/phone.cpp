#include "phone.hpp"

#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusInterface>
#include <QDBusMessage>
#include <QDBusReply>
#include <QDBusVariant>
#include <QDBusObjectPath>
#include <QDateTime>
#include <QProcess>
#include <QTimer>
#include <QDir>
#include <QFile>
#include <QStandardPaths>
#include <QRegularExpression>

// a number as its digits alone, to compare numbers written differently
static QString digitsOf(const QString& number);

namespace
{
const QString SERVICE = QStringLiteral("org.kde.kdeconnect");
const QString DAEMON_PATH = QStringLiteral("/modules/kdeconnect");

// Any D-Bus value as plain QVariants: structures and arrays become lists, maps stay maps.
// KDE Connect's message structure is read by position from this.
QVariant plain(const QVariant& value);

QVariant plain(const QDBusArgument& argument)
{
    switch (argument.currentType())
    {
    case QDBusArgument::StructureType: {
        QVariantList fields;
        argument.beginStructure();
        while (!argument.atEnd())
            fields << plain(argument.asVariant());
        argument.endStructure();
        return fields;
    }
    case QDBusArgument::ArrayType: {
        QVariantList items;
        argument.beginArray();
        while (!argument.atEnd())
            items << plain(argument.asVariant());
        argument.endArray();
        return items;
    }
    case QDBusArgument::MapType: {
        QVariantMap map;
        argument.beginMap();
        while (!argument.atEnd())
        {
            argument.beginMapEntry();
            const QVariant key = plain(argument.asVariant());
            const QVariant value = plain(argument.asVariant());
            argument.endMapEntry();
            map.insert(key.toString(), value);
        }
        argument.endMap();
        return map;
    }
    default:
        return plain(argument.asVariant());
    }
}

QVariant plain(const QVariant& value)
{
    if (value.userType() == qMetaTypeId<QDBusObjectPath>())
        return value.value<QDBusObjectPath>().path();
    if (value.canConvert<QDBusArgument>() && value.userType() == qMetaTypeId<QDBusArgument>())
        return plain(value.value<QDBusArgument>());
    if (value.userType() == qMetaTypeId<QDBusVariant>())
        return plain(value.value<QDBusVariant>().variant());
    return value;
}

// KDE Connect's ConversationMessage, by position: event, body, addresses [(address)], date,
// type (1 received, 2 sent), read, thread, id, sim, attachments.
QVariantMap messageOf(const QVariant& value)
{
    const QVariantList fields = plain(value).toList();
    if (fields.size() < 8)
        return {};
    QString address;
    const QVariantList addresses = fields.value(2).toList();
    if (!addresses.isEmpty())
    {
        const QVariant first = addresses.first();
        address = first.typeId() == QMetaType::QVariantList ? first.toList().value(0).toString() : first.toString();
    }
    return {
        {QStringLiteral("body"), fields.value(1).toString()},
        {QStringLiteral("address"), address},
        {QStringLiteral("date"), fields.value(3).toLongLong()},
        {QStringLiteral("sent"), fields.value(4).toInt() == 2},
        {QStringLiteral("read"), fields.value(5).toInt() != 0},
        {QStringLiteral("thread"), fields.value(6).toLongLong()},
        {QStringLiteral("id"), fields.value(7).toLongLong()},
    };
}
}

Phone::Phone(QObject* parent) : QObject(parent), madeUp(!qEnvironmentVariableIsEmpty("DIALTONE_SHOT"))
{
    // test pictures show a made-up phone, never the real one's numbers and messages
    if (madeUp)
    {
        names = {{digitsOf(QStringLiteral("+1 555 0100")), QStringLiteral("Mom")},
            {digitsOf(QStringLiteral("+1 555 0134")), QStringLiteral("Dr. Reed's office")},
            {digitsOf(QStringLiteral("+1 555 0178")), QStringLiteral("Robin Hayes")}};
        QTimer::singleShot(0, this, [this] {
            current = {{QStringLiteral("id"), QStringLiteral("made-up")}, {QStringLiteral("name"), QStringLiteral("My Phone")}};
            emit deviceChanged();
        });
        return;
    }
    QDBusConnection bus = QDBusConnection::sessionBus();
    // from any device: incoming calls, and conversations as they load or change
    bus.connect(SERVICE, QString(), QStringLiteral("org.kde.kdeconnect.device.telephony"), QStringLiteral("callReceived"),
        this, SLOT(callReceived(QString, QString, QString)));
    for (const char* name : {"conversationCreated", "conversationUpdated"})
        bus.connect(SERVICE, QString(), QStringLiteral("org.kde.kdeconnect.device.conversations"), QString::fromLatin1(name),
            this, SLOT(conversationChanged(QDBusMessage)));
    for (const char* name : {"deviceAdded", "deviceRemoved", "deviceVisibilityChanged", "pairStateChanged"})
        bus.connect(SERVICE, DAEMON_PATH, QStringLiteral("org.kde.kdeconnect.daemon"), QString::fromLatin1(name), this, SLOT(refresh()));
    // the phone over Bluetooth: PipeWire's telephony service (oFono's API)
    const QString telephony = QStringLiteral("org.pipewire.Telephony");
    bus.connect(telephony, QString(), QStringLiteral("org.ofono.VoiceCallManager"), QStringLiteral("CallAdded"),
        this, SLOT(callAdded(QDBusMessage)));
    bus.connect(telephony, QString(), QStringLiteral("org.ofono.VoiceCallManager"), QStringLiteral("CallRemoved"),
        this, SLOT(callRemoved(QDBusMessage)));
    bus.connect(telephony, QString(), QStringLiteral("org.ofono.VoiceCall"), QStringLiteral("PropertyChanged"),
        this, SLOT(callPropertiesChanged(QDBusMessage)));
    bus.connect(telephony, QString(), QStringLiteral("org.freedesktop.DBus.Properties"), QStringLiteral("PropertiesChanged"),
        this, SLOT(callPropertiesChanged(QDBusMessage)));
    for (const char* name : {"InterfacesAdded", "InterfacesRemoved"})
        bus.connect(telephony, QStringLiteral("/org/pipewire/Telephony"), QStringLiteral("org.freedesktop.DBus.ObjectManager"),
            QString::fromLatin1(name), this, SLOT(findGateway()));
    QTimer::singleShot(0, this, &Phone::findGateway);

    auto* timer = new QTimer(this);
    timer->setInterval(15000);
    connect(timer, &QTimer::timeout, this, &Phone::refresh);
    timer->start();
    QTimer::singleShot(0, this, &Phone::refresh);
}

QString Phone::path(const QString& plugin) const
{
    const QString id = current.value(QStringLiteral("id")).toString();
    return DAEMON_PATH + QStringLiteral("/devices/") + id + (plugin.isEmpty() ? QString() : QStringLiteral("/") + plugin);
}

void Phone::refresh()
{
    if (madeUp)
        return;
    QDBusInterface daemonInterface(SERVICE, DAEMON_PATH, QStringLiteral("org.kde.kdeconnect.daemon"));
    QDBusReply<QStringList> reachable = daemonInterface.call(QStringLiteral("devices"), true, true);
    const bool there = reachable.isValid();
    QVariantMap found;
    if (there && !reachable.value().isEmpty())
    {
        const QString id = reachable.value().first();
        QDBusInterface device(SERVICE, DAEMON_PATH + QStringLiteral("/devices/") + id, QStringLiteral("org.kde.kdeconnect.device"));
        found = {{QStringLiteral("id"), id}, {QStringLiteral("name"), device.property("name").toString()}};
    }
    if (found != current || there != daemon)
    {
        current = found;
        daemon = there;
        readContacts();
        emit deviceChanged();
    }
}

void Phone::dial(const QString& number)
{
    // over Bluetooth the call is made and heard here
    if (!gateway.isEmpty())
    {
        QDBusInterface(QStringLiteral("org.pipewire.Telephony"), gateway, QStringLiteral("org.ofono.VoiceCallManager"))
            .call(QDBus::NoBlock, QStringLiteral("Dial"), number);
        return;
    }
    if (current.isEmpty())
        return;
    // the phone opens its dialer with the number (Android asks before calling)
    QDBusInterface share(SERVICE, path(QStringLiteral("share")), QStringLiteral("org.kde.kdeconnect.device.share"));
    share.call(QDBus::NoBlock, QStringLiteral("shareUrl"), QStringLiteral("tel:") + number);
}

void Phone::sendSms(const QString& number, const QString& text)
{
    if (current.isEmpty())
        return;
    // the command line takes plain numbers; its D-Bus call wants KDE Connect's own types
    QProcess::startDetached(QStringLiteral("kdeconnect-cli"),
        {QStringLiteral("-d"), current.value(QStringLiteral("id")).toString(), QStringLiteral("--send-sms"), text,
         QStringLiteral("--destination"), number});
}

void Phone::reply(qint64 thread, const QString& text)
{
    if (current.isEmpty())
        return;
    QDBusInterface conversations(SERVICE, path(), QStringLiteral("org.kde.kdeconnect.device.conversations"));
    conversations.call(QDBus::NoBlock, QStringLiteral("replyToConversation"), QVariant::fromValue(thread), text, QVariantList());
}

void Phone::loadThreads()
{
    if (madeUp)
    {
        const qint64 now = QDateTime::currentMSecsSinceEpoch();
        const QList<QStringList> texts{{QStringLiteral("+1 555 0100"), QStringLiteral("Dinner on Sunday?")},
            {QStringLiteral("+1 555 0178"), QStringLiteral("Got the tickets!")},
            {QStringLiteral("+1 555 0134"), QStringLiteral("Your appointment is on Tuesday at 10:30.")},
            {QStringLiteral("+1 555 0192"), QStringLiteral("Your parcel has arrived.")}};
        for (qsizetype i = 0; i < texts.size(); ++i)
            emit message({{QStringLiteral("thread"), i + 1}, {QStringLiteral("id"), i + 1}, {QStringLiteral("body"), texts[i][1]},
                {QStringLiteral("address"), texts[i][0]}, {QStringLiteral("date"), now - i * 3600000},
                {QStringLiteral("sent"), false}, {QStringLiteral("read"), true}});
        return;
    }
    if (current.isEmpty())
        return;
    QDBusInterface conversations(SERVICE, path(), QStringLiteral("org.kde.kdeconnect.device.conversations"));
    // what the daemon has already, then the phone sends the rest (as conversationCreated)
    const QDBusMessage known = conversations.call(QStringLiteral("activeConversations"));
    for (const QVariant& value : plain(known.arguments().value(0)).toList())
    {
        const QVariantMap message = messageOf(value);
        if (!message.isEmpty())
            emit this->message(message);
    }
    conversations.call(QDBus::NoBlock, QStringLiteral("requestAllConversationThreads"));
}

void Phone::loadThread(qint64 thread)
{
    if (current.isEmpty())
        return;
    QDBusInterface conversations(SERVICE, path(), QStringLiteral("org.kde.kdeconnect.device.conversations"));
    conversations.call(QDBus::NoBlock, QStringLiteral("requestConversation"), QVariant::fromValue(thread), 0, 60);
}

void Phone::muteRinger()
{
    if (current.isEmpty())
        return;
    QDBusInterface telephony(SERVICE, path(QStringLiteral("telephony")), QStringLiteral("org.kde.kdeconnect.device.telephony"));
    telephony.call(QDBus::NoBlock, QStringLiteral("sendMutePacket"));
}

void Phone::conversationChanged(const QDBusMessage& signal)
{
    const QVariantMap message = messageOf(signal.arguments().value(0));
    if (!message.isEmpty())
        emit this->message(message);
}

void Phone::callReceived(const QString& event, const QString& number, const QString& name)
{
    emit call(event, number, name);
}

// the last nine digits: the same number written with or without the country's code
static QString digitsOf(const QString& number)
{
    QString digits = number;
    digits.remove(QRegularExpression(QStringLiteral("[^0-9]")));
    return digits.right(9);
}

void Phone::readContacts()
{
    names.clear();
    const QString id = current.value(QStringLiteral("id")).toString();
    if (id.isEmpty())
        return;
    const QDir folder(QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation)
                      + QStringLiteral("/kpeoplevcard/kdeconnect-") + id);
    for (const QString& file : folder.entryList({QStringLiteral("*.vcf")}, QDir::Files))
    {
        QFile card(folder.filePath(file));
        if (!card.open(QIODevice::ReadOnly | QIODevice::Text))
            continue;
        QString name;
        QStringList numbers;
        for (const QString& line : QString::fromUtf8(card.readAll()).split(QLatin1Char('\n')))
        {
            const QString trimmed = line.trimmed();
            if (trimmed.startsWith(QStringLiteral("FN")))
                name = trimmed.section(QLatin1Char(':'), 1);
            else if (trimmed.startsWith(QStringLiteral("TEL")))
                numbers << trimmed.section(QLatin1Char(':'), 1);
        }
        for (const QString& number : numbers)
            if (!name.isEmpty() && !digitsOf(number).isEmpty())
                names.insert(digitsOf(number), name);
    }
}

QString Phone::nameOf(const QString& number)
{
    return names.value(digitsOf(number));
}

// --- the phone over Bluetooth (PipeWire telephony)

void Phone::findGateway()
{
    QDBusInterface manager(QStringLiteral("org.pipewire.Telephony"), QStringLiteral("/org/pipewire/Telephony"),
        QStringLiteral("org.ofono.Manager"));
    const QDBusMessage reply = manager.call(QStringLiteral("GetModems"));
    QString found;
    // without PipeWire's telephony the answer is an error, whose argument is its text and no list
    const QVariant answer = reply.type() == QDBusMessage::ReplyMessage ? plain(reply.arguments().value(0)) : QVariant();
    const QVariantList modems = answer.toList();
    if (!modems.isEmpty())
    {
        // [(path, properties)]
        const QVariant first = modems.first();
        found = first.typeId() == QMetaType::QVariantList ? first.toList().value(0).toString() : first.toString();
        if (found.isEmpty())
        {
            // a{oa{sv}} comes back as a map
            const QVariantMap map = answer.toMap();
            found = map.isEmpty() ? QString() : map.firstKey();
        }
    }
    else
    {
        const QVariantMap map = answer.toMap();
        if (!map.isEmpty())
            found = map.firstKey();
    }
    // (libdbus ends the program over a path that is none)
    if (!found.startsWith(QLatin1Char('/')))
        found.clear();
    if (found != gateway)
    {
        gateway = found;
        emit bluetoothChanged();
    }
    if (gateway.isEmpty())
        return;
    // a call going on already
    QDBusInterface calls(QStringLiteral("org.pipewire.Telephony"), gateway, QStringLiteral("org.ofono.VoiceCallManager"));
    const QDBusMessage known = calls.call(QStringLiteral("GetCalls"));
    const QVariant value = plain(known.arguments().value(0));
    const QVariantMap byPath = value.toMap();
    for (auto it = byPath.begin(); it != byPath.end(); ++it)
        takeCall(it.key(), it.value().toMap());
    for (const QVariant& entry : value.toList())
    {
        const QVariantList pair = entry.toList();
        takeCall(pair.value(0).toString(), pair.value(1).toMap());
    }
}

void Phone::takeCall(const QString& path, const QVariantMap& properties)
{
    if (path.isEmpty())
        return;
    QVariantMap next = call_.value(QStringLiteral("path")).toString() == path ? call_ : QVariantMap{{QStringLiteral("path"), path}};
    if (properties.contains(QStringLiteral("State")))
        next.insert(QStringLiteral("state"), properties.value(QStringLiteral("State")).toString());
    if (properties.contains(QStringLiteral("LineIdentification")))
        next.insert(QStringLiteral("number"), properties.value(QStringLiteral("LineIdentification")).toString());
    if (properties.contains(QStringLiteral("Name")))
        next.insert(QStringLiteral("name"), properties.value(QStringLiteral("Name")).toString());
    if (next.value(QStringLiteral("name")).toString().isEmpty())
        next.insert(QStringLiteral("name"), nameOf(next.value(QStringLiteral("number")).toString()));
    if (next.value(QStringLiteral("state")).toString() == QLatin1String("disconnected"))
        next.clear();
    if (next != call_)
    {
        call_ = next;
        emit btCallChanged();
    }
}

void Phone::callAdded(const QDBusMessage& signal)
{
    const QString path = signal.arguments().value(0).value<QDBusObjectPath>().path();
    takeCall(path, plain(signal.arguments().value(1)).toMap());
}

void Phone::callRemoved(const QDBusMessage& signal)
{
    const QString path = signal.arguments().value(0).value<QDBusObjectPath>().path();
    if (call_.value(QStringLiteral("path")).toString() == path)
    {
        call_.clear();
        emit btCallChanged();
    }
}

void Phone::callPropertiesChanged(const QDBusMessage& signal)
{
    const QString path = signal.path();
    if (!path.startsWith(QStringLiteral("/org/pipewire/Telephony/")) || path.count(QLatin1Char('/')) < 5)
        return;
    QVariantMap changed;
    if (signal.member() == QLatin1String("PropertyChanged"))
        changed.insert(signal.arguments().value(0).toString(), plain(signal.arguments().value(1)));
    else
        changed = plain(signal.arguments().value(1)).toMap();
    if (call_.isEmpty() || call_.value(QStringLiteral("path")).toString() == path)
        takeCall(path, changed);
}

void Phone::answer()
{
    const QString path = call_.value(QStringLiteral("path")).toString();
    if (!path.isEmpty())
        QDBusInterface(QStringLiteral("org.pipewire.Telephony"), path, QStringLiteral("org.ofono.VoiceCall"))
            .call(QDBus::NoBlock, QStringLiteral("Answer"));
}

void Phone::hangUp()
{
    const QString path = call_.value(QStringLiteral("path")).toString();
    if (!path.isEmpty())
        QDBusInterface(QStringLiteral("org.pipewire.Telephony"), path, QStringLiteral("org.ofono.VoiceCall"))
            .call(QDBus::NoBlock, QStringLiteral("Hangup"));
    else if (!gateway.isEmpty())
        QDBusInterface(QStringLiteral("org.pipewire.Telephony"), gateway, QStringLiteral("org.ofono.VoiceCallManager"))
            .call(QDBus::NoBlock, QStringLiteral("HangupAll"));
}

void Phone::sendTones(const QString& tones)
{
    if (!gateway.isEmpty())
        QDBusInterface(QStringLiteral("org.pipewire.Telephony"), gateway, QStringLiteral("org.ofono.VoiceCallManager"))
            .call(QDBus::NoBlock, QStringLiteral("SendTones"), tones);
}
