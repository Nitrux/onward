import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.mauikit.controls as Maui

ColumnLayout {
    id: screenLockPage
    required property real viewportHeight
    property bool primaryReady: false
    property string credentialFeedback: ""
    property bool readerAvailable: false
    property bool readerChecked: false
    property bool fingerprintsAvailable: false
    property var enrolledFingers: []
    property string enrollmentStep: "list"
    property string enrollmentFeedback: ""
    property string scanType: ""
    property int acceptedScans: 0
    property int totalScans: 0
    property string pinStep: "create"
    property string draftPin: ""
    readonly property var fingerChoices: [
        { key: "right-index-finger", name: qsTr("Right index finger") },
        { key: "left-index-finger", name: qsTr("Left index finger") },
        { key: "right-thumb", name: qsTr("Right thumb") },
        { key: "left-thumb", name: qsTr("Left thumb") },
        { key: "right-middle-finger", name: qsTr("Right middle finger") },
        { key: "left-middle-finger", name: qsTr("Left middle finger") },
        { key: "right-ring-finger", name: qsTr("Right ring finger") },
        { key: "left-ring-finger", name: qsTr("Left ring finger") },
        { key: "right-little-finger", name: qsTr("Right little finger") },
        { key: "left-little-finger", name: qsTr("Left little finger") }
    ]
    readonly property var remainingFingers: fingerChoices.filter(finger => !enrolledFingers.includes(finger.key))
    Layout.maximumWidth: Maui.Style.units.gridUnit * 36
    spacing: Maui.Style.space.big

    function clearCredentials() {
        draftPin = ""
        pinStep = "create"
        if (pinField)
            pinField.clear()
    }

    function submitPin() {
        if (!pinField.canSubmit)
            return
        credentialFeedback = ""
        if (pinStep === "create") {
            draftPin = pinField.text
            pinField.clear()
            pinStep = "confirm"
        } else if (pinField.text !== draftPin) {
            pinField.clear()
            credentialFeedback = qsTr("The PINs do not match. Enter your PIN again.")
        } else {
            screenLockController.setPin(draftPin)
            clearCredentials()
        }
    }

    onVisibleChanged: {
        clearCredentials()
        if (visible) {
            readerChecked = false
            fingerprintsAvailable = false
            screenLockController.refresh()
        } else {
            screenLockController.cancelFingerprintEnrollment()
            enrollmentStep = "list"
            enrollmentFeedback = ""
        }
    }
    Component.onDestruction: if (screenLockController) screenLockController.cancelFingerprintEnrollment()

    Maui.SectionHeader {
        id: lockHeader
        Layout.fillWidth: true
        text1: qsTr("Configure Account Security")
        text2: qsTr("Set up a PIN to unlock your screen, then add a fingerprint if your device supports it. You can also set this up later in Workspace Settings.")
        label1.font.pointSize: Maui.Style.fontSizes.enormous * 2
        label1.horizontalAlignment: Text.AlignHCenter
        label1.wrapMode: Text.Wrap
        label2.horizontalAlignment: Text.AlignHCenter
        label2.wrapMode: Text.Wrap
        property real reveal: 0
        NumberAnimation on reveal {
            running: lockHeader.visible && screenLockPage.Window.window && screenLockPage.Window.window.visible
            from: 0
            to: 3
            duration: Maui.Style.enableEffects ? Maui.Style.units.longDuration * 9 : 0
        }
        opacity: Math.min(1, reveal)
        transform: Translate {
            readonly property real travel: Math.max(0, (screenLockPage.viewportHeight - lockHeader.height) / 2 - screenLockPage.y - lockHeader.y)
            readonly property real progress: Math.max(0, Math.min(1, lockHeader.reveal - 1))
            y: travel * (1 - progress * progress * (3 - 2 * progress))
        }
    }

    Rectangle {
        opacity: Math.max(0, lockHeader.reveal - 2)
        Layout.fillWidth: true
        implicitHeight: credentialLayout.implicitHeight + Maui.Style.contentMargins * 2
        radius: Maui.Style.radiusV
        color: Maui.Theme.alternateBackgroundColor
        border.color: Maui.Theme.backgroundColor

        ColumnLayout {
            id: credentialLayout
            anchors.fill: parent
            anchors.margins: Maui.Style.contentMargins
            spacing: Maui.Style.space.small

            Maui.SectionHeader {
                Layout.fillWidth: true
                visible: !screenLockPage.primaryReady
                text1: screenLockPage.primaryReady ? qsTr("Your PIN Is Ready")
                       : screenLockPage.pinStep === "confirm" ? qsTr("Confirm Your PIN") : qsTr("Create a PIN")
                text2: screenLockPage.primaryReady
                       ? qsTr("You can use your PIN to unlock your screen. Manage it later in Workspace Settings.")
                       : screenLockPage.pinStep === "confirm"
                         ? qsTr("Enter the same PIN again to confirm it.")
                         : qsTr("Choose a PIN you’ll remember. Use %1 to %2 digits.")
                           .arg(screenLockController.minimumPinLength).arg(screenLockController.maximumPinLength)
                label2.wrapMode: Text.Wrap
            }

            Maui.FlexSectionItem {
                Layout.fillWidth: true
                visible: screenLockController.pinStatusKnown && screenLockController.pinEnabled
                flat: false
                iconSource: "emblem-default"
                label1.text: qsTr("PIN set up")
                label2.text: qsTr("A PIN is already configured for your account. You can continue.")
                label2.wrapMode: Text.Wrap
            }

            Label {
                Layout.fillWidth: true
                visible: !screenLockPage.primaryReady
                         && (!screenLockController.pinAvailable || !screenLockController.pinStatusKnown)
                text: !screenLockController.pinAvailable
                      ? qsTr("PIN setup is unavailable. You can continue using your account password.")
                      : screenLockController.credentialBusy ? qsTr("Checking PIN setup…")
                      : qsTr("Could not read your PIN settings. You can set up a PIN later in Workspace Settings.")
                wrapMode: Text.Wrap
            }

            ColumnLayout {
                id: pinLayout
                Layout.fillWidth: true
                visible: !screenLockPage.primaryReady && screenLockController.pinAvailable
                         && screenLockController.pinStatusKnown && !screenLockController.pinEnabled
                enabled: !screenLockController.busy
                spacing: Maui.Style.space.big

                Maui.PasswordField {
                    id: pinField
                    Layout.fillWidth: true
                    Layout.preferredHeight: Maui.Style.rowHeight
                    horizontalAlignment: TextInput.AlignHCenter
                    placeholderText: screenLockPage.pinStep === "confirm" ? qsTr("Confirm PIN") : qsTr("Enter PIN")
                    Accessible.name: placeholderText
                    passwordMaskDelay: 0
                    passwordCharacter: "●"
                    actions: []
                    maximumLength: screenLockController.maximumPinLength
                    inputMethodHints: Qt.ImhDigitsOnly | Qt.ImhHiddenText | Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
                    validator: RegularExpressionValidator { regularExpression: /[0-9]+/ }
                    readonly property bool canSubmit: acceptableInput
                        && length >= screenLockController.minimumPinLength && !screenLockController.busy
                    onAccepted: screenLockPage.submitPin()
                }

                GridLayout {
                    id: pad
                    Layout.alignment: Qt.AlignHCenter
                    columns: 3
                    rowSpacing: Maui.Style.space.big
                    columnSpacing: rowSpacing

                    Repeater {
                        model: ["1", "2", "3", "4", "5", "6", "7", "8", "9", "⌫", "0", "✓"]
                        Button {
                            required property string modelData
                            Layout.minimumWidth: 0
                            Layout.preferredWidth: Math.min(Maui.Style.rowHeight * 1.5,
                                Math.max(0, (pinLayout.width - pad.columnSpacing * 2) / pad.columns))
                            Layout.preferredHeight: Layout.preferredWidth
                            icon.name: modelData === "⌫" ? "edit-clear" : ""
                            text: modelData === "⌫" ? "" : modelData
                            Accessible.name: modelData === "✓"
                                ? screenLockPage.pinStep === "confirm" ? qsTr("Set PIN") : qsTr("Confirm PIN")
                                : modelData === "⌫" ? qsTr("Delete digit") : modelData
                            enabled: modelData === "✓" ? pinField.canSubmit
                                     : modelData === "⌫" ? pinField.length > 0 : pinField.length < pinField.maximumLength
                            onClicked: {
                                if (modelData === "✓")
                                    screenLockPage.submitPin()
                                else if (modelData === "⌫")
                                    pinField.text = pinField.text.slice(0, -1)
                                else
                                    pinField.text += modelData
                            }
                        }
                    }
                }

                Button {
                    visible: screenLockPage.pinStep === "confirm"
                    text: qsTr("Choose a Different PIN")
                    onClicked: {
                        screenLockPage.clearCredentials()
                        screenLockPage.credentialFeedback = ""
                    }
                }
            }

            Label {
                Layout.fillWidth: true
                visible: screenLockPage.credentialFeedback.length > 0 && !screenLockPage.primaryReady
                text: screenLockPage.credentialFeedback
                wrapMode: Text.Wrap
            }
        }
    }

    Rectangle {
        opacity: Math.max(0, lockHeader.reveal - 2)
        Layout.fillWidth: true
        implicitHeight: fingerprintLayout.implicitHeight + Maui.Style.contentMargins * 2
        radius: Maui.Style.radiusV
        color: Maui.Theme.alternateBackgroundColor
        border.color: Maui.Theme.backgroundColor

        ColumnLayout {
            id: fingerprintLayout
            anchors.fill: parent
            anchors.margins: Maui.Style.contentMargins
            spacing: Maui.Style.space.small

            Maui.SectionHeader {
                Layout.fillWidth: true
                visible: screenLockPage.readerAvailable && screenLockPage.enrolledFingers.length === 0
                text1: qsTr("Add a fingerprint")
                text2: !screenLockPage.readerAvailable
                       ? ""
                       : !screenLockPage.primaryReady ? qsTr("Set up your PIN above, then add a fingerprint if you’d like.")
                       : qsTr("Choose a finger and follow the reader’s prompts. Keep your password or PIN for times when you can’t use the reader.")
                label2.wrapMode: Text.Wrap
            }

            Maui.FlexSectionItem {
                Layout.fillWidth: true
                visible: screenLockPage.readerChecked
                flat: false
                iconSource: screenLockPage.readerAvailable ? "emblem-default" : "emblem-warning"
                label1.text: screenLockPage.readerAvailable
                             ? qsTr("Fingerprint reader detected") : qsTr("No fingerprint rader detected")
                label2.text: screenLockPage.readerAvailable
                             ? qsTr("This device has a fingerprint reader.")
                             : qsTr("You can use your password or PIN to unlock your screen.")
                label2.wrapMode: Text.Wrap
            }

            Maui.FlexSectionItem {
                Layout.fillWidth: true
                visible: screenLockPage.enrolledFingers.length > 0
                flat: false
                iconSource: "emblem-default"
                label1.text: qsTr("Fingerprint set up")
                label2.text: qsTr("Enrolled: %1").arg(screenLockPage.enrolledFingers.map(key => {
                    const finger = screenLockPage.fingerChoices.find(item => item.key === key)
                    return finger ? finger.name : key
                }).join(qsTr(", ")))
                label2.wrapMode: Text.Wrap
            }

            Maui.FlexSectionItem {
                Layout.fillWidth: true
                visible: screenLockPage.readerAvailable && screenLockPage.enrollmentStep === "list"
                         && screenLockPage.remainingFingers.length > 0 && screenLockPage.enrolledFingers.length === 0
                enabled: screenLockPage.primaryReady && screenLockPage.fingerprintsAvailable && !screenLockController.busy
                flat: true
                label1.text: qsTr("Finger to enroll")
                label2.text: screenLockPage.fingerprintsAvailable
                             ? qsTr("Choose the finger you’ll use to unlock your screen.")
                             : qsTr("Could not read enrolled fingerprints. Try this step again later.")
                label2.wrapMode: Text.Wrap
                template.content: ComboBox {
                    id: fingerSelector
                    model: screenLockPage.remainingFingers.map(finger => finger.name)
                    Accessible.name: qsTr("Finger to enroll")
                }
            }

            Button {
                visible: screenLockPage.readerAvailable && screenLockPage.enrollmentStep === "list"
                         && screenLockPage.remainingFingers.length > 0 && screenLockPage.enrolledFingers.length === 0
                enabled: screenLockPage.primaryReady && screenLockPage.fingerprintsAvailable
                         && !screenLockController.busy && fingerSelector.currentIndex >= 0
                text: qsTr("Enroll Fingerprint")
                onClicked: {
                    screenLockPage.acceptedScans = 0
                    screenLockPage.totalScans = 0
                    screenLockPage.scanType = ""
                    screenLockPage.enrollmentFeedback = ""
                    screenLockPage.enrollmentStep = "starting"
                    screenLockController.enrollFingerprint(screenLockPage.remainingFingers[fingerSelector.currentIndex].key)
                }
            }

            Label {
                Layout.fillWidth: true
                visible: screenLockPage.enrollmentStep !== "list"
                text: screenLockPage.enrollmentFeedback.length > 0 ? screenLockPage.enrollmentFeedback
                      : screenLockPage.enrollmentStep === "starting" ? qsTr("Preparing the fingerprint reader…")
                      : screenLockPage.enrollmentStep === "complete" ? qsTr("Your fingerprint is ready.")
                      : screenLockPage.scanType === "swipe" ? qsTr("Swipe your finger across the reader, then repeat.")
                      : qsTr("Touch the reader, then lift your finger and repeat.")
                wrapMode: Text.Wrap
            }

            ProgressBar {
                Layout.fillWidth: true
                visible: screenLockPage.enrollmentStep === "starting" || screenLockPage.enrollmentStep === "scanning"
                indeterminate: screenLockPage.totalScans <= 0
                to: Math.max(1, screenLockPage.totalScans)
                value: Math.min(screenLockPage.acceptedScans, Math.max(0, screenLockPage.totalScans - 1))
            }

            Button {
                visible: screenLockPage.enrollmentStep !== "list"
                text: screenLockController.enrolling ? qsTr("Cancel")
                      : screenLockPage.enrollmentStep === "complete" ? qsTr("Done") : qsTr("Try Again")
                onClicked: {
                    screenLockController.cancelFingerprintEnrollment()
                    screenLockPage.enrollmentStep = "list"
                    screenLockPage.enrollmentFeedback = ""
                }
            }
        }
    }

    Connections {
        target: screenLockController
        function onCredentialFinished(success, message) {
            screenLockPage.credentialFeedback = message
            if (success)
                screenLockPage.primaryReady = true
        }
        function onPinEnabledChanged() {
            if (screenLockController.pinEnabled) {
                screenLockPage.primaryReady = true
                screenLockPage.clearCredentials()
            }
        }
        function onFingerprintReaderChanged(available) {
            screenLockPage.readerAvailable = available
            screenLockPage.readerChecked = true
        }
        function onFingerprintsListed(fingers, available) {
            screenLockPage.enrolledFingers = fingers
            screenLockPage.fingerprintsAvailable = available
        }
        function onEnrollmentReady(scanType, stages) {
            screenLockPage.scanType = scanType
            screenLockPage.totalScans = stages
            screenLockPage.enrollmentStep = "scanning"
        }
        function onEnrollmentScanAccepted() {
            screenLockPage.acceptedScans++
            screenLockPage.enrollmentFeedback = ""
        }
        function onEnrollmentFeedback(message) { screenLockPage.enrollmentFeedback = message }
        function onEnrollmentFinished(success, message) {
            screenLockPage.enrollmentFeedback = message
            screenLockPage.enrollmentStep = success ? "complete" : "failed"
        }
    }
}
