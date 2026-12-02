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
            if (fingerprintDialog)
                fingerprintDialog.close()
            screenLockController.cancelFingerprintEnrollment()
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
                label1.text: qsTr("PIN setup")
                label2.text: qsTr("A PIN is already configured for your account. You can continue.")
                label2.wrapMode: Text.Wrap
            }

            Maui.FlexSectionItem {
                Layout.fillWidth: true
                visible: !screenLockPage.primaryReady
                         && (!screenLockController.pinAvailable || !screenLockController.pinStatusKnown)
                flat: false
                iconSource: "emblem-warning"
                label1.text: qsTr("PIN setup")
                label2.text: !screenLockController.pinAvailable
                      ? qsTr("PIN setup is unavailable. You can continue using your account password.")
                      : screenLockController.credentialBusy ? qsTr("Checking PIN setup…")
                      : qsTr("Could not read your PIN settings. You can set up a PIN later in Workspace Settings.")
                label2.wrapMode: Text.Wrap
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
                    Layout.alignment: Qt.AlignHCenter
                    text: qsTr("Choose a Different PIN")
                    onClicked: {
                        screenLockPage.clearCredentials()
                        screenLockPage.credentialFeedback = ""
                    }
                }
            }

            Maui.FlexSectionItem {
                Layout.fillWidth: true
                visible: !screenLockPage.primaryReady && screenLockPage.credentialFeedback
                         === qsTr("The PINs do not match. Enter your PIN again.")
                flat: false
                iconSource: "emblem-error"
                label1.text: qsTr("PIN confirmation")
                label2.text: screenLockPage.credentialFeedback
                label2.wrapMode: Text.Wrap
            }

            Maui.FlexSectionItem {
                Layout.fillWidth: true
                visible: screenLockPage.credentialFeedback.length > 0 && !screenLockPage.primaryReady
                         && screenLockPage.credentialFeedback !== qsTr("The PINs do not match. Enter your PIN again.")
                flat: false
                iconSource: "emblem-error"
                label1.text: qsTr("PIN setup")
                label2.text: screenLockPage.credentialFeedback
                label2.wrapMode: Text.Wrap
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
                template.content: Button {
                    visible: screenLockPage.readerAvailable && screenLockPage.remainingFingers.length > 0
                             && screenLockPage.enrolledFingers.length === 0
                    enabled: screenLockPage.fingerprintsAvailable && !screenLockController.busy
                    Layout.alignment: Qt.AlignRight
                    text: qsTr("Enroll Fingerprint")
                    onClicked: fingerprintDialog.open()
                }
            }

            Maui.FlexSectionItem {
                Layout.fillWidth: true
                visible: screenLockPage.enrolledFingers.length > 0
                flat: false
                iconSource: "emblem-default"
                label1.text: qsTr("Fingerprint setup")
                label2.text: qsTr("Enrolled: %1").arg(screenLockPage.enrolledFingers.map(key => {
                    const finger = screenLockPage.fingerChoices.find(item => item.key === key)
                    return finger ? finger.name : key
                }).join(qsTr(", ")))
                label2.wrapMode: Text.Wrap
            }
        }
    }

    Maui.InfoDialog {
        id: fingerprintDialog
        padding: 0
        spacing: Maui.Style.space.small
        width: parent ? Math.min(implicitWidth, parent.width - leftMargin - rightMargin) : implicitWidth
        height: parent ? Math.min(implicitHeight, parent.height - topMargin - bottomMargin) : implicitHeight
        Binding {
            target: fingerprintDialog.contentItem
            property: "rightPadding"
            value: Maui.Style.contentMargins + fingerprintDialog.contentItem.effectiveScrollBarWidth
        }
        Binding {
            target: fingerprintDialog.footer
            property: "padding"
            value: Maui.Style.contentMargins
        }
        title: step !== "list" ? selectedName : qsTr("Fingerprints for %1").arg(screenLockController.username)
        modal: true
        standardButtons: Dialog.Cancel | Dialog.Apply
        property string step: "list"
        property string selectedName: ""
        property string scanType: ""
        property string feedback: ""
        property int acceptedScans: 0
        property int totalScans: 0

        function showList() {
            screenLockController.cancelFingerprintEnrollment()
            screenLockPage.fingerprintsAvailable = false
            screenLockController.refreshFingerprints()
            feedback = ""
            step = "list"
        }

        function enroll(finger) {
            selectedName = finger.name
            acceptedScans = 0
            totalScans = 0
            scanType = ""
            feedback = ""
            step = "starting"
            screenLockController.enrollFingerprint(finger.key)
        }

        onOpened: showList()
        onAboutToHide: screenLockController.cancelFingerprintEnrollment()
        onClosed: step = "list"
        Component.onCompleted: {
            standardButton(Dialog.Cancel).visible = Qt.binding(() => step === "list")
            const action = standardButton(Dialog.Apply)
            action.text = Qt.binding(() => {
                switch (step) {
                case "list": return qsTr("Enroll Fingerprint")
                case "complete": return qsTr("Done")
                case "failed": return qsTr("Back")
                default: return qsTr("Cancel")
                }
            })
            action.Maui.Controls.status = Qt.binding(() => step === "list" || step === "complete"
                ? Maui.Controls.Positive : Maui.Controls.Normal)
            action.enabled = Qt.binding(() => step !== "list" || (!screenLockController.busy
                && screenLockPage.fingerprintsAvailable && fingerSelector.currentIndex >= 0))
        }
        onApplied: {
            if (step === "complete")
                close()
            else if (step !== "list")
                showList()
            else
                enroll(screenLockPage.remainingFingers[fingerSelector.currentIndex])
        }

        Maui.FlexSectionItem {
            id: fingerField
            Layout.fillWidth: true
            wide: false
            flat: true
            leftPadding: 0
            rightPadding: 0
            label2.wrapMode: Text.WordWrap
            visible: fingerprintDialog.step === "list"
            label1.text: qsTr("Finger to enroll")
            label2.text: !screenLockPage.readerAvailable ? qsTr("No fingerprint reader available.")
                         : !screenLockPage.fingerprintsAvailable ? qsTr("Fingerprint list unavailable.")
                         : qsTr("Choose the finger you will scan.")
            ComboBox {
                id: fingerSelector
                Layout.fillWidth: true
                enabled: !screenLockController.busy && screenLockPage.fingerprintsAvailable
                model: screenLockPage.remainingFingers.map(finger => finger.name)
                Accessible.name: fingerField.label1.text
            }
        }

        Maui.GridItemTemplate {
            Layout.fillWidth: true
            visible: fingerprintDialog.step !== "list"
            iconComponent: Component {
                Item {
                    implicitHeight: Maui.Style.iconSizes.big
                    implicitWidth: implicitHeight
                    Canvas {
                        anchors.centerIn: parent
                        width: Math.min(parent.width, Maui.Style.iconSizes.big)
                        height: width
                        readonly property color ink: Maui.Theme.textColor
                        onInkChanged: requestPaint()
                        onPaint: {
                            const ctx = getContext("2d")
                            ctx.reset()
                            // Normalized ridge coordinates scale with the theme icon size.
                            ctx.scale(width, height)
                            ctx.strokeStyle = ink
                            ctx.lineWidth = 0.045
                            ctx.lineCap = "round"
                            ctx.beginPath()
                            ctx.moveTo(0.14, 0.30)
                            ctx.bezierCurveTo(0.31, 0.04, 0.68, 0.03, 0.86, 0.30)
                            ctx.moveTo(0.09, 0.53)
                            ctx.bezierCurveTo(0.10, 0.14, 0.77, 0.04, 0.89, 0.51)
                            ctx.moveTo(0.12, 0.73)
                            ctx.bezierCurveTo(0.24, 0.58, 0.13, 0.36, 0.43, 0.30)
                            ctx.bezierCurveTo(0.69, 0.24, 0.79, 0.44, 0.81, 0.62)
                            ctx.moveTo(0.22, 0.82)
                            ctx.bezierCurveTo(0.40, 0.63, 0.23, 0.45, 0.46, 0.41)
                            ctx.bezierCurveTo(0.71, 0.36, 0.64, 0.70, 0.84, 0.76)
                            ctx.moveTo(0.32, 0.89)
                            ctx.bezierCurveTo(0.52, 0.69, 0.36, 0.54, 0.49, 0.52)
                            ctx.bezierCurveTo(0.59, 0.51, 0.53, 0.75, 0.74, 0.85)
                            ctx.moveTo(0.49, 0.64)
                            ctx.bezierCurveTo(0.49, 0.78, 0.54, 0.87, 0.63, 0.93)
                            ctx.stroke()
                        }
                    }
                }
            }
            label1.font: Maui.Style.h1Font
            label2.wrapMode: Text.WordWrap
            labelSizeHint: label1.implicitHeight + label2.implicitHeight + Maui.Style.space.medium
            text1: {
                if (fingerprintDialog.step === "complete") return qsTr("100%")
                if (fingerprintDialog.step === "scanning" && fingerprintDialog.totalScans > 0)
                    return qsTr("%1%").arg(Math.min(99, Math.floor(100 * fingerprintDialog.acceptedScans / fingerprintDialog.totalScans)))
                return ""
            }
            text2: {
                if (fingerprintDialog.feedback) return fingerprintDialog.feedback
                switch (fingerprintDialog.step) {
                case "starting": return qsTr("Preparing the reader…")
                case "scanning":
                    if (fingerprintDialog.scanType === "swipe") return qsTr("Swipe your finger across the reader, then repeat.")
                    if (fingerprintDialog.scanType === "press") return qsTr("Touch the reader, then lift your finger and repeat.")
                    return qsTr("Scan your finger again until enrollment is complete.")
                case "complete": return qsTr("Fingerprint added.")
                default: return ""
                }
            }
        }
        ProgressBar {
            Layout.fillWidth: true
            visible: fingerprintDialog.step === "scanning" && fingerprintDialog.totalScans > 0
            indeterminate: false
            to: Math.max(1, fingerprintDialog.totalScans)
            value: fingerprintDialog.acceptedScans
        }
        Connections {
            target: screenLockController
            function onEnrollmentReady(scanType, stages) {
                fingerprintDialog.scanType = scanType
                fingerprintDialog.totalScans = stages
                fingerprintDialog.step = "scanning"
            }
            function onEnrollmentScanAccepted() {
                fingerprintDialog.acceptedScans++
                fingerprintDialog.feedback = ""
            }
            function onEnrollmentFeedback(message) { fingerprintDialog.feedback = message }
            function onEnrollmentFinished(success, message) {
                fingerprintDialog.feedback = message
                fingerprintDialog.step = success ? "complete" : "failed"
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
    }
}
