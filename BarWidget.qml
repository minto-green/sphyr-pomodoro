import QtQuick
import QtQuick.Controls
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "PomoModel.js" as Pomo

// Bar widget and Focus Ring + Left Side Rail panel for sphyr.pomodoro (v1.2.0).
BarWidget {
  id: root
  moduleName: "sphyr.pomodoro"

  property int _serviceRetry: 0
  readonly property var pomo: {
    var _r = _serviceRetry
    return bar && bar.shell && typeof bar.shell.serviceFor === "function"
      ? bar.shell.serviceFor("sphyr.pomodoro") : null
  }
  Timer {
    interval: 250
    repeat: true
    running: !root.ready && root._serviceRetry < 40
    onTriggered: root._serviceRetry += 1
  }

  readonly property bool ready: pomo !== null && pomo !== undefined
  readonly property string mode: ready ? pomo.mode : "timed"
  readonly property string phase: ready ? pomo.phase : "idle"
  readonly property bool isFreedom: ready ? pomo.isFreedom : (mode === "freedom")
  readonly property bool freedomMode: mode === "freedom" || isFreedom
  readonly property bool isFocus: ready ? pomo.isFocus : false
  readonly property bool isBreak: ready ? pomo.isBreak : false
  readonly property bool active: ready ? pomo.active : false
  readonly property bool running: ready ? pomo.running : false
  readonly property bool paused: ready ? pomo.paused : false
  readonly property string clock: ready ? pomo.clock : "00:00"
  readonly property string icon: ready ? pomo.icon : "󰔛"
  readonly property string phaseLabel: ready ? pomo.phaseLabel : strings.t("app.name")
  readonly property real progress: ready ? pomo.progress : 0
  readonly property var cfg: Pomo.config(root.settings)
  readonly property int todayFocusSeconds: ready ? pomo.todayFocusSeconds : 0
  readonly property int todayBreakSeconds: ready ? pomo.todayBreakSeconds : 0
  readonly property int todayCount: ready ? pomo.todayCount : 0
  readonly property var history: ready ? pomo.history : ({})
  readonly property int historyRevision: ready ? pomo.historyRevision : 0
  readonly property var tasksMap: ready ? pomo.tasks : ({})
  readonly property int tasksRevision: ready ? pomo.tasksRevision : 0
  readonly property var savedTags: ready ? pomo.savedTags : null
  readonly property string currentDayKey: ready ? pomo.currentDayKey : Pomo.todayKey()
  readonly property var streakStats: ready ? pomo.streakStats : Pomo.computeStreakStats({}, new Date())
  readonly property var todayTaskSummary: ready ? pomo.todayTaskSummary : ({ total: 0, done: 0, pending: 0, items: [] })
  readonly property bool chimeActive: ready ? pomo.chimeActive : false
  readonly property bool dndApplied: ready ? pomo.dndApplied : false
  readonly property string saveError: ready ? pomo.saveError : ""

  readonly property color accent: Commons.Color.accent
  readonly property color fg: bar ? bar.foreground : Commons.Color.foreground
  readonly property color popBg: Commons.Color.popups.background
  readonly property color popFg: Commons.Color.popups.text
  readonly property string fontFamily: bar && bar.fontFamily ? bar.fontFamily : Style.font.family
  readonly property var labelLocale: Qt.locale(Commons.I18n.formatLocale)
  readonly property bool focusRunning: isFocus && running

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  property bool popupOpen: false
  property string activeMode: "timed" // timed | free | tasks | stats
  property int viewYear: new Date().getFullYear()
  property int viewMonth: new Date().getMonth()
  property string selectedDayKey: Pomo.todayKey()

  readonly property var heatmapWeeks: {
    var _rev = historyRevision
    return Pomo.buildHeatmapWeeks(history, Pomo.parseDateKey(currentDayKey) || new Date(), 16)
  }

  readonly property var monthSummary: {
    var _rev = historyRevision
    var ensure = (selectedDayKey && selectedDayKey.indexOf(viewYear + "-" + (viewMonth + 1 < 10 ? "0" : "") + (viewMonth + 1)) === 0)
      ? selectedDayKey : ""
    return Pomo.monthDaysList(history, viewYear, viewMonth, ensure)
  }

  readonly property string monthLabel: {
    var d = new Date(viewYear, viewMonth, 1, 12, 0, 0, 0)
    return d.toLocaleDateString(labelLocale, "MMMM yyyy")
  }

  readonly property string barText: {
    if (!ready) return "󰔛"
    if (phase === "idle") return mode === "freedom" ? "󰛤" : "󰔛"
    if (phase === "ready") return icon + "  " + (pomo.readyNext === "break" ? strings.t("bar.readyBreak") : strings.t("bar.readyFocus"))
    return icon + "  " + clock
  }

  readonly property string tooltip: {
    if (!ready) return strings.t("app.name")
    if (phase === "idle") {
      return mode === "freedom"
        ? strings.t("bar.tooltip.idleFreedom")
        : strings.t("bar.tooltip.idle").arg(Pomo.formatPreset(cfg.focus))
    }
    if (phase === "ready") return strings.t("bar.tooltip.ready").arg(phaseLabel)
    var pausedStr = paused ? (" " + strings.t("bar.paused")) : ""
    if (isFreedom) return strings.t("bar.tooltip.freedom").arg(phaseLabel).arg(pausedStr).arg(clock)
    return strings.t("bar.tooltip.active")
      .arg(phaseLabel)
      .arg(pausedStr)
      .arg(clock)
      .arg(Commons.I18n.formatNumber(pomo.cyclesDone))
      .arg(Commons.I18n.formatNumber(cfg.longEvery))
  }

  // Focus Ring bindings per timer rail mode
  readonly property real timedRingProgress: (!isFreedom && active) ? progress : (phase === "ready" ? 1 : 0)
  readonly property string timedRingClock: {
    if (!isFreedom && active) return clock
    if (phase === "ready") return "--:--"
    return Pomo.formatClock(cfg.focus * 60000, false)
  }
  readonly property string timedRingSub: {
    if (!isFreedom && active) return phaseLabel
    if (phase === "ready") return phaseLabel
    return Pomo.formatPreset(cfg.focus)
  }

  readonly property real freeRingProgress: (isFreedom && active) ? 1 : 0
  readonly property string freeRingClock: (isFreedom && active) ? clock : "00:00"
  readonly property string freeRingSub: (isFreedom && active) ? phaseLabel : strings.t("rail.free")

  // Shell panel contract
  readonly property bool opened: popupOpen
  function open() {
    popupOpen = true
    if (ready) pomo.stopChime()
  }
  function close() { popupOpen = false }
  function togglePanel() {
    if (popupOpen) close()
    else open()
  }

  function writeSetting(name, value) {
    var entry = { id: root.moduleName }
    for (var key in root.settings) if (key !== "id") entry[key] = root.settings[key]
    entry[name] = value
    root.settings = entry
    if (root.ready && typeof root.pomo.applySetting === "function")
      root.pomo.applySetting(name, value)
    if (root.bar && root.bar.shell && typeof root.bar.shell.updateEntryInline === "function")
      root.bar.shell.updateEntryInline(root.moduleName, entry)
  }

  function stepMonth(delta) {
    var d = new Date(viewYear, viewMonth + delta, 1, 12, 0, 0, 0)
    viewYear = d.getFullYear()
    viewMonth = d.getMonth()
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  IpcHandler {
    target: "sphyr.pomodoro"
    function open(): void { root.open() }
    function close(): void { root.close() }
    function toggle(): void { root.togglePanel() }
    function show(): void { root.open() }
    function hide(): void { root.close() }
    function openStats(): void { root.activeMode = "stats"; root.open() }
    function openTasks(): void { root.activeMode = "tasks"; root.open() }
    function openMode(m: string): void {
      if (["timed", "free", "tasks", "stats"].indexOf(m) >= 0) root.activeMode = m
      root.open()
    }
  }

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.vertical ? root.icon : root.barText
    foreground: root.focusRunning ? root.accent : (root.bar ? root.bar.barForeground : Commons.Color.foreground)
    dimmed: root.paused
    useActiveColor: false
    tooltipText: root.tooltip
    horizontalMargin: 8.75
    verticalPadding: 8.75

    onPressed: function(b) {
      if (!root.ready) return
      if (b === Qt.RightButton) root.pomo.toggle()
      else if (b === Qt.MiddleButton) root.pomo.skip()
      else root.togglePanel()
    }
    onWheelMoved: function(delta) {
      if (!root.ready || !root.active || root.isFreedom) return
      root.pomo.extend(delta > 0 ? 1 : -1)
    }
  }

  Rectangle {
    visible: root.active && !root.vertical
    anchors.left: parent.left
    anchors.leftMargin: Style.space(6)
    anchors.bottom: parent.bottom
    anchors.bottomMargin: Style.space(3)
    height: Math.max(1, Style.space(2))
    width: Math.max(0, (parent.width - Style.space(12)) * root.progress)
    radius: height / 2
    color: root.isFocus ? root.accent : root.fg
    opacity: root.paused ? 0.35 : (root.isFreedom ? 0.65 : 0.85)
    Behavior on width { NumberAnimation { duration: Style.duration(260); easing.type: Easing.OutCubic } }
  }

  KeyboardPanel {
    id: popup
    anchorItem: root
    bar: root.bar
    owner: root
    open: root.popupOpen
    focusTarget: panelBody
    contentWidth: popup.fittedContentWidth(Style.space(520))
    contentHeight: popup.fittedContentHeight(panelBody.implicitHeight)

    Item {
      id: panelBody
      width: parent.width
      implicitHeight: Math.max(railBox.implicitHeight, stageCol.implicitHeight)
      Keys.onEscapePressed: root.close()

      // ---- Left Side Rail
      Rectangle {
        id: railBox
        anchors.left: parent.left
        anchors.top: parent.top
        width: Style.space(74)
        height: parent.implicitHeight
        implicitHeight: railCol.implicitHeight + railFootCol.implicitHeight + Style.space(24)
        radius: Style.cornerRadius
        color: Util.alpha(root.popFg, 0.04)
        border.width: 1
        border.color: Util.alpha(root.popFg, 0.10)

        Column {
          id: railCol
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.top: parent.top
          anchors.margins: Style.space(6)
          spacing: Style.space(6)

          Repeater {
            model: [
              { id: "timed", icon: "󰔛", label: strings.t("rail.timed"), live: root.active && !root.isFreedom },
              { id: "free",  icon: "󰛤", label: strings.t("rail.free"),  live: root.active && root.isFreedom },
              { id: "tasks", icon: "󰄲", label: strings.t("rail.tasks"), live: root.todayTaskSummary.pending > 0 },
              { id: "stats", icon: "󰈸", label: strings.t("rail.stats"), live: root.streakStats.studiedToday }
            ]

            delegate: Rectangle {
              required property var modelData
              readonly property bool selected: root.activeMode === modelData.id

              width: railCol.width
              height: Style.space(48)
              radius: Style.cornerRadius
              color: selected ? Util.alpha(root.accent, 0.22) : (railHover.hovered ? Util.alpha(root.popFg, 0.06) : "transparent")
              border.width: 1
              border.color: selected ? Util.alpha(root.accent, 0.72) : "transparent"

              Rectangle {
                visible: modelData.live
                width: Style.space(6)
                height: Style.space(6)
                radius: width / 2
                anchors.top: parent.top
                anchors.right: parent.right
                anchors.margins: Style.space(5)
                color: modelData.id === "stats" && root.streakStats.tier.color
                  ? root.streakStats.tier.color : root.accent
              }

              Column {
                anchors.centerIn: parent
                spacing: Style.space(2)
                Text {
                  textFormat: Text.PlainText
                  anchors.horizontalCenter: parent.horizontalCenter
                  text: modelData.icon
                  color: selected ? root.accent : root.popFg
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.title
                }
                Text {
                  textFormat: Text.PlainText
                  anchors.horizontalCenter: parent.horizontalCenter
                  text: modelData.label
                  color: selected ? root.popFg : Util.alpha(root.popFg, 0.72)
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                }
              }

              HoverHandler { id: railHover }
              TapHandler {
                onTapped: {
                  root.activeMode = modelData.id
                  if (modelData.id === "timed" && !root.active && root.ready && root.mode !== "timed") {
                    root.pomo.setMode("timed")
                  } else if (modelData.id === "free" && !root.active && root.ready && root.mode !== "freedom") {
                    root.pomo.setMode("freedom")
                  }
                }
              }
            }
          }
        }

        // Streak & Freeze summary at rail base
        Column {
          id: railFootCol
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.bottom: parent.bottom
          anchors.margins: Style.space(8)
          spacing: Style.space(2)

          Text {
            textFormat: Text.PlainText
            anchors.horizontalCenter: parent.horizontalCenter
            text: "󰈸 " + Commons.I18n.formatNumber(root.streakStats.currentStreak) + "d"
            color: root.streakStats.currentStreak > 0 && root.streakStats.tier.color
              ? root.streakStats.tier.color : Util.alpha(root.popFg, 0.45)
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            font.bold: root.streakStats.currentStreak > 0
          }
          Text {
            textFormat: Text.PlainText
            anchors.horizontalCenter: parent.horizontalCenter
            text: "󰜗 " + Commons.I18n.formatNumber(root.streakStats.freezes) + "/" + Commons.I18n.formatNumber(root.streakStats.maxFreezes)
            color: root.streakStats.freezes > 0 ? "#38BDF8" : Util.alpha(root.popFg, 0.42)
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
          }
        }
      }

      // ---- Main Stage
      Column {
        id: stageCol
        anchors.left: railBox.right
        anchors.leftMargin: Style.space(12)
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: Style.space(9)

        // 1. Stage Header
        Item {
          width: parent.width
          height: Math.max(stageTitle.implicitHeight, statusRow.implicitHeight)

          Text {
            id: stageTitle
            textFormat: Text.PlainText
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            text: {
              switch (root.activeMode) {
              case "free": return strings.t("stage.free")
              case "tasks": return strings.t("stage.tasks")
              case "stats": return strings.t("stage.stats")
              default: return strings.t("stage.timed")
              }
            }
            color: root.popFg
            font.family: root.fontFamily
            font.pixelSize: Style.font.subtitle
            font.bold: true
          }

          Row {
            id: statusRow
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(6)

            Button {
              visible: root.chimeActive
              iconText: "󰝟"
              text: strings.t("stage.silence")
              foreground: root.popFg
              accent: root.accent
              bordered: true
              fontSize: Style.font.caption
              iconSize: Style.font.caption
              horizontalPadding: Style.space(6)
              verticalPadding: Style.space(2)
              onClicked: if (root.ready) root.pomo.stopChime()
            }

            Rectangle {
              implicitWidth: statusPillLabel.implicitWidth + Style.space(14)
              implicitHeight: statusPillLabel.implicitHeight + Style.space(6)
              radius: height / 2
              color: Util.alpha(root.accent, 0.16)
              border.width: 1
              border.color: Util.alpha(root.accent, 0.58)

              Text {
                id: statusPillLabel
                textFormat: Text.PlainText
                anchors.centerIn: parent
                text: {
                  if (root.activeMode === "tasks") {
                    return tasksTab.formatDateHeader(tasksTab.selectedDateKey)
                  }
                  if (root.activeMode === "stats") {
                    var t = root.streakStats.tier.level >= 10
                      ? strings.t("stats.streakTier").arg(root.streakStats.tier.key)
                      : strings.t("stats.streakStarter")
                    return t + " · " + strings.t("stats.streakBest").arg(Commons.I18n.formatNumber(root.streakStats.bestStreak))
                  }
                  var dndStr = (root.dndApplied || root.cfg.dnd) ? strings.t("stage.dndOn") : strings.t("stage.dndOff")
                  if (root.activeMode === "timed" && root.cfg.longEvery > 0) {
                    var c = root.ready ? Math.min(root.cfg.longEvery, root.pomo.cyclesDone + (root.phase === "focus" ? 1 : 0)) : 0
                    return dndStr + " · " + strings.t("stage.timedCycle")
                      .arg(Commons.I18n.formatNumber(c))
                      .arg(Commons.I18n.formatNumber(root.cfg.longEvery))
                  }
                  return dndStr + " · " + root.phaseLabel
                }
                color: root.accent
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
              }
            }
          }
        }

        // 1b. Storage/save error banner (surfaces byte budget or verification failures)
        Rectangle {
          visible: root.saveError !== ""
          width: parent.width
          implicitHeight: errBannerRow.implicitHeight + Style.space(10)
          radius: Style.cornerRadius
          color: Util.alpha(Commons.Color.urgent, 0.14)
          border.width: 1
          border.color: Util.alpha(Commons.Color.urgent, 0.6)

          Item {
            id: errBannerRow
            anchors.fill: parent
            anchors.margins: Style.space(5)
            implicitHeight: Math.max(errBannerText.implicitHeight, errCloseBtn.implicitHeight)

            Text {
              id: errBannerText
              textFormat: Text.PlainText
              anchors.left: parent.left
              anchors.right: errCloseBtn.left
              anchors.rightMargin: Style.space(6)
              anchors.verticalCenter: parent.verticalCenter
              text: "󰀦  " + root.saveError
              color: Commons.Color.urgent
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              wrapMode: Text.WordWrap
            }

            Button {
              id: errCloseBtn
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              iconText: "󰅖"
              foreground: Commons.Color.urgent
              accent: Commons.Color.urgent
              bordered: false
              iconSize: Style.font.caption
              horizontalPadding: Style.space(4)
              verticalPadding: Style.space(2)
              onClicked: if (root.ready) root.pomo.clearSaveError()
            }
          }
        }

        // 2. TIMED MODE
        Column {
          visible: root.activeMode === "timed"
          width: parent.width
          spacing: Style.space(8)

          // Focus Ring Hero Card
          Rectangle {
            width: parent.width
            implicitHeight: timedHeroRow.implicitHeight + Style.space(20)
            radius: Style.cornerRadius
            color: Util.alpha(root.popFg, 0.04)
            border.width: 1
            border.color: Util.alpha(root.popFg, 0.10)

            Row {
              id: timedHeroRow
              anchors.fill: parent
              anchors.margins: Style.space(10)
              spacing: Style.space(14)

              Item {
                id: timedRingItem
                width: Style.space(114)
                height: Style.space(114)

                Shape {
                  anchors.fill: parent
                  preferredRendererType: Shape.CurveRenderer

                  ShapePath {
                    strokeColor: Util.alpha(root.popFg, 0.12)
                    strokeWidth: Style.space(7)
                    fillColor: "transparent"
                    capStyle: ShapePath.RoundCap
                    PathAngleArc {
                      centerX: timedRingItem.width / 2
                      centerY: timedRingItem.height / 2
                      radiusX: timedRingItem.width / 2 - Style.space(7)
                      radiusY: radiusX
                      startAngle: -90
                      sweepAngle: 360
                    }
                  }

                  ShapePath {
                    strokeColor: root.isBreak ? root.popFg : root.accent
                    strokeWidth: Style.space(7)
                    fillColor: "transparent"
                    capStyle: ShapePath.RoundCap
                    PathAngleArc {
                      centerX: timedRingItem.width / 2
                      centerY: timedRingItem.height / 2
                      radiusX: timedRingItem.width / 2 - Style.space(7)
                      radiusY: radiusX
                      startAngle: -90
                      sweepAngle: Math.max(0.01, 360 * root.timedRingProgress)
                      Behavior on sweepAngle {
                        NumberAnimation { duration: Style.duration(240); easing.type: Easing.OutCubic }
                      }
                    }
                  }
                }

                Column {
                  anchors.centerIn: parent
                  width: timedRingItem.width - Style.space(20)
                  spacing: Style.space(1)

                  Text {
                    textFormat: Text.PlainText
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                    text: root.timedRingClock
                    color: root.paused ? Util.alpha(root.popFg, 0.6) : root.popFg
                    font.family: root.fontFamily
                    font.pixelSize: root.timedRingClock.length > 5 ? Style.font.subtitle : Style.font.title
                    font.bold: true
                  }
                  Text {
                    textFormat: Text.PlainText
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                    text: root.timedRingSub
                    color: root.isBreak ? Util.alpha(root.popFg, 0.78) : root.accent
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.caption
                  }
                }
              }

              Column {
                width: timedHeroRow.width - timedRingItem.width - timedHeroRow.spacing
                anchors.verticalCenter: parent.verticalCenter
                spacing: Style.space(8)

                Row {
                  visible: root.ready && root.pomo.dots.length > 0
                  spacing: Style.space(5)
                  Repeater {
                    model: root.ready ? root.pomo.dots : []
                    Rectangle {
                      required property string modelData
                      width: Style.space(8)
                      height: width
                      radius: width / 2
                      color: modelData === "done" ? root.accent
                        : modelData === "current" ? Util.alpha(root.accent, 0.45)
                        : Util.alpha(root.popFg, 0.16)
                      border.width: modelData === "current" ? 1 : 0
                      border.color: root.accent
                    }
                  }
                }

                Text {
                  textFormat: Text.PlainText
                  width: parent.width
                  wrapMode: Text.WordWrap
                  text: {
                    if (!root.isFreedom && root.active) {
                      if (root.isFocus) {
                        var nextK = Pomo.nextBreakKind((root.ready ? root.pomo.cyclesDone : 0) + 1, root.cfg.longEvery)
                        var nextMins = nextK === "long" ? root.cfg.longBreak : root.cfg.shortBreak
                        return strings.t("stage.timedNextBreak")
                          .arg(Pomo.formatPreset(nextMins))
                          .arg(nextK === "long" ? strings.t("break.long").toLowerCase() : strings.t("break.short").toLowerCase())
                      }
                      return strings.t("stage.timedNextBreak")
                        .arg(Pomo.formatPreset(root.cfg.focus))
                        .arg(strings.t("phase.focus").toLowerCase())
                    }
                    return strings.t("stage.timedIdleSub")
                      .arg(Pomo.formatPreset(root.cfg.focus))
                      .arg(Pomo.formatPreset(root.cfg.shortBreak))
                      .arg(Pomo.formatPreset(root.cfg.longBreak))
                  }
                  color: Util.alpha(root.popFg, 0.78)
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.bodySmall
                }

                Row {
                  spacing: Style.space(5)

                  Button {
                    iconText: (!root.isFreedom && root.running) ? "󰏤" : "󰐊"
                    text: {
                      if (root.phase === "ready") return strings.t("transport.continue")
                      if (!root.isFreedom && root.active) {
                        return root.running ? strings.t("transport.pause") : strings.t("transport.resume")
                      }
                      return strings.t("transport.start")
                    }
                    foreground: root.popFg
                    accent: root.accent
                    bordered: true
                    selected: !root.isFreedom && root.running
                    fontSize: Style.font.caption
                    iconSize: Style.font.caption
                    horizontalPadding: Style.space(9)
                    verticalPadding: Style.space(5)
                    onClicked: {
                      if (!root.ready) return
                      if (root.phase === "idle" || root.isFreedom) root.pomo.startFocus(0)
                      else root.pomo.toggle()
                    }
                  }

                  Button {
                    text: strings.t("transport.plus5")
                    tooltipText: strings.t("transport.plus5.tooltip")
                    foreground: root.popFg
                    accent: root.accent
                    bordered: true
                    enabled: root.active && !root.isFreedom
                    opacity: enabled ? 1 : 0.4
                    fontSize: Style.font.caption
                    horizontalPadding: Style.space(7)
                    verticalPadding: Style.space(5)
                    onClicked: if (root.ready) root.pomo.extend(5)
                  }

                  Button {
                    iconText: "󰒭"
                    tooltipText: strings.t("transport.skip")
                    foreground: root.popFg
                    accent: root.accent
                    bordered: true
                    enabled: (!root.isFreedom && root.active) || root.phase === "ready"
                    opacity: enabled ? 1 : 0.4
                    iconSize: Style.font.caption
                    horizontalPadding: Style.space(7)
                    verticalPadding: Style.space(5)
                    onClicked: if (root.ready) root.pomo.skip()
                  }

                  Button {
                    visible: root.ready && root.isBreak && !root.isFreedom && root.pomo.overlayDismissed && root.cfg.overlay
                    iconText: "󰍹"
                    tooltipText: strings.t("toggle.overlay.tooltip")
                    foreground: root.popFg
                    accent: root.accent
                    bordered: true
                    iconSize: Style.font.caption
                    horizontalPadding: Style.space(7)
                    verticalPadding: Style.space(5)
                    onClicked: root.pomo.showOverlay()
                  }

                  Button {
                    iconText: "󰓛"
                    tooltipText: strings.t("transport.stop")
                    foreground: root.popFg
                    accent: root.accent
                    bordered: true
                    enabled: root.phase !== "idle" && !root.isFreedom
                    opacity: enabled ? 1 : 0.4
                    iconSize: Style.font.caption
                    horizontalPadding: Style.space(7)
                    verticalPadding: Style.space(5)
                    onClicked: if (root.ready) root.pomo.stop()
                  }
                }
              }
            }
          }

          // Study & Break Duration Card
          Rectangle {
            width: parent.width
            implicitHeight: durationCol.implicitHeight + Style.space(16)
            radius: Style.cornerRadius
            color: Util.alpha(root.popFg, 0.04)
            border.width: 1
            border.color: Util.alpha(root.popFg, 0.10)

            Column {
              id: durationCol
              anchors.fill: parent
              anchors.margins: Style.space(8)
              spacing: Style.space(7)

              Item {
                width: parent.width
                height: durTitle.implicitHeight

                Text {
                  id: durTitle
                  textFormat: Text.PlainText
                  anchors.left: parent.left
                  anchors.verticalCenter: parent.verticalCenter
                  text: strings.t("section.study").toUpperCase()
                  color: Util.alpha(root.popFg, 0.7)
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                }

                Text {
                  textFormat: Text.PlainText
                  anchors.right: parent.right
                  anchors.verticalCenter: parent.verticalCenter
                  text: Pomo.formatPreset(root.cfg.focus)
                  color: root.accent
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                  font.bold: true
                }
              }

              Row {
                width: parent.width
                spacing: Style.space(6)

                NumberField {
                  id: focusNumField
                  fieldWidth: Style.space(88)
                  foreground: root.popFg
                  accent: root.accent
                  fontFamily: root.fontFamily
                  fontSize: Style.font.bodySmall
                  from: 5
                  to: 720
                  stepSize: 5
                  value: root.cfg.focus
                  onModified: function(v) { root.writeSetting("focus", v) }
                }

                Row {
                  width: parent.width - focusNumField.width - Style.space(6)
                  anchors.verticalCenter: parent.verticalCenter
                  spacing: Style.space(4)

                  Repeater {
                    model: root.cfg.presets
                    Button {
                      required property var modelData
                      width: (parent.width - (root.cfg.presets.length - 1) * Style.space(4)) / Math.max(1, root.cfg.presets.length)
                      text: Pomo.formatPreset(modelData)
                      foreground: root.popFg
                      accent: root.accent
                      bordered: true
                      selected: Number(modelData) === Number(root.cfg.focus)
                      fontSize: Style.font.caption
                      horizontalPadding: Style.space(3)
                      verticalPadding: Style.space(5)
                      tooltipText: strings.t("preset.tooltip").arg(Pomo.formatPreset(modelData))
                      onClicked: if (root.ready) root.pomo.startFocus(Number(modelData))
                      onRightClicked: root.writeSetting("focus", Number(modelData))
                    }
                  }
                }
              }

              Row {
                width: parent.width
                spacing: Style.space(6)

                // Short break setter + quick start
                BorderSurface {
                  width: (parent.width - Style.space(6)) / 2
                  height: Style.space(30)
                  radius: Style.cornerRadius
                  color: "transparent"
                  borderSpec: Border.controlSpec("normal", root.popFg, root.accent)

                  Item {
                    anchors.fill: parent
                    anchors.leftMargin: Style.space(8)
                    anchors.rightMargin: Style.space(4)

                    Text {
                      textFormat: Text.PlainText
                      anchors.left: parent.left
                      anchors.right: shortControlsRow.left
                      anchors.rightMargin: Style.space(4)
                      anchors.verticalCenter: parent.verticalCenter
                      text: strings.t("break.short")
                      color: Util.alpha(root.popFg, 0.75)
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.caption
                      elide: Text.ElideRight
                    }
                    Row {
                      id: shortControlsRow
                      anchors.right: parent.right
                      anchors.verticalCenter: parent.verticalCenter
                      spacing: Style.space(3)

                      Button {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "-"
                        tooltipText: strings.t("break.shortAdjust.tooltip")
                        foreground: root.popFg
                        accent: root.accent
                        bordered: true
                        fontSize: Style.font.caption
                        horizontalPadding: Style.space(5)
                        verticalPadding: Style.space(2)
                        onClicked: root.writeSetting("shortBreak", Math.max(1, root.cfg.shortBreak - 1))
                      }
                      Text {
                        textFormat: Text.PlainText
                        anchors.verticalCenter: parent.verticalCenter
                        text: Pomo.formatPreset(root.cfg.shortBreak)
                        color: root.popFg
                        font.family: root.fontFamily
                        font.pixelSize: Style.font.caption
                        font.bold: true
                        width: Style.space(28)
                        horizontalAlignment: Text.AlignHCenter
                      }
                      Button {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "+"
                        tooltipText: strings.t("break.shortAdjust.tooltip")
                        foreground: root.popFg
                        accent: root.accent
                        bordered: true
                        fontSize: Style.font.caption
                        horizontalPadding: Style.space(5)
                        verticalPadding: Style.space(2)
                        onClicked: root.writeSetting("shortBreak", Math.min(180, root.cfg.shortBreak + 1))
                      }
                      Button {
                        anchors.verticalCenter: parent.verticalCenter
                        iconText: "󰐊"
                        tooltipText: strings.t("break.shortStart.tooltip").arg(Pomo.formatPreset(root.cfg.shortBreak))
                        foreground: root.popFg
                        accent: root.accent
                        bordered: true
                        selected: true
                        iconSize: Style.font.caption
                        horizontalPadding: Style.space(5)
                        verticalPadding: Style.space(2)
                        onClicked: if (root.ready) root.pomo.startBreak("short", 0)
                      }
                    }
                  }
                }

                // Long break setter + quick start
                BorderSurface {
                  width: (parent.width - Style.space(6)) / 2
                  height: Style.space(30)
                  radius: Style.cornerRadius
                  color: "transparent"
                  borderSpec: Border.controlSpec("normal", root.popFg, root.accent)

                  Item {
                    anchors.fill: parent
                    anchors.leftMargin: Style.space(8)
                    anchors.rightMargin: Style.space(4)

                    Text {
                      textFormat: Text.PlainText
                      anchors.left: parent.left
                      anchors.right: longControlsRow.left
                      anchors.rightMargin: Style.space(4)
                      anchors.verticalCenter: parent.verticalCenter
                      text: strings.t("break.long")
                      color: Util.alpha(root.popFg, 0.75)
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.caption
                      elide: Text.ElideRight
                    }
                    Row {
                      id: longControlsRow
                      anchors.right: parent.right
                      anchors.verticalCenter: parent.verticalCenter
                      spacing: Style.space(3)

                      Button {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "-"
                        tooltipText: strings.t("break.longAdjust.tooltip")
                        foreground: root.popFg
                        accent: root.accent
                        bordered: true
                        fontSize: Style.font.caption
                        horizontalPadding: Style.space(5)
                        verticalPadding: Style.space(2)
                        onClicked: root.writeSetting("longBreak", Math.max(5, root.cfg.longBreak - 5))
                      }
                      Text {
                        textFormat: Text.PlainText
                        anchors.verticalCenter: parent.verticalCenter
                        text: Pomo.formatPreset(root.cfg.longBreak)
                        color: root.popFg
                        font.family: root.fontFamily
                        font.pixelSize: Style.font.caption
                        font.bold: true
                        width: Style.space(28)
                        horizontalAlignment: Text.AlignHCenter
                      }
                      Button {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "+"
                        tooltipText: strings.t("break.longAdjust.tooltip")
                        foreground: root.popFg
                        accent: root.accent
                        bordered: true
                        fontSize: Style.font.caption
                        horizontalPadding: Style.space(5)
                        verticalPadding: Style.space(2)
                        onClicked: root.writeSetting("longBreak", Math.min(240, root.cfg.longBreak + 5))
                      }
                      Button {
                        anchors.verticalCenter: parent.verticalCenter
                        iconText: "󰐊"
                        tooltipText: strings.t("break.longStart.tooltip").arg(Pomo.formatPreset(root.cfg.longBreak))
                        foreground: root.popFg
                        accent: root.accent
                        bordered: true
                        selected: true
                        iconSize: Style.font.caption
                        horizontalPadding: Style.space(5)
                        verticalPadding: Style.space(2)
                        onClicked: if (root.ready) root.pomo.startBreak("long", 0)
                      }
                    }
                  }
                }
              }
            }
          }
        }

        // 3. FREEDOM MODE
        Column {
          visible: root.activeMode === "free"
          width: parent.width
          spacing: Style.space(8)

          // Focus Ring Hero Card
          Rectangle {
            width: parent.width
            implicitHeight: freeHeroRow.implicitHeight + Style.space(20)
            radius: Style.cornerRadius
            color: Util.alpha(root.popFg, 0.04)
            border.width: 1
            border.color: Util.alpha(root.popFg, 0.10)

            Row {
              id: freeHeroRow
              anchors.fill: parent
              anchors.margins: Style.space(10)
              spacing: Style.space(14)

              Item {
                id: freeRingItem
                width: Style.space(114)
                height: Style.space(114)

                Shape {
                  anchors.fill: parent
                  preferredRendererType: Shape.CurveRenderer

                  ShapePath {
                    strokeColor: Util.alpha(root.popFg, 0.12)
                    strokeWidth: Style.space(7)
                    fillColor: "transparent"
                    capStyle: ShapePath.RoundCap
                    PathAngleArc {
                      centerX: freeRingItem.width / 2
                      centerY: freeRingItem.height / 2
                      radiusX: freeRingItem.width / 2 - Style.space(7)
                      radiusY: radiusX
                      startAngle: -90
                      sweepAngle: 360
                    }
                  }

                  ShapePath {
                    strokeColor: root.phase === "freedom_break" ? root.popFg : root.accent
                    strokeWidth: Style.space(7)
                    fillColor: "transparent"
                    capStyle: ShapePath.RoundCap
                    PathAngleArc {
                      centerX: freeRingItem.width / 2
                      centerY: freeRingItem.height / 2
                      radiusX: freeRingItem.width / 2 - Style.space(7)
                      radiusY: radiusX
                      startAngle: -90
                      sweepAngle: Math.max(0.01, 360 * root.freeRingProgress)
                      Behavior on sweepAngle {
                        NumberAnimation { duration: Style.duration(240); easing.type: Easing.OutCubic }
                      }
                    }
                  }
                }

                Column {
                  anchors.centerIn: parent
                  width: freeRingItem.width - Style.space(20)
                  spacing: Style.space(1)

                  Text {
                    textFormat: Text.PlainText
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                    text: root.freeRingClock
                    color: (root.isFreedom && root.paused) ? Util.alpha(root.popFg, 0.6) : root.popFg
                    font.family: root.fontFamily
                    font.pixelSize: root.freeRingClock.length > 5 ? Style.font.subtitle : Style.font.title
                    font.bold: true
                  }
                  Text {
                    textFormat: Text.PlainText
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                    text: root.freeRingSub
                    color: root.phase === "freedom_break" ? Util.alpha(root.popFg, 0.78) : root.accent
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.caption
                  }
                }
              }

              Column {
                width: freeHeroRow.width - freeRingItem.width - freeHeroRow.spacing
                anchors.verticalCenter: parent.verticalCenter
                spacing: Style.space(8)

                Text {
                  textFormat: Text.PlainText
                  width: parent.width
                  wrapMode: Text.WordWrap
                  text: strings.t("stage.freeDesc")
                  color: Util.alpha(root.popFg, 0.78)
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.bodySmall
                }

                Row {
                  spacing: Style.space(5)

                  Button {
                    visible: root.phase !== "freedom_focus" && root.phase !== "freedom_break"
                    iconText: "󰐊"
                    text: strings.t("transport.start")
                    foreground: root.popFg
                    accent: root.accent
                    bordered: true
                    selected: true
                    fontSize: Style.font.caption
                    iconSize: Style.font.caption
                    horizontalPadding: Style.space(9)
                    verticalPadding: Style.space(5)
                    onClicked: if (root.ready) root.pomo.startFreedomFocus()
                  }

                  Button {
                    visible: root.phase === "freedom_focus" || (root.phase !== "freedom_break" && root.phase !== "freedom_focus")
                    iconText: "󰅶"
                    text: strings.t("transport.takeBreak")
                    tooltipText: strings.t("transport.takeBreak.tooltip")
                    foreground: root.popFg
                    accent: root.accent
                    bordered: true
                    selected: root.phase === "freedom_focus"
                    fontSize: Style.font.caption
                    iconSize: Style.font.caption
                    horizontalPadding: Style.space(9)
                    verticalPadding: Style.space(5)
                    onClicked: if (root.ready) root.pomo.startFreedomBreak()
                  }

                  Button {
                    visible: root.phase === "freedom_break"
                    iconText: "󰐊"
                    text: strings.t("transport.backToStudy")
                    tooltipText: strings.t("transport.backToStudy.tooltip")
                    foreground: root.popFg
                    accent: root.accent
                    bordered: true
                    selected: true
                    fontSize: Style.font.caption
                    iconSize: Style.font.caption
                    horizontalPadding: Style.space(9)
                    verticalPadding: Style.space(5)
                    onClicked: if (root.ready) root.pomo.backToFreedomStudy()
                  }

                  Button {
                    visible: root.isFreedom
                    iconText: root.running ? "󰏤" : "󰐊"
                    text: root.running ? strings.t("transport.pause") : strings.t("transport.resume")
                    foreground: root.popFg
                    accent: root.accent
                    bordered: true
                    fontSize: Style.font.caption
                    iconSize: Style.font.caption
                    horizontalPadding: Style.space(8)
                    verticalPadding: Style.space(5)
                    onClicked: if (root.ready) root.pomo.toggle()
                  }

                  Button {
                    visible: root.ready && root.isBreak && root.isFreedom && root.pomo.overlayDismissed && root.cfg.overlay
                    iconText: "󰍹"
                    tooltipText: strings.t("toggle.overlay.tooltip")
                    foreground: root.popFg
                    accent: root.accent
                    bordered: true
                    iconSize: Style.font.caption
                    horizontalPadding: Style.space(7)
                    verticalPadding: Style.space(5)
                    onClicked: root.pomo.showOverlay()
                  }

                  Button {
                    iconText: "󰓛"
                    tooltipText: strings.t("transport.stop")
                    foreground: root.popFg
                    accent: root.accent
                    bordered: true
                    enabled: root.isFreedom
                    opacity: enabled ? 1 : 0.4
                    iconSize: Style.font.caption
                    horizontalPadding: Style.space(7)
                    verticalPadding: Style.space(5)
                    onClicked: if (root.ready) root.pomo.stop()
                  }
                }
              }
            }
          }
        }

        // Shared Automation Card (Timed & Free modes)
        Rectangle {
          visible: root.activeMode === "timed" || root.activeMode === "free"
          width: parent.width
          implicitHeight: autoCol.implicitHeight + Style.space(16)
          radius: Style.cornerRadius
          color: Util.alpha(root.popFg, 0.04)
          border.width: 1
          border.color: Util.alpha(root.popFg, 0.10)

          Column {
            id: autoCol
            anchors.fill: parent
            anchors.margins: Style.space(8)
            spacing: Style.space(6)

            Text {
              textFormat: Text.PlainText
              text: strings.t("stage.automation").toUpperCase()
              color: Util.alpha(root.popFg, 0.7)
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
            }

            Row {
              id: togglesRow
              width: parent.width
              spacing: Style.space(5)
              readonly property int visibleCount: root.activeMode === "free" ? 3 : 4
              readonly property real pillWidth: (width - (visibleCount - 1) * spacing) / visibleCount

              Button {
                width: togglesRow.pillWidth
                iconText: "󰂛"
                text: strings.t("toggle.dnd")
                tooltipText: strings.t("toggle.dnd.tooltip")
                foreground: root.popFg
                accent: root.accent
                bordered: true
                selected: root.cfg.dnd
                opacity: root.cfg.dnd ? 1.0 : 0.55
                fontSize: Style.font.caption
                iconSize: Style.font.bodySmall
                horizontalPadding: Style.space(4)
                verticalPadding: Style.space(5)
                onClicked: root.writeSetting("dnd", !root.cfg.dnd)
              }
              Button {
                width: togglesRow.pillWidth
                iconText: "󰍹"
                text: strings.t("toggle.overlay")
                tooltipText: strings.t("toggle.overlay.tooltip")
                foreground: root.popFg
                accent: root.accent
                bordered: true
                selected: root.cfg.overlay
                opacity: root.cfg.overlay ? 1.0 : 0.55
                fontSize: Style.font.caption
                iconSize: Style.font.bodySmall
                horizontalPadding: Style.space(4)
                verticalPadding: Style.space(5)
                onClicked: root.writeSetting("overlay", !root.cfg.overlay)
              }
              Button {
                visible: root.activeMode !== "free"
                width: togglesRow.pillWidth
                iconText: "󰕾"
                text: strings.t("toggle.sound")
                tooltipText: strings.t("toggle.sound.tooltip")
                foreground: root.popFg
                accent: root.accent
                bordered: true
                selected: root.cfg.sound
                opacity: root.cfg.sound ? 1.0 : 0.55
                fontSize: Style.font.caption
                iconSize: Style.font.bodySmall
                horizontalPadding: Style.space(4)
                verticalPadding: Style.space(5)
                onClicked: root.writeSetting("sound", !root.cfg.sound)
              }
              Button {
                width: togglesRow.pillWidth
                iconText: "󰂚"
                text: strings.t("toggle.notify")
                tooltipText: strings.t("toggle.notify.tooltip")
                foreground: root.popFg
                accent: root.accent
                bordered: true
                selected: root.cfg.notify
                opacity: root.cfg.notify ? 1.0 : 0.55
                fontSize: Style.font.caption
                iconSize: Style.font.bodySmall
                horizontalPadding: Style.space(4)
                verticalPadding: Style.space(5)
                onClicked: root.writeSetting("notify", !root.cfg.notify)
              }
            }
          }
        }

        // 4. TASKS MODE
        TasksView {
          id: tasksTab
          visible: root.activeMode === "tasks"
          width: parent.width
          ready: root.ready
          pomo: root.pomo
          fg: root.popFg
          bg: root.popBg
          accent: root.accent
          fontFamily: root.fontFamily
          labelLocale: root.labelLocale
          strings: strings
          tasksMap: root.tasksMap
          tasksRevision: root.tasksRevision
          savedTags: root.savedTags
          currentDayKey: root.currentDayKey
        }

        // 5. STATS MODE
        StatsView {
          id: statsTab
          visible: root.activeMode === "stats"
          width: parent.width
          fg: root.popFg
          accent: root.accent
          fontFamily: root.fontFamily
          labelLocale: root.labelLocale
          strings: strings
          streakStats: root.streakStats
          heatmapWeeks: root.heatmapWeeks
          monthSummary: root.monthSummary
          monthLabel: root.monthLabel
          selectedDayKey: root.selectedDayKey
          tasksMap: root.tasksMap
          tasksRevision: root.tasksRevision
          onStepMonth: function(delta) { root.stepMonth(delta) }
          onSelectDay: function(year, month, dateKey) {
            root.viewYear = year
            root.viewMonth = month
            root.selectedDayKey = dateKey
          }
          onToggleDayExpand: function(dateKey) {
            root.selectedDayKey = (root.selectedDayKey === dateKey ? "" : dateKey)
          }
          onOpenTasksForDate: function(dateKey) {
            tasksTab.selectedDateKey = dateKey
            root.activeMode = "tasks"
          }
        }

        // 6. Always-Visible Background Activity Footer Strip
        Rectangle {
          width: parent.width
          implicitHeight: bgFooterRow.implicitHeight + Style.space(10)
          radius: Style.cornerRadius
          color: Util.alpha(root.popFg, 0.03)
          border.width: 1
          border.color: Util.alpha(root.popFg, 0.09)

          Item {
            id: bgFooterRow
            anchors.fill: parent
            anchors.margins: Style.space(5)
            implicitHeight: Math.max(footerLeftText.implicitHeight, footerRightText.implicitHeight)

            Text {
              id: footerLeftText
              textFormat: Text.PlainText
              anchors.left: parent.left
              anchors.right: footerRightText.left
              anchors.rightMargin: Style.space(8)
              anchors.verticalCenter: parent.verticalCenter
              text: {
                if (root.active && (root.activeMode === "tasks" || root.activeMode === "stats")) {
                  return root.isFreedom
                    ? strings.t("footer.runningElapsed").arg(root.phaseLabel).arg(root.clock)
                    : strings.t("footer.runningLeft").arg(root.phaseLabel).arg(root.clock)
                }
                return strings.t("footer.today")
                  .arg(Pomo.formatDuration(root.todayFocusSeconds))
                  .arg(Pomo.formatDuration(root.todayBreakSeconds))
              }
              color: (root.active && (root.activeMode === "tasks" || root.activeMode === "stats"))
                ? root.accent : Util.alpha(root.popFg, 0.65)
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              elide: Text.ElideRight
            }

            Text {
              id: footerRightText
              textFormat: Text.PlainText
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              text: {
                if (root.activeMode === "tasks") return strings.t("footer.statsLink")
                if (root.activeMode === "stats") return strings.t("footer.tasksLink")
                  .arg(Commons.I18n.formatNumber(root.todayTaskSummary.done))
                  .arg(Commons.I18n.formatNumber(root.todayTaskSummary.total))
                return strings.t("footer.tasksLink")
                  .arg(Commons.I18n.formatNumber(root.todayTaskSummary.done))
                  .arg(Commons.I18n.formatNumber(root.todayTaskSummary.total))
                  + " · 󰈸 " + Commons.I18n.formatNumber(root.streakStats.currentStreak) + "d"
              }
              color: root.accent
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
            }

            MouseArea {
              anchors.fill: parent
              cursorShape: Qt.PointingHandCursor
              onClicked: {
                if (root.active && (root.activeMode === "tasks" || root.activeMode === "stats")) {
                  root.activeMode = root.isFreedom ? "free" : "timed"
                } else if (root.activeMode === "tasks") {
                  root.activeMode = "stats"
                } else {
                  root.activeMode = "tasks"
                }
              }
            }
          }
        }
      }
    }
  }
}
