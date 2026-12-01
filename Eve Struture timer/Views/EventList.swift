import SwiftUI
import SwiftData
import TipKit

/// A view displaying a list of reinforcement time events, managing selection, edits, and deletions.
struct EventList: View {
    @Environment(\.modelContext) private var context
    @EnvironmentObject var selectionModel: SelectionModel
    @EnvironmentObject private var userFeedback: UserFeedback
    @EnvironmentObject private var reinforcementUndo: ReinforcementUndoSupport
    @EnvironmentObject private var accountStore: CharacterAccountStore
    @StateObject private var structureViewModel = StructureReinforcementViewModel()
    @State private var listedEvents: [ReinforcementTimeEvent] = []
    @State private var formSession = UUID()
    @Environment(\.colorScheme) var colorScheme
    @State private var now = Date()
    @State private var selected: ReinforcementTimeEvent? = nil
    @State private var selectedESIID: Int64? = nil
    @State private var showForm = false
    @State private var deleteRequested = false
    @State private var showErrorAlert = false
    @State private var errorMessage: String? = nil
    @State private var eventPendingDelete: ReinforcementTimeEvent? = nil
    @State private var showDeleteDialog = false
    @State private var searchText = ""
    @State private var reloadTask: Task<Void, Never>?
    private let createTimerTip = CreateTimerTip()

    private var mergedEntries: [ReinforcementListEntry] {
        let manuals = listedEvents.map { ReinforcementListEntry.manual($0) }
        let esi = structureViewModel.structures.map { ReinforcementListEntry.esi($0) }
        return (manuals + esi).sorted { $0.dueDate < $1.dueDate }
    }

    private var filteredEntries: [ReinforcementListEntry] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return mergedEntries }
        return mergedEntries.filter { $0.matches(searchText: query) }
    }

    private var hasAnyContent: Bool {
        !listedEvents.isEmpty || !structureViewModel.structures.isEmpty
    }

    private var accountVisibilityKey: String {
        accountStore.accounts
            .map { "\($0.id):\($0.isCalendarVisible):\($0.hasStructureAccess):\($0.corporationID ?? 0)" }
            .joined(separator: "|")
    }

    private func deleteEvent(_ event: ReinforcementTimeEvent) {
        let name = event.systemName
        let draft = EventDraft(
            editingID: nil,
            systemName: event.systemName,
            location: event.locationInfo ?? "",
            startDate: event.createdDate,
            timeInterval: event.dueDate.timeIntervalSince(event.createdDate),
            isDefence: event.isDefence
        )
        reinforcementUndo.registerDeletedTimer(draft)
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

    private func scheduleStructureReload() {
        reloadTask?.cancel()
        reloadTask = Task {
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled else { return }
            await structureViewModel.refresh(using: accountStore)
        }
    }

    private func reloadStructuresNow() async {
        await structureViewModel.refresh(using: accountStore)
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
                content
            }
            .navigationTitle(.reinforcementTimers)
            .searchable(
                text: $searchText,
                prompt: Text(LocalizedStringResource("Search Reinforcement Timers"))
            )
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        scheduleStructureReload()
                    } label: {
                        Label(.refresh, systemImage: "arrow.clockwise")
                    }
                    .disabled(structureViewModel.isLoading)
                    .accessibilityHint(Text(.accessibilityPullToRefresh))
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        selected = nil
                        selectedESIID = nil
                        presentForm()
                    } label: {
                        Label(.addEvent, systemImage: "plus")
                    }
                    .popoverTip(createTimerTip, arrowEdge: .top) { action in
                        if action.id == "add-timer" {
                            selected = nil
                            selectedESIID = nil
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
            .onAppear {
                selectionModel.persistence = context
                reloadEvents()
            }
            .onChange(of: reinforcementUndo.canUndoDelete) { _, canUndo in
                if !canUndo {
                    reloadEvents()
                }
            }
            .task(id: accountVisibilityKey) {
                scheduleStructureReload()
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
    private var content: some View {
        if !hasAnyContent {
            if structureViewModel.isLoading {
                ProgressView()
                    .controlSize(.large)
            } else if let esiError = structureViewModel.errorMessage {
                MacPullToRefresh(onRefresh: reloadStructuresNow) {
                    ContentUnavailableView {
                        Label(.error, systemImage: "exclamationmark.triangle")
                    } description: {
                        Text(esiError)
                    } actions: {
                        Button(.refresh) {
                            scheduleStructureReload()
                        }
                        Button(.addEvent) {
                            selected = nil
                            presentForm()
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .frame(maxWidth: .infinity, minHeight: 320)
                    .padding()
                }
            } else {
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
            }
        } else if filteredEntries.isEmpty {
            ContentUnavailableView {
                Label {
                    Text(LocalizedStringResource("No Matching Reinforcement Timers"))
                } icon: {
                    Image(systemName: "magnifyingglass")
                }
            } description: {
                Text(LocalizedStringResource("No Matching Reinforcement Timers Message"))
            }
        } else {
            MacPullToRefresh(onRefresh: {
                reloadEvents()
                await reloadStructuresNow()
            }) {
                GlassEffectContainer(spacing: DSSpacing.listStack) {
                    LazyVStack(spacing: DSSpacing.listStack) {
                        if let banner = structureViewModel.errorMessage
                            ?? structureViewModel.partialFailureMessage
                        {
                            Text(banner)
                                .font(DSTypography.rowMeta)
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, DSSpacing.xs)
                        }
                        ForEach(filteredEntries) { entry in
                            switch entry {
                            case .manual(let event):
                                eventCell(for: event)
                            case .esi(let item):
                                ESIStructureRow(
                                    item: item,
                                    isSelected: selectedESIID == item.structureId,
                                    onSelect: {
                                        selected = nil
                                        selectedESIID = item.structureId
                                    }
                                )
                            }
                        }
                    }
                }
                .padding(DSSpacing.listPadding)
            }
        }
    }

    @ViewBuilder
    private func eventCell(for event: ReinforcementTimeEvent) -> some View {
        EventRow(event: event, selectedEvent: $selected) {
            requestDelete(event)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            selectedESIID = nil
            selected = event
        }
        .onTapGesture(count: 2) {
            selectedESIID = nil
            selected = event
            presentForm()
        }
        .contextMenu {
            Button {
                selectedESIID = nil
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
        .environmentObject(ReinforcementUndoSupport())
        .environmentObject(CharacterAccountStore(modelContext: container.mainContext))
}
