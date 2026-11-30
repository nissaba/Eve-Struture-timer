//
//  LoginButton.swift
//  Eve Struture timer
//

import SwiftUI

/// Eve ESI command-menu content: connected characters, visibility, add/remove.
struct LoginButton: View {
    @EnvironmentObject var accountStore: CharacterAccountStore

    var body: some View {
        if accountStore.hasAnyAccount {
            ForEach(accountStore.accounts) { account in
                Menu(account.name) {
                    Toggle(isOn: calendarVisibilityBinding(for: account)) {
                        Text(.showInEveCalendar)
                    }
                    Divider()
                    Button(.removeCharacter, role: .destructive) {
                        accountStore.removeAccount(characterId: account.id)
                    }
                }
            }

            Divider()

            Button(.addCharacter) {
                accountStore.addCharacter()
            }
            .disabled(accountStore.isLoggingIn)
            .keyboardShortcut("L")

            Button(.removeAllCharacters, role: .destructive) {
                accountStore.removeAllAccounts()
            }
        } else {
            Button(.addCharacter) {
                accountStore.addCharacter()
            }
            .disabled(accountStore.isLoggingIn)
            .keyboardShortcut("L")
        }

        if let error = accountStore.loginError {
            Text(.loginFailed(error.localizedDescription))
                .foregroundStyle(.red)
        }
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
}

/// Toolbar control that surfaces ESI account presence in-window (not only the menu bar).
struct EveESIToolbarMenu: View {
    @EnvironmentObject private var accountStore: CharacterAccountStore

    var body: some View {
        Menu {
            LoginButton()
        } label: {
            Label {
                if accountStore.hasAnyAccount {
                    Text(accountStore.accounts.count == 1
                          ? accountStore.accounts[0].name
                          : String(localized: .eveEsi))
                } else {
                    Text(.addCharacter)
                }
            } icon: {
                Image(systemName: accountStore.hasAnyAccount
                      ? "person.crop.circle.badge.checkmark"
                      : "person.crop.circle.badge.plus")
            }
        }
        .disabled(!FeatureFlags.eveOnlineSSO || accountStore.isLoggingIn)
        .help(String(localized: .eveEsi))
        .accessibilityLabel(Text(.eveEsi))
    }
}
