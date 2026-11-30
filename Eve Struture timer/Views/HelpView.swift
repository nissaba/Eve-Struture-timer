import SwiftUI

struct HelpView: View {
    let closeAction: () -> Void

    private let appWebsiteURL = URL(string: "https://nissabba.github.io")!
    private let supportEmailURL = URL(string: "mailto:nissaa@gmail.com?subject=Eve%20Structure%20Timer%20Support")!

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(.needHelp)
                .font(.title2.bold())

            Text(.ifYouHaveQuestionsOrEncounterAProblemYouCan)
                .font(.body)

            VStack(alignment: .leading, spacing: 8) {
                Link(.visitTheEveStructureTimerWebsite, destination: appWebsiteURL)
                Link(.contactSupportViaEmail, destination: supportEmailURL)
            }

            HStack {
                Spacer()
                Button(.close, action: closeAction)
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding()
        .fixedSize() // 👈 rend la vue compacte
    }
}
