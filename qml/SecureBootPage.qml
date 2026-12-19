import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.mauikit.controls as Maui

ColumnLayout {
    id: secureBootPage
    required property real viewportHeight
    Layout.maximumWidth: Maui.Style.units.gridUnit * 36
    spacing: Maui.Style.space.big

    Maui.SectionHeader {
        id: secureBootHeader
        Layout.fillWidth: true
        text1: qsTr("Configure Secure Boot")
        text2: qsTr("Nitrux supports Secure Boot. Use Secure Boot Manager to enroll the Nitrux certificates, then reboot and approve the enrollment in MOK Manager using the password you chose.")
        label1.font.pointSize: Maui.Style.fontSizes.enormous * 2
        label1.horizontalAlignment: Text.AlignHCenter
        label1.wrapMode: Text.Wrap
        label2.horizontalAlignment: Text.AlignHCenter
        label2.wrapMode: Text.Wrap
        property real reveal: 0
        NumberAnimation on reveal {
            running: secureBootHeader.visible && secureBootPage.Window.window && secureBootPage.Window.window.visible
            from: 0
            to: 3
            duration: Maui.Style.enableEffects ? Maui.Style.units.longDuration * 9 : 0
        }
        opacity: Math.min(1, reveal)
        transform: Translate {
            readonly property real travel: Math.max(0, (secureBootPage.viewportHeight - secureBootHeader.height) / 2 - secureBootPage.y - secureBootHeader.y)
            readonly property real progress: Math.max(0, Math.min(1, secureBootHeader.reveal - 1))
            y: travel * (1 - progress * progress * (3 - 2 * progress))
        }
    }

    Maui.FlexSectionItem {
        Layout.fillWidth: true
        opacity: Math.max(0, secureBootHeader.reveal - 2)
        flat: false
        iconSource: secureBootController.status === "enabled" ? "emblem-default" : "emblem-warning"
        label1.text: secureBootController.status === "enabled" ? qsTr("Secure Boot is enabled")
                     : secureBootController.status === "disabled" ? qsTr("Secure Boot is disabled")
                     : qsTr("Secure Boot status is unavailable")
        label2.text: qsTr("Secure Boot helps block unauthorized software at startup.")
        label2.wrapMode: Text.Wrap
    }

    Button {
        visible: secureBootController.status !== "enabled"
        Layout.alignment: Qt.AlignHCenter
        opacity: Math.max(0, secureBootHeader.reveal - 2)
        text: qsTr("Open Secure Boot Manager")
        onClicked: {
            if (!secureBootController.launch())
                launchError.dispatch()
        }
    }

    Maui.Notification {
        id: launchError
        iconName: "emblem-error"
        title: qsTr("Secure Boot Manager")
        message: qsTr("Could not open Secure Boot Manager. Make sure it is installed and try again.")
    }
}
