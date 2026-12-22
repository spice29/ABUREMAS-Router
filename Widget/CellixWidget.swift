import WidgetKit
import SwiftUI

// MARK: - مزوّد البيانات

struct CellixEntry: TimelineEntry {
    let date: Date
    let data: WidgetData?
}

struct CellixProvider: TimelineProvider {
    func placeholder(in context: Context) -> CellixEntry {
        CellixEntry(date: Date(), data: WidgetData(date: Date(), rsrp: -89, sinr: 12, nrrsrp: -93, nrsinr: 17, band: "20", nr: true,
                                                   down: 120, up: 25, connected: true, op: "موبايلي", pro: true))
    }
    func getSnapshot(in context: Context, completion: @escaping (CellixEntry) -> Void) {
        completion(WidgetData.load().map { CellixEntry(date: Date(), data: $0) } ?? placeholder(in: context))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<CellixEntry>) -> Void) {
        let e = CellixEntry(date: Date(), data: WidgetData.load())
        completion(Timeline(entries: [e], policy: .after(Date().addingTimeInterval(15 * 60))))
    }
}

// MARK: - ألوان ومساعدات

private let levelColors: [Color] = [
    Color(red: 0, green: 0.90, blue: 0.46), Color(red: 0.46, green: 1, blue: 0.01),
    Color(red: 1, green: 0.84, blue: 0), Color(red: 1, green: 0.57, blue: 0), Color(red: 1, green: 0.09, blue: 0.27)
]
private func color(_ v: Double?, _ limits: [Double]) -> Color {
    let l = WidgetData.level(v, limits); return l < 0 ? .gray : levelColors[l]
}
private func n(_ v: Double?) -> String { v.map { String(Int($0.rounded())) } ?? "--" }
private func ago(_ d: Date) -> String {
    let m = Int(Date().timeIntervalSince(d) / 60)
    return m < 1 ? "الحين" : m < 60 ? "قبل \(m) د" : "قبل \(m / 60) س"
}

extension View {
    @ViewBuilder func widgetBackground() -> some View {
        if #available(iOSApplicationExtension 17.0, *) {
            containerBackground(for: .widget) { LinearGradient(colors: [Color(red: 0.05, green: 0.06, blue: 0.12), Color(red: 0.12, green: 0.1, blue: 0.22)], startPoint: .top, endPoint: .bottom) }
        } else {
            background(LinearGradient(colors: [Color(red: 0.05, green: 0.06, blue: 0.12), Color(red: 0.12, green: 0.1, blue: 0.22)], startPoint: .top, endPoint: .bottom))
        }
    }
}

// MARK: - الأشكال

struct CellixWidgetView: View {
    @Environment(\.widgetFamily) var family
    let entry: CellixEntry

    var body: some View {
        Group {
            if let d = entry.data, d.pro == false {
                VStack(spacing: 6) {
                    Image(systemName: "crown.fill").font(.title2).foregroundStyle(.orange)
                    Text("اشترك في Cellix Pro عشان تشوف الإشارة هنا").font(.caption).multilineTextAlignment(.center)
                }
            } else if let d = entry.data {
                switch family {
                case .systemMedium: medium(d)
                case .accessoryCircular: circular(d)
                case .accessoryRectangular: rectangular(d)
                default: small(d)
                }
            } else {
                VStack(spacing: 6) {
                    Image(systemName: "antenna.radiowaves.left.and.right").font(.title2)
                    Text("افتح Cellix مرة عشان تظهر الإشارة هنا").font(.caption).multilineTextAlignment(.center)
                }
            }
        }
        .widgetBackground()
    }

    private func badge(_ d: WidgetData) -> some View {
        Text(verbatim: d.nr ? "5G" : "4G")
            .font(.system(size: 13, weight: .black, design: .rounded))
            .padding(.horizontal, 7).padding(.vertical, 2)
            .background(Capsule().fill(d.nr ? Color.purple : Color.blue))
            .foregroundStyle(.white)
    }

    private func small(_ d: WidgetData) -> some View {
        let c = color(d.rsrp, WidgetData.rsrpLimits)
        let l = WidgetData.level(d.rsrp, WidgetData.rsrpLimits)
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                badge(d)
                Spacer()
                Text(verbatim: "B" + (d.band ?? "-")).font(.caption.bold()).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Text(verbatim: n(d.rsrp)).font(.system(size: 40, weight: .black, design: .rounded)).foregroundStyle(c)
                .minimumScaleFactor(0.6).lineLimit(1)
            Text(l < 0 ? "قوة الإشارة" : "قوة الإشارة · " + WidgetData.labels[l]).font(.caption2.bold()).foregroundStyle(c)
            Text(d.connected ? ago(d.date) : "غير متصل").font(.caption2).foregroundStyle(.secondary)
        }
        .environment(\.layoutDirection, .rightToLeft)
    }

    private func metric(_ title: String, _ v: Double?, _ limits: [Double]) -> some View {
        VStack(spacing: 2) {
            Text(title).font(.system(size: 11, weight: .bold)).foregroundStyle(.secondary)
            Text(verbatim: n(v)).font(.system(size: 24, weight: .black, design: .rounded)).foregroundStyle(color(v, limits))
        }
        .frame(maxWidth: .infinity)
    }

    private func medium(_ d: WidgetData) -> some View {
        VStack(spacing: 8) {
            HStack {
                badge(d)
                Text(verbatim: (d.op ?? "") + " · B" + (d.band ?? "-") + (d.nr ? " + n78" : "")).font(.caption.bold())
                Spacer()
                Text(d.connected ? ago(d.date) : "غير متصل").font(.caption2).foregroundStyle(.secondary)
            }
            HStack(spacing: 4) {
                metric("القوة 4G", d.rsrp, WidgetData.rsrpLimits)
                metric("النقاء 4G", d.sinr, WidgetData.sinrLimits)
                if d.nr {
                    metric("القوة 5G", d.nrrsrp, WidgetData.rsrpLimits)
                    metric("النقاء 5G", d.nrsinr, WidgetData.sinrLimits)
                }
            }
            HStack {
                Label(String(format: "%.1f", d.down ?? 0), systemImage: "arrow.down").foregroundStyle(.green)
                Spacer()
                Text(verbatim: "Mbps").font(.caption2).foregroundStyle(.secondary)
                Spacer()
                Label(String(format: "%.1f", d.up ?? 0), systemImage: "arrow.up").foregroundStyle(.cyan)
            }
            .font(.caption.bold())
            .environment(\.layoutDirection, .leftToRight)
        }
        .environment(\.layoutDirection, .rightToLeft)
    }

    private func circular(_ d: WidgetData) -> some View {
        VStack(spacing: 0) {
            Text(verbatim: d.nr ? "5G" : "4G").font(.system(size: 12, weight: .black))
            Text(verbatim: n(d.rsrp)).font(.system(size: 18, weight: .bold, design: .rounded))
        }
    }

    private func rectangular(_ d: WidgetData) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(verbatim: "Cellix · " + (d.nr ? "5G" : "4G") + " · B" + (d.band ?? "-")).font(.headline)
            Text(verbatim: "RSRP \(n(d.rsrp))  SINR \(n(d.sinr))").font(.caption)
            Text(ago(d.date)).font(.caption2)
        }
    }
}

// MARK: - الويدجت

struct CellixWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "CellixWidget", provider: CellixProvider()) { entry in
            CellixWidgetView(entry: entry)
        }
        .configurationDisplayName("Cellix")
        .description("إشارة الراوتر وحالة الفايف جي")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
    }
}

@main
struct CellixWidgets: WidgetBundle {
    var body: some Widget { CellixWidget() }
}
