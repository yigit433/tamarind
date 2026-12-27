import Darwin
import TamarindCore

public final class LocalProcessList: ProcessListing {
    public init() {}

    public func runningProcessNames() -> Set<String> {
        let capacity = Int(proc_listallpids(nil, 0)) + 64
        var pids = [pid_t](repeating: 0, count: capacity)
        let count = Int(proc_listallpids(&pids, Int32(capacity * MemoryLayout<pid_t>.stride)))

        var names: Set<String> = []
        for pid in pids.prefix(max(0, count)) where pid > 0 {
            var buffer = [UInt8](repeating: 0, count: 256)
            let length = Int(proc_name(pid, &buffer, UInt32(buffer.count)))
            if length > 0 { names.insert(String(decoding: buffer.prefix(length), as: UTF8.self)) }
        }
        return names
    }
}
