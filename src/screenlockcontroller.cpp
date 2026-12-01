#include "screenlockcontroller.h"

#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusObjectPath>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDBusReply>
#include <QDBusVariant>
#include <QFileInfo>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>
#include <QRegularExpression>
#include <QSettings>
#include <QUuid>
#include <QVariantMap>
#include <pwd.h>
#include <unistd.h>

ScreenLockController::ScreenLockController(QObject *parent) : QObject(parent)
{
    const QSettings policy(QStringLiteral("/etc/pinpam/policy"), QSettings::IniFormat);
    bool minimumValid = false;
    bool maximumValid = false;
    const int minimum = policy.value(QStringLiteral("pin_min_length"), m_minimumPinLength).toInt(&minimumValid);
    const int maximum = policy.value(QStringLiteral("pin_max_length"), m_maximumPinLength).toInt(&maximumValid);
    if (minimumValid && maximumValid && minimum > 0 && maximum >= minimum) {
        m_minimumPinLength = minimum;
        m_maximumPinLength = maximum;
    }
}

ScreenLockController::~ScreenLockController()
{
    cancelFingerprintEnrollment();
}

QString ScreenLockController::username() const
{
    const passwd *account = ::getpwuid(::getuid());
    return account ? QString::fromLocal8Bit(account->pw_name) : QString();
}

bool ScreenLockController::pinAvailable() const
{
    return QFileInfo(QStringLiteral("/usr/bin/pinutil")).isExecutable();
}

void ScreenLockController::refresh()
{
    if (busy())
        return;
    refreshFingerprints();
    if (pinAvailable())
        runPin(QStringLiteral("status"));
}

void ScreenLockController::setCredentialBusy(bool value)
{
    if (m_credentialBusy == value)
        return;
    m_credentialBusy = value;
    Q_EMIT busyChanged();
}

void ScreenLockController::setEnrolling(bool value)
{
    if (m_enrolling == value)
        return;
    m_enrolling = value;
    Q_EMIT busyChanged();
}

namespace
{
const auto fprintService = QStringLiteral("net.reactivated.Fprint");
const auto deviceInterface = QStringLiteral("net.reactivated.Fprint.Device");

QDBusMessage deviceRequest(const QString &path, const QString &method, const QVariantList &args = {})
{
    auto request = QDBusMessage::createMethodCall(fprintService, path, deviceInterface, method);
    request.setInteractiveAuthorizationAllowed(method == QStringLiteral("Claim") || method == QStringLiteral("EnrollStart"));
    request.setArguments(args);
    return request;
}
}

void ScreenLockController::refreshFingerprints()
{
    const auto refresh = ++m_fingerprintRefresh;
    m_fingerprintsKnown = false;
    const auto bus = QDBusConnection::systemBus();
    const auto request = QDBusMessage::createMethodCall(fprintService, QStringLiteral("/net/reactivated/Fprint/Manager"),
        QStringLiteral("net.reactivated.Fprint.Manager"), QStringLiteral("GetDefaultDevice"));
    auto *reader = new QDBusPendingCallWatcher(bus.asyncCall(request, 2000), this);
    connect(reader, &QDBusPendingCallWatcher::finished, this, [this, reader, refresh] {
        reader->deleteLater();
        if (refresh != m_fingerprintRefresh || m_enrolling)
            return;
        const QDBusPendingReply<QDBusObjectPath> reply = *reader;
        m_readerPath = reply.isValid() ? reply.value().path() : QString();
        Q_EMIT fingerprintReaderChanged(!m_readerPath.isEmpty());
        m_fingers.clear();
        if (m_readerPath.isEmpty() || username().isEmpty()) {
            Q_EMIT fingerprintsListed({}, false);
            return;
        }
        auto *list = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(
            deviceRequest(m_readerPath, QStringLiteral("ListEnrolledFingers"), {username()}), 2000), this);
        connect(list, &QDBusPendingCallWatcher::finished, this, [this, list, refresh] {
            list->deleteLater();
            if (refresh != m_fingerprintRefresh || m_enrolling)
                return;
            const QDBusPendingReply<QStringList> reply = *list;
            m_fingers = reply.isValid() ? reply.value() : QStringList{};
            m_fingerprintsKnown = reply.isValid() || reply.error().name() == QStringLiteral("net.reactivated.Fprint.Error.NoEnrolledPrints");
            Q_EMIT fingerprintsListed(m_fingers, m_fingerprintsKnown);
        });
    });
}

void ScreenLockController::enrollFingerprint(const QString &finger)
{
    static const QStringList choices{
        QStringLiteral("left-thumb"), QStringLiteral("left-index-finger"), QStringLiteral("left-middle-finger"), QStringLiteral("left-ring-finger"), QStringLiteral("left-little-finger"),
        QStringLiteral("right-thumb"), QStringLiteral("right-index-finger"), QStringLiteral("right-middle-finger"), QStringLiteral("right-ring-finger"), QStringLiteral("right-little-finger")
    };
    if (busy() || m_readerPath.isEmpty() || !m_fingerprintsKnown || !choices.contains(finger) || m_fingers.contains(finger)) {
        Q_EMIT enrollmentFinished(false, tr("The fingerprint reader is unavailable."));
        return;
    }

    // A separate bus connection ties the claim to this enrollment, including during authorization.
    const QString session = QUuid::createUuid().toString();
    auto bus = QDBusConnection::connectToBus(QDBusConnection::SystemBus, session);
    m_enrollmentConnection = session;
    m_enrollmentPath = m_readerPath;
    setEnrolling(true);
    if (!bus.connect(fprintService, m_enrollmentPath, deviceInterface, QStringLiteral("EnrollStatus"), this,
                     SLOT(handleEnrollStatus(QString,bool)))) {
        cancelFingerprintEnrollment();
        Q_EMIT enrollmentFinished(false, tr("Could not connect to the fingerprint reader."));
        return;
    }

    auto *claim = new QDBusPendingCallWatcher(bus.asyncCall(deviceRequest(m_enrollmentPath, QStringLiteral("Claim"), {username()})), this);
    connect(claim, &QDBusPendingCallWatcher::finished, this, [this, session, finger](QDBusPendingCallWatcher *reply) {
        reply->deleteLater();
        if (session != m_enrollmentConnection)
            return;
        if (reply->isError()) {
            const QString reason = reply->error().message();
            cancelFingerprintEnrollment();
            Q_EMIT enrollmentFinished(false, reason);
            return;
        }
        const QDBusConnection bus(session);
        const auto property = [&](const QString &name) {
            auto request = QDBusMessage::createMethodCall(fprintService, m_enrollmentPath, QStringLiteral("org.freedesktop.DBus.Properties"), QStringLiteral("Get"));
            request << deviceInterface << name;
            const QDBusReply<QDBusVariant> value = bus.call(request, QDBus::Block, 2000);
            return value.value().variant();
        };
        const QString scanType = property(QStringLiteral("scan-type")).toString();
        const int stages = property(QStringLiteral("num-enroll-stages")).toInt();
        auto *start = new QDBusPendingCallWatcher(bus.asyncCall(deviceRequest(m_enrollmentPath, QStringLiteral("EnrollStart"), {finger})), this);
        connect(start, &QDBusPendingCallWatcher::finished, this, [this, session, scanType, stages](QDBusPendingCallWatcher *result) {
            result->deleteLater();
            if (session != m_enrollmentConnection)
                return;
            if (result->isError()) {
                const QString reason = result->error().message();
                cancelFingerprintEnrollment();
                Q_EMIT enrollmentFinished(false, reason);
                return;
            }
            Q_EMIT enrollmentReady(scanType, stages);
        });
    });
}

void ScreenLockController::cancelFingerprintEnrollment()
{
    if (m_enrollmentConnection.isEmpty())
        return;
    QDBusConnection bus(m_enrollmentConnection);
    bus.disconnect(fprintService, m_enrollmentPath, deviceInterface, QStringLiteral("EnrollStatus"), this, SLOT(handleEnrollStatus(QString,bool)));
    bus.send(deviceRequest(m_enrollmentPath, QStringLiteral("EnrollStop")));
    bus.send(deviceRequest(m_enrollmentPath, QStringLiteral("Release")));
    QDBusConnection::disconnectFromBus(m_enrollmentConnection);
    m_enrollmentConnection.clear();
    m_enrollmentPath.clear();
    setEnrolling(false);
}

void ScreenLockController::handleEnrollStatus(const QString &result, bool done)
{
    if (m_enrollmentConnection.isEmpty())
        return;
    if (done) {
        const bool success = result == QStringLiteral("enroll-completed");
        QString reason;
        if (result == QStringLiteral("enroll-data-full"))
            reason = tr("The reader is full. Remove an enrolled fingerprint and try again.");
        else if (result == QStringLiteral("enroll-disconnected"))
            reason = tr("The reader was disconnected. Reconnect it and try again.");
        else if (result == QStringLiteral("enroll-duplicate"))
            reason = tr("This finger is already enrolled. Choose another finger.");
        else if (!success)
            reason = tr("The reader could not enroll this finger. Try again.");
        cancelFingerprintEnrollment();
        refreshFingerprints();
        Q_EMIT enrollmentFinished(success, reason);
    } else if (result == QStringLiteral("enroll-stage-passed")) {
        Q_EMIT enrollmentScanAccepted();
    } else if (result == QStringLiteral("enroll-swipe-too-short")) {
        Q_EMIT enrollmentFeedback(tr("Swipe the full length of your finger across the reader."));
    } else if (result == QStringLiteral("enroll-finger-not-centered")) {
        Q_EMIT enrollmentFeedback(tr("Center your finger on the reader and try again."));
    } else if (result == QStringLiteral("enroll-remove-and-retry")) {
        Q_EMIT enrollmentFeedback(tr("Lift your finger, then scan it again."));
    } else {
        Q_EMIT enrollmentFeedback(tr("Scan your finger again."));
    }
}

void ScreenLockController::setPin(const QString &newPin)
{
    if (busy())
        return;
    if (m_pinEnabled) {
        Q_EMIT credentialFinished(false, tr("A PIN is already set. You can manage it in Workspace Settings."));
        return;
    }
    static const QRegularExpression digits(QStringLiteral("^[0-9]+\\z"));
    if (!pinAvailable() || !m_pinStatusKnown || !digits.match(newPin).hasMatch()
        || newPin.size() < m_minimumPinLength || newPin.size() > m_maximumPinLength) {
        Q_EMIT credentialFinished(false, tr("Enter a PIN with %1 to %2 digits.").arg(m_minimumPinLength).arg(m_maximumPinLength));
        return;
    }
    runPin(QStringLiteral("setup"), newPin);
}

void ScreenLockController::runPin(const QString &operation, const QString &newPin)
{
    auto *process = new QProcess(this);
    setCredentialBusy(true);
    connect(process, &QProcess::errorOccurred, this, [this, process, operation](QProcess::ProcessError error) {
        if (error != QProcess::FailedToStart)
            return;
        if (operation == QStringLiteral("status")) {
            m_pinStatusKnown = false;
            Q_EMIT pinEnabledChanged();
        }
        setCredentialBusy(false);
        Q_EMIT credentialFinished(false, tr("Could not start PIN setup. You can keep using your account password."));
        process->deleteLater();
    });
    connect(process, &QProcess::finished, this, [this, process, operation](int code, QProcess::ExitStatus exitStatus) {
        if (code == 0 && exitStatus == QProcess::NormalExit && process->arguments().last() != QStringLiteral("status")) {
            process->readAllStandardOutput();
            process->start(QStringLiteral("/usr/bin/pinutil"), {QStringLiteral("--machine"), QStringLiteral("status")});
            process->closeWriteChannel();
            return;
        }
        bool success = code == 0 && exitStatus == QProcess::NormalExit;
        if (success) {
            QJsonParseError error;
            const auto document = QJsonDocument::fromJson(process->readAllStandardOutput(), &error);
            const auto object = document.object();
            const auto result = object.value(QStringLiteral("Ok"));
            success = error.error == QJsonParseError::NoError && object.contains(QStringLiteral("Ok"))
                && (result.isObject() || result.isNull());
            m_pinStatusKnown = success;
            if (success)
                m_pinEnabled = result.isObject();
            Q_EMIT pinEnabledChanged();
            if (operation != QStringLiteral("status"))
                success = success && m_pinEnabled;
        } else if (operation == QStringLiteral("status")) {
            m_pinStatusKnown = false;
            Q_EMIT pinEnabledChanged();
        }
        setCredentialBusy(false);
        if (operation != QStringLiteral("status"))
            Q_EMIT credentialFinished(success, success ? tr("Your PIN is ready.")
                : tr("Could not set your PIN. Try again."));
        else if (!success)
            Q_EMIT credentialFinished(false, tr("Could not read PIN status. You can keep using your account password."));
        process->deleteLater();
    });
    QByteArray input;
    if (operation != QStringLiteral("status"))
        input += newPin.toLatin1() + '\n';
    process->start(QStringLiteral("/usr/bin/pinutil"), {QStringLiteral("--machine"), operation});
    if (!input.isEmpty()) {
        process->write(input);
        input.fill(0);
    }
    process->closeWriteChannel();
}
