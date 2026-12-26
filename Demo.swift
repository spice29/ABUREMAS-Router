import SwiftUI

// MARK: - وضع المراجعة (مخفي)
//
// راوتر افتراضي داخل التطبيق يرد بنفس ردود راوتر H112-370 الحقيقي، عشان موظف أبل يقدر يختبر
// كل الشاشات بدون راوتر. ما فيه أي زر له في التطبيق: ينفتح بس إذا انكتب عنوان الراوتر
// `cellix-review` (مكتوب لأبل في ملاحظات المراجعة). ما يكتب في السجل ولا الويدجت ولا التنبيهات.

@MainActor
enum DemoRouter {
    nonisolated static let reviewHost = "cellix-review"

    nonisolated static var enabled: Bool {
        get { UserDefaults.standard.bool(forKey: "demoMode") }
        set { UserDefaults.standard.set(newValue, forKey: "demoMode") }
    }

    // حالة الراوتر الافتراضي
    private static var networkMode = "00"
    private static var lteBand = "80000"          // B20
    private static var rsrp = -89.0, sinr = 9.0, rsrq = -9.0
    private static var nrrsrp = -93.0, nrsinr = 17.0, nrrsrq = -10.0
    private static let started = Date().addingTimeInterval(-5_400)
    private static var totalDown: Double = 48_300_000_000
    private static var totalUp: Double = 3_900_000_000
    private static var smsRead: Set<String> = []
    private static var smsDeleted: Set<String> = []

    private static var bands: [Int] { Fmt.isAuto(lteBand) ? [] : Fmt.bands(lteBand) }
    /// الباند المتصل: B20 إذا مسموح، وإلا أصغر باند مقفول
    private static var band: Int { bands.isEmpty || bands.contains(20) ? 20 : bands.min()! }
    /// الفايف جي يشتغل بس مع B20 ومع الوضع التلقائي (مثل راوترك بالضبط)
    private static var nr: Bool { networkMode != "03" && band == 20 }

    private static func walk(_ v: inout Double, _ step: Double, _ lo: Double, _ hi: Double) {
        v = min(hi, max(lo, v + Double.random(in: -step...step)))
    }

    private static func xml(_ pairs: [(String, String)]) -> String {
        "<?xml version=\"1.0\" encoding=\"UTF-8\"?><response>" + pairs.map { "<\($0.0)>\($0.1)</\($0.0)>" }.joined() + "</response>"
    }
    private static let ok = "<?xml version=\"1.0\" encoding=\"UTF-8\"?><response>OK</response>"

    /// يرد على الطلب بدل الراوتر الحقيقي
    static func respond(method: String, path: String, body: String) -> String {
        let p = path.components(separatedBy: "?").first ?? path
        if method == "POST" { return post(p, body) }
        switch p {
        case "/html/home.html":
            return "<html><head><meta name=\"csrf_token\" content=\"demo-token\"></head></html>"
        case "/api/webserver/SesTokInfo":
            return xml([("SesInfo", "SessionID=demo"), ("TokInfo", "demo-token")])
        case "/api/user/state-login":
            return xml([("State", "0"), ("Username", "admin")])
        case "/api/device/signal":
            return signal()
        case "/api/net/net-mode":
            return xml([("NetworkMode", networkMode), ("NetworkBand", "3FFFFFFF"), ("LTEBand", lteBand)])
        case "/api/monitoring/status":
            return xml([("ConnectionStatus", "901"), ("SignalIcon", "4"), ("CurrentNetworkType", "19"),
                        ("CurrentNetworkTypeEx", nr ? "1011" : "101"), ("WanIPAddress", "10.64.18.27"),
                        ("PrimaryDns", "86.51.35.24"), ("SecondaryDns", "86.51.34.24")])
        case "/api/monitoring/traffic-statistics":
            let down = Double.random(in: 0.4...14) * 1_000_000 / 8 * 8, up = Double.random(in: 0.1...2.5) * 1_000_000 / 8
            totalDown += down * 2; totalUp += up * 2
            return xml([("CurrentConnectTime", String(Int(Date().timeIntervalSince(started)))),
                        ("CurrentDownloadRate", String(Int(down))), ("CurrentUploadRate", String(Int(up))),
                        ("TotalDownload", String(Int(totalDown))), ("TotalUpload", String(Int(totalUp))),
                        ("TotalConnectTime", "1987200")])
        case "/api/net/current-plmn":
            return xml([("State", "0"), ("FullName", "Mobily"), ("ShortName", "Mobily"), ("Numeric", "42003"), ("Rat", "7")])
        case "/api/device/information":
            return xml([("DeviceName", "H112-370"), ("SoftwareVersion", "10.0.5.1(H351SP2C1133)"), ("HardwareVersion", "WL1H112M"),
                        ("Imei", "000000000000000"), ("SerialNumber", "DEMO0000000000")])
        case "/api/device/antenna_type":
            return xml([("antenna1type", "0"), ("antenna2type", "0")])
        case "/api/wlan/host-list", "/api/lan/HostInfo":
            let hosts = [("آيفون أبو ريماس", "192.168.8.100", "A4:C3:F0:11:22:33", "1", "Wireless", "8400"),
                         ("iPad-Pro", "192.168.8.101", "BC:D0:74:44:55:66", "1", "Wireless", "6100"),
                         ("PC-Office", "192.168.8.102", "70:85:C2:77:88:99", "1", "Ethernet", "86000"),
                         ("Smart-TV", "192.168.8.103", "38:8C:50:AA:BB:CC", "0", "Wireless", "0")]
            return "<?xml version=\"1.0\" encoding=\"UTF-8\"?><response><Hosts>" + hosts.map {
                "<Host><HostName>\($0.0)</HostName><IpAddress>\($0.1)</IpAddress><MacAddress>\($0.2)</MacAddress><Active>\($0.3)</Active><InterfaceType>\($0.4)</InterfaceType><AssociatedTime>\($0.5)</AssociatedTime></Host>"
            }.joined() + "</Hosts></response>"
        case "/api/sms/sms-count":
            return xml([("LocalUnread", String(max(0, 2 - smsRead.count))), ("LocalInbox", "3")])
        case "/api/monitoring/month_statistics":
            return xml([("CurrentMonthDownload", "184500000000"), ("CurrentMonthUpload", "12300000000"),
                        ("MonthDuration", "1555200"), ("MonthLastClearTime", "2026-12-1")])
        case "/api/monitoring/start_date":
            return xml([("StartDay", "1"), ("DataLimit", "0MB"), ("MonthThreshold", "90"), ("SetMonthData", "0")])
        case "/api/wlan/multi-basic-settings":
            return "<?xml version=\"1.0\" encoding=\"UTF-8\"?><response><Ssids>"
                + "<Ssid><Index>0</Index><WifiEnable>1</WifiEnable><WifiSsid>Cellix-5G</WifiSsid><WifiAuthmode>WPA2-PSK</WifiAuthmode><WifiWpapsk>Demo2026!</WifiWpapsk><WifiHide>0</WifiHide></Ssid>"
                + "<Ssid><Index>1</Index><WifiEnable>1</WifiEnable><WifiSsid>Cellix-2.4G</WifiSsid><WifiAuthmode>WPA2-PSK</WifiAuthmode><WifiWpapsk>Demo2026!</WifiWpapsk><WifiHide>0</WifiHide></Ssid>"
                + "</Ssids></response>"
        default:
            return "<?xml version=\"1.0\" encoding=\"UTF-8\"?><error><code>100002</code><message></message></error>"
        }
    }

    private static func post(_ p: String, _ body: String) -> String {
        let t = MiniXML.tags(body)
        switch p {
        case "/api/net/net-mode":
            if let m = t["NetworkMode"] { networkMode = m }
            if let b = t["LTEBand"] { lteBand = b }
            return ok
        case "/api/sms/sms-list":
            let msgs = [("1", "Mobily", "تم تجديد باقتك بنجاح. رصيد الإنترنت المتبقي: 487 جيجا. شكراً لاستخدامك موبايلي.", "2026-12-22 18:40:12", "1"),
                        ("2", "900", "عزيزي العميل، استمتع بسرعات الجيل الخامس في منطقتك الآن.", "2026-12-20 10:05:44", "0"),
                        ("3", "Mobily", "رمز التحقق الخاص بك هو 4821", "2026-12-18 21:17:03", "0")]
            return "<?xml version=\"1.0\" encoding=\"UTF-8\"?><response><Count>3</Count><Messages>" + msgs.filter { !smsDeleted.contains($0.0) }.map {
                let stat = ($0.4 == "1" || smsRead.contains($0.0)) ? "1" : "0"
                return "<Message><Smstat>\(stat)</Smstat><Index>\($0.0)</Index><Phone>\($0.1)</Phone><Content>\($0.2)</Content><Date>\($0.3)</Date></Message>"
            }.joined() + "</Messages></response>"
        case "/api/sms/set-read":
            if let i = t["Index"] { smsRead.insert(i) }
            return ok
        case "/api/sms/delete-sms":
            if let i = t["Index"] { smsDeleted.insert(i) }
            return ok
        default:
            return ok   // ريستارت وغيره: نتظاهر إنه تم
        }
    }

    private static func signal() -> String {
        walk(&rsrp, 1.5, -97, -84); walk(&sinr, 1.2, 4, 15); walk(&rsrq, 0.6, -12, -7)
        walk(&nrrsrp, 1.5, -100, -86); walk(&nrsinr, 1.5, 10, 24); walk(&nrrsrq, 0.6, -12, -8)
        // كل باند له إشارة مختلفة (مثل نتائج التحسين عندك)
        let off: Double = [20: 0, 3: 4, 1: -2, 38: -6, 7: -8][band] ?? -10
        let sOff: Double = [20: 0, 3: -4, 1: 1, 38: 5, 7: 2][band] ?? -2
        let earfcn = [20: "DL:6200 UL:24200", 3: "DL:1300 UL:19300", 1: "DL:300 UL:18300", 38: "DL:38000 UL:38000", 7: "DL:3100 UL:21100"][band] ?? "DL:6200 UL:24200"
        let freq = [20: "796000kHz", 3: "1842500kHz", 1: "2140000kHz", 38: "2595000kHz", 7: "2655000kHz"][band] ?? "796000kHz"
        var pairs: [(String, String)] = [
            ("pci", band == 20 ? "143" : "271"), ("sc", ""), ("cell_id", band == 20 ? "56895016" : "56895042"),
            ("rsrq", "\(Int(rsrq))dB"), ("rsrp", "\(Int(rsrp + off))dBm"), ("rssi", "-63dBm"), ("sinr", "\(Int(sinr + sOff))dB"),
            ("mode", "7"), ("band", "\(band)"), ("dlbandwidth", band == 38 ? "20MHz" : "10MHz"), ("ulbandwidth", band == 38 ? "20MHz" : "10MHz"),
            ("dlfrequency", freq), ("earfcn", earfcn), ("enodeb_id", "0222246"), ("tac", "12968"), ("plmn", "42003"),
            ("txpower", "PPusch:7dBm PPucch:-2dBm PSrs:10dBm PPrach:4dBm"), ("transmode", "TM[4]"),
            ("dl_mcs", "mcsDownCarrier1Code0:\(Int.random(in: 14...22)) mcsDownCarrier1Code1:\(Int.random(in: 12...20))"),
            ("ul_mcs", "mcsUpCarrier1:\(Int.random(in: 16...24))"), ("cqi0", "\(Int.random(in: 9...12))"), ("cqi1", "\(Int.random(in: 8...11))"),
        ]
        if nr {
            pairs += [("nrrsrp", "\(Int(nrrsrp))dBm"), ("nrrsrq", "\(Int(nrrsrq))dB"), ("nrsinr", "\(Int(nrsinr))dB"),
                      ("nrdlbandwidth", "100MHz"), ("nrulbandwidth", "100MHz"), ("nrdlfreq", "3750000kHz"), ("nrulfreq", "3750000kHz"),
                      ("nrearfcn", "DL:650000 UL:650000"), ("nrtxpower", "PPusch:12dBm"),
                      ("nrdlmcs", "NRmcsDownCarrier1Code0:\(Int.random(in: 18...26))"), ("nrulmcs", "NRmcsUpCarrier1:\(Int.random(in: 14...22))")]
        }
        return xml(pairs)
    }
}

/// شريط أعلى الشاشة في الوضع التجريبي
struct DemoBanner: View {
    @EnvironmentObject var store: RouterStore
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "play.rectangle.fill")
            Text("وضع المراجعة · بيانات وهمية").font(.subheadline.bold())
            Spacer()
            Button("اطلع") { store.setDemo(false) }
                .font(.subheadline.bold())
                .padding(.horizontal, 12).frame(minHeight: 32)
                .background(Capsule().fill(Color.black.opacity(0.25)))
        }
        .foregroundStyle(.black)
        .padding(.horizontal, 14).padding(.vertical, 8)
        .background(Color.orange)
    }
}

extension RouterStore {
    var isDemo: Bool { DemoRouter.enabled }

    func setDemo(_ on: Bool) {
        stop()
        DemoRouter.enabled = on
        snap = Snapshot()
        history = []
        connected = false
        issue = nil
        message = nil
        tick = 0
        objectWillChange.send()
        start()
    }
}
