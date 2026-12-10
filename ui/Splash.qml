import QtQuick
import Quickshell
import Quickshell.Wayland

// One screen of the OMX-Lukspage boot splash, matching OMX-LockScreen-LFS:
// Bayer-dithered animated pixel field, etched OMARCHY wordmark, centered
// password prompt with typing ripples, wrong-password shake & error shockwave,
// reveal toggle, layout switcher, and progress bar for startup-cover handoff.
PanelWindow {
  id: window

  required property var shell
  readonly property var colors: shell.colors
  readonly property Password password: shell.password
  readonly property Layouts layouts: shell.layouts

  readonly property int fieldWidth: Math.min(381, Math.max(240, width - 48))
  readonly property int fieldHeight: 67
  readonly property int outlineThickness: 3
  readonly property real heroWordmarkHeight: pixelField.computedWordmarkHeight
  readonly property real heroWordmarkGap: Math.round(pixelField.computedCellSize * 4.2)
  readonly property real heroWordmarkBottomY: Math.min(
    Math.round((height + heroWordmarkHeight) / 2),
    height - heroWordmarkGap - fieldHeight - 36
  )

  anchors {
    top: true
    bottom: true
    left: true
    right: true
  }
  exclusionMode: ExclusionMode.Ignore
  WlrLayershell.layer: WlrLayer.Overlay
  WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
  WlrLayershell.namespace: "omarchy-splash"
  color: colors.background

  FontLoader {
    id: mono
    source: "file:///usr/share/fonts/noto/NotoSansMono-Regular.ttf"
  }

  function reveal(shown, held) {
    password.revealHeld = !!held && shown && field.visible
    password.revealed = shown && field.visible
  }

  PixelField {
    id: pixelField
    anchors.fill: parent
    active: true
    showWordmark: window.shell.showWordmark !== undefined ? window.shell.showWordmark : true
    wordmarkText: window.shell.wordmarkText || "OMARCHY"
    overridePaletteSpec: window.shell.overridePaletteSpec || null
    overrideEtchMode: window.shell.etchMode || ""
    backgroundColor: window.colors.background
    foregroundColor: window.colors.foreground
    accentColor: window.colors.accent
    errorColor: window.colors.error
    wordmarkBottomY: window.heroWordmarkBottomY
    quietRects: field.visible
      ? [{ x: field.x, y: field.y, w: field.width, h: field.height }]
      : (progressBox.visible ? [{ x: progressBox.x, y: progressBox.y, w: progressBox.width, h: progressBox.height }] : [])
  }

  MouseArea {
    id: pointer

    property point last: Qt.point(NaN, NaN)
    property bool moved: false
    property bool hoverWordmark: false

    anchors.fill: parent
    acceptedButtons: Qt.LeftButton
    hoverEnabled: true
    cursorShape: hoverWordmark ? Qt.PointingHandCursor : (field.visible && moved ? Qt.ArrowCursor : Qt.BlankCursor)

    onPositionChanged: mouse => {
      if (field.visible && !isNaN(last.x) && (mouse.x !== last.x || mouse.y !== last.y)) moved = true
      last = Qt.point(mouse.x, mouse.y)
      hoverWordmark = pixelField.hitTestWordmark(mouse.x, mouse.y)
      pixelField.pointerMoved(mouse.x, mouse.y)
    }
    onMovedChanged: if (moved) window.shell.showPointer()
    onPressed: mouse => {
      keyInput.forceActiveFocus()
      pixelField.pointerPressed(mouse.x, mouse.y)
    }
    onReleased: mouse => pixelField.pointerReleased(mouse.x, mouse.y)
    onExited: {
      hoverWordmark = false
      pixelField.pointerExited()
    }
    onCanceled: {
      hoverWordmark = false
      pixelField.pointerExited()
    }
  }

  Rectangle {
    id: field

    readonly property color borderColor: window.password.failed ? window.colors.error : window.colors.accent
    readonly property real eyeReserve: Math.round(eye.width + 12)
    readonly property real contentLeft: window.outlineThickness + 18 + eyeReserve
    readonly property real contentRight: width - window.outlineThickness - 18 - eyeReserve
    readonly property real contentWidth: Math.max(40, contentRight - contentLeft)
    property int lastTextLen: 0

    visible: window.shell.phase === "password"
    width: window.fieldWidth
    height: window.fieldHeight
    x: (parent.width - width) / 2
    y: pixelField.showWordmark
      ? (window.heroWordmarkBottomY + window.heroWordmarkGap)
      : Math.round((parent.height - window.fieldHeight) / 2)
    color: Qt.alpha(window.colors.background, 0.8)
    border.width: window.outlineThickness
    border.color: borderColor
    clip: true
    opacity: visible ? 1 : 0
    scale: visible ? 1 : 0.96

    Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
    Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

    onVisibleChanged: {
      if (!visible) {
        pointer.moved = false
        window.reveal(false)
      } else {
        keyInput.forceActiveFocus()
      }
    }

    transform: Translate {
      id: shakeTransform

      SequentialAnimation on x {
        id: shakeAnimation
        running: false
        NumberAnimation { to: -14; duration: 45; easing.type: Easing.OutQuad }
        NumberAnimation { to: 12; duration: 65; easing.type: Easing.InOutSine }
        NumberAnimation { to: -8; duration: 55; easing.type: Easing.InOutSine }
        NumberAnimation { to: 4; duration: 45; easing.type: Easing.InOutSine }
        NumberAnimation { to: 0; duration: 40; easing.type: Easing.OutQuad }
      }
    }

    Connections {
      target: window.password

      function onFailedCountChanged() {
        if (window.password.failedCount > 0) {
          shakeAnimation.restart()
          pixelField.pulsePrompt(field.x + field.width * 0.5, field.y + field.height * 0.5, true)
        }
      }

      function onTextChanged() {
        const len = [...window.password.text].length
        if (len > field.lastTextLen && field.visible) {
          pixelField.pulsePrompt(field.x + field.width * 0.5, field.y + field.height * 0.5, false)
        }
        field.lastTextLen = len
      }
    }

    // Centered password dots that shrink smoothly once the passphrase outgrows the field.
    Item {
      id: dotsArea
      visible: !window.password.revealed && dotRepeater.model > 0
      x: field.contentLeft
      width: field.contentWidth
      height: parent.height
      clip: true

      readonly property int dotCount: [...window.password.text].length
      readonly property real baseDiameter: 11
      readonly property real baseGap: 6
      readonly property real rawWidth: dotCount > 0 ? (dotCount * baseDiameter + (dotCount - 1) * baseGap) : 0
      readonly property real dotScale: rawWidth > width && rawWidth > 0 ? width / rawWidth : 1
      readonly property real scaledDiameter: Math.max(2, baseDiameter * dotScale)
      readonly property real scaledGap: Math.max(1, baseGap * dotScale)

      Row {
        anchors.centerIn: parent
        spacing: dotsArea.scaledGap

        Repeater {
          id: dotRepeater
          model: window.password.revealed ? 0 : dotsArea.dotCount

          Rectangle {
            width: dotsArea.scaledDiameter
            height: width
            radius: width / 2
            color: window.colors.foreground
          }
        }
      }
    }

    // Revealed password, centered while it fits and scrolled to the tail when longer.
    Item {
      x: field.contentLeft
      width: field.contentWidth
      height: parent.height
      clip: true
      visible: window.password.revealed && window.password.text.length > 0

      Text {
        x: width <= parent.width ? (parent.width - width) / 2 : parent.width - width
        anchors.verticalCenter: parent.verticalCenter
        text: window.password.text
        textFormat: Text.PlainText
        font.family: mono.name
        font.pixelSize: 20
        color: window.colors.foreground
      }
    }

    Text {
      x: field.contentLeft
      width: field.contentWidth
      height: parent.height
      visible: window.password.text.length === 0
      text: window.password.failed ? "Wrong password" : "Enter disk password"
      textFormat: Text.PlainText
      font.family: mono.name
      font.pixelSize: 18
      font.italic: window.password.failed
      color: window.password.failed ? window.colors.error : Qt.alpha(window.colors.foreground, 0.66)
      horizontalAlignment: Text.AlignHCenter
      verticalAlignment: Text.AlignVCenter
      elide: Text.ElideRight
    }

    Eye {
      id: eye
      anchors.right: parent.right
      anchors.rightMargin: window.outlineThickness + 18
      anchors.verticalCenter: parent.verticalCenter
      height: 14
      color: field.borderColor
      cutout: window.colors.background
      crossed: !window.password.revealed
      opacity: window.password.revealed || eyeMouse.containsMouse ? 1.0 : 0.65

      Behavior on opacity { NumberAnimation { duration: 140 } }

      MouseArea {
        id: eyeMouse
        anchors.fill: parent
        anchors.margins: -8
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: {
          keyInput.forceActiveFocus()
          window.reveal(!window.password.revealed)
        }
      }
    }
  }

  Item {
    id: layoutIndicator
    anchors.right: parent.right
    anchors.bottom: parent.bottom
    anchors.margins: 32
    width: toggle.width
    height: toggle.height
    visible: field.visible && window.layouts.count > 1

    property color tint: window.colors.foreground

    ColorAnimation {
      id: layoutFlash
      target: layoutIndicator
      property: "tint"
      from: window.colors.accent
      to: window.colors.foreground
      duration: 450
      easing.type: Easing.OutQuad
    }

    Connections {
      target: window.layouts
      function onIndexChanged() {
        if (field.visible) layoutFlash.restart()
      }
    }

    Row {
      id: toggle
      spacing: 10

      Text {
        anchors.verticalCenter: parent.verticalCenter
        text: window.layouts.label
        textFormat: Text.PlainText
        font.family: mono.name
        font.pixelSize: 16
        color: layoutIndicator.tint
      }

      Keyboard {
        anchors.verticalCenter: parent.verticalCenter
        height: 14
        color: layoutIndicator.tint
      }
    }

    MouseArea {
      anchors.fill: parent
      anchors.margins: -8
      cursorShape: Qt.PointingHandCursor
      onClicked: {
        keyInput.forceActiveFocus()
        window.layouts.next()
        window.password.touchReveal()
      }
    }
  }

  Rectangle {
    id: progressBox
    visible: window.shell.phase === "progress"
    width: 300
    height: 10
    x: (parent.width - width) / 2
    y: field.y + (field.height - height) / 2
    color: Qt.tint(window.colors.background, Qt.alpha(window.colors.foreground, 0.1))

    Rectangle {
      width: Math.max(1, Math.round(parent.width * window.shell.progress))
      height: parent.height
      color: window.colors.foreground
    }
  }

  Text {
    x: (parent.width - width) / 2
    y: field.y + field.height + 24
    width: Math.min(implicitWidth, parent.width - 80)
    text: window.shell.message ?? ""
    textFormat: Text.PlainText
    elide: Text.ElideRight
    font.family: mono.name
    font.pixelSize: 16
    color: window.colors.foreground
  }

  TextInput {
    id: keyInput
    width: 1
    height: 1
    opacity: 0
    focus: true
    echoMode: TextInput.Password

    onTextChanged: {
      if (text === "") return
      window.password.append(text)
      text = ""
    }

    Keys.onReleased: event => {
      if (event.key === Qt.Key_F8 && !event.isAutoRepeat && window.password.revealHeld) {
        window.reveal(false)
      }
    }

    Keys.onPressed: event => {
      event.accepted = true
      const action = window.password.actionForKey(
        event.key, event.modifiers, event.text, event.isAutoRepeat,
        field.visible, window.layouts.count
      )
      if (action === "toggleReveal") {
        window.reveal(!window.password.revealed)
      } else if (action === "nextLayout") {
        window.layouts.next()
        window.password.touchReveal()
      } else if (action === "reveal") {
        window.reveal(true, true)
      } else if (action === "dismiss") {
        window.shell.dismiss()
      } else if (action === "submit") {
        window.shell.submit()
      } else if (action === "removeLast") {
        window.password.removeLast()
      } else if (action === "clear") {
        window.password.clear()
      } else if (action === "append") {
        window.password.append(event.text)
      }
    }
  }
}
