import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

ShellRoot {
    id: root

    readonly property string runtimeDir: Quickshell.env("XDG_RUNTIME_DIR") + "/dj-stick"
    readonly property int panelWidth: 460
    readonly property int lingerMs: 10000

    readonly property bool dark: themeMode.text().trim() === "dark"
    readonly property color background: dark ? "#000000" : "#e0e4de"
    readonly property color surface: dark ? "#141414" : "#d4d8d2"
    readonly property color raised: dark ? "#2e2e2e" : "#adb0ab"
    readonly property color border: dark ? "#3a3a3a" : "#adb0ab"
    readonly property color foreground: dark ? "#d0d0d0" : "#2c2e33"
    readonly property color strong: dark ? "#ffffff" : "#000000"
    readonly property color muted: dark ? "#808080" : "#64666c"
    readonly property color critical: dark ? "#e06c75" : "#b3261e"
    readonly property color success: dark ? "#5fb878" : "#2e7d46"
    readonly property color accent: dark ? "#6aa9e0" : "#1f5f99"

    property string state: ""
    property int percent: 0
    property string detail: ""
    property string step: ""
    property var steps: []
    property bool dismissed: false
    property string dismissedState: ""

    readonly property bool finished: state === "ready" || state === "failed"
    readonly property bool confirming: state === "confirm"
    readonly property bool visibleBar: state !== "" && !confirming && !(dismissed && dismissedState === state)

    function apply(text) {
        let parsed = null;
        try {
            parsed = JSON.parse(text);
        } catch (e) {
            return;
        }
        if (!parsed || (Date.now() / 1000 - parsed.updated) > 3600)
            return;
        if (parsed.state !== state)
            dismissed = false;
        state = parsed.state;
        percent = parsed.percent;
        detail = parsed.detail;
        step = parsed.step;
        steps = parsed.steps;
    }

    function answer(value) {
        answerProcess.command = ["sh", "-c", "printf %s " + value + " > '" + runtimeDir + "/answer'"];
        answerProcess.running = true;
        state = "";
    }

    function dismiss() {
        dismissed = true;
        dismissedState = state;
    }

    FileView {
        id: themeMode
        path: Quickshell.env("HOME") + "/.cache/.theme_mode"
        watchChanges: true
        onFileChanged: reload()
    }

    FileView {
        id: stateFile
        path: root.runtimeDir + "/state.json"
        printErrors: false
        onLoaded: root.apply(text())
        onLoadFailed: root.state = ""
    }

    Timer {
        interval: 400
        running: true
        repeat: true
        onTriggered: stateFile.reload()
    }

    Timer {
        id: lingerTimer
        interval: root.lingerMs
        running: root.finished
        onTriggered: Qt.quit()
    }

    Timer {
        interval: 60000
        running: root.state === ""
        onTriggered: Qt.quit()
    }

    Process {
        id: answerProcess
    }

    component Btn: Rectangle {
        id: btn
        property string text
        property bool danger: false
        signal clicked

        implicitWidth: label.implicitWidth + 28
        implicitHeight: 30
        radius: 6
        color: danger ? (mouse.containsMouse ? Qt.lighter(root.critical, 1.15) : root.critical)
            : (mouse.containsMouse ? root.raised : "transparent")
        border.color: danger ? root.critical : root.border

        Text {
            id: label
            anchors.centerIn: parent
            text: btn.text
            color: btn.danger ? "#ffffff" : root.foreground
            font.family: "Myna Nerd Font"
            font.pointSize: 10
            font.bold: btn.danger
        }

        MouseArea {
            id: mouse
            anchors.fill: parent
            hoverEnabled: true
            onClicked: btn.clicked()
        }
    }

    PanelWindow {
        visible: root.visibleBar
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        anchors {
            top: true
        }
        margins {
            top: 12
        }
        implicitWidth: root.panelWidth
        implicitHeight: bar.implicitHeight

        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "dj-stick-progress"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        Rectangle {
            id: bar
            width: parent.width
            implicitHeight: barColumn.implicitHeight + 24
            radius: 10
            color: root.background
            border.color: root.state === "failed" ? root.critical : root.border

            ColumnLayout {
                id: barColumn
                anchors {
                    left: parent.left
                    right: parent.right
                    top: parent.top
                    margins: 12
                }
                spacing: 8

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Text {
                        Layout.fillWidth: true
                        text: root.state === "failed" ? "DJ stick failed"
                            : root.state === "ready" ? "DJ stick ready" : "DJ stick"
                        color: root.state === "failed" ? root.critical
                            : root.state === "ready" ? root.success : root.strong
                        font.family: "Myna Nerd Font"
                        font.pointSize: 11
                        font.bold: true
                    }

                    Text {
                        text: "\u{f0156}"
                        color: closeMouse.containsMouse ? root.critical : root.muted
                        font.family: "Myna Nerd Font"
                        font.pointSize: 11

                        MouseArea {
                            id: closeMouse
                            anchors.fill: parent
                            anchors.margins: -4
                            hoverEnabled: true
                            onClicked: root.dismiss()
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Repeater {
                        model: root.steps

                        Rectangle {
                            required property var modelData
                            Layout.fillWidth: true
                            implicitHeight: 24
                            radius: 5
                            color: modelData.status === "active" ? root.raised : "transparent"
                            border.color: modelData.status === "failed" ? root.critical
                                : modelData.status === "done" ? root.success
                                : modelData.status === "active" ? root.accent : root.border

                            Text {
                                anchors.centerIn: parent
                                text: (modelData.status === "done" ? "\u{f012c} "
                                    : modelData.status === "failed" ? "\u{f0156} " : "") + modelData.label
                                color: modelData.status === "failed" ? root.critical
                                    : modelData.status === "done" ? root.success
                                    : modelData.status === "active" ? root.strong : root.muted
                                font.family: "Myna Nerd Font"
                                font.pointSize: 9.5
                            }
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 8
                    radius: 4
                    color: root.surface
                    border.color: root.border
                    clip: true

                    Rectangle {
                        id: fill
                        readonly property bool determinate: root.step === "copy" || root.finished
                        height: parent.height
                        radius: 4
                        width: determinate ? parent.width * (root.state === "ready" ? 100 : root.percent) / 100 : parent.width * 0.3
                        color: root.state === "failed" ? root.critical
                            : root.state === "ready" ? root.success : root.accent

                        Behavior on width {
                            enabled: fill.determinate
                            NumberAnimation {
                                duration: 200
                            }
                        }

                        SequentialAnimation on x {
                            running: !fill.determinate && root.visibleBar
                            loops: Animation.Infinite
                            NumberAnimation {
                                from: 0
                                to: fill.parent.width * 0.7
                                duration: 900
                                easing.type: Easing.InOutQuad
                            }
                            NumberAnimation {
                                to: 0
                                duration: 900
                                easing.type: Easing.InOutQuad
                            }
                        }
                    }
                }

                Text {
                    Layout.fillWidth: true
                    visible: text !== ""
                    text: root.detail
                    color: root.foreground
                    wrapMode: Text.Wrap
                    maximumLineCount: 3
                    elide: Text.ElideRight
                    font.family: "Myna Nerd Font"
                    font.pointSize: 9.5
                }
            }
        }
    }

    PanelWindow {
        id: modal
        visible: root.confirming
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }

        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "dj-stick-confirm"
        WlrLayershell.keyboardFocus: root.confirming ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        Rectangle {
            anchors.fill: parent
            color: "#99000000"
            focus: true
            Keys.onPressed: event => {
                if (event.key === Qt.Key_Escape) {
                    root.answer("no");
                    event.accepted = true;
                }
            }

            MouseArea {
                anchors.fill: parent
            }

            Rectangle {
                anchors.centerIn: parent
                width: 440
                implicitHeight: modalColumn.implicitHeight + 40
                height: implicitHeight
                radius: 12
                color: root.background
                border.color: root.critical
                border.width: 2

                ColumnLayout {
                    id: modalColumn
                    anchors {
                        left: parent.left
                        right: parent.right
                        top: parent.top
                        margins: 20
                    }
                    spacing: 14

                    Text {
                        Layout.fillWidth: true
                        text: "\u{f0026}  Erase this USB stick?"
                        color: root.critical
                        font.family: "Myna Nerd Font"
                        font.pointSize: 14
                        font.bold: true
                    }

                    Text {
                        Layout.fillWidth: true
                        text: root.detail
                        color: root.foreground
                        wrapMode: Text.Wrap
                        font.family: "Myna Nerd Font"
                        font.pointSize: 11
                    }

                    Text {
                        Layout.fillWidth: true
                        text: "This cannot be undone."
                        color: root.muted
                        font.family: "Myna Nerd Font"
                        font.pointSize: 10
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.topMargin: 6
                        spacing: 8

                        Item {
                            Layout.fillWidth: true
                        }

                        Btn {
                            text: "Cancel"
                            onClicked: root.answer("no")
                        }

                        Btn {
                            text: "Erase and copy"
                            danger: true
                            onClicked: root.answer("yes")
                        }
                    }
                }
            }
        }
    }
}
