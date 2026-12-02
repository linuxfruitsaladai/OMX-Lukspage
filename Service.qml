import QtQuick
import Quickshell
import Quickshell.Io

// Companion shell service for linuxfruitsaladai.omx-lukspage.
// Provides IPC helpers (`omarchy-shell lukspage status|preview`) when added
// via `omarchy plugin add`; boot-splash installation uses the verified
// release bundle staged into a root-owned directory (see README.md).
Item {
  id: root

  property var shell: null
  property string omarchyPath: ""
  property var manifest: null

  readonly property string pluginDir: Qt.resolvedUrl(".").toString().replace(/^file:\/\//, "").replace(/\/$/, "")
  readonly property bool hookInstalled: hookFile.loaded && hookFile.text().length > 0
  readonly property bool dropinInstalled: dropinFile.loaded && dropinFile.text().length > 0
  readonly property bool bundleInstalled: bundleSumsFile.loaded && bundleSumsFile.text().length > 0

  FileView {
    id: hookFile
    path: "/etc/initcpio/install/omx-lukspage"
    blockLoading: true
    printErrors: false
  }

  FileView {
    id: dropinFile
    path: "/etc/mkinitcpio.conf.d/zz-omx-lukspage.conf"
    blockLoading: true
    printErrors: false
  }

  FileView {
    id: bundleSumsFile
    path: "/usr/local/share/omx-lukspage/SHA256SUMS"
    blockLoading: true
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
      bundleSumsFile.reload()
      return JSON.stringify({
        id: "linuxfruitsaladai.omx-lukspage",
        hookInstalled: root.hookInstalled,
        dropinInstalled: root.dropinInstalled,
        bundleInstalled: root.bundleInstalled,
        active: root.hookInstalled && root.dropinInstalled && root.bundleInstalled,
        bundleDir: "/usr/local/share/omx-lukspage",
        uninstallScript: "/usr/local/share/omx-lukspage/uninstall.sh"
      })
    }

    function preview(): string {
      if (!previewProc.running) previewProc.running = true
      return "ok"
    }
  }
}
