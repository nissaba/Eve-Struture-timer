//
//  CharacterSidebarView.swift
//  Eve Struture timer
//

import SwiftUI
import TipKit

/// Left-rail character list: portraits, calendar visibility, Finder-style [+ | −] bar.
struct CharacterSidebarView: View {
    @EnvironmentObject private var accountStore: CharacterAccountStore
    @State private var selection: Int?
    @State private var characterPendingRemoval: CharacterAccountSnapshot?
    @State private var showRemoveConfirm = false
    private let connectESITip = ConnectESITip()

    var body: some View {
        Group {
            if accountStore.accounts.isEmpty {
                emptyState
            } else {
                characterList
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppBackground())
        .navigationTitle(Text(LocalizedStringResource("Characters")))
        .safeAreaInset(edge: .bottom, spacing: 0) {
            addRemoveBar
        }
        .onChange(of: accountStore.accounts) { _, accounts in
            if let selection, !accounts.contains(where: { $0.id == selection }) {
                self.selection = accounts.first?.id
            } else if selection == nil {
                self.selection = accounts.first?.id
            }
        }
        .onChange(of: accountStore.hasAnyAccount) { _, hasAccount in
            ConnectESITip.hasESIAccount = hasAccount
            if hasAccount {
                connectESITip.invalidate(reason: .actionPerformed)
            }
        }
        .task {
            ConnectESITip.hasESIAccount = accountStore.hasAnyAccount
            selection = accountStore.accounts.first?.id
            await ConnectESITip.timersOpened.donate()
        }
        .confirmationDialog(
            removeConfirmTitle,
            isPresented: $showRemoveConfirm,
            titleVisibility: .visible
        ) {
            Button(.removeCharacter, role: .destructive) {
                if let character = characterPendingRemoval {
                    accountStore.removeAccount(characterId: character.id)
                    if selection == character.id {
                        selection = accountStore.accounts.first?.id
                    }
                }
                characterPendingRemoval = nil
            }
            Button(.cancel, role: .cancel) {
                characterPendingRemoval = nil
            }
        }
    }

    /// Finder / Mail style footer: compact [+ | −] on the pane itself.
    private var addRemoveBar: some View {
        VStack(spacing: 0) {
            Divider()
            HStack(spacing: 0) {
                Button {
                    accountStore.addCharacter()
                } label: {
                    Image(systemName: "plus")
                        .frame(width: 28, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .disabled(accountStore.isLoggingIn)
                .help(String(localized: .addCharacter))
                .accessibilityLabel(Text(.addCharacter))
                .popoverTip(connectESITip, arrowEdge: .top) { action in
                    if action.id == "add-character" {
                        accountStore.addCharacter()
                    }
                }

                Divider()
                    .frame(height: 14)
                    .padding(.horizontal, 2)

                Button {
                    requestRemoveSelected()
                } label: {
                    Image(systemName: "minus")
                        .frame(width: 28, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .disabled(selectedAccount == nil)
                .help(selectedAccount.map { String(localized: "Accessibility Remove Character \($0.name)") }
                      ?? String(localized: .removeCharacter))
                .accessibilityLabel(
                    Text(
                        selectedAccount.map { String(localized: "Accessibility Remove Character \($0.name)") }
                            ?? String(localized: .removeCharacter)
                    )
                )

                Spacer(minLength: 0)
            }
            .padding(.horizontal, DSSpacing.xs)
            .padding(.vertical, DSSpacing.xs)
            .background(.bar)
        }
    }

    private var selectedAccount: CharacterAccountSnapshot? {
        guard let selection else { return nil }
        return accountStore.accounts.first(where: { $0.id == selection })
    }

    private func requestRemoveSelected() {
        guard let account = selectedAccount else { return }
        characterPendingRemoval = account
        showRemoveConfirm = true
    }

    private var removeConfirmTitle: String {
        if let name = characterPendingRemoval?.name {
            String(localized: "Remove Character Confirm \(name)")
        } else {
            String(localized: .removeCharacter)
        }
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label {
                Text(LocalizedStringResource("No Characters Connected"))
            } icon: {
                Image(systemName: "person.crop.circle.badge.plus")
            }
        } description: {
            Text(LocalizedStringResource("No Characters Connected Message"))
        }
        .padding(DSSpacing.lg)
    }

    private var characterList: some View {
        List(selection: $selection) {
            ForEach(accountStore.accounts) { account in
                CharacterSidebarRow(
                    account: account,
                    onToggleVisibility: {
                        accountStore.setCalendarVisible(!account.isCalendarVisible, for: account.id)
                    }
                )
                .tag(account.id)
                .listRowBackground(Color.clear)
            }
        }
        .listStyle(.sidebar)
        .scrollContentBackground(.hidden)
    }
}

private struct CharacterSidebarRow: View {
    let account: CharacterAccountSnapshot
    var onToggleVisibility: () -> Void

    var body: some View {
        HStack(spacing: DSSpacing.sm) {
            portrait
                .frame(width: 36, height: 36)
                .clipShape(RoundedRectangle(cornerRadius: DSSpacing.fieldCorner, style: .continuous))

            Text(account.name)
                .font(DSTypography.rowMeta)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)

            Button(action: onToggleVisibility) {
                Image(systemName: account.isCalendarVisible ? "eye" : "eye.slash")
                    .font(.body.weight(.medium))
                    .foregroundStyle(account.isCalendarVisible ? .primary : .secondary)
                    .frame(width: DSSpacing.actionHit, height: DSSpacing.actionHit)
            }
            .buttonStyle(.plain)
            .help(visibilityHelp)
            .accessibilityLabel(Text(visibilityHelp))
        }
        .padding(.vertical, DSSpacing.xxs)
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private var portrait: some View {
        if let url = account.portraitURL {
            AsyncImage(url: url) { phase in
                switch phase {
                case .success(let image):
                    image
                        .resizable()
                        .scaledToFill()
                case .failure:
                    placeholder
                case .empty:
                    ProgressView()
                        .controlSize(.small)
                @unknown default:
                    placeholder
                }
            }
        } else {
            placeholder
        }
    }

    private var placeholder: some View {
        Image(systemName: "person.crop.circle.fill")
            .resizable()
            .scaledToFit()
            .foregroundStyle(.secondary)
            .padding(DSSpacing.xs)
            .background(.ultraThinMaterial)
    }

    private var visibilityHelp: String {
        account.isCalendarVisible
            ? String(localized: "Accessibility Hide Calendar \(account.name)")
            : String(localized: "Accessibility Show Calendar \(account.name)")
    }
}
