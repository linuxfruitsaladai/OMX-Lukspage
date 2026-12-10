import QtQuick
import Quickshell
import Quickshell.Io
import "PixelFieldModel.js" as Model

Scope {
  id: root

  required property string path
  property string omxConfigPath: ""
  property bool watchOmxConfig: false

  readonly property var omxConfig: {
    const fallback = {
      overridePaletteSpec: null,
      showWordmark: true,
      wordmarkText: "OMARCHY",
      etchMode: ""
    }
    const txt = String(omxFile.text() || "").trim()
    if (!txt) return fallback
    try {
      const parsed = JSON.parse(txt)
      if (!parsed || typeof parsed !== "object") return fallback

      const targets = parsed.targets
      if (targets && typeof targets === "object" && targets.lukspage === false) {
        return fallback
      }

      const syncTogether = parsed.syncTogether !== false
      if (!syncTogether) {
        const targetSpecs = parsed.targetSpecs
        const lp = (targetSpecs && typeof targetSpecs === "object"
            && targetSpecs.lukspage && typeof targetSpecs.lukspage === "object")
          ? targetSpecs.lukspage
          : null
        if (!lp) return fallback
        const lpPal = lp.paletteSpec
        const lpSpec = (lpPal && typeof lpPal === "object"
            && (lpPal.lit || lpPal.accentHex || Array.isArray(lpPal.stops)))
          ? Model.buildPaletteObject(lpPal, "#f7768e").spec
          : null
        const lpEtch = String(lp.etchMode || "")
        return {
          overridePaletteSpec: lpSpec,
          showWordmark: (lp.showWordmark !== undefined && lp.showWordmark !== null) ? !!lp.showWordmark : true,
          wordmarkText: lp.wordmarkText ? Model.safeWordmarkText(lp.wordmarkText) : "OMARCHY",
          etchMode: Model.ETCH_MODES.indexOf(lpEtch) !== -1 ? lpEtch : ""
        }
      }

      if (parsed.paletteSpec && typeof parsed.paletteSpec === "object" && !parsed.liveOverrideSpec) {
        const snapPal = parsed.paletteSpec
        const snapSpec = (snapPal.lit || snapPal.accentHex || Array.isArray(snapPal.stops))
          ? Model.buildPaletteObject(snapPal, "#f7768e").spec
          : null
        const snapEtch = String(parsed.etchMode || "")
        return {
          overridePaletteSpec: snapSpec,
          showWordmark: (parsed.showWordmark !== undefined && parsed.showWordmark !== null) ? !!parsed.showWordmark : true,
          wordmarkText: parsed.wordmarkText ? Model.safeWordmarkText(parsed.wordmarkText) : "OMARCHY",
          etchMode: Model.ETCH_MODES.indexOf(snapEtch) !== -1 ? snapEtch : ""
        }
      }

      const live = parsed.liveOverrideSpec
      const liveSpec = (live && typeof live === "object"
          && (live.lit || live.accentHex || Array.isArray(live.stops)))
        ? Model.buildPaletteObject(live, "#f7768e").spec
        : null
      const wm = String(parsed.wordmarkOverride || "")
      const wmt = String(parsed.wordmarkTextOverride || "")
      const em = String(parsed.preferredEtchMode || "")
      return {
        overridePaletteSpec: liveSpec,
        showWordmark: wm !== "off",
        wordmarkText: wmt ? Model.safeWordmarkText(wmt) : "OMARCHY",
        etchMode: Model.ETCH_MODES.indexOf(em) !== -1 ? em : ""
      }
    } catch (e) {
      return fallback
    }
  }

  readonly property var overridePaletteSpec: omxConfig.overridePaletteSpec
  readonly property bool showWordmark: omxConfig.showWordmark
  readonly property string wordmarkText: omxConfig.wordmarkText
  readonly property string etchMode: omxConfig.etchMode

  readonly property var colors: {
    const result = {
      background: "#1a1b26",
      foreground: "#c0caf5",
      accent: "#a8cd76",
      error: "#f7768e"
    }
    for (const line of file.text().split("\n")) {
      const match = /^(background|foreground|accent|error)=(#[0-9a-fA-F]{6})$/.exec(line.trim())
      if (match) result[match[1]] = match[2]
    }
    if (omxConfig.overridePaletteSpec) {
      const pal = Model.buildPaletteObject(omxConfig.overridePaletteSpec, result.error)
      result.background = pal.spec.bgHex
      result.accent = pal.spec.accentHex
      const bgLum = Model.relativeLuminance(Model.parseHexRgb(result.background))
      const fgLum = Model.relativeLuminance(Model.parseHexRgb(result.foreground))
      if (bgLum > 0.5 && fgLum > 0.45) result.foreground = "#1e2030"
      else if (bgLum <= 0.5 && fgLum <= 0.45) result.foreground = "#dce4ff"
    }
    return result
  }

  FileView {
    id: file
    path: root.path
    blockLoading: true
    printErrors: false
  }

  FileView {
    id: omxFile
    path: root.omxConfigPath
    blockLoading: !root.watchOmxConfig
    watchChanges: root.watchOmxConfig
    printErrors: false
    onFileChanged: reload()
  }
}
