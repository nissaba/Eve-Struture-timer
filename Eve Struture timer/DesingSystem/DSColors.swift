//
//  DSColors.swift
//  Eve Struture timer
//
//  Created by Pascale on 2026-04-18.
//

import SwiftUI

enum DSColors {
    /// Top of the main window gradient (cool slate / void).
    static func backgroundTop(for scheme: ColorScheme) -> Color {
        switch scheme {
        case .dark:
            Color(red: 0.043, green: 0.071, blue: 0.125) // #0B1220
        default:
            Color(red: 0.910, green: 0.933, blue: 0.961) // #E8EEF5
        }
    }

    /// Bottom of the main window gradient.
    static func backgroundBottom(for scheme: ColorScheme) -> Color {
        switch scheme {
        case .dark:
            Color(red: 0.102, green: 0.153, blue: 0.251) // #1A2740
        default:
            Color(red: 0.969, green: 0.976, blue: 0.988) // #F7F9FC
        }
    }

    /// Solid destructive red that stays readable on glass rows in both schemes.
    static func destructiveFill(for scheme: ColorScheme) -> Color {
        switch scheme {
        case .dark:
            Color(red: 0.92, green: 0.28, blue: 0.30)
        default:
            Color(red: 0.78, green: 0.16, blue: 0.20)
        }
    }
}

/// Calm light/dark gradient behind Liquid Glass content.
struct AppBackground: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        LinearGradient(
            colors: [
                DSColors.backgroundTop(for: colorScheme),
                DSColors.backgroundBottom(for: colorScheme)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        .ignoresSafeArea()
    }
}
