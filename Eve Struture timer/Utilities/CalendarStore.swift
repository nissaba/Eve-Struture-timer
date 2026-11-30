//
//  CalendarStore.swift
//  Eve Struture timer
//

import EventKit
import Foundation

/// Owns the single long-lived `EKEventStore` for the app.
/// Creating a new store per operation can invalidate the CalendarAgent XPC connection.
@MainActor
final class CalendarStore {
    static let shared = CalendarStore()

    let store = EKEventStore()

    private init() {}

    /// Ensures full calendar access on this store instance.
    func ensureFullAccess() async throws {
        let status = EKEventStore.authorizationStatus(for: .event)
        switch status {
        case .fullAccess:
            return
        case .notDetermined, .writeOnly:
            let granted = try await store.requestFullAccessToEvents()
            guard granted else { throw CalendarError.accessDenied }
            // Required after first grant so subsequent reads/saves see authorized data.
            store.reset()
        default:
            throw CalendarError.accessDenied
        }
    }

    func defaultWritableCalendar() throws -> EKCalendar {
        guard let calendar = store.defaultCalendarForNewEvents else {
            throw CalendarError.noDefaultCalendar
        }
        guard calendar.allowsContentModifications else {
            throw CalendarError.calendarNotWritable
        }
        return calendar
    }

    /// Creates a calendar event and returns its EventKit identifier.
    func addEvent(title: String, start: Date, end: Date, notes: String?) throws -> String {
        let calendar = try defaultWritableCalendar()
        let event = EKEvent(eventStore: store)
        event.title = title
        event.startDate = start
        event.endDate = end
        event.notes = notes
        event.calendar = calendar
        do {
            try store.save(event, span: .thisEvent, commit: true)
            guard let identifier = event.eventIdentifier else {
                throw CalendarError.noDefaultCalendar
            }
            return identifier
        } catch let error as CalendarError {
            throw error
        } catch {
            throw CalendarError.saveFailed(underlying: error)
        }
    }

    func removeEvent(identifier: String) throws {
        guard let event = store.event(withIdentifier: identifier) else { return }
        do {
            try store.remove(event, span: .thisEvent, commit: true)
        } catch {
            throw CalendarError.saveFailed(underlying: error)
        }
    }
}
