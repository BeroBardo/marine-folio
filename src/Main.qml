import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts
import QtCore

// The window: one bar across the top, under it the sidebar, one folder pane
// or two side by side (Ctrl+Alt+N splits, Ctrl+W closes the right one).
// Each pane's path sits in the bar above its files; the sidebar follows
// the pane used last.
ApplicationWindow {
    id: win
    // A file chooser's window is a dialog, the size of GTK's.
    width: chooser ? 875 : 1280
    height: chooser ? 600 : 800
    minimumWidth: 720
    minimumHeight: 460
    visible: true
    // The backend's title (Home, Trash) is translated in C++, which
    // retranslating QML doesn't redo, so the language is read here too.
    title: {
        translator.language
        if (chooser && chooser.title.length > 0)
            return chooser.title
        return activePane && activePane.paneBackend.title.length > 0 ? activePane.paneBackend.title : qsTr("Files")
    }
    color: theme.background

    // Rows and tiles start their drags through this.
    readonly property alias drags: drags
    FileDrag { id: drags }

    Material.theme: theme.light ? Material.Light : Material.Dark
    Material.accent: theme.accent
    Material.foreground: theme.foreground
    Material.background: theme.background
    Material.roundedScale: theme.radius

    // Right-to-left languages mirror the window, its menus and tooltips
    // included: they live in the window's overlay, outside its other items.
    // The Translator sets the application's layout direction.
    LayoutMirroring.enabled: Qt.application.layoutDirection === Qt.RightToLeft
    LayoutMirroring.childrenInherit: true

    // Hyprland sizes a new window only once it's on screen: the first frames
    // are drawn at the size asked for above (or the compositor's first
    // guess), then the real size arrives and everything moves. The contents
    // stay hidden until that size is in, or until it's clear none is coming,
    // so they first appear where they'll stay. Until then they take no
    // clicks or keys either, so nothing acts on files no one can see yet.
    property bool settled: false
    onSettledChanged: activePane.focusView()
    property bool drawn: false
    onFrameSwapped: if (!drawn) { drawn = true; settleTimer.start() }
    onWidthChanged: if (drawn) settled = true
    onHeightChanged: if (drawn) settled = true
    Timer { id: settleTimer; interval: 150; onTriggered: win.settled = true }

    property bool helpVisible: false
    // The shortcuts take the keyboard while they're shown, and give it back
    // to the files.
    onHelpVisibleChanged: {
        if (helpVisible) {
            if (help.item)
                help.item.forceActiveFocus()
        } else {
            activePane.focusView()
        }
    }
    // Columns on a first launch; after that, whichever view was used last.
    property string viewMode: "columns"
    property real zoom: 1
    // Show in groups, as Dolphin has it: none, name, kind, modified or size.
    property string groupBy: "none"

    // Tabs: the panes that take turns as the left one. The window's own
    // (firstPane) is the first; Ctrl+T makes more, in their own backends.
    // A split's right pane stays the same whichever tab is showing.
    property var tabs: []
    property int tabIndex: 0
    readonly property var leftPane: tabs.length > tabIndex ? tabs[tabIndex] : firstPane
    readonly property int tabsHeight: tabs.length > 1 ? Math.round(34 * theme.textScale) : 0
    Component.onCompleted: tabs = [firstPane]
    // The pane keys, the sidebar and the details go to.
    property var activePane: firstPane
    // The right pane while the window is split.
    property var rightPane: null
    readonly property bool split: rightPane !== null
    // Exposed separately from `typing` so FolderPane can read chooser state
    // without a circular binding back through `activePane.typing`.
    readonly property bool chooserTyping: !!chooserBar.item && chooserBar.item.typing
    readonly property bool chooserAsking: !!chooserBar.item && chooserBar.item.asking
    // Whether keys are going into a text field. The right pane can go before
    // the window does when it closes, leaving activePane null.
    readonly property bool typing: (!!activePane && activePane.typing) || chooserTyping

    // The process works in the folder the window used last shows, in the
    // pane used last, for Omarchy's terminal key to open there.
    onActiveChanged: if (active && activePane) activePane.paneBackend.keepWorkingDirectory()
    onActivePaneChanged: if (active && activePane) activePane.paneBackend.keepWorkingDirectory()

    // Remembers the view between launches (~/.config/folio/folio.conf).
    Settings {
        property alias viewMode: win.viewMode
        property alias zoom: win.zoom
        property alias groupBy: win.groupBy
    }

    // Ctrl+Alt+N: a second pane on the right, starting where the active
    // one is. Pressed again, it moves the keyboard there.
    function openSplit() {
        if (!rightPane) {
            rightPane = windows.openSplit(win, activePane.paneBackend.path)
            if (!rightPane)
                return
            rightPane.parent = splitHost
            rightPane.anchors.fill = splitHost
            rightPane.closable = true
            rightPane.viewMode = activePane.viewMode
            rightPane.zoom = activePane.zoom
            rightPane.closeRequested.connect(closeSplit)
        }
        rightPane.focusView()
    }
    function showTab(index) {
        if (index < 0 || index >= tabs.length)
            return
        const old = leftPane
        tabIndex = index
        for (const pane of tabs)
            pane.visible = pane === tabs[index]
        if (activePane === old || !activePane)
            activePane = leftPane
        leftPane.focusView()
    }
    function openTab(path) {
        if (chooser)
            return
        const pane = windows.openTab(win, path || activePane.paneBackend.path)
        if (!pane)
            return
        pane.parent = tabHost
        pane.anchors.fill = tabHost
        pane.barLeft = sidebar.width + 1
        tabs = tabs.concat([pane])
        showTab(tabs.length - 1)
    }
    function closeTab(index) {
        if (tabs.length < 2 || index < 0 || index >= tabs.length)
            return
        const pane = tabs[index]
        const wasActive = activePane === pane
        const next = tabs.filter(p => p !== pane)
        // The neighbour takes over, or the one that was showing stays.
        const target = index < tabIndex ? tabIndex - 1 : index === tabIndex ? Math.min(index, next.length - 1) : tabIndex
        tabs = next
        tabIndex = target
        for (const p of next)
            p.visible = p === next[target]
        if (wasActive)
            activePane = next[target]
        windows.closeTab(win, pane)
        leftPane.focusView()
    }
    function closeSplit() {
        if (!rightPane)
            return
        activePane = leftPane
        rightPane = null
        windows.closeSplit(win)
        leftPane.focusView()
    }

    Shortcut { sequence: "?"; enabled: !win.typing || win.helpVisible; onActivated: win.helpVisible = !win.helpVisible }
    Shortcut { sequence: "Escape"; enabled: win.helpVisible; onActivated: win.helpVisible = false }
    Shortcut { sequence: "Ctrl+Alt+N"; enabled: !win.typing; onActivated: win.openSplit() }
    Shortcut { sequence: "Ctrl+W"; enabled: win.split && !win.rightPane.modalOpen && !(win.activePane && win.activePane.modalOpen); onActivated: win.closeSplit() }
    // Tabs: Ctrl+T opens one at the folder shown, Ctrl+W closes the one
    // showing (when no split is open), Ctrl+Tab and Ctrl+Shift+Tab go round,
    // Alt+1…9 pick one.
    Shortcut { sequence: "Ctrl+T"; enabled: !win.typing && !chooser; onActivated: win.openTab("") }
    Shortcut { sequence: "Ctrl+W"; enabled: !win.split && win.tabs.length > 1 && !(win.activePane && win.activePane.modalOpen); onActivated: win.closeTab(win.tabIndex) }
    Shortcut { sequences: ["Ctrl+Tab", "Ctrl+PgDown"]; enabled: win.tabs.length > 1; onActivated: win.showTab((win.tabIndex + 1) % win.tabs.length) }
    Shortcut { sequences: ["Ctrl+Shift+Backtab", "Ctrl+PgUp"]; enabled: win.tabs.length > 1; onActivated: win.showTab((win.tabIndex + win.tabs.length - 1) % win.tabs.length) }
    Repeater {
        model: 9
        Item {
            required property int index
            Shortcut { sequence: "Alt+" + (index + 1); enabled: win.tabs.length > index && !win.typing; onActivated: win.showTab(index) }
        }
    }
    // Tab moves the keyboard: sidebar, left pane and its details column
    // (while there's an app to pick there), right pane and its details, and
    // around. Shift+Tab goes back.
    Shortcut { sequence: "Tab"; enabled: !win.typing; onActivated: win.moveKeyboard(1) }
    Shortcut { sequence: "Shift+Backtab"; enabled: !win.typing; onActivated: win.moveKeyboard(-1) }
    function moveKeyboard(step) {
        // A file chooser's bar is the last stop: its name, or its answer.
        const bar = chooserBar.item
        // Each pane, then its details, the same way round whichever has the
        // keyboard.
        const stops = [sidebar]
        const details = []
        for (const pane of split ? [leftPane, rightPane] : [leftPane]) {
            stops.push(pane)
            if (pane.details && pane.details.takesKeyboard) {
                stops.push(pane.details)
                details.push(pane.details)
            }
        }
        if (bar)
            stops.push(bar)
        const here = sidebar.activeFocus ? sidebar : details.find(d => d.hasKeyboard)
                     ?? (bar && bar.hasKeyboard ? bar : activePane)
        const next = stops[(stops.indexOf(here) + step + stops.length) % stops.length]
        if (next === sidebar)
            sidebar.focusSidebar()
        else if (details.includes(next))
            next.focusKeyboard()
        else if (next === bar)
            bar.focusKeyboard()
        else
            next.focusView()
    }

    Item {
        anchors.fill: parent
        enabled: win.settled
        opacity: win.settled ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 100 } }
        // A file chooser cancels on Escape that nothing inside wanted.
        Keys.enabled: !!chooser
        Keys.onEscapePressed: chooser.cancel()

        // The tabs, above everything else, once there's more than one.
        Rectangle {
            visible: win.tabs.length > 1
            width: parent.width
            height: win.tabsHeight
            color: theme.darkBackground
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Qt.alpha(theme.foreground, 0.12) }
            Row {
                anchors.fill: parent
                Repeater {
                    model: win.tabs.length
                    Rectangle {
                        id: tab
                        required property int index
                        readonly property var pane: win.tabs[index]
                        readonly property bool current: index === win.tabIndex
                        width: Math.min(Math.round(200 * theme.textScale), (parent.width - plus.width) / Math.max(1, win.tabs.length))
                        height: parent.height
                        color: current ? theme.background : "transparent"
                        Rectangle { visible: tab.current; width: parent.width; height: 2; color: theme.accent }
                        Rectangle { anchors.right: parent.right; width: 1; height: parent.height; color: Qt.alpha(theme.foreground, 0.12) }
                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                            onClicked: mouse => mouse.button === Qt.MiddleButton ? win.closeTab(tab.index) : win.showTab(tab.index)
                        }
                        FolioText {
                            anchors.left: parent.left
                            anchors.right: closeButton.left
                            anchors.leftMargin: 12
                            anchors.verticalCenter: parent.verticalCenter
                            horizontalAlignment: Text.AlignLeft
                            elide: Text.ElideRight
                            color: tab.current ? theme.brightForeground : theme.secondaryForeground
                            text: {
                                translator.language
                                const p = tab.pane
                                return p && p.paneBackend.title.length > 0 ? p.paneBackend.title : qsTr("Files")
                            }
                        }
                        FolioText {
                            id: closeButton
                            anchors.right: parent.right
                            anchors.rightMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            text: "×"
                            color: closeMouse.containsMouse ? theme.red : theme.secondaryForeground
                            MouseArea { id: closeMouse; anchors.fill: parent; anchors.margins: -6; hoverEnabled: true; onClicked: win.closeTab(tab.index) }
                        }
                    }
                }
                Item {
                    id: plus
                    width: parent.height
                    height: parent.height
                    FolioText { anchors.centerIn: parent; text: "+"; size: 16; color: plusMouse.containsMouse ? theme.brightForeground : theme.secondaryForeground }
                    MouseArea { id: plusMouse; anchors.fill: parent; hoverEnabled: true; onClicked: win.openTab("") }
                }
            }
        }

        // The bar across the top; the panes' path bars draw over it.
        readonly property int barHeight: Math.round(60 * theme.textScale)
        Rectangle {
            y: win.tabsHeight
            width: parent.width
            height: parent.barHeight
            color: theme.background
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Qt.alpha(theme.foreground, 0.12) }
        }

        RowLayout {
            anchors.fill: parent
            anchors.topMargin: win.tabsHeight
            anchors.bottomMargin: chooserBar.item ? chooserBar.item.barHeight : 0
            spacing: 0

            Sidebar {
                id: sidebar
                pane: win.activePane
                Layout.topMargin: parent.parent.barHeight
                Layout.preferredWidth: Math.round(190 * theme.textScale)
                Layout.fillHeight: true
            }
            Rectangle { Layout.topMargin: parent.parent.barHeight; Layout.fillHeight: true; implicitWidth: 1; color: Qt.alpha(theme.foreground, 0.12) }

            Item {
                id: tabHost
                Layout.fillWidth: true
                Layout.fillHeight: true
                FolderPane {
                    id: firstPane
                    anchors.fill: parent
                    barLeft: sidebar.width + 1
                    focus: true
                }
            }

            // openSplit() puts the right pane of a split here. Between the
            // panes the divider runs up through the top bar, so each path
            // reads as belonging to the files below it.
            Rectangle { visible: win.split; Layout.fillHeight: true; implicitWidth: 1; color: Qt.alpha(theme.foreground, 0.12) }
            Item {
                id: splitHost
                visible: win.split
                Layout.fillWidth: true
                Layout.fillHeight: true
            }
        }

        Loader {
            id: chooserBar
            anchors.fill: parent
            active: !!chooser
            sourceComponent: ChooserBar { pane: win.activePane }
        }

        Loader {
            id: help
            anchors.fill: parent
            active: win.helpVisible
            visible: active
            source: "HelpOverlay.qml"
            onLoaded: item.forceActiveFocus()
        }
        Connections {
            target: help.item
            function onDismissed() { win.helpVisible = false }
        }
    }
}
