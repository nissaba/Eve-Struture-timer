//
//  AddEventToCalendarButton.swift
//  Eve Struture timer
//
//  Created by Pascale on 2025-05-19.
//

import SwiftUI
import SwiftData

/// A button that adds the currently selected reinforcement event to the user's calendar.
///
/// Uses the focused value from the environment to access the selected event.
/// The button is disabled if no event is selected.
/// When pressed, it calls the event's `addToCalendar()` method.
struct AddEventToCalendarButton: View {
    @Environment(\.modelContext) private var context
    @EnvironmentObject private var userFeedback: UserFeedback
    @FocusedValue(\.selectedEvent) var selectedEvent
    
    @State private var showErrorAlert = false
    @State private var errorMessage: String? = nil
    
    private var isInCalendar: Bool {
        selectedEvent?.wrappedValue?.calendarEventUUID != nil
    }
    
    var body: some View {
        Button {
            guard let event = selectedEvent?.wrappedValue else { return }
            Task { @MainActor in
                do {
                    if isInCalendar {
                        try await event.deleteCalendarEvent()
                        event.calendarEventUUID = nil
                        try context.save()
                        userFeedback.showRemovedFromCalendar(systemName: event.systemName)
                    } else {
                        let success = try await event.addToCalendar()
                        if !success { return }
                        try context.save()
                        userFeedback.showAddedToCalendar(systemName: event.systemName)
                    }
                } catch let error as CalendarError {
                    errorMessage = error.localizedDescription
                    showErrorAlert = true
                } catch {
                    errorMessage = error.localizedDescription
                    showErrorAlert = true
                }
            }
        } label: {
            Label(isInCalendar ? .removeFromCalendar : .addToCalendar,
                  systemImage: isInCalendar ? "calendar.badge.minus" : "calendar.badge.plus")
        }
        .disabled(selectedEvent?.wrappedValue == nil)
        .alert(.errorAddingToCalendar, isPresented: $showErrorAlert, actions: {
            Button(.ok, role: .cancel) { }
        }, message: {
            Text(errorMessage ?? String(localized: .unknownError))
        })
    }
}

