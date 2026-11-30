//
//  EventRow.swift
//  Eve Struture timer
//
//  Created by Pascale on 2025-03-16.
//

import SwiftUI
import SwiftData

/// Reinforcement timer cell — hierarchy: title → schedule → compact actions.
struct EventRow: View {
    @Environment(\.modelContext) private var context
    @EnvironmentObject private var userFeedback: UserFeedback
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    let event: ReinforcementTimeEvent
    @Binding var selectedEvent: ReinforcementTimeEvent?
    var onDelete: () -> Void

    @State private var showingCalendarAlert = false
    @State private var calendarAlertMessage = ""

    private var isSelected: Bool {
        selectedEvent?.id == event.id
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.md) {
            headerView
            footerView
        }
        .padding(.horizontal, DSSpacing.rowPaddingH)
        .padding(.vertical, DSSpacing.rowPaddingV)
        .opacity(event.isPastDue ? DSSpacing.pastOpacity : 1)
        .glassEffect(rowGlass, in: .rect(cornerRadius: DSSpacing.rowCorner))
        .accessibleAnimation(.spring(duration: 0.28), value: selectedEvent?.id, reduceMotion: reduceMotion)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(accessibilityRowLabel)
        .accessibilityValue(accessibilityRowValue)
        .accessibilityHint(Text(.accessibilityReinforcementTimerHint))
        .accessibilityAddTraits(isSelected ? [.isSelected, .isButton] : .isButton)
        .accessibilityAction(named: Text(.accessibilitySelected)) {
            selectedEvent = event
        }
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

    private var localTimeString: String {
        let formatter = DateFormatter()
        formatter.timeZone = .current
        formatter.dateFormat = "dd/MM/yyyy HH:mm"
        return formatter.string(from: event.dueDate)
    }

    private var utcTimeString: String {
        let formatter = DateFormatter()
        formatter.timeZone = TimeZone(abbreviation: "UTC")
        formatter.dateFormat = "dd/MM/yyyy HH:mm"
        return formatter.string(from: event.dueDate)
    }

    private var accessibilityRowLabel: Text {
        let location = event.locationInfo.map { " \($0)" } ?? ""
        return Text(.accessibilityReinforcementTimerRow("\(event.systemName)\(location)"))
    }

    private var accessibilityRowValue: Text {
        var parts: [String] = []
        parts.append(event.isDefence ? String(localized: .defence) : String(localized: .offence))
        parts.append(String(localized: .due(localTimeString)))
        parts.append(String(localized: .utc(utcTimeString)))
        if event.isPastDue { parts.append(String(localized: .accessibilityPastDue)) }
        parts.append(
            event.calendarEventUUID != nil
                ? String(localized: .accessibilityInMacCalendar)
                : String(localized: .accessibilityNotInMacCalendar)
        )
        if isSelected { parts.append(String(localized: .accessibilitySelected)) }
        return Text(parts.joined(separator: ", "))
    }
}

private extension EventRow {
    var headerView: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(event.systemName)
                    .font(DSTypography.rowTitle)
                    .strikethrough(event.isPastDue)
                if let info = event.locationInfo {
                    Text(.location(info))
                        .font(DSTypography.rowTitleSecondary)
                        .foregroundStyle(.secondary)
                        .strikethrough(event.isPastDue)
                }
            }
            .lineLimit(2)
            .frame(maxWidth: .infinity, alignment: .leading)

            Label {
                Text(event.isDefence ? String(localized: .defence) : String(localized: .offence))
            } icon: {
                Image(systemName: event.isDefence ? "shield.lefthalf.filled" : "bolt.fill")
            }
            .font(DSTypography.rowBadge)
            .foregroundStyle(event.isDefence ? Color.red : Color.orange)
            .labelStyle(.titleAndIcon)
            .fixedSize()
        }
        .contentShape(Rectangle())
        .onTapGesture { selectedEvent = event }
        .accessibilityHidden(true)
    }

    var footerView: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(.due(localTimeString))
                    .font(DSTypography.rowMeta)
                    .foregroundStyle(.secondary)
                Text(.utc(utcTimeString))
                    .font(DSTypography.rowCaption)
                    .foregroundStyle(.tertiary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture { selectedEvent = event }
            .accessibilityHidden(true)

            HStack(spacing: 6) {
                calendarButton
                deleteButton
            }
        }
    }

    var calendarButton: some View {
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
                .font(.body.weight(.medium))
                .frame(width: DSSpacing.actionHit, height: DSSpacing.actionHit)
        }
        .buttonStyle(.glass)
        .controlSize(.small)
        .help(String(localized: event.calendarEventUUID != nil ? .removeFromCalendar : .addToCalendar))
        .accessibilityLabel(
            Text(
                event.calendarEventUUID != nil
                    ? .accessibilityRemoveFromCalendar(event.systemName)
                    : .accessibilityAddToCalendar(event.systemName)
            )
        )
    }

    var deleteButton: some View {
        Button(action: onDelete) {
            Image(systemName: "trash")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: DSSpacing.actionHit, height: DSSpacing.actionHit)
                .background(DSColors.destructiveFill(for: colorScheme), in: Circle())
        }
        .buttonStyle(.plain)
        .help(String(localized: .delete))
        .accessibilityLabel(Text(.accessibilityDeleteTimer))
    }
}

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
