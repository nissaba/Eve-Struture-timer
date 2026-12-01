//
//  EveCalendarEventDetailView.swift
//  Eve Struture timer
//

import SwiftUI

/// Full EVE calendar event detail: schedule, owner, description, per-character RSVP.
struct EveCalendarEventDetailView: View {
    let item: EveCalendarListItem
    var onToggleMacCalendar: () async throws -> Void
    var onRespond: (Int, EveCalendarInvitationResponse) async throws -> Void

    @State private var isCalendarBusy = false
    @State private var alertMessage = ""
    @State private var showAlert = false

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                GlassEffectContainer(spacing: DSSpacing.listStack) {
                    VStack(alignment: .leading, spacing: DSSpacing.listStack) {
                        headerCard
                        scheduleCard
                        descriptionCard
                        attendeesCard
                    }
                }
                .padding(DSSpacing.listPadding)
            }
        }
        .navigationTitle(item.title)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    runCalendarAction { try await onToggleMacCalendar() }
                } label: {
                    if isCalendarBusy {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Label(
                            item.isInMacCalendar ? .removeFromCalendar : .addToCalendar,
                            systemImage: item.isInMacCalendar
                                ? "calendar.badge.minus"
                                : "calendar.badge.plus"
                        )
                    }
                }
                .disabled(isCalendarBusy)
            }
        }
        .alert(alertMessage, isPresented: $showAlert) {
            Button(.ok, role: .cancel) {}
        }
    }

    private var headerCard: some View {
        VStack(alignment: .leading, spacing: DSSpacing.sm) {
            Text(item.title)
                .font(DSTypography.rowTitle)
                .strikethrough(item.isPast)

            HStack(spacing: DSSpacing.sm) {
                if let kind = item.ownerKindLabel {
                    Label {
                        Text(kind)
                    } icon: {
                        Image(systemName: item.ownerKindSystemImage)
                    }
                    .font(DSTypography.rowBadge)
                    .foregroundStyle(.secondary)
                    .labelStyle(.titleAndIcon)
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
                }
            }

            if let ownerName = item.ownerName, !ownerName.isEmpty {
                Text(ownerName)
                    .font(DSTypography.rowMeta)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, DSSpacing.rowPaddingH)
        .padding(.vertical, DSSpacing.rowPaddingV)
        .glassEffect(.regular, in: .rect(cornerRadius: DSSpacing.rowCorner))
    }

    private var scheduleCard: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            Text(LocalizedStringResource("Calendar Detail Schedule"))
                .font(DSTypography.sectionHeader)
                .foregroundStyle(.secondary)

            Text(.due(format(item.eventDate, utc: false)))
                .font(DSTypography.rowMeta)
            Text(.utc(format(item.eventDate, utc: true)))
                .font(DSTypography.rowCaption)
                .foregroundStyle(.tertiary)

            if let end = item.endDate {
                Text(LocalizedStringResource("Calendar Detail Ends \(format(end, utc: false))"))
                    .font(DSTypography.rowMeta)
                    .foregroundStyle(.secondary)
            }

            if let minutes = item.durationMinutes {
                Text(LocalizedStringResource("Calendar Detail Duration \(minutes)"))
                    .font(DSTypography.rowCaption)
                    .foregroundStyle(.tertiary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, DSSpacing.rowPaddingH)
        .padding(.vertical, DSSpacing.rowPaddingV)
        .glassEffect(.regular, in: .rect(cornerRadius: DSSpacing.rowCorner))
    }

    private var descriptionCard: some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            Text(LocalizedStringResource("Calendar Detail Description"))
                .font(DSTypography.sectionHeader)
                .foregroundStyle(.secondary)

            if item.plainDescription.isEmpty {
                Text(LocalizedStringResource("Calendar Detail No Description"))
                    .font(DSTypography.rowMeta)
                    .foregroundStyle(.tertiary)
            } else {
                Text(item.plainDescription)
                    .font(DSTypography.rowMeta)
                    .foregroundStyle(.primary)
                    .textSelection(.enabled)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, DSSpacing.rowPaddingH)
        .padding(.vertical, DSSpacing.rowPaddingV)
        .glassEffect(.regular, in: .rect(cornerRadius: DSSpacing.rowCorner))
    }

    private var attendeesCard: some View {
        VStack(alignment: .leading, spacing: DSSpacing.sm) {
            Text(LocalizedStringResource("Calendar Detail Characters"))
                .font(DSTypography.sectionHeader)
                .foregroundStyle(.secondary)

            if item.attendees.isEmpty {
                Text(LocalizedStringResource("Calendar Detail No Characters"))
                    .font(DSTypography.rowMeta)
                    .foregroundStyle(.tertiary)
            } else {
                ForEach(item.attendees) { attendee in
                    EveCalendarAttendeeRow(
                        attendee: attendee,
                        isEnabled: !item.isPast,
                        onRespond: onRespond
                    )
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, DSSpacing.rowPaddingH)
        .padding(.vertical, DSSpacing.rowPaddingV)
        .glassEffect(.regular, in: .rect(cornerRadius: DSSpacing.rowCorner))
    }

    private func format(_ date: Date, utc: Bool) -> String {
        let formatter = DateFormatter()
        formatter.timeZone = utc ? TimeZone(abbreviation: "UTC") : .current
        formatter.dateFormat = "dd/MM/yyyy HH:mm"
        return formatter.string(from: date)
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
}
