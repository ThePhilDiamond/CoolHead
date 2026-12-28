import Darwin
import Foundation

/// Checks for the size limit's measurements (see Overhead+Size.swift): an app's files, and a zip's contents once unpacked.
extension Fixture {
    static func overheadSizeSamples(_ now: Date) -> [(String, Card)] { [] }

    static func overheadSizeChecks(_ now: Date) -> [(String, Bool, String)] {
        var review: [(String, Bool, String)] = []
        let fm = FileManager.default
        let dir = NSTemporaryDirectory() + "coolhead-size-\(getpid())-\(UUID().uuidString.prefix(8))"
        defer { try? fm.removeItem(atPath: dir) }
        func file(_ path: String, _ bytes: Int) {
            try? fm.createDirectory(atPath: (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
            fm.createFile(atPath: path, contents: Data(repeating: 7, count: bytes))
        }

        // an app: its regular files only, a link to something outside it not followed; nothing there, or a file, is no size
        let app = dir + "/Test.app"
        file(app + "/Contents/MacOS/Cool Head", 300)
        file(app + "/Contents/Resources/a.icns", 1_200)
        file(dir + "/outside.bin", 1_000)
        try? fm.createSymbolicLink(atPath: app + "/Contents/Resources/outside", withDestinationPath: dir + "/outside.bin")
        // and an app with a folder it cannot read has no size, since a size missing a part would pass short
        let locked = dir + "/Locked.app"
        file(locked + "/Contents/MacOS/Cool Head", 300)
        file(locked + "/Contents/Hidden/big", 1)
        chmod(locked + "/Contents/Hidden", 0)
        let lockedSize = Overhead.Size.appBytes(locked)
        chmod(locked + "/Contents/Hidden", 0o755)
        // and a folder that is not the app measures nothing: empty, an empty program, or another program's name
        file(dir + "/Empty.app/Contents/Info.plist", 0)
        file(dir + "/Zero.app/Contents/MacOS/Cool Head", 0)
        file(dir + "/Other.app/Contents/MacOS/Other", 5_000)
        let notApps = ["/Empty.app", "/Zero.app", "/Other.app"].map { Overhead.Size.appBytes(dir + $0) }
        review.append(("overhead-size-app", Overhead.Size.appBytes(app) == 1_500 && Overhead.Size.appBytes(dir + "/Missing.app") == nil
                       && Overhead.Size.appBytes(dir + "/outside.bin") == nil && lockedSize == nil && notApps.allSatisfy { $0 == nil },
                       "two files and a link out: \(Overhead.Size.appBytes(app).map(String.init) ?? "none") bytes"))

        // a zip made by macOS's own zip: its unpacked bytes, whatever it compressed them to; one cut short, one with its
        // list of contents changed, something that is not a zip, and a zip64's markers are not read
        file(dir + "/ext/manifest.json", 2_500)
        file(dir + "/ext/src/worker.js", 40_000)
        let zip = Process()
        zip.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
        zip.arguments = ["-qrX", dir + "/ext.zip", "."]
        zip.currentDirectoryURL = URL(fileURLWithPath: dir + "/ext")
        var made = false
        if start(zip) {
            let deadline = Date().addingTimeInterval(10)
            while zip.isRunning && Date() < deadline { usleep(20_000) }
            made = !zip.isRunning && zip.terminationStatus == 0
            end(zip)
        }
        let data = fm.contents(atPath: dir + "/ext.zip") ?? Data()
        let read = Overhead.Size.zipContents(data)
        var bent = data
        if let at = data.range(of: Data([0x50, 0x4B, 0x01, 0x02]))?.lowerBound { bent[at + 24] ^= 0x01 }    // an entry's unpacked size
        // a zip64 end record; an entry marked zip64; a list of contents a byte longer than its entries; an entry's
        // marker damaged; and bytes after the end record, which a zip never has
        func patchBytes(_ marker: [UInt8], _ offset: Int, _ bytes: [UInt8]) -> Data {
            var d = data
            if let at = d.range(of: Data(marker))?.lowerBound { for (k, v) in bytes.enumerated() { d[at + offset + k] = v } }
            return d
        }
        let endRecord: [UInt8] = [0x50, 0x4B, 0x05, 0x06], entry: [UInt8] = [0x50, 0x4B, 0x01, 0x02]
        // manifest.json renamed everywhere it is named (its own header and the list of contents), same length
        var renamed = data
        while let r = renamed.range(of: Data("manifest.json".utf8)) { renamed.replaceSubrange(r, with: Data("manifesto.jsn".utf8)) }
        let listSize = data.range(of: Data(endRecord)).map { Int(data[$0.lowerBound + 12]) } ?? 0
        let others = [Overhead.Size.zipContents(data.dropLast(5)), Overhead.Size.zipContents(Data("not a zip at all, just text".utf8)),
                      Overhead.Size.zipContents(Data()),
                      Overhead.Size.zipContents(patchBytes(endRecord, 10, [0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF])),
                      Overhead.Size.zipContents(patchBytes(entry, 24, [0xFF, 0xFF, 0xFF, 0xFF])),
                      Overhead.Size.zipContents(patchBytes(endRecord, 12, [UInt8(truncatingIfNeeded: listSize + 1)])),
                      Overhead.Size.zipContents(patchBytes(entry, 0, [0x50, 0x4B, 0x09])),
                      Overhead.Size.zipContents(data + Data([1, 2, 3])),
                      // an empty zip, just its end record; and one whose manifest.json is renamed, so it holds no extension
                      Overhead.Size.zipContents(Data([0x50, 0x4B, 0x05, 0x06] + [UInt8](repeating: 0, count: 18))),
                      Overhead.Size.zipContents(renamed)]
        review.append(("overhead-size-zip", made && read?.bytes == 42_500 && read?.entries == 3 && data.count < 42_500 && others.allSatisfy { $0 == nil }
                       && Overhead.Size.zipContents(bent).map { $0.bytes != 42_500 } ?? true,
                       "\(data.count) bytes zipped, \(read.map { "\($0.entries) entries, \($0.bytes) bytes unpacked" } ?? "not read")"))

        // the limit: under it is within, at it is over; each figure is said
        let under = Overhead.Size.Report(app: 49_000_000, extensionInstalled: 999_999, extensionDownload: 300_000)
        let at = Overhead.Size.Report(app: 49_000_000, extensionInstalled: 1_000_000, extensionDownload: 300_000)
        review.append(("overhead-size-limit", under.within && !at.within
                       && at.lines.suffix(2) == ["Together: 50 MB installed, 50,000,000 bytes (limit 50,000,000)", "Past the size limit."]
                       && under.lines == ["The app: 49 MB installed", "Cool Head for Chrome: 1.0 MB installed (300 KB to download)",
                                          "Together: 50 MB installed, 49,999,999 bytes (limit 50,000,000)", "Within the size limit."],
                       under.lines.joined(separator: " | ")))
        return review
    }
}
