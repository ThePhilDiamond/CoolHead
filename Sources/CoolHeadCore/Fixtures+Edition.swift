import Foundation

/// Checks for the edition a build starts as (see Edition.swift): the free build keeps the addresses and the update key
/// Cool Head has always used, and the report links follow whichever edition the app started as.
extension Fixture {
    static func editionChecks(_ now: Date) -> [(String, Bool, String)] {
        let free = Edition.free
        let repo = "https://github.com/ThePhilDiamond/CoolHead"
        // every installed copy looks for updates here and checks them against this key, so a change to either is a
        // decision, never a slip
        let expected: [(String, Bool)] = [
            // nothing before this check starts another edition, so this guards against one left over, not the launcher
            ("current", Edition.current == free),
            ("repository", free.repository.absoluteString == repo),
            ("newIssue", free.newIssue.absoluteString == repo + "/issues/new"),
            ("terms", free.terms.absoluteString == repo + "/blob/main/TERMS.md"),
            ("notes", free.notes.absoluteString == repo + "/blob/main/CHANGELOG.md"),
            ("latest", free.updates.latest.absoluteString == "https://api.github.com/repos/ThePhilDiamond/CoolHead/releases/latest"),
            ("publicKey", free.updates.publicKey == "SGry6+624YcbH/CXiGNnZZv/iGwlkWfqjqCxg3JbNI8="),
            ("repositoryName", free.repositoryName == "github.com/ThePhilDiamond/CoolHead"),
        ]
        let changed = expected.filter { !$0.1 }.map(\.0)
        let unchanged = changed.isEmpty

        // another edition's report links go to its own form, with the same fields filled in; then free again
        let other = Edition(repository: free.repository, newIssue: URL(string: "https://example.invalid/reports/new")!,
                            terms: free.terms, notes: free.notes, updates: free.updates)
        Edition.start(as: other)
        let problem = ProblemReport.issueURL(title: "Problem: x", words: "w", report: "r")
        let found = CaseReport.issueURL(title: "t", report: "r")
        Edition.start(as: free)
        let back = ProblemReport.issueURL(title: "Problem: x", words: "w", report: "r")
        func hostAndPath(_ u: URL?) -> String { u.map { ($0.host ?? "") + $0.path } ?? "none" }
        func has(_ u: URL?, _ part: String) -> Bool { u?.absoluteString.contains(part) == true }
        let follow = hostAndPath(problem) == "example.invalid/reports/new" && has(problem, "template=problem.yml") && has(problem, "words=w")
            && hostAndPath(found) == "example.invalid/reports/new" && has(found, "template=case.yml")
            && hostAndPath(back) == "github.com/ThePhilDiamond/CoolHead/issues/new" && Edition.current == free

        return [
            ("edition-free-unchanged", unchanged, "changed: \(changed.isEmpty ? "none" : changed.joined(separator: ", ")); about shows \(free.repositoryName); updates from \(free.updates.latest.host ?? "none")"),
            ("edition-reports-follow", follow, "problem \(hostAndPath(problem)), case \(hostAndPath(found)), then free \(hostAndPath(back))"),
        ]
    }

    /// No sample cards of its own for `coolhead wording`.
    static func editionSamples(_ now: Date) -> [(String, Card)] { [] }
}
