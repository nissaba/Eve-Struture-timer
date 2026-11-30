//
//  UserFeedback.swift
//  Eve Struture timer
//

import SwiftUI

/// In-app transient confirmation for actions the user just completed.
/// Prefer this over system notifications for foreground confirmations (HIG).
@MainActor
final class UserFeedback: ObservableObject {
    struct Banner: Equatable, Identifiable {
        let id = UUID()
        let title: LocalizedStringResource
        let detail: String?
        let systemImage: String
    }

    @Published private(set) var banner: Banner?

    private var dismissTask: Task<Void, Never>?

    func showAddedToCalendar(systemName: String) {
        present(
            Banner(
                title: .addedToCalendar,
                detail: systemName,
                systemImage: "calendar.badge.checkmark"
            )
        )
    }

    func showRemovedFromCalendar(systemName: String) {
        present(
            Banner(
                title: .removedFromCalendar,
                detail: systemName,
                systemImage: "calendar.badge.minus"
            )
        )
    }

    func showInvitationResponse(_ title: LocalizedStringResource, eventTitle: String) {
        present(
            Banner(
                title: title,
                detail: eventTitle,
                systemImage: "envelope.open.fill"
            )
        )
    }

    private func present(_ banner: Banner) {
        dismissTask?.cancel()
        withAnimation(.spring(duration: 0.35)) {
            self.banner = banner
        }
        var announcement = String(localized: banner.title)
        if let detail = banner.detail, !detail.isEmpty {
            announcement += ". \(detail)"
        }
        AccessibilitySupport.announce(announcement)
        dismissTask = Task {
            try? await Task.sleep(for: .seconds(2.4))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.25)) {
                if self.banner?.id == banner.id {
                    self.banner = nil
                }
            }
        }
    }
}

/// Floating confirmation banner shown at the top of the main window.
struct FeedbackBannerOverlay: View {
    @ObservedObject var feedback: UserFeedback

    var body: some View {
        VStack {
            if let banner = feedback.banner {
                HStack(spacing: 10) {
                    Image(systemName: banner.systemImage)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.primary)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(banner.title)
                            .font(.headline)
                        if let detail = banner.detail {
                            Text(detail)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .frame(maxWidth: 320)
                .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 14))
                .padding(.top, 10)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isStaticText)
                .accessibilityLabel(Text(.accessibilityFeedbackBanner))
                .accessibilityValue(
                    Text(
                        banner.detail.map { "\(String(localized: banner.title)). \($0)" }
                            ?? String(localized: banner.title)
                    )
                )
                .transition(.move(edge: .top).combined(with: .opacity))
            }
            Spacer()
        }
        .allowsHitTesting(false)
    }
}
