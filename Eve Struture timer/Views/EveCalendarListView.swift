//
//  EveCalendarListView.swift
//  Eve Struture timer
//

import SwiftUI

/// Lists EVE Online character calendar events and syncs them to macOS Calendar.
struct EveCalendarListView: View {
    @EnvironmentObject private var accountStore: CharacterAccountStore
    @EnvironmentObject private var userFeedback: UserFeedback
    @StateObject private var viewModel = EveCalendarViewModel()
    @State private var path = NavigationPath()
    @State private var selectedEventID: Int?
    @State private var searchText = ""
    @State private var reloadTask: Task<Void, Never>?

    var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                AppBackground()
                content
            }
            .navigationTitle(.eveCalendar)
            .searchable(text: $searchText, prompt: Text(.searchEveCalendar))
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        scheduleReload()
                    } label: {
                        Label(.refresh, systemImage: "arrow.clockwise")
                    }
                    .disabled(!accountStore.hasAnyAccount || viewModel.isLoading)
                    .accessibilityHint(Text(.accessibilityPullToRefresh))
                }
            }
            .navigationDestination(for: Int.self) { eventId in
                if let item = viewModel.events.first(where: { $0.eventId == eventId }) {
                    EveCalendarEventDetailView(
                        item: item,
                        onToggleMacCalendar: {
                            guard let live = viewModel.events.first(where: { $0.eventId == eventId })
                            else { return }
                            try await toggleMacCalendar(for: live)
                        },
                        onRespond: { characterId, response in
                            guard let live = viewModel.events.first(where: { $0.eventId == eventId })
                            else { return }
                            try await respond(to: live, asCharacter: characterId, with: response)
                        }
                    )
                } else {
                    ContentUnavailableView {
                        Label(.error, systemImage: "exclamationmark.triangle")
                    } description: {
                        Text(LocalizedStringResource("Calendar Detail Missing Event"))
                    } actions: {
                        Button(LocalizedStringResource("Calendar Detail Back To List")) {
                            if !path.isEmpty { path.removeLast() }
                        }
                    }
                }
            }
            .task(id: accountVisibilityKey) {
                scheduleReload()
            }
            .onChange(of: path.count) { _, count in
                // Leaving the detail clears the list highlight.
                if count == 0 {
                    selectedEventID = nil
                }
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        if !FeatureFlags.eveOnlineSSO {
            ContentUnavailableView(
                .eveCalendarUnavailable,
                systemImage: "calendar.badge.exclamationmark",
                description: Text(.eveCalendarUnavailableMessage)
            )
        } else if !accountStore.hasAnyAccount {
            ContentUnavailableView {
                Label(.signInToViewEveCalendar, systemImage: "person.crop.circle.badge.plus")
            } description: {
                Text(.signInToViewEveCalendarMessage)
            }
        } else if accountStore.visibleCalendarAccounts.isEmpty {
            ContentUnavailableView {
                Label(.noVisibleEveCalendars, systemImage: "eye.slash")
            } description: {
                Text(.noVisibleEveCalendarsMessage)
            }
        } else if viewModel.isLoading && viewModel.events.isEmpty {
            ProgressView()
                .controlSize(.large)
        } else if let error = viewModel.errorMessage, viewModel.events.isEmpty {
            MacPullToRefresh(onRefresh: reloadNow) {
                ContentUnavailableView {
                    Label(.error, systemImage: "exclamationmark.triangle")
                } description: {
                    Text(error)
                } actions: {
                    Button(.refresh) {
                        scheduleReload()
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 320)
                .padding()
            }
        } else if viewModel.events.isEmpty {
            MacPullToRefresh(onRefresh: reloadNow) {
                ContentUnavailableView(
                    .noEveCalendarEvents,
                    systemImage: "calendar",
                    description: Text(.noEveCalendarEventsMessage)
                )
                .frame(maxWidth: .infinity, minHeight: 320)
                .padding()
            }
        } else {
            let sections = viewModel.monthSections(matching: searchText)
            if sections.isEmpty {
                MacPullToRefresh(onRefresh: reloadNow) {
                    ContentUnavailableView(
                        .noMatchingEveCalendarEvents,
                        systemImage: "magnifyingglass",
                        description: Text(.noMatchingEveCalendarEventsMessage)
                    )
                    .frame(maxWidth: .infinity, minHeight: 320)
                    .padding()
                }
            } else {
                MacPullToRefresh(onRefresh: reloadNow) {
                    GlassEffectContainer(spacing: DSSpacing.listStack) {
                        LazyVStack(alignment: .leading, spacing: DSSpacing.listStack, pinnedViews: [.sectionHeaders]) {
                            ForEach(sections) { section in
                                Section {
                                    ForEach(section.events) { item in
                                        EveCalendarEventRow(
                                            item: item,
                                            isSelected: selectedEventID == item.id,
                                            onOpenDetail: {
                                                selectedEventID = item.id
                                                path.append(item.eventId)
                                            },
                                            onToggleMacCalendar: {
                                                try await toggleMacCalendar(for: item)
                                            }
                                        )
                                    }
                                } header: {
                                    Text(section.title)
                                        .font(DSTypography.sectionHeader)
                                        .foregroundStyle(.secondary)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .padding(.horizontal, DSSpacing.xs)
                                        .padding(.vertical, DSSpacing.sm)
                                        .background(.ultraThinMaterial)
                                }
                            }
                        }
                    }
                    .padding(DSSpacing.listPadding)
                }
            }
        }
    }

    private var accountVisibilityKey: String {
        accountStore.accounts
            .map { "\($0.id):\($0.isCalendarVisible)" }
            .joined(separator: "|")
    }

    /// Cancels any in-flight reload so adding a character cannot race token refresh.
    private func scheduleReload() {
        reloadTask?.cancel()
        reloadTask = Task {
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled else { return }
            await viewModel.refresh(using: accountStore)
        }
    }

    private func reloadNow() async {
        reloadTask?.cancel()
        let started = Date()
        await viewModel.refresh(using: accountStore)
        let remaining = 0.45 - Date().timeIntervalSince(started)
        if remaining > 0 {
            try? await Task.sleep(nanoseconds: UInt64(remaining * 1_000_000_000))
        }
    }

    private func toggleMacCalendar(for item: EveCalendarListItem) async throws {
        let characterId = item.primaryCharacterId
        guard accountStore.accessToken(for: characterId) != nil else { return }

        if item.isInMacCalendar {
            try await viewModel.removeFromMacCalendar(item: item)
            userFeedback.showRemovedFromCalendar(systemName: item.title)
        } else {
            try await viewModel.addToMacCalendar(
                item: item,
                characterId: characterId,
                accountStore: accountStore
            )
            userFeedback.showAddedToCalendar(systemName: item.title)
        }
    }

    private func respond(
        to item: EveCalendarListItem,
        asCharacter characterId: Int,
        with response: EveCalendarInvitationResponse
    ) async throws {
        // Prefer the live list item so RSVP updates stay in sync after refresh.
        let live = viewModel.events.first(where: { $0.eventId == item.eventId }) ?? item
        try await viewModel.respond(
            to: live,
            asCharacter: characterId,
            with: response,
            accountStore: accountStore
        )

        let title: LocalizedStringResource = switch response {
        case .accepted: .invitationAccepted
        case .declined: .invitationDeclined
        case .tentative: .invitationMarkedTentative
        }
        let name = live.attendees.first(where: { $0.characterId == characterId })?.characterName
        let detail = name.map { "\($0) — \(live.title)" } ?? live.title
        userFeedback.showInvitationResponse(title, eventTitle: detail)
    }
}
