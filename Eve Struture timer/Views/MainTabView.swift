//
//  MainTabView.swift
//  Eve Struture timer
//

import SwiftUI

/// Root window content: character sidebar + timers / EVE calendar detail.
struct MainTabView: View {
    var body: some View {
        if FeatureFlags.eveOnlineSSO {
            NavigationSplitView {
                CharacterSidebarView()
                    .navigationSplitViewColumnWidth(min: 200, ideal: 228, max: 300)
            } detail: {
                detailTabs
            }
        } else {
            EventList()
        }
    }

    private var detailTabs: some View {
        TabView {
            EventList()
                .tabItem {
                    Label(.timersTab, systemImage: "shield.lefthalf.filled")
                }
                .accessibilityLabel(Text(.timersTab))

            EveCalendarListView()
                .tabItem {
                    Label(.eveCalendar, systemImage: "calendar")
                }
                .accessibilityLabel(Text(.eveCalendar))
        }
    }
}
