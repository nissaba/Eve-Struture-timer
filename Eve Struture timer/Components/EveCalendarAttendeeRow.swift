//
//  EveCalendarAttendeeRow.swift
//  Eve Struture timer
//

import SwiftUI

/// Compact character line: name (caption) + optically matched RSVP symbols.
struct EveCalendarAttendeeRow: View {
    let attendee: EveCalendarAttendee
    var isEnabled: Bool = true
    var onRespond: (Int, EveCalendarInvitationResponse) async throws -> Void

    @State private var isBusy = false
    @State private var alertMessage = ""
    @State private var showAlert = false

    private var selectedResponse: EveCalendarInvitationResponse? {
        EveCalendarInvitationResponse(rawValue: attendee.response)
    }

    private var statusDescription: String {
        if let selectedResponse {
            return EveCalendarListItem.responseLabel(for: selectedResponse.rawValue)
        }
        return String(localized: .accessibilityNoResponseYet)
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(attendee.characterName)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityHidden(true)

            responseControls
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(.accessibilityResponseGroup(attendee.characterName)))
        .accessibilityValue(Text(statusDescription))
        .alert(alertMessage, isPresented: $showAlert) {
            Button(.ok, role: .cancel) {}
        }
    }

    private var responseControls: some View {
        HStack(alignment: .center, spacing: 2) {
            responseButton(
                .accepted,
                systemImage: "checkmark",
                activeColor: Color(red: 0.20, green: 0.78, blue: 0.35),
                help: .calendarResponseAccepted
            )
            responseButton(
                .tentative,
                systemImage: "questionmark",
                activeColor: Color(red: 1.0, green: 0.55, blue: 0.10),
                help: .calendarResponseTentative
            )
            responseButton(
                .declined,
                systemImage: "xmark",
                activeColor: Color(red: 1.0, green: 0.27, blue: 0.23),
                help: .calendarResponseDeclined
            )
        }
        .opacity(isBusy ? 0.55 : 1)
        .accessibilityElement(children: .contain)
    }

    private func responseButton(
        _ response: EveCalendarInvitationResponse,
        systemImage: String,
        activeColor: Color,
        help: LocalizedStringResource
    ) -> some View {
        let isSelected = selectedResponse == response
        let responseTitle = String(localized: help)
        return Button {
            guard !isSelected else { return }
            runRespond(response)
        } label: {
            Image(systemName: systemImage)
                .font(.caption2.weight(.bold))
                .imageScale(.small)
                .foregroundStyle(isSelected ? Color.white : .secondary)
                .frame(width: 14, height: 12)
                .background {
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(isSelected ? activeColor : Color.clear)
                }
                .overlay {
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .strokeBorder(
                            isSelected ? activeColor : Color.secondary.opacity(0.28),
                            lineWidth: 0.5
                        )
                }
                .padding(2)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled || isBusy)
        .help("\(attendee.characterName): \(responseTitle)")
        .accessibilityLabel(Text(.accessibilityResponseButton(responseTitle, attendee.characterName)))
        .accessibilityHint(Text(.accessibilityResponseHint))
        .accessibilityAddTraits(isSelected ? [.isSelected, .isButton] : .isButton)
        .accessibilityValue(
            Text(isSelected ? String(localized: .accessibilitySelected) : String(localized: .accessibilityNoResponseYet))
        )
    }

    private func runRespond(_ response: EveCalendarInvitationResponse) {
        guard !isBusy else { return }
        isBusy = true
        Task { @MainActor in
            defer { isBusy = false }
            do {
                try await onRespond(attendee.characterId, response)
                AccessibilitySupport.announce(
                    "\(attendee.characterName): \(EveCalendarListItem.responseLabel(for: response.rawValue))"
                )
            } catch {
                alertMessage = error.localizedDescription
                showAlert = true
            }
        }
    }
}
