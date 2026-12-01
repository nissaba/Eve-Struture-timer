//
//  ReinforcementUndoSupport.swift
//  Eve Struture timer
//

import Foundation
import SwiftData
import SwiftUI

/// Single-level undo for deleted reinforcement timers (Edit menu / ⌘Z when available).
@MainActor
final class ReinforcementUndoSupport: ObservableObject {
    @Published private(set) var canUndoDelete = false

    private var snapshot: EventDraft?
    private var deletedSystemName: String?

    func registerDeletedTimer(_ draft: EventDraft) {
        snapshot = draft
        deletedSystemName = draft.systemName
        canUndoDelete = true
    }

    /// Restores the last deleted timer. Returns the system name if undo succeeded.
    @discardableResult
    func undoDelete(using context: ModelContext) -> String? {
        guard let draft = snapshot else { return nil }
        let name = deletedSystemName ?? draft.systemName
        context.saveDraft(draft)
        snapshot = nil
        deletedSystemName = nil
        canUndoDelete = false
        return name
    }

    func clear() {
        snapshot = nil
        deletedSystemName = nil
        canUndoDelete = false
    }
}
