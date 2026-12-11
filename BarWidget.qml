import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

Panel {
  id: root

  moduleName: "io.github.legibet.popup-translator"

  property string selectedProvider: "bing"
  property string selectedTargetLanguage: "zh-CN"
  property string selectedAiBaseUrl: "https://api.openai.com/v1"
  property string selectedAiModel: "gpt-5.6"
  property var apiKeys: ({})
  property string apiKeyAction: "keep"
  property string apiKeyInput: ""
  property string loadStdout: ""
  property string loadStderr: ""
  property string saveStdout: ""
  property string saveStderr: ""
  property string pendingPayload: ""
  property string errorText: ""
  property bool saved: false
  property bool loading: false
  property bool saving: false

  readonly property var targetLanguageOptions: [
    { value: "zh-CN", label: "Chinese (Simplified)" },
    { value: "en", label: "English" },
    { value: "ja", label: "Japanese" },
    { value: "ko", label: "Korean" },
    { value: "fr", label: "French" },
    { value: "de", label: "German" },
    { value: "es", label: "Spanish" }
  ]

  readonly property color foreground: bar ? bar.foreground : Commons.Color.foreground
  readonly property color dim: Qt.darker(foreground, 1.5)
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family
  readonly property string settingsCommand: decodeURIComponent(
    String(Qt.resolvedUrl("bin/settings")).replace(/^file:\/\//, ""))
  readonly property string translatorCommand: decodeURIComponent(
    String(Qt.resolvedUrl("bin/popup-translator")).replace(/^file:\/\//, ""))
  readonly property bool aiSelected: selectedProvider === "ai"
  readonly property bool apiKeySelected: aiSelected || selectedProvider === "deepl"
  readonly property bool apiKeyConfigured: apiKeys[selectedProvider] === true
  readonly property bool canSave: !loading && !saving
    && (!aiSelected
      || (selectedAiBaseUrl.trim() !== "" && selectedAiModel.trim() !== ""))

  function loadSettings() {
    if (loadProcess.running || saveProcess.running) return
    loading = true
    errorText = ""
    saved = false
    loadStdout = ""
    loadStderr = ""
    loadProcess.running = true
  }

  function restoreForm(values) {
    selectedProvider = ["bing", "transmart", "deepl", "ai"].indexOf(values.provider) >= 0
      ? values.provider : "bing"
    selectedTargetLanguage = targetLanguageOptions.some(function(option) {
      return option.value === values.targetLanguage
    }) ? values.targetLanguage : "zh-CN"
    selectedAiBaseUrl = String(values.aiBaseUrl || "https://api.openai.com/v1")
    selectedAiModel = String(values.aiModel || "gpt-5.6")
  }

  function finishLoad(exitCode) {
    loading = false
    if (exitCode !== 0) {
      errorText = loadStderr.trim() || "Unable to load settings."
      return
    }

    try {
      var values = JSON.parse(loadStdout)
      restoreForm(values)
      apiKeys = values.apiKeys || ({})
      discardApiKeyInput()
    } catch (e) {
      errorText = "Settings returned invalid data."
    }
  }

  function saveSettings() {
    if (!canSave) return

    saving = true
    errorText = ""
    saved = false
    saveStdout = ""
    saveStderr = ""
    pendingPayload = JSON.stringify({
      provider: selectedProvider,
      targetLanguage: selectedTargetLanguage,
      aiBaseUrl: selectedAiBaseUrl.trim(),
      aiModel: selectedAiModel.trim(),
      apiKeyAction: apiKeyAction,
      apiKey: apiKeyAction === "set" ? apiKeyInput.trim() : ""
    })
    saveProcess.running = true
  }

  function finishSave(exitCode) {
    saving = false
    var result = ({})
    try { result = JSON.parse(saveStdout) } catch (e) {}
    if (exitCode !== 0 || result.ok !== true) {
      errorText = saveStderr.trim() || "Unable to save settings."
      return
    }

    apiKeys = result.apiKeys || ({})
    discardApiKeyInput()
    saved = true
  }

  function discardApiKeyInput() {
    apiKeyInput = ""
    apiKeyAction = "keep"
  }

  function scrubSecret() {
    pendingPayload = ""
    discardApiKeyInput()
    saved = false
  }

  function apiKeyStatus() {
    if (apiKeyAction === "set") return "New API key will be saved."
    if (apiKeyAction === "clear") return "API key will be removed."
    if (apiKeyConfigured) return "API key configured."
    return "No API key configured."
  }

  implicitWidth: barButton.implicitWidth
  implicitHeight: barButton.implicitHeight

  onSettingsChanged: {
    if (!opened) restoreForm(settings || ({}))
  }

  onOpenedChanged: {
    if (opened) {
      loadSettings()
      Qt.callLater(function() { panelFocus.forceActiveFocus() })
    } else {
      restoreForm(settings || ({}))
      scrubSecret()
    }
  }

  Process {
    id: loadProcess
    running: false
    command: [root.settingsCommand, "show"]

    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.loadStdout = text
    }
    stderr: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.loadStderr = text
    }
    onExited: function(exitCode) { Qt.callLater(function() { root.finishLoad(exitCode) }) }
  }

  Process {
    id: saveProcess
    running: false
    command: [root.settingsCommand, "apply"]
    stdinEnabled: true

    onStarted: {
      write(root.pendingPayload + "\n")
      root.pendingPayload = ""
    }
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.saveStdout = text
    }
    stderr: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.saveStderr = text
    }
    onExited: function(exitCode) { Qt.callLater(function() { root.finishSave(exitCode) }) }
  }

  BarIconButton {
    id: barButton
    anchors.fill: parent
    bar: root.bar
    text: "󰗊"
    active: root.opened
    tooltipText: "Translate clipboard · Right-click for settings"
    onPressed: function(buttonCode) {
      if (buttonCode === Qt.LeftButton)
        Quickshell.execDetached([root.translatorCommand, "--clipboard"])
      else if (buttonCode === Qt.RightButton)
        root.toggle()
    }
  }

  KeyboardPanel {
    id: settingsPanel
    anchorItem: barButton
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: panelFocus
    contentWidth: settingsPanel.fittedContentWidth(Style.space(360))
    contentHeight: settingsPanel.fittedContentHeight(formLoader.item ? formLoader.item.contentHeight : 0, Style.space(560))

    Item {
      id: panelFocus
      anchors.fill: parent
      focus: true
      Keys.onEscapePressed: root.close()

      // Qt text fields can block on a foreign clipboard owner while they exist,
      // so the form is built only while the panel is shown.
      Loader {
        id: formLoader
        anchors.fill: parent
        active: settingsPanel.visible

        sourceComponent: Flickable {
          anchors.fill: parent
          contentWidth: width
          contentHeight: settingsColumn.implicitHeight
          clip: true
          boundsBehavior: Flickable.StopAtBounds
          flickableDirection: Flickable.VerticalFlick
          interactive: contentHeight > height
          ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

          Column {
            id: settingsColumn
            width: parent.width
            spacing: Style.space(12)

            Text {
              width: parent.width
              text: "Popup Translator"
              color: root.foreground
              font.family: root.fontFamily
              font.pixelSize: Style.font.heading
              font.bold: true
            }

            PanelSeparator {
              width: parent.width
              foreground: root.foreground
            }

            Column {
              width: parent.width
              spacing: Style.space(8)

              PanelSectionHeader {
                text: "LANGUAGE"
                foreground: root.foreground
                fontFamily: root.fontFamily
              }

              Dropdown {
                width: parent.width
                label: "Target language"
                value: root.selectedTargetLanguage
                options: root.targetLanguageOptions
                foreground: root.foreground
                fontFamily: root.fontFamily
                enabled: !root.loading && !root.saving
                onChanged: function(value) {
                  root.selectedTargetLanguage = value
                  root.saved = false
                }
              }
            }

            PanelSeparator {
              width: parent.width
              foreground: root.foreground
            }

            Column {
              width: parent.width
              spacing: Style.space(8)

              PanelSectionHeader {
                text: "PROVIDER"
                foreground: root.foreground
                fontFamily: root.fontFamily
              }

              Dropdown {
                width: parent.width
                label: "Translation provider"
                value: root.selectedProvider
                options: [
                  { value: "bing", label: "Bing" },
                  { value: "transmart", label: "TranSmart" },
                  { value: "deepl", label: "DeepL" },
                  { value: "ai", label: "AI (OpenAI-compatible)" }
                ]
                foreground: root.foreground
                fontFamily: root.fontFamily
                enabled: !root.loading && !root.saving
                onChanged: function(value) {
                  root.selectedProvider = value
                  root.discardApiKeyInput()
                  root.saved = false
                }
              }

              Column {
                visible: root.aiSelected
                width: parent.width
                spacing: Style.space(8)

                Text {
                  width: parent.width
                  text: "Base URL"
                  color: root.dim
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                }

                TextField {
                  width: parent.width
                  text: root.selectedAiBaseUrl
                  maximumLength: 2048
                  placeholderText: "https://api.openai.com/v1"
                  foreground: root.foreground
                  enabled: !root.loading && !root.saving
                  onTextEdited: {
                    root.selectedAiBaseUrl = text
                    root.saved = false
                  }
                }

                Text {
                  width: parent.width
                  text: "Model"
                  color: root.dim
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                }

                TextField {
                  width: parent.width
                  text: root.selectedAiModel
                  maximumLength: 256
                  placeholderText: "gpt-5.6"
                  foreground: root.foreground
                  enabled: !root.loading && !root.saving
                  onTextEdited: {
                    root.selectedAiModel = text
                    root.saved = false
                  }
                }
              }

              Column {
                visible: root.apiKeySelected
                width: parent.width
                spacing: Style.space(8)

                Text {
                  width: parent.width
                  text: "API key"
                  color: root.dim
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                }

                TextField {
                  width: parent.width
                  text: root.apiKeyInput
                  password: true
                  maximumLength: 8192
                  placeholderText: root.apiKeyConfigured ? "Replace stored API key"
                    : root.aiSelected ? "API key (optional)" : "API key"
                  foreground: root.foreground
                  enabled: !root.loading && !root.saving
                  onTextEdited: {
                    root.apiKeyInput = text
                    root.apiKeyAction = text.trim() === "" ? "keep" : "set"
                    root.saved = false
                  }
                }

                Item {
                  width: parent.width
                  height: Math.max(apiKeyStatus.implicitHeight, removeKeyButton.visible ? removeKeyButton.implicitHeight : 0)

                  Text {
                    id: apiKeyStatus
                    anchors.left: parent.left
                    anchors.right: removeKeyButton.visible ? removeKeyButton.left : parent.right
                    anchors.rightMargin: removeKeyButton.visible ? Style.space(8) : 0
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.apiKeyStatus()
                    color: root.dim
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.caption
                    wrapMode: Text.WordWrap
                  }

                  Button {
                    id: removeKeyButton
                    visible: root.apiKeyConfigured && root.apiKeyAction !== "clear"
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Remove"
                    foreground: root.foreground
                    fontFamily: root.fontFamily
                    focusable: true
                    enabled: !root.saving
                    onClicked: {
                      root.apiKeyInput = ""
                      root.apiKeyAction = "clear"
                      root.saved = false
                    }
                  }
                }
              }
            }

            Text {
              visible: root.errorText !== ""
              width: parent.width
              text: root.errorText
              textFormat: Text.PlainText
              color: Commons.Color.urgent
              font.family: root.fontFamily
              font.pixelSize: Style.font.bodySmall
              wrapMode: Text.WordWrap
            }

            Item {
              width: parent.width
              height: saveButton.implicitHeight

              TextMetrics {
                id: savedLabelMetrics
                text: "Saved"
                font.family: root.fontFamily
                font.pixelSize: Style.font.body
              }

              Button {
                id: saveButton
                anchors.right: parent.right
                width: Math.ceil(savedLabelMetrics.advanceWidth)
                  + horizontalPadding * 2 + _reservedBorderLeft + _reservedBorderRight
                text: root.saved ? "Saved" : "Save"
                bordered: true
                focusable: true
                foreground: root.foreground
                fontFamily: root.fontFamily
                enabled: root.canSave && !root.saved
                onClicked: root.saveSettings()
              }
            }
          }
        }
      }
    }
  }
}
