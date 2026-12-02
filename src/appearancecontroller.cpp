// SPDX-License-Identifier: BSD-3-Clause
// Copyright 2026 Nitrux Latinoamericana S.C. <hello@nxos.org>

#include "appearancecontroller.h"

#include <QCryptographicHash>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QGuiApplication>
#include <QPalette>
#include <QProcess>
#include <QDebug>
#include <QSettings>
#include <QUrl>
#include <QStandardPaths>
#include <KColorScheme>
#include <KConfig>
#include <KConfigGroup>
#include <KSharedConfig>
#include <MauiMan4/thememanager.h>

namespace {
QString kdeGlobalsPath()
{
    // Use the same shared configuration path as Valenz.
    return QDir::home().filePath(QStringLiteral(".config/kdeglobals"));
}

QString marinaConfigPath()
{
    return QDir::home().filePath(QStringLiteral(".config/marina/marina.conf"));
}

QString colorSchemeFilePath(const QString &scheme)
{
    const QString normalized = scheme.trimmed();
    if (normalized.isEmpty())
        return {};

    const QString fileName = normalized.endsWith(QStringLiteral(".colors")) ? normalized : normalized + QStringLiteral(".colors");
    for (const QString &basePath : QStandardPaths::standardLocations(QStandardPaths::GenericDataLocation))
    {
        const QString candidate = QDir(basePath).filePath(QStringLiteral("color-schemes/") + fileName);
        if (QFileInfo::exists(candidate))
            return candidate;
    }

    return {};
}

void notifyKdePaletteChanged()
{
    QDBusMessage message = QDBusMessage::createSignal(QStringLiteral("/KGlobalSettings"),
                                                       QStringLiteral("org.kde.KGlobalSettings"),
                                                       QStringLiteral("notifyChange"));
    message.setArguments({0, 0});
    QDBusConnection::sessionBus().send(message);
}

}

AppearanceController::AppearanceController(QObject *parent)
    : QObject(parent)
    , m_theme(new MauiMan::ThemeManager(this))
{
    connect(m_theme, &MauiMan::ThemeManager::adaptiveColorSchemeEnabledChanged,
            this, &AppearanceController::refresh);
    connect(m_theme, &MauiMan::ThemeManager::adaptiveColorSchemeSourceChanged,
            this, &AppearanceController::refresh);
    connect(&m_wallpaperProcess, &QProcess::stateChanged, this, [this] { Q_EMIT changed(); });
    connect(&m_wallpaperProcess, &QProcess::errorOccurred, this, [this](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart) {
            m_error = tr("Could not start Workspace Settings to apply wallpaper colors.");
            refresh();
        }
    });
    connect(&m_wallpaperProcess, qOverload<int, QProcess::ExitStatus>(&QProcess::finished),
            this, [this](int code, QProcess::ExitStatus status) {
        if (code != 0 || status != QProcess::NormalExit)
            m_error = tr("Could not update your wallpaper settings. Try again or use Workspace Settings.");
        refresh();
    });
    m_reloadTimer.setSingleShot(true);
    m_reloadTimer.setInterval(150);
    const auto schedule = [this] { m_reloadTimer.start(); };
    connect(&m_watcher, &QFileSystemWatcher::fileChanged, this, schedule);
    connect(&m_watcher, &QFileSystemWatcher::directoryChanged, this, schedule);
    connect(&m_reloadTimer, &QTimer::timeout, this, &AppearanceController::refresh);
    refresh();
}

QString AppearanceController::schemeName(bool dark) const
{
    const QString key = dark ? QStringLiteral("ColorScheme/darkColors") : QStringLiteral("ColorScheme/lighColors");
    const QString fallback = dark ? QStringLiteral("CatppuccinMochaNitrux") : QStringLiteral("CatppuccinLatteNitrux");
    const QSettings user(QDir::home().filePath(QStringLiteral(".config/valenz/valenz.conf")), QSettings::IniFormat);
    const QSettings distro(QStringLiteral("/etc/valenz/valenz.conf"), QSettings::IniFormat);
    return user.value(key, distro.value(key, fallback)).toString().trimmed();
}

bool AppearanceController::wallpaperColorsEnabled() const
{
    return m_theme->adaptiveColorSchemeEnabled();
}

bool AppearanceController::lightSelected() const
{
    return !wallpaperColorsEnabled() && m_scheme.compare(schemeName(false), Qt::CaseInsensitive) == 0;
}

bool AppearanceController::darkSelected() const
{
    return !wallpaperColorsEnabled() && m_scheme.compare(schemeName(true), Qt::CaseInsensitive) == 0;
}

bool AppearanceController::lightAvailable() const { return !colorSchemeFilePath(schemeName(false)).isEmpty(); }
bool AppearanceController::darkAvailable() const { return !colorSchemeFilePath(schemeName(true)).isEmpty(); }

void AppearanceController::setWallpaperColorsEnabled(bool enabled)
{
    if (applying() || wallpaperColorsEnabled() == enabled)
        return;
    m_error.clear();
    const QString executable = QStandardPaths::findExecutable(QStringLiteral("maui-settings"));
    if (executable.isEmpty()) {
        m_error = tr("Could not start Workspace Settings to apply wallpaper colors.");
        Q_EMIT changed();
        return;
    }
    m_wallpaperProcess.start(executable, {QStringLiteral("--set-wallpaper-colors"),
                                        enabled ? QStringLiteral("on") : QStringLiteral("off")});
}

QVariantList AppearanceController::wallpaperChoices() const
{
    const QStringList names {
        QStringLiteral("Arcs"), QStringLiteral("ChangeTheRules"), QStringLiteral("ChangeTheRules-Light"),
        QStringLiteral("Randa_2"), QStringLiteral("Green")
    };
    const QStringList images {
        QStringLiteral("3024x2016.jpg"), QStringLiteral("2560x1440.png"), QStringLiteral("2560x1440.png"),
        QStringLiteral("2624x1968.png"), QStringLiteral("4608x3072.jpg")
    };
    QVariantList choices;
    for (qsizetype i = 0; i < names.size(); ++i) {
        const QString base = QStringLiteral("wallpapers/") + names[i] + QStringLiteral("/contents/");
        const QString path = QStandardPaths::locate(QStandardPaths::GenericDataLocation, base + QStringLiteral("images/") + images[i]);
        const QString preview = QStandardPaths::locate(QStandardPaths::GenericDataLocation,
            base + (names[i] == QStringLiteral("Green") ? QStringLiteral("screenshot.jpg") : QStringLiteral("screenshot.png")));
        choices.append(QVariantMap {
            {QStringLiteral("name"), names[i]},
            {QStringLiteral("path"), path.isEmpty() ? QString() : QFileInfo(path).canonicalFilePath()},
            {QStringLiteral("preview"), preview.isEmpty() ? QUrl() : QUrl::fromLocalFile(preview)}
        });
    }
    return choices;
}

QString AppearanceController::currentWallpaper() const
{
    return QFileInfo(m_theme->adaptiveColorSchemeSource()).canonicalFilePath();
}

void AppearanceController::selectWallpaper(const QString &path)
{
    if (applying())
        return;
    m_error.clear();
    const QString selectedPath = !path.isEmpty() && path == currentWallpaper()
        ? QStandardPaths::locate(QStandardPaths::GenericDataLocation,
                                QStringLiteral("wallpapers/Blossom/contents/images/2560x1440.png"))
        : path;
    const QString executable = QStandardPaths::findExecutable(QStringLiteral("maui-settings"));
    if (selectedPath.isEmpty() || executable.isEmpty()) {
        m_error = tr("This wallpaper is not available. You can choose another one in Workspace Settings.");
        Q_EMIT changed();
        return;
    }
    m_wallpaperProcess.start(executable, {QStringLiteral("--set-wallpaper"), selectedPath});
}

bool AppearanceController::marinaAutoHide() const
{
    const QSettings settings(marinaConfigPath(), QSettings::IniFormat);
    return settings.value(QStringLiteral("Behavior/autoHide"), false).toBool();
}

void AppearanceController::setMarinaAutoHide(bool enabled)
{
    writeMarinaSetting(QStringLiteral("Behavior/autoHide"), enabled);
}

int AppearanceController::marinaIconSize() const
{
    const QSettings settings(marinaConfigPath(), QSettings::IniFormat);
    return qBound(32, settings.value(QStringLiteral("Appearance/iconSize"), 48).toInt(), 96);
}

void AppearanceController::setMarinaIconSize(int size)
{
    writeMarinaSetting(QStringLiteral("Appearance/iconSize"), qBound(32, size, 96));
}

void AppearanceController::writeMarinaSetting(const QString &key, const QVariant &value)
{
    m_error.clear();
    QDir().mkpath(QFileInfo(marinaConfigPath()).absolutePath());
    QSettings settings(marinaConfigPath(), QSettings::IniFormat);
    settings.setValue(key, value);
    settings.sync();
    if (settings.status() != QSettings::NoError)
        m_error = tr("Your dock settings could not be saved. Try again or set them up later in Workspace Settings.");
    refresh();
}

void AppearanceController::refresh()
{
    const auto settings = KSharedConfig::openConfig(kdeGlobalsPath(), KConfig::SimpleConfig);
    settings->reparseConfiguration();
    m_scheme = KConfigGroup(settings, QStringLiteral("General")).readEntry(QStringLiteral("ColorScheme"), QString()).trimmed();
    if (m_scheme.isEmpty())
        m_scheme = KConfigGroup(settings, QStringLiteral("KDE")).readEntry(QStringLiteral("ColorScheme"), QString()).trimmed();
    if (!wallpaperColorsEnabled()) {
        const QPalette palette = KColorScheme::createApplicationPalette(settings);
        if (QGuiApplication::palette() != palette)
            QGuiApplication::setPalette(palette);
    }
    for (const QString &path : {QDir::home().filePath(QStringLiteral(".config")),
                               QDir::home().filePath(QStringLiteral(".config/valenz")),
                               QDir::home().filePath(QStringLiteral(".config/marina")),
                               marinaConfigPath(),
                               kdeGlobalsPath(),
                               QDir::home().filePath(QStringLiteral(".config/valenz/valenz.conf"))}) {
        if (QFileInfo::exists(path) && !m_watcher.files().contains(path) && !m_watcher.directories().contains(path))
            m_watcher.addPath(path);
    }
    Q_EMIT changed();
}

void AppearanceController::apply(bool dark)
{
    m_error.clear();
    if (wallpaperColorsEnabled() || changingWallpaperColors()) {
        Q_EMIT changed();
        return;
    }
    const QString scheme = schemeName(dark);
    const QString sourcePath = colorSchemeFilePath(scheme);
    if (sourcePath.isEmpty()) {
        m_error = tr("This appearance is not available. You can choose another one or set it up later in Workspace Settings.");
        Q_EMIT changed();
        return;
    }

    const KSharedConfigPtr target = KSharedConfig::openConfig(kdeGlobalsPath(), KConfig::SimpleConfig);
    const KSharedConfigPtr source = KSharedConfig::openConfig(sourcePath, KConfig::SimpleConfig);
    const QStringList colorGroups {
        QStringLiteral("Colors:View"), QStringLiteral("Colors:Window"), QStringLiteral("Colors:Button"),
        QStringLiteral("Colors:Selection"), QStringLiteral("Colors:Tooltip"), QStringLiteral("Colors:Complementary"),
        QStringLiteral("Colors:Header"), QStringLiteral("ColorEffects:Inactive"), QStringLiteral("ColorEffects:Disabled")
    };

    for (const QString &group : colorGroups)
    {
        KConfigGroup targetGroup(target, group);
        targetGroup.deleteGroup();
        KConfigGroup sourceGroup(source, group);
        if (sourceGroup.exists())
            sourceGroup.copyTo(&targetGroup);
    }

    KConfigGroup sourceWindowManager(source, QStringLiteral("WM"));
    KConfigGroup targetWindowManager(target, QStringLiteral("WM"));
    for (const QString &key : {QStringLiteral("activeBackground"), QStringLiteral("activeForeground"), QStringLiteral("inactiveBackground"), QStringLiteral("inactiveForeground"), QStringLiteral("activeBlend"), QStringLiteral("inactiveBlend")})
    {
        if (sourceWindowManager.hasKey(key))
            targetWindowManager.writeEntry(key, sourceWindowManager.readEntry(key, QString()));
    }

    KConfigGroup sourceKde(source, QStringLiteral("KDE"));
    KConfigGroup targetKde(target, QStringLiteral("KDE"));
    for (const QString &key : {QStringLiteral("frameContrast"), QStringLiteral("contrast")})
    {
        if (sourceKde.hasKey(key))
            targetKde.writeEntry(key, sourceKde.readEntry(key, QString()));
    }

    QFile schemeFile(sourcePath);
    if (schemeFile.open(QIODevice::ReadOnly))
    {
        QCryptographicHash hash(QCryptographicHash::Sha1);
        hash.addData(&schemeFile);
        KConfigGroup(target, QStringLiteral("General")).writeEntry(QStringLiteral("ColorSchemeHash"), QString::fromLatin1(hash.result().toHex()));
    }
    KConfigGroup(target, QStringLiteral("General")).writeEntry(QStringLiteral("ColorScheme"), scheme);
    if (!target->sync()) {
        m_error = tr("Could not save your appearance. Try again.");
        Q_EMIT changed();
        return;
    }

    notifyKdePaletteChanged();
    refresh();

    const QSettings settings(QStringLiteral("Maui"), QStringLiteral("maui-settings"));
    if (settings.value(QStringLiteral("WallpaperColors/SynchronizeVicinae"), false).toBool()) {
        const QString executable = QStandardPaths::findExecutable(QStringLiteral("maui-settings"));
        if (executable.isEmpty()
            || !QProcess::startDetached(executable, {QStringLiteral("--synchronize-vicinae")}))
            qWarning() << "Could not start Maui Settings to synchronize Vicinae";
    }
}

