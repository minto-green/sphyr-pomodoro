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

console.log("PomoModel.js tests passed!");
