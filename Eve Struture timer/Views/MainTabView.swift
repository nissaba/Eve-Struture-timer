//
//  MainTabView.swift
//  Eve Struture timer
//

import SwiftUI

/// Root window content: structure timers and (when SSO is enabled) EVE calendar.
struct MainTabView: View {
    var body: some View {
        if FeatureFlags.eveOnlineSSO {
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
        } else {
            EventList()
        }
    }
}
