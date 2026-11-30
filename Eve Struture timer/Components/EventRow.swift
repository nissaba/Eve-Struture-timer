//
//  EventRow.swift
//  Eve Struture timer
//
//  Created by Pascale on 2025-03-16.
//

import SwiftUI
import SwiftData

/// A view that displays information for a single reinforcement event.
/// Highlights the event if selected, and provides actions to add the event to the calendar or delete it.
struct EventRow: View {
    /// The Core Data model context used for CRUD operations.
    @Environment(\.modelContext) private var context
    @EnvironmentObject private var userFeedback: UserFeedback
    /// The reinforcement event to display.
    let event: ReinforcementTimeEvent
    
    /// Binding to the currently selected event, used to highlight the selected row.
    @Binding var selectedEvent: ReinforcementTimeEvent?
    
    /// Closure called when the delete button is tapped.
    var onDelete: () -> Void
    
    @Environment(\.colorScheme) private var colorScheme

    /// State to control the display of calendar-related alerts.
    @State private var showingCalendarAlert = false
    
    /// Message displayed in the calendar alert.
    @State private var calendarAlertMessage = ""

    private var isSelected: Bool {
        selectedEvent?.id == event.id
    }
    
    /// The main content and layout of the event row.
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            headerView
            detailsView
        }
        .padding(16)
        .glassEffect(rowGlass, in: .rect(cornerRadius: 18))
        .animation(.spring(duration: 0.25), value: selectedEvent?.id)
        .alert(calendarAlertMessage, isPresented: $showingCalendarAlert) {
            Button(.ok, role: .cancel) {}
        }
    }

    private var rowGlass: Glass {
        if isSelected {
            .regular.tint(.accentColor).interactive()
        } else {
            .regular.interactive()
        }
    }
    
    /// A date formatter configured to display dates in UTC timezone.
    private var utcDateFormatter: DateFormatter {
        let formatter = DateFormatter()
        formatter.timeZone = TimeZone(abbreviation: "UTC")
        formatter.dateFormat = "dd/MM/yyyy HH:mm"
        return formatter
    }
    
    /// Returns the due date formatted as a local time string.
    private var localTimeString: String {
        let formatter = DateFormatter()
        formatter.timeZone = .current
        formatter.dateFormat = "dd/MM/yyyy HH:mm"
        return formatter.string(from: event.dueDate)
    }
}

private extension EventRow {
    /// A view displaying the header information of the event including system name, planet, and type.
    var headerView: some View {
        HStack {
            Group{
                Text(event.systemName)
                    .fontWeight(.bold)
                    .font(.headline)
                    .strikethrough(event.isPastDue)
                if let info = event.locationInfo{
                    Text(.location(info))
                        .fontWeight(.regular)
                        .font(.headline)
                        .strikethrough(event.isPastDue)
                }
            }
            Spacer()
            Text(event.isDefence ? String(localized: .defence) : String(localized: .offence))
                .font(.subheadline)
                .fontWeight(.semibold)
                .foregroundStyle(event.isDefence ? Color.red : Color.orange)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            selectedEvent = event
        }
    }
    /// A view displaying event details such as due dates and action buttons for calendar and deletion.
    var detailsView: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(.due(localTimeString))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(.utc(utcDateFormatter.string(from: event.dueDate)))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture {
                selectedEvent = event
            }

            Button {
                Task { @MainActor in
                    do {
                        if event.calendarEventUUID != nil {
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
                        calendarAlertMessage = error.localizedDescription
                        showingCalendarAlert = true
                    } catch {
                        calendarAlertMessage = error.localizedDescription
                        showingCalendarAlert = true
                    }
                }
            } label: {
                Image(systemName: event.calendarEventUUID != nil ? "calendar.badge.minus" : "calendar.badge.plus")
            }
            .buttonStyle(.glass)
            .help(String(localized: event.calendarEventUUID != nil ? .removeFromCalendar : .addToCalendar))

            Button(action: onDelete) {
                Image(systemName: "trash")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Color.white)
                    .frame(width: 32, height: 32)
                    .background(DSColors.destructiveFill(for: colorScheme), in: Circle())
            }
            .buttonStyle(.plain)
            .help(String(localized: .delete))
        }
    }
}

/// SwiftUI preview for EventRow displaying a sample event.
#Preview {
    struct PreviewWrapper: View {
        @State private var selected: ReinforcementTimeEvent? = nil
        @StateObject private var userFeedback = UserFeedback()
        
        var body: some View {
            let event = ReinforcementTimeEvent(
                dueDate: Date().addingTimeInterval(3600 * 24),
                systemName: "Jita",
                locationInfo: "4",
                isDefence: false
            )
            
            ZStack {
                AppBackground()
                EventRow(event: event, selectedEvent: $selected) {}
                    .padding()
            }
            .environmentObject(userFeedback)
            .frame(minWidth: 368, minHeight: 160)
        }
    }
    
    return PreviewWrapper()
}
