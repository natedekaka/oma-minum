import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Oma Minum — small water reminder for the bar. Counts down to the next drink, turns urgent
// when due, and keeps a count of glasses recorded today.
// Left-click opens the details popup, right-click records a drink.
// Interval, daily goal, language, and sound can be tuned in the widget's
// shell.json entry, e.g. { "id": "oma-minum", "intervalMinutes": 45,
// "dailyGoal": 8, "language": "id", "sound": true }.
// Language "system" follows Setup > Region > Language; "id"/"en" pin this
// widget (and its spoken notifications) to that language.
BarWidget {
  id: root
  moduleName: "oma-minum"

  readonly property int intervalMinutes: clamped(setting("intervalMinutes", 60), 60, 1, 480)
  readonly property int dailyGoal: clamped(setting("dailyGoal", 8), 8, 1, 20)
  property int remainingSeconds: 3600
  property int glassesToday: 0
  property var lastDrinkAt: null
  property var lastTickAt: null
  property string countDay: ""
  property bool notified: false
  property bool popupOpen: false

  readonly property bool due: remainingSeconds <= 0
  readonly property bool opened: popupOpen
  readonly property var formatLocale: Qt.locale(Commons.I18n.formatLocale)
  // md-cup-water / md-water-alert (Nerd Fonts md- set, past U+FFFF)
  readonly property string icon: due ? "\u{F1502}" : "\u{F01AB}"
  readonly property color labelColor: due ? Commons.Color.urgent
    : (bar ? bar.barForeground : Commons.Color.foreground)
  readonly property color iconColor: due ? Commons.Color.urgent : Commons.Color.accent
  readonly property real elapsedFraction: fractionNum(1 - remainingSeconds / Math.max(1, intervalMinutes * 60))

  // This widget's own catalogs (en/id), selected by the per-widget
  // language setting rather than only the shell language.
  readonly property string languageSetting: String(setting("language", "system") || "system").toLowerCase()
  readonly property string systemLanguage: String(Commons.I18n.language || "en").split("-")[0].toLowerCase()
  readonly property string uiLanguage: (languageSetting === "id" || languageSetting === "en")
    ? languageSetting
    : (systemLanguage === "id" ? "id" : "en")
  readonly property string spokenLanguageSetting: String(setting("spokenLanguage", "system") || "system").toLowerCase()
  readonly property string spokenLanguage: (spokenLanguageSetting === "id" || spokenLanguageSetting === "en" || spokenLanguageSetting === "both")
    ? spokenLanguageSetting
    : uiLanguage
  readonly property string voiceLanguage: spokenLanguage === "en" ? "en" : "id"
  readonly property bool soundEnabled: boolSetting("sound", true)

  readonly property string i18nDir: String(Qt.resolvedUrl("i18n")).replace(/^file:\/\//, "").replace(/\/+$/, "")
  readonly property var catalogEn: parseCatalog(enFile.text)
  readonly property var catalogId: parseCatalog(idFile.text)
  readonly property var catalog: uiLanguage === "id" ? catalogId : catalogEn

  readonly property string statePath: (Quickshell.env("XDG_STATE_HOME")
    || (Quickshell.env("HOME") + "/.local/state")) + "/omarchy/oma-minum/state.json"
  property bool stateLoaded: false
  property bool stateDirty: false
  property bool savePending: false
  property double lastSpeakAt: 0

  WatchedFile { id: enFile; path: root.i18nDir + "/en.json" }
  WatchedFile { id: idFile; path: root.i18nDir + "/id.json" }
  WatchedFile {
    id: stateFile
    path: root.statePath
  }

  function clamped(value, fallback, min, max) {
    var n = Number(value)
    if (isNaN(n)) n = fallback
    return Math.max(min, Math.min(max, Math.round(n)))
  }

  onIntervalMinutesChanged: {
    var maxSec = intervalMinutes * 60
    if (remainingSeconds > maxSec)
      remainingSeconds = maxSec
    scheduleSave()
  }
  onDailyGoalChanged: scheduleSave()
  onLanguageSettingChanged: {}

  function fractionNum(n) {
    return Math.max(0, Math.min(1, n))
  }

  function alphaColor(c, a) {
    return Qt.rgba(c.r, c.g, c.b, a)
  }

  function boolSetting(name, fallback) {
    var v = setting(name, fallback)
    if (v === true || v === "true" || v === "1" || v === 1)
      return true
    if (v === false || v === "false" || v === "0" || v === 0)
      return false
    return fallback
  }

  function parseCatalog(raw) {
    try {
      var parsed = JSON.parse(raw || "{}")
      return (parsed && typeof parsed === "object" && !Array.isArray(parsed)) ? parsed : ({})
    } catch (e) {
      return ({})
    }
  }

  function pickPlural(value, count) {
    if (typeof value === "string")
      return value
    if (value && typeof value === "object") {
      if (uiLanguage === "id")
        return value.other || value.one || ""
      return count === 1 ? (value.one || value.other || "") : (value.other || value.one || "")
    }
    return ""
  }

  function tr(key, fallback) {
    var value = pickPlural(catalog[key], 2)
    if (value)
      return value
    var english = pickPlural(catalogEn[key], 2)
    if (english)
      return english
    return fallback !== undefined ? fallback : key
  }

  function trn(key, count, fallback) {
    var value = pickPlural(catalog[key], count)
    if (value)
      return value
    var english = pickPlural(catalogEn[key], count)
    if (english)
      return english
    return fallback !== undefined ? fallback : key
  }

  function spokenLine(lang, titleKey, bodyKey, bodyArg) {
    var cat = lang === "id" ? catalogId : catalogEn
    var title = pickPlural(cat[titleKey], 2) || pickPlural(catalogEn[titleKey], 2) || titleKey
    var body = pickPlural(cat[bodyKey], 2) || pickPlural(catalogEn[bodyKey], 2) || bodyKey
    if (bodyArg !== undefined)
      body = body.arg(bodyArg)
    return title + ". " + body
  }

  function spokenText(titleKey, bodyKey, bodyArg) {
    if (spokenLanguage === "both")
      return spokenLine("id", titleKey, bodyKey, bodyArg) + " " + spokenLine("en", titleKey, bodyKey, bodyArg)
    return spokenLine(spokenLanguage, titleKey, bodyKey, bodyArg)
  }

  function dayKey(date) {
    var month = String(date.getMonth() + 1)
    var day = String(date.getDate())
    if (month.length < 2) month = "0" + month
    if (day.length < 2) day = "0" + day
    return date.getFullYear() + "-" + month + "-" + day
  }

  function rollDayIfNeeded(now) {
    var key = dayKey(now)
    if (countDay !== key) {
      if (countDay !== "")
        glassesToday = 0
      countDay = key
    }
  }

  function localDigits(text) {
    return String(text).split("").map(function (d) {
      return Commons.I18n.formatNumber(d)
    }).join("")
  }

  function pad2(n) {
    var s = String(n)
    return localDigits(s.length < 2 ? "0" + s : s)
  }

  // Short bar label: "45 min" normally, "9:41" under ten minutes, then due.
  function remainingLabel() {
    if (due)
      return tr("water.due")
    if (remainingSeconds > 600)
      return tr("water.inMinutes").arg(Commons.I18n.formatNumber(Math.ceil(remainingSeconds / 60)))
    return countdownText()
  }

  function countdownText() {
    if (due)
      return tr("water.due")
    var mins = Math.floor(remainingSeconds / 60)
    var secs = remainingSeconds % 60
    return tr("water.countdown").arg(localDigits(mins)).arg(pad2(secs))
  }

  function tooltipText() {
    return tr("water.tooltip").arg(countdownText())
  }

  function markDrank() {
    rollDayIfNeeded(new Date())
    glassesToday++
    lastDrinkAt = new Date()
    lastTickAt = lastDrinkAt
    remainingSeconds = intervalMinutes * 60
    notified = false
    popupOpen = false
    if (glassesToday === dailyGoal) {
      Util.execArgv(["omarchy-notification-send", "-g", "\u{F01AB}",
        tr("water.goalTitle"), tr("water.goalBody")])
      speak(spokenText("water.goalTitle", "water.goalBody"))
    } else {
      speak(spokenText("water.drankTitle", "water.drankBody", Commons.I18n.formatNumber(intervalMinutes)))
    }
    scheduleSave()
  }

  function undoLastDrink() {
    if (glassesToday <= 0)
      return
    rollDayIfNeeded(new Date())
    glassesToday = Math.max(0, glassesToday - 1)
    lastDrinkAt = null
    lastTickAt = new Date()
    remainingSeconds = intervalMinutes * 60
    notified = false
    Util.execArgv(["omarchy-notification-send", "-g", "\u{F01AB}",
      tr("water.undoTitle"), tr("water.undoBody")])
    scheduleSave()
  }

  function snooze(minutes) {
    var mins = clamped(minutes, 5, 1, 60)
    remainingSeconds = mins * 60
    lastTickAt = new Date()
    notified = false
    Util.execArgv(["omarchy-notification-send", "-g", "\u{F01AB}",
      tr("water.snoozedTitle"), tr("water.snoozedBody").arg(Commons.I18n.formatNumber(mins))])
    scheduleSave()
  }

  function notifyDue(lateMinutes) {
    if (notified)
      return
    notified = true
    var body = (lateMinutes && lateMinutes >= 5)
      ? tr("water.lateNotifyBody").arg(Commons.I18n.formatNumber(lateMinutes))
      : tr("water.notifyBody")
    Util.execArgv(["omarchy-notification-send", "-g", "\u{F01AB}", "-u", "normal",
      tr("water.notifyTitle"), body])
    speak(spokenText("water.notifyTitle", (lateMinutes && lateMinutes >= 5) ? "water.lateNotifyBody" : "water.notifyBody",
      (lateMinutes && lateMinutes >= 5) ? Commons.I18n.formatNumber(lateMinutes) : undefined))
  }

  // Voice notification, local only: Omarchy voice model first (once set
  // up), then a local espeak if present. Nothing is sent to a network
  // service. The text is passed as a positional argument, never
  // interpolated into the script; the words come from our own catalogs.
  function speak(text) {
    if (!soundEnabled || text === "")
      return
    var now = Date.now()
    if (now - lastSpeakAt < 4000)
      return
    lastSpeakAt = now
    var script =
      't="$1"; lang="$2"; ' +
      'if command -v omarchy-voice >/dev/null 2>&1; then omarchy-voice say "$t" >/dev/null 2>&1 && exit 0; fi; ' +
      'if command -v espeak-ng >/dev/null 2>&1; then exec espeak-ng -v "$lang" -s 165 "$t"; fi; ' +
      'if command -v espeak >/dev/null 2>&1; then exec espeak -v "$lang" -s 165 "$t"; fi'
    Util.execArgv(["bash", "-c", script, "bash", text, voiceLanguage])
  }

  function close() { popupOpen = false }

  function scheduleSave() {
    if (!stateLoaded)
      return
    stateDirty = true
    saveTimer.restart()
  }

  function flushSave() {
    if (!stateLoaded || !stateDirty || saveProcess.running) {
      if (stateDirty && saveProcess.running)
        savePending = true
      return
    }
    var payload = JSON.stringify({
      version: 1,
      countDay: countDay,
      glassesToday: glassesToday,
      lastDrinkAt: lastDrinkAt ? lastDrinkAt.toISOString() : null,
      remainingSeconds: remainingSeconds,
      notified: notified,
      lastTickAt: lastTickAt ? lastTickAt.toISOString() : null,
      savedAt: (new Date()).toISOString()
    })
    saveProcess.payload = payload
    saveProcess.command = ["bash", "-c",
      "set -e; dir=$(dirname \"$1\"); mkdir -p \"$dir\"; tmp=$(mktemp \"$dir/.state.XXXXXX\"); printf '%s' \"$2\" > \"$tmp\"; mv -f \"$tmp\" \"$1\"",
      "bash", statePath, payload]
    stateDirty = false
    saveProcess.running = true
  }

  function loadState() {
    var raw = String(stateFile.text || "").trim()
    if (!raw) {
      remainingSeconds = intervalMinutes * 60
      lastTickAt = new Date()
      rollDayIfNeeded(lastTickAt)
      stateLoaded = true
      scheduleSave()
      return
    }
    try {
      var st = JSON.parse(raw)
      var now = new Date()
      var key = dayKey(now)
      countDay = (typeof st.countDay === "string" && st.countDay) ? st.countDay : key
      glassesToday = Math.max(0, Math.round(Number(st.glassesToday || 0)))
      notified = st.notified === true
      lastDrinkAt = st.lastDrinkAt ? new Date(st.lastDrinkAt) : null
      if (lastDrinkAt && isNaN(lastDrinkAt.getTime())) lastDrinkAt = null
      var savedTick = st.lastTickAt ? new Date(st.lastTickAt) : (st.savedAt ? new Date(st.savedAt) : null)
      if (savedTick && isNaN(savedTick.getTime())) savedTick = null
      var rem = Number(st.remainingSeconds)
      if (isNaN(rem)) rem = intervalMinutes * 60
      rem = Math.max(0, Math.round(rem))
      rollDayIfNeeded(now)
      if (countDay === key && savedTick) {
        var elapsed = Math.floor((now.getTime() - savedTick.getTime()) / 1000)
        if (elapsed > 0) rem = Math.max(0, rem - elapsed)
      } else if (countDay !== key) {
        glassesToday = 0
        rem = intervalMinutes * 60
        notified = false
        countDay = key
      }
      remainingSeconds = Math.min(rem, intervalMinutes * 60)
      lastTickAt = now
      stateLoaded = true
      // catch-up notification after restore (e.g. shell restart / wake)
      if (remainingSeconds <= 0 && !notified) {
        var lateMin = savedTick ? Math.floor((now.getTime() - savedTick.getTime()) / 60000) : 0
        notifyDue(lateMin)
      }
      scheduleSave()
    } catch (e) {
      remainingSeconds = intervalMinutes * 60
      lastTickAt = new Date()
      rollDayIfNeeded(lastTickAt)
      stateLoaded = true
      scheduleSave()
    }
  }

  Component.onCompleted: {
    // WatchedFile will trigger loadState() via onLoaded/onLoadFailed.
    // Fallback in case neither fires (e.g. missing path handling differs).
    startupLoadTimer.start()
  }

  Timer {
    id: startupLoadTimer
    interval: 300
    repeat: false
    onTriggered: if (!root.stateLoaded) root.loadState()
  }

  // Subtract real elapsed seconds each tick, so sleep/suspend time counts
  // instead of freezing the countdown.
  Timer {
    interval: 1000
    running: true
    repeat: true
    onTriggered: {
      var now = new Date()
      root.rollDayIfNeeded(now)
      var lateMin = 0
      if (root.lastTickAt) {
        var elapsed = Math.floor((now.getTime() - root.lastTickAt.getTime()) / 1000)
        if (elapsed > 0) {
          var before = root.remainingSeconds
          root.remainingSeconds = Math.max(0, root.remainingSeconds - elapsed)
          if (before > 0 && root.remainingSeconds <= 0)
            lateMin = Math.floor(Math.max(0, elapsed - before) / 60)
        }
      }
      root.lastTickAt = now
      if (root.remainingSeconds <= 0)
        root.notifyDue(lateMin)
      // persist periodically (every ~30s) and on due transition
      if (root.stateLoaded && (root.remainingSeconds % 30 === 0 || root.remainingSeconds === 0))
        root.scheduleSave()
    }
  }

  Timer {
    id: saveTimer
    interval: 400
    repeat: false
    onTriggered: root.flushSave()
  }

  Process {
    id: saveProcess
    property string payload: ""
    command: []
    onExited: function(exitCode) {
      if (root.savePending || root.stateDirty) {
        root.savePending = false
        root.stateDirty = true
        saveTimer.restart()
      }
    }
  }

  implicitWidth: row.implicitWidth + Style.space(14)
  implicitHeight: barSize

  Column {
    anchors.centerIn: parent
    spacing: Style.space(2)

    Row {
      id: row
      spacing: Style.space(6)

      Text {
        textFormat: Text.PlainText
        anchors.verticalCenter: parent.verticalCenter
        text: root.icon
        color: root.iconColor
        font.family: root.bar ? root.bar.fontFamily : Style.font.family
        font.pixelSize: Style.font.body
      }

      Text {
        textFormat: Text.PlainText
        anchors.verticalCenter: parent.verticalCenter
        visible: !root.vertical
        text: root.remainingLabel()
        color: root.labelColor
        font.family: root.bar ? root.bar.fontFamily : Style.font.family
        font.pixelSize: Style.font.body
      }
    }

    Rectangle {
      width: row.implicitWidth
      height: Style.space(3)
      radius: height / 2
      visible: !root.vertical
      color: root.alphaColor(root.bar ? root.bar.barForeground : Commons.Color.foreground, 0.22)

      Rectangle {
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: parent.width * root.elapsedFraction
        radius: parent.radius
        color: root.due ? Commons.Color.urgent : Commons.Color.accent
      }
    }
  }

  MouseArea {
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton

    onEntered: if (root.bar) root.bar.showTooltip(root, root.tooltipText())
    onExited: if (root.bar) root.bar.hideTooltip(root)
    onClicked: function (mouse) {
      if (root.bar) root.bar.hideTooltip(root)
      if (mouse.button === Qt.RightButton)
        root.markDrank()
      else
        root.popupOpen = !root.popupOpen
    }
  }

  PopupCard {
    id: popup
    anchorItem: root
    bar: root.bar
    owner: root
    open: root.popupOpen
    contentWidth: popup.fittedContentWidth(Style.space(320))
    contentHeight: popup.fittedContentHeight(column.implicitHeight)

    Column {
      id: column
      width: parent.width
      spacing: Style.space(12)

      Row {
        spacing: Style.space(10)
        width: parent.width

        BorderSurface {
          width: Style.space(56)
          height: Style.space(56)
          radius: Style.spacing.labelGap
          color: Style.normalFillFor(root.bar ? root.bar.foreground : Commons.Color.foreground, Commons.Color.accent)
          borderSpec: Border.controlSpec("normal", root.bar ? root.bar.foreground : Commons.Color.foreground, Commons.Color.accent)

          Text {
            textFormat: Text.PlainText
            anchors.centerIn: parent
            text: root.icon
            color: root.iconColor
            font.family: root.bar ? root.bar.fontFamily : Style.font.family
            font.pixelSize: Style.font.displayLarge
          }
        }

        Column {
          spacing: Style.space(4)
          width: parent.width - Style.space(66)

          Text {
            textFormat: Text.PlainText
            width: parent.width
            text: tr("water.title")
            color: Commons.Color.popups.text
            font.family: Style.font.family
            font.pixelSize: Style.font.subtitle
            font.bold: true
            elide: Text.ElideRight
          }

          Text {
            textFormat: Text.PlainText
            width: parent.width
            text: root.countdownText()
            color: root.due ? Commons.Color.urgent : Commons.Color.popups.text
            font.family: Style.font.family
            font.pixelSize: Style.font.body
            font.bold: root.due
          }
        }
      }

      Rectangle {
        width: parent.width
        height: Style.space(6)
        radius: height / 2
        color: root.alphaColor(Commons.Color.popups.text, 0.18)

        Rectangle {
          anchors.left: parent.left
          anchors.top: parent.top
          anchors.bottom: parent.bottom
          width: parent.width * root.elapsedFraction
          radius: parent.radius
          color: root.due ? Commons.Color.urgent : Commons.Color.accent
        }
      }

      Column {
        spacing: Style.space(6)
        width: parent.width

        Row {
          spacing: Style.space(4)
          visible: root.dailyGoal <= 12

          Repeater {
            model: root.dailyGoal

            Text {
              required property int index
              textFormat: Text.PlainText
              text: index < root.glassesToday ? "\u{F01AB}" : "\u{F130F}"
              color: index < root.glassesToday ? Commons.Color.accent
                : root.alphaColor(Commons.Color.popups.text, 0.35)
              font.family: root.bar ? root.bar.fontFamily : Style.font.family
              font.pixelSize: Style.font.body
            }
          }
        }

        Text {
          textFormat: Text.PlainText
          width: parent.width
          text: trn("water.glasses", root.glassesToday)
            .arg(Commons.I18n.formatNumber(root.glassesToday))
            .arg(Commons.I18n.formatNumber(root.dailyGoal))
          color: root.glassesToday >= root.dailyGoal ? Commons.Color.accent : Commons.Color.popups.text
          font.family: Style.font.family
          font.pixelSize: Style.font.body
        }
      }

      Text {
        textFormat: Text.PlainText
        width: parent.width
        text: root.lastDrinkAt
          ? tr("water.lastDrank").arg(root.lastDrinkAt.toLocaleString(root.formatLocale, "HH:mm"))
          : tr("water.never")
        color: Qt.darker(Commons.Color.popups.text, 1.5)
        font.family: Style.font.family
        font.pixelSize: Style.font.bodySmall
      }

      Button {
        width: parent.width
        iconText: "\u{F01AB}"
        text: tr("water.drankButton")
        foreground: Commons.Color.popups.text
        horizontalPadding: Style.spacing.controlPaddingX
        verticalPadding: Style.spacing.controlPaddingY
        onClicked: root.markDrank()
      }

      Row {
        width: parent.width
        spacing: Style.space(8)

        Button {
          width: (parent.width - parent.spacing) / 2
          iconText: "\u{F0954}"
          text: tr("water.snoozeButton")
          foreground: Commons.Color.popups.text
          horizontalPadding: Style.spacing.controlPaddingX
          verticalPadding: Style.spacing.controlPaddingY
          onClicked: root.snooze(5)
        }

        Button {
          width: (parent.width - parent.spacing) / 2
          iconText: "\u{F054C}"
          text: tr("water.undoButton")
          enabled: root.glassesToday > 0
          foreground: Commons.Color.popups.text
          horizontalPadding: Style.spacing.controlPaddingX
          verticalPadding: Style.spacing.controlPaddingY
          onClicked: root.undoLastDrink()
        }
      }
    }
  }
}
