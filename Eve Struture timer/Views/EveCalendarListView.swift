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
    @State private var selectedEventID: Int?
    @State private var searchText = ""
    @State private var reloadTask: Task<Void, Never>?

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()
                content
            }
            .navigationTitle(.eveCalendar)
            .searchable(text: $searchText, prompt: Text(.searchEveCalendar))
            .toolbar {
                if FeatureFlags.eveOnlineSSO {
                    ToolbarItem(placement: .automatic) {
                        EveESIToolbarMenu()
                    }
                }
                ToolbarItem(placement: .automatic) {
                    characterFilterMenu
                }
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
            .task(id: accountVisibilityKey) {
                scheduleReload()
            }
        }
    }

    private var characterFilterMenu: some View {
        Menu {
            if accountStore.accounts.isEmpty {
                Text(.signInToViewEveCalendar)
            } else {
                ForEach(accountStore.accounts) { account in
                    Toggle(isOn: calendarVisibilityBinding(for: account)) {
                        Text(account.name)
                    }
                }
            }
        } label: {
            Label(.calendarsFilter, systemImage: "line.3.horizontal.decrease.circle")
        }
        .disabled(!FeatureFlags.eveOnlineSSO)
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
            } actions: {
                Button(.addCharacter) {
                    accountStore.addCharacter()
                }
                .buttonStyle(.borderedProminent)
                .disabled(accountStore.isLoggingIn)
            }
        } else if accountStore.visibleCalendarAccounts.isEmpty {
            ContentUnavailableView {
                Label(.noVisibleEveCalendars, systemImage: "line.3.horizontal.decrease.circle")
            } description: {
                Text(.noVisibleEveCalendarsMessage)
            } actions: {
                characterFilterMenu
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
                                            onSelect: { selectedEventID = item.id },
                                            onToggleMacCalendar: {
                                                try await toggleMacCalendar(for: item)
                                            },
                                        onRespond: { characterId, response in
                                            try await respond(to: item, asCharacter: characterId, with: response)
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

    private func calendarVisibilityBinding(for account: CharacterAccountSnapshot) -> Binding<Bool> {
        Binding(
            get: {
                accountStore.accounts.first(where: { $0.id == account.id })?.isCalendarVisible
                    ?? account.isCalendarVisible
            },
            set: { accountStore.setCalendarVisible($0, for: account.id) }
        )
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
        try await viewModel.respond(
            to: item,
            asCharacter: characterId,
            with: response,
            accountStore: accountStore
        )

        let title: LocalizedStringResource = switch response {
        case .accepted: .invitationAccepted
        case .declined: .invitationDeclined
        case .tentative: .invitationMarkedTentative
        }
        let name = item.attendees.first(where: { $0.characterId == characterId })?.characterName
        let detail = name.map { "\($0) — \(item.title)" } ?? item.title
        userFeedback.showInvitationResponse(title, eventTitle: detail)
    }
}
