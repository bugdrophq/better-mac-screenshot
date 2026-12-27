import CoreGraphics
import Foundation
import Testing

@testable import BetterMacScreenshot

struct InboxStoreTests {
    let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)

    func shot(region: Bool = false) throws -> Shot {
        let context = try #require(
            CGContext(
                data: nil, width: 900, height: 450, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
        )
        context.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 450, height: 450))
        let image = try #require(context.makeImage())
        var shot = Shot.live(image, region: region)
        let point = CGPoint(x: 677.25, y: 300)
        shot.pins = [Shot.Pin(position: point, note: "Move this label")]
        shot.marks = [.arrow, .draw, .box].map { Shot.Mark(tool: $0, points: [.zero, point]) }
        return shot
    }

    @Test("A fresh store sees both capture types, in date order, with editable pixel coordinates")
    func reopen() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let writer = InboxStore(directory: directory)
        let window = try shot()
        var region = try shot(region: true)
        region.capturedAt = window.capturedAt.addingTimeInterval(60)
        region.pins.append(.init(position: .zero, note: "   "))
        _ = try await writer.save(window, editing: false, reportID: nil)
        _ = try await writer.save(region, editing: false, reportID: nil)

        let reader = InboxStore(directory: directory)
        let list = try await reader.load()
        #expect(list.captures.map(\.id) == [region.id, window.id])
        #expect(list.captures.map(\.region) == [true, false])
        let preview = try await reader.open(region.id, thumbnail: true)
        #expect(preview.image?.width == 560)
        #expect(preview.crop == region.crop)
        let restored = try await reader.open(region.id)
        #expect(restored.image?.width == 900)
        #expect(restored.image?.height == 450)
        #expect(restored.desktopRegion)
        #expect(restored.pins == Array(region.pins.prefix(1)))
        #expect(restored.marks == region.marks)
        let reopenedWindow = try await reader.open(window.id)
        #expect(!reopenedWindow.desktopRegion)
        #expect(reopenedWindow.pins == window.pins)
    }

    @Test("Saving an edit preserves membership and deleting removes every reference")
    func reportLifecycle() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = InboxStore(directory: directory)
        let (_, first) = try await store.startReport("First", selection: [])
        let window = try shot()
        let region = try shot(region: true)
        _ = try await store.save(window, editing: false, reportID: first)
        _ = try await store.save(region, editing: false, reportID: nil)
        let (_, next) = try await store.startReport("Next", selection: [window.id, region.id])
        var edit = try await store.open(window.id)
        edit.pins[0].note = "Revised"
        let updated = try await store.save(edit, editing: true, reportID: next)
        #expect(updated.captures.count == 2)
        #expect(updated.reports.first { $0.id == first }?.members == [window.id])
        #expect(updated.reports.first { $0.id == next }?.members == [window.id, region.id])

        let fresh = InboxStore(directory: directory)
        let restored = try await fresh.open(window.id)
        #expect(restored.pins == edit.pins)
        let result = try await fresh.delete([window.id])
        #expect(result.captures.map(\.id) == [region.id])
        #expect(result.reports.allSatisfy { !$0.members.contains(window.id) })
        let afterDelete = try await InboxStore(directory: directory).load()
        #expect(afterDelete.captures.map(\.id) == [region.id])
        await #expect(throws: InboxError.self) { try await fresh.open(window.id) }
    }

    @Test("A failed write leaves the report and previous annotations untouched")
    func rollback() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = InboxStore(directory: directory)
        let (_, id) = try await store.startReport("Review", selection: [])
        let original = try shot()
        _ = try await store.save(original, editing: false, reportID: id)
        await #expect(throws: InboxError.self) {
            try await store.save(Shot(), editing: false, reportID: id)
        }
        var invalid = try await store.open(original.id)
        invalid.pins[0].position.x = .infinity
        await #expect(throws: EncodingError.self) {
            try await store.save(invalid, editing: true, reportID: id)
        }
        let snapshot = try await store.load()
        #expect(snapshot.reports.first?.members == [original.id])
        let reopened = try await store.open(original.id)
        #expect(reopened.pins == original.pins)
    }

    @MainActor
    @Test("Save failure keeps the current editor open for retry")
    func retry() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        try Data().write(to: directory)
        let model = InboxModel(store: InboxStore(directory: directory))
        let draft = try shot()
        model.edit(draft)
        await model.save()
        #expect(model.editing && model.problem != nil)
        #expect(model.draft.id == draft.id)
        #expect(model.draft.pins == draft.pins)
        try FileManager.default.removeItem(at: directory)
        model.problem = nil
        await model.save()
        #expect(!model.editing && model.problem == nil)
        #expect(model.snapshot.captures.map(\.id) == [draft.id])
        await model.open(draft.id)
        model.draft.pins.removeAll()
        model.discard()
        let saved = try await model.store.open(draft.id)
        #expect(saved.pins == draft.pins)
    }

    @MainActor
    @Test("Cross-day report order survives reopening and removal never deletes the original")
    func orderedReports() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = InboxModel(store: InboxStore(directory: directory))
        var shots = [try shot(), try shot(region: true), try shot()]
        for index in shots.indices {
            shots[index].capturedAt = Date(timeIntervalSince1970: Double(index) * 86400)
            model.edit(shots[index])
            await model.save()
        }
        let ids = shots.map(\.id)
        model.selection = Set(ids)
        await model.startReport("First")
        let original = try #require(model.filter)
        #expect(model.visible.map(\.id) == ids)
        model.browse(nil)
        model.selection = Set(ids)
        await model.startReport("Second")
        let second = try #require(model.filter)
        let order = [ids[1], ids[2], ids[0]]
        await model.revise(second, members: order)
        #expect(model.visible.map(\.id) == order)
        await #expect(throws: InboxError.self) {
            try await model.store.revise(second, title: "Stale", members: [])
        }
        let fresh = InboxModel(store: InboxStore(directory: directory))
        await fresh.load()
        fresh.browse(second.id)
        #expect(fresh.visible.map(\.id) == order)
        fresh.selection = [ids[1]]
        await fresh.deleteSelection()
        let current = try #require(fresh.filter)
        #expect(current.members == order)
        await fresh.revise(current, members: Array(order.dropFirst()))
        let snapshot = try await InboxStore(directory: directory).load()
        #expect(snapshot.reports.contains(original))
        #expect(snapshot.reports.first { $0.id == second.id }?.members == Array(order.dropFirst()))
        #expect(snapshot.captures.count == 3)
    }

    @MainActor
    @Test("Assembling a second report preserves collection and appends only new shots")
    func assembling() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = InboxModel(store: InboxStore(directory: directory))
        await model.startReport("Collecting")
        let active = try #require(model.activeID)
        let first = try shot()
        let second = try shot()
        for item in [first, second] {
            model.edit(item)
            await model.save()
        }
        model.browse(nil)
        model.selection = [second.id]
        await model.startReport("From Inbox")
        let report = try #require(model.filter)
        #expect(model.activeID == active)
        let members = report.appending([first.id, second.id], from: model.snapshot.captures)
        #expect(members == [second.id, first.id])
        await model.revise(report, members: members, title: "  Checkout  ")
        let third = try shot()
        model.edit(third)
        await model.save()
        #expect(model.active?.members == [first.id, second.id, third.id])
        let state = try await InboxStore(directory: directory).load()
        let other = try #require(state.reports.first { $0.id == report.id })
        #expect(other.members == members)
        #expect(other.title == "Checkout")
    }
}

extension InboxStoreTests {
    @Test("Only successfully saved new captures trigger after-save feedback")
    @MainActor
    func notifyAfterSave() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = InboxModel(store: InboxStore(directory: directory))
        var saved: [UUID] = []
        model.didSaveCapture = { item in
            #expect(!model.working && !model.editing)
            #expect(model.snapshot.captures.contains { $0.revision == item.revision })
            saved.append(item.id)
        }
        defer { model.didSaveCapture = nil }
        let first = try shot()
        model.edit(first)
        model.discard()
        #expect(saved.isEmpty)
        model.edit(Shot())
        await model.save()
        #expect(model.problem != nil && saved.isEmpty)
        model.problem = nil
        model.draft = first
        await model.save()
        #expect(saved == [first.id])
        await model.open(first.id)
        model.draft.pins[0].note = "Updated"
        await model.save()
        #expect(saved == [first.id])
        let second = try shot(region: true)
        model.edit(second)
        await model.save()
        #expect(saved == [first.id, second.id])
    }
}
