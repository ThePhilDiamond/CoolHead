import Foundation

extension Fixture {
    static func jobOutputSamples(_ now: Date) -> [(String, Card)] { [] }

    /// A file a job holds open is a sign of life only when something was written to it after the job started (see
    /// Evidence.newestOutput). The case: a shell loop that read from /dev/zero spun at about half a core for six
    /// minutes with its one output file empty, and Cool Head called it "working. This is normal."
    static func jobOutputChecks(_ now: Date) -> [(String, Bool, String)] {
        var review: [(String, Bool, String)] = []
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("coolhead-test-job-output-\(getpid())")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let start = now.addingTimeInterval(-3600)
        // a file of this size, last changed this long after the job started
        func file(_ name: String, bytes: Int, changed after: TimeInterval) -> String {
            let path = dir.appendingPathComponent(name).path
            FileManager.default.createFile(atPath: path, contents: Data(count: bytes))
            try? FileManager.default.setAttributes([.modificationDate: start.addingTimeInterval(after)], ofItemAtPath: path)
            return path
        }
        let empty = file("empty.out", bytes: 0, changed: 0)
        let emptyLater = file("empty-later.out", bytes: 0, changed: 600)
        let atStart = file("full-at-start.out", bytes: 100, changed: 0)
        let grown = file("grown.out", bytes: 100, changed: 600)
        let seen = { (files: [String]) in Evidence.newestOutput(among: files, since: start).map { Fmt.time($0.0) } ?? "none" }

        review.append(("job-output-empty-file", Evidence.newestOutput(among: [empty], since: start) == nil, "an empty file, changed at the start: " + seen([empty])))
        review.append(("job-output-empty-file-later", Evidence.newestOutput(among: [emptyLater], since: start) == nil, "an empty file is not output at any time: " + seen([emptyLater])))
        review.append(("job-output-written-at-start", Evidence.newestOutput(among: [atStart], since: start) == nil, "a file last changed when the job started: " + seen([atStart])))
        review.append(("job-output-grown", Evidence.newestOutput(among: [empty, atStart, grown, emptyLater], since: start)?.1 == grown, "a file with content, changed 10 minutes in, is output: " + seen([empty, atStart, grown, emptyLater])))
        review.append(("job-output-within-slack", Evidence.newestOutput(among: [file("slack.out", bytes: 10, changed: Evidence.outputSlack - 1)], since: start) == nil, "a change within \(Int(Evidence.outputSlack)) seconds of the start is the start"))
        review.append(("job-output-past-slack", Evidence.newestOutput(among: [file("past.out", bytes: 10, changed: Evidence.outputSlack + 0.5)], since: start) != nil, "a change just over \(Int(Evidence.outputSlack)) seconds after the start is output"))
        // its last line survives the start filter: a program that said it was waiting in its first seconds
        let early = dir.appendingPathComponent("early.log").path
        FileManager.default.createFile(atPath: early, contents: Data("waiting for a job\n".utf8))
        try? FileManager.default.setAttributes([.modificationDate: start], ofItemAtPath: early)
        review.append(("job-output-early-line-kept", Evidence.newestOutput(among: [early], since: start) == nil && Evidence.newestOutput(among: [early], since: nil).flatMap { Evidence.lastLineOf($0.1) } == "waiting for a job", "output none, last line kept"))
        review.append(("job-output-no-start", Evidence.newestOutput(among: [atStart], since: nil)?.1 == atStart, "with no start time known, a file with content counts"))

        // the real case, as the watcher reads it: steady half a core, started 6 minutes ago, nothing written
        let began = now.addingTimeInterval(-6 * 60)
        func shell(output: Date?, ago: TimeInterval = 6 * 60) -> Card {
            let e = Evidence.sample(name: "zsh", path: "/bin/zsh", args: ["zsh", "-c", "until grep -q done $O; do read -t 3 </dev/zero; done"],
                                    cwd: "/Users/x/Mac.apk", start: now.addingTimeInterval(-ago), cores: 0.53, lastOutput: output)
            return Card.make(e, now: now, busySince: now.addingTimeInterval(-ago))
        }
        let stuck = shell(output: nil)
        review.append(("job-output-none-not-working", stuck.state != .working && !stuck.headline.contains("This is normal"), "[\(stuck.state.rawValue)] \(stuck.headline)"))
        let longer = shell(output: nil, ago: 25 * 60)
        review.append(("job-output-none-after-25-minutes", longer.state == .unknown, "[\(longer.state.rawValue)] \(longer.headline)"))
        // and a program that does write is still working, saying only what Cool Head can see
        let writing = shell(output: now.addingTimeInterval(-30))
        let says = writing.explanation
        review.append(("job-output-written-working", writing.state == .working && says.contains("writing its results") && !says.contains("does not report"), "[\(writing.state.rawValue)] \(writing.headline) \(says)"))
        return review
    }
}
