import QtQuick
import Quickshell
import Quickshell.Io

// Companion shell service for linuxfruitsaladai.omx-lukspage.
// Provides IPC helpers (`omarchy-shell lukspage status|preview`) when added
// via `omarchy plugin add`; boot-splash installation still uses install.sh
// so the mkinitcpio hook can be written with sudo.
Item {
  id: root

  property var shell: null
  property string omarchyPath: ""
  property var manifest: null

  readonly property string pluginDir: Qt.resolvedUrl(".").toString().replace(/^file:\/\//, "").replace(/\/$/, "")
  readonly property bool hookInstalled: hookFile.loaded && hookFile.text().length > 0
  readonly property bool dropinInstalled: dropinFile.loaded && dropinFile.text().length > 0

  FileView {
    id: hookFile
    path: "/etc/initcpio/install/omx-lukspage"
    printErrors: false
  }

  FileView {
    id: dropinFile
    path: "/etc/mkinitcpio.conf.d/zz-omx-lukspage.conf"
    printErrors: false
  }

  Process {
    id: previewProc
    command: ["bash", root.pluginDir + "/preview.sh"]
  }

  IpcHandler {
    target: "lukspage"

    function status(): string {
      hookFile.reload()
      dropinFile.reload()
      return JSON.stringify({
        id: "linuxfruitsaladai.omx-lukspage",
        hookInstalled: root.hookInstalled,
        dropinInstalled: root.dropinInstalled,
        active: root.hookInstalled && root.dropinInstalled,
        installScript: root.pluginDir + "/install.sh"
      })
    }

    function preview(): string {
      if (!previewProc.running) previewProc.running = true
      return "ok"
    }
  }
}
