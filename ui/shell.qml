import QtQuick
import Quickshell
import Quickshell.I3
import Quickshell.Io

// The boot splash and LUKS drive-unlock prompt running in the initramfs under sway.
// Preserves omarchy-splash's request/answer/IPC protocol while rendering Splash.qml
// with the OMX-LockScreen-LFS Bayer pixel field and etched OMARCHY wordmark.
ShellRoot {
  id: root

  settings.watchFiles: false

  readonly property string run: "/run/omarchy-splash"

  property string phase: "splash"
  readonly property Password password: Password {
    editable: root.phase === "password"
  }

  readonly property Layouts layouts: Layouts {
    layout: Quickshell.env("OMARCHY_SPLASH_XKBLAYOUT") ?? ""
    variant: Quickshell.env("OMARCHY_SPLASH_XKBVARIANT") ?? ""
    onIndexChanged: I3.dispatch(`input type:keyboard xkb_switch_layout ${index}`)
  }

  property int requestId: 0
  property int submittedId: 0
  property var requestCommand: []
  property real progress: 0
  property string message: ""

  readonly property var colors: theme.colors
  readonly property var overridePaletteSpec: theme.overridePaletteSpec
  readonly property bool showWordmark: theme.showWordmark
  readonly property string wordmarkText: theme.wordmarkText
  readonly property string etchMode: theme.etchMode

  property bool pointerShown: false

  function showPointer() {
    if (pointerShown) return
    pointerShown = true
    centerPointer()
    I3.dispatch("seat * hide_cursor 3000")
  }

  function centerPointer() {
    const screens = Array.from(Quickshell.screens)
    if (screens.length === 0) return
    const left = Math.min(...screens.map(s => s.x))
    const top = Math.min(...screens.map(s => s.y))
    const screen = screens.find(s => s.x === left && s.y === top) ?? screens[0]
    I3.dispatch(`seat * cursor set ${Math.round(screen.x - left + screen.width / 2)} ${Math.round(screen.y - top + screen.height / 2)}`)
  }

  function submit() {
    if (phase !== "password" || requestId === submittedId) return
    submittedId = requestId
    unlock.pending = password.take()
    phase = "progress"
    fakeProgress.restart()
    unlock.command = ["/usr/lib/omarchy-splash/answer", String(requestId)].concat(requestCommand)
    unlock.running = true
  }

  function dismiss() {
    dismissedFile.setText("1\n")
    Qt.quit()
  }

  function readRequest() {
    const fields = {}
    for (const line of requestFile.text().split("\n")) {
      const split = line.indexOf("=")
      if (split > 0) fields[line.slice(0, split)] = line.slice(split + 1)
    }
    const id = parseInt(fields.id, 10)
    if (!(id > requestId) || !fields.command) return
    requestId = id
    requestCommand = fields.command.split(" ").filter(argument => argument.length > 0)
    if (unlock.running) return
    if (parseInt(answeringFile.text(), 10) === id) {
      submittedId = id
      phase = "progress"
      fakeProgress.restart()
    } else {
      phase = "password"
    }
  }

  SplashColors {
    id: theme
    path: root.run + "/colors"
    omxConfigPath: Qt.resolvedUrl("omx-base-luks.json").toString().replace(/^file:\/\//, "")
  }

  FileView {
    id: requestFile
    path: root.run + "/request"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: root.readRequest()
  }

  FileView {
    path: root.run + "/message"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: root.message = text().trim()
  }

  FileView {
    id: answeringFile
    path: root.run + "/answering"
    blockLoading: true
    printErrors: false
  }

  FileView {
    id: readyFile
    path: root.run + "/ready"
    preload: false
    printErrors: false
  }

  FileView {
    id: dismissedFile
    path: root.run + "/dismissed"
    preload: false
    blockWrites: true
    printErrors: false
  }

  Process {
    id: unlock

    property string pending: ""

    stdinEnabled: true
    onStarted: {
      write(pending)
      pending = ""
      stdinEnabled = false
    }
    onExited: exitCode => {
      stdinEnabled = true
      if (exitCode === 0 && root.requestId === root.submittedId) {
        root.settle()
        return
      }
      fakeProgress.stop()
      root.progress = 0
      if (exitCode !== 0) root.password.markFailed()
      root.phase = "password"
    }
  }

  NumberAnimation {
    id: fakeProgress
    target: root
    property: "progress"
    from: 0
    to: 0.7
    duration: 4400
    easing.type: Easing.OutQuad
  }

  function settle() {
    const to = fakeProgress.to
    const pace = fakeProgress.running ? 2 * to * Math.sqrt(Math.max(0, 1 - progress / to)) / (fakeProgress.duration / 1000) : 0
    fakeProgress.stop()
    const time = settling.duration / 1000
    const rest = Math.max(0.65, progress + pace * time / 2)
    if (rest - progress < 0.001) return
    const slope = pace * time / (rest - progress)
    settling.to = rest
    settling.easing.bezierCurve = [1 / 3, slope / 3, 2 / 3, 1, 1, 1]
    settling.restart()
  }

  NumberAnimation {
    id: settling
    target: root
    property: "progress"
    duration: 1100
    easing.type: Easing.BezierSpline
    easing.bezierCurve: [1 / 3, 0, 2 / 3, 1, 1, 1]
  }

  IpcHandler {
    target: "splash"

    function progress(): string {
      return root.phase === "progress" ? String(root.progress) : "none"
    }
  }

  Variants {
    model: Quickshell.screens

    Splash {
      required property var modelData
      screen: modelData
      shell: root
    }
  }

  Component.onCompleted: readyFile.setText("1\n")
}
