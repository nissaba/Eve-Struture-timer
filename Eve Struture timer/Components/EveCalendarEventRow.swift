//
//  EveCalendarEventRow.swift
//  Eve Struture timer
//

import SwiftUI

/// EVE calendar event cell — hierarchy: title → attendees/RSVP → schedule + calendar action.
struct EveCalendarEventRow: View {
    let item: EveCalendarListItem
    let isSelected: Bool
    var onSelect: () -> Void
    var onToggleMacCalendar: () async throws -> Void
    var onRespond: (Int, EveCalendarInvitationResponse) async throws -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isCalendarBusy = false
    @State private var alertMessage = ""
    @State private var showAlert = false

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.md) {
            headerView
            if !item.attendees.isEmpty {
                attendeesView
            }
            footerView
        }
        .padding(.horizontal, DSSpacing.rowPaddingH)
        .padding(.vertical, DSSpacing.rowPaddingV)
        .opacity(item.isPast ? DSSpacing.pastOpacity : 1)
        .glassEffect(rowGlass, in: .rect(cornerRadius: DSSpacing.rowCorner))
        .accessibleAnimation(.spring(duration: 0.28), value: isSelected, reduceMotion: reduceMotion)
        .accessibleAnimation(.easeInOut(duration: 0.2), value: item.attendees, reduceMotion: reduceMotion)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(.accessibilityEveEventRow(item.title)))
        .accessibilityValue(accessibilityValueText)
        .accessibilityHint(Text(.accessibilityEveEventHint))
        .accessibilityAddTraits(isSelected ? [.isSelected, .isButton] : .isButton)
        .accessibilityAction(named: Text(.accessibilitySelected), onSelect)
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

    private var accessibilityValueText: Text {
        var parts: [String] = []
        parts.append(String(localized: .due(localTimeString)))
        parts.append(String(localized: .utc(utcTimeString)))
        if let kind = item.ownerKindLabel {
            if let ownerName = item.ownerName, !ownerName.isEmpty {
                parts.append(
                    String(
                        localized: LocalizedStringResource(
                            "Accessibility Calendar Owner \(kind), \(ownerName)"
                        )
                    )
                )
            } else {
                parts.append(kind)
            }
        }
        if item.importance > 0 { parts.append(String(localized: .accessibilityImportantEvent)) }
        if item.isPast { parts.append(String(localized: .accessibilityPastDue)) }
        parts.append(
            item.isInMacCalendar
                ? String(localized: .accessibilityInMacCalendar)
                : String(localized: .accessibilityNotInMacCalendar)
        )
        parts.append(item.characterNamesLabel)
        if isSelected { parts.append(String(localized: .accessibilitySelected)) }
        return Text(parts.joined(separator: ", "))
    }

    private var headerView: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xxs) {
            HStack(alignment: .firstTextBaseline, spacing: DSSpacing.sm) {
                Text(item.title)
                    .font(DSTypography.rowTitle)
                    .strikethrough(item.isPast)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)

                if let kind = item.ownerKindLabel {
                    Label {
                        Text(kind)
                    } icon: {
                        Image(systemName: item.ownerKindSystemImage)
                    }
                    .font(DSTypography.rowBadge)
                    .foregroundStyle(.secondary)
                    .labelStyle(.titleAndIcon)
                    .fixedSize()
                }

                if item.importance > 0 {
                    Label {
                        Text(.importantEvent)
                    } icon: {
                        Image(systemName: "exclamationmark.circle.fill")
                    }
                    .font(DSTypography.rowBadge)
                    .foregroundStyle(.orange)
                    .labelStyle(.titleAndIcon)
                    .fixedSize()
                }
            }

            if let ownerName = item.ownerName, !ownerName.isEmpty {
                Text(ownerName)
                    .font(DSTypography.rowCaption)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: onSelect)
        .accessibilityHidden(true)
    }

    private var attendeesView: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            ForEach(item.attendees) { attendee in
                EveCalendarAttendeeRow(
                    attendee: attendee,
                    isEnabled: !item.isPast,
                    onRespond: onRespond
                )
            }
        }
    }

    private var footerView: some View {
        HStack(alignment: .center, spacing: DSSpacing.md) {
            VStack(alignment: .leading, spacing: DSSpacing.xxs) {
                Text(.due(localTimeString))
                    .font(DSTypography.rowMeta)
                    .foregroundStyle(.secondary)
                Text(.utc(utcTimeString))
                    .font(DSTypography.rowCaption)
                    .foregroundStyle(.tertiary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture(perform: onSelect)
            .accessibilityHidden(true)

            Button {
                runCalendarAction { try await onToggleMacCalendar() }
            } label: {
                Group {
                    if isCalendarBusy {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Image(systemName: item.isInMacCalendar ? "calendar.badge.minus" : "calendar.badge.plus")
                            .font(.body.weight(.medium))
                    }
                }
                .frame(width: DSSpacing.actionHit, height: DSSpacing.actionHit)
            }
            .buttonStyle(.glass)
            .controlSize(.small)
            .disabled(isCalendarBusy)
            .help(String(localized: item.isInMacCalendar ? .removeFromCalendar : .addToCalendar))
            .accessibilityLabel(
                Text(
                    item.isInMacCalendar
                        ? .accessibilityRemoveFromCalendar(item.title)
                        : .accessibilityAddToCalendar(item.title)
                )
            )
        }
    }

    private func runCalendarAction(_ action: @escaping () async throws -> Void) {
        guard !isCalendarBusy else { return }
        isCalendarBusy = true
        Task { @MainActor in
            defer { isCalendarBusy = false }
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
}
