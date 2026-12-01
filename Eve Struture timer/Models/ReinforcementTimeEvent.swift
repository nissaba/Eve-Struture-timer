//
//  KillTimeEvent.swift
//  Eve Struture timer
//
//  Created by Pascale on 2025-03-07.
//


import SwiftUI
import SwiftData
import EventKit

/// Errors thrown when calendar access or writes fail.
enum CalendarError: Error, LocalizedError {
    case accessDenied
    case noDefaultCalendar
    case calendarNotWritable
    case saveFailed(underlying: Error)

    var errorDescription: String? {
        switch self {
        case .accessDenied:
            String(localized: .calendarAccessDeniedMessage)
        case .noDefaultCalendar:
            String(localized: .noDefaultCalendarAvailable)
        case .calendarNotWritable:
            String(localized: .calendarNotWritable)
        case .saveFailed(let underlying):
            underlying.localizedDescription
        }
    }
}

/// A data model representing a reinforcement event in the game with relevant scheduling and location information.
/// This class stores details such as when the event was created, when it is due, its location, and whether it is defensive or offensive.
/// It also provides functionality to add the event to the user's calendar.
@Model
public class ReinforcementTimeEvent: Identifiable {
    
    /// The date when the event was scheduled or created.
    public var createdDate: Date
    
    /// The date when the reinforcement event is due.
    public var dueDate: Date
    
    /// The name of the system where the event is taking place.
    public var systemName: String
    
    /// The planet number associated with the event.
    public var locationInfo: String?
    
    /// A flag indicating whether this is a defensive event (`true`) or an offensive event (`false`).
    public var isDefence: Bool
    
    /// A id to a event that was created in the calendar
    public var calendarEventUUID: String?
    
    public var character: CharacterData?
    
    /// Initializes a new reinforcement time event.
    ///
    /// - Parameters:
    ///   - createdDate: The date when the event is scheduled (defaults to current date/time).
    ///   - dueDate: The date when the event will take place.
    ///   - systemName: The name of the system where the event occurs.
    ///   - planet: The planet number associated with the event.
    ///   - isDefence: A Boolean indicating whether the event is defensive (`true`) or offensive (`false`).
    public init(createdDate: Date = Date(), dueDate: Date, systemName: String, locationInfo: String?, isDefence: Bool) {
        self.createdDate = createdDate
        self.dueDate = dueDate
        self.systemName = systemName
        self.locationInfo = locationInfo
        self.isDefence = isDefence
        self.character = nil
    }
    
    /// The remaining time interval until the event occurs.
    ///
    /// - Returns: The time interval in seconds from the current moment until the event's due date. Negative if the event is past due.
    public var remainingTime: TimeInterval {
        return dueDate.timeIntervalSinceNow
    }
    
    /// A formatted string representation of the event's creation date.
    ///
    /// - Returns: A string formatted as `"dd/MM/yyyy HH:mm"` representing when the event was created.
    public var createdDateString: String {
        let formater = DateFormatter()
        formater.dateFormat = "dd/MM/yyyy HH:mm"
        return formater.string(from: createdDate)
    }
    
    /// Indicates whether the event's due date is in the past.
    ///
    /// - Returns: `true` if the event is past due, otherwise `false`.
    public var isPastDue: Bool {
        return remainingTime < 0
    }

    /// Case-insensitive match for the timers search field (system, location, defence/attack).
    func matches(searchText: String) -> Bool {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return true }
        if systemName.localizedCaseInsensitiveContains(query) { return true }
        if let locationInfo, locationInfo.localizedCaseInsensitiveContains(query) { return true }
        let kind = isDefence
            ? String(localized: .isDefenceTimer)
            : String(localized: String.LocalizationValue("Attack"))
        return kind.localizedCaseInsensitiveContains(query)
    }
    
    /// Requests access and attempts to add the reinforcement event to the user's calendar.
    ///
    /// Uses the shared long-lived `CalendarStore` so CalendarAgent’s XPC connection stays valid.
    /// - Throws: `CalendarError` if access is denied or the event cannot be saved.
    /// - Returns: A Boolean indicating whether the event was successfully added to the calendar.
    @MainActor
    public func addToCalendar() async throws -> Bool {
        let calendarStore = CalendarStore.shared
        try await calendarStore.ensureFullAccess()
        let calendar = try calendarStore.defaultWritableCalendar()
        try createEvent(using: calendarStore.store, calendar: calendar)
        Log.info("Event added to calendar.")
        return true
    }

    /// Creates and saves a calendar event for the reinforcement using the specified calendar and event store.
    @MainActor
    private func createEvent(using store: EKEventStore, calendar: EKCalendar) throws {
        let event = EKEvent(eventStore: store)
        event.title = "Reinforcement: \(self.systemName)"
        event.startDate = self.dueDate
        event.endDate = self.dueDate.addingTimeInterval(15 * 60)
        if let info = self.locationInfo {
            event.notes = "Location: \(info)"
        }
        event.calendar = calendar

        Log.debug("Calendar: \(calendar.title), allows modifications: \(calendar.allowsContentModifications)")
        Log.debug("Start date: \(String(describing: event.startDate)), End date: \(String(describing: event.endDate))")

        do {
            try store.save(event, span: .thisEvent, commit: true)
            self.calendarEventUUID = event.eventIdentifier
        } catch {
            Log.error("Failed to save event. Error: \(error).")
            throw CalendarError.saveFailed(underlying: error)
        }
    }
    
    /// Prints debug information about all calendars available in the event store.
    @MainActor
    public static func debugPrintAllCalendars() {
        let calendars = CalendarStore.shared.store.calendars(for: .event)
        Log.debug("enumerating calendars:")
        for calendar in calendars {
            Log.debug("Calendar: \(calendar.title), Writable: \(calendar.allowsContentModifications), Type: \(calendar.type.rawValue)")
        }
    }
    
    /// Updates the event in the user's calendar if `calendarEventUUID` is set.
    @MainActor
    public func updateCalendarEvent() async throws {
        guard let uuid = calendarEventUUID else {
            Log.warning("No calendarEventUUID set; cannot update event.")
            return
        }
        let calendarStore = CalendarStore.shared
        try await calendarStore.ensureFullAccess()
        let store = calendarStore.store
        
        if let event = store.event(withIdentifier: uuid) {
            event.title = "Reinforcement: \(self.systemName)"
            event.startDate = self.dueDate
            event.endDate = self.dueDate.addingTimeInterval(15 * 60)
            if let info = self.locationInfo {
                event.notes = "Location: \(info)"
            } else {
                event.notes = nil
            }
            try store.save(event, span: .thisEvent, commit: true)
            Log.info("Event updated in calendar.")
        } else {
            Log.warning("No event found in calendar with identifier: \(uuid)")
        }
    }
    
    /// Deletes the calendar event associated with this reinforcement event, if `calendarEventUUID` is set.
    @MainActor
    public func deleteCalendarEvent() async throws {
        guard let uuid = calendarEventUUID else {
            Log.warning("No calendarEventUUID set; cannot delete event.")
            return
        }
        let calendarStore = CalendarStore.shared
        try await calendarStore.ensureFullAccess()
        let store = calendarStore.store
        
        if let event = store.event(withIdentifier: uuid) {
            try store.remove(event, span: .thisEvent, commit: true)
            Log.info("Event deleted from calendar.")
        } else {
            Log.warning("No event found in calendar with identifier: \(uuid)")
        }
    }
}
