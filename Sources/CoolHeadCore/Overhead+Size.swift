import Foundation

/// The size limit (Overhead.sizeBytes): the app and Cool Head for Chrome together, each as it sits on the Mac once
/// installed: every file in the app, and the extension's files as Chrome unpacks them from its store zip. Installed is
/// what someone gives up in storage, and it is larger than either download. `coolhead size` measures a built app and a
/// packaged extension against it; CI runs it on every pull request.
extension Overhead {
    public enum Size {
        /// Every regular file in the app, in bytes, as Finder counts them. A link is not followed, so nothing outside the
        /// app is counted. Nil when the app is not there or any part of it cannot be read (a path that is missing, or is a
        /// file, is an error to the walk too), or it has no program of its own (Contents/MacOS/Cool Head, not empty): a size
        /// missing a part, or of a folder that is not the app, would be short, and a short size would pass.
        public static func appBytes(_ path: String) -> UInt64? {
            var failed = false, program = false
            let keys: [URLResourceKey] = [.isRegularFileKey, .fileSizeKey]
            guard let walk = FileManager.default.enumerator(at: URL(fileURLWithPath: path), includingPropertiesForKeys: keys, options: [],
                                                            errorHandler: { _, _ in failed = true; return false }) else { return nil }
            var total: UInt64 = 0
            for case let url as URL in walk {
                guard let v = try? url.resourceValues(forKeys: Set(keys)) else { return nil }
                if v.isRegularFile == true {
                    guard let size = v.fileSize else { return nil }
                    total += UInt64(size)
                    if size > 0, url.path.hasSuffix("/Contents/MacOS/Cool Head") { program = true }
                }
            }
            return failed || !program ? nil : total
        }

        /// What a zip holds once unpacked: its entries and their bytes, read from the zip's own list of contents (its
        /// central directory). Nil when it is not a zip, is cut short, says one thing in its list and another in its end
        /// record, is a zip64 (over 4 GB or 65,535 entries, which a browser extension never is), or holds no extension: no
        /// manifest.json at its top.
        public static func zipContents(_ data: Data) -> (entries: Int, bytes: UInt64)? {
            let b = [UInt8](data)
            func readUInt16(_ i: Int) -> Int? { i >= 0 && i + 2 <= b.count ? Int(b[i]) | Int(b[i + 1]) << 8 : nil }
            func readUInt32(_ i: Int) -> UInt64? {
                guard i >= 0, i + 4 <= b.count else { return nil }
                return UInt64(b[i]) | UInt64(b[i + 1]) << 8 | UInt64(b[i + 2]) << 16 | UInt64(b[i + 3]) << 24
            }
            // the end record: 22 bytes and a comment of up to 65,535 bytes, so it starts within the last 65,557
            guard b.count >= 22 else { return nil }
            var end: Int?
            var i = b.count - 22
            while i >= max(0, b.count - 65_557) {
                if readUInt32(i) == 0x0605_4B50, let comment = readUInt16(i + 20), i + 22 + comment == b.count { end = i; break }
                i -= 1
            }
            // a zip64 marks its end record's figures 0xFFFF and 0xFFFFFFFF, which point outside the file, so its list
            // cannot be read
            guard let e = end, let entries = readUInt16(e + 10), let listSize = readUInt32(e + 12), let listStart = readUInt32(e + 16) else { return nil }
            var at = Int(listStart), total: UInt64 = 0, manifest = false
            let manifestName = Array("manifest.json".utf8)
            for _ in 0..<entries {
                guard readUInt32(at) == 0x0201_4B50, let size = readUInt32(at + 24), size != 0xFFFF_FFFF,
                      let name = readUInt16(at + 28), let extra = readUInt16(at + 30), let comment = readUInt16(at + 32) else { return nil }
                total += size
                if at + 46 + name <= b.count, b[(at + 46)..<(at + 46 + name)].elementsEqual(manifestName) { manifest = true }
                at += 46 + name + extra + comment
            }
            return at == Int(listStart) + Int(listSize) && manifest ? (entries, total) : nil
        }

        /// The app's and the extension's sizes beside the limit.
        public struct Report {
            public let app: UInt64
            public let extensionInstalled: UInt64
            public let extensionDownload: UInt64

            public init(app: UInt64, extensionInstalled: UInt64, extensionDownload: UInt64) {
                self.app = app; self.extensionInstalled = extensionInstalled; self.extensionDownload = extensionDownload
            }

            public var total: UInt64 { app + extensionInstalled }
            /// Under the limit; at it is over, as for every limit.
            public var within: Bool { total < Overhead.sizeBytes }

            public var lines: [String] {
                ["The app: \(Fmt.fileSize(app)) installed",
                 "Cool Head for Chrome: \(Fmt.fileSize(extensionInstalled)) installed (\(Fmt.fileSize(extensionDownload)) to download)",
                 "Together: \(Fmt.fileSize(total)) installed, \(withCommas(total)) bytes (limit \(withCommas(Overhead.sizeBytes)))",
                 within ? "Within the size limit." : "Past the size limit."]
            }

            /// Bytes with a comma every three digits, so a figure rounded to "50 MB" can be told from the limit.
            func withCommas(_ n: UInt64) -> String {
                var digits = Array(String(n)), out = ""
                while digits.count > 3 { out = "," + String(digits.suffix(3)) + out; digits.removeLast(3) }
                return String(digits) + out
            }
        }
    }
}
