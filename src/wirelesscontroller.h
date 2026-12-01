// SPDX-License-Identifier: BSD-3-Clause
// Copyright 2026 Nitrux Latinoamericana S.C. <hello@nxos.org>

#pragma once

#include <QObject>
#include <QTimer>
#include <QVariantList>

class WirelessController : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool available READ available NOTIFY changed)
    Q_PROPERTY(bool enabled READ enabled WRITE setEnabled NOTIFY changed)
    Q_PROPERTY(bool hardwareEnabled READ hardwareEnabled NOTIFY changed)
    Q_PROPERTY(bool scanning READ scanning NOTIFY changed)
    Q_PROPERTY(bool connecting READ connecting NOTIFY changed)
    Q_PROPERTY(QString errorMessage READ errorMessage NOTIFY changed)
    Q_PROPERTY(QString connectionStatus READ connectionStatus NOTIFY changed)
    Q_PROPERTY(QVariantList networks READ networks NOTIFY changed)

public:
    explicit WirelessController(QObject *parent = nullptr);
    bool available() const { return m_available; }
    bool enabled() const;
    bool hardwareEnabled() const;
    bool scanning() const { return m_scanRequests > 0; }
    bool connecting() const { return !m_pendingDevice.isEmpty(); }
    QString errorMessage() const { return m_error; }
    QString connectionStatus() const { return m_connectionStatus; }
    QVariantList networks() const { return m_networks; }
    void setEnabled(bool enabled);
    Q_INVOKABLE void requestScan();
    Q_INVOKABLE void connectNetwork(const QString &devicePath, const QString &accessPointPath, const QString &password);

Q_SIGNALS:
    void changed();

private:
    void refresh();
    void scheduleRefresh();
    void finishConnection(const QString &error = {});
    void checkConnection();
    bool m_available = false;
    int m_scanRequests = 0;
    QString m_error;
    QString m_connectionStatus;
    QString m_pendingDevice;
    QString m_pendingAccessPoint;
    QVariantList m_networks;
    QTimer m_refreshTimer;
    QTimer m_connectionTimer;
    QTimer m_connectionTimeout;
};
