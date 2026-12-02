// SPDX-License-Identifier: BSD-3-Clause
// Copyright 2026 Nitrux Latinoamericana S.C. <hello@nxos.org>

#pragma once

#include <QObject>
#include <QFileSystemWatcher>
#include <QTimer>
#include <QVariant>
#include <QProcess>

namespace MauiMan { class ThemeManager; }

class AppearanceController : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool lightSelected READ lightSelected NOTIFY changed)
    Q_PROPERTY(bool darkSelected READ darkSelected NOTIFY changed)
    Q_PROPERTY(bool lightAvailable READ lightAvailable NOTIFY changed)
    Q_PROPERTY(bool darkAvailable READ darkAvailable NOTIFY changed)
    Q_PROPERTY(bool wallpaperColorsEnabled READ wallpaperColorsEnabled WRITE setWallpaperColorsEnabled NOTIFY changed)
    Q_PROPERTY(QVariantList wallpaperChoices READ wallpaperChoices CONSTANT)
    Q_PROPERTY(QString currentWallpaper READ currentWallpaper NOTIFY changed)
    Q_PROPERTY(bool applying READ applying NOTIFY changed)
    Q_PROPERTY(bool changingWallpaperColors READ changingWallpaperColors NOTIFY changed)
    Q_PROPERTY(bool marinaAutoHide READ marinaAutoHide WRITE setMarinaAutoHide NOTIFY changed)
    Q_PROPERTY(int marinaIconSize READ marinaIconSize WRITE setMarinaIconSize NOTIFY changed)
    Q_PROPERTY(QString errorMessage READ errorMessage NOTIFY changed)

public:
    explicit AppearanceController(QObject *parent = nullptr);
    bool wallpaperColorsEnabled() const;
    bool lightSelected() const;
    bool darkSelected() const;
    bool lightAvailable() const;
    bool darkAvailable() const;
    QVariantList wallpaperChoices() const;
    QString currentWallpaper() const;
    Q_INVOKABLE void selectWallpaper(const QString &path);
    bool applying() const { return m_wallpaperProcess.state() != QProcess::NotRunning; }
    bool changingWallpaperColors() const
    {
        return applying() && m_wallpaperProcess.arguments().contains(QStringLiteral("--set-wallpaper-colors"));
    }
    void setWallpaperColorsEnabled(bool enabled);
    bool marinaAutoHide() const;
    void setMarinaAutoHide(bool enabled);
    int marinaIconSize() const;
    void setMarinaIconSize(int size);
    QString errorMessage() const { return m_error; }
    Q_INVOKABLE void apply(bool dark);
    Q_INVOKABLE void refresh();

Q_SIGNALS:
    void changed();

private:
    QString schemeName(bool dark) const;
    void writeMarinaSetting(const QString &key, const QVariant &value);
    QString m_scheme;
    QString m_error;
    MauiMan::ThemeManager *m_theme;
    QFileSystemWatcher m_watcher;
    QTimer m_reloadTimer;
    QProcess m_wallpaperProcess;
};
