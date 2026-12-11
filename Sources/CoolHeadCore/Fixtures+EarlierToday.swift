import Foundation

/// Checks for the "Earlier today" section's words and its Pro gate (EarlierToday): times, sizes, each kind of line as the
/// approved design words it, the empty and unreadable states, the cap, and who sees what, both for the line a copy that is not
/// Pro could see and for a Pro copy. Each mechanism has its own check, so taking one out on purpose fails that check.
extension Fixture {
    static func earlierTodaySamples(_ now: Date) -> [(String, Card)] { [] }

    /// A local time in December 2026 (the checks read the clock in the Mac's own time zone, as the section does).
    private static func local(_ d: Int, _ h: Int, _ m: Int) -> Date {
        Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: d, hour: h, minute: m))!
    }

    private static func proEdition(_ pro: Bool?) -> Edition {
        let f = Edition.free
        guard let pro else { return Edition(repository: f.repository, newIssue: f.newIssue, terms: f.terms, notes: f.notes, updates: f.updates) }
        return Edition(repository: f.repository, newIssue: f.newIssue, terms: f.terms, notes: f.notes, updates: f.updates, pro: pro)
    }

    static func earlierTodayChecks(_ now: Date) -> [(String, Bool, String)] {
        var review: [(String, Bool, String)] = []
        let n = local(10, 18, 0)

        // times: twelve-hour, no leading zero, lowercase, no space
        review.append(("earlier-today-clock", EarlierToday.clock(local(10, 14, 33)) == "2:33pm" && EarlierToday.clock(local(10, 9, 7)) == "9:07am",
                       "2:33pm and 9:07am: no leading zero, lowercase, no space"))
        review.append(("earlier-today-clock-twelve", EarlierToday.clock(local(10, 0, 5)) == "12:05am" && EarlierToday.clock(local(10, 12, 0)) == "12:00pm",
                       "just after midnight is 12:05am and noon is 12:00pm, never 0:05am"))

        // the day first when it is not today; both days when a span crosses midnight
        review.append(("earlier-today-span-today", EarlierToday.span(local(10, 14, 33), local(10, 14, 35), now: n, about: false) == "from 2:33pm to 2:35pm",
                       "today's span has no day word"))
        review.append(("earlier-today-span-about", EarlierToday.span(local(10, 13, 5), local(10, 14, 10), now: n, about: true) == "from about 1:05pm to 2:10pm",
                       "Cool Head's own readings are to about five minutes, so \"about\" follows \"from\""))
        review.append(("earlier-today-span-yesterday", EarlierToday.span(local(9, 23, 3), local(9, 23, 27), now: n, about: false) == "yesterday from 11:03pm to 11:27pm"
                       && EarlierToday.span(local(8, 23, 3), local(8, 23, 27), now: n, about: false) == "Dec 8 from 11:03pm to 11:27pm",
                       "a span on another day says the day first: yesterday, or the date"))
        review.append(("earlier-today-span-across", EarlierToday.span(local(9, 18, 42), local(10, 11, 3), now: n, about: false) == "from 6:42pm yesterday to 11:03am today",
                       "a span across midnight names both days after each time"))
        review.append(("earlier-today-at", EarlierToday.at(local(10, 16, 51), now: n) == "at 4:51pm" && EarlierToday.at(local(9, 16, 51), now: n) == "yesterday at 4:51pm",
                       "a single time: \"at 4:51pm\", or \"yesterday at 4:51pm\""))

        // sizes: decimal, as macOS writes them
        review.append(("earlier-today-size", EarlierToday.size(8_589_940_000) == "8.6 GB" && EarlierToday.size(3_100_000_000) == "3.1 GB"
                       && EarlierToday.size(272_000_000) == "272 MB" && EarlierToday.size(12_400_000_000) == "12 GB",
                       "8.6 GB, 3.1 GB, 12 GB, and under a gigabyte in MB (272 MB, not 0.3 GB)"))

        // each kind of line, as the approved design words it
        let own = EarlierBursts.Burst(kind: .cpu, source: .coolHeadRecord, program: "nehelper", start: local(10, 13, 5), end: local(10, 14, 10), cores: 0.91)
        let ownRow = EarlierToday.row(own, now: n)
        review.append(("earlier-today-line-own", ownRow.program == "nehelper" && ownRow.words == "used up to 91% of one core, from about 1:05pm to 2:10pm."
                       && ownRow.source == "Cool Head's own readings. macOS wrote no CPU report of it.",
                       "Cool Head's own readings: the highest reading, to about five minutes, and where it came from"))
        review.append(("earlier-today-line-own-blind", EarlierToday.row(own, now: n, readable: false).source == "Cool Head's own readings.",
                       "when macOS's reports could not be read, \"macOS wrote no CPU report of it\" is not said: nobody looked"))
        let cpu = EarlierBursts.Burst(kind: .cpu, source: .macOSReport, program: "duetexpertd", start: local(10, 14, 33), end: local(10, 14, 35), cores: 0.96)
        let cpuRow = EarlierToday.row(cpu, now: n)
        review.append(("earlier-today-line-cpu", cpuRow.words == "used 96% of one core, from 2:33pm to 2:35pm." && cpuRow.source == "macOS recorded it.",
                       "a macOS CPU report: the average, the span, and \"macOS recorded it\""))
        let disk = EarlierBursts.Burst(kind: .diskWrites, source: .macOSReport, program: "mediaanalysisd", start: local(9, 18, 42), end: local(10, 11, 3),
                                       bytes: 8_589_940_000, onBehalfOf: "spotlightknowledged.updater")
        review.append(("earlier-today-line-disk", EarlierToday.row(disk, now: n).words == "wrote 8.6 GB to the disk, from 6:42pm yesterday to 11:03am today, on behalf of spotlightknowledged.updater.",
                       "a disk-writes report: the size, both days, and macOS's own \"on behalf of\""))
        var quiet = disk; quiet.onBehalfOf = nil
        review.append(("earlier-today-line-disk-alone", EarlierToday.row(quiet, now: n).words == "wrote 8.6 GB to the disk, from 6:42pm yesterday to 11:03am today.",
                       "no \"on behalf of\" when the report names none"))
        let memory = EarlierBursts.Burst(kind: .memoryReport, source: .macOSReport, program: "Example Editor Helper (Renderer)", start: local(10, 16, 51), end: local(10, 16, 51),
                                         bytes: 3_100_000_000, ended: [.init(name: "gamepolicyd", reason: "per-process-limit")])
        review.append(("earlier-today-line-memory", EarlierToday.row(memory, now: n).words == "was the largest program when macOS wrote a memory report at 4:51pm, at 3.1 GB. macOS ended gamepolicyd (per-process-limit).",
                       "a memory report says the largest program and what macOS ended, with macOS's own word for why, and never that the Mac ran out of memory"))
        var none = memory; none.ended = []
        review.append(("earlier-today-line-memory-none-ended", EarlierToday.row(none, now: n).words == "was the largest program when macOS wrote a memory report at 4:51pm, at 3.1 GB.",
                       "nothing about ending a program when the report ended none"))
        review.append(("earlier-today-ended-list", EarlierToday.ended([.init(name: "a", reason: "r"), .init(name: "b", reason: "r"), .init(name: "c", reason: "r")]) == "macOS ended a, b, and c (r)."
                       && EarlierToday.ended([.init(name: "a", reason: "r"), .init(name: "b", reason: "s")]) == "macOS ended a (r) and b (s).",
                       "several ended: an Oxford comma; one reason when they share it, each its own when they do not"))

        // the page: partial history said once, the empty and unreadable states, the cap
        let some = EarlierBursts.List(bursts: [cpu, own], unreadable: [], skipped: 0)
        let page = EarlierToday.page(some, now: n)
        review.append(("earlier-today-page-footer", page.rows.count == 2 && page.empty == nil && page.more == nil
                       && page.footer == "macOS writes a report only when a program passes its own limits, and Cool Head records only while it is running, so this list may be missing some.",
                       "a list says once that it may be missing some, and why"))
        let empty = EarlierToday.page(EarlierBursts.List(bursts: [], unreadable: [], skipped: 0), now: n)
        review.append(("earlier-today-page-empty", empty.rows.isEmpty && empty.empty == "Nothing recorded so far today." && empty.footer.hasSuffix("so a busy program can be missing."),
                       "nothing recorded says so, and never \"nothing was busy\""))
        let blind = EarlierToday.page(EarlierBursts.List(bursts: [own], unreadable: ["/Library/Logs/DiagnosticReports"], skipped: 0), now: n)
        review.append(("earlier-today-page-unreadable", blind.footer == "Cool Head cannot read macOS's reports on this account, so this is only what Cool Head recorded itself."
                       && blind.rows.first?.source == "Cool Head's own readings.",
                       "a folder that cannot be read is said, and the own-readings line stops claiming macOS wrote nothing"))
        let skippedList = EarlierToday.page(EarlierBursts.List(bursts: [own], unreadable: [], skipped: 3), now: n)
        review.append(("earlier-today-own-skipped", skippedList.rows.first?.source == "Cool Head's own readings.",
                       "when macOS reports were skipped, the own-readings line does not claim macOS wrote no CPU report"))
        let huge = EarlierBursts.Burst(kind: .cpu, source: .macOSReport, program: "Huge", start: local(10, 9, 0), end: local(10, 9, 5), cores: .infinity)
        review.append(("earlier-today-huge-percent", !EarlierToday.row(huge, now: n).words.contains("%") && EarlierToday.size(999_999_999) != "1000 MB",
                       "an impossible CPU figure is left out rather than crashing, and a size just under 1 GB never prints 1000 MB"))
        let many = EarlierBursts.List(bursts: (0..<9).map { i in
            EarlierBursts.Burst(kind: .cpu, source: .macOSReport, program: "p\(i)", start: local(10, 9, i), end: local(10, 9, i + 1), cores: 0.9)
        }, unreadable: [], skipped: 0)
        let capped = EarlierToday.page(many, now: n)
        review.append(("earlier-today-page-cap", capped.rows.count == EarlierToday.shown && capped.rows.first?.program == "p0"
                       && capped.more == "Showing the newest \(EarlierToday.shown) of 9." && page.more == nil,
                       "only the newest few are listed, and the count says how many there are"))

        // who sees what: both states of the free line, and Pro either way
        let free = EarlierToday.freeLine
        review.append(("earlier-today-gate-not-pro", EarlierToday.section(pro: false, list: some, now: n, showFreeLine: false) == .hidden
                       && EarlierToday.section(pro: false, list: some, now: n, showFreeLine: true) == .freeLine(free),
                       "a copy that is not Pro sees nothing, or the one line when that is switched on, and never the list even when handed one"))
        review.append(("earlier-today-gate-default", EarlierToday.section(pro: false, list: nil, now: n) == (EarlierToday.showsFreeLine ? .freeLine(free) : .hidden),
                       "the line's switch is the one constant, EarlierToday.showsFreeLine"))
        review.append(("earlier-today-gate-pro", EarlierToday.section(pro: true, list: some, now: n, showFreeLine: false) == .page(page)
                       && EarlierToday.section(pro: true, list: some, now: n, showFreeLine: true) == .page(page)
                       && EarlierToday.section(pro: true, list: nil, now: n) == .reading,
                       "a Pro copy sees the list, or that it is being read, whatever the line's switch says"))
        review.append(("earlier-today-edition-pro", !Edition.free.pro && !proEdition(nil).pro && !proEdition(false).pro && proEdition(true).pro,
                       "the build this repository makes is not Pro, an edition is not Pro unless it says so, and the Pro build can say so"))

        // nothing in any line gives a cause or says the Mac ran out of memory
        let sample = EarlierToday.sample(now: n)
        let said = EarlierToday.page(sample, now: n).rows.map { $0.program + " " + $0.words + " " + $0.source }.joined(separator: " ").lowercased()
        review.append(("earlier-today-says-only-sources", sample.bursts.count == 4 && !said.contains("ran out") && !said.contains("caused") && !said.contains("normal")
                       && !said.contains("safe") && !said.contains("malware") && !said.contains("!"),
                       "the sample's four lines name no cause, never say the Mac ran out of memory, and have no exclamation mark"))
        return review
    }
}
