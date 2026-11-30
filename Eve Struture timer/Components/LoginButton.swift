//
//  LoginButton.swift
//  Eve Struture timer
//
//  Created by Pascale on 2025-08-03.
//

import SwiftUI

struct LoginButton: View {
    @EnvironmentObject var authManager: AuthManager

    var body: some View {
        VStack {
            if authManager.accessToken != nil {
                Button(.logout) {
                    authManager.logout()
                }
            } else {
                Button(.esiLogin) {
                    authManager.signIn()
                }
                .disabled(authManager.isLoggingIn)
            }

            if let error = authManager.loginError {
                Text(.loginFailed(error.localizedDescription))
                    .foregroundColor(.red)
            }
            if let name = authManager.characterName {
                Text(.loggedInAs(name))
            }

            Divider()

            Button(.addEvents) {
                if authManager.accessToken != nil && !authManager.hasStructureAccess {
                    authManager.showRoleAlert = true
                }
                // TODO: handle add events action when role is valid
            }
            .disabled(authManager.accessToken == nil || authManager.isCheckingStructureAccess)
        }
    }
}
