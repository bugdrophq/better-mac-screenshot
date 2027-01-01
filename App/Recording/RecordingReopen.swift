#if DEBUG
    import Foundation

    extension RecordingDemo {
        var busy: Bool { saving || edited || (running && phase != .finished) }
        var latest: UUID? { defaults.string(forKey: "latestRecording").flatMap(UUID.init(uuidString:)) }

        var edited: Bool {
            phase == .finished && (project?.edits.marks ?? []) != ink.marks
        }

        func resetInk() {
            ink.reset(project?.edits.marks ?? [])
            ink.tool = .select
        }

        func reopen() {
            guard let latest, mode == nil, !saving else { return }
            let store = RecordingStore(root: directory)
            saving = true
            failure = nil
            Task {
                defer { saving = false }
                do {
                    project = try await Task.detached { try store.open(latest) }.value
                    mode = .recording
                    review()
                } catch {
                    failure = "Couldn’t verify the saved project."
                }
            }
        }

        func save() {
            guard let prior = project, edited, !saving else { return }
            let store = RecordingStore(root: directory)
            var edits = prior.edits
            edits.marks = ink.marks
            let pending = edits
            saving = true
            failure = nil
            Task {
                defer { saving = false }
                do {
                    project = try await Task.detached { try store.save(pending, to: prior) }.value
                } catch {
                    failure = "Save failed. Revert or retry."
                }
            }
        }
    }
#endif
