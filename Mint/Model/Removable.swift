//
//  Removable.swift
//  Mint
//
//  Created by Andy Joe on 12/26/26.
//

import Foundation
import SwiftData

/// Something Undo can bring back once it's deleted. SwiftData can undo a change that's been saved,
/// but not a deletion, and Mint saves right away. So here, adding and deleting are changes too: they
/// turn `isRemoved` off and on. What's removed stays out of sight until the next time Mint opens,
/// when it's deleted for good.
protocol Removable: PersistentModel {
    var isRemoved: Bool { get set }
}

extension Removable {
    /// For views and links that may outlast what they show.
    var isGone: Bool { modelContext == nil || isDeleted || isRemoved }
}

// Every fetch needs one of these.
extension Entry: Removable {
    static let notRemoved = #Predicate<Entry> { !$0.isRemoved }
}

extension RecurringSeries: Removable {
    static let notRemoved = #Predicate<RecurringSeries> { !$0.isRemoved }
}

extension BalanceAdjustment: Removable {
    static let notRemoved = #Predicate<BalanceAdjustment> { !$0.isRemoved }
}

extension ModelContext {
    /// Adds `models` so that Undo removes them and Redo puts them back. `connect` gives each one its
    /// relationships, which have to wait until it's inserted.
    func add<Model: Removable>(_ models: [Model], connect: (Model) -> Void = { _ in }) {
        // Undo records changes when they're processed. Do that for the ones so far, then keep the
        // insertion itself out of it.
        processPendingChanges()
        undoManager?.disableUndoRegistration()
        for model in models {
            model.isRemoved = true
            insert(model)
            connect(model)
        }
        processPendingChanges()
        undoManager?.enableUndoRegistration()
        models.forEach { $0.isRemoved = false }
    }

    func add(_ model: some Removable) {
        add([model])
    }

    /// Deletes `model` so that Undo can bring it back.
    func remove(_ model: some Removable) {
        model.isRemoved = true
    }

    /// Deletes for good everything that was removed. For when Mint opens, before there's anything
    /// to undo.
    func deleteRemoved() {
        do {
            try fetch(FetchDescriptor<Entry>(predicate: #Predicate { $0.isRemoved })).forEach(delete)
            try fetch(FetchDescriptor<RecurringSeries>(predicate: #Predicate { $0.isRemoved })).forEach(delete)
            try fetch(FetchDescriptor<BalanceAdjustment>(predicate: #Predicate { $0.isRemoved })).forEach(delete)
        } catch {
            // They stay out of sight, and get another chance next time.
            return
        }
        saveNow()
    }
}
