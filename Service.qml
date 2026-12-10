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
  readonly property string stagedSnapshotPath: omxStateDir + "/lukspage/snapshot.json"
  readonly property string rootConfigPath: "/etc/omx-lukspage/omx-base-luks.json"
  readonly property int maxSnapshotBytes: 4096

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
  property bool syncStaging: false
  property bool stagedSnapshotValid: false
  property string stagedSha256: ""
  property int stagedByteLength: 0
  property string lastApplyCommand: ""
  property string lastSyncError: ""

  signal snapshotStaged(bool ok, string applyCommand, string errorMessage)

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
    property var pendingSnapshot: null
    stdout: StdioCollector { id: stageOut; waitForEnd: true }
    stderr: StdioCollector { id: stageErr; waitForEnd: true }
    onExited: function(exitCode) {
      root.syncStaging = false
      if (exitCode !== 0) {
        root.stagedSnapshotValid = false
        root.stagedSha256 = ""
        root.stagedByteLength = 0
        root.lastApplyCommand = ""
        root.lastSyncError = String(stageErr.text || "Staging failed").trim()
        root.snapshotStaged(false, "", root.lastSyncError)
        return
      }
      try {
        let meta = JSON.parse(String(stageOut.text || "{}"))
        let sha = String(meta.sha256 || "")
        let bytes = parseInt(meta.bytes, 10)
        if (!/^[0-9a-f]{64}$/.test(sha) || !Number.isFinite(bytes) || bytes <= 0 || bytes > root.maxSnapshotBytes) {
          throw new Error("Invalid staged snapshot metadata")
        }
        root.stagedSha256 = sha
        root.stagedByteLength = bytes
        root.stagedSnapshotValid = true
        root.lastSyncedAt = new Date().toISOString()
        root.lastSyncError = ""
        root.lastApplyCommand = root.buildProtectedApplyCommand(root.stagedSnapshotPath, sha, root.rootConfigPath)
        root.snapshotStaged(true, root.lastApplyCommand, "")
      } catch (e) {
        root.stagedSnapshotValid = false
        root.stagedSha256 = ""
        root.stagedByteLength = 0
        root.lastApplyCommand = ""
        root.lastSyncError = String(e)
        root.snapshotStaged(false, "", root.lastSyncError)
      }
    }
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

  function _shellSingleQuote(val) {
    return "'" + String(val || "").replace(/'/g, "'\\''") + "'"
  }

  function validateLukspageSnapshot(snap) {
    if (!snap || typeof snap !== "object") return false
    if (snap.paletteSpec !== null && typeof snap.paletteSpec !== "object") return false
    if (typeof snap.showWordmark !== "boolean") return false
    if (typeof snap.wordmarkText !== "string" || snap.wordmarkText.length > 24) return false
    if (typeof snap.etchMode !== "string" || snap.etchMode.length > 24) return false
    if (!snap.targets || typeof snap.targets !== "object" || typeof snap.targets.lukspage !== "boolean") return false
    let jsonLen = JSON.stringify(snap, null, 2).length
    return jsonLen > 0 && jsonLen <= root.maxSnapshotBytes
  }

  function buildProtectedApplyCommand(srcPath, expectedSha256, destPath) {
    if (!/^[0-9a-f]{64}$/.test(String(expectedSha256 || ""))) return ""
    let helper = [
      'import hashlib, json, os, sys',
      'src, dst, exp, lim = sys.argv[1:5]',
      'max_b = int(lim)',
      'fd = os.open(src, os.O_RDONLY | os.O_NOFOLLOW)',
      'try:',
      '    data = os.read(fd, max_b + 1)',
      'finally:',
      '    os.close(fd)',
      'if not data or len(data) > max_b:',
      '    raise SystemExit("Snapshot size exceeds limit")',
      'if hashlib.sha256(data).hexdigest() != exp:',
      '    raise SystemExit("Snapshot SHA-256 mismatch")',
      'parsed = json.loads(data.decode("utf-8"))',
      'if not isinstance(parsed, dict) or not isinstance(parsed.get("targets"), dict):',
      '    raise SystemExit("Invalid snapshot schema")',
      'ofd = os.open(dst, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)',
      'try:',
      '    os.write(ofd, data)',
      'finally:',
      '    os.close(ofd)'
    ].join('\n')
    return 'cfg_stage="$(sudo mktemp -d /run/omx-lukspage-cfg.XXXXXX)" && ' +
      'sudo python3 -c ' + _shellSingleQuote(helper) + ' ' +
      _shellSingleQuote(srcPath) + ' "$cfg_stage/omx-base-luks.json" ' +
      expectedSha256 + ' ' + String(root.maxSnapshotBytes) + ' && ' +
      'sudo install -Dm 0644 -o root -g root "$cfg_stage/omx-base-luks.json" ' + _shellSingleQuote(destPath) + ' && ' +
      'sudo omarchy-update-boot-splash ; rc=$?; sudo rm -rf "$cfg_stage"; (exit $rc)'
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
      syncStaging: root.syncStaging,
      stagedSnapshotValid: root.stagedSnapshotValid,
      stagedSha256: root.stagedSha256,
      stagedByteLength: root.stagedByteLength,
      lastSyncedAt: root.lastSyncedAt,
      lastSyncError: root.lastSyncError,
      omxStatePath: root.omxStatePath,
      stagedSnapshotPath: root.stagedSnapshotPath,
      rootConfigPath: root.rootConfigPath,
      applyCommand: root.lastApplyCommand,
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

    if (stageProc.running) {
      return JSON.stringify({
        ok: true,
        staging: true,
        synced: false,
        applyCommand: "",
        error: "Staging already in progress"
      })
    }

    let snapshot = buildLukspageSnapshot()
    if (!validateLukspageSnapshot(snapshot)) {
      root.stagedSnapshotValid = false
      root.stagedSha256 = ""
      root.stagedByteLength = 0
      root.lastApplyCommand = ""
      root.lastSyncError = "Snapshot failed schema or size validation"
      return JSON.stringify({
        ok: false,
        staging: false,
        synced: false,
        stagedSnapshotValid: false,
        applyCommand: "",
        error: root.lastSyncError
      })
    }

    let payloadJson = JSON.stringify(snapshot, null, 2) + "\n"
    root.stagedSnapshotValid = false
    root.stagedSha256 = ""
    root.stagedByteLength = 0
    root.lastApplyCommand = ""
    root.lastSyncError = ""
    root.syncStaging = true

    let stageScript = [
      'import hashlib, json, os, sys',
      'p, raw, lim = sys.argv[1:4]',
      'max_b = int(lim)',
      'data = raw.encode("utf-8")',
      'if not data or len(data) > max_b:',
      '    raise SystemExit("Snapshot size out of bounds")',
      'json.loads(raw)',
      'd = os.path.dirname(p)',
      'os.makedirs(d, mode=0o700, exist_ok=True)',
      'if os.path.islink(d):',
      '    raise SystemExit("State dir cannot be a symlink")',
      'os.chmod(d, 0o700)',
      'tmp = p + ".tmp." + str(os.getpid())',
      'fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o600)',
      'try:',
      '    os.write(fd, data)',
      '    os.fsync(fd)',
      'finally:',
      '    os.close(fd)',
      'os.replace(tmp, p)',
      'rfd = os.open(p, os.O_RDONLY | os.O_NOFOLLOW)',
      'try:',
      '    verified = os.read(rfd, max_b + 1)',
      'finally:',
      '    os.close(rfd)',
      'if len(verified) != len(data) or verified != data:',
      '    raise SystemExit("Staged file readback mismatch")',
      'print(json.dumps({"sha256": hashlib.sha256(verified).hexdigest(), "bytes": len(verified)}))'
    ].join('\n')

    stageProc.pendingSnapshot = snapshot
    stageProc.command = [
      "python3", "-c", stageScript,
      root.stagedSnapshotPath, payloadJson, String(root.maxSnapshotBytes)
    ]
    stageProc.running = true

    return JSON.stringify({
      ok: true,
      staging: true,
      synced: false,
      active: root.active,
      lukspageEnabled: root.lukspageEnabled,
      rootConfigInstalled: root.rootConfigInstalled,
      stagedSnapshotValid: false,
      lastSyncedAt: root.lastSyncedAt,
      stagedSnapshotPath: root.stagedSnapshotPath,
      rootConfigPath: root.rootConfigPath,
      snapshot: snapshot,
      applyCommand: "",
      statusCommand: "omarchy-shell lukspage status"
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
