# Pomodoro (`sphyr.pomodoro`)

A Timed & Freedom study timer plugin for the [Omarchy](https://omarchy.org) shell, featuring Do Not Disturb integration, configurable study & break lengths, a full-screen break overlay, a 16-week study-hours contribution graph, and expandable monthly daily statistics.

![Pomodoro plugin preview](preview.png)

## Features

- **Timed & Freedom Modes**:
  - **Timed**: Classic countdown blocks with study durations up to **12 hours** (`1`–`720` min), quick presets (`25m · 50m · 90m · 2h · 3h`), and inline `±5m` / `±1m` steppers for Study, Short Break (`1`–`180` min), and Long Break (`1`–`240` min).
  - **Freedom (`∞ Free`)**: Study indefinitely with a count-up timer, then click **Take Break** to transition into an indefinite break that covers your screen with the full-screen break overlay. Press `Space` / `Enter` or click **Back to Study** when you are ready to study again.
- **Compact Utility Toggles**:
  - **DND**: Silences Omarchy notifications via `omarchy-shell notifications` IPC during focus/study and restores your previous DND state afterwards.
  - **Screen**: Toggles the multi-monitor full-screen break overlay (`Esc` hides without stopping the timer; `Space` / `Enter` skips timed breaks or resumes Freedom study).
  - **Chime** *(Timed mode only)*: Plays a sequential repeating alarm (`alarm-clock-elapsed.oga`) when a timed block ends until acknowledged or silenced — never overlaps and stops immediately on interaction. Hidden in Freedom mode since breaks are indefinite.
  - **Alerts**: Sends a desktop notification when a timed block ends.
- **Weekly Streaks, Streak Freezes & Tiers (`10`–`300`)**:
  - Tracks consecutive study days (days with `>= 1m` focus) with a **Mon–Sun weekly strip**, active flame badge, and personal best.
  - Earns **`+1` Streak Freeze every 3 study days** (up to `3` stored) and automatically consumes a freeze on a missed day so taking a day off preserves your streak.
  - Flame badge and progress bar upgrade across milestones: **`10` → `30` → `50` → `100` → `150` → `300`**.
- **Taskpad Tab with Tags, Daily Lookback & 30-Day Pie Chart**:
  - Add tasks for today with preset or custom tags (`#Study`, `#Code`, `#Work`, `#Reading`, `#Writing`, `#Admin`, or custom `#tags`) and check them off as completed.
  - Step backward across dates (or jump from any day in Stats) to review tasks completed on that date, and carry over unfinished tasks from yesterday in one click.
  - Built-in **Past 30 Days by Tag** donut/pie chart showing your completed task breakdown across the trailing month.
- **16-Week Contribution Heatmap & Monthly Stats**:
  - Persists daily study/break time, streak freezes, and tagged tasks to `~/.local/state/sphyr-pomo/state.json` (read and written atomically through the bounded `O_NOFOLLOW` helper `pomo-state-read`).
  - **Stats** tab combining weekly streaks, freeze bank, 16-week contribution heatmap, month selector (`‹ Month YYYY ›`), and expandable day-by-day rows linking directly to that day's completed tasks.
- **Theme-Adaptive**: All colors, surfaces, borders, corner radii, and heatmap intensity levels follow your active Omarchy theme live.

## Snapshots

| Timed Focus Ring | Daily Taskpad | Streaks & Stats | Full-Screen Break |
|---|---|---|---|
| ![Timed](screenshots/popup.png) | ![Tasks](screenshots/tasks.png) | ![Stats](screenshots/stats.png) | ![Break Screen](screenshots/break.png) |

## Requirements

- **Omarchy** with the Quattro shell (`omarchy-shell` and `omarchy-notification-send`)
- **`python3`** (standard library only) for the bounded `pomo-state-read` helper
- **`pipewire` (`pw-play`)** or **`pulseaudio` (`paplay`)** and `sound-theme-freedesktop` (optional, for Timed mode chimes)

Runs entirely in user space with no elevated privileges required.

## Install

```bash
omarchy plugin add https://github.com/minto-green/sphyr-pomodoro.git --enable
```

Update or remove later:

```bash
omarchy plugin update sphyr.pomodoro
omarchy plugin remove sphyr.pomodoro
```

## Bar Actions

| Action | Result |
|---|---|
| Left click | Open / close popup |
| Right click | Start / pause / resume |
| Middle click | Skip timed block, or toggle between Freedom Study and Freedom Break |
| Scroll | `±1` minute on an active timed block |

## Settings

Settings are stored inline on the widget's entry in `~/.config/omarchy/shell.json` and update live from the popup or Omarchy's bar settings UI:

| Key | Default | Description |
|---|---|---|
| `focus` | `25` | Default study duration in minutes (`1`–`720`) |
| `shortBreak` | `5` | Short break duration in minutes (`1`–`180`) |
| `longBreak` | `15` | Long break duration in minutes (`1`–`240`) |
| `longEvery` | `4` | Long break after every N timed focus blocks (`0` disables) |
| `dnd` | `true` | Silence notifications while studying |
| `overlay` | `true` | Full-screen break overlay during breaks |
| `overlayDim` | `0.93` | Scrim opacity (`0.3`–`1.0`) |
| `sound` | `true` | Repeating chime at the end of timed blocks |
| `notify` | `true` | Desktop notification at the end of timed blocks |
| `autoStartBreak` | `true` | Auto-start break when a timed focus block finishes |
| `autoStartFocus` | `false` | Auto-start next focus when a timed break finishes |
| `presets` | `[25, 50, 90, 120, 180]` | Study preset buttons shown in the popup |
| `staleAfter` | `30` | Minutes past end before a restored timed block is dropped |

## IPC

```bash
omarchy-shell sphyr-pomo status
omarchy-shell sphyr-pomo toggle | start | pause | resume | stop | skip
omarchy-shell sphyr-pomo focus 90
omarchy-shell sphyr-pomo shortBreak 10 | longBreak 20
omarchy-shell sphyr-pomo freedom | freedomBreak
omarchy-shell sphyr-pomo hideBreak | showBreak | stopChime
omarchy-shell sphyr-pomo addTask "Finish chapter 3" Study | tasksList ""
omarchy-shell sphyr.pomodoro open | openTasks | openStats | openMode timed|free|tasks|stats | close
```

## Development & Tests

```bash
node tests/test_pomo_model.js
python3 tests/test_state_read.py
omarchy plugin validate .
omarchy agent look plugin .
```

## License

[MIT](LICENSE) © 2026 minto-green (sphyr).
