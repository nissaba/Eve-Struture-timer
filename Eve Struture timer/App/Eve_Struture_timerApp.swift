//
//  Eve_Struture_timerApp.swift
//  Eve Struture timer
//
//  Created by Pascale on 2025-03-07.
//

import SwiftData
import SwiftUI
import TipKit

/// Main entry point of the application.
@main
struct MyApp: App {
    private let modelContainer: ModelContainer

    @StateObject private var selectionModel = SelectionModel()
    @StateObject private var accountStore: CharacterAccountStore
    @StateObject private var userFeedback = UserFeedback()
    @StateObject private var reinforcementUndo = ReinforcementUndoSupport()
    @State private var showingAbout = false
    @State private var showingHelp = false

    init() {
        let container: ModelContainer
        do {
            container = try ModelContainer(
                for: ReinforcementTimeEvent.self, CharacterData.self
            )
        } catch {
            fatalError("Failed to create ModelContainer: \(error)")
        }
        self.modelContainer = container
        _accountStore = StateObject(
            wrappedValue: CharacterAccountStore(modelContext: container.mainContext)
        )
        OnboardingTips.configure()
    }

    var body: some Scene {
        Window(.eveStructureTimer, id: "mainWindow") {
            MainTabView()
                .frame(minWidth: 640, idealWidth: 760, minHeight: 520, idealHeight: 720)
                .overlay {
                    FeedbackBannerOverlay(feedback: userFeedback)
                }
                .sheet(isPresented: $showingAbout) {
                    AboutThisAppView(onClose: { showingAbout = false })
                }
                .sheet(isPresented: $showingHelp) {
                    HelpView(closeAction: { showingHelp = false })
                }
                .alert(.missingRole, isPresented: $accountStore.showRoleAlert) {
                    Button(.ok, role: .cancel) {}
                } message: {
                    Text(.youDoNotHaveTheRequiredStationManagerRoleToAddCorporationStructureTimers)
                }
                .alert(
                    .error,
                    isPresented: Binding(
                        get: { accountStore.loginError != nil },
                        set: { if !$0 { accountStore.clearLoginError() } }
                    )
                ) {
                    Button(.ok, role: .cancel) {
                        accountStore.clearLoginError()
                    }
                } message: {
                    if let error = accountStore.loginError {
                        Text(error.localizedDescription)
                    }
                }
        }
        .environmentObject(selectionModel)
        .environmentObject(accountStore)
        .environmentObject(userFeedback)
        .environmentObject(reinforcementUndo)
        .defaultSize(width: 760, height: 720)
        .windowResizability(.contentMinSize)
        .modelContainer(modelContainer)
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button(.aboutThisApp) {
                    showingAbout = true
                }
            }
            CommandGroup(replacing: .help) {
                Button(.eveStructureTimerHelp) {
                    showingHelp = true
                }
                .keyboardShortcut("?", modifiers: .command)
            }

            if FeatureFlags.eveOnlineSSO {
                CommandMenu(.eveEsi) {
                    LoginButton()
                        .environmentObject(accountStore)
                }
            }

            CommandMenu(.eventsMenu) {
                EditEventButton().keyboardShortcut("E")
                AddEventToCalendarButton().keyboardShortcut("F")
                Divider()
                DeleteEventButton().keyboardShortcut("G")
            }

            CommandGroup(after: .undoRedo) {
                Button {
                    let name = reinforcementUndo.undoDelete(using: modelContainer.mainContext)
                    if let name {
                        userFeedback.showTimerSaved(systemName: name)
                    }
                } label: {
                    Text(LocalizedStringResource("Undo Delete Timer"))
                }
                .keyboardShortcut("z")
                .disabled(!reinforcementUndo.canUndoDelete)
            }
        }
    }
}
