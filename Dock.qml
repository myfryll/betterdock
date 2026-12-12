import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.Commons
import "DockModel.js" as DockModel
import "AppSearch.js" as AppSearch

// An app dock that shows on floating workspaces. A floating workspace has no
// tiles to hand the apps out, so the dock gives back a place to find them:
// pinned apps, running apps, and a grid of every app.
Item {
  id: root

  property var shell: null
  property var manifest: null

  readonly property var appLibrary: shell && shell.appLibrary ? shell.appLibrary : fallbackAppLibrary

  Item {
    id: fallbackAppLibrary

    signal appsChanged()

    Connections {
      target: DesktopEntries.applications
      function onValuesChanged() { fallbackAppLibrary.appsChanged() }
    }

    function entryName(entry) {
      return AppSearch.entryName(entry)
    }

    function entrySubtext(entry) {
      return AppSearch.entrySubtext(entry)
    }

    function sortedEntries(query) {
      var values = DesktopEntries.applications.values || []
      return AppSearch.sortedEntries(values, query, function(entry) {
        return !entry || entry.noDisplay
      })
    }

    function iconSource(icon) {
      var value = String(icon || "")
      if (value.length === 0) return Quickshell.iconPath("application-x-executable", true)
      if (value.indexOf("file://") === 0 || value.indexOf("image://") === 0) return value
      if (value.charAt(0) === "/") return Util.fileUrl(value)
      var themed = Quickshell.iconPath(value, true)
      if (themed && themed.length > 0) return themed
      return Quickshell.iconPath("application-x-executable", true)
    }

    function refreshIcons() {}

    function launch(desktopId, name) {
      var id = String(desktopId || "")
      if (!id) return
      var entry = root.resolveDesktopEntry(id)
      if (entry && entry.runInTerminal) {
        var command = (entry.command || []).filter(function(word) { return !/^%[a-zA-Z]$/.test(String(word)) })
        if (command.length > 0) {
          Util.execDetached("omarchy-launch-tui " + command.map(function(word) { return Util.shellQuote(word) }).join(" "))
          return
        }
      }
      var launchId = entry ? entry.id : id
      Util.execDetached("uwsm-app -- gtk-launch " + Util.shellQuote(launchId + ".desktop"))
    }

    function remove(desktopId, name) {
      Util.execDetached("omarchy-webapp-remove " + Util.shellQuote(String(desktopId || "")))
    }
  }
  // BetterDock Customization Preferences & Independent State
  property real dockOpacity: 0.72
  property int dockIconSize: Math.round(36 * Style.fontScale)
  property int dockCornerRadius: 12
  property string dockAlignment: "center"
  property string dockLanguage: "en"
  property bool hoverAnimation: true
  property real hoverZoomScale: 1.15
  property bool hideOnMaximized: true
  property bool fullWidth: false
  property bool floatingPanel: false
  property bool allWorkspaces: true
  property string dockPosition: "bottom"
  property bool dockAutohide: false
  readonly property var defaultPinnedApps: ["folio", "omarchy-browser", "omarchy-terminal", "omarchy-agent", "omacalc", "omawrite", "cliamp", "Game Vibes"]
  property var pinnedApps: defaultPinnedApps.slice()
  property bool settingsOpened: false

  function tr(key) {
    var ru = root.dockLanguage === "ru"
    var dict = {
      positionTop: ru ? "Сверху" : "Top",
      positionBottom: ru ? "Снизу" : "Bottom",
      positionLeft: ru ? "Слева" : "Left",
      positionRight: ru ? "Справа" : "Right",
      autoHide: ru ? "Автоскрытие" : "Auto-hide",
      newWindow: ru ? "Новое окно" : "New Window",
      removeFromDock: ru ? "Убрать из дока" : "Remove from Dock",
      keepInDock: ru ? "Закрепить в доке" : "Keep in Dock",
      quit: ru ? "Закрыть" : "Quit",
      searchApps: ru ? "Поиск приложений…" : "Search apps…",
      noAppsMatch: ru ? "Нет приложений по запросу «%1»" : "No apps match “%1”",
      open: ru ? "Открыть" : "Open",
      uninstall: ru ? "Удалить" : "Uninstall",
      uninstallConfirm: ru ? "Удалить %1?" : "Uninstall %1?",
      cancel: ru ? "Отмена" : "Cancel"
    }
    return dict[key] !== undefined ? dict[key] : String(key || "")
  }

  property bool savePending: false
  property string lastWrittenJson: ""
  property string inflightWrittenJson: ""

  Timer {
    id: saveDebounce
    interval: 150
    repeat: false
    onTriggered: root.flushSettingsSave()
  }

  Process {
    id: saveProc
    onExited: function(exitCode, exitStatus) {
      var written = root.inflightWrittenJson
      root.inflightWrittenJson = ""
      if (exitCode === 0) {
        root.lastWrittenJson = written
      } else {
        console.warn("BetterDock: failed to save settings, exitCode=" + exitCode)
      }
      if (root.savePending) {
        root.savePending = false
        Qt.callLater(root.flushSettingsSave)
      }
    }
  }

  function loadBetterDockSettings(content) {
    if (saveProc.running || saveDebounce.running || root.savePending) return
    if (root.lastWrittenJson && String(content || "").trim() === root.lastWrittenJson.trim()) return
    try {
      var d = JSON.parse(content)
      if (d) {
        if (typeof d.opacity === "number") root.dockOpacity = Math.max(0.0, Math.min(1.0, d.opacity))
        if (typeof d.iconSize === "number") root.dockIconSize = Math.max(24, Math.min(56, d.iconSize))
        if (typeof d.cornerRadius === "number") root.dockCornerRadius = Math.max(0, Math.min(32, Math.round(d.cornerRadius)))
        if (typeof d.alignment === "string" && (d.alignment === "left" || d.alignment === "center")) root.dockAlignment = d.alignment
        if (typeof d.language === "string" && (d.language === "ru" || d.language === "en")) root.dockLanguage = d.language
        if (typeof d.hoverAnimation === "boolean") root.hoverAnimation = d.hoverAnimation
        if (typeof d.hoverZoomScale === "number") root.hoverZoomScale = Math.max(1.05, Math.min(1.5, d.hoverZoomScale))
        if (typeof d.hideOnMaximized === "boolean") root.hideOnMaximized = d.hideOnMaximized
        if (typeof d.fullWidth === "boolean") root.fullWidth = d.fullWidth
        if (typeof d.floatingPanel === "boolean") root.floatingPanel = d.floatingPanel
        if (typeof d.allWorkspaces === "boolean") root.allWorkspaces = d.allWorkspaces
        if (typeof d.position === "string") root.dockPosition = DockModel.normalizePosition(d.position)
        if (typeof d.autohide === "boolean") root.dockAutohide = d.autohide
        if (Array.isArray(d.pinned)) {
          var normalized = []
          for (var i = 0; i < d.pinned.length; i++) {
            var id = DockModel.normalizeId(d.pinned[i])
            if (id && normalized.indexOf(id) === -1) normalized.push(id)
          }
          root.pinnedApps = normalized
        }
        if (d.openSettings === true) {
          root.openSettings()
          Qt.callLater(function() { root.saveSettings(true) })
        }
      }
    } catch (e) {}
  }

  function buildSettingsJson() {
    var data = {
      opacity: Math.round(root.dockOpacity * 100) / 100,
      iconSize: root.dockIconSize,
      cornerRadius: root.dockCornerRadius,
      alignment: root.dockAlignment,
      language: root.dockLanguage,
      hoverAnimation: root.hoverAnimation,
      hoverZoomScale: Math.round(root.hoverZoomScale * 100) / 100,
      hideOnMaximized: root.hideOnMaximized,
      fullWidth: root.fullWidth,
      floatingPanel: root.floatingPanel,
      allWorkspaces: root.allWorkspaces,
      position: root.position,
      autohide: root.dockAutohide,
      pinned: root.pinnedApps
    }
    return JSON.stringify(data, null, 2)
  }

  function flushSettingsSave() {
    if (saveProc.running) {
      root.savePending = true
      return
    }
    var jsonStr = root.buildSettingsJson()
    root.inflightWrittenJson = jsonStr
    saveProc.command = [
      "bash",
      "-c",
      "dir=\"$HOME/.config/omarchy\"; mkdir -p \"$dir\" || exit 1; tmp=$(mktemp \"$dir/.betterdock.json.XXXXXX\") || exit 1; chmod 600 \"$tmp\" || { rm -f \"$tmp\"; exit 1; }; printf '%s\\n' \"$1\" > \"$tmp\" || { rm -f \"$tmp\"; exit 1; }; mv -f \"$tmp\" \"$dir/betterdock.json\" || { rm -f \"$tmp\"; exit 1; }",
      "bash",
      jsonStr
    ]
    saveProc.running = true
  }

  function saveSettings(immediate) {
    if (immediate === true) {
      saveDebounce.stop()
      root.flushSettingsSave()
    } else {
      saveDebounce.restart()
    }
  }

  function resetSettings() {
    root.dockOpacity = 0.72
    root.dockIconSize = Math.round(36 * Style.fontScale)
    root.dockCornerRadius = 12
    root.dockAlignment = "center"
    root.dockLanguage = "en"
    root.hoverAnimation = true
    root.hoverZoomScale = 1.15
    root.hideOnMaximized = true
    root.fullWidth = false
    root.floatingPanel = false
    root.allWorkspaces = true
    root.dockPosition = "bottom"
    root.dockAutohide = false
    root.saveSettings(true)
  }

  function openSettings() {
    root.settingsOpened = true
  }

  function closeSettings() {
    root.settingsOpened = false
    root.saveSettings(true)
  }

  FileView {
    id: betterDockConfigFile
    path: Quickshell.env("HOME") + "/.config/omarchy/betterdock.json"
    watchChanges: true
    printErrors: false
    onLoaded: root.loadBetterDockSettings(text())
    onFileChanged: {
      if (!saveProc.running && !saveDebounce.running && !root.savePending) {
        reload()
      }
    }
    onLoadFailed: function() {}
  }

  readonly property string position: DockModel.normalizePosition(dockPosition)
  readonly property bool vertical: DockModel.isVertical(position)
  readonly property bool autohide: dockAutohide

  function setPosition(pos) {
    root.dockPosition = DockModel.normalizePosition(pos)
    root.saveSettings(true)
  }

  function setAutohide(val) {
    root.dockAutohide = !!val
    root.saveSettings(true)
  }

  // The dock's order for the session, as desktop ids, set when the user moves
  // an app: a drag moves it, and keeping it in the dock puts it at the end. An
  // app the order does not know yet goes at the end. Pins are saved in this
  // order.
  property var order: []

  // Entries that can claim a terminal app's window: those run in a terminal,
  // and those that hand the terminal an app id of their own.
  readonly property var terminalEntries: {
    var values = DesktopEntries.applications.values
    var out = []
    for (var i = 0; i < values.length; i++) {
      var entry = values[i]
      if (entry.runInTerminal || String(entry.execString || "").indexOf("--app-id=") >= 0)
        out.push({ id: entry.id, execString: entry.execString, command: entry.command, runInTerminal: entry.runInTerminal })
    }
    return out
  }

  function resolveDesktopEntry(id) {
    var raw = String(id || "").trim()
    if (!raw) return null
    var entry = DesktopEntries.byId(raw)
    if (entry) return entry
    entry = DesktopEntries.byId(raw + ".desktop")
    if (entry) return entry
    if (raw.slice(-8) === ".desktop") {
      entry = DesktopEntries.byId(raw.slice(0, -8))
      if (entry) return entry
    }
    entry = DesktopEntries.heuristicLookup(raw)
    if (entry) return entry
    return null
  }

  function entryForAppId(appId) {
    var entry = root.resolveDesktopEntry(appId)
    if (entry) return entry
    var id = DockModel.claimingEntryId(appId, root.terminalEntries)
    return id ? root.resolveDesktopEntry(id) : null
  }

  // A pinned app that is not installed has nothing to launch, so it is left
  // out until it is. Windows are matched to the desktop entry that claims them.
  readonly property var items: {
    var appsRevision = DesktopEntries.applications.values.length
    var rawPinned = Array.isArray(root.pinnedApps) ? root.pinnedApps : []
    var pinned = []
    for (var p = 0; p < rawPinned.length; p++) {
      var pEntry = root.resolveDesktopEntry(rawPinned[p])
      if (pEntry) {
        var canonicalId = pEntry.id
        if (pinned.indexOf(canonicalId) === -1) pinned.push(canonicalId)
      }
    }

    var windows = []
    var toplevels = Hyprland.toplevels.values
    for (var i = 0; i < toplevels.length; i++) {
      var toplevel = toplevels[i].wayland
      if (!toplevel || !toplevel.appId || toplevel.parent) continue
      var entry = root.entryForAppId(toplevel.appId)
      var workspace = toplevels[i].workspace
      windows.push({
        key: entry ? entry.id : toplevel.appId,
        hasEntry: !!entry && !entry.noDisplay,
        workspaceId: workspace ? workspace.id : -1,
        minimized: !!workspace && DockModel.isMinimizedWorkspace(workspace.name),
        address: toplevels[i].address,
        toplevel: toplevel
      })
    }

    return DockModel.orderItems(DockModel.buildItems(pinned, windows), root.order)
  }

  readonly property var itemsByKey: {
    var byKey = {}
    for (var i = 0; i < root.items.length; i++) byKey[root.items[i].key] = root.items[i]
    return byKey
  }

  function itemFor(key) {
    return root.itemsByKey[key] || null
  }

  // The dock's slots follow this model rather than the items list itself, so
  // a slot survives a window opening or closing instead of being rebuilt
  // under the pointer, and a reorder moves slots rather than replacing them.
  property alias itemModel: itemModel

  ListModel { id: itemModel }

  onItemsChanged: syncItemModel()

  function shownKeys() {
    return root.items.map(function(item) { return item.key })
  }

  function syncItemModel() {
    var keys = root.items.map(function(item) { return item.key })
    for (var i = 0; i < keys.length; i++) {
      if (i < itemModel.count && itemModel.get(i).key === keys[i]) continue
      var found = -1
      for (var j = i + 1; j < itemModel.count; j++) {
        if (itemModel.get(j).key === keys[i]) { found = j; break }
      }
      if (found >= 0) itemModel.move(found, i, 1)
      else itemModel.insert(i, { key: keys[i] })
    }
    if (itemModel.count > keys.length) itemModel.remove(keys.length, itemModel.count - keys.length)
    root.settleLaunches()
  }

  // An app launched from the dock pulses its dot until a new window of it
  // shows up, or for ten seconds if none does.
  property var launches: ({})
  readonly property int launchTimeout: 10000

  function isLaunching(key) {
    return root.launches[key] !== undefined
  }

  function settleLaunches() {
    var next = {}
    var changed = false
    var now = Date.now()
    for (var key in root.launches) {
      var launch = root.launches[key]
      var item = root.itemsByKey[key]
      var windows = item ? item.windows.length : 0
      if (windows > launch.windows || now - launch.at > root.launchTimeout) changed = true
      else next[key] = launch
    }
    if (changed) root.launches = next
  }

  Timer {
    interval: 1000
    repeat: true
    running: Object.keys(root.launches).length > 0
    onTriggered: root.settleLaunches()
  }

  function entryFor(item) {
    return item ? root.resolveDesktopEntry(item.key) : null
  }

  function iconFor(item) {
    var entry = entryFor(item)
    var icon = entry && entry.icon ? entry.icon : (item ? item.key : "")
    return root.appLibrary ? root.appLibrary.iconSource(icon) : Quickshell.iconPath(icon, true)
  }

  function launch(item) {
    var entry = entryFor(item)
    if (!entry) return
    var next = Object.assign({}, root.launches)
    next[item.key] = { at: Date.now(), windows: item.windows.length }
    root.launches = next
    root.launchEntry(entry)
  }

  function launchEntry(entry) {
    if (entry && root.appLibrary) root.appLibrary.launch(entry.id, entry.name)
  }

  function activate(item) {
    if (!item) return
    if (item.windows.length === 0) {
      root.launch(item)
      return
    }
    var monitor = Hyprland.focusedMonitor
    var workspaceId = monitor && monitor.activeWorkspace ? monitor.activeWorkspace.id : -1
    var index = DockModel.pickWindow(item.windows.map(function(window) {
      return { workspaceId: window.workspaceId, minimized: window.minimized, activated: window.toplevel.activated }
    }), workspaceId)
    root.bringForward(item.windows[index])
  }

  // A window the dock brings forward lands on top of the others, focused; a
  // minimized one first comes back to the workspace in front of the user.
  function bringForward(window) {
    var address = String(window.address || "")
    if (!address) {
      window.toplevel.activate()
      return
    }
    if (address.indexOf("0x") !== 0) address = "0x" + address
    var target = "window = \"address:" + address + "\""
    var steps = []
    var after = []
    if (window.minimized) {
      var monitor = Hyprland.focusedMonitor
      var workspace = monitor && monitor.activeWorkspace ? monitor.activeWorkspace.id : -1
      if (!(workspace >= 1)) return
      // A restored window is simply there again, without animating in.
      steps.push("hl.dsp.window.set_prop({ prop = \"no_anim\", value = \"1\", " + target + " })")
      steps.push("hl.dsp.window.move({ workspace = \"" + workspace + "\", " + target + " })")
      after.push("hl.dsp.window.set_prop({ prop = \"no_anim\", value = \"unset\", " + target + " })")
    }
    steps.push("hl.dsp.focus({ " + target + " })")
    steps.push("hl.dsp.window.alter_zorder({ mode = \"top\", " + target + " })")
    var dispatch = function(step) { return "hyprctl dispatch " + Util.shellQuote(step) }
    var command = steps.map(dispatch).join(" && ")
    if (after.length > 0) command += "; sleep 0.4; " + after.map(dispatch).join("; ")
    Util.execDetached(command)
  }

  function quit(item) {
    if (!item) return
    var windows = item.windows.slice()
    for (var i = 0; i < windows.length; i++) windows[i].toplevel.close()
  }

  function openApps() {
    appGrid.open()
  }

  readonly property var pinnedKeys: {
    var raw = Array.isArray(root.pinnedApps) ? root.pinnedApps : []
    var resolved = []
    for (var i = 0; i < raw.length; i++) {
      var pEntry = root.resolveDesktopEntry(raw[i])
      var id = pEntry ? pEntry.id : DockModel.normalizeId(raw[i])
      if (id && resolved.indexOf(id) === -1) resolved.push(id)
    }
    return resolved
  }

  function isPinned(key) {
    if (!key) return false
    var entry = root.resolveDesktopEntry(key)
    var canonicalKey = entry ? entry.id : key
    for (var i = 0; i < root.pinnedKeys.length; i++) {
      var pEntry = root.resolveDesktopEntry(root.pinnedKeys[i])
      var pKey = pEntry ? pEntry.id : root.pinnedKeys[i]
      if (pKey === canonicalKey || root.pinnedKeys[i] === key || root.pinnedKeys[i] === canonicalKey) return true
    }
    return false
  }

  // Moves an app to a slot in the dock's order, pinning it there; the pins are
  // saved in the new order. The index counts the slots once the app has left
  // its own.
  function placeAt(key, index) {
    if (!key) return
    var entry = root.resolveDesktopEntry(key)
    var canonicalKey = entry ? entry.id : key
    root.order = DockModel.orderWithKeyAt(root.shownKeys(), canonicalKey, index)
    var pinned = {}
    root.pinnedKeys.forEach(function(other) { pinned[other] = true })
    pinned[canonicalKey] = true
    root.savePins(DockModel.pinsInOrder(root.order, pinned, root.pinnedKeys))
  }

  // A reorder shows at once; the saved config catches up after.
  function savePins(pins) {
    var normalized = []
    for (var i = 0; i < (pins || []).length; i++) {
      var id = DockModel.normalizeId(pins[i])
      if (id && normalized.indexOf(id) === -1) normalized.push(id)
    }
    root.pinnedApps = normalized
    root.saveSettings(true)
  }

  function moveItem(fromIndex, toIndex) {
    if (fromIndex !== toIndex) root.placeAt(root.shownKeys()[fromIndex], toIndex)
  }

  // An app dropped before the slot at index, counted as the slots stand.
  function pinAt(key, index) {
    var entry = root.resolveDesktopEntry(key)
    var canonicalKey = entry ? entry.id : key
    var from = root.shownKeys().indexOf(canonicalKey)
    root.placeAt(canonicalKey, from >= 0 && from < index ? index - 1 : index)
  }

  // Keeping an app in the dock puts it at the end; taking one out leaves it in
  // its slot while it still runs.
  function setPinned(key, pinned) {
    if (!key) return
    var entry = root.resolveDesktopEntry(key)
    var canonicalKey = entry ? entry.id : key
    if (pinned) {
      root.placeAt(canonicalKey, root.shownKeys().length)
    } else {
      var filtered = root.pinnedKeys.filter(function(other) {
        var otherEntry = root.resolveDesktopEntry(other)
        var otherKey = otherEntry ? otherEntry.id : other
        return otherKey !== canonicalKey && other !== key
      })
      root.savePins(filtered)
    }
  }

  // Each workspace's layout is read once and cached. It only changes through
  // the layout state files or a Hyprland config reload.
  property var modes: ({})
  property var readModes: ({})
  property var pendingModes: []
  property int modeGeneration: 0
  property int modeProcWorkspace: -1
  property int modeProcGeneration: 0

  function isFloating(workspaceId) {
    return root.modes[workspaceId] === "floating"
  }

  function readMode(workspaceId) {
    if (!(workspaceId >= 1) || root.readModes[workspaceId]) return
    root.readModes[workspaceId] = true
    root.pendingModes.push(workspaceId)
    root.readNextMode()
  }

  function readNextMode() {
    if (modeProc.running || root.pendingModes.length === 0) return
    root.modeProcWorkspace = root.pendingModes.shift()
    root.modeProcGeneration = root.modeGeneration
    modeProc.command = ["omarchy-hyprland-workspace-layout-current", String(root.modeProcWorkspace)]
    modeProc.running = true
  }

  function refresh() {
    root.readModes = ({})
    root.pendingModes = []
    root.modeGeneration++
    var monitors = Hyprland.monitors.values
    for (var i = 0; i < monitors.length; i++) {
      if (monitors[i].activeWorkspace) root.readMode(monitors[i].activeWorkspace.id)
    }
    // Read the rest ahead of time, so the dock shows or hides the moment the
    // user switches to one.
    var workspaces = Hyprland.workspaces.values
    for (var j = 0; j < workspaces.length; j++) root.readMode(workspaces[j].id)
  }

  property bool blurRuleReady: false
  property bool blurRemapPending: false

  Timer {
    id: blurFallbackTimer
    interval: 500
    repeat: false
    onTriggered: root.blurRuleReady = true
  }

  Process {
    id: blurProc
    command: [
      "hyprctl",
      "-r",
      "eval",
      "pcall(function() require(\"default.hypr.glass\")() end); hl.layer_rule({ name = \"betterdock-glass\", match = { namespace = \"^betterdock$\" }, blur = true, ignore_alpha = 0.05, no_anim = true, animation = \"none\" })"
    ]
    onExited: {
      blurFallbackTimer.stop()
      if (root.blurRemapPending) {
        root.blurRemapPending = false
        root.blurRuleReady = false
        Qt.callLater(function() { root.blurRuleReady = true })
      } else {
        root.blurRuleReady = true
      }
    }
  }

  function ensureDockBlur(remapAfter) {
    if (remapAfter === true) root.blurRemapPending = true
    if (!root.blurRuleReady && !blurFallbackTimer.running) blurFallbackTimer.start()
    if (!blurProc.running) blurProc.running = true
  }

  Component.onCompleted: {
    refresh()
    syncItemModel()
    ensureDockBlur(false)
  }

  Component.onDestruction: {
    if (saveDebounce.running) {
      saveDebounce.stop()
      root.flushSettingsSave()
    }
  }

  Process {
    id: modeProc
    stdout: StdioCollector {
      onStreamFinished: {
        var mode = text.trim()
        // A read that started before a refresh may predate the change.
        if (root.modeProcGeneration !== root.modeGeneration) return
        if (!mode) {
          delete root.readModes[root.modeProcWorkspace]
          return
        }
        var next = Object.assign({}, root.modes)
        next[root.modeProcWorkspace] = mode
        root.modes = next
      }
    }
    // Deferred: the process still reports running while it signals exit.
    onExited: Qt.callLater(root.readNextMode)
  }

  FileView {
    id: layoutNotificationWatch
    path: Quickshell.env("HOME") + "/.local/state/omarchy/workspace-layout-notification"
    watchChanges: true
    preload: false
    printErrors: false
    onFileChanged: {
      reload()
      root.refresh()
    }
  }

  FileView {
    id: layoutDefaultWatch
    path: Quickshell.env("HOME") + "/.local/state/omarchy/workspace-layouts/default.lua"
    watchChanges: true
    preload: false
    printErrors: false
    onFileChanged: {
      reload()
      root.refresh()
    }
  }

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      var name = event ? String(event.name) : ""
      if (name === "configreloaded") {
        root.refresh()
        root.ensureDockBlur(true)
      }
      // Hyprland's window and workspace lists do not follow fullscreen on
      // their own.
      else if (name === "fullscreen") {
        Hyprland.refreshWorkspaces()
        Hyprland.refreshToplevels()
      }
    }
  }

  ShellIpc {
    target: "myfryll.betterdock"

    function refresh(): void { root.refresh() }
    function apps(): void { appGrid.toggle() }
    function settings(): void { root.openSettings() }
  }

  // An app dragged out of the app grid: the grid holds the pointer and
  // reports where it is, and the dock on that screen shows where it would land.
  function dockOn(screen) {
    var windows = docks.instances
    for (var i = 0; i < windows.length; i++) {
      if (windows[i].screen === screen) return windows[i]
    }
    return null
  }

  function moveExternalDrag(screen, x, y) {
    var windows = docks.instances
    for (var i = 0; i < windows.length; i++) {
      if (windows[i].screen === screen) windows[i].moveExternalDrag(x, y)
      else windows[i].endExternalDrag()
    }
  }

  function dropExternalDrag(screen, x, y, key) {
    var target = root.dockOn(screen)
    if (target) target.dropExternalDrag(x, y, key)
    root.endExternalDrag()
  }

  function endExternalDrag() {
    var windows = docks.instances
    for (var i = 0; i < windows.length; i++) windows[i].endExternalDrag()
  }

  Variants {
    id: docks
    model: Quickshell.screens

    delegate: Component {
      DockWindow {
        required property var modelData

        screen: modelData
        dock: root
      }
    }
  }

  AppGrid {
    id: appGrid
    appLibrary: root.appLibrary
    dock: root
  }

  DockSettings {
    id: settingsDialog
    dock: root
  }
}
