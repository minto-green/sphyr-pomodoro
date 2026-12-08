import QtQuick
import QtQuick.Controls
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "PomoModel.js" as Pomo

// Taskpad tab for sphyr.pomodoro: daily task creation & completion, tagged
// categories, historical day-by-day lookback, and past-30-days Canvas pie chart.
Column {
  id: root

  required property bool ready
  required property var pomo
  required property color fg
  required property color accent
  required property string fontFamily
  required property var labelLocale
  required property var strings
  required property var tasksMap
  required property int tasksRevision
  required property var savedTags
  required property string currentDayKey

  property string selectedDateKey: Pomo.todayKey()
  property string selectedTag: "Study"
  property bool customTagOpen: false
  property bool manageTags: false
  property string activePieTag: ""

  readonly property bool isToday: selectedDateKey === currentDayKey
  readonly property string yesterdayKey: {
    var d = Pomo.parseDateKey(currentDayKey) || new Date()
    return Pomo.todayKey(Pomo.shiftDate(d, -1))
  }

  readonly property var daySummary: {
    var _rev = root.tasksRevision
    return Pomo.dayTaskSummary(root.tasksMap, root.selectedDateKey)
  }

  readonly property int carryOverCount: {
    var _rev = root.tasksRevision
    if (!root.isToday) return 0
    return Pomo.dayTaskSummary(root.tasksMap, root.yesterdayKey).pending
  }

  readonly property var availableTags: {
    var _rev = root.tasksRevision
    var tags = Pomo.recentTaskTags(root.tasksMap, Pomo.parseDateKey(root.currentDayKey) || new Date(), 30, root.savedTags)
    if (!Array.isArray(root.savedTags) && root.selectedTag) {
      var selLow = String(root.selectedTag || "").toLowerCase()
      var found = false
      for (var i = 0; i < tags.length; i++) {
        if (tags[i].toLowerCase() === selLow) {
          found = true
          break
        }
      }
      if (!found) tags.push(root.selectedTag)
    }
    return tags
  }

  function removeTagChoice(tagName) {
    if (!root.ready) return
    var nextList = Pomo.removeSavedTag(root.savedTags, root.tasksMap, tagName, new Date(), 30)
    root.pomo.removeSavedTag(tagName)
    if (String(root.selectedTag || "").toLowerCase() === String(tagName || "").toLowerCase()) {
      root.selectedTag = nextList.length > 0 ? nextList[0] : ""
    }
    if (nextList.length === 0) root.manageTags = false
  }

  readonly property var pieData: {
    var _rev = root.tasksRevision
    return Pomo.monthlyTagPie(root.tasksMap, Pomo.parseDateKey(root.currentDayKey) || new Date(), 30)
  }

  onPieDataChanged: {
    if (activePieTag) {
      var stillExists = false
      for (var i = 0; i < pieData.slices.length; i++) {
        if (pieData.slices[i].tag === activePieTag) {
          stillExists = true
          break
        }
      }
      if (!stillExists) activePieTag = ""
    }
    pieCanvas.requestPaint()
  }
  onActivePieTagChanged: pieCanvas.requestPaint()

  function stepDate(delta) {
    var dt = Pomo.parseDateKey(selectedDateKey) || new Date()
    var nextDt = Pomo.shiftDate(dt, delta)
    var nextKey = Pomo.todayKey(nextDt)
    if (delta > 0 && nextKey > currentDayKey) return
    selectedDateKey = nextKey
  }

  function formatDateHeader(dateKey) {
    var dt = Pomo.parseDateKey(dateKey)
    if (!dt) return dateKey
    var label = dt.toLocaleDateString(root.labelLocale, "ddd, MMM d")
    return dateKey === root.currentDayKey ? (root.strings.t("tasks.today") + " · " + label) : label
  }

  function submitTask() {
    var txt = taskInput.text.trim()
    if (!txt || !root.ready) return
    var tag = customTagOpen && customTagInput.text.trim() ? customTagInput.text.trim() : root.selectedTag
    if (customTagOpen && customTagInput.text.trim()) {
      root.selectedTag = Pomo.normalizeTag(customTagInput.text.trim())
      customTagInput.text = ""
      customTagOpen = false
    }
    root.pomo.addTask(txt, tag, root.selectedDateKey)
    taskInput.text = ""
  }

  function commitCustomTag() {
    var clean = Pomo.normalizeTag(customTagInput.text)
    if (!clean) return
    if (root.ready) root.pomo.addSavedTag(clean)
    root.selectedTag = clean
    customTagInput.text = ""
    root.customTagOpen = false
    Qt.callLater(function() { taskInput.forceActiveFocus() })
  }

  function cycleTaskTag(taskId, currentTag) {
    if (!root.ready) return
    var tags = root.availableTags
    if (!tags || tags.length === 0) return
    var idx = -1
    var low = String(currentTag || "").toLowerCase()
    for (var i = 0; i < tags.length; i++) {
      if (tags[i].toLowerCase() === low) {
        idx = i
        break
      }
    }
    var nextTag = tags[(idx + 1) % tags.length]
    root.pomo.updateTaskTag(root.selectedDateKey, taskId, nextTag)
  }

  spacing: Style.space(8)

  // ---- 1. Date Lookback Navigator
  Item {
    width: parent.width
    height: Math.max(prevDayBtn.implicitHeight, taskProgressText.implicitHeight)

    Row {
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
      spacing: Style.space(5)

      Button {
        id: prevDayBtn
        anchors.verticalCenter: parent.verticalCenter
        iconText: "󰅁"
        foreground: root.fg
        accent: root.accent
        bordered: true
        iconSize: Style.font.bodySmall
        horizontalPadding: Style.space(6)
        verticalPadding: Style.space(3)
        onClicked: root.stepDate(-1)
      }

      Text {
        textFormat: Text.PlainText
        anchors.verticalCenter: parent.verticalCenter
        text: root.formatDateHeader(root.selectedDateKey)
        color: root.fg
        font.family: root.fontFamily
        font.pixelSize: Style.font.body
        font.bold: true
      }

      Button {
        anchors.verticalCenter: parent.verticalCenter
        iconText: "󰅂"
        enabled: !root.isToday
        opacity: enabled ? 1 : 0.35
        foreground: root.fg
        accent: root.accent
        bordered: true
        iconSize: Style.font.bodySmall
        horizontalPadding: Style.space(6)
        verticalPadding: Style.space(3)
        onClicked: root.stepDate(1)
      }

      Button {
        anchors.verticalCenter: parent.verticalCenter
        visible: !root.isToday
        text: root.strings.t("tasks.today")
        foreground: root.fg
        accent: root.accent
        bordered: true
        selected: true
        fontSize: Style.font.bodySmall
        horizontalPadding: Style.space(7)
        verticalPadding: Style.space(2)
        onClicked: root.selectedDateKey = root.currentDayKey
      }
    }

    Text {
      id: taskProgressText
      textFormat: Text.PlainText
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      text: root.strings.t("tasks.progress")
        .arg(Commons.I18n.formatNumber(root.daySummary.done))
        .arg(Commons.I18n.formatNumber(root.daySummary.total))
      color: root.daySummary.total > 0 && root.daySummary.done === root.daySummary.total
        ? root.accent : Util.alpha(root.fg, 0.68)
      font.family: root.fontFamily
      font.pixelSize: Style.font.bodySmall
      font.bold: root.daySummary.done > 0
    }
  }

  // ---- 2. Daily Composer & Tag Bar (shown on Today)
  Column {
    visible: root.isToday
    width: parent.width
    spacing: Style.space(6)

    Row {
      width: parent.width
      spacing: Style.space(5)

      TextField {
        id: taskInput
        width: parent.width - addTaskBtn.width - Style.space(5)
        verticalPadding: Style.space(6)
        font.pixelSize: Style.font.body
        placeholderText: root.strings.t("tasks.placeholder")
        foreground: root.fg
        accent: root.accent
        onAccepted: root.submitTask()
      }

      Button {
        id: addTaskBtn
        anchors.verticalCenter: parent.verticalCenter
        iconText: "󰐕"
        text: root.strings.t("tasks.add")
        foreground: root.fg
        accent: root.accent
        bordered: true
        selected: taskInput.text.trim() !== ""
        enabled: taskInput.text.trim() !== ""
        opacity: enabled ? 1 : 0.45
        fontSize: Style.font.bodySmall
        iconSize: Style.font.bodySmall
        horizontalPadding: Style.space(9)
        verticalPadding: Style.space(6)
        onClicked: root.submitTask()
      }
    }

    // Tag chips + inline custom tag add / remove controls
    Flow {
      width: parent.width
      spacing: Style.space(4)

      Repeater {
        model: root.availableTags
        Button {
          required property string modelData
          readonly property string tagName: modelData
          readonly property color tColor: Pomo.tagColor(tagName)
          readonly property bool isSelected: !root.manageTags && root.selectedTag.toLowerCase() === tagName.toLowerCase()

          text: root.manageTags ? ("#" + tagName + " ×") : ("#" + tagName)
          tooltipText: root.manageTags
            ? root.strings.t("tasks.tagChipRemoveTooltip").arg(tagName)
            : root.strings.t("tasks.tagChipTooltip")
          foreground: root.manageTags ? Commons.Color.urgent : (isSelected ? tColor : Util.alpha(root.fg, 0.82))
          accent: root.manageTags ? Commons.Color.urgent : tColor
          bordered: true
          selected: isSelected || root.manageTags
          opacity: (isSelected || root.manageTags) ? 1.0 : 0.78
          fontSize: Style.font.caption
          horizontalPadding: Style.space(7)
          verticalPadding: Style.space(3)
          onClicked: {
            if (root.manageTags) root.removeTagChoice(tagName)
            else {
              root.selectedTag = (isSelected ? "" : tagName)
              root.customTagOpen = false
            }
          }
          onRightClicked: root.removeTagChoice(tagName)
        }
      }

      Button {
        text: root.customTagOpen ? "×" : "+ #"
        tooltipText: root.strings.t("tasks.addTagBtnTooltip")
        foreground: root.fg
        accent: root.accent
        bordered: true
        selected: root.customTagOpen
        fontSize: Style.font.caption
        horizontalPadding: Style.space(7)
        verticalPadding: Style.space(3)
        onClicked: {
          root.manageTags = false
          root.customTagOpen = !root.customTagOpen
          if (root.customTagOpen) Qt.callLater(function() { customTagInput.forceActiveFocus() })
        }
      }

      Button {
        visible: root.availableTags.length > 0
        text: root.manageTags ? root.strings.t("tasks.removeTagsDone") : "- #"
        tooltipText: root.strings.t("tasks.removeTagsTooltip")
        foreground: root.manageTags ? Commons.Color.urgent : Util.alpha(root.fg, 0.8)
        accent: root.manageTags ? Commons.Color.urgent : root.accent
        bordered: true
        selected: root.manageTags
        fontSize: Style.font.caption
        horizontalPadding: Style.space(7)
        verticalPadding: Style.space(3)
        onClicked: {
          root.customTagOpen = false
          root.manageTags = !root.manageTags
        }
      }
    }

    TextField {
      id: customTagInput
      visible: root.customTagOpen
      width: parent.width
      verticalPadding: Style.space(4)
      font.pixelSize: Style.font.bodySmall
      placeholderText: root.strings.t("tasks.tagPlaceholder")
      foreground: root.fg
      accent: root.accent
      onAccepted: root.commitCustomTag()
    }

    Button {
      visible: root.carryOverCount > 0
      width: parent.width
      iconText: "󰑖"
      text: root.strings.t("tasks.carryOver").arg(Commons.I18n.formatNumber(root.carryOverCount))
      foreground: root.fg
      accent: root.accent
      bordered: true
      fontSize: Style.font.bodySmall
      iconSize: Style.font.bodySmall
      verticalPadding: Style.space(4)
      onClicked: if (root.ready) root.pomo.carryOverTasks(root.yesterdayKey)
    }
  }

  // ---- 3. Task Checklist / Day Review List
  Text {
    visible: root.daySummary.total === 0
    width: parent.width
    textFormat: Text.PlainText
    horizontalAlignment: Text.AlignHCenter
    topPadding: Style.space(10)
    bottomPadding: Style.space(10)
    text: root.isToday
      ? root.strings.t("tasks.emptyToday")
      : root.strings.t("tasks.emptyDay").arg(root.formatDateHeader(root.selectedDateKey))
    color: Util.alpha(root.fg, 0.45)
    font.family: root.fontFamily
    font.pixelSize: Style.font.bodySmall
  }

  Flickable {
    visible: root.daySummary.total > 0
    width: parent.width
    height: Math.min(Style.space(172), taskRowsCol.implicitHeight)
    contentWidth: width
    contentHeight: taskRowsCol.implicitHeight
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

    Column {
      id: taskRowsCol
      width: parent.width
      spacing: Style.space(5)

      Repeater {
        model: root.daySummary.items
        BorderSurface {
          required property var modelData
          readonly property var taskItem: modelData
          readonly property bool hasTag: String(taskItem.tag || "") !== ""
          readonly property color itemTagColor: hasTag ? Pomo.tagColor(taskItem.tag) : root.fg

          width: taskRowsCol.width
          height: Math.max(Style.space(34), titleLabel.implicitHeight + Style.space(12))
          radius: Style.cornerRadius
          color: taskItem.done ? Util.alpha(root.fg, 0.025) : Util.alpha(root.fg, 0.05)
          borderSpec: Border.controlSpec(taskItem.done ? "normal" : "selected", root.fg, (taskItem.done || !hasTag) ? root.fg : itemTagColor)

          Item {
            anchors.fill: parent
            anchors.leftMargin: Style.space(6)
            anchors.rightMargin: Style.space(6)

            Button {
              id: checkBtn
              anchors.left: parent.left
              anchors.verticalCenter: parent.verticalCenter
              iconText: taskItem.done ? "󰄲" : "󰄱"
              foreground: taskItem.done ? itemTagColor : root.fg
              accent: itemTagColor
              bordered: false
              iconSize: Style.font.title
              horizontalPadding: Style.space(4)
              verticalPadding: Style.space(2)
              onClicked: if (root.ready) root.pomo.toggleTask(root.selectedDateKey, taskItem.id)
            }

            Text {
              id: titleLabel
              anchors.left: checkBtn.right
              anchors.leftMargin: Style.space(5)
              anchors.right: tagBtn.left
              anchors.rightMargin: Style.space(6)
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              text: taskItem.title
              color: taskItem.done ? Util.alpha(root.fg, 0.45) : root.fg
              font.family: root.fontFamily
              font.pixelSize: Style.font.subtitle
              font.strikeout: taskItem.done
              elide: Text.ElideRight
            }

            Button {
              id: tagBtn
              anchors.right: delBtn.left
              anchors.rightMargin: Style.space(4)
              anchors.verticalCenter: parent.verticalCenter
              text: hasTag ? ("#" + taskItem.tag) : root.strings.t("tasks.noTag")
              tooltipText: root.strings.t("tasks.cycleTagTooltip")
              foreground: hasTag ? itemTagColor : Util.alpha(root.fg, 0.48)
              accent: itemTagColor
              bordered: true
              selected: hasTag
              opacity: hasTag ? 1.0 : 0.65
              fontSize: Style.font.caption
              horizontalPadding: Style.space(6)
              verticalPadding: Style.space(2)
              onClicked: root.cycleTaskTag(taskItem.id, taskItem.tag)
              onRightClicked: if (root.ready && hasTag) root.pomo.updateTaskTag(root.selectedDateKey, taskItem.id, "")
            }

            Button {
              id: delBtn
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              iconText: "󰅖"
              tooltipText: root.strings.t("tasks.deleteTooltip")
              foreground: Util.alpha(root.fg, 0.5)
              accent: root.accent
              bordered: false
              iconSize: Style.font.bodySmall
              horizontalPadding: Style.space(3)
              verticalPadding: Style.space(2)
              onClicked: if (root.ready) root.pomo.deleteTask(root.selectedDateKey, taskItem.id)
            }
          }
        }
      }
    }
  }

  PanelSeparator { width: parent.width; foreground: root.fg }

  // ---- 4. Past 30 Days Pie Graph by Tag
  BorderSurface {
    width: parent.width
    height: pieSectionCol.implicitHeight + Style.space(14)
    radius: Style.cornerRadius
    color: Util.alpha(root.fg, 0.035)
    borderSpec: Border.controlSpec("normal", root.fg, root.accent)

    Column {
      id: pieSectionCol
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      anchors.leftMargin: Style.space(10)
      anchors.rightMargin: Style.space(10)
      spacing: Style.space(6)

      Item {
        width: parent.width
        height: pieTitleText.implicitHeight

        Text {
          id: pieTitleText
          textFormat: Text.PlainText
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          text: root.strings.t("tasks.pieTitle")
          color: Util.alpha(root.fg, 0.72)
          font.family: root.fontFamily
          font.pixelSize: Style.font.bodySmall
          font.bold: true
        }

        Text {
          textFormat: Text.PlainText
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          visible: root.pieData.totalDone > 0
          text: root.strings.t("tasks.pieTotal").arg(Commons.I18n.formatNumber(root.pieData.totalDone))
          color: root.accent
          font.family: root.fontFamily
          font.pixelSize: Style.font.bodySmall
          font.bold: true
        }
      }

      Text {
        visible: root.pieData.totalDone === 0
        width: parent.width
        textFormat: Text.PlainText
        horizontalAlignment: Text.AlignHCenter
        topPadding: Style.space(8)
        bottomPadding: Style.space(8)
        text: root.strings.t("tasks.pieEmpty")
        color: Util.alpha(root.fg, 0.45)
        font.family: root.fontFamily
        font.pixelSize: Style.font.bodySmall
      }

      Row {
        visible: root.pieData.totalDone > 0
        width: parent.width
        spacing: Style.space(14)

        Item {
          width: Style.space(124)
          height: width

          Canvas {
            id: pieCanvas
            anchors.fill: parent
            onPaint: {
              var ctx = getContext("2d")
              ctx.reset()
              var w = width
              var h = height
              var cx = w / 2
              var cy = h / 2
              var outerR = Math.min(w, h) / 2 - 4
              var innerR = outerR * 0.56
              var slices = root.pieData.slices || []
              if (slices.length === 0) return

              ctx.save()
              for (var i = 0; i < slices.length; i++) {
                var s = slices[i]
                var isFocusSlice = root.activePieTag === s.tag
                var r = isFocusSlice ? outerR + 3 : outerR
                ctx.beginPath()
                ctx.moveTo(cx, cy)
                ctx.arc(cx, cy, r, s.startAngle, s.endAngle, false)
                ctx.closePath()
                ctx.fillStyle = s.color
                ctx.globalAlpha = (!root.activePieTag || isFocusSlice) ? 0.95 : 0.38
                ctx.fill()

                if (slices.length > 1) {
                  ctx.strokeStyle = Commons.Color.popups.background
                  ctx.lineWidth = 1.5
                  ctx.globalAlpha = 1
                  ctx.stroke()
                }
              }

              // Punch center donut hole
              ctx.globalCompositeOperation = "destination-out"
              ctx.beginPath()
              ctx.arc(cx, cy, innerR, 0, Math.PI * 2, false)
              ctx.fill()
              ctx.restore()
            }
          }

          Column {
            anchors.centerIn: parent
            spacing: 0
            readonly property var activeSlice: {
              if (!root.activePieTag) return null
              var list = root.pieData.slices || []
              for (var i = 0; i < list.length; i++) {
                if (list[i].tag === root.activePieTag) return list[i]
              }
              return null
            }

            Text {
              anchors.horizontalCenter: parent.horizontalCenter
              textFormat: Text.PlainText
              text: parent.activeSlice
                ? (parent.activeSlice.pct + "%")
                : Commons.I18n.formatNumber(root.pieData.totalDone)
              color: parent.activeSlice ? parent.activeSlice.color : root.fg
              font.family: root.fontFamily
              font.pixelSize: Style.font.title
              font.bold: true
            }
            Text {
              anchors.horizontalCenter: parent.horizontalCenter
              textFormat: Text.PlainText
              text: parent.activeSlice ? parent.activeSlice.tag : "30d"
              color: Util.alpha(root.fg, 0.58)
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
            }
          }
        }

        Column {
          width: parent.width - Style.space(124) - Style.space(14)
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(5)

          Repeater {
            model: root.pieData.slices.slice(0, 6)
            Item {
              required property var modelData
              readonly property var slice: modelData
              readonly property bool isHot: root.activePieTag === slice.tag

              width: parent.width
              height: Math.max(Style.space(18), legendTagText.implicitHeight + Style.space(3))

              Rectangle {
                anchors.fill: parent
                radius: Style.space(3)
                color: isHot ? Util.alpha(slice.color, 0.16) : "transparent"
              }

              Rectangle {
                id: swatch
                anchors.left: parent.left
                anchors.leftMargin: Style.space(4)
                anchors.verticalCenter: parent.verticalCenter
                width: Style.space(9)
                height: width
                radius: width / 2
                color: slice.color
              }

              Text {
                id: legendTagText
                anchors.left: swatch.right
                anchors.leftMargin: Style.space(6)
                anchors.right: legendPctText.left
                anchors.rightMargin: Style.space(6)
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: slice.tag
                color: isHot ? root.fg : Util.alpha(root.fg, 0.85)
                font.family: root.fontFamily
                font.pixelSize: Style.font.bodySmall
                font.bold: isHot
                elide: Text.ElideRight
              }

              Text {
                id: legendPctText
                anchors.right: parent.right
                anchors.rightMargin: Style.space(4)
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: slice.count + " (" + slice.pct + "%)"
                color: Util.alpha(root.fg, 0.65)
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
              }

              MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onEntered: root.activePieTag = slice.tag
                onExited: if (root.activePieTag === slice.tag) root.activePieTag = ""
                onClicked: root.activePieTag = (root.activePieTag === slice.tag ? "" : slice.tag)
              }
            }
          }
        }
      }
    }
  }
}
