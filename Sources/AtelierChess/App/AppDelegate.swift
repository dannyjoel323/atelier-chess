import AppKit
import SwiftUI

@MainActor
public final class AppDelegate: NSObject, NSApplicationDelegate {
    private var mainWindow: NSWindow?
    private var prefsWindow: NSWindow?

    public func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        buildMenuBar()

        let state = ChessAppState.shared
        let contentView = NSHostingView(rootView: MainStudioView(state: state))

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 920, height: 840),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "Atelier Chess"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.appearance = NSAppearance(named: .aqua)
        window.backgroundColor = NSColor(calibratedRed: 0.957, green: 0.945, blue: 0.910, alpha: 1)
        window.contentView = contentView
        window.center()
        window.makeKeyAndOrderFront(nil)
        self.mainWindow = window

        NSApp.activate(ignoringOtherApps: true)
    }

    public func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    public func applicationWillTerminate(_ notification: Notification) {
        Task {
            await StockfishEngine.shared.shutdown()
        }
    }

    @objc private func newMatchAction() { ChessAppState.shared.startNewGame() }
    @objc private func undoAction() { ChessAppState.shared.undoMove() }
    @objc private func redoAction() { ChessAppState.shared.redoMove() }
    @objc private func flipBoardAction() {
        ChessAppState.shared.orientation = ChessAppState.shared.orientation.opposite
    }
    @objc private func toggleDrawerAction() {
        withAnimation(.easeInOut(duration: 0.22)) {
            ChessAppState.shared.isInspectorOpen.toggle()
        }
    }
    @objc private func toggleCoordsAction() { ChessAppState.shared.showCoordinates.toggle() }
    @objc private func toggleBlindfoldAction() { ChessAppState.shared.blindfoldMode.toggle() }

    @objc private func selectEdition(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String, let ed = BoardEdition(rawValue: raw) {
            ChessAppState.shared.boardEdition = ed
        }
    }

    @objc private func selectPersonality(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String, let p = AIPersonalityID(rawValue: raw) {
            ChessAppState.shared.startNewGame(mode: .vsAI, personality: p)
        }
    }

    @objc private func openTab(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String, let tab = InspectorTab(rawValue: raw) {
            ChessAppState.shared.activeTab = tab
            ChessAppState.shared.isInspectorOpen = true
        }
    }

    @objc private func openPreferences() {
        if prefsWindow == nil {
            let hosting = NSHostingView(rootView: PreferencesView(state: ChessAppState.shared))
            let win = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 440, height: 360),
                styleMask: [.titled, .closable],
                backing: .buffered,
                defer: false
            )
            win.title = "Atelier Chess Preferences"
            win.contentView = hosting
            win.center()
            win.isReleasedWhenClosed = false
            prefsWindow = win
        }
        prefsWindow?.makeKeyAndOrderFront(nil)
    }

    private func buildMenuBar() {
        let mainMenu = NSMenu()

        // App Menu
        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "About Atelier Chess", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        let prefsItem = NSMenuItem(title: "Preferences…", action: #selector(openPreferences), keyEquivalent: ",")
        appMenu.addItem(prefsItem)
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit Atelier Chess", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        mainMenu.addItem(appItem)

        // Game Menu
        let gameItem = NSMenuItem()
        let gameMenu = NSMenu(title: "Game")
        gameMenu.addItem(withTitle: "New Match", action: #selector(newMatchAction), keyEquivalent: "n")
        gameMenu.addItem(.separator())
        gameMenu.addItem(withTitle: "Undo Move", action: #selector(undoAction), keyEquivalent: "z")
        let redoItem = NSMenuItem(title: "Redo Move", action: #selector(redoAction), keyEquivalent: "Z")
        redoItem.keyEquivalentModifierMask = [.command, .shift]
        gameMenu.addItem(redoItem)
        gameMenu.addItem(.separator())
        gameMenu.addItem(withTitle: "Flip Board", action: #selector(flipBoardAction), keyEquivalent: "f")
        gameItem.submenu = gameMenu
        mainMenu.addItem(gameItem)

        // Opponent Menu
        let oppItem = NSMenuItem()
        let oppMenu = NSMenu(title: "Opponent")
        for p in AIPersonalityID.allCases {
            let item = NSMenuItem(title: p.displayName, action: #selector(selectPersonality(_:)), keyEquivalent: "")
            item.representedObject = p.rawValue
            oppMenu.addItem(item)
        }
        oppItem.submenu = oppMenu
        mainMenu.addItem(oppItem)

        // Board Menu
        let boardItem = NSMenuItem()
        let boardMenu = NSMenu(title: "Board")
        for (idx, ed) in BoardEdition.allCases.enumerated() {
            let item = NSMenuItem(title: ed.title, action: #selector(selectEdition(_:)), keyEquivalent: "\(idx + 1)")
            item.representedObject = ed.rawValue
            boardMenu.addItem(item)
        }
        boardMenu.addItem(.separator())
        boardMenu.addItem(withTitle: "Toggle Coordinates", action: #selector(toggleCoordsAction), keyEquivalent: "l")
        boardMenu.addItem(withTitle: "Toggle Blindfold Mode", action: #selector(toggleBlindfoldAction), keyEquivalent: "b")
        boardMenu.addItem(withTitle: "Toggle Side Drawer", action: #selector(toggleDrawerAction), keyEquivalent: "k")
        boardItem.submenu = boardMenu
        mainMenu.addItem(boardItem)

        // Training Menu
        let trainItem = NSMenuItem()
        let trainMenu = NSMenu(title: "Training")
        for tab in InspectorTab.allCases {
            let item = NSMenuItem(title: tab.rawValue, action: #selector(openTab(_:)), keyEquivalent: "")
            item.representedObject = tab.rawValue
            trainMenu.addItem(item)
        }
        trainItem.submenu = trainMenu
        mainMenu.addItem(trainItem)

        NSApp.mainMenu = mainMenu
    }
}
