import QtQuick
import Quickshell
import Quickshell.Io

Scope {
  id: root

  required property string path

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
    return result
  }

  FileView {
    id: file
    path: root.path
    blockLoading: true
    printErrors: false
  }
}
