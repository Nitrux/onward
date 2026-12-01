import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.mauikit.controls as Maui

ColumnLayout {
    id: wirelessPage
    required property real viewportHeight
    required property real viewportMargin
    property var selectedNetwork: null
    Layout.maximumWidth: Maui.Style.units.gridUnit * 36
    spacing: Maui.Style.space.big

    onVisibleChanged: {
        selectedNetwork = null
        passwordField.clear()
        if (visible && wirelessController.enabled)
            wirelessController.requestScan()
    }

    Connections {
        target: wirelessController
        property bool wasEnabled: false
        Component.onCompleted: wasEnabled = wirelessController.enabled
        function onChanged() {
            const justEnabled = !wasEnabled && wirelessController.enabled
            wasEnabled = wirelessController.enabled
            if (wirelessPage.visible && justEnabled)
                wirelessController.requestScan()
        }
    }

    Maui.SectionHeader {
        id: wirelessHeader
        Layout.fillWidth: true
        Layout.topMargin: Math.max(0, 36 - wirelessPage.viewportMargin)
        text1: qsTr("Connect to the Internet")
        text2: qsTr("Choose a wireless network to get online. You can also continue and set this up later in Workspace Settings.")
        label1.font.pointSize: Maui.Style.fontSizes.enormous * 2
        label1.horizontalAlignment: Text.AlignHCenter
        label1.wrapMode: Text.Wrap
        label2.horizontalAlignment: Text.AlignHCenter
        label2.wrapMode: Text.Wrap
        property real reveal: 0
        NumberAnimation on reveal {
            running: wirelessHeader.visible && wirelessPage.Window.window && wirelessPage.Window.window.visible
            from: 0
            to: 3
            duration: Maui.Style.enableEffects ? Maui.Style.units.longDuration * 9 : 0
        }
        opacity: Math.min(1, reveal)
        transform: Translate {
            readonly property real travel: Math.max(0, (wirelessPage.viewportHeight - wirelessHeader.height) / 2 - wirelessPage.y - wirelessHeader.y)
            readonly property real progress: Math.max(0, Math.min(1, wirelessHeader.reveal - 1))
            y: travel * (1 - progress * progress * (3 - 2 * progress))
        }
    }

    Rectangle {
        id: connectionCard
        opacity: Math.max(0, wirelessHeader.reveal - 2)
        Layout.fillWidth: true
        implicitHeight: connectionLayout.implicitHeight + Maui.Style.contentMargins * 2
        radius: Maui.Style.radiusV
        color: Maui.Theme.alternateBackgroundColor
        border.color: Maui.Theme.backgroundColor

        ColumnLayout {
            id: connectionLayout
            anchors.fill: parent
            anchors.margins: Maui.Style.contentMargins
            spacing: Maui.Style.space.small

            Maui.SectionHeader {
                Layout.fillWidth: true
                text1: qsTr("Connect to a Network")
                text2: qsTr("Turn on Wi-Fi and scan for nearby wireless networks.")
                label2.wrapMode: Text.Wrap
            }

            Maui.FlexSectionItem {
                Layout.fillWidth: true
                visible: wirelessController.connectionStatus.length > 0
                flat: false
                iconSource: "emblem-default"
                label1.text: qsTr("Connected to a network")
                label2.text: wirelessController.connectionStatus
                label2.wrapMode: Text.Wrap
            }

            Maui.FlexSectionItem {
                id: wifiRow
                Layout.fillWidth: true
                flat: true
                label1.text: qsTr("Wi-Fi")
                label2.text: wirelessController.hardwareEnabled
                             ? qsTr("Connect automatically when your network is available.")
                             : qsTr("Wi-Fi is blocked by the hardware switch. Enable it to connect.")
                label2.wrapMode: Text.Wrap
                template.content: Switch {
                    Accessible.name: wifiRow.label1.text
                    checked: wirelessController.enabled
                    enabled: wirelessController.hardwareEnabled && !wirelessController.connecting
                    onClicked: wirelessController.enabled = checked
                }
            }

            Maui.FlexSectionItem {
                id: scanRow
                Layout.fillWidth: true
                visible: wirelessController.enabled && wirelessController.hardwareEnabled
                flat: true
                enabled: !wirelessController.scanning && !wirelessController.connecting
                label1.text: qsTr("Scan for networks")
                label1.elide: Text.ElideRight
                label2.text: wirelessController.scanning
                             ? qsTr("Scanning for nearby wireless networks…")
                             : qsTr("Refresh the list of nearby access points.")
                label2.wrapMode: Text.Wrap
                template.content: Button {
                    text: qsTr("Scan")
                    onClicked: wirelessController.requestScan()
                }
            }

        }
    }

    Rectangle {
        opacity: Math.max(0, wirelessHeader.reveal - 2)
        Layout.fillWidth: true
        visible: wirelessController.enabled && wirelessController.hardwareEnabled
        implicitHeight: networkLayout.implicitHeight + Maui.Style.contentMargins * 2
        radius: Maui.Style.radiusV
        color: Maui.Theme.alternateBackgroundColor
        border.color: Maui.Theme.backgroundColor

        ColumnLayout {
            id: networkLayout
            anchors.fill: parent
            anchors.margins: Maui.Style.contentMargins
            spacing: Maui.Style.space.small

            Maui.SectionHeader {
                id: availableNetworksHeader
                Layout.fillWidth: true
                visible: wirelessController.enabled && wirelessController.hardwareEnabled
                text1: qsTr("Available Networks")
                text2: wirelessController.scanning ? qsTr("Searching for wireless networks…")
                       : wirelessController.connecting ? qsTr("Connecting to your network…")
                       : qsTr("Select a network below.")
                label2.wrapMode: Text.Wrap
            }

            Maui.ListBrowser {
                id: networkList
                Layout.fillWidth: true
                visible: count > 0
                clip: true
                padding: 0
                spacing: networkLayout.spacing
                autoSelectFirstItem: false
                verticalScrollBarPolicy: ScrollBar.AsNeeded
                implicitHeight: Math.min(contentHeight, Math.max(Maui.Style.rowHeight,
                    wirelessPage.viewportHeight
                    - wirelessHeader.implicitHeight - wirelessHeader.Layout.topMargin
                    - wirelessPage.spacing * 2 - Maui.Style.contentMargins * 2
                    - connectionCard.implicitHeight
                    - (availableNetworksHeader.visible ? availableNetworksHeader.implicitHeight + networkLayout.spacing : 0)
                    - (passwordCard.visible ? passwordCard.implicitHeight + wirelessPage.spacing : 0)
                    - (networkError.visible ? networkError.implicitHeight + wirelessPage.spacing : 0)))
                model: wirelessController.enabled && wirelessController.hardwareEnabled
                       ? wirelessController.networks.filter(network => network.signalStrength >= 30).slice(0, 16)
                       : []
                delegate: Maui.ListBrowserDelegate {
                    required property var modelData
                    width: ListView.view.width
                    label1.text: modelData.ssid
                    label2.text: modelData.connected ? qsTr("Connected")
                                 : !modelData.supported ? qsTr("Enterprise network — configure in Maui Settings > Network")
                                 : modelData.saved ? qsTr("Saved • %1% signal").arg(modelData.signalStrength)
                                 : modelData.secure ? qsTr("Secured • %1% signal").arg(modelData.signalStrength)
                                 : qsTr("Open • %1% signal").arg(modelData.signalStrength)
                    label2.wrapMode: Text.Wrap
                    iconSource: modelData.secure ? "network-wireless-encrypted" : "network-wireless"
                    enabled: !wirelessController.connecting && !modelData.connected && modelData.supported
                    onClicked: {
                        passwordField.clear()
                        if (modelData.passwordRequired) {
                            wirelessPage.selectedNetwork = modelData
                            passwordField.forceActiveFocus()
                        } else {
                            wirelessPage.selectedNetwork = null
                            wirelessController.connectNetwork(modelData.devicePath, modelData.accessPointPath, "")
                        }
                    }
                }
            }

            Maui.FlexSectionItem {
                Layout.fillWidth: true
                visible: wirelessController.enabled && wirelessController.hardwareEnabled
                         && !wirelessController.scanning && networkList.count === 0
                flat: false
                iconSource: "emblem-warning"
                label1.text: qsTr("No networks found")
                label2.text: qsTr("No networks found. Search again or move closer to your wireless access point.")
                label2.wrapMode: Text.Wrap
            }
        }
    }

    Rectangle {
        id: passwordCard
        opacity: Math.max(0, wirelessHeader.reveal - 2)
        Layout.fillWidth: true
        visible: wirelessPage.selectedNetwork !== null && wirelessController.enabled
                 && wirelessController.hardwareEnabled && !wirelessController.connecting
        implicitHeight: passwordLayout.implicitHeight + Maui.Style.contentMargins * 2
        radius: Maui.Style.radiusV
        color: Maui.Theme.alternateBackgroundColor
        border.color: Maui.Theme.backgroundColor

        ColumnLayout {
            id: passwordLayout
            anchors.fill: parent
            anchors.margins: Maui.Style.contentMargins
            spacing: Maui.Style.space.small

            Maui.SectionHeader {
                Layout.fillWidth: true
                text1: wirelessPage.selectedNetwork ? qsTr("Join %1").arg(wirelessPage.selectedNetwork.ssid) : ""
                text2: wirelessPage.selectedNetwork && wirelessPage.selectedNetwork.saved
                       ? qsTr("Leave the password empty to use the saved password, or enter a new one to try again.")
                       : qsTr("Enter the password for this network.")
                label1.wrapMode: Text.Wrap
                label2.wrapMode: Text.Wrap
            }

            Maui.PasswordField {
                id: passwordField
                Layout.fillWidth: true
                placeholderText: qsTr("Password")
                Accessible.name: qsTr("Network password")
                onAccepted: if (joinAction.enabled) joinAction.trigger()
            }

            Action {
                id: joinAction
                text: qsTr("Join")
                enabled: !!wirelessPage.selectedNetwork && !wirelessController.connecting
                         && (wirelessPage.selectedNetwork.saved || passwordField.text.length > 0)
                onTriggered: {
                    const network = wirelessPage.selectedNetwork
                    wirelessController.connectNetwork(network.devicePath, network.accessPointPath, passwordField.text)
                    passwordField.clear()
                    wirelessPage.selectedNetwork = null
                }
            }

            RowLayout {
                spacing: Maui.Style.space.small
                Button { action: joinAction }
                Button {
                    text: qsTr("Cancel")
                    onClicked: {
                        passwordField.clear()
                        wirelessPage.selectedNetwork = null
                    }
                }
            }
        }
    }

    Label {
        id: networkError
        opacity: Math.max(0, wirelessHeader.reveal - 2)
        Layout.fillWidth: true
        visible: wirelessController.errorMessage.length > 0
        text: wirelessController.errorMessage
        wrapMode: Text.Wrap
        Accessible.role: Accessible.AlertMessage
    }
}
