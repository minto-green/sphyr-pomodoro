.pragma library

// Pure logic for sphyr.pomodoro. Zero Qt dependencies so it can be unit-tested
// directly under Node.js or qml.

var DEFAULTS = {
  focus: 25,             // minutes (1..720)
  shortBreak: 5,         // minutes (1..180)
  longBreak: 15,         // minutes (1..240)
  longEvery: 4,          // long break after every Nth timed focus block (0 disables)
  dnd: true,             // silence notifications while studying
  overlay: true,         // full-screen break screen
  overlayDim: 0.93,      // scrim alpha of the break screen
  sound: true,           // chime when a timed block ends
  notify: true,          // desktop notification when a timed block ends
  autoStartBreak: true,  // timed focus done -> break starts automatically
  autoStartFocus: false, // timed break done -> wait in "ready" for user
  presets: [25, 50, 90, 120, 180],
  soundFocusEnd: "/usr/share/sounds/freedesktop/stereo/alarm-clock-elapsed.oga",
  soundBreakEnd: "/usr/share/sounds/freedesktop/stereo/alarm-clock-elapsed.oga",
  staleAfter: 30         // minutes past end after which a restored timed block is dropped
}

var BREAK_TIPS = [
  "Stand up. Roll your shoulders.",
  "Look at something twenty metres away.",
  "Water. Then more water.",
  "Breathe out longer than you breathe in.",
  "Step away from the keyboard — it will wait.",
  "Stretch the hands that just did the work.",
  "Walk to a window.",
  "Unclench your jaw and drop your shoulders."
]

function findEntry(configObj, id) {
  if (!configObj) return null
  var layout = (configObj.bar && configObj.bar.layout) || configObj.layout
  if (layout) {
    for (var section in layout) {
      var list = layout[section]
      if (!Array.isArray(list)) continue
      for (var i = 0; i < list.length; i++) {
        if (list[i] && list[i].id === id) return list[i]
      }
    }
  }
  var plugins = configObj.plugins
  if (Array.isArray(plugins)) {
    for (var j = 0; j < plugins.length; j++) {
      if (plugins[j] && plugins[j].id === id) return plugins[j]
    }
  }
  return null
}

function num(value, fallback, min, max) {
  var n = Number(value)
  if (value === undefined || value === null || value === "" || isNaN(n)) n = fallback
  if (min !== undefined) n = Math.max(min, n)
  if (max !== undefined) n = Math.min(max, n)
  return n
}

function bool(value, fallback) {
  if (value === undefined || value === null) return fallback
  if (typeof value === "string") return value !== "false" && value !== "0" && value !== "off"
  return !!value
}

function config(entry) {
  var e = entry || {}
  var presets = Array.isArray(e.presets)
    ? e.presets.map(function(p) { return num(p, 0, 1, 720) }).filter(function(p) { return p > 0 })
    : []
  return {
    focus: num(e.focus, DEFAULTS.focus, 1, 720),
    shortBreak: num(e.shortBreak, DEFAULTS.shortBreak, 1, 180),
    longBreak: num(e.longBreak, DEFAULTS.longBreak, 1, 240),
    longEvery: num(e.longEvery, DEFAULTS.longEvery, 0, 12),
    dnd: bool(e.dnd, DEFAULTS.dnd),
    overlay: bool(e.overlay, DEFAULTS.overlay),
    overlayDim: num(e.overlayDim, DEFAULTS.overlayDim, 0.3, 1),
    sound: bool(e.sound, DEFAULTS.sound),
    notify: bool(e.notify, DEFAULTS.notify),
    autoStartBreak: bool(e.autoStartBreak, DEFAULTS.autoStartBreak),
    autoStartFocus: bool(e.autoStartFocus, DEFAULTS.autoStartFocus),
    presets: presets.length ? presets : DEFAULTS.presets.slice(),
    soundFocusEnd: e.soundFocusEnd ? String(e.soundFocusEnd) : DEFAULTS.soundFocusEnd,
    soundBreakEnd: e.soundBreakEnd ? String(e.soundBreakEnd) : DEFAULTS.soundBreakEnd,
    staleAfter: num(e.staleAfter, DEFAULTS.staleAfter, 1, 24 * 60)
  }
}

// Formats milliseconds as "MM:SS" below 60 min, or "H:MM:SS" at 60 min and above.
// Countdowns round up so 00:01 holds for a full second; Freedom count-ups floor.
function formatClock(ms, countUp) {
  var raw = Math.max(0, Number(ms) || 0) / 1000
  var total = countUp ? Math.floor(raw) : Math.ceil(raw)
  var h = Math.floor(total / 3600)
  var m = Math.floor((total % 3600) / 60)
  var s = total % 60
  if (h > 0) {
    return h + ":" + (m < 10 ? "0" : "") + m + ":" + (s < 10 ? "0" : "") + s
  }
  return (m < 10 ? "0" : "") + m + ":" + (s < 10 ? "0" : "") + s
}

function formatPreset(minutes) {
  var m = Math.round(Number(minutes) || 0)
  if (m >= 60 && m % 60 === 0) return (m / 60) + "h"
  return m + "m"
}

function formatDuration(seconds) {
  var sec = Math.max(0, Math.round(Number(seconds) || 0))
  if (sec === 0) return "0m"
  if (sec < 60) return sec + "s"
  var totalMin = Math.floor(sec / 60)
  var h = Math.floor(totalMin / 60)
  var m = totalMin % 60
  if (h === 0) return m + "m"
  return m > 0 ? (h + "h " + m + "m") : (h + "h")
}

function isFreedom(phase) {
  return phase === "freedom_focus" || phase === "freedom_break"
}

function isFocus(phase) {
  return phase === "focus" || phase === "freedom_focus"
}

function isBreak(phase) {
  return phase === "short" || phase === "long" || phase === "freedom_break"
}

function phaseLabel(phase, readyNext, mode) {
  switch (phase) {
  case "focus": return "Focus"
  case "short": return "Short break"
  case "long": return "Long break"
  case "freedom_focus": return "Freedom study"
  case "freedom_break": return "Freedom break"
  case "ready": return readyNext === "break" ? "Focus complete" : "Break over"
  default: return mode === "freedom" ? "Freedom study" : "Pomodoro"
  }
}

function phaseIcon(phase, running, mode) {
  switch (phase) {
  case "focus": return running ? "󰧐" : "󰏤"
  case "freedom_focus": return running ? "󰛤" : "󰏤"
  case "short":
  case "long":
  case "freedom_break": return running ? "󰅶" : "󰏤"
  case "ready": return "󰔛"
  default: return mode === "freedom" ? "󰛤" : "󰔛"
  }
}

function nextBreakKind(cyclesDone, longEvery) {
  return longEvery > 0 && cyclesDone > 0 && cyclesDone % longEvery === 0 ? "long" : "short"
}

function todayKey(date) {
  var d = date || new Date()
  var m = d.getMonth() + 1
  var day = d.getDate()
  return d.getFullYear() + "-" + (m < 10 ? "0" : "") + m + "-" + (day < 10 ? "0" : "") + day
}

function parseDateKey(key) {
  if (typeof key !== "string") return null
  var m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(key)
  if (!m) return null
  return new Date(Number(m[1]), Number(m[2]) - 1, Number(m[3]), 12, 0, 0, 0)
}

function tipFor(index) {
  var i = Math.abs(Math.round(index)) % BREAK_TIPS.length
  return BREAK_TIPS[i]
}

function parseState(raw) {
  if (!raw) return null
  try {
    var parsed = JSON.parse(raw)
    if (!parsed || typeof parsed !== "object") return null
    return parsed
  } catch (e) {
    return null
  }
}

function sessionDots(cyclesDone, longEvery, phase, mode) {
  if (!longEvery || mode === "freedom" || isFreedom(phase)) return []
  var dots = []
  for (var i = 0; i < longEvery; i++) {
    var dotState = "empty"
    if (i < cyclesDone) dotState = "done"
    else if (i === cyclesDone && phase === "focus") dotState = "current"
    dots.push(dotState)
  }
  return dots
}

function cloneHistory(history) {
  var out = {}
  if (!history || typeof history !== "object") return out
  for (var k in history) {
    if (!/^\d{4}-\d{2}-\d{2}$/.test(k)) continue
    var v = history[k]
    if (!v || typeof v !== "object") continue
    out[k] = {
      f: Math.max(0, Math.round(Number(v.f) || 0)),
      b: Math.max(0, Math.round(Number(v.b) || 0)),
      s: Math.max(0, Math.round(Number(v.s) || 0))
    }
  }
  return out
}

function addHistorySeconds(history, dateKey, focusSec, breakSec, sessionsDelta) {
  var next = cloneHistory(history)
  if (!/^\d{4}-\d{2}-\d{2}$/.test(String(dateKey || ""))) return next
  var cur = next[dateKey] || { f: 0, b: 0, s: 0 }
  cur.f = Math.max(0, cur.f + Math.max(0, Math.round(Number(focusSec) || 0)))
  cur.b = Math.max(0, cur.b + Math.max(0, Math.round(Number(breakSec) || 0)))
  cur.s = Math.max(0, cur.s + Math.max(0, Math.round(Number(sessionsDelta) || 0)))
  next[dateKey] = cur

  // Prune entries older than 730 days to keep state bounded.
  var keys = Object.keys(next).sort()
  if (keys.length > 730) {
    var drop = keys.length - 730
    for (var i = 0; i < drop; i++) delete next[keys[i]]
  }
  return next
}

function dayEntry(history, dateKey) {
  var v = history && dateKey ? history[dateKey] : null
  if (!v || typeof v !== "object") return { f: 0, b: 0, s: 0 }
  return {
    f: Math.max(0, Math.round(Number(v.f) || 0)),
    b: Math.max(0, Math.round(Number(v.b) || 0)),
    s: Math.max(0, Math.round(Number(v.s) || 0))
  }
}

// 5 heatmap levels based on study seconds:
// 0 = none, 1 = <1h, 2 = 1-2h, 3 = 2-4h, 4 = 4h+
function intensityLevel(focusSec) {
  var s = Math.max(0, Number(focusSec) || 0)
  if (s <= 0) return 0
  if (s < 3600) return 1
  if (s < 7200) return 2
  if (s < 14400) return 3
  return 4
}

// Builds a Monday-aligned 16-week (16 cols x 7 rows) contribution matrix ending
// on the week containing todayDate.
function buildHeatmapWeeks(history, todayDate, numWeeks) {
  var weeksCount = Math.max(1, Math.round(Number(numWeeks) || 16))
  var today = todayDate ? new Date(todayDate.getFullYear(), todayDate.getMonth(), todayDate.getDate(), 12, 0, 0, 0) : new Date()
  today.setHours(12, 0, 0, 0)
  var todayStr = todayKey(today)

  // JS getDay(): Sun=0, Mon=1..Sat=6 -> Mon-based index 0..6
  var mondayOffset = (today.getDay() + 6) % 7
  var thisMonday = new Date(today.getFullYear(), today.getMonth(), today.getDate() - mondayOffset, 12, 0, 0, 0)
  var startMonday = new Date(thisMonday.getFullYear(), thisMonday.getMonth(), thisMonday.getDate() - (weeksCount - 1) * 7, 12, 0, 0, 0)

  var weeks = []
  for (var w = 0; w < weeksCount; w++) {
    var col = []
    for (var d = 0; d < 7; d++) {
      var cellDate = new Date(startMonday.getFullYear(), startMonday.getMonth(), startMonday.getDate() + w * 7 + d, 12, 0, 0, 0)
      var key = todayKey(cellDate)
      var isFuture = cellDate.getTime() > today.getTime()
      var entry = isFuture ? { f: 0, b: 0, s: 0 } : dayEntry(history, key)
      col.push({
        dateKey: key,
        year: cellDate.getFullYear(),
        month: cellDate.getMonth(),
        day: cellDate.getDate(),
        focusSec: entry.f,
        breakSec: entry.b,
        sessions: entry.s,
        level: isFuture ? 0 : intensityLevel(entry.f),
        isFuture: isFuture,
        isToday: key === todayStr
      })
    }
    weeks.push(col)
  }
  return weeks
}

// Returns monthly totals and newest-first day entries for the selected (year, month).
function monthDaysList(history, year, month, ensureDateKey) {
  var daysInMonth = new Date(year, month + 1, 0).getDate()
  var totalFocusSec = 0
  var totalBreakSec = 0
  var totalSessions = 0
  var maxFocusSec = 0
  var days = []

  for (var d = daysInMonth; d >= 1; d--) {
    var dt = new Date(year, month, d, 12, 0, 0, 0)
    var key = todayKey(dt)
    var entry = dayEntry(history, key)
    totalFocusSec += entry.f
    totalBreakSec += entry.b
    totalSessions += entry.s
    if (entry.f > maxFocusSec) maxFocusSec = entry.f
    if (entry.f > 0 || entry.b > 0 || entry.s > 0 || key === ensureDateKey) {
      days.push({
        dateKey: key,
        year: year,
        month: month,
        day: d,
        focusSec: entry.f,
        breakSec: entry.b,
        sessions: entry.s
      })
    }
  }

  return {
    focusSec: totalFocusSec,
    breakSec: totalBreakSec,
    sessions: totalSessions,
    maxFocusSec: Math.max(1, maxFocusSec),
    days: days
  }
}
