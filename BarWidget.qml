import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "PomoModel.js" as Pomo

// Bar face of sphyr.pomodoro. The engine runs in Service.qml; this widget
// renders the bar pill, popup controls, compact utility toggles, and stats.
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

  readonly property color accent: Commons.Color.accent
  readonly property color fg: bar ? bar.foreground : Commons.Color.foreground
  readonly property string fontFamily: bar && bar.fontFamily ? bar.fontFamily : Style.font.family
  readonly property var labelLocale: Qt.locale(Commons.I18n.formatLocale)
  readonly property bool focusRunning: isFocus && running

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  property bool popupOpen: false
  property string activeTab: "timer" // timer | tasks | stats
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
    function openStats(): void { root.activeTab = "stats"; root.open() }
    function openTasks(): void { root.activeTab = "tasks"; root.open() }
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
    focusTarget: column
    contentWidth: popup.fittedContentWidth(Style.space(396))
    contentHeight: popup.fittedContentHeight(column.implicitHeight)

    Column {
      id: column
      width: parent.width
      spacing: Style.space(9)
      Keys.onEscapePressed: root.close()

      // ---- 0. Top Tab Switcher (Timer | Tasks | Stats)
      Row {
        id: tabsRow
        width: parent.width
        spacing: Style.space(5)
        readonly property real tabWidth: (width - spacing * 2) / 3

        Button {
          width: tabsRow.tabWidth
          iconText: "󰔛"
          text: strings.t("tabs.timer")
          foreground: root.fg
          accent: root.accent
          bordered: true
          selected: root.activeTab === "timer"
          opacity: selected ? 1.0 : 0.7
          fontSize: Style.font.bodySmall
          iconSize: Style.font.bodySmall
          horizontalPadding: Style.space(4)
          verticalPadding: Style.space(4)
          onClicked: root.activeTab = "timer"
        }
        Button {
          width: tabsRow.tabWidth
          iconText: "󰄲"
          text: root.todayTaskSummary.total > 0
            ? (strings.t("tabs.tasks") + " (" + root.todayTaskSummary.done + "/" + root.todayTaskSummary.total + ")")
            : strings.t("tabs.tasks")
          foreground: root.fg
          accent: root.accent
          bordered: true
          selected: root.activeTab === "tasks"
          opacity: selected ? 1.0 : 0.7
          fontSize: Style.font.bodySmall
          iconSize: Style.font.bodySmall
          horizontalPadding: Style.space(4)
          verticalPadding: Style.space(4)
          onClicked: root.activeTab = "tasks"
        }
        Button {
          width: tabsRow.tabWidth
          iconText: "󰈸"
          text: root.streakStats.currentStreak > 0
            ? (strings.t("tabs.stats") + " · " + root.streakStats.currentStreak + "d")
            : strings.t("tabs.stats")
          foreground: root.streakStats.currentStreak > 0 && root.streakStats.tier.color
            ? root.streakStats.tier.color : root.fg
          accent: root.streakStats.currentStreak > 0 && root.streakStats.tier.color
            ? root.streakStats.tier.color : root.accent
          bordered: true
          selected: root.activeTab === "stats"
          opacity: selected ? 1.0 : 0.7
          fontSize: Style.font.bodySmall
          iconSize: Style.font.bodySmall
          horizontalPadding: Style.space(4)
          verticalPadding: Style.space(4)
          onClicked: root.activeTab = "stats"
        }
      }

      PanelSeparator { width: parent.width; foreground: root.fg }

      // ---- TIMER TAB --------------------------------------------------------
      Column {
        visible: root.activeTab === "timer"
        width: parent.width
        spacing: Style.space(9)

      // ---- 1. Header + Timed/Freedom mode switcher
      Item {
        width: parent.width
        height: Math.max(headerLabel.implicitHeight, modeRow.implicitHeight)

        Text {
          id: headerLabel
          textFormat: Text.PlainText
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          text: root.phaseLabel.toUpperCase()
          color: root.isFocus ? root.accent : root.fg
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          font.bold: true
          font.letterSpacing: 1.5
        }

        Row {
          id: modeRow
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(4)

          Button {
            text: strings.t("mode.timed")
            tooltipText: strings.t("mode.timed.tooltip")
            foreground: root.fg
            accent: root.accent
            bordered: true
            selected: root.mode === "timed"
            fontSize: Style.font.caption
            horizontalPadding: Style.space(7)
            verticalPadding: Style.space(3)
            onClicked: if (root.ready) root.pomo.setMode("timed")
          }
          Button {
            iconText: "󰛤"
            text: strings.t("mode.freedom")
            tooltipText: strings.t("mode.freedom.tooltip")
            foreground: root.fg
            accent: root.accent
            bordered: true
            selected: root.mode === "freedom"
            fontSize: Style.font.caption
            iconSize: Style.font.caption
            horizontalPadding: Style.space(7)
            verticalPadding: Style.space(3)
            onClicked: if (root.ready) root.pomo.setMode("freedom")
          }
        }
      }

      // ---- 2. Hero clock & progress bar
      Text {
        textFormat: Text.PlainText
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        text: {
          if (root.phase === "idle") {
            return root.mode === "freedom" ? "00:00" : Pomo.formatClock(root.cfg.focus * 60000, false)
          }
          if (root.phase === "ready") return "--:--"
          return root.clock
        }
        color: root.paused ? Util.alpha(root.fg, 0.55) : root.fg
        font.family: root.fontFamily
        font.pixelSize: Math.round(Style.font.displayLarge * 1.6)
        font.bold: true
      }

      Rectangle {
        width: parent.width
        height: Math.max(2, Style.space(3))
        radius: height / 2
        color: Util.alpha(root.fg, 0.12)
        Rectangle {
          height: parent.height
          radius: parent.radius
          width: parent.width * (root.active ? root.progress : (root.phase === "ready" ? 1 : 0))
          color: root.isFocus ? root.accent : root.fg
          opacity: root.isFreedom ? 0.65 : 1.0
          Behavior on width { NumberAnimation { duration: Style.duration(260); easing.type: Easing.OutCubic } }
        }
      }

      // ---- 3. Context-aware transport controls
      Row {
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: Style.space(6)

        // Timed / Ready / Idle-Timed primary action
        Button {
          visible: root.phase !== "freedom_break" && !(root.phase === "idle" && root.mode === "freedom")
          iconText: root.running ? "󰏤" : "󰐊"
          text: root.phase === "idle" ? strings.t("transport.start")
              : root.phase === "ready" ? strings.t("transport.continue")
              : root.running ? strings.t("transport.pause")
              : strings.t("transport.resume")
          foreground: root.fg
          accent: root.accent
          bordered: true
          selected: root.running
          onClicked: if (root.ready) root.pomo.toggle()
        }

        // Freedom Idle actions
        Button {
          visible: root.phase === "idle" && root.mode === "freedom"
          iconText: "󰐊"
          text: strings.t("transport.start")
          foreground: root.fg
          accent: root.accent
          bordered: true
          selected: true
          onClicked: if (root.ready) root.pomo.startFreedomFocus()
        }
        Button {
          visible: root.phase === "idle" && root.mode === "freedom"
          iconText: "󰅶"
          text: strings.t("transport.takeBreak")
          tooltipText: strings.t("transport.takeBreak.tooltip")
          foreground: root.fg
          accent: root.accent
          bordered: true
          onClicked: if (root.ready) root.pomo.startFreedomBreak()
        }

        // Freedom Study -> Take Break
        Button {
          visible: root.phase === "freedom_focus"
          iconText: "󰅶"
          text: strings.t("transport.takeBreak")
          tooltipText: strings.t("transport.takeBreak.tooltip")
          foreground: root.fg
          accent: root.accent
          bordered: true
          selected: true
          onClicked: if (root.ready) root.pomo.startFreedomBreak()
        }

        // Freedom Break -> Back to Study + Pause
        Button {
          visible: root.phase === "freedom_break"
          iconText: "󰐊"
          text: strings.t("transport.backToStudy")
          tooltipText: strings.t("transport.backToStudy.tooltip")
          foreground: root.fg
          accent: root.accent
          bordered: true
          selected: true
          onClicked: if (root.ready) root.pomo.backToFreedomStudy()
        }
        Button {
          visible: root.phase === "freedom_break"
          iconText: root.running ? "󰏤" : "󰐊"
          text: root.running ? strings.t("transport.pause") : strings.t("transport.resume")
          foreground: root.fg
          accent: root.accent
          bordered: true
          onClicked: if (root.ready) root.pomo.toggle()
        }

        // Timed Skip & +5
        Button {
          visible: root.phase !== "freedom_focus" && root.phase !== "freedom_break" && !(root.phase === "idle" && root.mode === "freedom")
          iconText: "󰒭"
          tooltipText: strings.t("transport.skip")
          foreground: root.fg
          accent: root.accent
          bordered: true
          enabled: root.active || root.phase === "ready"
          opacity: enabled ? 1 : 0.4
          onClicked: if (root.ready) root.pomo.skip()
        }
        Button {
          visible: root.phase !== "freedom_focus" && root.phase !== "freedom_break" && !(root.phase === "idle" && root.mode === "freedom")
          text: strings.t("transport.plus5")
          tooltipText: strings.t("transport.plus5.tooltip")
          foreground: root.fg
          accent: root.accent
          bordered: true
          enabled: root.active && !root.isFreedom
          opacity: enabled ? 1 : 0.4
          onClicked: if (root.ready) root.pomo.extend(5)
        }

        // Re-show dismissed break screen button when hidden with Esc
        Button {
          visible: root.ready && root.isBreak && root.pomo.overlayDismissed && root.cfg.overlay
          iconText: "󰍹"
          tooltipText: strings.t("toggle.overlay.tooltip")
          foreground: root.fg
          accent: root.accent
          bordered: true
          onClicked: root.pomo.showOverlay()
        }

        // Stop
        Button {
          iconText: "󰓛"
          tooltipText: strings.t("transport.stop")
          foreground: root.fg
          accent: root.accent
          bordered: true
          enabled: root.phase !== "idle"
          opacity: enabled ? 1 : 0.4
          onClicked: if (root.ready) root.pomo.stop()
        }
      }

      PanelSeparator { width: parent.width; foreground: root.fg }

      // ---- 4. Study duration presets & stepper (15m - 12h)
      Item {
        width: parent.width
        height: Math.max(studyHeader.implicitHeight, focusStepperRow.implicitHeight)

        PanelSectionHeader {
          id: studyHeader
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          text: strings.t("section.study")
          foreground: root.fg
          fontFamily: root.fontFamily
        }

        Row {
          id: focusStepperRow
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(4)

          Button {
            text: "-"
            tooltipText: strings.t("stepper.focus.tooltip")
            foreground: root.fg
            accent: root.accent
            bordered: true
            fontSize: Style.font.caption
            horizontalPadding: Style.space(6)
            verticalPadding: Style.space(2)
            onClicked: root.writeSetting("focus", Math.max(5, root.cfg.focus - 5))
          }
          Text {
            textFormat: Text.PlainText
            anchors.verticalCenter: parent.verticalCenter
            text: Pomo.formatPreset(root.cfg.focus)
            color: root.accent
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            font.bold: true
            width: Style.space(34)
            horizontalAlignment: Text.AlignHCenter
          }
          Button {
            text: "+"
            tooltipText: strings.t("stepper.focus.tooltip")
            foreground: root.fg
            accent: root.accent
            bordered: true
            fontSize: Style.font.caption
            horizontalPadding: Style.space(6)
            verticalPadding: Style.space(2)
            onClicked: root.writeSetting("focus", Math.min(720, root.cfg.focus + 5))
          }
        }
      }

      Row {
        width: parent.width
        spacing: Style.space(5)
        Repeater {
          model: root.cfg.presets
          Button {
            required property var modelData
            width: (parent.width - (root.cfg.presets.length - 1) * Style.space(5)) / Math.max(1, root.cfg.presets.length)
            text: Pomo.formatPreset(modelData)
            foreground: root.fg
            accent: root.accent
            bordered: true
            selected: Number(modelData) === Number(root.cfg.focus)
            fontSize: Style.font.bodySmall
            horizontalPadding: Style.space(4)
            verticalPadding: Style.space(5)
            tooltipText: strings.t("preset.tooltip").arg(Pomo.formatPreset(modelData))
            onClicked: if (root.ready) root.pomo.startFocus(Number(modelData))
            onRightClicked: root.writeSetting("focus", Number(modelData))
          }
        }
      }

      // ---- Break duration setters & quick start
      PanelSectionHeader {
        text: strings.t("section.breaks")
        foreground: root.fg
        fontFamily: root.fontFamily
      }

      Row {
        width: parent.width
        spacing: Style.space(6)

        // Short break setter + start
        BorderSurface {
          width: (parent.width - Style.space(6)) / 2
          height: Style.space(32)
          radius: Style.cornerRadius
          color: "transparent"
          borderSpec: Border.controlSpec("normal", root.fg, root.accent)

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
              color: Util.alpha(root.fg, 0.75)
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
                foreground: root.fg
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
                color: root.fg
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                font.bold: true
                width: Style.space(30)
                horizontalAlignment: Text.AlignHCenter
              }
              Button {
                anchors.verticalCenter: parent.verticalCenter
                text: "+"
                tooltipText: strings.t("break.shortAdjust.tooltip")
                foreground: root.fg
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
                foreground: root.fg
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

        // Long break setter + start
        BorderSurface {
          width: (parent.width - Style.space(6)) / 2
          height: Style.space(32)
          radius: Style.cornerRadius
          color: "transparent"
          borderSpec: Border.controlSpec("normal", root.fg, root.accent)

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
              color: Util.alpha(root.fg, 0.75)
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
                foreground: root.fg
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
                color: root.fg
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                font.bold: true
                width: Style.space(30)
                horizontalAlignment: Text.AlignHCenter
              }
              Button {
                anchors.verticalCenter: parent.verticalCenter
                text: "+"
                tooltipText: strings.t("break.longAdjust.tooltip")
                foreground: root.fg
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
                foreground: root.fg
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

      PanelSeparator { width: parent.width; foreground: root.fg }

      // ---- 5. Compact utility toggles (Chime hidden in Freedom mode)
      Row {
        id: togglesRow
        width: parent.width
        spacing: Style.space(5)
        readonly property int visibleCount: root.freedomMode ? 3 : 4
        readonly property real pillWidth: (width - (visibleCount - 1) * spacing) / visibleCount

        Button {
          width: togglesRow.pillWidth
          iconText: "󰂛"
          text: strings.t("toggle.dnd")
          tooltipText: strings.t("toggle.dnd.tooltip")
          foreground: root.fg
          accent: root.accent
          bordered: true
          selected: root.cfg.dnd
          opacity: root.cfg.dnd ? 1.0 : 0.52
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
          foreground: root.fg
          accent: root.accent
          bordered: true
          selected: root.cfg.overlay
          opacity: root.cfg.overlay ? 1.0 : 0.52
          fontSize: Style.font.caption
          iconSize: Style.font.bodySmall
          horizontalPadding: Style.space(4)
          verticalPadding: Style.space(5)
          onClicked: root.writeSetting("overlay", !root.cfg.overlay)
        }
        Button {
          visible: !root.freedomMode
          width: togglesRow.pillWidth
          iconText: "󰕾"
          text: strings.t("toggle.sound")
          tooltipText: strings.t("toggle.sound.tooltip")
          foreground: root.fg
          accent: root.accent
          bordered: true
          selected: root.cfg.sound
          opacity: root.cfg.sound ? 1.0 : 0.52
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
          foreground: root.fg
          accent: root.accent
          bordered: true
          selected: root.cfg.notify
          opacity: root.cfg.notify ? 1.0 : 0.52
          fontSize: Style.font.caption
          iconSize: Style.font.bodySmall
          horizontalPadding: Style.space(4)
          verticalPadding: Style.space(5)
          onClicked: root.writeSetting("notify", !root.cfg.notify)
        }
      }

      PanelSeparator { width: parent.width; foreground: root.fg }

      // ---- 6. Compact summary footer (today's time, streak/freezes, quick jumps)
      Item {
        width: parent.width
        height: Math.max(todayText.implicitHeight, quickJumpRow.implicitHeight)

        Text {
          id: todayText
          textFormat: Text.PlainText
          anchors.left: parent.left
          anchors.right: quickJumpRow.left
          anchors.rightMargin: Style.space(8)
          anchors.verticalCenter: parent.verticalCenter
          text: strings.t("stats.today")
            .arg(Pomo.formatDuration(root.todayFocusSeconds))
            .arg(Pomo.formatDuration(root.todayBreakSeconds))
          color: Util.alpha(root.fg, 0.72)
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          elide: Text.ElideRight
        }

        Row {
          id: quickJumpRow
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(5)

          Button {
            visible: root.streakStats.freezes > 0
            iconText: "󰜗"
            text: String(root.streakStats.freezes)
            foreground: "#38BDF8"
            accent: "#38BDF8"
            bordered: true
            fontSize: Style.font.caption
            iconSize: Style.font.caption
            horizontalPadding: Style.space(6)
            verticalPadding: Style.space(2)
            onClicked: root.activeTab = "stats"
          }

          Button {
            text: strings.t("tabs.tasks") + " 󰅂"
            foreground: root.fg
            accent: root.accent
            bordered: true
            fontSize: Style.font.caption
            horizontalPadding: Style.space(6)
            verticalPadding: Style.space(2)
            onClicked: root.activeTab = "tasks"
          }
        }
      }
      } // end Timer tab

      // ---- TASKS TAB --------------------------------------------------------
      TasksView {
        id: tasksTab
        visible: root.activeTab === "tasks"
        width: parent.width
        ready: root.ready
        pomo: root.pomo
        fg: root.fg
        accent: root.accent
        fontFamily: root.fontFamily
        labelLocale: root.labelLocale
        strings: strings
        tasksMap: root.tasksMap
        tasksRevision: root.tasksRevision
        savedTags: root.savedTags
        currentDayKey: root.currentDayKey
      }

      // ---- STATS TAB --------------------------------------------------------
      StatsView {
        id: statsTab
        visible: root.activeTab === "stats"
        width: parent.width
        fg: root.fg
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
          root.activeTab = "tasks"
        }
      }
    }
  }
}
