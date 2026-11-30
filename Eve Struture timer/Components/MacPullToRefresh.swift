//
//  MacPullToRefresh.swift
//  Eve Struture timer
//
//  SwiftUI `.refreshable` does not run from a pull gesture on macOS.
//  Trackpad: rubber-band overscroll. Mouse: click-drag down while scrolled to top
//  (mouse wheel does not overscroll on macOS).
//

import SwiftUI

/// Scroll view with macOS pull-to-refresh for trackpad rubber-band and mouse drag.
struct MacPullToRefresh<Content: View>: View {
    var threshold: CGFloat = 72
    let onRefresh: () async -> Void
    @ViewBuilder var content: () -> Content

    @State private var pullDistance: CGFloat = 0
    @State private var isRefreshing = false
    @State private var isAtTop = true
    @State private var isMouseDragging = false
    @State private var refreshGeneration = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var indicatorProgress: CGFloat {
        if isRefreshing { return 1 }
        return min(1, pullDistance / threshold)
    }

    private var showIndicator: Bool {
        isRefreshing || pullDistance > 8
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                refreshHeader
                content()
            }
        }
        .onScrollGeometryChange(for: AtTopAndPull.self) { geometry in
            let topInset = geometry.contentInsets.top
            let offsetY = geometry.contentOffset.y + topInset
            return AtTopAndPull(
                isAtTop: offsetY <= 1,
                pull: max(0, -offsetY)
            )
        } action: { _, value in
            isAtTop = value.isAtTop
            // Trackpad rubber-band drives pull; mouse drag owns pull while active.
            guard !isRefreshing, !isMouseDragging else { return }
            pullDistance = value.pull
        }
        .onScrollPhaseChange { oldPhase, newPhase in
            guard !isRefreshing, !isMouseDragging else { return }
            let released = oldPhase == .interacting && newPhase != .interacting
            if released, pullDistance >= threshold {
                beginRefresh()
            }
        }
        // Mouse: click-drag down at the top (wheel scrolling never rubber-bands on macOS).
        .simultaneousGesture(mousePullGesture)
        .accessibilityAction(named: Text(.refresh)) {
            beginRefresh()
        }
        .accessibilityHint(Text(.accessibilityPullToRefresh))
        .task(id: refreshGeneration) {
            guard refreshGeneration > 0 else { return }
            AccessibilitySupport.announce(localized: .accessibilityRefreshing)
            await onRefresh()
            withAnimation(reduceMotion ? nil : .snappy(duration: 0.3)) {
                isRefreshing = false
                pullDistance = 0
                isMouseDragging = false
            }
        }
    }

    private var mousePullGesture: some Gesture {
        DragGesture(minimumDistance: 6, coordinateSpace: .local)
            .onChanged { value in
                guard !isRefreshing else { return }
                let dy = value.translation.height
                // Only engage when already at top and pulling downward.
                guard isAtTop || isMouseDragging else { return }
                guard dy > 0 else { return }
                isMouseDragging = true
                pullDistance = min(threshold * 1.4, dy * 0.55)
            }
            .onEnded { _ in
                guard isMouseDragging else { return }
                let shouldRefresh = pullDistance >= threshold
                isMouseDragging = false
                if shouldRefresh {
                    beginRefresh()
                } else {
                    withAnimation(reduceMotion ? nil : .snappy(duration: 0.25)) {
                        pullDistance = 0
                    }
                }
            }
    }

    private var refreshHeader: some View {
        ZStack {
            if showIndicator {
                ProgressView()
                    .controlSize(.small)
                    .opacity(Double(indicatorProgress))
                    .scaleEffect(reduceMotion ? 1 : (0.85 + (0.15 * indicatorProgress)))
                    .accessibilityLabel(Text(isRefreshing ? .accessibilityRefreshing : .accessibilityPullToRefresh))
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: isRefreshing ? 44 : max(0, min(pullDistance, threshold)))
        .animation(reduceMotion ? nil : .snappy(duration: 0.25), value: isRefreshing)
        .accessibilityElement(children: .combine)
        .accessibilityHidden(!showIndicator)
    }

    private func beginRefresh() {
        guard !isRefreshing else { return }
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.25)) {
            isRefreshing = true
            pullDistance = threshold
        }
        refreshGeneration += 1
    }
}

private struct AtTopAndPull: Equatable {
    var isAtTop: Bool
    var pull: CGFloat
}
