//
//  Eve_Struture_timerApp.swift
//  Eve Struture timer
//
//  Created by Pascale on 2025-03-07.
//

import SwiftData
import SwiftUI

/// Main entry point of the application.
/// Sets up the main window scene with the title "Mercenary Den Ref Timers".
@main
struct MyApp: App {
    @StateObject private var selectionModel = SelectionModel()
    @StateObject private var oAuthManager = AuthManager()
    @StateObject private var userFeedback = UserFeedback()
    @State private var showingAbout = false
    @State private var showingHelp = false

    var body: some Scene {
        Window(.eveStructureTimer, id: "mainWindow") {
            MainTabView()
                .frame(width: 400, height: 700)
                .overlay {
                    FeedbackBannerOverlay(feedback: userFeedback)
                }
                .sheet(isPresented: $showingAbout) {
                    AboutThisAppView(onClose: { showingAbout = false })
                }
                .sheet(isPresented: $showingHelp){
                    HelpView(closeAction: {showingHelp = false})
                }
                .alert(.missingRole, isPresented: $oAuthManager.showRoleAlert) {
                    Button(.ok, role: .cancel) {}
                } message: {
                    Text(.youDoNotHaveTheRequiredStationManagerRoleToAddCorporationStructureTimers)
                }
        }
        .environmentObject(selectionModel)
        .environmentObject(oAuthManager)
        .environmentObject(userFeedback)
        .windowResizability(.contentSize)
        .modelContainer(for: ReinforcementTimeEvent.self)
        //.commandsRemoved()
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
                CommandMenu(.eveEsi){
                    LoginButton()
                        .environmentObject(oAuthManager)
                        .keyboardShortcut("L")
                }
            }

            CommandMenu("Events") {
                EditEventButton().keyboardShortcut("E")  // Keyboard shortcut for quick access.
                AddEventToCalendarButton().keyboardShortcut("F")
                Divider()
                DeleteEventButton().keyboardShortcut("G")
            }
        }
    }
}
