pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import "ui" as Ui

// Safe desktop preview of the OMX-Lukspage LUKS unlock screen.
// Simulates wrong-password shake/shockwave or "unlock" / Esc to exit.
ShellRoot {
  id: root

  property string phase: "password"
  readonly property Ui.Password password: Ui.Password {
    editable: root.phase === "password"
  }
  readonly property Ui.Layouts layouts: Ui.Layouts {
    layout: Quickshell.env("OMARCHY_SPLASH_XKBLAYOUT") || "us,dk"
    variant: Quickshell.env("OMARCHY_SPLASH_XKBVARIANT") || ","
  }

  property real progress: 0
  property string message: "Preview mode — enter \"unlock\" or press Esc to close"
  property string lastSubmitted: ""

  readonly property var colors: theme.colors
  readonly property var overridePaletteSpec: theme.overridePaletteSpec
  readonly property bool showWordmark: theme.showWordmark
  readonly property string wordmarkText: theme.wordmarkText
  readonly property string etchMode: theme.etchMode

  Ui.SplashColors {
    id: theme
    path: Quickshell.env("OMX_PREVIEW_COLORS") || "/var/lib/omarchy/login/colors"
    omxConfigPath: Quickshell.env("OMX_BASE_STATE_PATH") || (Quickshell.env("HOME") + "/.local/state/omarchy/omx-base/state.json")
    watchOmxConfig: true
  }

  function showPointer() {}

  function submit() {
    if (phase !== "password") return
    lastSubmitted = password.take()
    if (lastSubmitted.length === 0) return
    phase = "progress"
    progress = 0
    fakeProgress.restart()
    simulatedUnlock.restart()
  }

  function dismiss() {
    Qt.quit()
  }

  NumberAnimation {
    id: fakeProgress
    target: root
    property: "progress"
    from: 0
    to: 0.7
    duration: 2400
    easing.type: Easing.OutQuad
  }

  Timer {
    id: simulatedUnlock
    interval: 900
    onTriggered: {
      fakeProgress.stop()
      if (root.lastSubmitted === "unlock") {
        root.progress = 1.0
        exitTimer.restart()
      } else {
        root.progress = 0
        root.password.markFailed()
        root.phase = "password"
      }
    }
  }

  Timer {
    id: exitTimer
    interval: 350
    onTriggered: Qt.quit()
  }

  Variants {
    id: screenVariants
    model: Quickshell.screens

    Ui.Splash {
      required property var modelData
      screen: modelData
      shell: root
    }
  }
}
