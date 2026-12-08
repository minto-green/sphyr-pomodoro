import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "PomoModel.js" as Pomo

// Engine for sphyr.pomodoro. One instance runs in the shell across monitors,
// persisting state & daily history to ~/.local/state/sphyr-pomo/state.json.
Item {
  id: root

  property var shell: null
  property var manifest: null
  property string omarchyPath: Quickshell.env("OMARCHY_PATH")

  readonly property string pluginId: "sphyr.pomodoro"
  readonly property string stateDir: Quickshell.env("HOME") + "/.local/state/sphyr-pomo"
  readonly property string statePath: stateDir + "/state.json"

  readonly property string sourceDir: manifest && manifest.__sourceDir
    ? String(manifest.__sourceDir).replace(/^file:\/\//, "").replace(/\/$/, "") : ""
  readonly property string stateReaderPath: sourceDir ? sourceDir + "/pomo-state-read" : ""

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  // Read inline config from shell.barConfig (exposed on PluginShellApi), merged
  // with any immediate in-memory overrides applied from BarWidget.
  readonly property var barLayoutConfig: shell && shell.barConfig ? ({ bar: shell.barConfig }) : null
  readonly property var entry: Pomo.findEntry(barLayoutConfig, pluginId)
  property var overrideEntry: ({})
  onEntryChanged: overrideEntry = ({})
  readonly property var config: {
    var base = Pomo.config(entry)
    if (overrideEntry) {
      for (var k in overrideEntry) base[k] = overrideEntry[k]
    }
    return base
  }
  onConfigChanged: {
    if (!config.sound && chimeActive) stopChime()
  }

  function applySetting(name, value) {
    var next = ({})
    for (var k in overrideEntry) next[k] = overrideEntry[k]
    next[name] = value
    overrideEntry = next
  }

  // ---- state
  property string mode: "timed"          // timed | freedom
  property string phase: "idle"          // idle | focus | short | long | ready | freedom_focus | freedom_break
  property string readyNext: "focus"     // focus | break
  property bool running: false
  property real endsAt: 0                // epoch ms for timed blocks
  property real remainingMs: 0
  property real plannedMs: 0
  property real startedAt: 0             // epoch ms baseline for Freedom count-up
  property real elapsedMs: 0
  property int cyclesDone: 0
  property bool dndBefore: false
  property bool dndApplied: false
  property bool overlayDismissed: false
  property int tipIndex: 0
  property bool hydrated: false
  property bool persistenceEnabled: false
  property string saveError: ""
  property string readBuffer: ""
  property string readErrorBuffer: ""
  property string writeErrorBuffer: ""
  property var history: ({})
  property int historyRevision: 0
  property var tasks: ({})
  property int tasksRevision: 0
  property var savedTags: null
  property string currentDayKey: Pomo.todayKey()
  property bool chimeActive: false
  property string chimePath: ""
  property int chimeRemaining: 0

  readonly property bool isFreedom: Pomo.isFreedom(phase)
  readonly property bool isFocus: Pomo.isFocus(phase)
  readonly property bool isBreak: Pomo.isBreak(phase)
  readonly property bool active: isFocus || isBreak
  readonly property bool paused: active && !running
  readonly property real progress: isFreedom
    ? (active ? 1 : 0)
    : (plannedMs > 0 ? Math.min(1, Math.max(0, 1 - remainingMs / plannedMs)) : 0)
  readonly property string clock: isFreedom
    ? Pomo.formatClock(elapsedMs, true)
    : Pomo.formatClock(remainingMs, false)
  readonly property string phaseLabel: {
    switch (phase) {
    case "focus": return strings.t("phase.focus")
    case "short": return strings.t("phase.short")
    case "long": return strings.t("phase.long")
    case "freedom_focus": return strings.t("phase.freedomFocus")
    case "freedom_break": return strings.t("phase.freedomBreak")
    case "ready": return readyNext === "break" ? strings.t("phase.readyBreak") : strings.t("phase.readyFocus")
    default: return mode === "freedom" ? strings.t("phase.idleFreedom") : strings.t("phase.idle")
    }
  }
  readonly property string icon: Pomo.phaseIcon(phase, running, mode)
  readonly property var dots: Pomo.sessionDots(cyclesDone, config.longEvery, phase, mode)
  readonly property string tip: Pomo.tipFor(tipIndex)

  readonly property var todayStats: {
    var _rev = historyRevision
    return Pomo.dayEntry(history, Pomo.todayKey())
  }
  readonly property int todayFocusSeconds: todayStats.f
  readonly property int todayBreakSeconds: todayStats.b
  readonly property int todayCount: todayStats.s
  readonly property var streakStats: {
    var _rev = historyRevision
    var _day = currentDayKey
    return Pomo.computeStreakStats(history, Pomo.parseDateKey(_day) || new Date())
  }
  readonly property var todayTaskSummary: {
    var _trev = tasksRevision
    var _day = currentDayKey
    return Pomo.dayTaskSummary(tasks, _day)
  }

  readonly property bool dndWanted: config.dnd && isFocus && running
  readonly property bool overlayVisible: hydrated && config.overlay && !overlayDismissed && (isBreak || phase === "ready")

  // ------------------------------------------------------------------ engine

  function now() { return Date.now() }

  function recordDaySeconds(dateKey, focusSec, breakSec, sessionsDelta) {
    if (focusSec <= 0 && breakSec <= 0 && sessionsDelta <= 0) return
    history = Pomo.addHistorySeconds(history, dateKey, focusSec, breakSec, sessionsDelta)
    ensureStreakReconciled()
    historyRevision += 1
  }

  function ensureStreakReconciled() {
    var today = Pomo.todayKey()
    var dayMoved = today !== currentDayKey
    if (dayMoved) currentDayKey = today
    var rec = Pomo.reconcileFreezes(history, Pomo.parseDateKey(today) || new Date())
    if (rec.changed) {
      history = rec.history
      historyRevision += 1
      return true
    }
    return false
  }

  function clearSaveError() {
    saveError = ""
  }

  function reportSaveError(msg) {
    var text = String(msg || "").replace(/\s+/g, " ").trim()
    if (!text) return
    saveError = text
    console.warn("sphyr.pomodoro: " + text)
  }

  function buildStateObject(overrideTasks, overrideTags) {
    var out = {
      version: 1,
      mode: mode,
      phase: phase,
      readyNext: readyNext,
      running: running,
      endsAt: endsAt,
      remainingMs: remainingMs,
      plannedMs: plannedMs,
      startedAt: startedAt,
      elapsedMs: elapsedMs,
      cyclesDone: cyclesDone,
      dndBefore: dndBefore,
      dndApplied: dndApplied,
      tipIndex: tipIndex,
      history: history,
      tasks: overrideTasks !== undefined ? overrideTasks : tasks
    }
    var tagsVal = overrideTags !== undefined ? overrideTags : savedTags
    if (Array.isArray(tagsVal)) out.tags = tagsVal
    return out
  }

  function commitTaskMutation(nextTasks, nextTags, allowShrinkBypass) {
    var check = Pomo.checkStateBudget(buildStateObject(nextTasks, nextTags))
    if (!check.ok && !allowShrinkBypass) {
      reportSaveError(strings.t("error.storageBudget"))
      return false
    }
    tasks = nextTasks
    if (nextTags !== undefined) savedTags = nextTags
    if (check.ok && persistenceEnabled) saveError = ""
    tasksRevision += 1
    persist()
    return true
  }

  function addTask(title, tag, dateKey) {
    var key = dateKey || Pomo.todayKey()
    var normTag = Pomo.normalizeTag(tag)
    var nextTags = savedTags
    if (normTag && Array.isArray(savedTags)) {
      nextTags = Pomo.addSavedTag(savedTags, tasks, normTag, new Date(), 30)
    }
    var nextTasks = Pomo.addTask(tasks, key, title, normTag, now())
    return commitTaskMutation(nextTasks, nextTags, false)
  }

  function addSavedTag(tag) {
    var nextTags = Pomo.addSavedTag(savedTags, tasks, tag, new Date(), 30)
    return commitTaskMutation(tasks, nextTags, false)
  }

  function removeSavedTag(tag) {
    var nextTags = Pomo.removeSavedTag(savedTags, tasks, tag, new Date(), 30)
    return commitTaskMutation(tasks, nextTags, true)
  }

  function toggleTask(dateKey, taskId) {
    var key = dateKey || Pomo.todayKey()
    var nextTasks = Pomo.toggleTask(tasks, key, taskId, now())
    return commitTaskMutation(nextTasks, savedTags, false)
  }

  function updateTaskTag(dateKey, taskId, tag) {
    var key = dateKey || Pomo.todayKey()
    var nextTasks = Pomo.updateTaskTag(tasks, key, taskId, tag)
    return commitTaskMutation(nextTasks, savedTags, false)
  }

  function deleteTask(dateKey, taskId) {
    var key = dateKey || Pomo.todayKey()
    var nextTasks = Pomo.deleteTask(tasks, key, taskId)
    return commitTaskMutation(nextTasks, savedTags, true)
  }

  function carryOverTasks(fromDateKey) {
    var today = Pomo.todayKey()
    var src = fromDateKey || Pomo.todayKey(Pomo.shiftDate(new Date(), -1))
    var nextTasks = Pomo.carryOverUnfinished(tasks, src, today, now())
    return commitTaskMutation(nextTasks, savedTags, false)
  }

  function commitActiveElapsed(completedBlock) {
    var today = Pomo.todayKey()
    if (phase === "focus") {
      var spentFocus = Math.max(0, plannedMs - remainingMs)
      if (spentFocus >= 1000 || completedBlock) {
        recordDaySeconds(today, Math.round(spentFocus / 1000), 0, completedBlock ? 1 : 0)
      }
    } else if (phase === "short" || phase === "long") {
      var spentBreak = Math.max(0, plannedMs - remainingMs)
      if (spentBreak >= 1000) {
        recordDaySeconds(today, 0, Math.round(spentBreak / 1000), 0)
      }
    } else if (phase === "freedom_focus") {
      var freeFocus = running ? Math.max(0, now() - startedAt) : elapsedMs
      if (freeFocus >= 1000) {
        recordDaySeconds(today, Math.round(freeFocus / 1000), 0, freeFocus >= 60000 ? 1 : 0)
      }
    } else if (phase === "freedom_break") {
      var freeBreak = running ? Math.max(0, now() - startedAt) : elapsedMs
      if (freeBreak >= 1000) {
        recordDaySeconds(today, 0, Math.round(freeBreak / 1000), 0)
      }
    }
  }

  function setMode(nextMode) {
    var m = nextMode === "freedom" ? "freedom" : "timed"
    if (mode === m) return
    stopChime()
    mode = m
    persist()
  }

  function tick() {
    if (!running) return
    if (isFreedom) {
      elapsedMs = Math.max(0, now() - startedAt)
      return
    }
    var left = endsAt - now()
    if (left <= 0) {
      remainingMs = 0
      complete()
      return
    }
    remainingMs = left
  }

  function beginTimed(nextPhase, minutes, keepChime) {
    if (!keepChime) stopChime()
    commitActiveElapsed(false)
    mode = "timed"
    phase = nextPhase
    plannedMs = Math.max(1, minutes) * 60000
    remainingMs = plannedMs
    endsAt = now() + plannedMs
    startedAt = 0
    elapsedMs = 0
    running = true
    overlayDismissed = false
    tipIndex += 1
    persist()
  }

  function startFocus(minutes, keepChime) {
    if (!keepChime) stopChime()
    var m = Number(minutes) > 0 ? Number(minutes) : config.focus
    beginTimed("focus", m, keepChime)
  }

  function startBreak(kind, minutes, keepChime) {
    if (!keepChime) stopChime()
    var k = kind === "long" || kind === "short" ? kind : Pomo.nextBreakKind(cyclesDone, config.longEvery)
    var m = Number(minutes) > 0 ? Number(minutes) : (k === "long" ? config.longBreak : config.shortBreak)
    beginTimed(k, m, keepChime)
  }

  function startFreedomFocus() {
    stopChime()
    commitActiveElapsed(false)
    mode = "freedom"
    phase = "freedom_focus"
    plannedMs = 0
    remainingMs = 0
    endsAt = 0
    elapsedMs = 0
    startedAt = now()
    running = true
    overlayDismissed = false
    tipIndex += 1
    persist()
  }

  function startFreedomBreak() {
    stopChime()
    commitActiveElapsed(false)
    mode = "freedom"
    phase = "freedom_break"
    plannedMs = 0
    remainingMs = 0
    endsAt = 0
    elapsedMs = 0
    startedAt = now()
    running = true
    overlayDismissed = false
    tipIndex += 1
    persist()
  }

  function backToFreedomStudy() {
    startFreedomFocus()
  }

  function enterReady(next) {
    phase = "ready"
    readyNext = next === "break" ? "break" : "focus"
    running = false
    remainingMs = 0
    plannedMs = 0
    endsAt = 0
    startedAt = 0
    elapsedMs = 0
    overlayDismissed = false
    persist()
  }

  function complete() {
    running = false
    if (phase === "focus") {
      commitActiveElapsed(true)
      cyclesDone += 1
      startChime(config.soundFocusEnd, config.autoStartBreak ? 6 : 10)
      var kind = Pomo.nextBreakKind(cyclesDone, config.longEvery)
      var mins = kind === "long" ? config.longBreak : config.shortBreak
      var durLabel = Pomo.formatPreset(mins)
      notify(
        strings.t("notify.focusDone.title"),
        (kind === "long" ? strings.t("notify.focusDone.long") : strings.t("notify.focusDone.short")).arg(durLabel),
        "󰅶"
      )
      if (config.autoStartBreak) startBreak(kind, 0, true)
      else enterReady("break")
    } else if (phase === "short" || phase === "long") {
      commitActiveElapsed(true)
      if (phase === "long") cyclesDone = 0
      startChime(config.soundBreakEnd, config.autoStartFocus ? 4 : 10)
      notify(
        strings.t("notify.breakDone.title"),
        strings.t("notify.breakDone.body").arg(Pomo.formatPreset(config.focus)),
        "󰧐"
      )
      if (config.autoStartFocus) startFocus(0, true)
      else enterReady("focus")
    } else {
      stop()
    }
  }

  function pause() {
    stopChime()
    if (!active || !running) return
    if (isFreedom) elapsedMs = Math.max(0, now() - startedAt)
    else remainingMs = Math.max(0, endsAt - now())
    running = false
    persist()
  }

  function resume() {
    stopChime()
    if (!active || running) return
    if (isFreedom) startedAt = now() - elapsedMs
    else endsAt = now() + remainingMs
    running = true
    persist()
  }

  function toggle() {
    if (phase === "idle") {
      if (mode === "freedom") startFreedomFocus()
      else startFocus(0)
    } else if (phase === "ready") {
      if (readyNext === "break") startBreak("", 0)
      else startFocus(0)
    } else if (running) {
      pause()
    } else {
      resume()
    }
  }

  function start() {
    if (active && running) return
    toggle()
  }

  function skip() {
    stopChime()
    if (phase === "focus") {
      running = false
      commitActiveElapsed(false)
      cyclesDone += 1
      var kind = Pomo.nextBreakKind(cyclesDone, config.longEvery)
      if (config.autoStartBreak) startBreak(kind, 0)
      else enterReady("break")
    } else if (phase === "short" || phase === "long") {
      if (phase === "long") cyclesDone = 0
      startFocus(0)
    } else if (phase === "freedom_focus") {
      startFreedomBreak()
    } else if (phase === "freedom_break") {
      backToFreedomStudy()
    } else if (phase === "ready") {
      toggle()
    }
  }

  function stop() {
    stopChime()
    commitActiveElapsed(false)
    phase = "idle"
    readyNext = "focus"
    running = false
    remainingMs = 0
    plannedMs = 0
    endsAt = 0
    startedAt = 0
    elapsedMs = 0
    cyclesDone = 0
    overlayDismissed = false
    persist()
  }

  function extend(minutes) {
    var ms = Number(minutes) * 60000
    if (!ms || !active || isFreedom) return
    if (running) {
      endsAt += ms
      remainingMs = Math.max(0, endsAt - now())
    } else {
      remainingMs = Math.max(0, remainingMs + ms)
    }
    plannedMs = Math.max(plannedMs + ms, remainingMs, 60000)
    if (running && remainingMs <= 0) {
      complete()
      return
    }
    persist()
  }

  function dismissOverlay() { stopChime(); overlayDismissed = true }
  function showOverlay() { overlayDismissed = false }

  // ------------------------------------------------------------------ DND & effects

  onDndWantedChanged: syncDnd()

  Process {
    id: dndQueryProcess
    command: ["omarchy-shell", "notifications", "isDnd"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        if (!root.dndWanted || root.dndApplied) return
        var prior = String(text || "").trim().toLowerCase() === "on"
        root.dndBefore = prior
        root.dndApplied = true
        if (!prior) {
          Quickshell.execDetached(["omarchy-shell", "notifications", "setDnd", "on"])
        }
        root.persist()
      }
    }
  }

  function syncDnd() {
    if (!hydrated) return
    if (dndWanted && !dndApplied) {
      if (!dndQueryProcess.running) dndQueryProcess.running = true
    } else if (!dndWanted && dndApplied) {
      Quickshell.execDetached(["omarchy-shell", "notifications", "setDnd", dndBefore ? "on" : "off"])
      dndApplied = false
      persist()
    }
  }

  Process {
    id: chimePlayer
    command: ["bash", "-c", 'command -v pw-play >/dev/null 2>&1 && exec pw-play --volume=0.9 "$1" || exec paplay "$1"', "_", root.chimePath]
    onExited: function() {
      if (root.chimeActive && root.chimeRemaining > 0 && root.config.sound && root.mode !== "freedom" && !root.isFreedom) {
        chimeGapTimer.restart()
      } else {
        root.chimeActive = false
        root.chimeRemaining = 0
      }
    }
  }

  Timer {
    id: chimeGapTimer
    interval: 500
    repeat: false
    onTriggered: {
      if (!root.chimeActive || root.chimeRemaining <= 0 || !root.config.sound || root.mode === "freedom" || root.isFreedom) {
        root.stopChime()
        return
      }
      if (!chimePlayer.running) {
        root.chimeRemaining -= 1
        chimePlayer.running = true
      }
    }
  }

  function startChime(path, repeats) {
    if (!config.sound || !path || mode === "freedom" || isFreedom) return
    stopChime()
    chimePath = path
    chimeRemaining = Math.max(0, (Number(repeats) || 8) - 1)
    chimeActive = true
    chimePlayer.running = true
  }

  function stopChime() {
    chimeActive = false
    chimeRemaining = 0
    chimeGapTimer.stop()
    if (chimePlayer.running) {
      chimePlayer.signal(15)
      chimePlayer.running = false
    }
  }

  function notify(title, body, glyph) {
    if (!config.notify) return
    Quickshell.execDetached([omarchyPath + "/bin/omarchy-notification-send", "--app-name", "sphyr-pomo", "-g", glyph, "-u", "normal", title, body])
  }

  // ------------------------------------------------------------------ persistence

  function statusJson() {
    return JSON.stringify({
      mode: mode,
      phase: phase,
      label: phaseLabel,
      readyNext: readyNext,
      running: running,
      paused: paused,
      clock: clock,
      remainingMs: Math.round(remainingMs),
      plannedMs: Math.round(plannedMs),
      elapsedMs: Math.round(elapsedMs),
      progress: Math.round(progress * 1000) / 1000,
      cyclesDone: cyclesDone,
      longEvery: config.longEvery,
      todayFocusSeconds: todayFocusSeconds,
      todayBreakSeconds: todayBreakSeconds,
      todayCount: todayCount,
      currentStreak: streakStats.currentStreak,
      bestStreak: streakStats.bestStreak,
      streakTier: streakStats.tier.key,
      streakFreezes: streakStats.freezes,
      todayTasksDone: todayTaskSummary.done,
      todayTasksTotal: todayTaskSummary.total,
      persistenceEnabled: persistenceEnabled,
      saveError: saveError,
      dnd: dndApplied,
      breakScreen: overlayVisible,
      config: config
    })
  }

  function enqueueWrite(payload) {
    if (!persistenceEnabled || !stateReaderPath) return
    if (stateWriter.running) {
      stateWriter.pendingPayload = payload
      return
    }
    stateWriter.payload = payload
    stateWriter.stdinEnabled = true
    stateWriter.running = true
  }

  function persist() {
    if (!hydrated || !persistenceEnabled) return
    var payload = JSON.stringify(buildStateObject(tasks, savedTags)) + "\n"
    if (Pomo.utf8ByteLength(payload) > Pomo.STATE_MAX_BYTES) {
      reportSaveError(strings.t("error.storageBudget"))
      return
    }
    enqueueWrite(payload)
  }

  function hydrate(raw, pathVerified) {
    if (hydrated) return
    var s = pathVerified ? Pomo.parseState(raw) : null
    hydrated = true
    persistenceEnabled = pathVerified === true
    if (!s) return

    mode = s.mode === "freedom" ? "freedom" : "timed"
    cyclesDone = Number(s.cyclesDone || 0)
    tipIndex = Number(s.tipIndex || 0)
    dndBefore = !!s.dndBefore
    dndApplied = !!s.dndApplied
    history = Pomo.cloneHistory(s.history)
    tasks = Pomo.cloneTasks(s.tasks)
    savedTags = Array.isArray(s.tags) ? Pomo.cloneTagList(s.tags) : null
    ensureStreakReconciled()
    historyRevision += 1
    tasksRevision += 1

    var p = String(s.phase || "idle")
    if (p === "focus" || p === "short" || p === "long") {
      plannedMs = Number(s.plannedMs || 0)
      if (s.running) {
        endsAt = Number(s.endsAt || 0)
        var left = endsAt - now()
        if (left < -config.staleAfter * 60000) {
          // Credit the completed timed block if it finished before a long suspend/reboot.
          if (plannedMs > 0) {
            recordDaySeconds(Pomo.todayKey(), p === "focus" ? Math.round(plannedMs / 1000) : 0, p !== "focus" ? Math.round(plannedMs / 1000) : 0, p === "focus" ? 1 : 0)
          }
          phase = "idle"
          cyclesDone = 0
        } else {
          phase = p
          remainingMs = Math.max(0, left)
          running = true
        }
      } else {
        phase = p
        remainingMs = Number(s.remainingMs || 0)
        running = false
      }
    } else if (p === "freedom_focus" || p === "freedom_break") {
      mode = "freedom"
      phase = p
      if (s.running) {
        startedAt = Number(s.startedAt || now())
        elapsedMs = Math.max(0, now() - startedAt)
        running = true
      } else {
        elapsedMs = Math.max(0, Number(s.elapsedMs || 0))
        running = false
      }
    } else if (p === "ready") {
      phase = "ready"
      readyNext = s.readyNext === "break" ? "break" : "focus"
    } else {
      phase = "idle"
    }
    syncDnd()
    persist()
  }

  Process {
    id: stateReader
    command: ["python3", root.stateReaderPath]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.readBuffer = text
    }
    stderr: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.readErrorBuffer = text
    }
    onExited: function(exitCode) {
      if (exitCode !== 0) {
        root.reportSaveError(root.readErrorBuffer || strings.t("error.readFailed"))
      }
      root.hydrate(exitCode === 0 ? root.readBuffer : "", exitCode === 0)
      root.readBuffer = ""
      root.readErrorBuffer = ""
    }
  }

  Process {
    id: stateWriter
    property string payload: ""
    property string pendingPayload: ""
    command: ["python3", root.stateReaderPath, "--write"]
    stderr: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.writeErrorBuffer = text
    }
    onStarted: {
      root.writeErrorBuffer = ""
      if (stdinEnabled) {
        write(payload)
        payload = ""
        stdinEnabled = false
      }
    }
    onExited: function(exitCode) {
      if (exitCode !== 0) {
        root.persistenceEnabled = false
        pendingPayload = ""
        root.reportSaveError(root.writeErrorBuffer || strings.t("error.writeFailed"))
        root.writeErrorBuffer = ""
        return
      }
      root.writeErrorBuffer = ""
      if (root.saveError !== "") root.saveError = ""
      if (pendingPayload !== "") {
        var next = pendingPayload
        pendingPayload = ""
        root.enqueueWrite(next)
      }
    }
  }

  Timer {
    id: hydrateFallback
    interval: 5000
    onTriggered: {
      if (!root.hydrated) {
        root.reportSaveError(strings.t("error.readFailed"))
        root.hydrate("", false)
      }
    }
  }

  Component.onCompleted: {
    hydrateFallback.start()
    Qt.callLater(function() {
      if (root.stateReaderPath) stateReader.running = true
      else {
        root.reportSaveError(strings.t("error.readFailed"))
        root.hydrate("", false)
      }
    })
  }

  Timer {
    interval: 500
    repeat: true
    running: root.running
    triggeredOnStart: true
    onTriggered: root.tick()
  }

  Timer {
    interval: 20000
    repeat: true
    running: root.overlayVisible
    onTriggered: root.tipIndex += 1
  }

  Timer {
    interval: 60000
    repeat: true
    running: root.hydrated
    onTriggered: {
      if (root.ensureStreakReconciled()) root.persist()
    }
  }

  IpcHandler {
    target: "sphyr-pomo"

    function status(): string { return root.statusJson() }
    function start(): string { root.start(); return root.statusJson() }
    function pause(): string { root.pause(); return root.statusJson() }
    function resume(): string { root.resume(); return root.statusJson() }
    function toggle(): string { root.toggle(); return root.statusJson() }
    function stop(): string { root.stop(); return root.statusJson() }
    function skip(): string { root.skip(); return root.statusJson() }
    function focus(minutes: string): string { root.startFocus(Number(minutes)); return root.statusJson() }
    function shortBreak(minutes: string): string { root.startBreak("short", Number(minutes)); return root.statusJson() }
    function longBreak(minutes: string): string { root.startBreak("long", Number(minutes)); return root.statusJson() }
    function freedom(): string { root.startFreedomFocus(); return root.statusJson() }
    function freedomBreak(): string { root.startFreedomBreak(); return root.statusJson() }
    function extend(minutes: string): string { root.extend(Number(minutes)); return root.statusJson() }
    function hideBreak(): string { root.dismissOverlay(); return root.statusJson() }
    function showBreak(): string { root.showOverlay(); return root.statusJson() }
    function stopChime(): string { root.stopChime(); return root.statusJson() }
    function addTask(title: string, tag: string): string { root.addTask(title, tag, ""); return root.statusJson() }
    function tasksList(dateKey: string): string { return JSON.stringify(Pomo.dayTaskSummary(root.tasks, dateKey || Pomo.todayKey())) }
  }

  // ------------------------------------------------------------------ break screen

  Variants {
    model: Quickshell.screens

    PanelWindow {
      id: win
      required property var modelData
      screen: modelData
      visible: root.overlayVisible
      anchors { top: true; bottom: true; left: true; right: true }
      color: "transparent"
      WlrLayershell.namespace: "sphyr-pomodoro"
      WlrLayershell.layer: WlrLayer.Overlay
      WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
      exclusionMode: ExclusionMode.Ignore

      readonly property color fg: Commons.Color.foreground
      readonly property color accent: Commons.Color.accent
      readonly property string fontFamily: Style.font.family
      readonly property int ringSize: Math.round(Math.min(win.width, win.height) * 0.36)
      readonly property int ringStroke: Math.max(4, Math.round(ringSize * 0.02))

      Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, root.config.overlayDim)
      }

      Item {
        id: keys
        anchors.fill: parent
        focus: true
        Keys.priority: Keys.BeforeItem
        Keys.onPressed: function(event) {
          if (event.key === Qt.Key_Escape) {
            root.dismissOverlay()
            event.accepted = true
          } else if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            if (root.phase === "ready") root.toggle()
            else if (root.phase === "freedom_break") root.backToFreedomStudy()
            else root.skip()
            event.accepted = true
          }
        }
      }

      Item {
        id: content
        anchors.fill: parent
        opacity: win.visible ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Style.duration(220); easing.type: Easing.OutCubic } }

        Column {
          anchors.centerIn: parent
          spacing: Math.round(win.ringSize * 0.09)

          Text {
            textFormat: Text.PlainText
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.phaseLabel.toUpperCase()
            color: win.accent
            font.family: win.fontFamily
            font.pixelSize: Math.round(win.ringSize * 0.075)
            font.letterSpacing: Math.round(win.ringSize * 0.02)
            font.bold: true
          }

          Item {
            width: win.ringSize
            height: win.ringSize
            anchors.horizontalCenter: parent.horizontalCenter

            Shape {
              anchors.fill: parent
              preferredRendererType: Shape.CurveRenderer

              ShapePath {
                strokeColor: Util.alpha(win.fg, 0.12)
                strokeWidth: win.ringStroke
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                PathAngleArc {
                  centerX: win.ringSize / 2; centerY: win.ringSize / 2
                  radiusX: win.ringSize / 2 - win.ringStroke; radiusY: radiusX
                  startAngle: -90; sweepAngle: 360
                }
              }

              ShapePath {
                strokeColor: win.accent
                strokeWidth: win.ringStroke
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                PathAngleArc {
                  centerX: win.ringSize / 2; centerY: win.ringSize / 2
                  radiusX: win.ringSize / 2 - win.ringStroke; radiusY: radiusX
                  startAngle: -90
                  sweepAngle: (root.phase === "ready" || root.phase === "freedom_break")
                    ? 360
                    : Math.max(0.01, 360 * (1 - root.progress))
                  Behavior on sweepAngle { NumberAnimation { duration: Style.duration(280); easing.type: Easing.OutCubic } }
                }
              }
            }

            Text {
              textFormat: Text.PlainText
              anchors.centerIn: parent
              text: root.phase === "ready" ? (root.readyNext === "break" ? "󰅶" : "󰧐") : root.clock
              color: root.paused ? Util.alpha(win.fg, 0.5) : win.fg
              font.family: win.fontFamily
              font.pixelSize: Math.round(win.ringSize * (root.phase === "ready" ? 0.34 : 0.23))
              font.bold: true
            }
          }

          Text {
            textFormat: Text.PlainText
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.min(win.width * 0.7, win.ringSize * 2.2)
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            text: root.phase === "ready"
              ? (root.readyNext === "break" ? strings.t("overlay.readyBreak") : strings.t("overlay.readyFocus"))
              : (root.paused ? strings.t("overlay.paused") : root.tip)
            color: Util.alpha(win.fg, 0.72)
            font.family: win.fontFamily
            font.pixelSize: Math.round(win.ringSize * 0.06)
          }

          Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: Style.space(10)

            Button {
              visible: root.phase === "ready"
              iconText: root.readyNext === "break" ? "󰅶" : "󰐊"
              text: root.readyNext === "break"
                ? strings.t("overlay.startBreak")
                : strings.t("overlay.startFocus").arg(Pomo.formatPreset(root.config.focus))
              foreground: win.fg
              accent: win.accent
              bordered: true
              selected: true
              fontSize: Style.font.title
              horizontalPadding: Style.space(16)
              verticalPadding: Style.space(9)
              onClicked: root.toggle()
            }
            Button {
              visible: root.phase === "freedom_break"
              iconText: "󰐊"
              text: strings.t("transport.backToStudy")
              foreground: win.fg
              accent: win.accent
              bordered: true
              selected: true
              fontSize: Style.font.title
              horizontalPadding: Style.space(16)
              verticalPadding: Style.space(9)
              onClicked: root.backToFreedomStudy()
            }
            Button {
              visible: root.isBreak
              iconText: root.running ? "󰏤" : "󰐊"
              text: root.running ? strings.t("transport.pause") : strings.t("transport.resume")
              foreground: win.fg
              accent: win.accent
              bordered: true
              fontSize: Style.font.title
              horizontalPadding: Style.space(16)
              verticalPadding: Style.space(9)
              onClicked: root.toggle()
            }
            Button {
              visible: root.phase === "short" || root.phase === "long"
              text: "+5m"
              foreground: win.fg
              accent: win.accent
              bordered: true
              fontSize: Style.font.title
              horizontalPadding: Style.space(16)
              verticalPadding: Style.space(9)
              onClicked: root.extend(5)
            }
            Button {
              visible: root.phase === "short" || root.phase === "long"
              iconText: "󰒭"
              text: strings.t("overlay.skipBreak")
              foreground: win.fg
              accent: win.accent
              bordered: true
              fontSize: Style.font.title
              horizontalPadding: Style.space(16)
              verticalPadding: Style.space(9)
              onClicked: root.skip()
            }
            Button {
              visible: root.chimeActive
              iconText: "󰝟"
              text: strings.t("overlay.silence")
              foreground: win.fg
              accent: win.accent
              bordered: true
              fontSize: Style.font.title
              horizontalPadding: Style.space(16)
              verticalPadding: Style.space(9)
              onClicked: root.stopChime()
            }
            Button {
              iconText: "󰓛"
              text: strings.t("overlay.stop")
              foreground: win.fg
              accent: win.accent
              bordered: true
              fontSize: Style.font.title
              horizontalPadding: Style.space(16)
              verticalPadding: Style.space(9)
              onClicked: root.stop()
            }
          }

          Text {
            textFormat: Text.PlainText
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.phase === "ready"
              ? strings.t("overlay.hint.ready")
              : root.phase === "freedom_break"
                ? strings.t("overlay.hint.freedom")
                : strings.t("overlay.hint.timed")
            color: Util.alpha(win.fg, 0.35)
            font.family: win.fontFamily
            font.pixelSize: Style.font.caption
          }
        }
      }
    }
  }
}
