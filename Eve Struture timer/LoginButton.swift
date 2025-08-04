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
                Button("Logout") {
                    authManager.logout()
                }
            } else {
                Button("ESI Login") {
                    authManager.signIn()
                }
                .disabled(authManager.isLoggingIn)
            }

            if let error = authManager.loginError {
                Text("Login failed: \(error.localizedDescription)")
                    .foregroundColor(.red)
            }
            if authManager.accessToken != nil {
                if let name = authManager.characterName {
                    Text("Logged in as \(name)")
                }
                if authManager.hasStructureAccess {
                    Text("Structure access: ✓")
                        .foregroundColor(.green)
                } else {
                    Text("No structure access — Station_Manager role required")
                        .foregroundColor(.orange)
                }
            }
        }
    }
}
