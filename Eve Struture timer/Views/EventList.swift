import SwiftUI
import SwiftData
import TipKit

/// A view displaying a list of reinforcement time events, managing selection, edits, and deletions.
struct EventList: View {
    @Environment(\.modelContext) private var context
    @EnvironmentObject var selectionModel: SelectionModel
    @EnvironmentObject private var userFeedback: UserFeedback
    @EnvironmentObject private var accountStore: CharacterAccountStore
    @State private var listedEvents: [ReinforcementTimeEvent] = []
    @State private var formSession = UUID()
    @Environment(\.colorScheme) var colorScheme
    @State private var now = Date()
    @State private var selected: ReinforcementTimeEvent? = nil
    @State private var showForm = false
    @State private var deleteRequested = false
    @State private var showErrorAlert = false
    @State private var errorMessage: String? = nil
    @State private var eventPendingDelete: ReinforcementTimeEvent? = nil
    @State private var showDeleteDialog = false
    private let createTimerTip = CreateTimerTip()
    private let connectESITip = ConnectESITip()

    private func deleteEvent(_ event: ReinforcementTimeEvent) {
        let name = event.systemName
        context.deleteEvent(event)
        if selected == event {
            selected = nil
        }
        reloadEvents()
        userFeedback.showTimerDeleted(systemName: name)
    }

    private func saveDraft(_ draft: EventDraft) {
        context.saveDraft(draft)
        reloadEvents()
        createTimerTip.invalidate(reason: .actionPerformed)
        userFeedback.showTimerSaved(systemName: draft.systemName)
    }

    private func reloadEvents() {
        context.processPendingChanges()
        listedEvents = context.fetchEvents()
    }

    private func presentForm() {
        formSession = UUID()
        showForm = true
    }

    private func requestDelete(_ event: ReinforcementTimeEvent) {
        if event.calendarEventUUID == nil {
            deleteEvent(event)
        } else {
            eventPendingDelete = event
            showDeleteDialog = true
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()
                if listedEvents.isEmpty {
                    ContentUnavailableView {
                        Label(.noReinforcementTimers, systemImage: "shield.lefthalf.filled")
                    } description: {
                        Text(.noReinforcementTimersMessage)
                    } actions: {
                        Button(.addEvent) {
                            selected = nil
                            presentForm()
                        }
                        .buttonStyle(.borderedProminent)
                    }
                } else {
                    ScrollView {
                        GlassEffectContainer(spacing: DSSpacing.listStack) {
                            LazyVStack(spacing: DSSpacing.listStack) {
                                ForEach(listedEvents, id: \.persistentModelID) { event in
                                    eventCell(for: event)
                                }
                            }
                        }
                        .padding(DSSpacing.listPadding)
                    }
                }
            }
            .navigationTitle(.reinforcementTimers)
            .toolbar {
                if FeatureFlags.eveOnlineSSO {
                    ToolbarItem(placement: .automatic) {
                        EveESIToolbarMenu()
                            .popoverTip(connectESITip, arrowEdge: .top) { action in
                                if action.id == "add-character" {
                                    accountStore.addCharacter()
                                }
                            }
                    }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        selected = nil
                        presentForm()
                    } label: {
                        Label(.addEvent, systemImage: "plus")
                    }
                    .popoverTip(createTimerTip, arrowEdge: .top) { action in
                        if action.id == "add-timer" {
                            selected = nil
                            presentForm()
                        }
                    }
                }
            }
            .sheet(isPresented: $showForm, onDismiss: reloadEvents) {
                EventFormView(isVisible: $showForm, context: context, selectedEvent: selected) { draft in
                    saveDraft(draft)
                }
                .id(formSession)
            }
            .onReceive(Timer.publish(every: 60, on: .main, in: .common).autoconnect()) { newDate in
                now = newDate
            }
            .onChange(of: deleteRequested) { _, newValue in
                guard newValue == true, let event = selected else { return }
                requestDelete(event)
                deleteRequested = false
            }
            .onChange(of: accountStore.hasAnyAccount) { _, hasAccount in
                ConnectESITip.hasESIAccount = hasAccount
                if hasAccount {
                    connectESITip.invalidate(reason: .actionPerformed)
                }
            }
            .task {
                selectionModel.persistence = context
                reloadEvents()
                ConnectESITip.hasESIAccount = accountStore.hasAnyAccount
                if FeatureFlags.eveOnlineSSO {
                    await ConnectESITip.timersOpened.donate()
                }
            }
        }
        .focusedSceneValue(\.selectedEvent, $selected)
        .focusedSceneValue(\.showSheet, $showForm)
        .focusedSceneValue(\.deleteRequested, $deleteRequested)
        .alert(.error, isPresented: $showErrorAlert, actions: {
            Button(.ok, role: .cancel) {}
        }, message: {
            if let errorMessage {
                Text(errorMessage)
            }
        })
        .confirmationDialog(
            .alsoRemoveFromCalendar,
            isPresented: $showDeleteDialog,
            titleVisibility: .visible
        ) {
            Button(.removeFromCalendarAndDelete, role: .destructive) {
                if let event = eventPendingDelete {
                    Task { @MainActor in
                        do {
                            try await event.deleteCalendarEvent()
                        } catch let error as CalendarError {
                            errorMessage = error.localizedDescription
                            showErrorAlert = true
                        } catch {
                            errorMessage = error.localizedDescription
                            showErrorAlert = true
                        }
                        deleteEvent(event)
                        eventPendingDelete = nil
                    }
                }
            }
            Button(.deleteTimerOnly, role: .destructive) {
                if let event = eventPendingDelete {
                    deleteEvent(event)
                }
                eventPendingDelete = nil
            }
            Button(.cancel, role: .cancel) {
                eventPendingDelete = nil
            }
        } message: {
            Text(.alsoRemoveFromCalendar)
        }
    }

    @ViewBuilder
    private func eventCell(for event: ReinforcementTimeEvent) -> some View {
        EventRow(event: event, selectedEvent: $selected) {
            requestDelete(event)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            selected = event
        }
        .onTapGesture(count: 2) {
            selected = event
            presentForm()
        }
        .contextMenu {
            Button {
                selected = event
                presentForm()
            } label: {
                Label(.edit, systemImage: "square.and.pencil")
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
                        errorMessage = error.localizedDescription
                        showErrorAlert = true
                    } catch {
                        errorMessage = error.localizedDescription
                        showErrorAlert = true
                    }
                }
            } label: {
                Label(
                    event.calendarEventUUID != nil ? .removeFromCalendar : .addToCalendar,
                    systemImage: event.calendarEventUUID != nil ? "calendar.badge.minus" : "calendar.badge.plus"
                )
            }
            Button {
                requestDelete(event)
            } label: {
                Label(.delete, systemImage: "trash")
            }
        }
    }
}

extension ReinforcementTimeEvent {
    static let example = ReinforcementTimeEvent(
        dueDate: Date().addingTimeInterval(3600),
        systemName: "Jita",
        locationInfo: "4",
        isDefence: false
    )

    static let sampleItems: [ReinforcementTimeEvent] = [
        .example,
        ReinforcementTimeEvent(dueDate: Date().addingTimeInterval(-1800), systemName: "Amamake", locationInfo: "2", isDefence: true),
        ReinforcementTimeEvent(dueDate: Date().addingTimeInterval(7200), systemName: "Rens", locationInfo: "3", isDefence: false)
    ]
}

#Preview {
    let config = ModelConfiguration(isStoredInMemoryOnly: true)
    let container = try! ModelContainer(
        for: ReinforcementTimeEvent.self, CharacterData.self,
        configurations: config
    )
    for item in ReinforcementTimeEvent.sampleItems {
        container.mainContext.insert(item)
    }
    return EventList()
        .modelContainer(container)
        .environmentObject(SelectionModel())
        .environmentObject(UserFeedback())
        .environmentObject(CharacterAccountStore(modelContext: container.mainContext))
}
