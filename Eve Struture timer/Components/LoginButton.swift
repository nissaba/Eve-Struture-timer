//
//  LoginButton.swift
//  Eve Struture timer
//
//  Created by Pascale on 2025-08-03.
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
                .foregroundColor(.red)
        }

        Divider()

        Button(.addEvents) {
            if accountStore.hasAnyAccount && !accountStore.hasStructureAccess {
                accountStore.showRoleAlert = true
            }
            // TODO: import corporation structure reinforcements when role is valid
        }
        .disabled(!accountStore.hasAnyAccount || accountStore.isCheckingStructureAccess)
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
