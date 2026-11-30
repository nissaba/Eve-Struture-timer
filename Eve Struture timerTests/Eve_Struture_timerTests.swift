//
//  Eve_Struture_timerTests.swift
//  Eve Struture timerTests
//
//  Created by Pascale on 2025-06-24.
//

import Testing
import Foundation
import SwiftData
@testable import Eve_Struture_timer

@MainActor
@Suite("EventFormViewModel regression and logic tests")
struct EventFormViewModelTests {
    
    // Helper to create a new ViewModel with minimal valid data
    func makeViewModel() -> EventFormViewModel {
        // TODO: Replace `YourModelType` with your actual model type(s)
        let container = try! ModelContainer(for:ReinforcementTimeEvent.self , configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = container.mainContext
        return EventFormViewModel(context: context)
    }

    @Test("Validates correct due date calculation with 0 offset")
    func testDueDateNoOffset() async throws {
        // TODO: Replace `YourModelType` with your actual model type(s)
        let container = try! ModelContainer(for: ReinforcementTimeEvent.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = container.mainContext
        
        let viewModel = EventFormViewModel(context: context)
        let now = Date()
        viewModel.eventStartDate = now
        // Assign duration parsed from string instead of timeToAdd string
        viewModel.duration = parseDuration("0:00:00")
        viewModel.calculateFutureTime()
        
        // Should be equal (to the minute, since formatting may cut seconds)
        let formatted = viewModel.resultText
        #expect(formatted.hasPrefix(formatDate(now)), "Due date should match input date with no offset.")
    }
    
    @Test("Validates due date calculation with 1:02:30 offset")
    func testDueDatePositiveOffset() async throws {
        // TODO: Replace `YourModelType` with your actual model type(s)
        let container = try! ModelContainer(for: ReinforcementTimeEvent.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = container.mainContext
        
        let viewModel = EventFormViewModel(context: context)
        let now = Date()
        viewModel.eventStartDate = now
        // Assign duration parsed from string instead of timeToAdd string
        viewModel.duration = parseDuration("1:02:30")
        viewModel.calculateFutureTime()
        
        let calendar = Calendar.current
        let future = calendar.date(byAdding: .day, value: 1, to: now)!
        let futurePlusHours = calendar.date(byAdding: .hour, value: 2, to: future)!
        let finalDate = calendar.date(byAdding: .minute, value: 30, to: futurePlusHours)!
        let formatted = viewModel.resultText
        #expect(formatted.hasPrefix(formatDate(finalDate)), "Due date should include all offsets.")
    }
    
    @Test("Saved event is returned by the same model context")
    func testSavedEventIsFetched() async throws {
        let container = try ModelContainer(
            for: ReinforcementTimeEvent.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let context = container.mainContext
        let viewModel = EventFormViewModel(context: context)
        viewModel.systemName = "Jita"
        viewModel.location = "Planet 4"
        viewModel.eventStartDate = Date(timeIntervalSince1970: 1_700_000_000)
        viewModel.duration = parseDuration("0:01:30")
        viewModel.isDefenseTimer = true

        viewModel.saveEvent()

        let events = context.fetchEvents()
        #expect(events.count == 1)
        #expect(events.first?.systemName == "Jita")
        #expect(events.first?.locationInfo == "Planet 4")
        #expect(events.first?.isDefence == true)

        let reloaded = ModelContext(container)
        let persisted = reloaded.fetchEvents()
        #expect(persisted.count == 1)
        #expect(persisted.first?.systemName == "Jita")
    }

    @Test("Rejects invalid timeToAdd format")
    func testTimeToAddValidation() async throws {
        let viewModel = makeViewModel()
        // Assign an invalid Duration (zeroed) to simulate bad input
        viewModel.duration = parseDuration("0:00:00")
        viewModel.validateTimeToAdd()
        #expect(viewModel.timeToAddError != nil, "Invalid timeToAdd string should populate error.")
        // Assign a valid duration parsed from string
        viewModel.duration = parseDuration("1:00:00")
        viewModel.validateTimeToAdd()
        #expect(viewModel.timeToAddError == nil, "Valid timeToAdd string should not set error.")
    }
    
    // Helper to format dates as the production view model expects
    func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.timeZone = TimeZone.current
        formatter.dateFormat = "dd/MM/yyyy"
        return formatter.string(from: date)
    }
    
    // Converts a time string like "1:02:30" (d:h:m) to a Duration
    func parseDuration(_ string: String) -> Duration {
        let parts = string.split(separator: ":").map { Int($0) ?? 0 }
        let days = parts.count > 0 ? parts[0] : 0
        let hours = parts.count > 1 ? parts[1] : 0
        let minutes = parts.count > 2 ? parts[2] : 0
        return Eve_Struture_timer.Duration(days: days, hours: hours, minutes: minutes)
    }
}

