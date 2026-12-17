import QtQuick
import QtQuick.Controls
import Folio 1.0

// The folder as a grid of tiles in groups (Show in Groups): a heading over
// each run of tiles, and each group's tiles in rows of their own. A
// GridView can't leave room for headings, so this lays the tiles out itself
// and makes only those in sight, offering the same handles the keys, the
// rubber band and the drops use on a GridView.
Flickable {
    id: grid

    function select(row, keep) { selecting.select(row, keep) }
    signal cursorLetGo()
    function letGo() { selecting.letGo(); cursorLetGo() }
    function focusView() { forceActiveFocus() }
    function stepRow(direction) { direction < 0 ? moveCurrentIndexUp() : moveCurrentIndexDown() }
    function menuAnchor() { return cursorTile() }

    property real zoom: 1
    readonly property real tileZoom: Math.max(0.5, Math.min(zoom * theme.textScale, (width - 40) / 128))
    readonly property int columns: Math.max(1, Math.floor(width / (40 + 128 * tileZoom)))
    readonly property real cellWidth: Math.floor(width / columns)
    readonly property real cellHeight: Math.round(48 + 52 * theme.textScale) + Math.round(92 * tileZoom)
    readonly property real headingHeight: Math.round(38 * theme.textScale)
    readonly property int count: backend.folder.count
    readonly property var model: backend.folder
    readonly property var groups: backend.folder.groups
    readonly property int effectiveLayoutDirection: Qt.application.layoutDirection
    property int currentIndex: -1

    // Bumped when what the tiles show may have changed (a selection, a name).
    property int revision: 0
    Connections {
        target: backend.folder
        function onSelectionChanged() { grid.revision++ }
        function onDataChanged() { grid.revision++ }
    }

    // Each group's top, and the whole height, redone when the groups or the
    // columns change.
    readonly property var tops: {
        const out = []
        let y = 0
        for (const g of groups) {
            out.push(y)
            y += headingHeight + Math.ceil(g.count / columns) * cellHeight
        }
        out.push(y)
        return out
    }
    contentWidth: width
    contentHeight: Math.max(height, tops[tops.length - 1] + 12)

    function groupOf(i) {
        let lo = 0, hi = groups.length - 1
        while (lo < hi) {
            const mid = (lo + hi + 1) >> 1
            if (groups[mid].start <= i) lo = mid; else hi = mid - 1
        }
        return lo
    }
    function rectOf(i) {
        if (i < 0 || i >= count || groups.length === 0)
            return Qt.rect(0, 0, 0, 0)
        const g = groupOf(i)
        const local = i - groups[g].start
        const c = local % columns
        const x = effectiveLayoutDirection === Qt.RightToLeft ? width - (c + 1) * cellWidth : c * cellWidth
        return Qt.rect(x + 14, tops[g] + headingHeight + Math.floor(local / columns) * cellHeight + 12,
                       cellWidth - 28, cellHeight - 24)
    }
    // The item a point is over, or -1 on a heading or past the last tile of
    // a group.
    function indexAt(x, y) {
        if (groups.length === 0 || y < 0)
            return -1
        let g = 0
        while (g + 1 < groups.length && tops[g + 1] <= y)
            ++g
        if (g >= groups.length || y < tops[g] + headingHeight)
            return -1
        const row = Math.floor((y - tops[g] - headingHeight) / cellHeight)
        let c = Math.floor(x / cellWidth)
        if (effectiveLayoutDirection === Qt.RightToLeft)
            c = columns - 1 - Math.floor((width - x) / cellWidth)
        if (c < 0 || c >= columns)
            return -1
        const local = row * columns + c
        return local < groups[g].count ? groups[g].start + local : -1
    }
    // What FolderDrop asks of a view's items: the item under a point.
    function itemAt(x, y) {
        const i = indexAt(x, y)
        return i < 0 ? null : { isDir: backend.folder.get(i).isDir }
    }
    function positionViewAtIndex(i, mode) {
        if (i < 0 || i >= count)
            return
        const r = rectOf(i)
        const top = r.y - 12, bottom = r.y + r.height + 12
        if (top < contentY)
            contentY = Math.max(0, top - (groupOf(i) >= 0 && i === groups[groupOf(i)].start ? headingHeight : 0))
        else if (bottom > contentY + height)
            contentY = Math.min(contentHeight - height, bottom - height)
    }

    // Arrow keys: along a row, and between rows across groups.
    function moveCurrentIndexLeft() { currentIndex = Math.max(0, currentIndex - 1) }
    function moveCurrentIndexRight() { currentIndex = Math.min(count - 1, currentIndex + 1) }
    function moveCurrentIndexUp() {
        if (currentIndex < 0 || groups.length === 0)
            return
        const g = groupOf(currentIndex)
        const local = currentIndex - groups[g].start
        if (local >= columns) {
            currentIndex -= columns
        } else if (g > 0) {
            const p = groups[g - 1]
            currentIndex = p.start + Math.min(p.count - 1, (Math.ceil(p.count / columns) - 1) * columns + local % columns)
        }
    }
    function moveCurrentIndexDown() {
        if (currentIndex < 0 || groups.length === 0)
            return
        const g = groupOf(currentIndex)
        const local = currentIndex - groups[g].start
        if (local + columns < groups[g].count) {
            currentIndex += columns
        } else if (g + 1 < groups.length) {
            const n = groups[g + 1]
            currentIndex = n.start + Math.min(n.count - 1, local % columns)
        } else if (Math.floor(local / columns) < Math.floor((groups[g].count - 1) / columns)) {
            currentIndex = groups[g].start + groups[g].count - 1
        }
    }
    function decrementCurrentIndex() { moveCurrentIndexLeft() }
    function incrementCurrentIndex() { moveCurrentIndexRight() }
    function cursorTile() {
        for (let i = 0; i < tiles.count; ++i) {
            const tile = tiles.itemAt(i)
            if (tile && tile.row === currentIndex)
                return tile
        }
        return null
    }

    Selecting { id: selecting; view: grid; grid: true; pageStep: Math.max(1, Math.floor(grid.height / grid.cellHeight) - 1) * grid.columns }
    Keys.onPressed: (event) => selecting.handleKey(event)

    Band {
        view: grid
        rectOf: (i) => grid.rectOf(i)
        rangeFor: () => [0, grid.count - 1]
    }

    signal contextMenu(var item, string folder, point at)
    TapHandler {
        acceptedButtons: Qt.RightButton
        onTapped: (point) => grid.contextMenu(selecting.menuAt(point), backend.path, point.scenePosition)
    }

    clip: true
    focus: true
    acceptedButtons: Qt.NoButton
    boundsBehavior: Flickable.StopAtBounds
    flickDeceleration: 1800
    maximumFlickVelocity: 5000
    KineticScroll { target: grid }
    ScrollBar.vertical: FolioScrollBar { }
    onTileZoomChanged: Qt.callLater(() => { if (currentIndex >= 0) positionViewAtIndex(currentIndex, 0) })

    Repeater {
        model: grid.groups
        GroupHeading {
            required property var modelData
            required property int index
            x: 0
            y: grid.tops[index]
            width: grid.width
            height: grid.headingHeight
            label: modelData.label
        }
    }

    // The tiles in sight: a window of indices from the first to the last
    // that reach the view, each slot taking whichever tile comes into it.
    readonly property int firstSeen: {
        if (groups.length === 0)
            return 0
        const y = Math.max(0, contentY)
        let g = 0
        while (g + 1 < groups.length && tops[g + 1] <= y)
            ++g
        const row = Math.max(0, Math.floor((y - tops[g] - headingHeight) / cellHeight))
        return groups[g].start + Math.min(groups[g].count - 1, row * columns)
    }
    readonly property int seenCount: {
        if (groups.length === 0)
            return 0
        // The last tile in or just below the view: a spare row past its edge.
        const y = contentY + height + cellHeight
        let g = 0
        while (g + 1 < groups.length && tops[g + 1] <= y)
            ++g
        const row = Math.max(0, Math.ceil((y - tops[g] - headingHeight) / cellHeight))
        const last = groups[g].start + Math.min(groups[g].count, (row + 1) * columns) - 1
        return Math.max(0, last - firstSeen + 1)
    }
    Repeater {
        id: tiles
        model: grid.seenCount
        FileTile {
            id: tile
            required property int index
            readonly property int row: grid.firstSeen + index
            readonly property var item: { grid.revision; return backend.folder.get(row) }
            x: grid.rectOf(row).x - 14
            y: grid.rectOf(row).y - 12
            width: grid.cellWidth
            height: grid.cellHeight
            zoom: grid.tileZoom
            name: item.name ?? ""
            path: item.path ?? ""
            isDir: item.isDir ?? false
            kind: item.kind ?? ""
            mime: item.mime ?? ""
            extension: item.extension ?? ""
            itemCount: item.itemCount ?? -1
            icon: item.icon ?? ""
            size: item.size
            modified: item.modified
            selected: item.selected ?? false
            current: selected
            cursor: grid.currentIndex === row && !selected
            onClicked: (modifiers) => { selecting.click(row, modifiers); grid.forceActiveFocus() }
            onActivated: backend.open(path)
        }
    }
}
