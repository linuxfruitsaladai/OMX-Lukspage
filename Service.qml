import QtQuick
import Quickshell
import Quickshell.Io
import "ui/PixelFieldModel.js" as Model

// Companion shell service for linuxfruitsaladai.omx-lukspage.
// Provides IPC helpers (`omarchy-shell lukspage status|preview|syncState`) and
// direct properties/methods for OMX-Base Studio cohesion; boot-splash installation
// uses the verified release bundle staged into a root-owned directory.
Item {
  id: root

  property var shell: null
  property string omarchyPath: ""
  property var manifest: null

  readonly property string home: Quickshell.env("HOME")
  readonly property string stateHome: home + "/.local/state"
  readonly property string omxStateDir: stateHome + "/omarchy/omx-base"
  readonly property string omxStatePath: omxStateDir + "/state.json"
  readonly property string stagedSnapshotPath: omxStateDir + "/lukspage-stage.json"
  readonly property string rootConfigPath: "/etc/omx-lukspage/omx-base-luks.json"

  readonly property string pluginDir: Qt.resolvedUrl(".").toString().replace(/^file:\/\//, "").replace(/\/$/, "")
  readonly property bool hookInstalled: hookFile.loaded && hookFile.text().length > 0
  readonly property bool dropinInstalled: dropinFile.loaded && dropinFile.text().length > 0
  readonly property bool bundleInstalled: bundleSumsFile.loaded && bundleSumsFile.text().length > 0
  readonly property bool rootConfigInstalled: rootConfigFile.loaded && rootConfigFile.text().length > 0
  readonly property bool active: hookInstalled && dropinInstalled && bundleInstalled
  readonly property bool previewRunning: previewProc.running

  property var omxState: null
  property bool lukspageEnabled: true
  property string lastSyncedAt: ""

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

  FileView {
    id: rootConfigFile
    path: root.rootConfigPath
    blockLoading: true
    printErrors: false
  }

  FileView {
    id: omxStateFile
    path: root.omxStatePath
    watchChanges: true
    printErrors: false
    onLoaded: root.parseOmxState(text())
    onFileChanged: reload()
    onLoadFailed: root.resetOmxState()
  }

  Process {
    id: previewProc
    command: ["bash", root.pluginDir + "/preview.sh"]
  }

  Process {
    id: stageProc
  }

  function resetOmxState() {
    omxState = null
    lukspageEnabled = true
  }

  function parseOmxState(raw) {
    let txt = String(raw || "").trim()
    if (!txt) {
      resetOmxState()
      return
    }
    try {
      let parsed = JSON.parse(txt)
      if (!parsed || typeof parsed !== "object") {
        resetOmxState()
        return
      }
      omxState = parsed
      let targets = parsed.targets
      lukspageEnabled = !(targets && typeof targets === "object" && targets.lukspage === false)
    } catch (e) {
      resetOmxState()
    }
  }

  function buildLukspageSnapshot() {
    let parsed = root.omxState
    let defSnap = {
      paletteSpec: null,
      showWordmark: true,
      wordmarkText: "OMARCHY",
      etchMode: "",
      targets: { lukspage: true }
    }
    if (!parsed || typeof parsed !== "object") return defSnap

    let targets = parsed.targets
    if (targets && typeof targets === "object" && targets.lukspage === false) {
      return {
        paletteSpec: null,
        showWordmark: true,
        wordmarkText: "OMARCHY",
        etchMode: "",
        targets: { lukspage: false }
      }
    }

    let syncTogether = parsed.syncTogether !== false
    if (!syncTogether) {
      let targetSpecs = parsed.targetSpecs
      let lp = (targetSpecs && typeof targetSpecs === "object"
          && targetSpecs.lukspage && typeof targetSpecs.lukspage === "object")
        ? targetSpecs.lukspage
        : null
      if (!lp) return defSnap
      let lpPal = lp.paletteSpec
      let lpSpec = (lpPal && typeof lpPal === "object"
          && (lpPal.lit || lpPal.accentHex || Array.isArray(lpPal.stops)))
        ? Model.buildPaletteObject(lpPal, "#f7768e").spec
        : null
      let lpEtch = String(lp.etchMode || "")
      return {
        paletteSpec: lpSpec,
        showWordmark: (lp.showWordmark !== undefined && lp.showWordmark !== null) ? !!lp.showWordmark : true,
        wordmarkText: lp.wordmarkText ? Model.safeWordmarkText(lp.wordmarkText) : "OMARCHY",
        etchMode: Model.ETCH_MODES.indexOf(lpEtch) !== -1 ? lpEtch : "",
        targets: { lukspage: true }
      }
    }

    let live = parsed.liveOverrideSpec
    let liveSpec = (live && typeof live === "object"
        && (live.lit || live.accentHex || Array.isArray(live.stops)))
      ? Model.buildPaletteObject(live, "#f7768e").spec
      : null
    let wm = String(parsed.wordmarkOverride || "")
    let wmt = String(parsed.wordmarkTextOverride || "")
    let em = String(parsed.preferredEtchMode || "")
    return {
      paletteSpec: liveSpec,
      showWordmark: wm !== "off",
      wordmarkText: wmt ? Model.safeWordmarkText(wmt) : "OMARCHY",
      etchMode: Model.ETCH_MODES.indexOf(em) !== -1 ? em : "",
      targets: { lukspage: true }
    }
  }

  function status(): string {
    hookFile.reload()
    dropinFile.reload()
    bundleSumsFile.reload()
    rootConfigFile.reload()
    omxStateFile.reload()
    return JSON.stringify({
      id: "linuxfruitsaladai.omx-lukspage",
      hookInstalled: root.hookInstalled,
      dropinInstalled: root.dropinInstalled,
      bundleInstalled: root.bundleInstalled,
      rootConfigInstalled: root.rootConfigInstalled,
      active: root.active,
      lukspageEnabled: root.lukspageEnabled,
      previewRunning: root.previewRunning,
      lastSyncedAt: root.lastSyncedAt,
      omxStatePath: root.omxStatePath,
      stagedSnapshotPath: root.stagedSnapshotPath,
      rootConfigPath: root.rootConfigPath,
      bundleDir: "/usr/local/share/omx-lukspage",
      uninstallScript: "/usr/local/share/omx-lukspage/uninstall.sh"
    })
  }

  function preview(): string {
    if (!previewProc.running) previewProc.running = true
    return "ok"
  }

  function syncState(): string {
    hookFile.reload()
    dropinFile.reload()
    bundleSumsFile.reload()
    rootConfigFile.reload()
    omxStateFile.reload()
    parseOmxState(omxStateFile.text())

    let snapshot = buildLukspageSnapshot()
    let payloadJson = JSON.stringify(snapshot, null, 2)
    stageProc.command = [
      "python3", "-c",
      "import os, sys; p=sys.argv[1]; d=os.path.dirname(p); os.makedirs(d, exist_ok=True); t=p+'.tmp'; open(t,'w').write(sys.argv[2]); os.replace(t,p)",
      root.stagedSnapshotPath, payloadJson
    ]
    stageProc.running = true
    root.lastSyncedAt = new Date().toISOString()

    return JSON.stringify({
      ok: true,
      synced: true,
      active: root.active,
      lukspageEnabled: root.lukspageEnabled,
      rootConfigInstalled: root.rootConfigInstalled,
      lastSyncedAt: root.lastSyncedAt,
      stagedSnapshotPath: root.stagedSnapshotPath,
      rootConfigPath: root.rootConfigPath,
      snapshot: snapshot,
      applyCommand: "sudo install -Dm 0644 -o root -g root \"" + root.stagedSnapshotPath + "\" \"" + root.rootConfigPath + "\" && sudo omarchy-update-boot-splash"
    })
  }

  IpcHandler {
    target: "lukspage"

    function status(): string {
      return root.status()
    }

    function preview(): string {
      return root.preview()
    }

    function syncState(): string {
      return root.syncState()
    }
  }
}
