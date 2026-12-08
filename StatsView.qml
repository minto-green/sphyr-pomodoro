import QtQuick
import QtQuick.Controls
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "PomoModel.js" as Pomo

// Stats stage view for sphyr.pomodoro v1.2.0: card-framed Mon-Sun weekly strip,
// tiered streak hero (10-300) with single freeze chip, full-width 16w heatmap,
// and expandable monthly daily rows linked to Tasks.
Column {
  id: root

  required property color fg
  required property color accent
  required property string fontFamily
  required property var labelLocale
  required property var strings
  required property var streakStats
  required property var heatmapWeeks
  required property var monthSummary
  required property string monthLabel
  required property string selectedDayKey
  required property var tasksMap
  required property int tasksRevision

  property var hoveredCell: null

  signal stepMonth(int delta)
  signal selectDay(int year, int month, string dateKey)
  signal toggleDayExpand(string dateKey)
  signal openTasksForDate(string dateKey)

  spacing: Style.space(8)

  function formatShortDate(dateKey) {
    var dt = Pomo.parseDateKey(dateKey)
    if (!dt) return dateKey
    return dt.toLocaleDateString(root.labelLocale, "MMM d")
  }

  function heatmapColor(level, isFuture, isFrozen) {
    if (isFuture) return Util.alpha(root.fg, 0.04)
    if (isFrozen && level === 0) return Util.alpha("#38BDF8", 0.34)
    switch (level) {
    case 1: return Util.alpha(root.accent, 0.28)
    case 2: return Util.alpha(root.accent, 0.52)
    case 3: return Util.alpha(root.accent, 0.78)
    case 4: return root.accent
    default: return Util.alpha(root.fg, 0.10)
    }
  }

  function dayTaskDoneCount(dateKey) {
    var _rev = root.tasksRevision
    return Pomo.dayTaskSummary(root.tasksMap, dateKey).done
  }

  readonly property color tierColor: streakStats && streakStats.tier && streakStats.tier.color
    ? streakStats.tier.color : Util.alpha(root.fg, 0.65)
  readonly property color freezeColor: "#38BDF8"

  // ---- 1. Weekly Mon-Sun Streak Strip Card
  Rectangle {
    width: parent.width
    implicitHeight: weekCardCol.implicitHeight + Style.space(14)
    radius: Style.cornerRadius
    color: Util.alpha(root.fg, 0.04)
    border.width: 1
    border.color: Util.alpha(root.fg, 0.10)

    Column {
      id: weekCardCol
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.margins: Style.space(7)
      spacing: Style.space(6)

      Item {
        width: parent.width
        height: weekHeaderText.implicitHeight

        Text {
          id: weekHeaderText
          textFormat: Text.PlainText
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          text: root.strings.t("stats.weekTitle").toUpperCase()
          color: Util.alpha(root.fg, 0.72)
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
        }

        Text {
          textFormat: Text.PlainText
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          text: root.strings.t("stats.weekSummary")
            .arg(Commons.I18n.formatNumber(streakStats.weekStudyDays))
            .arg(Pomo.formatDuration(streakStats.weekFocusSec))
          color: Util.alpha(root.fg, 0.72)
          font.family: root.fontFamily
          font.pixelSize: Style.font.bodySmall
        }
      }

      Row {
        id: weekStripRow
        width: parent.width
        spacing: Style.space(5)
        readonly property var dayNames: ["M", "T", "W", "T", "F", "S", "S"]
        readonly property real tileWidth: (width - spacing * 6) / 7

        Repeater {
          model: streakStats.weekDays
          BorderSurface {
            required property var modelData
            readonly property var wd: modelData
            readonly property bool isStudied: wd.status === "studied"
            readonly property bool isFrozen: wd.status === "frozen"
            readonly property bool isMissed: wd.status === "missed"

            width: weekStripRow.tileWidth
            height: weekTileCol.implicitHeight + Style.space(8)
            radius: Style.cornerRadius
            color: isStudied ? Util.alpha(root.tierColor, 0.18)
              : isFrozen ? Util.alpha(root.freezeColor, 0.16)
              : wd.isToday ? Util.alpha(root.accent, 0.10)
              : Util.alpha(root.fg, 0.04)
            borderSpec: Border.controlSpec(
              (wd.isToday || isStudied) ? "selected" : "normal",
              root.fg,
              isFrozen ? root.freezeColor : (isStudied ? root.tierColor : root.accent)
            )

            Column {
              id: weekTileCol
              anchors.centerIn: parent
              spacing: Style.space(2)

              Text {
                anchors.horizontalCenter: parent.horizontalCenter
                textFormat: Text.PlainText
                text: weekStripRow.dayNames[wd.weekdayIndex]
                color: wd.isToday ? root.accent : Util.alpha(root.fg, 0.55)
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                font.bold: wd.isToday
              }

              Text {
                anchors.horizontalCenter: parent.horizontalCenter
                textFormat: Text.PlainText
                text: isStudied ? "󰈸"
                  : isFrozen ? "󰜗"
                  : isMissed ? "–"
                  : String(wd.day)
                color: isStudied ? root.tierColor
                  : isFrozen ? root.freezeColor
                  : isMissed ? Util.alpha(root.fg, 0.35)
                  : wd.isFuture ? Util.alpha(root.fg, 0.32)
                  : root.fg
                font.family: root.fontFamily
                font.pixelSize: (isStudied || isFrozen) ? Style.font.body : Style.font.bodySmall
                font.bold: isStudied || isFrozen || wd.isToday
              }
            }

            MouseArea {
              anchors.fill: parent
              cursorShape: wd.isFuture ? Qt.ArrowCursor : Qt.PointingHandCursor
              onClicked: if (!wd.isFuture) root.selectDay(wd.year, wd.month, wd.dateKey)
            }
          }
        }
      }
    }
  }

  // ---- 2. Streak Hero & Single Freeze Card
  BorderSurface {
    width: parent.width
    height: streakCardInner.implicitHeight + Style.space(16)
    radius: Style.cornerRadius
    color: streakStats.currentStreak > 0
      ? Util.alpha(root.tierColor, 0.10) : Util.alpha(root.fg, 0.04)
    borderSpec: Border.controlSpec(streakStats.currentStreak > 0 ? "selected" : "normal", root.fg, root.tierColor)

    Column {
      id: streakCardInner
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      anchors.leftMargin: Style.space(10)
      anchors.rightMargin: Style.space(10)
      spacing: Style.space(7)

      Item {
        width: parent.width
        height: Math.max(streakLeftRow.implicitHeight, freezeChip.implicitHeight)

        Row {
          id: streakLeftRow
          anchors.left: parent.left
          anchors.right: freezeChip.left
          anchors.rightMargin: Style.space(8)
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(8)

          Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: Style.space(28)
            height: width
            radius: Style.cornerRadius
            color: streakStats.currentStreak > 0
              ? Util.alpha(root.tierColor, 0.20) : Util.alpha(root.fg, 0.08)
            border.width: 1
            border.color: streakStats.currentStreak > 0
              ? Util.alpha(root.tierColor, 0.65) : Util.alpha(root.fg, 0.18)

            Text {
              anchors.centerIn: parent
              textFormat: Text.PlainText
              text: "󰈸"
              color: streakStats.currentStreak > 0 ? root.tierColor : Util.alpha(root.fg, 0.4)
              font.family: root.fontFamily
              font.pixelSize: Style.font.subtitle
            }
          }

          Text {
            textFormat: Text.PlainText
            anchors.verticalCenter: parent.verticalCenter
            text: root.strings.tn("stats.streakDays", streakStats.currentStreak)
              .arg(Commons.I18n.formatNumber(streakStats.currentStreak))
            color: root.fg
            font.family: root.fontFamily
            font.pixelSize: Style.font.title
            font.bold: true
          }

          Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            visible: streakStats.currentStreak > 0
            radius: Style.space(4)
            color: Util.alpha(root.tierColor, 0.22)
            border.width: 1
            border.color: Util.alpha(root.tierColor, 0.55)
            width: tierBadgeLabel.implicitWidth + Style.space(10)
            height: tierBadgeLabel.implicitHeight + Style.space(4)

            Text {
              id: tierBadgeLabel
              anchors.centerIn: parent
              textFormat: Text.PlainText
              text: streakStats.tier.level >= 10
                ? root.strings.t("stats.streakTier").arg(streakStats.tier.key)
                : root.strings.t("stats.streakStarter")
              color: root.tierColor
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              font.bold: true
            }
          }
        }

        Rectangle {
          id: freezeChip
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          radius: Style.space(4)
          color: streakStats.freezes > 0
            ? Util.alpha(root.freezeColor, 0.18) : Util.alpha(root.fg, 0.06)
          border.width: 1
          border.color: streakStats.freezes > 0
            ? Util.alpha(root.freezeColor, 0.5) : Util.alpha(root.fg, 0.16)
          width: freezeChipRow.implicitWidth + Style.space(10)
          height: freezeChipRow.implicitHeight + Style.space(5)

          Row {
            id: freezeChipRow
            anchors.centerIn: parent
            spacing: Style.space(5)

            Row {
              anchors.verticalCenter: parent.verticalCenter
              spacing: Style.space(3)
              Text {
                textFormat: Text.PlainText
                anchors.verticalCenter: parent.verticalCenter
                text: "󰜗"
                color: streakStats.freezes > 0 ? root.freezeColor : Util.alpha(root.fg, 0.45)
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
              }
              Text {
                textFormat: Text.PlainText
                anchors.verticalCenter: parent.verticalCenter
                text: Commons.I18n.formatNumber(streakStats.freezes) + "/" + Commons.I18n.formatNumber(streakStats.maxFreezes)
                color: streakStats.freezes > 0 ? root.freezeColor : Util.alpha(root.fg, 0.72)
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                font.bold: true
              }
            }

            Row {
              visible: streakStats.freezes < streakStats.maxFreezes
              anchors.verticalCenter: parent.verticalCenter
              spacing: Style.space(3)
              Repeater {
                model: streakStats.freezeEarnEvery
                Rectangle {
                  required property int index
                  anchors.verticalCenter: parent.verticalCenter
                  width: Style.space(5)
                  height: width
                  radius: width / 2
                  color: index < streakStats.freezeProgress
                    ? root.freezeColor : Util.alpha(root.fg, 0.2)
                }
              }
            }
          }
        }
      }

      Rectangle {
        width: parent.width
        height: Style.space(4)
        radius: height / 2
        color: Util.alpha(root.fg, 0.10)

        Rectangle {
          height: parent.height
          radius: parent.radius
          width: parent.width * streakStats.tier.progress
          color: streakStats.currentStreak > 0 ? root.tierColor : root.accent
          Behavior on width { NumberAnimation { duration: Style.duration(240); easing.type: Easing.OutCubic } }
        }
      }

      Item {
        width: parent.width
        height: Math.max(tierDetailText.implicitHeight, bestStreakText.implicitHeight)
        readonly property int footerFontPx: Math.max(6, Math.round(Style.font.caption * 0.88))

        Text {
          id: tierDetailText
          textFormat: Text.PlainText
          anchors.left: parent.left
          anchors.right: bestStreakText.left
          anchors.rightMargin: Style.space(8)
          anchors.verticalCenter: parent.verticalCenter
          text: streakStats.tier.nextTarget > 0
            ? root.strings.t("stats.streakNext")
                .arg(Commons.I18n.formatNumber(streakStats.tier.remaining))
                .arg(streakStats.tier.nextTarget)
            : root.strings.t("stats.streakMax")
          color: Util.alpha(root.fg, 0.65)
          font.family: root.fontFamily
          font.pixelSize: parent.footerFontPx
          elide: Text.ElideRight
        }

        Text {
          id: bestStreakText
          textFormat: Text.PlainText
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          text: root.strings.t("stats.streakBest").arg(Commons.I18n.formatNumber(streakStats.bestStreak))
          color: Util.alpha(root.fg, 0.65)
          font.family: root.fontFamily
          font.pixelSize: parent.footerFontPx
        }
      }
    }
  }

  // ---- 3. Full-Width 16-Week Study Hours Card
  Rectangle {
    width: parent.width
    implicitHeight: hmCardCol.implicitHeight + Style.space(14)
    radius: Style.cornerRadius
    color: Util.alpha(root.fg, 0.04)
    border.width: 1
    border.color: Util.alpha(root.fg, 0.10)

    Column {
      id: hmCardCol
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.margins: Style.space(7)
      spacing: Style.space(6)

      readonly property int axisWidth: Style.space(11)
      readonly property int axisGap: Style.space(6)
      readonly property int cellGap: Style.space(3)
      readonly property int cellSize: Math.max(Style.space(14), Math.floor((width - axisWidth - axisGap - cellGap * 15) / 16))

      Item {
        width: parent.width
        height: heatmapTitleText.implicitHeight

        Text {
          id: heatmapTitleText
          textFormat: Text.PlainText
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          text: root.strings.t("stats.heatmapTitle").toUpperCase()
          color: Util.alpha(root.fg, 0.72)
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
        }

        Row {
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(4)

          Text {
            textFormat: Text.PlainText
            anchors.verticalCenter: parent.verticalCenter
            text: root.strings.t("stats.less")
            color: Util.alpha(root.fg, 0.48)
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
          }
          Repeater {
            model: [0, 1, 2, 3, 4]
            Rectangle {
              required property int modelData
              anchors.verticalCenter: parent.verticalCenter
              width: Style.space(9)
              height: width
              radius: Style.space(2)
              color: root.heatmapColor(modelData, false, false)
            }
          }
          Text {
            textFormat: Text.PlainText
            anchors.verticalCenter: parent.verticalCenter
            text: root.strings.t("stats.more")
            color: Util.alpha(root.fg, 0.48)
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
          }
        }
      }

      Row {
        width: parent.width
        spacing: hmCardCol.axisGap

        Column {
          spacing: hmCardCol.cellGap
          Repeater {
            model: ["M", "", "W", "", "F", "", "S"]
            Text {
              required property string modelData
              textFormat: Text.PlainText
              text: modelData
              height: hmCardCol.cellSize
              width: hmCardCol.axisWidth
              verticalAlignment: Text.AlignVCenter
              color: Util.alpha(root.fg, 0.42)
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
            }
          }
        }

        Row {
          spacing: hmCardCol.cellGap
          Repeater {
            model: root.heatmapWeeks
            Column {
              required property var modelData
              spacing: hmCardCol.cellGap
              Repeater {
                model: modelData
                Rectangle {
                  required property var modelData
                  readonly property var cell: modelData
                  width: hmCardCol.cellSize
                  height: width
                  radius: Style.space(3)
                  color: root.heatmapColor(cell.level, cell.isFuture, cell.frozen)
                  border.width: cell.dateKey === root.selectedDayKey ? 1 : (cell.isToday ? 1 : 0)
                  border.color: cell.dateKey === root.selectedDayKey ? root.fg : root.accent

                  MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: cell.isFuture ? Qt.ArrowCursor : Qt.PointingHandCursor
                    onEntered: if (!cell.isFuture) root.hoveredCell = cell
                    onExited: if (root.hoveredCell && root.hoveredCell.dateKey === cell.dateKey) root.hoveredCell = null
                    onClicked: {
                      if (cell.isFuture) return
                      root.selectDay(cell.year, cell.month, cell.dateKey)
                    }
                  }
                }
              }
            }
          }
        }
      }

      Text {
        textFormat: Text.PlainText
        width: parent.width
        text: {
          if (!root.hoveredCell) return root.strings.t("stats.heatmapHint")
          if (root.hoveredCell.frozen) {
            return root.strings.t("stats.cellFrozen")
              .arg(root.formatShortDate(root.hoveredCell.dateKey))
              .arg(Pomo.formatDuration(root.hoveredCell.focusSec))
          }
          return root.strings.t("stats.cellTooltip")
            .arg(root.formatShortDate(root.hoveredCell.dateKey))
            .arg(Pomo.formatDuration(root.hoveredCell.focusSec))
            .arg(Pomo.formatDuration(root.hoveredCell.breakSec))
            .arg(root.strings.tn("stats.sessions", root.hoveredCell.sessions).arg(Commons.I18n.formatNumber(root.hoveredCell.sessions)))
        }
        color: root.hoveredCell ? (root.hoveredCell.frozen ? root.freezeColor : root.fg) : Util.alpha(root.fg, 0.48)
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
        elide: Text.ElideRight
      }
    }
  }

  // ---- 4. Monthly Breakdown Card
  Rectangle {
    width: parent.width
    implicitHeight: monthCardCol.implicitHeight + Style.space(14)
    radius: Style.cornerRadius
    color: Util.alpha(root.fg, 0.04)
    border.width: 1
    border.color: Util.alpha(root.fg, 0.10)

    Column {
      id: monthCardCol
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.margins: Style.space(7)
      spacing: Style.space(6)

      Item {
        width: parent.width
        height: monthPrevBtn.implicitHeight

        Button {
          id: monthPrevBtn
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          iconText: "󰅁"
          foreground: root.fg
          accent: root.accent
          bordered: true
          iconSize: Style.font.bodySmall
          horizontalPadding: Style.space(6)
          verticalPadding: Style.space(3)
          onClicked: root.stepMonth(-1)
        }

        Text {
          id: monthTitleText
          textFormat: Text.PlainText
          anchors.left: monthPrevBtn.right
          anchors.leftMargin: Style.space(6)
          anchors.verticalCenter: parent.verticalCenter
          text: root.monthLabel
          color: root.fg
          font.family: root.fontFamily
          font.pixelSize: Style.font.body
          font.bold: true
        }

        Button {
          id: monthNextBtn
          anchors.left: monthTitleText.right
          anchors.leftMargin: Style.space(6)
          anchors.verticalCenter: parent.verticalCenter
          iconText: "󰅂"
          foreground: root.fg
          accent: root.accent
          bordered: true
          iconSize: Style.font.bodySmall
          horizontalPadding: Style.space(6)
          verticalPadding: Style.space(3)
          onClicked: root.stepMonth(1)
        }

        Text {
          textFormat: Text.PlainText
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          text: root.strings.t("stats.monthTotals")
            .arg(Pomo.formatDuration(root.monthSummary.focusSec))
            .arg(Pomo.formatDuration(root.monthSummary.breakSec))
          color: root.accent
          font.family: root.fontFamily
          font.pixelSize: Style.font.bodySmall
          font.bold: true
        }
      }

      Text {
        textFormat: Text.PlainText
        visible: root.monthSummary.days.length === 0
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        topPadding: Style.space(6)
        bottomPadding: Style.space(6)
        text: root.strings.t("stats.noData")
        color: Util.alpha(root.fg, 0.45)
        font.family: root.fontFamily
        font.pixelSize: Style.font.bodySmall
      }

      Flickable {
        visible: root.monthSummary.days.length > 0
        width: parent.width
        height: Math.min(Style.space(116), dayRowsColumn.implicitHeight)
        contentWidth: width
        contentHeight: dayRowsColumn.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        Column {
          id: dayRowsColumn
          width: parent.width
          spacing: Style.space(4)

          Repeater {
            model: root.monthSummary.days
            BorderSurface {
              required property var modelData
              readonly property var dayItem: modelData
              readonly property bool isSelected: dayItem.dateKey === root.selectedDayKey
              readonly property int doneTasks: root.dayTaskDoneCount(dayItem.dateKey)

              width: dayRowsColumn.width
              height: dayRowInner.implicitHeight + Style.space(10)
              radius: Style.cornerRadius
              color: isSelected ? Util.alpha(root.accent, 0.14) : Util.alpha(root.fg, 0.03)
              borderSpec: Border.controlSpec(isSelected ? "selected" : "normal", root.fg, root.accent)

              MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.toggleDayExpand(dayItem.dateKey)
              }

              Column {
                id: dayRowInner
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: Style.space(8)
                anchors.rightMargin: Style.space(8)
                spacing: Style.space(4)

                Item {
                  width: parent.width
                  height: dayDateText.implicitHeight

                  Text {
                    id: dayDateText
                    textFormat: Text.PlainText
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.formatShortDate(dayItem.dateKey)
                    color: root.fg
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.bodySmall
                    font.bold: isSelected
                    width: Style.space(52)
                  }

                  Rectangle {
                    anchors.left: dayDateText.right
                    anchors.leftMargin: Style.space(6)
                    anchors.right: daySummaryText.left
                    anchors.rightMargin: Style.space(8)
                    anchors.verticalCenter: parent.verticalCenter
                    height: Style.space(6)
                    radius: height / 2
                    color: Util.alpha(root.fg, 0.08)

                    Rectangle {
                      height: parent.height
                      radius: parent.radius
                      width: parent.width * Math.min(1, dayItem.focusSec / root.monthSummary.maxFocusSec)
                      color: root.accent
                      opacity: isSelected ? 1.0 : 0.7
                    }
                  }

                  Text {
                    id: daySummaryText
                    textFormat: Text.PlainText
                    anchors.right: dayChev.left
                    anchors.rightMargin: Style.space(6)
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.strings.t("stats.daySummary")
                      .arg(Pomo.formatDuration(dayItem.focusSec))
                      .arg(Pomo.formatDuration(dayItem.breakSec))
                    color: isSelected ? root.fg : Util.alpha(root.fg, 0.72)
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.bodySmall
                  }

                  Text {
                    id: dayChev
                    textFormat: Text.PlainText
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    text: isSelected ? "▾" : "▸"
                    color: isSelected ? root.accent : Util.alpha(root.fg, 0.45)
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.bodySmall
                  }
                }

                Item {
                  visible: isSelected
                  width: parent.width
                  height: Math.max(detailText.implicitHeight, openTasksBtn.implicitHeight)

                  Text {
                    id: detailText
                    textFormat: Text.PlainText
                    anchors.left: parent.left
                    anchors.right: openTasksBtn.left
                    anchors.rightMargin: Style.space(6)
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.strings.t("stats.dayDetail")
                      .arg(root.strings.tn("stats.sessions", dayItem.sessions).arg(Commons.I18n.formatNumber(dayItem.sessions)))
                      .arg(Pomo.formatDuration(dayItem.focusSec))
                      .arg(Pomo.formatDuration(dayItem.breakSec))
                    color: Util.alpha(root.fg, 0.78)
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.caption
                    elide: Text.ElideRight
                  }

                  Button {
                    id: openTasksBtn
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    text: doneTasks > 0
                      ? root.strings.t("stats.viewDayTasks").arg(Commons.I18n.formatNumber(doneTasks))
                      : root.strings.t("stats.inspectDayTasks")
                    foreground: root.fg
                    accent: root.accent
                    bordered: true
                    fontSize: Style.font.caption
                    horizontalPadding: Style.space(6)
                    verticalPadding: Style.space(2)
                    onClicked: root.openTasksForDate(dayItem.dateKey)
                  }
                }
              }
            }
          }
        }
      }
    }
  }
}
