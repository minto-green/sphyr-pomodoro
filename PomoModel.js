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
    var f = Math.max(0, Math.round(Number(v.f) || 0))
    var b = Math.max(0, Math.round(Number(v.b) || 0))
    var s = Math.max(0, Math.round(Number(v.s) || 0))
    var z = v.z === true
    if (f <= 0 && b <= 0 && s <= 0 && !z) continue
    var entry = { f: f, b: b, s: s }
    if (z) entry.z = true
    out[k] = entry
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
  if (cur.f >= STREAK_MIN_FOCUS_SEC && cur.z) delete cur.z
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
  if (!v || typeof v !== "object") return { f: 0, b: 0, s: 0, z: false }
  return {
    f: Math.max(0, Math.round(Number(v.f) || 0)),
    b: Math.max(0, Math.round(Number(v.b) || 0)),
    s: Math.max(0, Math.round(Number(v.s) || 0)),
    z: v.z === true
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
      var entry = isFuture ? { f: 0, b: 0, s: 0, z: false } : dayEntry(history, key)
      col.push({
        dateKey: key,
        year: cellDate.getFullYear(),
        month: cellDate.getMonth(),
        day: cellDate.getDate(),
        focusSec: entry.f,
        breakSec: entry.b,
        sessions: entry.s,
        frozen: !isFuture && entry.z && entry.f < STREAK_MIN_FOCUS_SEC,
        level: isFuture ? 0 : intensityLevel(entry.f),
        isFuture: isFuture,
        isToday: key === todayStr
      })
    }
    weeks.push(col)
  }
  return weeks
}

// ---- Streaks, earned freezes (1 per 3 study days, cap 3), & tier milestones

var STREAK_MIN_FOCUS_SEC = 60
var FREEZE_EARN_EVERY = 3
var FREEZE_MAX = 3
var STREAK_TIERS = [
  { min: 300, key: "300", color: "#FACC15" },
  { min: 150, key: "150", color: "#38BDF8" },
  { min: 100, key: "100", color: "#A855F7" },
  { min: 50,  key: "50",  color: "#EC4899" },
  { min: 30,  key: "30",  color: "#EF4444" },
  { min: 10,  key: "10",  color: "#F97316" }
]

function normalizeNoonDate(date) {
  var d = date ? new Date(date.getFullYear(), date.getMonth(), date.getDate(), 12, 0, 0, 0) : new Date()
  d.setHours(12, 0, 0, 0)
  return d
}

function shiftDate(date, deltaDays) {
  var d = normalizeNoonDate(date)
  return new Date(d.getFullYear(), d.getMonth(), d.getDate() + deltaDays, 12, 0, 0, 0)
}

function streakTier(days) {
  var n = Math.max(0, Math.round(Number(days) || 0))
  for (var i = 0; i < STREAK_TIERS.length; i++) {
    var t = STREAK_TIERS[i]
    if (n >= t.min) {
      var nextTarget = i > 0 ? STREAK_TIERS[i - 1].min : 0
      var span = nextTarget > 0 ? (nextTarget - t.min) : 1
      return {
        level: t.min,
        key: t.key,
        color: t.color,
        active: true,
        nextTarget: nextTarget,
        remaining: nextTarget > 0 ? Math.max(0, nextTarget - n) : 0,
        progress: nextTarget > 0 ? Math.min(1, Math.max(0, (n - t.min) / span)) : 1
      }
    }
  }
  return {
    level: n > 0 ? 1 : 0,
    key: n > 0 ? "1" : "0",
    color: n > 0 ? "#F59E0B" : "",
    active: n > 0,
    nextTarget: 10,
    remaining: Math.max(0, 10 - n),
    progress: n > 0 ? Math.min(1, n / 10) : 0
  }
}

// Chronologically evaluates `history` up through yesterday, spending earned
// freezes automatically on missed days and marking them with `z: true`.
function reconcileFreezes(history, todayDate) {
  var next = cloneHistory(history)
  var today = normalizeNoonDate(todayDate)
  var todayStr = todayKey(today)
  var yesterday = shiftDate(today, -1)

  var keys = Object.keys(next).sort()
  var firstStudyKey = ""
  for (var i = 0; i < keys.length; i++) {
    if (keys[i] < todayStr && next[keys[i]].f >= STREAK_MIN_FOCUS_SEC) {
      firstStudyKey = keys[i]
      break
    }
  }

  var streak = 0
  var best = 0
  var freezes = 0
  var earnCounter = 0
  var changed = false

  if (firstStudyKey) {
    var cur = parseDateKey(firstStudyKey)
    while (cur && cur.getTime() <= yesterday.getTime()) {
      var k = todayKey(cur)
      var entry = next[k]
      var studied = !!(entry && entry.f >= STREAK_MIN_FOCUS_SEC)
      if (studied) {
        streak += 1
        earnCounter += 1
        if (earnCounter >= FREEZE_EARN_EVERY) {
          if (freezes < FREEZE_MAX) freezes += 1
          earnCounter = 0
        }
        if (streak > best) best = streak
        if (entry.z) {
          delete entry.z
          changed = true
        }
      } else if (streak > 0) {
        if (entry && entry.z) {
          if (freezes > 0) freezes -= 1
        } else if (freezes > 0) {
          freezes -= 1
          next[k] = entry ? { f: entry.f, b: entry.b, s: entry.s, z: true } : { f: 0, b: 0, s: 0, z: true }
          changed = true
        } else {
          streak = 0
          earnCounter = 0
        }
      } else if (entry && entry.z) {
        delete entry.z
        if (entry.f === 0 && entry.b === 0 && entry.s === 0) delete next[k]
        changed = true
      }
      cur = shiftDate(cur, 1)
    }
  }

  // Prune if freezes added past 730 days
  var finalKeys = Object.keys(next).sort()
  if (finalKeys.length > 730) {
    var drop = finalKeys.length - 730
    for (var j = 0; j < drop; j++) delete next[finalKeys[j]]
  }

  return {
    history: next,
    changed: changed,
    streakThroughYesterday: streak,
    bestBeforeToday: best,
    freezesBeforeToday: freezes,
    earnBeforeToday: earnCounter,
    firstStudyKey: firstStudyKey
  }
}

function computeStreakStats(history, todayDate) {
  var today = normalizeNoonDate(todayDate)
  var todayStr = todayKey(today)
  var rec = reconcileFreezes(history, today)
  var hist = rec.history
  var todayItem = dayEntry(hist, todayStr)
  var studiedToday = todayItem.f >= STREAK_MIN_FOCUS_SEC

  var currentStreak = studiedToday ? (rec.streakThroughYesterday + 1) : rec.streakThroughYesterday
  var bestStreak = Math.max(rec.bestBeforeToday, currentStreak)
  var freezes = rec.freezesBeforeToday
  var freezeProgress = rec.earnBeforeToday
  if (studiedToday) {
    freezeProgress += 1
    if (freezeProgress >= FREEZE_EARN_EVERY) {
      if (freezes < FREEZE_MAX) freezes += 1
      freezeProgress = 0
    }
  }

  var mondayOffset = (today.getDay() + 6) % 7
  var thisMonday = shiftDate(today, -mondayOffset)
  var firstActiveKey = rec.firstStudyKey || (studiedToday ? todayStr : "")
  var weekDays = []
  var weekFocusSec = 0
  var weekStudyDays = 0

  for (var d = 0; d < 7; d++) {
    var cellDate = shiftDate(thisMonday, d)
    var key = todayKey(cellDate)
    var isFuture = cellDate.getTime() > today.getTime()
    var isToday = key === todayStr
    var e = isFuture ? { f: 0, b: 0, s: 0, z: false } : dayEntry(hist, key)
    var status = "empty"
    if (isFuture) {
      status = "future"
    } else if (e.f >= STREAK_MIN_FOCUS_SEC) {
      status = "studied"
      weekStudyDays += 1
    } else if (e.z) {
      status = "frozen"
    } else if (isToday) {
      status = "today"
    } else if (firstActiveKey && key >= firstActiveKey) {
      status = "missed"
    }
    if (!isFuture) weekFocusSec += e.f
    weekDays.push({
      dateKey: key,
      day: cellDate.getDate(),
      month: cellDate.getMonth(),
      year: cellDate.getFullYear(),
      weekdayIndex: d,
      focusSec: e.f,
      status: status,
      isToday: isToday,
      isFuture: isFuture
    })
  }

  return {
    currentStreak: currentStreak,
    bestStreak: bestStreak,
    studiedToday: studiedToday,
    freezes: freezes,
    maxFreezes: FREEZE_MAX,
    freezeProgress: freezeProgress,
    freezeEarnEvery: FREEZE_EARN_EVERY,
    daysToNextFreeze: FREEZE_EARN_EVERY - freezeProgress,
    tier: streakTier(currentStreak),
    weekDays: weekDays,
    weekFocusSec: weekFocusSec,
    weekStudyDays: weekStudyDays
  }
}

// ---- Daily Taskpad, Tags & 30-Day Pie Chart

var STATE_MAX_BYTES = 256 * 1024
var STATE_EDIT_BUDGET = 248 * 1024
var TASKS_MAX_BYTES = 200 * 1024

function utf8ByteLength(str) {
  var s = String(str || "")
  var bytes = 0
  for (var i = 0; i < s.length; i++) {
    var code = s.charCodeAt(i)
    if (code < 0x80) bytes += 1
    else if (code < 0x800) bytes += 2
    else if (code >= 0xD800 && code <= 0xDBFF && i + 1 < s.length) {
      var next = s.charCodeAt(i + 1)
      if (next >= 0xDC00 && next <= 0xDFFF) {
        bytes += 4
        i += 1
        continue
      }
      bytes += 3
    } else bytes += 3
  }
  return bytes
}

function checkStateBudget(stateObj) {
  var obj = stateObj && typeof stateObj === "object" ? stateObj : {}
  var taskBytes = utf8ByteLength(JSON.stringify(obj.tasks || {}))
  var totalBytes = utf8ByteLength(JSON.stringify(obj) + "\n")
  var reason = ""
  if (taskBytes > TASKS_MAX_BYTES) reason = "tasks"
  else if (totalBytes > STATE_EDIT_BUDGET) reason = "total"
  return {
    ok: reason === "",
    taskBytes: taskBytes,
    totalBytes: totalBytes,
    reason: reason
  }
}

var DEFAULT_TAGS = ["Study", "Code", "Work", "Reading", "Writing", "Admin"]
var TAG_COLORS = ["#60A5FA", "#34D399", "#F59E0B", "#F472B6", "#A78BFA", "#FB7185", "#2DD4BF", "#FBBF24"]

function normalizeTaskTitle(title) {
  return String(title || "").replace(/\s+/g, " ").trim().slice(0, 140)
}

function normalizeTag(tag) {
  return String(tag || "").replace(/\s+/g, " ").trim().slice(0, 32)
}

function tagColor(tag) {
  var norm = normalizeTag(tag)
  if (!norm) return TAG_COLORS[0]
  var lower = norm.toLowerCase()
  for (var i = 0; i < DEFAULT_TAGS.length; i++) {
    if (DEFAULT_TAGS[i].toLowerCase() === lower) return TAG_COLORS[i % TAG_COLORS.length]
  }
  var hash = 0
  for (var j = 0; j < lower.length; j++) {
    hash = ((hash << 5) - hash + lower.charCodeAt(j)) | 0
  }
  return TAG_COLORS[Math.abs(hash) % TAG_COLORS.length]
}

function cloneTagList(list) {
  if (!Array.isArray(list)) return null
  var out = []
  var seen = {}
  for (var i = 0; i < list.length && out.length < 32; i++) {
    var norm = normalizeTag(list[i])
    if (!norm) continue
    var low = norm.toLowerCase()
    if (seen[low]) continue
    seen[low] = true
    out.push(norm)
  }
  return out
}

function addSavedTag(savedTags, tasksMap, tag, todayDate, daysWindow) {
  var norm = normalizeTag(tag)
  var base = Array.isArray(savedTags) ? cloneTagList(savedTags) : recentTaskTags(tasksMap, todayDate, daysWindow)
  if (!norm) return base
  var low = norm.toLowerCase()
  for (var i = 0; i < base.length; i++) {
    if (base[i].toLowerCase() === low) return base
  }
  if (base.length < 32) base.push(norm)
  return base
}

function removeSavedTag(savedTags, tasksMap, tag, todayDate, daysWindow) {
  var norm = normalizeTag(tag)
  var base = Array.isArray(savedTags) ? cloneTagList(savedTags) : recentTaskTags(tasksMap, todayDate, daysWindow)
  if (!norm) return base
  var low = norm.toLowerCase()
  var next = []
  for (var i = 0; i < base.length; i++) {
    if (base[i].toLowerCase() !== low) next.push(base[i])
  }
  return next
}

function cloneTasks(tasksMap) {
  var out = {}
  if (!tasksMap || typeof tasksMap !== "object") return out
  var keys = Object.keys(tasksMap).sort()
  if (keys.length > 365) keys = keys.slice(keys.length - 365)
  for (var i = 0; i < keys.length; i++) {
    var k = keys[i]
    if (!/^\d{4}-\d{2}-\d{2}$/.test(k)) continue
    var list = tasksMap[k]
    if (!Array.isArray(list)) continue
    var cleanList = []
    for (var j = 0; j < list.length && cleanList.length < 100; j++) {
      var item = list[j]
      if (!item || typeof item !== "object") continue
      var id = String(item.id || "")
      if (!/^[A-Za-z0-9_-]{1,32}$/.test(id)) continue
      var title = normalizeTaskTitle(item.title)
      if (!title) continue
      var done = item.done === true
      cleanList.push({
        id: id,
        title: title,
        tag: normalizeTag(item.tag),
        done: done,
        createdAt: Math.max(0, Math.round(Number(item.createdAt) || 0)),
        doneAt: done ? Math.max(0, Math.round(Number(item.doneAt) || 0)) : 0
      })
    }
    if (cleanList.length > 0) out[k] = cleanList
  }
  return out
}

function makeTaskId(nowMs, existingList) {
  var base = "t" + Math.max(1, Math.round(Number(nowMs) || Date.now())).toString(36)
  var suffix = 0
  var used = {}
  if (Array.isArray(existingList)) {
    for (var i = 0; i < existingList.length; i++) used[existingList[i].id] = true
  }
  var candidate = base
  while (used[candidate]) {
    suffix += 1
    candidate = base + "_" + suffix
  }
  return candidate.slice(0, 32)
}

function addTask(tasksMap, dateKey, title, tag, nowMs) {
  var cleanTitle = normalizeTaskTitle(title)
  if (!cleanTitle || !/^\d{4}-\d{2}-\d{2}$/.test(String(dateKey || ""))) return cloneTasks(tasksMap)
  var next = cloneTasks(tasksMap)
  var list = next[dateKey] ? next[dateKey].slice() : []
  if (list.length >= 100) return next
  var ts = Math.max(0, Math.round(Number(nowMs) || Date.now()))
  list.push({
    id: makeTaskId(ts, list),
    title: cleanTitle,
    tag: normalizeTag(tag),
    done: false,
    createdAt: ts,
    doneAt: 0
  })
  next[dateKey] = list
  return next
}

function toggleTask(tasksMap, dateKey, taskId, nowMs) {
  var next = cloneTasks(tasksMap)
  var list = next[dateKey]
  if (!Array.isArray(list)) return next
  var ts = Math.max(0, Math.round(Number(nowMs) || Date.now()))
  for (var i = 0; i < list.length; i++) {
    if (list[i].id === taskId) {
      var newDone = !list[i].done
      list[i].done = newDone
      list[i].doneAt = newDone ? ts : 0
      break
    }
  }
  return next
}

function updateTaskTag(tasksMap, dateKey, taskId, tag) {
  var next = cloneTasks(tasksMap)
  var list = next[dateKey]
  if (!Array.isArray(list)) return next
  var cleanTag = normalizeTag(tag)
  for (var i = 0; i < list.length; i++) {
    if (list[i].id === taskId) {
      list[i].tag = cleanTag
      break
    }
  }
  return next
}

function deleteTask(tasksMap, dateKey, taskId) {
  var next = cloneTasks(tasksMap)
  var list = next[dateKey]
  if (!Array.isArray(list)) return next
  var filtered = []
  for (var i = 0; i < list.length; i++) {
    if (list[i].id !== taskId) filtered.push(list[i])
  }
  if (filtered.length > 0) next[dateKey] = filtered
  else delete next[dateKey]
  return next
}

function carryOverUnfinished(tasksMap, fromDateKey, toDateKey, nowMs) {
  var next = cloneTasks(tasksMap)
  var src = next[fromDateKey]
  if (!Array.isArray(src) || !/^\d{4}-\d{2}-\d{2}$/.test(String(toDateKey || "")) || fromDateKey === toDateKey) {
    return next
  }
  var dst = next[toDateKey] ? next[toDateKey].slice() : []
  var existingKeys = {}
  for (var i = 0; i < dst.length; i++) {
    existingKeys[dst[i].title.toLowerCase() + "\0" + dst[i].tag.toLowerCase()] = true
  }
  var ts = Math.max(0, Math.round(Number(nowMs) || Date.now()))
  for (var j = 0; j < src.length && dst.length < 100; j++) {
    var item = src[j]
    if (item.done) continue
    var sig = item.title.toLowerCase() + "\0" + item.tag.toLowerCase()
    if (existingKeys[sig]) continue
    existingKeys[sig] = true
    dst.push({
      id: makeTaskId(ts + j, dst),
      title: item.title,
      tag: item.tag,
      done: false,
      createdAt: ts,
      doneAt: 0
    })
  }
  if (dst.length > 0) next[toDateKey] = dst
  return next
}

function dayTaskSummary(tasksMap, dateKey) {
  var raw = tasksMap && dateKey && Array.isArray(tasksMap[dateKey]) ? tasksMap[dateKey] : []
  var pending = []
  var completed = []
  for (var i = 0; i < raw.length; i++) {
    var item = raw[i]
    if (item.done) completed.push(item)
    else pending.push(item)
  }
  var ordered = pending.concat(completed)
  return {
    total: ordered.length,
    done: completed.length,
    pending: pending.length,
    items: ordered
  }
}

function recentTaskTags(tasksMap, todayDate, daysWindow, savedTags) {
  if (Array.isArray(savedTags)) return cloneTagList(savedTags)
  var win = Math.max(1, Math.round(Number(daysWindow) || 30))
  var today = normalizeNoonDate(todayDate)
  var seen = {}
  var result = []
  function pushTag(label) {
    var norm = normalizeTag(label)
    if (!norm) return
    var low = norm.toLowerCase()
    if (seen[low]) return
    seen[low] = true
    result.push(norm)
  }
  for (var i = 0; i < DEFAULT_TAGS.length; i++) pushTag(DEFAULT_TAGS[i])
  for (var d = 0; d < win; d++) {
    var key = todayKey(shiftDate(today, -d))
    var list = tasksMap && tasksMap[key]
    if (!Array.isArray(list)) continue
    for (var j = 0; j < list.length; j++) pushTag(list[j].tag)
  }
  return result
}

function monthlyTagPie(tasksMap, todayDate, daysWindow) {
  var win = Math.max(1, Math.round(Number(daysWindow) || 30))
  var today = normalizeNoonDate(todayDate)
  var buckets = {}
  var totalDone = 0

  for (var d = 0; d < win; d++) {
    var key = todayKey(shiftDate(today, -d))
    var list = tasksMap && tasksMap[key]
    if (!Array.isArray(list)) continue
    for (var i = 0; i < list.length; i++) {
      var item = list[i]
      if (!item || !item.done) continue
      var tag = normalizeTag(item.tag) || "Untagged"
      var low = tag.toLowerCase()
      if (!buckets[low]) buckets[low] = { tag: tag, count: 0, color: tagColor(tag) }
      buckets[low].count += 1
      totalDone += 1
    }
  }

  var entries = []
  for (var k in buckets) entries.push(buckets[k])
  entries.sort(function(a, b) {
    if (b.count !== a.count) return b.count - a.count
    return a.tag.localeCompare(b.tag)
  })

  var cursorAngle = -Math.PI / 2
  var slices = []
  for (var s = 0; s < entries.length; s++) {
    var e = entries[s]
    var frac = totalDone > 0 ? (e.count / totalDone) : 0
    var sweep = frac * Math.PI * 2
    slices.push({
      tag: e.tag,
      count: e.count,
      pct: Math.round(frac * 100),
      fraction: frac,
      color: e.color,
      startAngle: cursorAngle,
      endAngle: cursorAngle + sweep
    })
    cursorAngle += sweep
  }

  return {
    totalDone: totalDone,
    slices: slices
  }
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
