import Darwin
import Foundation

/// Reads facts about one process from the kernel. Everything here works without an administrator password for the
/// user's own processes; for other users' and system processes some calls return nil.
public enum Proc {
    public struct BSD {
        public let pid: pid_t
        public let ppid: pid_t
        public let uid: uid_t
        public let name: String
        public let start: Date
        /// Frozen with SIGSTOP (by a unit of another build, see Watcher.hold, or Control-Z in a Terminal window).
        public var stopped = false
        /// Attached to a terminal window (it has a controlling terminal).
        public var hasTerminal = false
    }

    public struct Usage {
        /// Total CPU time used since the process started, in seconds.
        public let cpuSeconds: Double
        /// CPU time on the performance cores, in seconds (the cores that draw most of the power).
        public let pCoreSeconds: Double
        /// Memory the process is charged for, in bytes (what Activity Monitor calls Memory).
        public let footprint: UInt64
        /// The most memory it has been charged for at any moment since it started, in bytes (the kernel keeps this).
        public let peakFootprint: UInt64
        public let diskWritten: UInt64
        /// Energy used since start, in nanojoules.
        public let energyNJ: UInt64
    }

    public struct OpenFile {
        public let fd: Int32
        public let path: String
        public let writable: Bool
    }

    static let timebase: Double = {
        var tb = mach_timebase_info_data_t()
        mach_timebase_info(&tb)
        return Double(tb.numer) / Double(tb.denom)
    }()

    /// Recent CPU use, in percent of one core, for every process, from /bin/ps (which can read other users'
    /// processes where our own calls can't). Used only for processes our own calls can't read.
    public static func cpuPercentByProcess() -> [pid_t: Double] { psTable().mapValues(\.cpu) }

    /// One row of `ps` for a process: recent CPU in percent of one core, and its state letters ("S", "T", "U+", "TX").
    public struct PS { public let cpu: Double; public let state: String }

    /// Every process's recent CPU and state, from one run of /bin/ps (which can read other users' processes where our
    /// own calls can't). The state's first letter: R running, S sleeping, I idle, T stopped, U waiting uninterruptibly
    /// (on a disk or network that hasn't answered), Z ended; an X after it means a debugger is attached.
    public static func psTable() -> [pid_t: PS] {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/ps")
        task.arguments = ["-A", "-o", "pid=,%cpu=,state="]
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = FileHandle.nullDevice
        guard (try? task.run()) != nil else { return [:] }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        task.waitUntilExit()
        return parseProcessList(String(decoding: data, as: UTF8.self))
    }

    static func parseProcessList(_ text: String) -> [pid_t: PS] {
        var out: [pid_t: PS] = [:]
        for line in text.split(separator: "\n") {
            let f = line.split(separator: " ", omittingEmptySubsequences: true)
            if f.count >= 3, let p = pid_t(f[0]), let c = Double(f[1].replacingOccurrences(of: ",", with: ".")) {
                out[p] = PS(cpu: c, state: String(f[2]))
            }
        }
        return out
    }

    /// The processes this one started that are still running, by number.
    public static func children(of pid: pid_t, among pids: [pid_t]? = nil) -> [pid_t] {
        (pids ?? allPIDs()).filter { $0 != pid && bsd($0)?.ppid == pid }
    }

    /// The process's scheduling priority (what `ps -o pri` shows): about 31 normally, 4 in macOS's background
    /// band. This is how to confirm "Run it cooler" took effect: getpriority(PRIO_DARWIN_PROCESS) always reports 0
    /// for other processes, whatever their setting.
    public static func schedulingPriority(_ pid: pid_t) -> Int? {
        var info = proc_taskinfo()
        let size = Int32(MemoryLayout<proc_taskinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDTASKINFO, 0, &info, size) == size else { return nil }
        return Int(info.pti_priority)
    }

    public static func allPIDs() -> [pid_t] {
        let n = proc_listallpids(nil, 0)
        guard n > 0 else { return [] }
        var buf = [pid_t](repeating: 0, count: Int(n) + 128)
        let got = buf.withUnsafeMutableBufferPointer {
            proc_listallpids($0.baseAddress, Int32($0.count * MemoryLayout<pid_t>.size))
        }
        return Array(buf.prefix(Int(max(got, 0)))).filter { $0 > 0 }
    }

    public static func bsd(_ pid: pid_t) -> BSD? {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size else { return nil }
        var name = stringFromCArray(info.pbi_name)
        if name.isEmpty { name = stringFromCArray(info.pbi_comm) }
        let start = Date(timeIntervalSince1970: Double(info.pbi_start_tvsec) + Double(info.pbi_start_tvusec) / 1e6)
        var b = BSD(pid: pid, ppid: pid_t(info.pbi_ppid), uid: info.pbi_uid, name: name, start: start)
        b.stopped = info.pbi_status == 4      // SSTOP
        b.hasTerminal = info.e_tdev != UInt32.max && info.e_tdev != 0     // NODEV when it has none
        return b
    }

    public static func path(_ pid: pid_t) -> String? {
        var buf = [UInt8](repeating: 0, count: 4 * 1024)
        let n = proc_pidpath(pid, &buf, UInt32(buf.count))
        guard n > 0 else { return nil }
        return String(decoding: buf.prefix(Int(n)), as: UTF8.self)
    }

    /// The command line: argv, from KERN_PROCARGS2.
    public static func args(_ pid: pid_t) -> [String] {
        guard let (buf, size, start, argc) = rawArguments(pid) else { return [] }
        var i = start
        var out: [String] = []
        while out.count < argc && i < size {
            let s = i
            while i < size && buf[i] != 0 { i += 1 }
            out.append(String(decoding: buf[s..<i], as: UTF8.self))
            i += 1
        }
        return out
    }

    /// The launchd job that started the process, or that started the program that started it: launchd sets
    /// XPC_SERVICE_NAME to a job's label in the environment of what it starts, and a child inherits it. Only that one
    /// variable is looked at; the rest of the environment, which follows the arguments in the same buffer, is skipped
    /// and never kept. Unread when macOS doesn't show it (another user's process, and macOS's own programs) or it can't
    /// be read to its end (a program that rewrites its own arguments in place): those are matched by their arguments.
    public static func job(_ pid: pid_t) -> Evidence.Job {
        guard let (buf, size, start, argc) = rawArguments(pid) else { return .unread }
        var i = start, n = 0
        while n < argc && i < size { while i < size && buf[i] != 0 { i += 1 }; i += 1; n += 1 }
        // The environment, then the strings macOS adds for the program itself ("ptr_munge=", "main_stack=", ...), which
        // come only when the environment is shown. Empty strings are passed over (a program may clear a variable, or
        // rewrite its arguments, in place), and "none" is said only on reaching macOS's own strings: anything else, a
        // hidden environment or one cut short, is unread, so the item is matched by its arguments instead.
        let key = Array("XPC_SERVICE_NAME=".utf8)
        while i < size {
            let s = i
            while i < size && buf[i] != 0 { i += 1 }
            if i > s {
                if i - s > key.count, buf[s..<(s + key.count)].elementsEqual(key) {
                    return .label(String(decoding: buf[(s + key.count)..<i], as: UTF8.self))
                }
                if let eq = buf[s..<i].firstIndex(of: UInt8(ascii: "=")), appleKeys.contains(String(decoding: buf[s..<eq], as: UTF8.self)) {
                    return .none
                }
            }
            i += 1
        }
        return .unread
    }

    /// The names macOS gives its own strings after a program's environment (xnu's exec_add_apple_strings).
    static let appleKeys: Set<String> = ["executable_path", "ptr_munge", "main_stack", "executable_file", "dyld_file",
                                         "executable_cdhash", "executable_boothash", "th_port", "arm64e_abi", "stack_guard",
                                         "malloc_entropy", "pfz", "tsp", "dyld_flags", "executable_TeamID"]

    /// KERN_PROCARGS2's buffer, where its first argument starts, and how many arguments there are.
    private static func rawArguments(_ pid: pid_t) -> ([UInt8], Int, Int, Int)? {
        var mib: [Int32] = [CTL_KERN, KERN_PROCARGS2, pid]
        var size = 0
        guard sysctl(&mib, 3, nil, &size, nil, 0) == 0, size > 4 else { return nil }
        var buf = [UInt8](repeating: 0, count: size)
        guard sysctl(&mib, 3, &buf, &size, nil, 0) == 0, size > 4 else { return nil }
        let argc = Int(buf.withUnsafeBytes { $0.load(as: Int32.self) })
        var i = 4
        while i < size && buf[i] != 0 { i += 1 }      // the executable path
        while i < size && buf[i] == 0 { i += 1 }      // its padding
        return (buf, size, i, argc)
    }

    public static func workingDirectory(_ pid: pid_t) -> String? {
        var info = proc_vnodepathinfo()
        let size = Int32(MemoryLayout<proc_vnodepathinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &info, size) == size else { return nil }
        let p = stringFromCArray(info.pvi_cdir.vip_path)
        return p.isEmpty ? nil : p
    }

    public static func usage(_ pid: pid_t) -> Usage? {
        var ri = rusage_info_v6()
        let r = withUnsafeMutablePointer(to: &ri) { ptr -> Int32 in
            ptr.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V6, $0) }
        }
        guard r == 0 else { return nil }
        let total = Double(ri.ri_user_time &+ ri.ri_system_time) * timebase / 1e9
        let pcore = Double(ri.ri_user_ptime &+ ri.ri_system_ptime) * timebase / 1e9
        return Usage(cpuSeconds: total, pCoreSeconds: pcore, footprint: ri.ri_phys_footprint, peakFootprint: ri.ri_lifetime_max_phys_footprint,
                     diskWritten: ri.ri_diskio_byteswritten, energyNJ: ri.ri_energy_nj)
    }

    /// Whether the process has a live network socket: a TCP one listening or connecting or connected, or a UDP
    /// one bound to a port, or a local socket it is listening on (a server, a tunnel, a download, a sync). Local sockets
    /// it only connects with (macOS uses them everywhere), a closed
    /// or waiting-to-close connection, and a UDP socket bound to no port (a resolver's) don't count. False when it has
    /// none; nil when its descriptors can't be read, which is also how macOS answers for a program it restricts.
    public static func hasNetworkSocket(_ pid: pid_t) -> Bool? {
        let n = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, nil, 0)
        guard n > 0 else { return nil }                      // a running program always has descriptors
        let stride = MemoryLayout<proc_fdinfo>.stride
        var fds = [proc_fdinfo](repeating: proc_fdinfo(), count: Int(n) / stride + 64)
        let got = fds.withUnsafeMutableBytes { proc_pidinfo(pid, PROC_PIDLISTFDS, 0, $0.baseAddress, Int32($0.count)) }
        guard got > 0 else { return nil }
        var unread = false
        for fd in fds.prefix(Int(got) / stride) where fd.proc_fdtype == UInt32(PROX_FDTYPE_SOCKET) {
            var si = socket_fdinfo()
            let sz = Int32(MemoryLayout<socket_fdinfo>.size)
            guard proc_pidfdinfo(pid, fd.proc_fd, PROC_PIDFDSOCKETINFO, &si, sz) == sz else {
                if errno != ESRCH && errno != EBADF { unread = true }        // one that is gone is no loss; any other is unknown
                continue
            }
            if si.psi.soi_family == AF_UNIX {
                if si.psi.soi_options & 0x2 != 0 { return true }               // SO_ACCEPTCONN: a server on a local socket
                continue
            }
            guard si.psi.soi_family == AF_INET || si.psi.soi_family == AF_INET6 else { continue }
            switch Int(si.psi.soi_kind) {
            case Int(SOCKINFO_TCP):
                // LISTEN, SYN_SENT, SYN_RECEIVED, ESTABLISHED (netinet/tcp_fsm.h: 1 to 4)
                if (1...4).contains(Int(si.psi.soi_proto.pri_tcp.tcpsi_state)) { return true }
            default:
                if si.psi.soi_proto.pri_in.insi_lport != 0 { return true }
            }
        }
        return unread ? nil : false
    }

    /// Regular files the process has open, and whether each is open for writing.
    public static func openFiles(_ pid: pid_t) -> [OpenFile] {
        let n = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, nil, 0)
        guard n > 0 else { return [] }
        let stride = MemoryLayout<proc_fdinfo>.stride
        var fds = [proc_fdinfo](repeating: proc_fdinfo(), count: Int(n) / stride + 16)
        let got = fds.withUnsafeMutableBytes { proc_pidinfo(pid, PROC_PIDLISTFDS, 0, $0.baseAddress, Int32($0.count)) }
        guard got > 0 else { return [] }
        var out: [OpenFile] = []
        for fd in fds.prefix(Int(got) / stride) where fd.proc_fdtype == 1 {      // PROX_FDTYPE_VNODE
            var vi = vnode_fdinfowithpath()
            let sz = Int32(MemoryLayout<vnode_fdinfowithpath>.size)
            guard proc_pidfdinfo(pid, fd.proc_fd, PROC_PIDFDVNODEPATHINFO, &vi, sz) == sz else { continue }
            let path = stringFromCArray(vi.pvip.vip_path)
            guard !path.isEmpty else { continue }
            out.append(OpenFile(fd: fd.proc_fd, path: path, writable: (vi.pfi.fi_openflags & 0x2) != 0))   // FWRITE
        }
        return out
    }
}

/// A fixed-size C char array (imported as a tuple) to a String, stopping at the first zero byte.
func stringFromCArray<T>(_ tuple: T) -> String {
    withUnsafeBytes(of: tuple) { raw in String(decoding: raw.prefix { $0 != 0 }, as: UTF8.self) }
}
