import Foundation
import Observation

/// Finds consoles on the local network and pairs with one using the 8-digit PIN
/// shown on the console (PS5: Settings > System > Remote Play > Link Device).
@Observable
final class Registration {
    struct FoundConsole: Identifiable, Hashable {
        var id: String { host }
        var name: String
        var host: String
        var isPS5: Bool
        var asleep: Bool
    }

    enum State: Equatable { case idle, searching, pairing, paired(String), failed(String) }

    var found: [FoundConsole] = []
    var state: State = .idle

    @ObservationIgnored private let log = UnsafeMutablePointer<ChiakiLog>.allocate(capacity: 1)
    @ObservationIgnored private let discovery = UnsafeMutablePointer<ChiakiDiscoveryService>.allocate(capacity: 1)
    @ObservationIgnored private let regist = UnsafeMutablePointer<ChiakiRegist>.allocate(capacity: 1)
    @ObservationIgnored private let broadcast = UnsafeMutablePointer<sockaddr_storage>.allocate(capacity: 1)
    @ObservationIgnored private var discovering = false
    @ObservationIgnored private var registering = false
    @ObservationIgnored private var hostCString: UnsafeMutablePointer<CChar>?
    @ObservationIgnored private var pending: (name: String, host: String, isPS5: Bool, accountID: Data)?
    @ObservationIgnored var onPaired: ((ConsoleRecord) -> Void)?

    init() {
        chiaki_log_init(log, UInt32(CHIAKI_LOG_ERROR.rawValue | CHIAKI_LOG_WARNING.rawValue), nil, nil)
    }

    deinit {
        stopSearching()
        if registering { chiaki_regist_stop(regist); chiaki_regist_fini(regist) }
        log.deallocate(); discovery.deallocate(); regist.deallocate(); broadcast.deallocate()
    }

    // MARK: Discovery

    func startSearching() {
        guard !discovering else { return }
        broadcast.initialize(to: sockaddr_storage())
        broadcast.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { sin in
            sin.pointee.sin_family = sa_family_t(AF_INET)
            sin.pointee.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
            sin.pointee.sin_addr.s_addr = in_addr_t(0xFFFF_FFFF) // 255.255.255.255
        }
        var options = ChiakiDiscoveryServiceOptions()
        options.hosts_max = 8
        options.host_drop_pings = 3
        options.ping_ms = 500
        options.ping_initial_ms = 100
        options.send_addr = broadcast
        options.send_addr_size = MemoryLayout<sockaddr_in>.size
        options.cb = { hosts, count, user in
            guard let user else { return }
            let me = Unmanaged<Registration>.fromOpaque(user).takeUnretainedValue()
            var list: [FoundConsole] = []
            for i in 0..<count {
                let h = hosts![i]
                guard let addr = h.host_addr else { continue }
                let type = h.host_type.map { String(cString: $0) } ?? ""
                list.append(FoundConsole(
                    name: h.host_name.map { String(cString: $0) } ?? "PlayStation",
                    host: String(cString: addr),
                    isPS5: type.uppercased().contains("PS5"),
                    asleep: h.state == CHIAKI_DISCOVERY_HOST_STATE_STANDBY))
            }
            DispatchQueue.main.async { me.found = list }
        }
        options.cb_user = Unmanaged.passUnretained(self).toOpaque()
        if chiaki_discovery_service_init(discovery, &options, log) == CHIAKI_ERR_SUCCESS {
            discovering = true
            state = .searching
        } else {
            state = .failed("Couldn't search the network. Check Local Network permission.")
        }
    }

    func stopSearching() {
        guard discovering else { return }
        chiaki_discovery_service_fini(discovery)
        discovering = false
        if state == .searching { state = .idle }
    }

    // MARK: Pairing

    /// - Parameters:
    ///   - accountIDBase64: the PSN account ID (8 bytes, base64), as chiaki-ng uses.
    ///     TODO(Phase 2): fetch it with a PSN sign-in instead of asking the user.
    ///   - pin: the 8-digit code shown on the console.
    func pair(name: String, host: String, isPS5: Bool, accountIDBase64: String, pin: String) {
        guard let accountID = Data(base64Encoded: accountIDBase64.trimmingCharacters(in: .whitespaces)),
              accountID.count == Int(CHIAKI_PSN_ACCOUNT_ID_SIZE) else {
            state = .failed("PSN account ID should be 8 bytes in base64 (12 characters).")
            return
        }
        guard pin.count == 8, let pinValue = UInt32(pin) else {
            state = .failed("Enter the 8-digit PIN shown on the console.")
            return
        }
        stopSearching()
        hostCString = strdup(host)
        pending = (name, host, isPS5, accountID)

        var info = ChiakiRegistInfo()
        info.target = isPS5 ? CHIAKI_TARGET_PS5_1 : CHIAKI_TARGET_PS4_10
        info.host = UnsafePointer(hostCString)
        info.broadcast = false
        info.psn_online_id = nil
        withUnsafeMutableBytes(of: &info.psn_account_id) { accountID.copyBytes(to: $0.bindMemory(to: UInt8.self)) }
        info.pin = pinValue
        info.console_pin = 0

        state = .pairing
        let err = chiaki_regist_start(regist, log, &info, { event, user in
            guard let event, let user else { return }
            let me = Unmanaged<Registration>.fromOpaque(user).takeUnretainedValue()
            me.finish(event.pointee)
        }, Unmanaged.passUnretained(self).toOpaque())
        if err == CHIAKI_ERR_SUCCESS { registering = true } else { state = .failed("Pairing couldn't start (error \(err.rawValue)).") }
    }

    private func finish(_ event: ChiakiRegistEvent) {
        let success = event.type == CHIAKI_REGIST_EVENT_TYPE_FINISHED_SUCCESS
        var record: ConsoleRecord?
        if success, let host = event.registered_host?.pointee, let p = pending {
            var h = host
            let registKey = withUnsafeBytes(of: &h.rp_regist_key) { Data($0) }
            let morning = withUnsafeBytes(of: &h.rp_key) { Data($0) }
            let nickname = withUnsafeBytes(of: &h.server_nickname) { String(cString: $0.bindMemory(to: CChar.self).baseAddress!) }
            record = ConsoleRecord(name: nickname.isEmpty ? p.name : nickname, host: p.host, isPS5: p.isPS5,
                                   registKey: registKey, morning: morning, psnAccountID: p.accountID)
        }
        DispatchQueue.main.async {
            chiaki_regist_fini(self.regist)
            self.registering = false
            free(self.hostCString); self.hostCString = nil
            if let record {
                self.state = .paired(record.name)
                self.onPaired?(record)
            } else {
                self.state = .failed("The console didn't accept the PIN. Get a fresh PIN and try again.")
            }
        }
    }

    // MARK: Wake

    /// Wakes a sleeping console. The credential is the regist key read as a hex number.
    static func wake(_ console: ConsoleRecord) {
        let keyString = String(decoding: console.registKey.prefix { $0 != 0 }, as: UTF8.self)
        guard let credential = UInt64(keyString, radix: 16) else { return }
        let log = UnsafeMutablePointer<ChiakiLog>.allocate(capacity: 1)
        defer { log.deallocate() }
        chiaki_log_init(log, UInt32(CHIAKI_LOG_ERROR.rawValue), nil, nil)
        _ = console.host.withCString { chiaki_discovery_wakeup(log, nil, $0, credential, console.isPS5) }
    }
}
