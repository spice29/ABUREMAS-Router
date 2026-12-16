import SwiftUI
import Network

/// قياس البنق عن طريق زمن فتح اتصال TCP (iOS ما يسمح بـ ICMP للتطبيقات العادية)
enum TCPPing {
    static func measure(host: String, port: UInt16, timeout: Double = 4) async -> Double? {
        await withCheckedContinuation { (cont: CheckedContinuation<Double?, Never>) in
            let conn = NWConnection(host: NWEndpoint.Host(host), port: NWEndpoint.Port(rawValue: port) ?? 443, using: .tcp)
            let start = DispatchTime.now()
            let lock = NSLock()
            var done = false
            func finish(_ v: Double?) {
                lock.lock(); defer { lock.unlock() }
                guard !done else { return }
                done = true
                conn.cancel()
                cont.resume(returning: v)
            }
            conn.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    finish(Double(DispatchTime.now().uptimeNanoseconds - start.uptimeNanoseconds) / 1_000_000)
                case .failed, .cancelled:
                    finish(nil)
                default: break   // .waiting/.preparing: نخليه يكمل لين المهلة
                }
            }
            conn.start(queue: .global(qos: .userInitiated))
            DispatchQueue.global().asyncAfter(deadline: .now() + timeout) { finish(nil) }
        }
    }
}

struct PingTarget: Identifiable {
    let id = UUID()
    let group: String
    let name: String
    let host: String
    let port: UInt16
}

@MainActor
final class PingModel: ObservableObject {
    @Published var results: [UUID: [Double?]] = [:]
    @Published var running = false

    func targets(router: String) -> [PingTarget] {
        [
            PingTarget(group: "محلي", name: "الراوتر", host: router, port: 80),
            PingTarget(group: "عالمي", name: "Google DNS", host: "8.8.8.8", port: 53),
            PingTarget(group: "عالمي", name: "Cloudflare", host: "1.1.1.1", port: 53),
            PingTarget(group: "عالمي", name: "Apple", host: "www.apple.com", port: 443),
            PingTarget(group: "عالمي", name: "YouTube", host: "www.youtube.com", port: 443),
            PingTarget(group: "ألعاب", name: "Steam", host: "store.steampowered.com", port: 443),
            PingTarget(group: "ألعاب", name: "PlayStation", host: "www.playstation.com", port: 443),
            PingTarget(group: "ألعاب", name: "Xbox", host: "www.xbox.com", port: 443),
            PingTarget(group: "ألعاب", name: "Epic Games", host: "www.epicgames.com", port: 443),
        ]
    }

    /// يقيس نفس القائمة اللي على الشاشة (نفس المعرّفات) عشان النتايج تطلع تحت كل سيرفر
    func run(list: [PingTarget], rounds: Int = 4) async {
        running = true
        results = [:]
        for t in list { results[t.id] = [] }
        for _ in 0..<rounds {
            await withTaskGroup(of: (UUID, Double?).self) { g in
                for t in list { g.addTask { (t.id, await TCPPing.measure(host: t.host, port: t.port)) } }
                for await (id, v) in g { results[id, default: []].append(v) }
            }
        }
        running = false
    }
}

struct PingView: View {
    @EnvironmentObject var store: RouterStore
    @StateObject private var model = PingModel()
    @State private var targets: [PingTarget] = []

    var body: some View {
        List {
            Section {
                Button {
                    let list = model.targets(router: store.host)
                    targets = list
                    Task { await model.run(list: list) }
                } label: {
                    HStack {
                        Label(model.running ? "جاري القياس..." : "ابدأ القياس", systemImage: "speedometer")
                        Spacer()
                        if model.running { ProgressView() }
                    }
                }
                .disabled(model.running)
            } footer: {
                Text("يقيس زمن فتح الاتصال (TCP) 4 مرات لكل سيرفر، ويعرض المتوسط وأقل وأعلى قيمة. ممكن يكون أعلى شوي من Ping العادي.")
            }

            ForEach(["محلي", "عالمي", "ألعاب"], id: \.self) { group in
                let items = targets.filter { $0.group == group }
                if !items.isEmpty {
                    Section(group) {
                        ForEach(items) { t in row(t) }
                    }
                }
            }
        }
        .navigationTitle("البنق")
        .onAppear { if targets.isEmpty { targets = model.targets(router: store.host) } }
    }

    @ViewBuilder func row(_ t: PingTarget) -> some View {
        let vals = (model.results[t.id] ?? []).compactMap { $0 }
        let all = model.results[t.id] ?? []
        let avg = vals.isEmpty ? nil : vals.reduce(0, +) / Double(vals.count)
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(t.name).bold()
                Text(t.host).font(.caption2).foregroundStyle(.secondary)
            }
            Spacer()
            if let avg {
                VStack(alignment: .trailing, spacing: 2) {
                    Text(verbatim: "\(Int(avg.rounded())) ms").font(.headline.monospacedDigit()).foregroundStyle(color(avg))
                    Text("\(Int(vals.min() ?? 0))–\(Int(vals.max() ?? 0)) · فقد \(all.count - vals.count)/\(all.count)")
                        .font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                }
            } else if !all.isEmpty {
                Text("ما رد").foregroundStyle(.red)
            } else {
                Text("—").foregroundStyle(.secondary)
            }
        }
        .environment(\.layoutDirection, .leftToRight)
    }

    func color(_ ms: Double) -> Color { ms < 40 ? .green : ms < 80 ? .yellow : ms < 150 ? .orange : .red }
}
