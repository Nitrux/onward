#pragma once

#include <QObject>
#include <QStringList>

class ScreenLockController : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QString username READ username CONSTANT)
    Q_PROPERTY(bool pinAvailable READ pinAvailable CONSTANT)
    Q_PROPERTY(bool pinEnabled READ pinEnabled NOTIFY pinEnabledChanged)
    Q_PROPERTY(int minimumPinLength READ minimumPinLength CONSTANT)
    Q_PROPERTY(int maximumPinLength READ maximumPinLength CONSTANT)
    Q_PROPERTY(bool pinStatusKnown READ pinStatusKnown NOTIFY pinEnabledChanged)
    Q_PROPERTY(bool credentialBusy READ credentialBusy NOTIFY busyChanged)
    Q_PROPERTY(bool enrolling READ enrolling NOTIFY busyChanged)
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)

public:
    explicit ScreenLockController(QObject *parent = nullptr);
    ~ScreenLockController() override;
    QString username() const;
    bool pinAvailable() const;
    bool pinEnabled() const { return m_pinEnabled; }
    int minimumPinLength() const { return m_minimumPinLength; }
    int maximumPinLength() const { return m_maximumPinLength; }
    bool pinStatusKnown() const { return m_pinStatusKnown; }
    bool credentialBusy() const { return m_credentialBusy; }
    bool enrolling() const { return m_enrolling; }
    bool busy() const { return m_credentialBusy || m_enrolling; }

    Q_INVOKABLE void refresh();
    Q_INVOKABLE void refreshFingerprints();
    Q_INVOKABLE void setPin(const QString &newPin);
    Q_INVOKABLE void enrollFingerprint(const QString &finger);
    Q_INVOKABLE void cancelFingerprintEnrollment();

Q_SIGNALS:
    void pinEnabledChanged();
    void busyChanged();
    void credentialFinished(bool success, const QString &message);
    void fingerprintReaderChanged(bool available);
    void fingerprintsListed(const QStringList &fingers, bool available);
    void enrollmentReady(const QString &scanType, int stages);
    void enrollmentScanAccepted();
    void enrollmentFeedback(const QString &message);
    void enrollmentFinished(bool success, const QString &message);

private Q_SLOTS:
    void handleEnrollStatus(const QString &result, bool done);

private:
    void runPin(const QString &operation, const QString &newPin = {});
    void setCredentialBusy(bool busy);
    void setEnrolling(bool enrolling);
    QString m_readerPath;
    QString m_enrollmentPath;
    QString m_enrollmentConnection;
    QStringList m_fingers;
    bool m_fingerprintsKnown = false;
    quint64 m_fingerprintRefresh = 0;
    bool m_pinEnabled = false;
    int m_minimumPinLength = 6;
    int m_maximumPinLength = 12;
    bool m_pinStatusKnown = false;
    bool m_credentialBusy = false;
    bool m_enrolling = false;
};
