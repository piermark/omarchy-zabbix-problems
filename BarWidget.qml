import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

BarWidget {
  id: root
  moduleName: "community.zabbix-problems"

  // Never zeros when the server could not be read: that would look like all clear.
  readonly property string label: !healthy ? "\uf071 Zabbix"
    : lastUpdated === "" ? "…" : [disaster, high, average, warning].join("/")
  property bool stopped: false
  property string statusKey: "notRefreshed"  // translation key of the status line
  property string statusArg: ""               // the helper's own message, for keys that show it
  readonly property string status: statusArg ? strings.t(statusKey).arg(statusArg) : strings.t(statusKey)

  // The helper reports in English; show its message in the interface language.
  function helperStatus(message, fallbackKey) {
    var known = {
      "Zabbix Problems": "title",
      "Zabbix API error": "status.apiError",
      "Zabbix is not configured": "status.notConfigured",
      "Could not read the Zabbix version": "status.noVersion",
      "Zabbix API request failed": "status.apiFailed",
      "Could not load the problem list": "status.noList",
      "ZABBIX_API_TOKEN must not contain newlines": "status.tokenNewline",
      "ZABBIX_URL must use https: over http the token crosses the network in the clear (set ZABBIX_ALLOW_HTTP=1 to allow it)": "status.https",
      "ZABBIX_URL must start with https:// (or http:// for localhost or with ZABBIX_ALLOW_HTTP=1)": "status.scheme"
    }
    statusArg = ""
    if (known[message]) { statusKey = known[message]; return }
    var m
    if ((m = /^Refusing (.*): it is not owned by you$/.exec(message))) { statusKey = "status.notOwned"; statusArg = m[1]; return }
    if ((m = /^Refusing (.*): others can write it; run chmod 600 on it$/.exec(message))) { statusKey = "status.writable"; statusArg = m[1]; return }
    if ((m = /^Set ZABBIX_URL and ZABBIX_API_TOKEN in (.*)$/.exec(message))) { statusKey = "status.notSet"; statusArg = m[1]; return }
    if ((m = /^Missing required command: (.*)$/.exec(message))) { statusKey = "status.missingCommand"; statusArg = m[1]; return }
    if (message) { statusKey = "status.other"; statusArg = message; return }
    statusKey = fallbackKey
  }
  property bool configured: false
  property bool healthy: true
  // What the server counts, before the ignored problems are taken out.
  property var serverCounts: ({})
  readonly property int disaster: activeCount(5, "disaster")
  readonly property int high: activeCount(4, "high")
  readonly property int average: activeCount(3, "average")
  readonly property int warning: activeCount(2, "warning")
  property string lastUpdated: ""
  property bool detailsOpen: false
  readonly property int refreshSeconds: Math.max(15, parseInt(setting("refreshSeconds", 60), 10) || 60)
  readonly property string scriptPath: String(Qt.resolvedUrl("zabbix-counts")).replace(/^file:\/\//, "")
  property var problems: []
  property string problemsJson: "[]"
  // Severity the list is narrowed to, or 0 for all of them.
  property int severityFilter: 0
  property real nowSeconds: Date.now() / 1000
  // Ignored problems: trigger id -> the time it started firing. A trigger that
  // recovers and fires again has a new time, so it shows up again by itself.
  property var ignored: ({})
  property bool ignoredReady: false
  property bool showIgnored: false
  readonly property var ignoredProblems: problems.filter(function(p) { return root.isIgnored(p) })
  readonly property var shownProblems: problems.filter(function(p) {
    return root.isIgnored(p) === root.showIgnored
      && (root.severityFilter === 0 || p.severity === root.severityFilter)
  })
  readonly property var severities: [
    { level: 5, key: "disaster", value: disaster },
    { level: 4, key: "high", value: high },
    { level: 3, key: "average", value: average },
    { level: 2, key: "warning", value: warning }
  ]

  // Zabbix's own severity colors, so the popup reads like its frontend.
  function severityColor(level) {
    return level === 5 ? "#e45959" : level === 4 ? "#e97659" : level === 3 ? "#ffa059" : "#ffc859"
  }

  function age(since) {
    var minutes = Math.max(0, Math.floor((nowSeconds - since) / 60))
    var days = Math.floor(minutes / 1440)
    var hours = Math.floor(minutes / 60) % 24
    if (days > 0) return strings.t("age.days").arg(days).arg(hours)
    if (hours > 0) return strings.t("age.hours").arg(hours).arg(minutes % 60)
    return strings.t("age.minutes").arg(minutes)
  }

  function isIgnored(problem) {
    return ignored[problem.id] === problem.since
  }

  function activeCount(level, key) {
    var hidden = ignoredProblems.filter(function(p) { return p.severity === level }).length
    return Math.max(0, (serverCounts[key] || 0) - hidden)
  }

  function setIgnored(problem, ignore) {
    if (!ignoredReady) return
    var next = Object.assign({}, ignored)
    if (ignore) next[problem.id] = problem.since
    else delete next[problem.id]
    var scroll = flick.contentY
    saveIgnored(next)
    if (ignoredProblems.length === 0) showIgnored = false
    // The rows are rebuilt; stay where the user was reading.
    Qt.callLater(function() {
      flick.contentY = Math.max(0, Math.min(scroll, flick.contentHeight - flick.height))
    })
  }

  function saveIgnored(next) {
    ignored = next
    ignoredFile.setText(JSON.stringify(next) + "\n")
  }

  // Forget ignored problems that are over. The helper lists at most 200, so a
  // full list cannot tell which ones are gone.
  function pruneIgnored() {
    if (!ignoredReady || problems.length >= 200) return
    var next = {}
    ignoredProblems.forEach(function(p) { next[p.id] = p.since })
    if (Object.keys(next).length !== Object.keys(ignored).length) saveIgnored(next)
    if (ignoredProblems.length === 0) showIgnored = false
  }

  function loadIgnored(raw) {
    var next = {}
    try {
      var parsed = JSON.parse(raw)
      for (var id in parsed)
        if (/^[0-9]+$/.test(id) && typeof parsed[id] === "number") next[id] = parsed[id]
    } catch (e) {}
    ignoredReady = true
    // Our own write comes back too; leave the rows alone when nothing changed.
    if (JSON.stringify(next) === JSON.stringify(ignored)) return
    ignored = next
    if (ignoredProblems.length === 0) showIgnored = false
  }

  function openProblem(id) {
    if (!/^[0-9]+$/.test(String(id))) return
    Quickshell.execDetached(["bash", root.scriptPath, "--open-trigger", String(id)])
    close()
  }

  function notify(urgency, title, body, openArgs) {
    // The body is shown as markup, and its text comes from the monitored hosts.
    var safe = body.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;")
    Quickshell.execDetached(["omarchy-notification-send", "-g", "\uf071", "-u", urgency,
      title, safe, "--exec", "bash", root.scriptPath].concat(openArgs))
  }

  // One notification per new problem, or a single one when many arrive at once.
  function notifyNew(list) {
    if (list.length > 3) {
      var worst = list.some(function(p) { return p.severity === 5 })
      var names = list.slice(0, 3).map(function(p) { return p.host + ": " + p.name }).join("\n")
      notify(worst ? "critical" : "normal",
        strings.tn("notify.many", list.length).arg(Commons.I18n.formatNumber(list.length)), names, ["--open-url"])
      return
    }
    list.forEach(function(p) {
      var severity = root.severities.find(function(s) { return s.level === p.severity })
      notify(p.severity === 5 ? "critical" : "normal",
        strings.t("severity." + severity.key) + " · " + p.host, p.name, ["--open-trigger", String(p.id)])
    })
  }

  function refresh() {
    if (!countProc.running) countProc.running = true
  }

  function openZabbix() {
    if (root.bar) root.bar.run("bash " + root.scriptPath + " --open-url")
  }

  function close() {
    detailsOpen = false
  }

  function toggleDetails() {
    detailsOpen = !detailsOpen
  }

  visible: true
  onDetailsOpenChanged: if (detailsOpen) { severityFilter = 0; showIgnored = false; refresh() }

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  FileView {
    id: ignoredFile
    path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/omarchy/zabbix-ignored.json"
    atomicWrites: true
    printErrors: false
    // There is one widget per screen; follow what the others ignore.
    watchChanges: true
    onFileChanged: reload()
    onLoaded: root.loadIgnored(text())
    onLoadFailed: if (!root.ignoredReady) root.loadIgnored("{}")
  }

  // Watchdog: a helper that never exits is stopped, so later refreshes are not stuck behind it.
  Timer {
    id: countWatchdog
    interval: 600000
    onTriggered: if (countProc.running) { root.stopped = true; countProc.running = false }
  }

  Process {
    id: countProc
    onRunningChanged: if (running) countWatchdog.restart(); else countWatchdog.stop()
    command: ["bash", root.scriptPath, "--track-new"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var raw = String(text || "").trim()
        if (!raw) {
          root.healthy = false
          root.statusKey = root.stopped ? "status.stopped" : "status.noResponse"
          root.statusArg = ""
          root.stopped = false
          return
        }

        try {
          var parsed = JSON.parse(raw)
          root.nowSeconds = Date.now() / 1000
          root.configured = parsed.configured === true
          root.healthy = parsed.ok === true
          root.helperStatus(parsed.message || "", root.configured
            ? (root.healthy ? "title" : "status.apiError")
            : "status.notConfigured")
          // A failed refresh keeps the last good list and its time.
          if (!root.healthy) return
          root.serverCounts = parsed.counts || {}
          // Replace the list only when it changed, so a refresh does not
          // rebuild the rows while the user is reading them.
          var problemsJson = JSON.stringify(parsed.problems || [])
          if (problemsJson !== root.problemsJson) {
            root.problemsJson = problemsJson
            root.problems = parsed.problems || []
          }
          root.pruneIgnored()
          root.notifyNew(parsed.new || [])
          root.lastUpdated = Qt.formatTime(new Date(), "HH:mm:ss")
        } catch (e) {
          root.healthy = false
          root.statusKey = "status.invalid"
          root.statusArg = ""
        }
      }
    }
  }

  Timer {
    interval: root.refreshSeconds * 1000
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: root.refresh()
  }

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.label
    fontSize: Style.font.caption
    tooltipText: ""
    onPressed: function(buttonCode) {
      if (buttonCode === Qt.RightButton) root.refresh()
      else root.toggleDetails()
    }
  }

  component PlainText: Text {
    textFormat: Text.PlainText
    color: Commons.Color.popups.text
    font.family: Style.font.family
    font.pixelSize: Style.font.caption
    renderType: Text.NativeRendering
  }

  component IconButton: Rectangle {
    id: iconButton
    property string icon: ""
    readonly property bool hovered: iconMouse.containsMouse
    signal clicked()
    width: Style.space(30)
    height: Style.space(26)
    radius: Style.cornerRadius
    color: iconMouse.containsMouse ? Style.hoverFill : Style.normalFill
    border.width: Style.normalBorderWidth
    border.color: iconMouse.containsMouse ? Style.hoverBorderColor : Style.normalBorderColor

    PlainText {
      anchors.centerIn: parent
      text: iconButton.icon
      font.pixelSize: Style.font.iconSmall
    }

    MouseArea {
      id: iconMouse
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: iconButton.clicked()
    }
  }

  PopupCard {
    id: popup
    anchorItem: button
    bar: root.bar
    owner: root
    triggerMode: "click"
    open: root.detailsOpen
    contentWidth: popup.fittedContentWidth(Style.space(460))
    contentHeight: popup.fittedContentHeight(details.implicitHeight)

    Column {
      id: details
      width: parent.width
      spacing: Style.space(10)

      Item {
        width: parent.width
        height: Math.max(titles.implicitHeight, refreshButton.height)

        Column {
          id: titles
          anchors.left: parent.left
          anchors.right: buttons.left
          anchors.rightMargin: Style.space(8)
          anchors.verticalCenter: parent.verticalCenter

          PlainText {
            width: parent.width
            text: strings.t("title")
            font.pixelSize: Style.font.body
            font.bold: true
            elide: Text.ElideRight
          }
          PlainText {
            width: parent.width
            text: root.lastUpdated ? strings.t("updated").arg(root.lastUpdated) : strings.t("notRefreshed")
            opacity: 0.65
            elide: Text.ElideRight
          }
        }

        Row {
          id: buttons
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(8)
          IconButton { id: refreshButton; icon: "\uf021"; onClicked: root.refresh() }
          IconButton { icon: "\uf0ac"; onClicked: { root.openZabbix(); root.close() } }
        }
      }

      // Counts; clicking one narrows the list to that severity.
      Row {
        id: tiles
        width: parent.width
        spacing: Style.space(6)

        Repeater {
          model: root.severities

          Rectangle {
            id: tile
            required property var modelData
            readonly property bool selected: root.severityFilter === modelData.level
            width: (tiles.width - tiles.spacing * 3) / 4
            height: tileText.implicitHeight + Style.space(12)
            radius: Style.cornerRadius
            color: selected || tileMouse.containsMouse ? Style.hoverFill : Style.normalFill
            border.width: Style.normalBorderWidth
            border.color: selected ? root.severityColor(modelData.level) : Style.normalBorderColor
            opacity: modelData.value > 0 ? 1 : 0.5

            Column {
              id: tileText
              anchors.centerIn: parent
              width: parent.width - Style.space(8)
              PlainText {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: Commons.I18n.formatNumber(tile.modelData.value)
                color: root.severityColor(tile.modelData.level)
                font.pixelSize: Style.font.subtitle
                font.bold: true
              }
              PlainText {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: strings.t("severity." + tile.modelData.key)
                elide: Text.ElideRight
              }
            }

            MouseArea {
              id: tileMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: {
                flick.contentY = 0
                root.showIgnored = false
                root.severityFilter = tile.selected ? 0 : tile.modelData.level
              }
            }
          }
        }
      }

      PlainText {
        width: parent.width
        visible: !root.healthy || root.shownProblems.length === 0
        text: root.healthy ? strings.t("empty") : root.status
        wrapMode: Text.WordWrap
      }

      Flickable {
        id: flick
        width: parent.width
        height: Math.min(rows.implicitHeight, Style.space(420),
          popup.availableCardHeight > 0 ? popup.availableCardHeight * 0.6 : Style.space(420))
        visible: root.shownProblems.length > 0
        contentWidth: width
        contentHeight: rows.implicitHeight
        boundsBehavior: Flickable.StopAtBounds
        clip: true

        WheelScroll { flickable: flick }

        Column {
          id: rows
          width: flick.width - Style.space(8)
          spacing: Style.space(2)

          Repeater {
            model: root.shownProblems

            Rectangle {
              id: row
              required property var modelData
              width: rows.width
              height: Math.max(rowText.implicitHeight, ignoreButton.height) + Style.space(10)
              radius: Style.cornerRadius
              color: rowMouse.containsMouse || ignoreButton.hovered ? Style.hoverFill : "transparent"

              Rectangle {
                id: stripe
                anchors.left: parent.left
                anchors.leftMargin: Style.space(4)
                anchors.verticalCenter: parent.verticalCenter
                width: Style.space(3)
                height: rowText.implicitHeight
                radius: width / 2
                color: root.severityColor(row.modelData.severity)
              }

              Column {
                id: rowText
                anchors.left: stripe.right
                anchors.leftMargin: Style.space(8)
                anchors.right: ageText.left
                anchors.rightMargin: Style.space(8)
                anchors.verticalCenter: parent.verticalCenter

                PlainText {
                  width: parent.width
                  text: row.modelData.name
                  wrapMode: Text.Wrap
                  maximumLineCount: 2
                  elide: Text.ElideRight
                }
                PlainText {
                  width: parent.width
                  text: row.modelData.host
                  opacity: 0.65
                  elide: Text.ElideRight
                }
              }

              PlainText {
                id: ageText
                anchors.right: ignoreButton.left
                anchors.rightMargin: Style.space(8)
                anchors.verticalCenter: parent.verticalCenter
                text: root.age(row.modelData.since)
                opacity: 0.65
              }

              MouseArea {
                id: rowMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.openProblem(row.modelData.id)
              }

              // After the row's own MouseArea, so it gets its clicks first.
              IconButton {
                id: ignoreButton
                anchors.right: parent.right
                anchors.rightMargin: Style.space(4)
                anchors.verticalCenter: parent.verticalCenter
                opacity: hovered ? 1 : 0.6
                icon: root.showIgnored ? "\uf06e" : "\uf070"
                onClicked: root.setIgnored(row.modelData, !root.showIgnored)
              }
            }
          }
        }

        Rectangle {
          // Scroll position; parented to the view so it does not scroll away.
          parent: flick
          anchors.right: parent.right
          visible: flick.contentHeight > flick.height
          width: Style.space(3)
          radius: width / 2
          height: Math.max(Style.space(20), flick.height * flick.height / Math.max(1, flick.contentHeight))
          y: flick.contentY / Math.max(1, flick.contentHeight - flick.height) * (flick.height - height)
          color: Commons.Color.popups.text
          opacity: 0.35
        }
      }

      PlainText {
        width: parent.width
        visible: root.ignoredProblems.length > 0
        text: root.showIgnored
          ? strings.t("ignored.back")
          : strings.tn("ignored.show", root.ignoredProblems.length).arg(Commons.I18n.formatNumber(root.ignoredProblems.length))
        opacity: ignoredMouse.containsMouse ? 1 : 0.65
        elide: Text.ElideRight

        MouseArea {
          id: ignoredMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: {
            flick.contentY = 0
            root.severityFilter = 0
            root.showIgnored = !root.showIgnored
          }
        }
      }
    }
  }
}
