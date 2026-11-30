//
//  OnboardingTips.swift
//  Eve Struture timer
//
//  Progressive TipKit onboarding — overlays, not a one-shot dump.
//

import TipKit

/// First tip: create a reinforcement timer (shown a few times near the Add control).
struct CreateTimerTip: Tip {
    var id: String { "create-timer" }

    var title: Text {
        Text(LocalizedStringResource("Tip Create Timer Title"))
    }

    var message: Text? {
        Text(LocalizedStringResource("Tip Create Timer Message"))
    }

    var image: Image? {
        Image(systemName: "shield.lefthalf.filled")
    }

    var actions: [Action] {
        [
            Action(id: "add-timer", title: String(localized: .welcomeGetStarted))
        ]
    }

    var options: [TipOption] {
        [
            Tips.MaxDisplayCount(3),
            // First tip may appear on first launch even when global frequency is daily.
            Tips.IgnoresDisplayFrequency(true)
        ]
    }
}

/// Second tip: connect an ESI character after the timers surface has been seen a couple of times.
struct ConnectESITip: Tip {
    var id: String { "connect-esi" }

    /// Donated each time the Timers list appears — gates progressive disclosure.
    static let timersOpened = Tips.Event(id: "timersOpened")

    @Parameter
    static var hasESIAccount: Bool = false

    var title: Text {
        Text(LocalizedStringResource("Tip Connect ESI Title"))
    }

    var message: Text? {
        Text(LocalizedStringResource("Tip Connect ESI Message"))
    }

    var image: Image? {
        Image(systemName: "person.crop.circle.badge.plus")
    }

    var actions: [Action] {
        [
            Action(id: "add-character", title: String(localized: .addCharacter))
        ]
    }

    var rules: [Rule] {
        #Rule(Self.$hasESIAccount) { !$0 }
        // Wait until the user has opened Timers at least twice before nudging ESI.
        #Rule(Self.timersOpened) {
            $0.donations.count >= 2
        }
    }

    var options: [TipOption] {
        [
            Tips.MaxDisplayCount(2)
        ]
    }
}

enum OnboardingTips {
    /// Call once at app launch. Daily frequency avoids stacking tips in one session.
    static func configure() {
        try? Tips.configure([
            .displayFrequency(.daily)
        ])
    }
}
