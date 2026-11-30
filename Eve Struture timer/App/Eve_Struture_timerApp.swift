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
                .frame(minWidth: 380, idealWidth: 440, minHeight: 520, idealHeight: 720)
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
        }
        .environmentObject(selectionModel)
        .environmentObject(accountStore)
        .environmentObject(userFeedback)
        .defaultSize(width: 440, height: 720)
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
        }
    }
}
