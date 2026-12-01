//
//  EveCalendarEventRow.swift
//  Eve Struture timer
//

import SwiftUI

/// Compact EVE calendar event cell — title, owner, schedule, attendee summary (no inline RSVP).
struct EveCalendarEventRow: View {
    let item: EveCalendarListItem
    let isSelected: Bool
    var onOpenDetail: () -> Void
    var onToggleMacCalendar: () async throws -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isCalendarBusy = false
    @State private var alertMessage = ""
    @State private var showAlert = false

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.md) {
            headerView
            summaryView
            footerView
        }
        .padding(.horizontal, DSSpacing.rowPaddingH)
        .padding(.vertical, DSSpacing.rowPaddingV)
        .opacity(item.isPast ? DSSpacing.pastOpacity : 1)
        .glassEffect(rowGlass, in: .rect(cornerRadius: DSSpacing.rowCorner))
        .accessibleAnimation(.spring(duration: 0.28), value: isSelected, reduceMotion: reduceMotion)
        .contentShape(Rectangle())
        .onTapGesture(perform: onOpenDetail)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(.accessibilityEveEventRow(item.title)))
        .accessibilityValue(accessibilityValueText)
        .accessibilityHint(Text(LocalizedStringResource("Accessibility Eve Event Open Detail")))
        .accessibilityAddTraits(isSelected ? [.isSelected, .isButton] : .isButton)
        .accessibilityAction(named: Text(.accessibilitySelected), onOpenDetail)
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
        parts.append(item.attendeeSummaryLabel)
        if item.importance > 0 { parts.append(String(localized: .accessibilityImportantEvent)) }
        if item.isPast { parts.append(String(localized: .accessibilityPastDue)) }
        parts.append(
            item.isInMacCalendar
                ? String(localized: .accessibilityInMacCalendar)
                : String(localized: .accessibilityNotInMacCalendar)
        )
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
        .accessibilityHidden(true)
    }

    private var summaryView: some View {
        HStack(spacing: 6) {
            Text("\(item.attendees.count)")
            Image(systemName: "person.crop.circle")
                .imageScale(.small)

            Text("|")
                .foregroundStyle(.tertiary)

            Text(LocalizedStringResource("Calendar RSVP Summary Prefix"))
                .fontWeight(.medium)

            rsvpStat(count: item.acceptedCount, systemImage: "checkmark", tint: Color(red: 0.20, green: 0.78, blue: 0.35))
            rsvpStat(count: item.tentativeCount, systemImage: "questionmark", tint: Color(red: 1.0, green: 0.55, blue: 0.10))
            rsvpStat(count: item.declinedCount, systemImage: "xmark", tint: Color(red: 1.0, green: 0.27, blue: 0.23))
        }
        .font(DSTypography.rowCaption)
        .foregroundStyle(.secondary)
        .lineLimit(1)
        .accessibilityHidden(true)
    }

    private func rsvpStat(count: Int, systemImage: String, tint: Color) -> some View {
        HStack(spacing: 2) {
            Text("\(count)")
            Image(systemName: systemImage)
                .imageScale(.small)
                .fontWeight(.semibold)
                .foregroundStyle(tint)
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
