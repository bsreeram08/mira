import Foundation
import Darwin
import LayoutCore

struct SystemStats {
    struct Capacity {
        let used, total: UInt64
        var fraction: Double { Double(used) / Double(total) }
    }

    var cpu: Double?
    var memory, disk: Capacity?
    var network: (down: Double, up: Double)?
    private var counters: SystemCounters?

    static func sample(after previous: Self) -> Self {
        var result = Self()
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        result.memory = memoryUsage(host)
        result.disk = diskUsage()
        var load = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout.size(ofValue: load) / MemoryLayout<integer_t>.size)
        let status = withUnsafeMutablePointer(to: &load) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(host, HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        let ticks = load.cpu_ticks
        let current = SystemCounters(busy: UInt64(ticks.0) + UInt64(ticks.1) + UInt64(ticks.3),
                                     idle: UInt64(ticks.2), traffic: traffic(),
                                     uptime: ProcessInfo.processInfo.systemUptime)
        if let last = previous.counters {
            if status == KERN_SUCCESS, last.busy + last.idle > 0 { result.cpu = current.cpu(since: last) }
            result.network = current.rates(since: last)
        }
        result.counters = current
        return result
    }

    private static func memoryUsage(_ host: host_t) -> Capacity? {
        var vm = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout.size(ofValue: vm) / MemoryLayout<integer_t>.size)
        let status = withUnsafeMutablePointer(to: &vm) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(host, HOST_VM_INFO64, $0, &count)
            }
        }
        guard status == KERN_SUCCESS else { return nil }
        // Anonymous memory (less purgeable pages), wired memory and the compressor's physical size.
        let pages = max(0, Int(vm.internal_page_count) - Int(vm.purgeable_count))
            + Int(vm.wire_count) + Int(vm.compressor_page_count)
        let total = ProcessInfo.processInfo.physicalMemory
        return Capacity(used: min(UInt64(pages) * UInt64(vm_kernel_page_size), total), total: total)
    }

    private static func diskUsage() -> Capacity? {
        let home = FileManager.default.homeDirectoryForCurrentUser
        guard let values = try? home.resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityKey]),
              let total = values.volumeTotalCapacity, total > 0,
              let free = values.volumeAvailableCapacity, (0...total).contains(free) else { return nil }
        return Capacity(used: UInt64(total - free), total: UInt64(total))
    }

    /// 64-bit interface counters. Count Ethernet and Wi-Fi once, without loopback and VPN copies.
    private static func traffic() -> [String: (UInt64, UInt64)] {
        var mib: [Int32] = [CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0]
        var size = 0
        guard sysctl(&mib, 6, nil, &size, nil, 0) == 0, size > 0 else { return [:] }
        var buffer = Data(count: size)
        let status = buffer.withUnsafeMutableBytes { sysctl(&mib, 6, $0.baseAddress, &size, nil, 0) }
        guard status == 0 else { return [:] }
        var result: [String: (UInt64, UInt64)] = [:]
        buffer.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) in
            var offset = 0
            while offset + 4 <= size {
                let length = Int(bytes.loadUnaligned(fromByteOffset: offset, as: UInt16.self))
                guard length >= 4, offset + length <= size else { break }
                defer { offset += length }
                guard bytes[offset + 3] == RTM_IFINFO2, length >= MemoryLayout<if_msghdr2>.size else { continue }
                let info = bytes.loadUnaligned(fromByteOffset: offset, as: if_msghdr2.self)
                var name = [CChar](repeating: 0, count: Int(IF_NAMESIZE))
                guard info.ifm_flags & IFF_UP != 0, if_indextoname(UInt32(info.ifm_index), &name) != nil else { continue }
                let key = String(cString: name)
                if key.hasPrefix("en") { result[key] = (info.ifm_data.ifi_ibytes, info.ifm_data.ifi_obytes) }
            }
        }
        return result
    }
}
