import Darwin
import Foundation

extension ReportReview {
    var markdown: String {
        let title = version.report.title.split(whereSeparator: \.isNewline).joined(separator: " ")
        var sections = ["# " + Self.literal(title)]
        for page in pages {
            let label = "Screenshot \(page.number)"
            sections.append("## " + label)
            sections.append("![\(label)](images/\(page.filename))")
            if !page.notes.isEmpty {
                let lines = page.notes.enumerated().map { index, note in
                    let parts = note.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
                    let indent = String(repeating: " ", count: String(index + 1).count + 2)
                    let body = parts.map { Self.literal(String($0)) }.joined(separator: "  \n" + indent)
                    return "\(index + 1). " + body
                }
                sections.append(lines.joined(separator: "\n"))
            }
        }
        return sections.joined(separator: "\n\n") + "\n"
    }

    private static func literal(_ text: String) -> String {
        // A comment is plain text, even if someone pastes Markdown or HTML into it.
        let punctuation = CharacterSet(charactersIn: "\\`*_{}[]()<>#+-!|~&$=:@")
        let indent = text.prefix(while: { $0 == " " || $0 == "\t" })
        var result = indent.map { $0 == " " ? "&#32;" : "&#9;" }.joined()
        let line = text.dropFirst(indent.count)
        let digits = line.prefix(while: { $0.isNumber })
        let ordered = !digits.isEmpty && line.dropFirst(digits.count).first == "."
        for (index, scalar) in line.unicodeScalars.enumerated() {
            if punctuation.contains(scalar) || (ordered && index == digits.unicodeScalars.count) {
                result.append("\\")
            }
            result.unicodeScalars.append(scalar)
        }
        return result
    }

    var folderName: String {
        let blocked = CharacterSet.controlCharacters.union(CharacterSet(charactersIn: "/:"))
        let name = version.report.title.components(separatedBy: blocked).joined(separator: " ")
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ".")))
        var result = ""
        for character in trimmed {
            if result.utf8.count + character.utf8.count > 150 { break }
            result.append(character)
        }
        // An extension such as .app or .pages can make Finder treat a directory as a package.
        if result.contains(".") { return result + " Report" }
        return result.isEmpty ? "Report" : result
    }
}

extension ReviewedPage {
    var filename: String { String(format: "%03d.png", number) }
}

extension InboxStore {
    /// Stage on the destination volume. A single exclusive rename publishes the reviewed set.
    func export(
        _ review: ReportReview, into parent: URL,
        write: @Sendable (Data, URL) throws -> Void = { data, url in
            try data.write(to: url, options: .withoutOverwriting)
        }
    ) throws -> URL {
        try Task.checkCancellation()
        try review.version.validate(load())
        let files = FileManager.default
        let stage = parent.appending(path: ".report-\(UUID().uuidString)", directoryHint: .isDirectory)
        try files.createDirectory(at: stage, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        do {
            let images = stage.appending(path: "images", directoryHint: .isDirectory)
            try files.createDirectory(at: images, withIntermediateDirectories: false)
            for page in review.pages {
                try Task.checkCancellation()
                try write(page.png, images.appending(path: page.filename))
            }
            try Task.checkCancellation()
            try write(Data(review.markdown.utf8), stage.appending(path: "report.md"))
            let lock = try LibraryLock(directory)
            defer { lock.release() }
            try review.version.validate(load())
            return try publish(stage, in: parent, named: review.folderName)
        } catch {
            do {
                try files.removeItem(at: stage)
            } catch {
                throw ReportCleanupError(directory: stage.lastPathComponent)
            }
            throw error
        }
    }

    private func publish(_ stage: URL, in parent: URL, named name: String) throws -> URL {
        var suffix = 1
        while true {
            try Task.checkCancellation()
            let unique = suffix == 1 ? name : "\(name) \(suffix)"
            let target = parent.appending(path: unique, directoryHint: .isDirectory)
            let code = stage.withUnsafeFileSystemRepresentation { from in
                target.withUnsafeFileSystemRepresentation { destination in
                    renamex_np(from, destination, UInt32(RENAME_EXCL)) == 0 ? 0 : errno
                }
            }
            if code == 0 { return target }
            guard code == EEXIST else { throw POSIXError(POSIXErrorCode(rawValue: code) ?? .EIO) }
            suffix += 1
        }
    }
}

private struct ReportCleanupError: LocalizedError {
    let directory: String

    var errorDescription: String? {
        "The export failed. A partial copy remains in the hidden folder \(directory) at the chosen location."
    }
}
