//
//  EveCalendarListView.swift
//  Eve Struture timer
//

import SwiftUI

/// Lists EVE Online character calendar events and syncs them to macOS Calendar.
struct EveCalendarListView: View {
    @EnvironmentObject private var authManager: AuthManager
    @EnvironmentObject private var userFeedback: UserFeedback
    @StateObject private var viewModel = EveCalendarViewModel()
    @State private var selectedEventID: Int?

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()
                content
            }
            .navigationTitle(.eveCalendar)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        Task { await reload() }
                    } label: {
                        Label(.refresh, systemImage: "arrow.clockwise")
                    }
                    .disabled(!isLoggedIn || viewModel.isLoading)
                }
            }
            .task(id: authTokenKey) {
                await reload()
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        if !FeatureFlags.eveOnlineSSO {
            emptyState(
                title: .eveCalendarUnavailable,
                message: .eveCalendarUnavailableMessage
            )
        } else if !isLoggedIn {
            emptyState(
                title: .signInToViewEveCalendar,
                message: .signInToViewEveCalendarMessage
            )
        } else if viewModel.isLoading && viewModel.events.isEmpty {
            ProgressView()
                .controlSize(.large)
        } else if let error = viewModel.errorMessage, viewModel.events.isEmpty {
            emptyState(title: .error, messageText: error)
        } else if viewModel.events.isEmpty {
            emptyState(
                title: .noEveCalendarEvents,
                message: .noEveCalendarEventsMessage
            )
        } else {
            ScrollView {
                GlassEffectContainer(spacing: 12) {
                    LazyVStack(spacing: 12) {
                        ForEach(viewModel.events) { item in
                            EveCalendarEventRow(
                                item: item,
                                isSelected: selectedEventID == item.eventId,
                                onSelect: { selectedEventID = item.eventId },
                                onToggleMacCalendar: {
                                    try await toggleMacCalendar(for: item)
                                },
                                onRespond: { response in
                                    try await respond(to: item, with: response)
                                }
                            )
                        }
                    }
                }
                .padding()
            }
        }
    }

    private func emptyState(title: LocalizedStringResource, message: LocalizedStringResource) -> some View {
        VStack(spacing: 8) {
            Text(title)
                .font(.headline)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
        }
    }

    private func emptyState(title: LocalizedStringResource, messageText: String) -> some View {
        VStack(spacing: 8) {
            Text(title)
                .font(.headline)
            Text(messageText)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
        }
    }

    private var isLoggedIn: Bool {
        authManager.accessToken != nil && authManager.characterID != nil
    }

    private var authTokenKey: String {
        "\(authManager.characterID ?? 0)-\(authManager.accessToken ?? "")"
    }

    private func reload() async {
        await viewModel.refresh(
            characterID: authManager.characterID,
            accessToken: authManager.accessToken
        )
    }

    private func toggleMacCalendar(for item: EveCalendarListItem) async throws {
        guard let characterID = authManager.characterID,
              let accessToken = authManager.accessToken else { return }

        if item.isInMacCalendar {
            try await viewModel.removeFromMacCalendar(item: item)
            userFeedback.showRemovedFromCalendar(systemName: item.title)
        } else {
            try await viewModel.addToMacCalendar(
                item: item,
                characterID: characterID,
                accessToken: accessToken
            )
            userFeedback.showAddedToCalendar(systemName: item.title)
        }
    }

    private func respond(
        to item: EveCalendarListItem,
        with response: EveCalendarInvitationResponse
    ) async throws {
        guard let characterID = authManager.characterID,
              let accessToken = authManager.accessToken else { return }

        try await viewModel.respond(
            to: item,
            with: response,
            characterID: characterID,
            accessToken: accessToken
        )

        let title: LocalizedStringResource = switch response {
        case .accepted: .invitationAccepted
        case .declined: .invitationDeclined
        case .tentative: .invitationMarkedTentative
        }
        userFeedback.showInvitationResponse(title, eventTitle: item.title)
    }
}
