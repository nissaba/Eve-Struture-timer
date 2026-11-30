import SwiftUI

struct HelpView: View {
    let closeAction: () -> Void

    private let appWebsiteURL = URL(string: "https://nissabba.github.io")!
    private let supportEmailURL = URL(string: "mailto:nissaa@gmail.com?subject=Eve%20Structure%20Timer%20Support")!

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: DSSpacing.xxl) {
                    Text(.needHelp)
                        .font(.title2.weight(.bold))

                    helpSection(title: .helpTimersTitle, body: .helpTimersBody, systemImage: "shield.lefthalf.filled")
                    helpSection(title: .helpCalendarTitle, body: .helpCalendarBody, systemImage: "calendar")
                    if FeatureFlags.eveOnlineSSO {
                        helpSection(title: .helpEveEsiTitle, body: .helpEveEsiBody, systemImage: "person.crop.circle.badge.plus")
                    }
                    helpSection(title: .helpShortcutsTitle, body: .helpShortcutsBody, systemImage: "keyboard")

                    VStack(alignment: .leading, spacing: DSSpacing.sm) {
                        Text(.ifYouHaveQuestionsOrEncounterAProblemYouCan)
                            .font(.body)
                            .foregroundStyle(.secondary)
                        Link(.visitTheEveStructureTimerWebsite, destination: appWebsiteURL)
                        Link(.contactSupportViaEmail, destination: supportEmailURL)
                    }

                    HStack {
                        Spacer()
                        Button(.close, action: closeAction)
                            .keyboardShortcut(.cancelAction)
                    }
                }
                .padding(DSSpacing.xxxl)
            }
        }
        .frame(minWidth: 420, idealWidth: 460, minHeight: 420, idealHeight: 520)
    }

    private func helpSection(
        title: LocalizedStringResource,
        body: LocalizedStringResource,
        systemImage: String
    ) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.xs) {
            Label(title, systemImage: systemImage)
                .font(.headline)
            Text(body)
                .font(.body)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(DSSpacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(.regular, in: .rect(cornerRadius: DSSpacing.rowCorner))
        .accessibilityElement(children: .combine)
    }
}
