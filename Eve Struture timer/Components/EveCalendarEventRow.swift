//
//  EveCalendarEventRow.swift
//  Eve Struture timer
//

import SwiftUI

/// Glass row for an EVE character calendar event (inspired by structure timer rows).
struct EveCalendarEventRow: View {
    let item: EveCalendarListItem
    let isSelected: Bool
    var onSelect: () -> Void
    var onToggleMacCalendar: () async throws -> Void
    var onRespond: (EveCalendarInvitationResponse) async throws -> Void

    @State private var isBusy = false
    @State private var alertMessage = ""
    @State private var showAlert = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            headerView
            detailsView
        }
        .padding(16)
        .glassEffect(rowGlass, in: .rect(cornerRadius: 18))
        .animation(.spring(duration: 0.25), value: isSelected)
        .animation(.easeInOut(duration: 0.2), value: item.response)
        .alert(alertMessage, isPresented: $showAlert) {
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

    private var headerView: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(item.title)
                .font(.headline)
                .fontWeight(.bold)
                .strikethrough(item.isPast)
                .lineLimit(2)
            Spacer(minLength: 8)
            Text(responseLabel)
                .font(.subheadline)
                .fontWeight(.semibold)
                .foregroundStyle(responseColor)
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: onSelect)
    }

    private var detailsView: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(.due(localTimeString))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(.utc(utcTimeString))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if item.importance > 0 {
                    Text(.importantEvent)
                        .font(.caption2)
                        .fontWeight(.semibold)
                        .foregroundStyle(.orange)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture(perform: onSelect)

            Menu {
                Button {
                    runAction { try await onRespond(.accepted) }
                } label: {
                    Label(.calendarResponseAccepted, systemImage: "checkmark.circle")
                }
                Button {
                    runAction { try await onRespond(.tentative) }
                } label: {
                    Label(.calendarResponseTentative, systemImage: "questionmark.circle")
                }
                Button {
                    runAction { try await onRespond(.declined) }
                } label: {
                    Label(.calendarResponseDeclined, systemImage: "xmark.circle")
                }
            } label: {
                Image(systemName: "envelope.open")
            }
            .buttonStyle(.glass)
            .disabled(isBusy || item.isPast)
            .help(String(localized: .respondToInvitation))

            Button {
                runAction { try await onToggleMacCalendar() }
            } label: {
                if isBusy {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    Image(systemName: item.isInMacCalendar ? "calendar.badge.minus" : "calendar.badge.plus")
                }
            }
            .buttonStyle(.glass)
            .disabled(isBusy)
            .help(String(localized: item.isInMacCalendar ? .removeFromCalendar : .addToCalendar))
        }
    }

    private func runAction(_ action: @escaping () async throws -> Void) {
        guard !isBusy else { return }
        isBusy = true
        Task { @MainActor in
            defer { isBusy = false }
            do {
                try await action()
            } catch let error as CalendarError {
                alertMessage = error.localizedDescription
                showAlert = true
            } catch {
                alertMessage = error.localizedDescription
                showAlert = true
            }
        }
    }

    private var localTimeString: String {
        let formatter = DateFormatter()
        formatter.timeZone = .current
        formatter.dateFormat = "dd/MM/yyyy HH:mm"
        return formatter.string(from: item.eventDate)
    }

    private var utcTimeString: String {
        let formatter = DateFormatter()
        formatter.timeZone = TimeZone(abbreviation: "UTC")
        formatter.dateFormat = "dd/MM/yyyy HH:mm"
        return formatter.string(from: item.eventDate)
    }

    private var responseLabel: String {
        switch item.response {
        case "accepted": String(localized: .calendarResponseAccepted)
        case "declined": String(localized: .calendarResponseDeclined)
        case "tentative": String(localized: .calendarResponseTentative)
        default: String(localized: .calendarResponseNotResponded)
        }
    }

    private var responseColor: Color {
        switch item.response {
        case "accepted": .green
        case "declined": .red
        case "tentative": .orange
        default: .secondary
        }
    }
}
