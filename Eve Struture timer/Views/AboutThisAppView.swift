import SwiftUI
import AppKit

struct AboutThisAppView: View {
    var onClose: (() -> Void)? = nil

    private var copyrightYear: Int {
        Calendar.current.component(.year, from: Date())
    }

    var body: some View {
        ZStack {
            AppBackground()
            VStack(spacing: DSSpacing.xxl) {
                Image("AppIconLarge")
                    .resizable()
                    .frame(width: 80, height: 80)
                    .clipShape(RoundedRectangle(cornerRadius: DSSpacing.rowCorner, style: .continuous))
                    .shadow(radius: 4)
                    .accessibilityHidden(true)

                Text(.eveStructureTimer)
                    .font(.title.weight(.bold))
                    .multilineTextAlignment(.center)

                Text(Bundle.appVersionAndBuild())
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                Text(.trackWhenStructuresLeaveReinforcementAndKeepAReminderInYourCalendar)
                    .font(.body)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, DSSpacing.sm)

                Text(.copyrightFormat(copyrightYear))
                    .font(.footnote)
                    .foregroundStyle(.tertiary)

                HStack {
                    Spacer()
                    Button(.close) {
                        onClose?()
                    }
                    .keyboardShortcut(.cancelAction)
                }
            }
            .padding(DSSpacing.xxxl)
        }
        .frame(minWidth: 360, idealWidth: 400)
        .fixedSize(horizontal: false, vertical: true)
    }
}

#Preview {
    AboutThisAppView(onClose: {})
}
