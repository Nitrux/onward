import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import org.mauikit.controls as Maui

ColumnLayout {
    id: appearancePage
    required property real viewportHeight
    required property bool wide
    Layout.maximumWidth: Maui.Style.units.gridUnit * 56
    spacing: Maui.Style.space.big

    onVisibleChanged: if (visible) appearanceController.refresh()

    Maui.SectionHeader {
        id: appearanceHeader
        Layout.fillWidth: true
        text1: qsTr("Select an Appearance")
        text2: qsTr("Choose a light or dark look for your workspace. You can change this any time from Valenz or Workspace Settings.")
        label1.font.pointSize: Maui.Style.fontSizes.enormous * 2
        label1.horizontalAlignment: Text.AlignHCenter
        label1.wrapMode: Text.Wrap
        label2.horizontalAlignment: Text.AlignHCenter
        label2.wrapMode: Text.Wrap
        property real reveal: 0
        NumberAnimation on reveal {
            running: appearanceHeader.visible && appearancePage.Window.window && appearancePage.Window.window.visible
            from: 0
            to: 3
            duration: Maui.Style.enableEffects ? Maui.Style.units.longDuration * 9 : 0
        }
        opacity: Math.min(1, reveal)
        transform: Translate {
            readonly property real travel: Math.max(0, (appearancePage.viewportHeight - appearanceHeader.height) / 2 - appearancePage.y - appearanceHeader.y)
            readonly property real progress: Math.max(0, Math.min(1, appearanceHeader.reveal - 1))
            y: travel * (1 - progress * progress * (3 - 2 * progress))
        }
    }

    Maui.FlexSectionItem {
        Layout.fillWidth: true
        Layout.minimumHeight: implicitHeight
        visible: appearanceController.wallpaperColorsEnabled
        opacity: Math.max(0, appearanceHeader.reveal - 2)
        flat: false
        iconSource: "emblem-warning"
        label1.text: qsTr("Custom color scheme active")
        label2.text: qsTr("Use Workspace Settings to change themes.")
        label2.wrapMode: Text.Wrap
    }

    GridLayout {
        Layout.fillWidth: true
        columns: appearancePage.wide ? 2 : 1
        rowSpacing: Maui.Style.space.medium
        columnSpacing: rowSpacing
        opacity: Math.max(0, appearanceHeader.reveal - 2)

        Repeater {
            model: [
                { dark: false, title: qsTr("Light"), preview: "appearance/light.svg" },
                { dark: true, title: qsTr("Dark"), preview: "appearance/dark.svg" }
            ]
            delegate: Maui.GridBrowserDelegate {
                required property var modelData
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: Maui.Style.units.gridUnit * 24
                implicitHeight: Math.max(0, width - leftPadding - rightPadding) * 5 / 8
                                + topPadding + bottomPadding + template.labelSizeHint + spacing
                flat: false
                checked: modelData.dark ? appearanceController.darkSelected : appearanceController.lightSelected
                checkedIconSource: "emblem-default"
                enabled: !appearanceController.wallpaperColorsEnabled && !appearanceController.changingWallpaperColors
                         && (modelData.dark ? appearanceController.darkAvailable : appearanceController.lightAvailable)
                layer.enabled: !enabled
                layer.effect: MultiEffect {
                    saturation: -1
                }
                imageSource: Qt.resolvedUrl(modelData.preview)
                imageWidth: Math.ceil(Math.max(0, width - leftPadding - rightPadding) * Screen.devicePixelRatio)
                imageHeight: Math.ceil(imageWidth * 5 / 8)
                fillMode: Image.PreserveAspectFit
                label1.text: modelData.title
                label2.text: !enabled ? qsTr("Not available") : checked ? qsTr("Selected") : qsTr("Choose this appearance")
                label2.wrapMode: Text.Wrap
                Accessible.role: Accessible.RadioButton
                Accessible.name: modelData.title
                Accessible.checkable: true
                Accessible.checked: checked
                onClicked: appearanceController.apply(modelData.dark)
            }
        }
    }

    Rectangle {
        Layout.fillWidth: true
        opacity: Math.max(0, appearanceHeader.reveal - 2)
        implicitHeight: wallpaperColorsLayout.implicitHeight + Maui.Style.contentMargins * 2
        radius: Maui.Style.radiusV
        color: Maui.Theme.alternateBackgroundColor
        border.color: Maui.Theme.backgroundColor

        ColumnLayout {
            id: wallpaperColorsLayout
            anchors.fill: parent
            anchors.margins: Maui.Style.contentMargins
            spacing: Maui.Style.space.small

            Maui.SectionHeader {
                Layout.fillWidth: true
                text1: qsTr("Wallpaper colors")
                text2: qsTr("Match your workspace colors to your wallpaper.")
                label2.wrapMode: Text.Wrap
            }

            Maui.FlexSectionItem {
                id: wallpaperColorsRow
                Layout.fillWidth: true
                flat: true
                label1.text: qsTr("Use wallpaper colors")
                label2.text: qsTr("Derive the full MauiKit palette from the selected wallpaper.")
                label2.wrapMode: Text.Wrap
                template.content: Switch {
                    Accessible.name: wallpaperColorsRow.label1.text
                    enabled: !appearanceController.applying
                    checked: appearanceController.wallpaperColorsEnabled
                    onToggled: appearanceController.wallpaperColorsEnabled = checked
                }
            }

            Maui.FlexSectionItem {
                Layout.fillWidth: true
                visible: appearanceController.wallpaperColorsEnabled
                flat: false
                iconSource: "emblem-info"
                label1.text: qsTr("More color options")
                label2.text: qsTr("Use Workspace Settings to synchronize window border colors and Vicinae with your theme.")
                label2.wrapMode: Text.Wrap
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Maui.Style.space.small

                Repeater {
                    model: appearanceController.wallpaperChoices
                    delegate: Maui.GridBrowserDelegate {
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.minimumWidth: 0
                        Layout.preferredWidth: Maui.Style.units.gridUnit * 8
                        implicitHeight: Math.max(0, width - leftPadding - rightPadding) * 2 / 3
                                        + topPadding + bottomPadding + template.labelSizeHint + spacing
                        flat: false
                        enabled: !appearanceController.applying && modelData.path.length > 0
                        checked: modelData.path.length > 0 && appearanceController.currentWallpaper === modelData.path
                        checkedIconSource: "emblem-default"
                        imageSource: modelData.preview
                        imageWidth: Math.ceil(Math.max(0, width - leftPadding - rightPadding) * Screen.devicePixelRatio)
                        imageHeight: Math.ceil(imageWidth * 2 / 3)
                        fillMode: Image.PreserveAspectCrop
                        label1.text: modelData.name
                        Accessible.role: Accessible.RadioButton
                        Accessible.name: modelData.name
                        Accessible.checkable: true
                        Accessible.checked: checked
                        onClicked: appearanceController.selectWallpaper(modelData.path)
                    }
                }
            }
        }
    }

    Rectangle {
        Layout.fillWidth: true
        opacity: Math.max(0, appearanceHeader.reveal - 2)
        implicitHeight: dockLayout.implicitHeight + Maui.Style.contentMargins * 2
        radius: Maui.Style.radiusV
        color: Maui.Theme.alternateBackgroundColor
        border.color: Maui.Theme.backgroundColor

        ColumnLayout {
            id: dockLayout
            anchors.fill: parent
            anchors.margins: Maui.Style.contentMargins
            spacing: Maui.Style.space.small

            Maui.SectionHeader {
                Layout.fillWidth: true
                text1: qsTr("Dock")
                text2: qsTr("Choose your dock icon size and whether it stays visible.")
                label2.wrapMode: Text.Wrap
            }

            Maui.FlexSectionItem {
                id: autoHideRow
                Layout.fillWidth: true
                flat: true
                label1.text: qsTr("Auto-hide")
                label2.text: qsTr("Hide Marina until the pointer reaches its screen edge.")
                label2.wrapMode: Text.Wrap
                template.content: Switch {
                    Accessible.name: autoHideRow.label1.text
                    checked: appearanceController.marinaAutoHide
                    onToggled: appearanceController.marinaAutoHide = checked
                }
            }

            Maui.FlexSectionItem {
                id: iconSizeRow
                Layout.fillWidth: true
                flat: true
                label1.text: qsTr("Icon size")
                label2.text: qsTr("Launcher icon size in pixels.")
                label2.wrapMode: Text.Wrap
                template.content: SpinBox {
                    Accessible.name: iconSizeRow.label1.text
                    from: 32
                    to: 96
                    value: appearanceController.marinaIconSize
                    onValueModified: appearanceController.marinaIconSize = value
                }
            }
        }
    }

    Maui.FlexSectionItem {
        Layout.fillWidth: true
        Layout.minimumHeight: implicitHeight
        opacity: Math.max(0, appearanceHeader.reveal - 2)
        flat: false
        iconSource: "emblem-info"
        label1.text: qsTr("Customize your login screen")
        label2.text: qsTr("To change QMLGreet’s appearance, open Workspace Settings. Administrator authentication is required.")
        label2.wrapMode: Text.Wrap
    }

    Maui.FlexSectionItem {
        Layout.fillWidth: true
        visible: appearanceController.errorMessage.length > 0
        opacity: Math.max(0, appearanceHeader.reveal - 2)
        flat: false
        iconSource: "emblem-error"
        label1.text: qsTr("Could not apply appearance")
        label2.text: appearanceController.errorMessage
        label2.wrapMode: Text.Wrap
    }
}
