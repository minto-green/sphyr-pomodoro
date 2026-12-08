const assert = require("assert");
const fs = require("fs");
const path = require("path");
const vm = require("vm");

const modelPath = path.resolve(__dirname, "..", "PomoModel.js");
const src = fs
  .readFileSync(modelPath, "utf8")
  .replace(/^\.pragma\s+library\s*/m, "");

const ctx = {
  Math,
  Date,
  Number,
  String,
  Array,
  Object,
  JSON,
  RegExp,
  isNaN,
};
vm.createContext(ctx);
vm.runInContext(src, ctx);

// 1. findEntry works with { bar: barConfig } as well as shellConfig
const barEntry = { id: "sphyr.pomodoro", focus: 120, shortBreak: 10, dnd: false };
assert.deepEqual(
  ctx.findEntry({ bar: { layout: { centerBegin: [barEntry] } } }, "sphyr.pomodoro"),
  barEntry
);
assert.deepEqual(
  ctx.findEntry({ layout: { center: [barEntry] } }, "sphyr.pomodoro"),
  barEntry
);

// 2. Extended duration bounds (1..720 focus, 1..180 shortBreak, 1..240 longBreak)
const cfg = ctx.config({ focus: 480, shortBreak: 90, longBreak: 240, dnd: false });
assert.strictEqual(cfg.focus, 480);
assert.strictEqual(cfg.shortBreak, 90);
assert.strictEqual(cfg.longBreak, 240);
assert.strictEqual(cfg.dnd, false);

const clamped = ctx.config({ focus: 9999, shortBreak: 999, longBreak: 999 });
assert.strictEqual(clamped.focus, 720);
assert.strictEqual(clamped.shortBreak, 180);
assert.strictEqual(clamped.longBreak, 240);

// 3. formatClock: MM:SS below 1h, H:MM:SS >= 1h, ceil vs floor
assert.strictEqual(ctx.formatClock(25 * 60000, false), "25:00");
assert.strictEqual(ctx.formatClock(90 * 60000, false), "1:30:00");
assert.strictEqual(ctx.formatClock(61900, true), "01:01");
assert.strictEqual(ctx.formatClock(3661900, true), "1:01:01");
assert.strictEqual(ctx.formatPreset(120), "2h");
assert.strictEqual(ctx.formatPreset(90), "90m");
assert.strictEqual(ctx.formatDuration(45), "45s");
assert.strictEqual(ctx.formatDuration(5400), "1h 30m");

// 4. History & heatmap
let hist = {};
hist = ctx.addHistorySeconds(hist, "2026-12-07", 5400, 900, 2);
hist = ctx.addHistorySeconds(hist, "2026-12-07", 1800, 300, 1);
assert.deepEqual(hist["2026-12-07"], { f: 7200, b: 1200, s: 3 });
assert.strictEqual(ctx.intensityLevel(0), 0);
assert.strictEqual(ctx.intensityLevel(1800), 1);
assert.strictEqual(ctx.intensityLevel(3600), 2);
assert.strictEqual(ctx.intensityLevel(7200), 3);
assert.strictEqual(ctx.intensityLevel(14400), 4);

const weeks = ctx.buildHeatmapWeeks(hist, new Date(2026, 11, 7, 12, 0, 0), 16);
assert.strictEqual(weeks.length, 16);
assert.strictEqual(weeks[15].length, 7);
assert.strictEqual(weeks[15][0].dateKey, "2026-12-07");
assert.strictEqual(weeks[15][0].level, 3);
assert.strictEqual(weeks[15][1].isFuture, true);

const month = ctx.monthDaysList(hist, 2026, 11, "");
assert.strictEqual(month.focusSec, 7200);
assert.strictEqual(month.breakSec, 1200);
assert.strictEqual(month.sessions, 3);
assert.strictEqual(month.days.length, 1);
assert.strictEqual(month.days[0].day, 7);

// 5. Streaks, 3-day earned freezes, freeze cap, auto-consume & tier upgrades
const todayTue = new Date(2026, 11, 8, 12, 0, 0); // 2026-12-08 (Tuesday)
let sHist = {
  "2026-12-03": { f: 1800, b: 0, s: 1 }, // Thu (streak 1, earn 1)
  "2026-12-04": { f: 1800, b: 0, s: 1 }, // Fri (streak 2, earn 2)
  "2026-12-05": { f: 1800, b: 0, s: 1 }, // Sat (streak 3 -> +1 freeze)
  // 2026-12-06 Sun missed -> auto-consumes the 1 freeze!
  "2026-12-07": { f: 1800, b: 0, s: 1 }, // Mon (streak 4, earn 1)
};
const rec1 = ctx.reconcileFreezes(sHist, todayTue);
assert.strictEqual(rec1.changed, true);
assert.strictEqual(rec1.history["2026-12-06"].z, true);
assert.strictEqual(rec1.streakThroughYesterday, 4);
assert.strictEqual(rec1.freezesBeforeToday, 0);

// Replay must be idempotent
const rec2 = ctx.reconcileFreezes(rec1.history, todayTue);
assert.strictEqual(rec2.changed, false);
assert.strictEqual(rec2.streakThroughYesterday, 4);
assert.strictEqual(rec2.freezesBeforeToday, 0);

// Today not yet studied keeps streak 4, studying today increments to 5
const statsPending = ctx.computeStreakStats(rec1.history, todayTue);
assert.strictEqual(statsPending.currentStreak, 4);
assert.strictEqual(statsPending.studiedToday, false);
assert.strictEqual(statsPending.weekDays[0].status, "studied"); // Mon Dec 7
assert.strictEqual(statsPending.weekDays[1].status, "today");   // Tue Dec 8
assert.strictEqual(statsPending.weekDays[2].status, "future");  // Wed Dec 9

const withToday = ctx.addHistorySeconds(rec1.history, "2026-12-08", 60, 0, 0);
const statsStudied = ctx.computeStreakStats(withToday, todayTue);
assert.strictEqual(statsStudied.currentStreak, 5);
assert.strictEqual(statsStudied.studiedToday, true);
assert.strictEqual(statsStudied.daysToNextFreeze, 1);

// Missing a day with 0 freezes resets streak
const friLater = new Date(2026, 11, 11, 12, 0, 0); // missed Wed & Thu
const brokenStats = ctx.computeStreakStats(withToday, friLater);
assert.strictEqual(brokenStats.currentStreak, 0);
assert.strictEqual(brokenStats.bestStreak, 5);

// Tier boundaries: 10, 30, 50, 100, 150, 300
assert.strictEqual(ctx.streakTier(0).key, "0");
assert.strictEqual(ctx.streakTier(9).nextTarget, 10);
assert.strictEqual(ctx.streakTier(10).key, "10");
assert.strictEqual(ctx.streakTier(30).key, "30");
assert.strictEqual(ctx.streakTier(50).key, "50");
assert.strictEqual(ctx.streakTier(100).key, "100");
assert.strictEqual(ctx.streakTier(150).key, "150");
assert.strictEqual(ctx.streakTier(300).key, "300");
assert.strictEqual(ctx.streakTier(300).nextTarget, 0);

// Freeze cap at 3
let capHist = {};
for (let d = 1; d <= 12; d++) {
  const key = "2026-11-" + (d < 10 ? "0" : "") + d;
  capHist[key] = { f: 600, b: 0, s: 1 };
}
const capStats = ctx.computeStreakStats(capHist, new Date(2026, 10, 13, 12, 0, 0));
assert.strictEqual(capStats.currentStreak, 12);
assert.strictEqual(capStats.freezes, 3);

// 6. Taskpad CRUD, carry-over & 30-day pie aggregation
let tasks = {};
tasks = ctx.addTask(tasks, "2026-12-07", "Read papers", "Reading", 1000);
tasks = ctx.addTask(tasks, "2026-12-07", "Fix auth bug", "Code", 2000);
const ySummary = ctx.dayTaskSummary(tasks, "2026-12-07");
assert.strictEqual(ySummary.total, 2);
tasks = ctx.toggleTask(tasks, "2026-12-07", ySummary.items[0].id, 3000);
assert.strictEqual(ctx.dayTaskSummary(tasks, "2026-12-07").done, 1);

tasks = ctx.carryOverUnfinished(tasks, "2026-12-07", "2026-12-08", 4000);
tasks = ctx.addTask(tasks, "2026-12-08", "Write API tests", "code", 5000);
const tSummary = ctx.dayTaskSummary(tasks, "2026-12-08");
assert.strictEqual(tSummary.total, 2);
for (const item of tSummary.items) {
  tasks = ctx.toggleTask(tasks, "2026-12-08", item.id, 6000);
}
// Old task outside 30-day window should be excluded
tasks = ctx.addTask(tasks, "2026-10-01", "Old task", "Admin", 100);
tasks = ctx.toggleTask(tasks, "2026-10-01", tasks["2026-10-01"][0].id, 200);

const pie = ctx.monthlyTagPie(tasks, todayTue, 30);
assert.strictEqual(pie.totalDone, 3); // 2 Code + 1 Reading
assert.strictEqual(pie.slices.length, 2);
assert.strictEqual(pie.slices[0].tag.toLowerCase(), "code");
assert.strictEqual(pie.slices[0].count, 2);
assert.strictEqual(pie.slices[0].pct, 67);
assert.strictEqual(pie.slices[1].pct, 33);

// 7. Custom tag list add / remove / untagged task support
let saved = ctx.removeSavedTag(null, tasks, "Admin", todayTue, 30);
assert.strictEqual(saved.some((t) => t.toLowerCase() === "admin"), false);
saved = ctx.addSavedTag(saved, tasks, "Gym", todayTue, 30);
assert.strictEqual(saved.some((t) => t === "Gym"), true);
const untaggedId = ySummary.items[0].id;
const untaggedTasks = ctx.updateTaskTag(tasks, "2026-12-07", untaggedId, "");
const updatedItem = ctx.dayTaskSummary(untaggedTasks, "2026-12-07").items.find((i) => i.id === untaggedId);
assert.strictEqual(updatedItem.tag, "");

// 8. UTF-8 byte counter & persisted state byte budget checks
assert.strictEqual(ctx.utf8ByteLength("abc"), 3);
assert.strictEqual(ctx.utf8ByteLength("勉強"), 6);
assert.strictEqual(ctx.utf8ByteLength("󰈸"), 4);
assert.strictEqual(ctx.utf8ByteLength("🎯"), 4);
const okBudget = ctx.checkStateBudget({ version: 1, history: hist, tasks: tasks });
assert.strictEqual(okBudget.ok, true);

// Multilingual non-ASCII tasks must be measured strictly as unescaped UTF-8 bytes
const cjkSample = { "2026-12-08": [{ id: "t1", title: "勉強する 🎯", tag: "学習", done: true, createdAt: 1, doneAt: 2 }] };
assert.strictEqual(
  ctx.checkStateBudget({ version: 1, tasks: cjkSample }).taskBytes,
  Buffer.byteLength(JSON.stringify(cjkSample), "utf8")
);

// Oversized task payload > TASKS_MAX_BYTES (200 KiB) must be rejected before committing edits
let bigTasks = {};
const longTitle = "X".repeat(120);
for (let day = 1; day <= 30; day++) {
  const key = "2026-11-" + (day < 10 ? "0" : "") + day;
  bigTasks[key] = [];
  for (let i = 0; i < 45; i++) {
    bigTasks[key].push({ id: "t" + i, title: longTitle, tag: "Code", done: true, createdAt: 1, doneAt: 2 });
  }
}
const overTasksBudget = ctx.checkStateBudget({ version: 1, history: hist, tasks: bigTasks });
assert.strictEqual(overTasksBudget.ok, false);
assert.strictEqual(overTasksBudget.reason, "tasks");

console.log("PomoModel.js tests passed!");
