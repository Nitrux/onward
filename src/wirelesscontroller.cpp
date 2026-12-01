// SPDX-License-Identifier: BSD-3-Clause
// Copyright 2026 Nitrux Latinoamericana S.C. <hello@nxos.org>

#include "wirelesscontroller.h"

#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QVariantMap>
#include <QStringList>
#include <NetworkManagerQt/AccessPoint>
#include <NetworkManagerQt/Connection>
#include <NetworkManagerQt/ConnectionSettings>
#include <NetworkManagerQt/Manager>
#include <NetworkManagerQt/Setting>
#include <NetworkManagerQt/Utils>
#include <NetworkManagerQt/WirelessDevice>
#include <NetworkManagerQt/WirelessNetwork>
#include <NetworkManagerQt/WirelessSecuritySetting>
#include <NetworkManagerQt/WirelessSetting>
#include <algorithm>

namespace {
NetworkManager::WirelessSecurityType securityType(const NetworkManager::WirelessDevice::Ptr &device,
                                                 const NetworkManager::AccessPoint::Ptr &ap)
{
    return NetworkManager::findBestWirelessSecurity(device->wirelessCapabilities(), true,
        ap->mode() == NetworkManager::AccessPoint::Adhoc, ap->capabilities(), ap->wpaFlags(), ap->rsnFlags());
}

bool personalSecurity(NetworkManager::WirelessSecurityType type)
{
    return type == NetworkManager::NoneSecurity || type == NetworkManager::OWE
        || type == NetworkManager::StaticWep || type == NetworkManager::WpaPsk
        || type == NetworkManager::Wpa2Psk || type == NetworkManager::SAE;
}

NetworkManager::Connection::Ptr savedConnection(const NetworkManager::WirelessDevice::Ptr &device, const QByteArray &ssid)
{
    for (const auto &connection : device->availableConnections()) {
        const auto settings = connection->settings();
        if (!settings || settings->connectionType() != NetworkManager::ConnectionSettings::Wireless)
            continue;
        const auto wireless = settings->setting(NetworkManager::Setting::Wireless).dynamicCast<NetworkManager::WirelessSetting>();
        if (wireless && wireless->ssid() == ssid)
            return connection;
    }
    return {};
}
}

WirelessController::WirelessController(QObject *parent) : QObject(parent)
{
    m_refreshTimer.setSingleShot(true);
    m_refreshTimer.setInterval(250);
    connect(&m_refreshTimer, &QTimer::timeout, this, &WirelessController::refresh);
    m_connectionTimer.setInterval(500);
    connect(&m_connectionTimer, &QTimer::timeout, this, &WirelessController::checkConnection);
    m_connectionTimeout.setSingleShot(true);
    m_connectionTimeout.setInterval(90000);
    connect(&m_connectionTimeout, &QTimer::timeout, this, [this] {
        finishConnection(tr("Could not connect. Check the password and try again."));
    });
    auto *notifier = NetworkManager::notifier();
    connect(notifier, &NetworkManager::Notifier::deviceAdded, this, &WirelessController::scheduleRefresh);
    connect(notifier, &NetworkManager::Notifier::deviceRemoved, this, &WirelessController::scheduleRefresh);
    connect(notifier, &NetworkManager::Notifier::activeConnectionsChanged, this, &WirelessController::scheduleRefresh);
    connect(notifier, &NetworkManager::Notifier::wirelessEnabledChanged, this, &WirelessController::scheduleRefresh);
    connect(notifier, &NetworkManager::Notifier::wirelessHardwareEnabledChanged, this, &WirelessController::scheduleRefresh);
    refresh();
}

bool WirelessController::enabled() const { return NetworkManager::isWirelessEnabled(); }
bool WirelessController::hardwareEnabled() const { return NetworkManager::isWirelessHardwareEnabled(); }

void WirelessController::setEnabled(bool enabled)
{
    m_error.clear();
    NetworkManager::setWirelessEnabled(enabled);
    Q_EMIT changed();
}

void WirelessController::scheduleRefresh() { m_refreshTimer.start(); }

void WirelessController::refresh()
{
    m_available = false;
    QVariantList networks;
    QStringList connections;
    for (const auto &base : NetworkManager::networkInterfaces()) {
        if (base->type() == NetworkManager::Device::Ethernet) {
            connect(base.data(), &NetworkManager::Device::stateChanged,
                    this, &WirelessController::scheduleRefresh, Qt::UniqueConnection);
            if (base->state() == NetworkManager::Device::Activated)
                connections.append(tr("Connected via Ethernet (%1).").arg(base->interfaceName()));
        }
        if (base->type() != NetworkManager::Device::Wifi)
            continue;
        const auto device = base.objectCast<NetworkManager::WirelessDevice>();
        if (!device)
            continue;
        m_available = true;
        connect(device.data(), &NetworkManager::Device::stateChanged,
                this, &WirelessController::scheduleRefresh, Qt::UniqueConnection);
        connect(device.data(), &NetworkManager::Device::stateChanged,
                this, &WirelessController::checkConnection, Qt::UniqueConnection);
        connect(device.data(), &NetworkManager::WirelessDevice::networkAppeared,
                this, &WirelessController::scheduleRefresh, Qt::UniqueConnection);
        connect(device.data(), &NetworkManager::WirelessDevice::networkDisappeared,
                this, &WirelessController::scheduleRefresh, Qt::UniqueConnection);
        const auto active = device->activeAccessPoint();
        if (device->state() == NetworkManager::Device::Activated) {
            connections.append(active && !active->ssid().isEmpty()
                ? tr("Connected to %1 via Wi-Fi.").arg(active->ssid()) : tr("Connected via Wi-Fi."));
        }
        for (const auto &network : device->networks()) {
            if (!network || network->ssid().isEmpty() || !network->referenceAccessPoint())
                continue;
            connect(network.data(), &NetworkManager::WirelessNetwork::signalStrengthChanged,
                    this, &WirelessController::scheduleRefresh, Qt::UniqueConnection);
            connect(network.data(), &NetworkManager::WirelessNetwork::referenceAccessPointChanged,
                    this, &WirelessController::scheduleRefresh, Qt::UniqueConnection);
            const auto ap = network->referenceAccessPoint();
            const auto type = securityType(device, ap);
            const bool saved = bool(savedConnection(device, ap->ssid().toUtf8()));
            const bool connected = device->state() == NetworkManager::Device::Activated
                && active && active->ssid() == network->ssid();
            networks.append(QVariantMap{
                {QStringLiteral("ssid"), network->ssid()},
                {QStringLiteral("signalStrength"), network->signalStrength()},
                {QStringLiteral("secure"), type != NetworkManager::NoneSecurity},
                {QStringLiteral("passwordRequired"), personalSecurity(type) && type != NetworkManager::NoneSecurity && type != NetworkManager::OWE},
                {QStringLiteral("supported"), personalSecurity(type) || saved},
                {QStringLiteral("saved"), saved},
                {QStringLiteral("connected"), connected},
                {QStringLiteral("devicePath"), device->uni()},
                {QStringLiteral("accessPointPath"), ap->uni()}
            });
        }
    }
    std::sort(networks.begin(), networks.end(), [](const QVariant &left, const QVariant &right) {
        const auto a = left.toMap();
        const auto b = right.toMap();
        if (a.value(QStringLiteral("connected")).toBool() != b.value(QStringLiteral("connected")).toBool())
            return a.value(QStringLiteral("connected")).toBool();
        return a.value(QStringLiteral("signalStrength")).toInt() > b.value(QStringLiteral("signalStrength")).toInt();
    });
    m_networks = networks;
    m_connectionStatus = connections.join(QLatin1Char('\n'));
    Q_EMIT changed();
}

void WirelessController::requestScan()
{
    if (!enabled() || !hardwareEnabled() || scanning())
        return;
    m_error.clear();
    for (const auto &base : NetworkManager::networkInterfaces()) {
        const auto device = base.objectCast<NetworkManager::WirelessDevice>();
        if (!device || device->state() == NetworkManager::Device::Unavailable)
            continue;
        ++m_scanRequests;
        auto *watcher = new QDBusPendingCallWatcher(device->requestScan(), this);
        connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, watcher] {
            const QDBusPendingReply<> reply = *watcher;
            if (reply.isError())
                m_error = reply.error().message();
            watcher->deleteLater();
            QTimer::singleShot(1000, this, [this] {
                --m_scanRequests;
                refresh();
            });
        });
    }
    Q_EMIT changed();
}

void WirelessController::connectNetwork(const QString &devicePath, const QString &accessPointPath, const QString &password)
{
    if (connecting())
        return;
    const auto device = NetworkManager::findNetworkInterface(devicePath).objectCast<NetworkManager::WirelessDevice>();
    const auto ap = device ? device->findAccessPoint(accessPointPath) : NetworkManager::AccessPoint::Ptr();
    if (!device || !ap || !enabled() || !hardwareEnabled()) {
        m_error = tr("The wireless network is no longer available. Scan again.");
        Q_EMIT changed();
        return;
    }
    const auto saved = savedConnection(device, ap->ssid().toUtf8());
    const auto type = securityType(device, ap);
    if (!saved && !personalSecurity(type)) {
        m_error = tr("Configure this enterprise network in Maui Settings > Network.");
        Q_EMIT changed();
        return;
    }
    m_error.clear();
    m_pendingDevice = devicePath;
    m_pendingAccessPoint = accessPointPath;
    m_connectionTimeout.start();
    Q_EMIT changed();

    const auto activateSaved = [this, saved, devicePath, accessPointPath] {
        auto *watcher = new QDBusPendingCallWatcher(
            NetworkManager::activateConnection(saved->path(), devicePath, accessPointPath), this);
        connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, watcher] {
            const QDBusPendingReply<QDBusObjectPath> reply = *watcher;
            if (reply.isError())
                finishConnection(reply.error().message());
            else if (connecting())
                m_connectionTimer.start();
            watcher->deleteLater();
        });
    };
    if (saved && password.isEmpty()) {
        activateSaved();
        return;
    }
    const auto settings = saved ? saved->settings()
        : NetworkManager::ConnectionSettings::Ptr(new NetworkManager::ConnectionSettings(NetworkManager::ConnectionSettings::Wireless));
    if (!saved) {
        settings->setId(ap->ssid());
        settings->setUuid(NetworkManager::ConnectionSettings::createNewUuid());
        settings->setAutoconnect(true);
        const auto wireless = settings->setting(NetworkManager::Setting::Wireless).dynamicCast<NetworkManager::WirelessSetting>();
        wireless->setInitialized(true);
        wireless->setSsid(ap->ssid().toUtf8());
        if (ap->mode() == NetworkManager::AccessPoint::Adhoc)
            wireless->setMode(NetworkManager::WirelessSetting::Adhoc);
    }
    if (type != NetworkManager::NoneSecurity) {
        const auto wireless = settings->setting(NetworkManager::Setting::Wireless).dynamicCast<NetworkManager::WirelessSetting>();
        wireless->setSecurity(QStringLiteral("802-11-wireless-security"));
        const auto security = settings->setting(NetworkManager::Setting::WirelessSecurity).dynamicCast<NetworkManager::WirelessSecuritySetting>();
        security->setInitialized(true);
        if (type == NetworkManager::StaticWep) {
            security->setKeyMgmt(NetworkManager::WirelessSecuritySetting::Wep);
            security->setWepKey0(password);
        } else {
            security->setKeyMgmt(type == NetworkManager::SAE
                ? NetworkManager::WirelessSecuritySetting::SAE
                : ap->mode() == NetworkManager::AccessPoint::Adhoc
                    ? NetworkManager::WirelessSecuritySetting::WpaNone
                    : NetworkManager::WirelessSecuritySetting::WpaPsk);
            if (type != NetworkManager::OWE) {
                security->setPsk(password);
                security->setPskFlags(NetworkManager::Setting::SecretFlagType::None);
            }
        }
    }
    auto connectionMap = settings->toMap();
    if (type == NetworkManager::StaticWep)
        connectionMap[QStringLiteral("802-11-wireless-security")].insert(QStringLiteral("wep-key-flags"), 0);
    if (type == NetworkManager::OWE)
        connectionMap[QStringLiteral("802-11-wireless-security")].insert(QStringLiteral("key-mgmt"), QStringLiteral("owe"));
    if (saved) {
        auto *watcher = new QDBusPendingCallWatcher(saved->update(connectionMap), this);
        connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, watcher, activateSaved] {
            const QDBusPendingReply<> reply = *watcher;
            if (reply.isError())
                finishConnection(reply.error().message());
            else
                activateSaved();
            watcher->deleteLater();
        });
    } else {
        auto *watcher = new QDBusPendingCallWatcher(
            NetworkManager::addAndActivateConnection(connectionMap, devicePath, accessPointPath), this);
        connect(watcher, &QDBusPendingCallWatcher::finished, this, [this, watcher] {
            const QDBusPendingReply<QDBusObjectPath, QDBusObjectPath> reply = *watcher;
            if (reply.isError())
                finishConnection(reply.error().message());
            else if (connecting())
                m_connectionTimer.start();
            watcher->deleteLater();
        });
    }
}

void WirelessController::checkConnection()
{
    if (!connecting())
        return;
    const auto device = NetworkManager::findNetworkInterface(m_pendingDevice).objectCast<NetworkManager::WirelessDevice>();
    if (!device) {
        finishConnection(tr("The Wi-Fi adapter was removed."));
    } else if (device->state() == NetworkManager::Device::Activated && device->activeAccessPoint()
               && device->activeAccessPoint()->uni() == m_pendingAccessPoint) {
        finishConnection();
    } else if (device->state() == NetworkManager::Device::Failed || !enabled() || !hardwareEnabled()) {
        finishConnection(tr("Could not connect. Check the password and try again."));
    }
}

void WirelessController::finishConnection(const QString &error)
{
    m_connectionTimer.stop();
    m_connectionTimeout.stop();
    m_pendingDevice.clear();
    m_pendingAccessPoint.clear();
    m_error = error;
    refresh();
}
