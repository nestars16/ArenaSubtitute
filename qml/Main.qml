import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtMultimedia
import Arena

ApplicationWindow {
    id: app
    visible: true
    width: 1280
    height: 820
    minimumWidth: 980
    minimumHeight: 720
    title: "Visuals"
    Theme { id: theme }
    color: theme.background
    palette.window: "#111419"
    palette.windowText: "#e8edf2"
    palette.base: "#1b2029"
    palette.text: "#e8edf2"
    palette.button: "#262e39"
    palette.buttonText: "#e8edf2"
    palette.highlight: theme.accent
    palette.highlightedText: theme.text
    palette.toolTipBase: theme.raised
    palette.toolTipText: theme.text
    palette.placeholderText: theme.muted
    palette.brightText: theme.text
    font.family: "DejaVu Sans"
    property var clips: JSON.parse(bin.entries)
    property string activeFolder: ""
    property var savedFolders: JSON.parse(bin.folders)
    property var importedUrls: []
    property var folderClips: activeFolder === "@files" ? clips.filter(clip => importedUrls.includes(clip.url))
                            : activeFolder ? clips.filter(clip => clip.url.startsWith(activeFolder)) : []
    function showImportedFiles(urls) {
        importedUrls = [...new Set(importedUrls.concat(urls))]
        activeFolder = "@files"
        search.clear()
    }
    function openSavedFolder(folder) {
        bin.import_folder(folder.url)
        activeFolder = folder.url
        search.clear()
    }
    property string selectedUrl: ""
    property string selectedName: "No clip selected"
    property bool blackout: false
    property var output: null
    property int fitMode: VideoOutput.PreserveAspectFit
    property real previewSpeed: 1
    property real liveSpeed: 1
    property int transitionStyle: 0
    property bool smokeImmediateTake: false
    property int transitionDuration: 600
    property bool transitioning: false
    property real transitionProgress: 0
    property var takeSnapshot: null
    property string transitionError: ""
    property int activeTransitionDuration: 600
    property var lastFrame: null
    property var liveFrame: null
    property string liveUrl: ""
    property string liveName: "Nothing live"
    property var previewEffects: []
    property var liveEffects: []
    property int liveFitMode: VideoOutput.PreserveAspectFit
    property var playback: deckA
    property var livePlayback: deckB
    property var liveRouter: routerB
    property bool firstTakeQueued: false
    property bool effectsTab: false
    property bool sidebarCollapsed: false
    property real expandedBinHeight: 280
    readonly property bool binCompact: mediaPanel.height < 100
    function toggleMediaBin() {
        if (binCompact) mediaPanel.SplitView.preferredHeight = expandedBinHeight
        else { expandedBinHeight = mediaPanel.height; mediaPanel.SplitView.preferredHeight = 44 }
    }
    property real effectTime: 0
    property double clockStart: Date.now()
    property bool pendingChanges: selectedUrl.length > 0 && (selectedUrl !== liveUrl || previewSpeed !== liveSpeed || fitMode !== liveFitMode || JSON.stringify(previewEffects) !== JSON.stringify(liveEffects))
    property bool canTake: !transitioning && selectedUrl.length > 0 && playback.loaded && frameCount > 0 && preview.shaderReady && preview.shaderError.length === 0 && pendingChanges
    function copy(value) { return JSON.parse(JSON.stringify(value)) }
    function receiveFrame(engine, router, frame) {
        if (!engine.loaded) return
        if (engine === playback) {
            if (router.forward(frame, preview.videoSink)) {
                lastFrame = frame
                frameCount++
                previewFrames++
                if (transitioning && output && output.transitionActive && takeSnapshot && takeSnapshot.url !== liveUrl)
                    router.forward(frame, output.incomingSink)
                if (!liveUrl && !firstTakeQueued) {
                    firstTakeQueued = true
                    Qt.callLater(() => { firstTakeQueued = false; if (!liveUrl) takePreview() })
                }
            }
        } else if (engine === livePlayback && liveUrl) {
            liveFrame = frame
            if (transitioning && output && output.transitionActive && takeSnapshot && takeSnapshot.url === liveUrl)
                router.forward(frame, output.incomingSink)
            if (output && router.forward(frame, output.videoSink)) outputFrames++
        }
    }
    function takePreview() {
        if (!canTake) return
        transitionError = ""
        const snapshot = {url:selectedUrl, name:selectedName, effects:copy(previewEffects),
                          fit:fitMode, speed:previewSpeed}
        if (!liveUrl || smokeImmediateTake || !output || !output.visible || blackout) {
            commitPreview(snapshot)
            return
        }
        takeSnapshot = snapshot
        activeTransitionDuration = transitionDuration
        output.transitionStyle = transitionStyle
        transitioning = true
        output.incomingEffects = snapshot.effects
        output.incomingFitMode = snapshot.fit
        output.transitionActive = true
        const router = snapshot.url === liveUrl ? liveRouter : (playback === deckA ? routerA : routerB)
        router.forward(snapshot.url === liveUrl ? liveFrame : lastFrame, output.incomingSink)
        transitionWaitTicks = 0
        prepareTransition.start()
    }
    property int transitionWaitTicks: 0
    Timer {
        id: prepareTransition
        interval: 16; repeat: true
        onTriggered: {
            app.transitionWaitTicks++
            if (!app.output || !app.output.visible || app.output.incomingReady) {
                stop()
                crossfade.start()
            } else if (app.transitionWaitTicks > 300 || app.output.incomingError.length) {
                stop()
                // Keep the current live image if the incoming effect cannot render.
                app.transitionError = app.output.incomingError || "Transition preparation timed out; current output kept live"
                app.output.transitionActive = false
                app.transitioning = false
                app.takeSnapshot = null
            }
        }
    }
    NumberAnimation {
        id: crossfade
        target: app; property: "transitionProgress"; from: 0; to: 1
        duration: app.activeTransitionDuration
        onFinished: {
            app.commitPreview(app.takeSnapshot)
            app.transitionWaitTicks = 0
            finishTransition.start()
        }
    }
    Timer {
        id: finishTransition
        interval: 16; repeat: true
        onTriggered: {
            app.transitionWaitTicks++
            // Keep the fully visible incoming layer until the new live chain is ready.
            if (app.transitionWaitTicks < 3 || (app.output && !app.output.liveReady && app.transitionWaitTicks < 300)) return
            stop()
            if (app.output) app.output.transitionActive = false
            app.transitionProgress = 0
            app.transitioning = false
            app.takeSnapshot = null
        }
    }
    function commitPreview(snapshot) {
        // Effects-only takes preserve live playback position. A clip take promotes
        // the already-decoded preview player, avoiding an empty loading interval.
        const switchingClip = snapshot.url !== liveUrl
        if (switchingClip) {
            const previousLive = livePlayback
            livePlayback = playback
            liveRouter = livePlayback === deckA ? routerA : routerB
            liveFrame = lastFrame
            playback = previousLive
        }
        liveUrl = snapshot.url
        liveName = snapshot.name
        liveEffects = copy(snapshot.effects)
        liveFitMode = snapshot.fit
        liveSpeed = snapshot.speed
        if (output && liveFrame && liveRouter.forward(liveFrame, output.videoSink)) outputFrames++
        if (switchingClip) {
            frameCount = 0
            lastFrame = null
            playback.play_clip(selectedUrl)
        }
    }
    Timer { interval: 16; running: true; repeat: true; onTriggered: app.effectTime = (Date.now() - app.clockStart) / 1000 }
    Effects { id: effectLibrary; Component.onCompleted: reload() }
    property int frameCount: 0
    property int previewFrames: 0
    property int outputFrames: 0
    property int smokeTick: 0
    property int pausedFrameCount: 0
    property string smokeLiveBeforeFailure: ""
    property bool smokeFailed: false
    property var smokeOutputBefore: null
    property string smokeLiveBeforeDisplayChange: ""
    function smokeCheck(condition, label) {
        if (!condition) { smokeFailed = true; console.error("CHECK FAIL", label) }
        else console.info("CHECK PASS", label)
    }

    MediaBin { id: bin }
    MediaEngine { id: deckA; videoOutput: routerA; playbackRate: app.playback === deckA ? app.previewSpeed : app.liveSpeed }
    MediaEngine { id: deckB; videoOutput: routerB; playbackRate: app.playback === deckB ? app.previewSpeed : app.liveSpeed }
    FrameRouter { id: routerA; onVideoFrameChanged: frame => app.receiveFrame(deckA, routerA, frame) }
    FrameRouter { id: routerB; onVideoFrameChanged: frame => app.receiveFrame(deckB, routerB, frame) }
    Component { id: outputComponent; OutputWindow {} }

    function selectClip(clip) {
        if (transitioning) return
        selectedUrl = clip.url
        selectedName = displayName(clip.name)
        lastFrame = null
        frameCount = 0
        playback.play_clip(clip.url)
    }
    property string preferredOutputScreen: ""
    property string outputGeometry: ""
    property bool outputWanted: false
    property bool outputFullscreenWanted: true
    property bool displayReady: false
    property int controlsPresentedFrames: 0
    onFrameSwapped: controlsPresentedFrames++
    property int displayCheckControlFrames: 0
    property int displayCheckOutputFrames: 0
    property int controlsRestoreWidth: 0
    Timer {
        id: controlsResizeBack
        interval: 80
        onTriggered: if (app.width === app.controlsRestoreWidth + 1) app.width = app.controlsRestoreWidth
    }
    function refreshControlSurface() {
        if (controlsResizeBack.running || app.visibility === Window.Minimized || !app.visible) return
        controlsRestoreWidth = app.width
        app.width += 1
        controlsResizeBack.start()
        app.update()
    }
    Timer {
        id: displayPresentationCheck
        interval: 1800
        onTriggered: {
            // Only armed by a display-layout change. No repeated recovery loop,
            // and no assumption that a paused/hidden window must swap frames.
            if (app.visible && playback.playing && app.controlsPresentedFrames === app.displayCheckControlFrames) {
                console.warn("DISPLAY_RECOVERY stalled control presentation; refreshing surface")
                app.refreshControlSurface()
            }
            if (app.outputWanted && app.output && app.output.visible && app.livePlayback.playing
                    && app.output.presentedFrames === app.displayCheckOutputFrames) {
                console.warn("DISPLAY_RECOVERY stalled output presentation; reopening surface")
                const target = Qt.application.screens.find(s => s.name === app.output.targetScreenName)
                if (target) app.createOutput(target, app.output.visibility === Window.FullScreen, false)
            }
        }
    }
    readonly property string displayLayout: JSON.stringify(Qt.application.screens.map(s =>
        [s.name, s.virtualX, s.virtualY, s.width, s.height, s.devicePixelRatio]))
    onDisplayLayoutChanged: if (displayReady) displaySettle.restart()
    Timer { id: displaySettle; interval: 400; onTriggered: app.reconcileDisplays(Qt.application.screens) }
    function screenGeometry(s) {
        return JSON.stringify([s.name, s.virtualX, s.virtualY, s.width, s.height, s.devicePixelRatio])
    }
    function cancelOutputTransition() {
        prepareTransition.stop()
        crossfade.stop()
        finishTransition.stop()
        if (output) output.transitionActive = false
        transitionProgress = 0
        transitioning = false
        takeSnapshot = null
    }
    function hideOutput() {
        outputWanted = false
        cancelOutputTransition()
        if (output) output.hide()
    }
    function recoverControls(force) {
        const screens = Qt.application.screens
        if (!screens.length) return
        // A reachable title bar matters more than a window's off-screen center.
        const reachable = screens.some(s => app.x + 80 < s.virtualX + s.width
            && app.x + app.width - 80 > s.virtualX && app.y >= s.virtualY
            && app.y + 32 < s.virtualY + s.height)
        if (!force && reachable) return
        const target = screens.find(s => s.name === (app.screen ? app.screen.name : "")) || screens[0]
        app.showNormal()
        app.screen = target
        app.x = target.virtualX + Math.max(0, (target.width - app.width) / 2)
        app.y = target.virtualY + Math.max(0, (target.height - app.height) / 2)
        if (force) { app.refreshControlSurface(); app.raise(); app.requestActivate() }
        console.info("DISPLAY_RECOVERY controls", target.name, app.x, app.y)
    }
    function reconcileDisplays(screens) {
        recoverControls(false)
        displayCheckControlFrames = controlsPresentedFrames
        displayCheckOutputFrames = output ? output.presentedFrames : 0
        displayPresentationCheck.restart()
        console.info("DISPLAY_LAYOUT", JSON.stringify(screens.map(s => [s.name, s.virtualX, s.virtualY, s.width, s.height])))
        if (!outputWanted) return
        const preferred = screens.find(s => s.name === preferredOutputScreen)
        const current = output ? screens.find(s => s.name === output.targetScreenName) : null
        const target = preferred || current || screens[0]
        if (!target) {
            cancelOutputTransition()
            if (output) {
                const old = output
                output = null
                old.hide(); old.destroy()
            }
            outputGeometry = ""
            return
        }
        // An unrelated connection/reorder must not rebuild the live scene.
        if (output && outputGeometry === screenGeometry(target)) return
        console.info("DISPLAY_RECOVERY output", target.name, preferred ? "preferred" : "windowed fallback")
        createOutput(target, !!preferred && outputFullscreenWanted, false)
    }
    function createOutput(target, fullscreen, activate) {
        cancelOutputTransition()
        if (output) {
            const old = output
            output = null // Stop routing frames before deferred QObject destruction.
            old.hide(); old.destroy()
        }
        const outputWidth = Math.min(960, Math.round(target.width * 0.7))
        const outputHeight = Math.min(540, Math.round(target.height * 0.7))
        output = outputComponent.createObject(app, {
            screen: target,
            targetScreenName: target.name,
            width: outputWidth,
            height: outputHeight,
            x: target.virtualX + Math.round((target.width - outputWidth) / 2),
            y: target.virtualY + Math.round((target.height - outputHeight) / 2),
            blackout: Qt.binding(() => app.blackout),
            transitionProgress: Qt.binding(() => app.transitionProgress),
            hasFrame: Qt.binding(() => app.liveFrame !== null),
            fitMode: Qt.binding(() => app.liveFitMode),
            effects: Qt.binding(() => app.liveEffects),
            clockTime: Qt.binding(() => app.effectTime)
        })
        if (!output) { outputGeometry = ""; console.error("DISPLAY_RECOVERY output creation failed"); return }
        outputGeometry = screenGeometry(target)
        displayCheckOutputFrames = 0
        output.dismissed.connect(() => app.hideOutput())
        output.fullscreenPreference.connect(value => app.outputFullscreenWanted = value)
        output.present(fullscreen)
        if (activate) { output.raise(); output.requestActivate() }
        if (liveFrame && liveRouter.forward(liveFrame, output.videoSink)) outputFrames++
    }
    function showOutput(fullscreen) {
        outputWanted = true
        outputFullscreenWanted = fullscreen
        const screens = Qt.application.screens
        const target = screens.find(s => s.name === preferredOutputScreen) || screens[0]
        if (!target) { reconcileDisplays(screens); return }
        createOutput(target, fullscreen, true)
    }
    function recoverWindows() {
        recoverControls(true)
        if (outputWanted) showOutput(outputFullscreenWanted)
    }
    function toggleOutputFullscreen() {
        if (!output || !output.visible) showOutput(true)
        else output.toggleFullscreen()
    }
    function timeLabel(ms) {
        const seconds = Math.floor(ms / 1000)
        return Math.floor(seconds / 60) + ":" + (seconds % 60).toString().padStart(2, "0")
    }
    function displayName(name) {
        return name.replace(/^\d+_\d+_/, "").replace(/_pin_page/g, "").replace(/_/g, " ")
    }

    ImportDialog { id: importer; mediaBin: bin; onFolderAdded: folder => app.openSavedFolder(folder); onFilesImported: urls => app.showImportedFiles(urls) }
    Shortcut { sequence: "Ctrl+Return"; context: Qt.ApplicationShortcut; enabled: app.canTake && !importer.visible; onActivated: app.takePreview() }
    Shortcut { sequence: "Ctrl+Enter"; context: Qt.ApplicationShortcut; enabled: app.canTake && !importer.visible; onActivated: app.takePreview() }
    Shortcut { sequence: "Ctrl+O"; enabled: !app.transitioning; onActivated: importer.open() }
    Shortcut { sequence: "Space"; enabled: !app.transitioning && !search.activeFocus && !importer.visible; onActivated: playback.toggle_pause() }
    Shortcut { sequence: "B"; enabled: !search.activeFocus && !importer.visible; onActivated: app.blackout = !app.blackout }
    Shortcut {
        sequence: "F11"
        onActivated: app.toggleOutputFullscreen()
    }
    Shortcut { sequence: "Ctrl+Shift+R"; context: Qt.ApplicationShortcut; onActivated: app.recoverWindows() }
    onClosing: Qt.quit()

    Rectangle {
        id: workspace
        enabled: !app.transitioning
        anchors.fill: parent
        color: theme.background
        ColumnLayout {
            anchors.fill: parent
            spacing: 0
            SplitView {
                id: horizontalSplit
                Layout.fillWidth: true
                Layout.fillHeight: true
                orientation: Qt.Horizontal
                handle: Rectangle {
                    implicitWidth: 7
                    color: SplitHandle.pressed ? theme.accent : SplitHandle.hovered ? theme.stroke : theme.divider
                }
                SplitView {
                    id: verticalSplit
                    SplitView.fillWidth: true
                    SplitView.minimumWidth: 480
                    orientation: Qt.Vertical
                    handle: Rectangle {
                        implicitHeight: 7
                        color: SplitHandle.pressed ? theme.accent : SplitHandle.hovered ? theme.stroke : theme.divider
                    }
                    Rectangle {
                        SplitView.fillHeight: true
                        SplitView.minimumHeight: 260
                        color: theme.panel
                        ColumnLayout {
                            anchors.fill: parent
                            spacing: 0
                            RowLayout {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 38
                                Layout.leftMargin: 14
                                Layout.rightMargin: 12
                                AppLabel { text: "Preview"; font.weight: Font.DemiBold }
                                AppButton { text: app.sidebarCollapsed ? "Show sidebar" : "Hide sidebar"; subtle: true; onClicked: app.sidebarCollapsed = !app.sidebarCollapsed }
                                Item { Layout.fillWidth: true }
                                AppLabel { text: playback.loaded ? app.selectedName : "No clip loaded"; color: theme.muted; Layout.fillWidth: true; Layout.minimumWidth: 0; Layout.maximumWidth: 340 }
                                Item { width: 8 }
                                Rectangle {
                                    implicitWidth: statusLabel.implicitWidth + 16
                                    height: 20
                                    radius: 3
                                    color: app.pendingChanges ? theme.selection : theme.raised
                                    AppLabel {
                                        id: statusLabel
                                        anchors.centerIn: parent
                                        text: app.pendingChanges ? "CHANGES PENDING" : playback.loaded ? "PREVIEW" : "IDLE"
                                        font.pixelSize: 10
                                        font.weight: Font.DemiBold
                                        color: app.pendingChanges ? theme.accent : theme.muted
                                    }
                                }
                            }
                            Rectangle {
                                id: stage
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                Layout.minimumHeight: 180
                                color: "#101115"
                                Rectangle {
                                    anchors.centerIn: parent
                                    width: Math.max(1, Math.min(parent.width - 24, (parent.height - 16) * 16 / 9))
                                    height: width * 9 / 16
                                    color: "black"
                                    border.color: "#30343b"
                                    EffectsVideo {
                                        id: preview
                                        anchors.fill: parent
                                        anchors.margins: 1
                                        fillMode: app.fitMode
                                        effects: app.previewEffects
                                        clockTime: app.effectTime
                                        visible: playback.loaded && app.frameCount > 0
                                    }
                                    Column {
                                        anchors.centerIn: parent
                                        spacing: 12
                                        visible: !playback.loaded
                                        AppIcon { anchors.horizontalCenter: parent.horizontalCenter; name: "screen"; width: 32; height: 32; color: "#606875" }
                                        AppLabel { anchors.horizontalCenter: parent.horizontalCenter; text: "Ready when you are"; font.pixelSize: 14; color: "#a6adb9" }
                                        AppLabel { anchors.horizontalCenter: parent.horizontalCenter; text: "Select a clip below to preview it"; color: "#626b79"; font.pixelSize: 11 }
                                    }
                                }
                            }
                            Rectangle {
                                Layout.fillWidth: true
                                height: 3
                                color: "#30333a"
                                Rectangle {
                                    height: parent.height
                                    width: playback.duration > 0 ? parent.width * playback.position / playback.duration : 0
                                    color: theme.accent
                                }
                            }
                            RowLayout {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 48
                                Layout.leftMargin: 10
                                Layout.rightMargin: 14
                                spacing: 5
                                AppButton { glyph: "restart"; subtle: true; tip: "Restart preview clip"; enabled: playback.loaded; onClicked: playback.restart() }
                                AppLabel { text: "Speed"; color: theme.muted; font.pixelSize: 11; Layout.leftMargin: 6 }
                                AppSlider {
                                    Layout.preferredWidth: 110
                                    Layout.minimumWidth: 60
                                    from: 0.25; to: 4; stepSize: 0.05
                                    value: app.previewSpeed
                                    onMoved: app.previewSpeed = Math.round(value * 100) / 100
                                }
                                AppButton {
                                    text: app.previewSpeed.toFixed(2) + "×"
                                    subtle: true
                                    tip: "Playback speed · click to reset to 1× · Take commits to output"
                                    onClicked: app.previewSpeed = 1
                                }
                                Item { Layout.fillWidth: true }
                                AppLabel { text: app.timeLabel(playback.position); font.family: "DejaVu Sans Mono"; font.pixelSize: 12 }
                                AppLabel { text: "/ " + app.timeLabel(playback.duration); font.family: "DejaVu Sans Mono"; font.pixelSize: 12; color: theme.muted }
                            }
                        }
                    }
                    Rectangle {
                        id: mediaPanel
                        SplitView.preferredHeight: 280
                        SplitView.minimumHeight: 44
                        clip: true
                        color: theme.panel
                        ColumnLayout {
                            anchors.fill: parent
                            spacing: 0
                            RowLayout {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 44
                                Layout.leftMargin: 14
                                Layout.rightMargin: 10
                                spacing: 10
                                AppIcon { name: "grid"; color: theme.muted; implicitWidth: 16; implicitHeight: 16 }
                                AppLabel { text: "Media"; font.weight: Font.DemiBold }
                                AppButton { text: app.binCompact ? "+" : "−"; subtle: true; tip: app.binCompact ? "Expand media bin" : "Collapse media bin"; onClicked: app.toggleMediaBin() }
                                AppLabel { text: app.folderClips.length; color: theme.muted; font.pixelSize: 11 }
                                Item { Layout.fillWidth: true }
                                TextField {
                                    id: search
                                    Layout.preferredWidth: Math.min(200, mediaPanel.width * 0.20)
                                    implicitHeight: 28
                                    placeholderText: "Search media"
                                    color: theme.text
                                    placeholderTextColor: theme.muted
                                    renderType: Text.NativeRendering
                                    selectionColor: theme.selection
                                    selectedTextColor: theme.text
                                    palette.text: theme.text
                                    palette.placeholderText: theme.muted
                                    font.pixelSize: 11
                                    leftPadding: 28
                                    selectByMouse: true
                                    background: Rectangle { radius: 4; color: "#1d1f24"; border.color: search.activeFocus ? theme.accent : theme.stroke }
                                    AppIcon { name: "search"; width: 14; height: 14; x: 8; anchors.verticalCenter: parent.verticalCenter; color: theme.muted }
                                }
                                AppButton {
                                    glyph: "trash"
                                    subtle: true
                                    tip: "Remove selected clip from bin"
                                    enabled: app.selectedUrl !== ""
                                    onClicked: {
                                        bin.remove_clip(app.selectedUrl)
                                        playback.clear()
                                        app.lastFrame = null
                                        app.frameCount = 0
                                        app.selectedUrl = ""
                                        app.selectedName = "No clip selected"
                                    }
                                }
                                Rectangle { width: 1; height: 16; color: theme.stroke }
                                AppButton { text: "Import media"; glyph: "plus"; tip: "Import media"; onClicked: importer.open() }
                            }
                            Rectangle { Layout.fillWidth: true; height: 1; color: theme.divider }
                            RowLayout {
                                visible: !app.binCompact
                                Layout.fillWidth: true
                                Layout.preferredHeight: 40
                                Layout.maximumHeight: 40
                                Layout.leftMargin: 10
                                Layout.rightMargin: 10
                                spacing: 6
                                ListView {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    orientation: ListView.Horizontal
                                    clip: true
                                    spacing: 6
                                    model: app.savedFolders
                                    ScrollBar.horizontal: ScrollBar { policy: ScrollBar.AsNeeded }
                                    delegate: Row {
                                        required property var modelData
                                        height: 36
                                        spacing: 0
                                        AppButton { text: modelData.name; glyph: "folder"; checked: app.activeFolder === modelData.url; tip: modelData.url; onClicked: app.openSavedFolder(modelData) }
                                        AppButton { glyph: "trash"; subtle: true; tip: "Remove saved folder"; onClicked: { bin.forget_folder(modelData.url); if (app.activeFolder === modelData.url) app.activeFolder = "" } }
                                    }
                                }
                                AppButton { text: "Imported files"; visible: app.importedUrls.length > 0; checked: app.activeFolder === "@files"; onClicked: app.activeFolder = "@files" }
                                AppButton { text: "Add folder"; glyph: "plus"; onClicked: importer.openFolder() }
                            }
                                Item {
                                visible: !app.binCompact
                                Layout.fillWidth: true
                                Layout.preferredWidth: 600
                                Layout.preferredHeight: 180
                                Layout.minimumHeight: 120
                                Layout.minimumWidth: 180
                                Layout.fillHeight: true
                                GridView {
                                    id: mediaGrid
                                    anchors.fill: parent
                                    anchors.margins: 12
                                    clip: true
                                    cellWidth: Math.floor(width / Math.max(1, Math.floor(width / 174)))
                                    cellHeight: 136
                                    model: app.folderClips.filter(clip => clip.name.toLowerCase().includes(search.text.toLowerCase()))
                                    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                                    delegate: ItemDelegate {
                                        id: tile
                                        required property var modelData
                                        width: mediaGrid.cellWidth - 10
                                        height: 126
                                        padding: 0
                                        property bool selected: modelData.url === app.selectedUrl
                                        onClicked: app.selectClip(modelData)
                                        background: Rectangle { radius: 5; color: tile.selected ? theme.selection : tile.hovered ? theme.hover : "#2b2e34"; border.color: tile.selected || tile.activeFocus ? theme.accent : "#41454e" }
                                        contentItem: Item {
                                            Rectangle {
                                                id: thumbnail
                                                x: 3; y: 3
                                                width: parent.width - 6
                                                height: 88
                                                color: "#17191e"
                                                clip: true
                                                Image {
                                                    anchors.fill: parent
                                                    source: tile.modelData.thumbnail
                                                    asynchronous: true
                                                    fillMode: Image.PreserveAspectFit
                                                    sourceSize.width: 320
                                                }
                                                AppIcon { anchors.centerIn: parent; name: tile.modelData.kind === "GIF" ? "image" : "film"; color: "#555f6e"; width: 28; height: 28; visible: tile.modelData.thumbnail === "" }
                                                Rectangle {
                                                    anchors.left: parent.left; anchors.top: parent.top; anchors.margins: 5
                                                    width: 36; height: 17; radius: 3; color: "#c0202329"
                                                    AppLabel { anchors.centerIn: parent; text: tile.modelData.kind === "GIF" ? "GIF" : "VIDEO"; font.pixelSize: 8; font.weight: Font.DemiBold }
                                                }
                                                Rectangle {
                                                    anchors.right: parent.right; anchors.bottom: parent.bottom; anchors.margins: 5
                                                    visible: tile.selected
                                                    width: 20; height: 20; radius: 3; color: theme.accent
                                                    AppIcon { anchors.centerIn: parent; name: playback.playing ? "play" : "pause"; width: 13; height: 13; color: "#18253b" }
                                                }
                                            }
                                            AppLabel { x: 9; y: 96; width: parent.width - 18; text: app.displayName(tile.modelData.name); font.pixelSize: 11; color: tile.selected ? "#edf3ff" : theme.text }
                                        }
                                        ToolTip.visible: hovered
                                        ToolTip.delay: 700
                                        ToolTip.text: modelData.name
                                    }
                                }
                                Column {
                                    anchors.centerIn: parent
                                    visible: app.folderClips.length === 0
                                    spacing: 9
                                    AppIcon { anchors.horizontalCenter: parent.horizontalCenter; name: "folder"; width: 26; height: 26; color: "#747e8f" }
                                    AppLabel { anchors.horizontalCenter: parent.horizontalCenter; text: app.activeFolder ? "No clips in this folder" : app.savedFolders.length ? "Choose a folder tab" : "Add a folder to get started"; color: "#bac0cb" }
                                    AppLabel { anchors.horizontalCenter: parent.horizontalCenter; text: "Use Add folder, or import individual videos and GIFs"; font.pixelSize: 11; color: theme.muted }
                                }
                                AppLabel { anchors.centerIn: parent; text: "No matching clips"; color: theme.muted; visible: app.folderClips.length > 0 && mediaGrid.count === 0 }
                                DropArea {
                                    anchors.fill: parent
                                    onDropped: drop => {
                                        if (drop.hasUrls) {
                                            for (const file of drop.urls) bin.import_clip(file.toString())
                                            app.showImportedFiles(drop.urls.map(url => url.toString()))
                                            drop.acceptProposedAction()
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                Rectangle {
                    id: inspector
                    visible: !app.sidebarCollapsed
                    SplitView.preferredWidth: 360
                    SplitView.minimumWidth: 280
                    SplitView.maximumWidth: Math.max(280, horizontalSplit.width - 480)
                    clip: true
                    color: theme.panel
                    ColumnLayout {
                        anchors.fill: parent
                        spacing: 0
                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.margins: 12
                            spacing: 7
                            AppLabel { Layout.fillWidth: true; text: "LIVE · " + app.liveName; color: app.liveUrl ? theme.green : theme.muted; font.pixelSize: 11 }
                            AppButton { Layout.fillWidth: true; text: app.transitioning ? "Transitioning…" : "Take  ·  Ctrl+Enter"; primary: true; enabled: app.canTake; onClicked: app.takePreview() }
                            AppLabel { Layout.fillWidth: true; text: app.transitionError || (app.pendingChanges ? "Changes pending" : app.liveUrl ? "Live settings match preview" : "First selected clip goes live"); color: app.pendingChanges ? theme.accent : theme.muted; font.pixelSize: 11 }
                            RowLayout {
                                Layout.fillWidth: true
                                enabled: !app.transitioning
                                AppComboBox {
                                    Layout.fillWidth: true
                                    model: ["Crossfade", "Dither", "Block dissolve", "Diamond sweep", "Ripple reveal", "Pattern sweep", "Mario pixelation", "Pixel melt"]
                                    currentIndex: app.transitionStyle
                                    onActivated: app.transitionStyle = currentIndex
                                }
                                AppLabel { text: (app.transitionDuration / 1000).toFixed(1) + " s"; color: theme.muted }
                            }
                            AppSlider {
                                Layout.fillWidth: true
                                enabled: !app.transitioning
                                from: 200; to: 3000; stepSize: 100
                                value: app.transitionDuration
                                onMoved: app.transitionDuration = value
                                Accessible.name: "Transition duration"
                            }
                            RowLayout {
                                AppButton { Layout.fillWidth: true; text: "Effects"; checked: app.effectsTab; onClicked: app.effectsTab = true }
                                AppButton { Layout.fillWidth: true; text: "Output"; checked: !app.effectsTab; onClicked: app.effectsTab = false }
                            }
                        }
                        EffectsPanel {
                            id: effectPanel
                            previewItem: preview
                            hasFrame: playback.loaded && app.frameCount > 0
                            clockTime: app.effectTime
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.margins: 12
                            visible: app.effectsTab
                            library: effectLibrary
                            stack: app.previewEffects
                            onEdited: stack => app.previewEffects = stack
                        }
                        ColumnLayout {
                        visible: !app.effectsTab
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: 0
                        RowLayout {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 38
                            Layout.leftMargin: 16
                            spacing: 8
                            AppIcon { name: "screen"; color: theme.muted; implicitWidth: 16; implicitHeight: 16 }
                            AppLabel { text: "Output"; font.weight: Font.DemiBold }
                            Item { Layout.fillWidth: true }
                        }
                        Rectangle { Layout.fillWidth: true; height: 1; color: theme.divider }
                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.margins: 16
                            spacing: 12
                            AppLabel { text: "Display"; color: theme.muted; font.pixelSize: 11 }
                            AppComboBox {
                                id: screenPicker
                                Layout.fillWidth: true
                                model: Qt.application.screens.map((screen, i) => (i + 1) + " · " + screen.width + " × " + screen.height)
                                currentIndex: {
                                    const index = Qt.application.screens.findIndex(s => s.name === app.preferredOutputScreen)
                                    return index >= 0 ? index : 0
                                }
                                onActivated: {
                                    const target = Qt.application.screens[currentIndex]
                                    if (!target) return
                                    app.preferredOutputScreen = target.name
                                    if (app.outputWanted) app.showOutput(app.outputFullscreenWanted)
                                }
                            }
                            AppButton { Layout.fillWidth: true; text: "Fullscreen output"; glyph: "fullscreen"; primary: true; tip: "Only the output goes fullscreen · F11"; onClicked: app.showOutput(true) }
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6
                                AppButton { Layout.fillWidth: true; text: "Windowed"; glyph: "window"; onClicked: app.showOutput(false) }
                                AppButton { text: "Hide"; enabled: app.output && app.output.visible; onClicked: app.hideOutput() }
                            }
                            AppButton { Layout.fillWidth: true; text: "Recover windows"; tip: "Reopen output and bring controls on-screen · Ctrl+Shift+R"; onClicked: app.recoverWindows() }
                            AppLabel { Layout.fillWidth: true; text: "F11 toggles output fullscreen. Controls stay windowed. Esc restores the output."; wrapMode: Text.WordWrap; color: theme.muted; font.pixelSize: 10; lineHeight: 1.35 }
                            Item { height: 4 }
                            Rectangle { Layout.fillWidth: true; height: 1; color: theme.stroke }
                            Item { height: 3 }
                            AppLabel { text: "Scaling"; color: theme.muted; font.pixelSize: 11 }
                            RowLayout {
                                spacing: 4
                                Repeater {
                                    model: ["Fit", "Fill", "Stretch"]
                                    AppButton {
                                        required property int index
                                        required property string modelData
                                        Layout.fillWidth: true
                                        text: modelData
                                        checked: app.fitMode === [VideoOutput.PreserveAspectFit, VideoOutput.PreserveAspectCrop, VideoOutput.Stretch][index]
                                        onClicked: app.fitMode = [VideoOutput.PreserveAspectFit, VideoOutput.PreserveAspectCrop, VideoOutput.Stretch][index]
                                    }
                                }
                            }
                            AppLabel { text: app.fitMode === VideoOutput.PreserveAspectFit ? "Keep the entire image visible" : app.fitMode === VideoOutput.PreserveAspectCrop ? "Fill the display, crop the edges" : "Stretch to the display dimensions"; font.pixelSize: 10; color: theme.muted; Layout.fillWidth: true; wrapMode: Text.WordWrap }
                            Item { height: 4 }
                            Rectangle { Layout.fillWidth: true; height: 1; color: theme.stroke }
                            Item { height: 3 }
                            AppButton { Layout.fillWidth: true; glyph: "blackout"; text: app.blackout ? "Restore output" : "Blackout"; checked: app.blackout; danger: app.blackout; tip: "Toggle output blackout · B"; onClicked: app.blackout = !app.blackout }
                            AppLabel { text: "Playback keeps running during blackout."; color: theme.muted; font.pixelSize: 10; Layout.fillWidth: true; wrapMode: Text.WordWrap }
                        }
                        Item { Layout.fillHeight: true }
                        }
                    }
                }
            }
            Rectangle {
                Layout.fillWidth: true
                height: errorLabel.text.length ? 34 : 0
                visible: height > 0
                color: "#39292e"
                AppLabel { id: errorLabel; anchors.fill: parent; anchors.leftMargin: 14; text: preview.shaderError || (app.output ? app.output.shaderError : "") || playback.failure || playback.errorString || livePlayback.failure || livePlayback.errorString || bin.error; color: theme.red; font.pixelSize: 11 }
            }
            Rectangle {
                Layout.fillWidth: true
                height: 27
                color: "#202227"
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    spacing: 7
                    AppLabel { text: "Space"; color: "#bbc2ce"; font.pixelSize: 10 }
                    AppLabel { text: "Preview play / pause"; color: "#737d8c"; font.pixelSize: 10 }
                    Item { width: 10 }
                    AppLabel { text: "B"; color: "#bbc2ce"; font.pixelSize: 10 }
                    AppLabel { text: "Blackout"; color: "#737d8c"; font.pixelSize: 10 }
                    Item { Layout.fillWidth: true }
                    AppLabel { text: "Ctrl+Enter · Take preview live"; color: "#737d8c"; font.pixelSize: 10 }
                }
            }
        }
    }

    // Automated startup + decode smoke test; exits instead of leaving windows open.
    Component.onCompleted: {
        const initialScreens = Qt.application.screens
        const initialOutput = initialScreens.find(s => !app.screen || s.name !== app.screen.name) || initialScreens[0]
        preferredOutputScreen = initialOutput ? initialOutput.name : ""
        displayReady = true
        Qt.callLater(() => app.recoverControls(false))
        for (const screen of Qt.application.screens)
            console.info("DISPLAY", screen.name, screen.virtualX, screen.virtualY, screen.width, screen.height)
        if (app.savedFolders.length === 1) app.openSavedFolder(app.savedFolders[0])
        if (bin.startup_folder.length) {
            bin.import_folder(bin.startup_folder)
            app.activeFolder = bin.startup_folder.endsWith("/") ? bin.startup_folder : bin.startup_folder + "/"
        }
        if (bin.smoke_enabled) {
            app.smokeCheck(app.transitionStyle === 0, "Crossfade is the startup default")
            app.smokeImmediateTake = true
            bin.import_clip(bin.smoke_source)
            app.showImportedFiles([bin.smoke_source])
            if (app.clips.length > 0) app.selectClip(app.clips.find(clip => clip.url === bin.smoke_source) || app.clips[0])
            app.showOutput(false)
        }
    }
    Timer {
        interval: 500
        running: bin.smoke_enabled
        repeat: true
        onTriggered: {
            app.smokeTick++
            if (app.smokeTick === 3) playback.toggle_pause()
            if (app.smokeTick === 4) {
                app.pausedFrameCount = app.frameCount
                app.showOutput(false)
            }
            if (app.smokeTick === 5) {
                app.smokeFailed = app.frameCount !== app.pausedFrameCount || playback.playing
                app.blackout = true
            }
            if (app.smokeTick === 6) {
                app.smokeFailed = app.smokeFailed || !app.output.blackout
                app.blackout = false
                playback.restart()
            }
            if (app.smokeTick === 7) {
                app.previewSpeed = 1.75
                app.smokeCheck(playback.playbackRate === 1.75 && app.livePlayback.playbackRate === 1 && app.pendingChanges, "speed edit affects preview only")
                app.smokeCheck(app.liveUrl === bin.smoke_source && app.livePlayback.playing, "first clip auto-live; preview pause leaves live running")
                const catalog = JSON.parse(effectLibrary.catalog)
                app.smokeCheck(catalog.length >= 12 && !effectLibrary.error.length, "bundled shader discovery")
                const invert = catalog.find(effect => effect.id === "invert")
                if (invert) app.previewEffects = [Object.assign({}, invert, {enabled:true,amount:1,values:[]})]
                app.effectsTab = true
                importer.open()
            }
            if (app.smokeTick === 8) {
                app.smokeCheck(importer.visible && !!importer.listing.entries, "importer browsing")
                importer.close()
                app.smokeCheck(app.liveEffects.length === 0 && app.pendingChanges, "effect stays in preview until Take")
                preview.grabToImage(result => result.saveToFile("/tmp/effect-preview-before-take.png"))
                app.output.captureItem.grabToImage(result => result.saveToFile("/tmp/effect-live-before-take.png"))
            }
            if (app.smokeTick === 9) {
                // WSLg may suspend presentation while the importer covers the
                // preview. Allow a render turn after closing it before Take.
                app.smokeCheck(preview.shaderReady && !preview.shaderError.length, "preview shader compiled")
                app.takePreview()
            }
            if (app.smokeTick === 10) {
                app.smokeCheck(app.liveSpeed === 1.75 && app.livePlayback.playbackRate === 1.75, "Take commits playback speed")
                app.smokeCheck(app.liveEffects.length === 1 && !app.pendingChanges, "effect Take commits snapshot")
                const next = app.copy(app.previewEffects)
                if (next.length) next[0].amount = 0.25
                app.previewEffects = next
                app.smokeCheck(app.liveEffects.length && app.liveEffects[0].amount === 1 && app.pendingChanges, "preview parameter change cannot mutate live snapshot")
            }
            if (app.smokeTick === 10) app.showOutput(true)
            if (app.smokeTick === 11) {
                const target = Qt.application.screens[screenPicker.currentIndex]
                const centerX = app.output.x + app.output.width / 2
                const centerY = app.output.y + app.output.height / 2
                const onTarget = centerX >= target.virtualX && centerX < target.virtualX + target.width
                    && centerY >= target.virtualY && centerY < target.virtualY + target.height
                app.smokeFailed = app.smokeFailed || app.output.visibility !== Window.FullScreen
                    || app.visibility === Window.FullScreen || !onTarget
                console.info("FULLSCREEN", "output", app.output.visibility, "controls", app.visibility,
                    "target", target.name, "actual", app.output.x, app.output.y, app.output.width, app.output.height, "onTarget", onTarget)
                app.output.restoreWindow()
            }
            if (app.smokeTick === 12) {
                app.smokeCheck(!app.output.shaderError.length, "live shader rendering")
                app.output.captureItem.grabToImage(result => result.saveToFile("/tmp/effect-live-after-take.png"))
                const catalog = JSON.parse(effectLibrary.catalog)
                app.previewEffects = catalog.filter(effect => ["hue-shift", "invert", "light-wash", "mirror", "pixelate", "scanlines"].includes(effect.id)).map(effect => Object.assign({}, effect, {enabled:true,amount:0.6,values:effect.parameters.map(p => p.default)}))
            }
            if (app.smokeTick === 13) {
                app.smokeCheck(preview.shaderReady && !preview.shaderError.length, "six shader passes compile together " + preview.diagnostics)
                const next = app.copy(app.previewEffects).reverse()
                if (next.length) next[0].enabled = false
                app.previewEffects = next
            }
            if (app.smokeTick === 14) {
                app.smokeCheck(preview.shaderReady && !preview.shaderError.length, "reorder and bypass effects " + preview.diagnostics)
                if (bin.smoke_other.length) {
                    bin.import_clip(bin.smoke_other)
                    app.showImportedFiles([bin.smoke_other])
                    const other = app.clips.find(clip => clip.url === bin.smoke_other)
                    app.smokeCheck(!!other, "second clip import")
                    if (other) app.selectClip(other)
                }
            }
            if (app.smokeTick === 15 && bin.smoke_other.length) {
                app.smokeCheck(app.liveUrl === bin.smoke_source && app.livePlayback.playing && app.selectedUrl === bin.smoke_other, "auditioning another clip leaves live untouched")
                app.smokeCheck(app.canTake, "replacement clip is prepared")
                app.takePreview()
            }
            if (app.smokeTick === 16 && bin.smoke_other.length) {
                app.smokeCheck(app.liveUrl === bin.smoke_other && app.liveEffects.length === 6 && !app.pendingChanges, "clip and complete effect stack commit together")
                workspace.grabToImage(result => result.saveToFile("/tmp/effects-stack-ui.png"))
                app.previewEffects = []
            }
            if (app.smokeTick === 17) {
                app.smokeCheck(preview.shaderReady && !preview.shaderError.length, "removing preview effects restores raw video")
                if (bin.smoke_other.length) app.smokeCheck(app.liveEffects.length === 6, "removing preview effects leaves live snapshot intact")
            }
            if (app.smokeTick === 18) {
                app.smokeLiveBeforeFailure = app.liveUrl
                app.selectClip({url: "file:///missing-visuals-smoke.gif", name: "Missing file"})
            }
            if (app.smokeTick === 19) {
                app.smokeCheck(app.liveUrl === app.smokeLiveBeforeFailure && app.livePlayback.playing && !app.canTake && playback.failure.length > 0, "failed preview load cannot replace live output")
                const clip = app.clips.find(clip => clip.url === app.liveUrl)
                if (clip) app.selectClip(clip)
                app.previewEffects = app.copy(app.liveEffects)
            }
            if (app.smokeTick === 21) {
                app.effectsTab = true
                effectPanel.browsing = true
                inspector.SplitView.preferredWidth = 460
                mediaPanel.SplitView.preferredHeight = 340
            }
            if (app.smokeTick === 22) {
                app.smokeCheck(inspector.width >= 450 && mediaPanel.height >= 330 && Math.abs(preview.width / preview.height - 16 / 9) < 0.02, "resizable panels retain preview aspect ratio")
                app.smokeCheck(effectPanel.previewCardCount >= 6 && effectPanel.cardReady(0), "live effect preview cards render")
                app.smokeCheck(effectPanel.isToggle({min:0,max:1,step:1}) && !effectPanel.isToggle({min:0,max:1,step:0.01}), "binary parameters use toggles")
                workspace.grabToImage(result => result.saveToFile("/tmp/effect-gallery.png"))
                app.toggleMediaBin()
            }
            if (app.smokeTick === 23) {
                app.smokeCheck(app.binCompact && mediaPanel.height <= 50, "media bin collapses")
                app.toggleMediaBin()
                app.sidebarCollapsed = true
            }
            if (app.smokeTick === 24) {
                app.smokeCheck(!inspector.visible && verticalSplit.width >= horizontalSplit.width - 10, "sidebar collapses")
                app.sidebarCollapsed = false
                effectPanel.addEffect(0)
            }
            if (app.smokeTick === 25) {
                app.smokeCheck(app.pendingChanges && app.previewEffects.length === app.liveEffects.length + 1 && !effectPanel.browsing, "gallery selection adds only to preview stack")
            }
            if (app.smokeTick === 26) {
                const catalog = JSON.parse(effectLibrary.catalog)
                app.previewEffects = catalog.filter(effect => ["edge-detect", "frosted-glass", "kaleidoscope", "chromatic-split", "liquid-warp", "solarize"].includes(effect.id)).map(effect => Object.assign({}, effect, {enabled:true,amount:0.5,values:effect.parameters.map(p => p.default)}))
            }
            if (app.smokeTick === 27) {
                app.smokeCheck(app.previewEffects.length === 6 && preview.shaderReady && !preview.shaderError.length, "new post-processing shader stack renders")
                app.previewEffects = []
                effectPanel.browsing = true
                inspector.SplitView.preferredWidth = 500
            }
            if (app.smokeTick === 29) {
                workspace.grabToImage(result => result.saveToFile("/tmp/post-effects-gallery.png"))
            }
            if (app.smokeTick === 30) {
                app.smokeImmediateTake = false
                app.transitionDuration = 200
                app.previewSpeed = 0.75
                app.takePreview()
                app.smokeCheck(app.transitioning && !app.canTake && app.liveSpeed !== 0.75, "crossfade defers commit and prevents duplicate Take")
                app.previewSpeed = 1.25
            }
            if (app.smokeTick === 32) {
                app.smokeCheck(!app.transitioning && app.transitionProgress === 0 && app.liveSpeed === 0.75 && app.pendingChanges, "crossfade completes with Take-time snapshot")
            }
            if (app.smokeTick === 33) {
                app.selectClip(app.clips.find(clip => clip.url === bin.smoke_source))
                app.transitionDuration = 1000
            }
            if (app.smokeTick === 34) app.takePreview()
            if (app.smokeTick === 35) {
                app.smokeCheck(app.transitioning && app.transitionProgress > 0 && app.transitionProgress < 1
                    && app.liveUrl === bin.smoke_other && playback.playing && app.livePlayback.playing,
                    "crossfade overlaps two playing clips before promotion")
                app.output.captureItem.grabToImage(result => result.saveToFile("/tmp/crossfade-midpoint.png"))
            }
            if (app.smokeTick === 37)
                app.smokeCheck(!app.transitioning && app.liveUrl === bin.smoke_source && !app.output.transitionActive,
                    "crossfade promotes incoming clip and releases temporary layer")
            if (app.smokeTick >= 38 && app.smokeTick <= 72) {
                const offset = app.smokeTick - 38
                const style = Math.floor(offset / 5) + 1
                const phase = offset % 5
                if (phase === 0) {
                    app.transitionStyle = style
                    const next = app.liveUrl === bin.smoke_source ? bin.smoke_other : bin.smoke_source
                    app.selectClip(app.clips.find(clip => clip.url === next))
                }
                if (phase === 1) app.takePreview()
                if (phase === 2) {
                    app.smokeCheck(app.transitioning && app.transitionProgress > 0 && app.transitionProgress < 1
                        && !app.output.incomingError.length, "shader transition midpoint " + style)
                    app.output.captureItem.grabToImage(result => result.saveToFile("/tmp/transition-" + style + ".png"))
                }
                if (phase === 4) app.smokeCheck(!app.transitioning && app.liveUrl === app.selectedUrl
                    && !app.output.transitionActive && !app.transitionError.length, "shader transition completes " + style)
            }
            if (app.smokeTick === 73) {
                app.smokeOutputBefore = app.output
                app.smokeLiveBeforeDisplayChange = app.liveUrl
                const screens = Array.from(Qt.application.screens)
                screens.reverse()
                screens.push({name:"test-unrelated",virtualX:99999,virtualY:0,width:640,height:480,devicePixelRatio:1})
                app.reconcileDisplays(screens)
                app.smokeCheck(app.output === app.smokeOutputBefore && app.liveUrl === app.smokeLiveBeforeDisplayChange,
                    "unrelated display addition/reorder preserves output and playback")
                app.previewSpeed = 1.1
                app.transitionDuration = 3000
                app.takePreview()
            }
            if (app.smokeTick === 74) {
                app.reconcileDisplays([])
                app.smokeCheck(!app.output && !app.transitioning && app.outputWanted
                    && app.liveUrl === app.smokeLiveBeforeDisplayChange && app.livePlayback.playing,
                    "display loss cancels transition without stopping live decoder")
            }
            if (app.smokeTick === 75) app.reconcileDisplays(Qt.application.screens)
            if (app.smokeTick === 76) {
                app.smokeCheck(app.output && app.output.visible && app.output.presentedFrames > 2,
                    "display return recreates a presenting output")
                app.output.close()
                app.reconcileDisplays(Qt.application.screens)
                app.smokeCheck(!app.outputWanted && !app.output.visible, "closed output stays closed on display events")
            }
            if (app.smokeTick === 77) app.showOutput(false)
            if (app.smokeTick === 78) {
                app.smokeCheck(app.output.visible && app.output.presentedFrames > 2 && !app.transitioning,
                    "closed output can reopen")
                app.x = -100000; app.y = -100000
                app.recoverControls(true)
                app.smokeCheck(app.x > -100000 && app.y > -100000 && app.visibility !== Window.FullScreen,
                    "offscreen controls return windowed")
                app.smokeOutputBefore = null
            }
            if (app.smokeTick < 79) return
            stop()
            const passed = mediaGrid.count >= 1 && mediaGrid.height >= 100 && mediaGrid.width >= 180 && app.clips.length >= 1 && app.clips[0].thumbnail.length > 0 && app.previewFrames > 25 && app.outputFrames > 25 && playback.errorString === "" && app.output.visible && app.output.presentedFrames > 2
                && !app.smokeFailed && !preview.shaderError.length && !app.output.shaderError.length
            console.log("SMOKE", passed ? "PASS" : "FAIL", "preview", app.previewFrames, "output", app.outputFrames, "presented", app.output.presentedFrames, playback.errorString, bin.error)
            app.output.captureItem.grabToImage(result => {
                result.saveToFile("/tmp/arena-output.png")
                workspace.grabToImage(previewImage => {
                    previewImage.saveToFile("/tmp/arena-preview.png")
                    Qt.exit(passed ? 0 : 2)
                })
            })
        }
    }
}
