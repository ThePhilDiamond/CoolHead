import AppKit
import CoolHeadCore
import Observation

/// Keeps the storage card (see StorageWatch.swift) current. Every 5 minutes, after each wake, and when the panel opens
/// (at most once a minute) it reads free storage and what each of the person's own programs has written, a few
/// hundredths of a second; while storage has been falling for an hour it also measures the folders it can read, every
/// 30 minutes, which can take longer, so that runs on its own, one scan at a time. What each record keeps, and for how
/// long, is in StorageReadings.swift.
@MainActor @Observable
final class StorageReader {
    private(set) var cards: [LiveCard] = []
    @ObservationIgnored private var history = StorageWatch.History()
    @ObservationIgnored private var writes = StorageWatch.WriteLog()
    @ObservationIgnored private var folders = StorageWatch.FolderLog()
    @ObservationIgnored private var lastRead: Date?
    @ObservationIgnored private var reading = false
    @ObservationIgnored private var scanning = false
    @ObservationIgnored private var timer: Timer?

    private var snapshot: Bool { ProcessInfo.processInfo.environment["COOLHEAD_SNAPSHOT"] != nil }

    func start() {
        guard !snapshot else { return }
        history = StorageWatch.History.decoded(UserDefaults.standard.data(forKey: StorageWatch.History.key), now: Date())
        refresh(force: true)
        timer = Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { _ in Task { @MainActor in StorageWatch.shared.refresh(force: true) } }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { _ in
            Task { @MainActor in StorageWatch.shared.refresh(force: true) }
        }
    }

    func refresh(force: Bool = false) {
        guard !reading, !snapshot else { return }
        let now = Date()
        if !force, let last = lastRead, now.timeIntervalSince(last) < 60 { return }
        reading = true
        DispatchQueue.global(qos: .utility).async {
            let point = StorageReader.readFreeSpace(now: now)
            let writes = StorageReader.writes()
            let update = StorageWatch.recentUpdate(BackgroundWork.lastUpdate(now: now), now: now)
            DispatchQueue.main.async {
                let r = StorageWatch.shared
                if let point {
                    r.history.add(point)
                    if let data = r.history.encoded() { UserDefaults.standard.set(data, forKey: StorageWatch.History.key) }
                }
                r.writes.note(writes, at: now)
                r.lastRead = now
                r.reading = false
                r.rebuild(update: update, now: now)
            }
        }
    }

    /// The card from the records as they are, and a folder scan when one is due.
    private func rebuild(update: (name: String, at: Date)?, now: Date) {
        let run = StorageWatch.run(history.points)
        folders.keepScansOfRun(run)
        let fall = StorageWatch.fall(history.points)
        let low = history.points.last.map { $0.free < StorageWatch.almostFull } ?? false
        cards = StorageWatch.cards(history.points, folders: folders.growth(), writers: fall.map { writes.writers(since: $0.since) } ?? [],
                                   buildData: low ? Leftovers.buildDataSize(now: now) : nil, update: update, now: now)
        if let free = history.points.last?.free, folders.due(run, free: free, now: now) { scan(now: now) }
    }

    private func scan(now: Date) {
        guard !scanning else { return }
        scanning = true
        // marked before the work is handed off, so a restart is refused from the moment it is asked for (Overhead.Tasks)
        let task = Overhead.Tasks.shared.begin("Cool Head measured the folders that fill your disk")
        DispatchQueue.global(qos: .background).async {
            let found = StorageWatch.scan(StorageWatch.roots(), chrome: StorageReader.chrome(), app: StorageReader.app)
            Overhead.Tasks.shared.end(task)
            DispatchQueue.main.async {
                let r = StorageWatch.shared
                r.scanning = false
                // a fall that ended while the scan ran: the next reading's keepScansOfRun() drops the scan
                r.folders.note(.init(at: now, folders: found))
            }
        }
    }

    /// Free storage on the startup disk, without and with what macOS may clear.
    nonisolated static func readFreeSpace(now: Date) -> StorageWatch.Point? {
        let v = try? URL(fileURLWithPath: "/").resourceValues(forKeys: [.volumeAvailableCapacityKey, .volumeAvailableCapacityForImportantUsageKey])
        guard let free = v?.volumeAvailableCapacity, free >= 0 else { return nil }
        let important = v?.volumeAvailableCapacityForImportantUsage.flatMap { $0 >= 0 ? UInt64($0) : nil }
        return StorageWatch.Point(at: now, free: UInt64(free), important: important)
    }

    /// What each of the person's own programs has written since it started. Other users' programs (macOS's own, run as
    /// root) cannot be read, so they are left out; the card says so when nothing it can read accounts for the fall.
    nonisolated static func writes() -> [StorageWatch.ProcessWrites] {
        let me = getuid()
        return Proc.allPIDs().compactMap { pid in
            guard let b = Proc.bsd(pid), b.uid == me, let u = Proc.usage(pid), u.diskWritten > 0, let path = Proc.path(pid) else { return nil }
            return StorageWatch.ProcessWrites(pid: pid, start: b.start, name: (path as NSString).lastPathComponent, path: path,
                                              app: PowerWatch.appIdentity(pid)?.bundle, written: u.diskWritten)
        }
    }

    /// Google Chrome's folder, with its app when it is installed where the person can quit it.
    nonisolated static func chrome() -> (path: String, bundle: String?)? {
        (StorageWatch.chromeFolder(), app("com.google.Chrome")?.bundle)
    }

    /// The installed app with this bundle ID: its name, and its bundle path when the person can quit it (in
    /// Applications, and not inside another app).
    nonisolated static func app(_ id: String) -> (name: String, bundle: String?)? {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return nil }
        let path = url.path
        return ((url.lastPathComponent as NSString).deletingPathExtension, StorageWatch.quittable(path) ? path : nil)
    }

    /// The cards to show: those the person hasn't chosen to wait on (the clock in a card's corner).
    func visible(_ watcher: Watcher, now: Date = Date()) -> [LiveCard] {
        cards.filter { !watcher.isWaitedOn($0, now: now) }
    }
}

/// The app's list of card sources names each by its file, StorageCards.swift, as `StorageWatch.shared`, in a file that
/// does not import CoolHeadCore; StorageWatch itself is the rules, in CoolHeadCore. So the name is made the app's own
/// here, as the same type, and the reader hangs from it.
typealias StorageWatch = CoolHeadCore.StorageWatch

extension StorageWatch {
    @MainActor static let shared = StorageReader()
}

extension StorageReader: CardSource {
    func start(_ watcher: Watcher) { start() }
    func panelOpened() { refresh() }       // at most once a minute
    func cards(for watcher: Watcher) -> [LiveCard] { visible(watcher) }
}
