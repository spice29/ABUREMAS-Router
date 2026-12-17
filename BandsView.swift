import SwiftUI

struct BandPreset: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    var bands: [Int]
    var main: Int?
}

/// شاشة قفل باندات الـLTE (H112-370 يدعم في الـ5G باند N78 بس)
struct BandsView: View {
    @EnvironmentObject var store: RouterStore
    @AppStorage("presets") private var presetsData: Data = Data()
    @State private var selected: Set<Int> = []
    @State private var main: Int? = nil
    @State private var force4G = false
    @State private var synced = false
    @State private var confirmAuto = false

    static let supported = [1, 3, 5, 7, 8, 18, 19, 20, 28, 32, 34, 38, 39, 40, 41, 42, 43]
    private let cols = [GridItem(.adaptive(minimum: 64), spacing: 8)]

    private var presets: [BandPreset] {
        get { (try? JSONDecoder().decode([BandPreset].self, from: presetsData)) ?? [BandPreset(name: "B3", bands: [3]), BandPreset(name: "B3+B1", bands: [3, 1], main: 3)] }
        nonmutating set { presetsData = (try? JSONEncoder().encode(newValue)) ?? Data() }
    }

    var body: some View {
        List {
            AnchorSection()
            statusSection

            Section {
                chipsGrid
                .padding(.vertical, 4)
                Toggle("4G فقط (يطفي 5G)", isOn: $force4G)
            } header: {
                Text("اختر الباندات")
            } footer: {
                Text("ضغطة تفعّل الباند. ضغطة مطوّلة تخليه **رئيسي (PCC)** ويصير لونه أخضر. لو قفلت باند ما تبثه شركتك في منطقتك، بينقطع النت إلى ما ترجع AUTO.")
            }

            Section {
                Button {
                    let list = selected.sorted()
                    Task { await store.applyBands(list, main: main, force4G: force4G) }
                } label: {
                    Label("تطبيق " + (selected.isEmpty ? "" : selected.sorted().map { "B\($0)" }.joined(separator: "+")), systemImage: "lock.fill")
                }
                .disabled(selected.isEmpty || store.busy)

                Button {
                    confirmAuto = true
                } label: {
                    Label("AUTO — كل الباندات", systemImage: "arrow.triangle.2.circlepath")
                }
                .disabled(store.busy)

                if store.busy { HStack { ProgressView(); Text("جاري التطبيق...") } }
                if let m = store.message { Text(m).font(.callout) }
            }

            presetsSection
        }
        .navigationTitle("الباندات")
        .confirmationDialog("ترجّع الراوتر على AUTO؟", isPresented: $confirmAuto, titleVisibility: .visible) {
            Button("نعم، AUTO") {
                Task { await store.applyBands(nil, main: nil, force4G: force4G); selected = []; main = nil }
            }
        }
        .onAppear { sync() }
        .onChange(of: store.snap.netMode["LTEBand"]) { _ in if !synced { sync() } }
        .onChange(of: store.snap.netMode["NetworkMode"]) { (v: String?) in force4G = (v == "03") }
    }

    private var chipsGrid: some View {
        LazyVGrid(columns: cols, spacing: 8) {
            ForEach(Self.supported, id: \.self) { b in
                let isMain = main == b
                let on = selected.contains(b)
                Text(verbatim: "B\(b)")
                    .font(.system(size: 15, weight: .bold))
                    .frame(maxWidth: .infinity).padding(.vertical, 10)
                    .background(RoundedRectangle(cornerRadius: 10).fill(isMain ? Color.green : on ? Color.green.opacity(0.25) : Color.white.opacity(0.06)))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(on ? Color.green : Color.white.opacity(0.15), lineWidth: 1.5))
                    .foregroundStyle(isMain ? Color.black : on ? Color.green : Color.primary)
                    .onTapGesture {
                        if on { selected.remove(b); if main == b { main = nil } } else { selected.insert(b) }
                    }
                    .onLongPressGesture {
                        selected.insert(b); main = (main == b) ? nil : b
                    }
            }
        }
    }

    private var statusSection: some View {
        let lb = store.snap.netMode["LTEBand"]
        let locked: String = lb == nil ? "-" : Fmt.isAuto(lb) ? "تلقائي" : Fmt.bands(lb).map { "B\($0)" }.joined(separator: "+")
        let now: String = "B\(store.snap.s("band") ?? "-")" + (store.snap.hasNR ? " + N78" : "")
        return Section {
            HStack {
                Text("الباندات المقفولة")
                Spacer()
                Text(verbatim: locked).bold().foregroundStyle(.orange)
            }
            HStack {
                Text("متصل الحين على")
                Spacer()
                Text(verbatim: now).bold()
            }
        }
    }

    @ViewBuilder private var presetsSection: some View {
        Section("⭐ الإعدادات المحفوظة") {
            ForEach(presets) { p in
                Button {
                    selected = Set(p.bands); main = p.main
                } label: {
                    HStack {
                        Text(p.name).bold()
                        Spacer()
                        Text(p.bands.map { "B\($0)" }.joined(separator: "+") + (p.main.map { " (رئيسي B\($0))" } ?? ""))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .onDelete { idx in var p = presets; p.remove(atOffsets: idx); presets = p }
            Button {
                guard !selected.isEmpty else { return }
                var p = presets
                p.append(BandPreset(name: selected.sorted().map { "B\($0)" }.joined(separator: "+"), bands: selected.sorted(), main: main))
                presets = p
            } label: {
                Label("حفظ الاختيار الحالي", systemImage: "star")
            }
            .disabled(selected.isEmpty)
        }
    }

    private func sync() {
        guard let lb = store.snap.netMode["LTEBand"] else { return }
        synced = true
        force4G = store.snap.netMode["NetworkMode"] == "03"
        if !Fmt.isAuto(lb) { selected = Set(Fmt.bands(lb)) }
    }
}
