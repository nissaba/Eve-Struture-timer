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
}
