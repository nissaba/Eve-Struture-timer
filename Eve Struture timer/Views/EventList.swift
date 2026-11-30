import SwiftUI
import SwiftData

/// A view displaying a list of reinforcement time events, managing selection, edits, and deletions.
struct EventList: View {
    /// The Core Data model context used for CRUD operations.
    @Environment(\.modelContext) private var context
    /// The shared selection model environment object for managing selected event state.
    @EnvironmentObject var selectionModel: SelectionModel
    @EnvironmentObject private var userFeedback: UserFeedback
    /// Events shown in the list. Refreshed from the model context after every save so a new record cannot stay invisible.
    @State private var listedEvents: [ReinforcementTimeEvent] = []
    /// Changes every time the form is opened so the sheet builds a fresh form instead of reusing a previous draft.
    @State private var formSession = UUID()
    /// The current color scheme of the device (light or dark mode).
    @Environment(\.colorScheme) var colorScheme
    /// The current date/time, updated every minute to refresh the UI.
    @State private var now = Date()
    /// The currently selected reinforcement time event, if any.
    @State private var selected: ReinforcementTimeEvent? = nil
    /// Controls the presentation state of the event form sheet.
    @State private var showForm = false
    /// Flags whether a delete action has been requested for the selected event.
    @State private var deleteRequested = false
    /// Controls the presentation of an error alert.
    @State private var showErrorAlert = false
    /// Holds the error message to display in the alert.
    @State private var errorMessage: String? = nil
    
    @State private var eventPendingDelete: ReinforcementTimeEvent? = nil
    @State private var showDeleteDialog: Bool = false
    
    
    /// The main view body showing a navigation stack with a scrollable list of events.
    
    /// Helper function to delete an event with proper context and selection update
    private func deleteEvent(_ event: ReinforcementTimeEvent) {
        context.deleteEvent(event)
        if selected == event {
            selected = nil
        }
        reloadEvents()
    }

    /// Writes a form draft into this window's model context and refreshes the visible list.
    private func saveDraft(_ draft: EventDraft) {
        context.saveDraft(draft)
        reloadEvents()
    }

    /// Reloads the rows from the same context the window is showing.
    private func reloadEvents() {
        context.processPendingChanges()
        listedEvents = context.fetchEvents()
    }

    private func presentForm() {
        formSession = UUID()
        showForm = true
    }
    
    /// Handles delete requests by checking if the event has a linked calendar event.
    /// If it does, show the confirmation dialog, otherwise delete immediately.
    private func requestDelete(_ event: ReinforcementTimeEvent) {
        if event.calendarEventUUID == nil {
            // No linked calendar event, delete immediately
            deleteEvent(event)
        } else {
            // Has linked calendar event, show confirmation dialog
            eventPendingDelete = event
            showDeleteDialog = true
        }
    }
    
    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()
                ScrollView {
                    GlassEffectContainer(spacing: 12) {
                        LazyVStack(spacing: 12) {
                            ForEach(listedEvents, id: \.persistentModelID) { event in
                                eventCell(for: event)
                            }
                        }
                    }
                    .padding()
                }
            }
            .navigationTitle(.reinforcementTimers)
            .toolbar {
                Button {
                    selected = nil
                    presentForm()
                } label: {
                    Label(.addEvent, systemImage: "plus")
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
            .onChange(of: selected) { old, new in
                Log.debug("Selection changed: \(String(describing: new?.systemName))")
            }
            .onChange(of: deleteRequested) { _, newValue in
                guard newValue == true, let event = selected else { return }
                requestDelete(event)
                deleteRequested = false
            }
            .onAppear(){
                selectionModel.persistence = context
                reloadEvents()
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
        .sheet(isPresented: $showDeleteDialog) {
            DeleteEventChoices(
                onRemoveCalendarAndDelete: {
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
                        }
                        deleteEvent(event)
                    }
                    eventPendingDelete = nil
                    showDeleteDialog = false
                },
                onDeleteOnly: {
                    if let event = eventPendingDelete {
                        deleteEvent(event)
                    }
                    eventPendingDelete = nil
                    showDeleteDialog = false
                },
                onCancel: {
                    eventPendingDelete = nil
                    showDeleteDialog = false
                }
            )
        }
    }
    
    /// Returns a view representing a single event cell with context menu and tap gestures.
    /// - Parameter event: The reinforcement time event to display in the cell.
    @ViewBuilder
    private func eventCell(for event: ReinforcementTimeEvent) -> some View {
        EventRow(event: event, selectedEvent: $selected){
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
            Button(action: {
                selected = event
                presentForm()
            }) {
                Label(.edit, systemImage: "square.and.pencil")
            }
            Button(action: {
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
            }) {
                Label(event.calendarEventUUID != nil ? .removeFromCalendar : .addToCalendar,
                      systemImage: event.calendarEventUUID != nil ? "calendar.badge.minus" : "calendar.badge.plus")
            }
            Button(action: { requestDelete(event) }) {
                Label(.delete, systemImage: "trash")
            }
        }
    }
}

/// Two distinct delete actions, drawn as solid buttons so they stay readable in dark mode.
private struct DeleteEventChoices: View {
    @Environment(\.colorScheme) private var colorScheme

    var onRemoveCalendarAndDelete: () -> Void
    var onDeleteOnly: () -> Void
    var onCancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(.alsoRemoveFromCalendar)
                .font(.headline)
                .fixedSize(horizontal: false, vertical: true)

            VStack(spacing: 10) {
                choiceButton(
                    title: .removeFromCalendarAndDeleteEvent,
                    systemImage: "calendar.badge.minus",
                    fill: calendarDeleteFill,
                    action: onRemoveCalendarAndDelete
                )
                choiceButton(
                    title: .justDeleteEvent,
                    systemImage: "trash",
                    fill: deleteOnlyFill,
                    action: onDeleteOnly
                )
                Button(.cancel, action: onCancel)
                    .keyboardShortcut(.cancelAction)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(20)
        .frame(width: 400)
        .background(sheetBackground)
    }

    private var sheetBackground: Color {
        colorScheme == .dark
            ? Color(red: 0.16, green: 0.19, blue: 0.25)
            : Color(nsColor: .windowBackgroundColor)
    }

    /// Deeper red: delete the timer and its calendar event.
    private var calendarDeleteFill: Color {
        colorScheme == .dark
            ? Color(red: 0.55, green: 0.18, blue: 0.22)
            : Color(red: 0.45, green: 0.12, blue: 0.16)
    }

    /// Brighter red: delete the timer only.
    private var deleteOnlyFill: Color {
        colorScheme == .dark
            ? Color(red: 0.92, green: 0.28, blue: 0.30)
            : Color(red: 0.78, green: 0.16, blue: 0.20)
    }

    private func choiceButton(
        title: LocalizedStringResource,
        systemImage: String,
        fill: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.body.weight(.semibold))
                .foregroundStyle(Color.white)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 10)
                .padding(.horizontal, 12)
                .background(fill, in: RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
    }
}

/// Extension providing example and sample reinforcement time events for preview and testing.
extension ReinforcementTimeEvent {
    /// An example reinforcement time event used as a template.
    static let example = ReinforcementTimeEvent(
        dueDate: Date().addingTimeInterval(3600),
        systemName: "Jita",
        locationInfo: "4",
        isDefence: false
    )
    
    /// An array of sample reinforcement time events for testing and previews.
    static let sampleItems: [ReinforcementTimeEvent] = [
        .example,
        ReinforcementTimeEvent(dueDate: Date().addingTimeInterval(-1800), systemName: "Amamake", locationInfo: "2",   isDefence: true),
        ReinforcementTimeEvent(dueDate: Date().addingTimeInterval(7200), systemName: "Rens", locationInfo: "3",  isDefence: false)
    ]
}

#Preview {
    let config = ModelConfiguration(isStoredInMemoryOnly: true)
    let container = try! ModelContainer(for: ReinforcementTimeEvent.self, configurations: config)
    
    // Insertion manuelle des événements mock
    for item in ReinforcementTimeEvent.sampleItems {
        container.mainContext.insert(item)
    }
    
    return EventList()
        .modelContainer(container)
        .environmentObject(SelectionModel())
        .environmentObject(UserFeedback())
}

