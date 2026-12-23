import Foundation
import CryptoKit
import CommonCrypto

/// أخطاء الراوتر مع شرح بالعربي
enum RouterError: LocalizedError {
    case http(Int)
    case api(String)
    case badResponse
    case loginFailed(String)

    var errorDescription: String? {
        switch self {
        case .http(let c): return "خطأ اتصال HTTP \(c)"
        case .badResponse: return "رد غير مفهوم من الراوتر"
        case .loginFailed(let m): return "فشل تسجيل الدخول: \(m)"
        case .api(let code):
            switch code {
            case "100002": return "هالنسخة من الـfirmware ما تدعم هالأمر (100002)"
            case "100003": return "ما عندك صلاحية — لازم تسجيل دخول (100003)"
            case "108001", "108002": return "اسم المستخدم أو كلمة المرور غلط (\(code))"
            case "108003": return "فيه أحد مسجل دخول من جهاز ثاني (108003)"
            case "108006", "108007": return "كلمة المرور غلط (\(code)). اكتب نفس كلمة مرور صفحة الراوتر، وانتبه إن المحاولات الغلط الكثيرة تقفل الدخول مؤقتاً."
            case "108009", "108010": return "محاولات كثيرة — انتظر شوي وجرّب (\(code))"
            case "125001", "125002", "125003": return "مشكلة جلسة أو توكن (\(code))"
            default: return "خطأ من الراوتر: \(code)"
            }
        }
    }

    var needsLogin: Bool {
        if case .api(let c) = self { return ["100003", "125002", "125003", "125001"].contains(c) }
        return false
    }
}

/// يقرأ وسوم XML البسيطة اللي يرجعها الراوتر إلى قاموس
enum MiniXML {
    static func tags(_ text: String) -> [String: String] {
        var out: [String: String] = [:]
        guard let re = try? NSRegularExpression(pattern: "<([A-Za-z0-9_]+)>([^<]*)</\\1>") else { return out }
        let ns = text as NSString
        for m in re.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            let k = ns.substring(with: m.range(at: 1))
            let v = ns.substring(with: m.range(at: 2))
                .replacingOccurrences(of: "&lt;", with: "<").replacingOccurrences(of: "&gt;", with: ">")
                .replacingOccurrences(of: "&quot;", with: "\"").replacingOccurrences(of: "&amp;", with: "&")
            out[k] = v
        }
        return out
    }

    /// يقرأ العناصر المتكررة، مثل كل <Host>...</Host> أو <Message>...</Message>
    static func blocks(_ text: String, tag: String) -> [[String: String]] {
        guard let re = try? NSRegularExpression(pattern: "<\(tag)>(.*?)</\(tag)>", options: [.dotMatchesLineSeparators]) else { return [] }
        let ns = text as NSString
        return re.matches(in: text, range: NSRange(location: 0, length: ns.length)).map { tags(ns.substring(with: $0.range(at: 1))) }
    }
}

/// عميل واجهة Huawei HiLink (مجرّب على فكرة H112-370)
/// سجل طلب واحد (لأدوات المطوّرين)
struct RequestLog: Identifiable {
    let id = UUID()
    let date = Date()
    let method: String
    let path: String
    let status: String
    let ms: Int
    let body: String
}

final class HuaweiClient {
    var host: String
    /// يستدعى بعد كل طلب (أدوات المطوّرين)
    var onLog: ((RequestLog) -> Void)?

    /// ينفذ الطلب ويسجله
    private func send(_ req: URLRequest, method: String, path: String) async throws -> (Data, URLResponse) {
        let t0 = Date()
        if DemoRouter.enabled {
            // الوضع التجريبي: الراوتر الافتراضي يرد بدل الحقيقي
            try? await Task.sleep(nanoseconds: 120_000_000)
            let body = req.httpBody.map { String(decoding: $0, as: UTF8.self) } ?? ""
            let text = await MainActor.run { DemoRouter.respond(method: method, path: path, body: body) }
            let resp = HTTPURLResponse(url: req.url ?? URL(string: "http://demo")!, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: nil)!
            onLog?(RequestLog(method: method, path: path, status: "200 · demo", ms: Int(Date().timeIntervalSince(t0) * 1000), body: text))
            return (Data(text.utf8), resp)
        }
        do {
            let (data, resp) = try await session.data(for: req)
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            let text = String(decoding: data.prefix(4000), as: UTF8.self)
            let err = MiniXML.tags(text)["code"].map { " · err \($0)" } ?? ""
            onLog?(RequestLog(method: method, path: path, status: "\(code)" + (text.contains("<error>") ? err : ""), ms: Int(Date().timeIntervalSince(t0) * 1000), body: text))
            return (data, resp)
        } catch {
            onLog?(RequestLog(method: method, path: path, status: (error as? URLError).map { "URLError \($0.code.rawValue)" } ?? "error", ms: Int(Date().timeIntervalSince(t0) * 1000), body: error.localizedDescription))
            throw error
        }
    }
    private let session: URLSession
    private var pendingTokens: [String] = []

    init(host: String) {
        self.host = host
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 8
        cfg.httpCookieAcceptPolicy = .always
        cfg.httpShouldSetCookies = true
        session = URLSession(configuration: cfg)
    }

    private func url(_ path: String) -> URL {
        let h = host.hasPrefix("http") ? host : "http://\(host)"
        return URL(string: h + path)!
    }

    private func remember(_ resp: HTTPURLResponse) {
        for key in ["__RequestVerificationToken", "__RequestVerificationTokenone", "__RequestVerificationTokentwo"] {
            if let v = resp.value(forHTTPHeaderField: key), !v.isEmpty {
                pendingTokens.append(contentsOf: v.split(separator: "#").map(String.init).filter { !$0.isEmpty })
            }
        }
        if pendingTokens.count > 8 { pendingTokens.removeFirst(pendingTokens.count - 8) }
    }

    private func setSessionCookie(_ sesInfo: String) {
        // SesInfo يجي بشكل SessionID=xxxx
        let parts = sesInfo.split(separator: "=", maxSplits: 1).map(String.init)
        guard parts.count == 2, let u = URL(string: url("/").absoluteString),
              let c = HTTPCookie(properties: [.domain: u.host ?? host, .path: "/", .name: parts[0], .value: parts[1]]) else { return }
        session.configuration.httpCookieStorage?.setCookie(c)
    }

    func getRaw(_ path: String) async throws -> String {
        var req = URLRequest(url: url(path))
        req.cachePolicy = .reloadIgnoringLocalCacheData
        let (data, resp) = try await send(req, method: "GET", path: path)
        guard let http = resp as? HTTPURLResponse else { throw RouterError.badResponse }
        remember(http)
        guard http.statusCode == 200 else { throw RouterError.http(http.statusCode) }
        return String(decoding: data, as: UTF8.self)
    }

    /// GET يرجع قاموس الوسوم، ويرمي خطأ إذا الرد <error>
    func get(_ path: String) async throws -> [String: String] {
        let text = try await getRaw(path)
        let t = MiniXML.tags(text)
        if text.contains("<error>"), let code = t["code"] { throw RouterError.api(code) }
        return t
    }

    /// يجيب توكن جديد: من صفحة home.html (مثل السكربت اللي اشتغل عندك) أو من SesTokInfo
    private func freshToken() async throws -> String {
        if let html = try? await getRaw("/html/home.html"),
           let re = try? NSRegularExpression(pattern: "name=\"csrf_token\" content=\"([^\"]+)\"") {
            let ns = html as NSString
            if let last = re.matches(in: html, range: NSRange(location: 0, length: ns.length)).last {
                return ns.substring(with: last.range(at: 1))
            }
        }
        let t = try await get("/api/webserver/SesTokInfo")
        if let s = t["SesInfo"] { setSessionCookie(s) }
        guard let tok = t["TokInfo"] else { throw RouterError.badResponse }
        return tok
    }

    @discardableResult
    func post(_ path: String, _ inner: String, token: String? = nil) async throws -> [String: String] {
        let text = try await postRaw(path, inner, token: token)
        return MiniXML.tags(text)
    }

    /// POST يرجع نص الرد كامل (للقوائم مثل الرسائل)
    func postRaw(_ path: String, _ inner: String, token: String? = nil) async throws -> String {
        var req = URLRequest(url: url(path))
        req.httpMethod = "POST"
        req.timeoutInterval = 20
        let tok: String
        if let token { tok = token } else if !pendingTokens.isEmpty { tok = pendingTokens.removeFirst() } else { tok = try await freshToken() }
        req.setValue(tok, forHTTPHeaderField: "__RequestVerificationToken")
        req.setValue("application/x-www-form-urlencoded; charset=UTF-8", forHTTPHeaderField: "Content-Type")
        req.httpBody = Data(("<?xml version=\"1.0\" encoding=\"UTF-8\"?><request>" + inner + "</request>").utf8)
        let (data, resp) = try await send(req, method: "POST", path: path)
        guard let http = resp as? HTTPURLResponse else { throw RouterError.badResponse }
        remember(http)
        let text = String(decoding: data, as: UTF8.self)
        let t = MiniXML.tags(text)
        if text.contains("<error>"), let code = t["code"] { throw RouterError.api(code) }
        return text
    }

    /// GET يرجع النص كامل، ويرمي خطأ إذا الرد <error>
    func getChecked(_ path: String) async throws -> String {
        let text = try await getRaw(path)
        if text.contains("<error>"), let code = MiniXML.tags(text)["code"] { throw RouterError.api(code) }
        return text
    }

    // MARK: - تسجيل الدخول

    /// يبدأ جلسة جديدة: يمسح التوكنات والكوكيز ويفتح صفحة الراوتر من جديد
    func resetSession() async {
        pendingTokens.removeAll()
        if let store = session.configuration.httpCookieStorage {
            for c in store.cookies ?? [] { store.deleteCookie(c) }
        }
        _ = try? await getRaw("/html/home.html")
    }

    func isLoggedIn() async -> Bool {
        if DemoRouter.enabled { return true }
        return (try? await get("/api/user/state-login"))?["State"] == "0"
    }

    /// آخر طريقة دخول نجحت، نجربها أول المرة الجاية عشان ما نضيّع محاولات
    private var preferredMethod: String {
        get { UserDefaults.standard.string(forKey: "loginMethod") ?? "scram" }
        set { UserDefaults.standard.set(newValue, forKey: "loginMethod") }
    }
    private(set) var lastLoginMethod: String = "-"

    func login(username: String, password: String) async throws {
        if DemoRouter.enabled { lastLoginMethod = "demo"; return }
        pendingTokens.removeAll()
        _ = try? await getRaw("/html/home.html") // يثبت كوكي الجلسة
        let state = (try? await get("/api/user/state-login")) ?? [:]
        if state["State"] == "0" { lastLoginMethod = "session"; return }
        let type = state["password_type"] ?? "4"

        // نجرب الطريقتين: الجديدة (SCRAM) والقديمة (password_type). بعض النسخ ترد على الطريقة
        // اللي ما تدعمها بخطأ "كلمة مرور غلط"، فما نوقف عند أول رفض.
        let order = preferredMethod == "legacy" ? ["legacy", "scram"] : ["scram", "legacy"]
        var lastError: Error = RouterError.loginFailed("ما ضبط الدخول")
        for method in order {
            do {
                if method == "scram" { try await scramLogin(username: username, password: password) }
                else { try await legacyLogin(username: username, password: password, type: type) }
                if await isLoggedIn() {
                    preferredMethod = method
                    lastLoginMethod = method
                    return
                }
                lastError = RouterError.loginFailed("الراوتر ما أكّد الدخول")
            } catch let e as RouterError {
                lastError = e
                // حظر مؤقت أو أحد ثاني داخل: ما نجرب أكثر عشان ما يطول الحظر
                if case .api(let code) = e, ["108003", "108009", "108010"].contains(code) { throw e }
            } catch {
                lastError = error
            }
            pendingTokens.removeAll()
            _ = try? await getRaw("/html/home.html")
        }
        throw lastError
    }

    private func legacyLogin(username: String, password: String, type: String) async throws {
        let token = try await freshToken()
        let pass: String
        if type == "4" {
            let p1 = Data(sha256Hex(password).utf8).base64EncodedString()
            pass = Data(sha256Hex(username + p1 + token).utf8).base64EncodedString()
        } else {
            pass = Data(password.utf8).base64EncodedString()
        }
        try await post("/api/user/login",
                       "<Username>\(xmlEsc(username))</Username><Password>\(pass)</Password><password_type>\(type)</password_type>",
                       token: token)
    }

    private func scramLogin(username: String, password: String) async throws {
        var nonceBytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, 32, &nonceBytes)
        let firstNonce = nonceBytes.map { String(format: "%02x", $0) }.joined()
        let token = try await freshToken()
        let ch = try await post("/api/user/challenge_login",
                                "<username>\(xmlEsc(username))</username><firstnonce>\(firstNonce)</firstnonce><mode>1</mode>",
                                token: token)
        guard let saltHex = ch["salt"], let itStr = ch["iterations"], let iterations = Int(itStr),
              let serverNonce = ch["servernonce"], let salt = Data(hex: saltHex) else { throw RouterError.badResponse }
        let salted = pbkdf2SHA256(password: password, salt: salt, iterations: iterations, length: 32)
        let clientKey = Data(HMAC<SHA256>.authenticationCode(for: salted, using: SymmetricKey(data: Data("Client Key".utf8))))
        let storedKey = Data(SHA256.hash(data: clientKey))
        let authMsg = "\(firstNonce),\(serverNonce),\(serverNonce)"
        let signature = Data(HMAC<SHA256>.authenticationCode(for: Data(authMsg.utf8), using: SymmetricKey(data: storedKey)))
        let proof = zip(clientKey, signature).map { $0 ^ $1 }.map { String(format: "%02x", $0) }.joined()
        try await post("/api/user/authentication_login",
                       "<clientproof>\(proof)</clientproof><finalnonce>\(serverNonce)</finalnonce>")
    }

    // MARK: - أوامر

    func setBands(lteMaskHex: String, force4G: Bool) async throws {
        let cur = try await getRetrying("/api/net/net-mode")
        var mode = cur["NetworkMode"] ?? "00"
        if force4G { mode = "03" } else if mode == "03" { mode = "00" }
        let nb = cur["NetworkBand"] ?? "3FFFFFFF"
        try await setNetMode(mode: mode, netBand: nb, lteBand: lteMaskHex)
    }

    /// يكتب إعدادات الشبكة ويتأكد إنها انطبقت.
    /// الراوتر ينشغل وهو يبدّل الباند، فممكن يتأخر رده حتى لو نفّذ الأمر.
    /// عشان كذا إذا انتهت المهلة نقرا الإعداد ونتأكد بدال ما نعتبرها فشل.
    func setNetMode(mode: String, netBand: String, lteBand: String) async throws {
        let body = "<NetworkMode>\(mode)</NetworkMode><NetworkBand>\(netBand)</NetworkBand><LTEBand>\(lteBand)</LTEBand>"
        var lastError: Error = RouterError.badResponse
        for attempt in 0..<3 {
            do {
                try await post("/api/net/net-mode", body, token: try await freshToken())
                return
            } catch let e as RouterError {
                throw e                       // رد واضح من الراوتر (مثل رفض) — ما نعيد
            } catch {
                lastError = error             // مهلة أو انقطاع — نتأكد هل انطبق
            }
            try? await Task.sleep(nanoseconds: UInt64(3 + attempt * 2) * 1_000_000_000)
            if let now = try? await getRetrying("/api/net/net-mode"), Self.same(now["LTEBand"], lteBand), now["NetworkMode"] == mode {
                return                        // انطبق رغم تأخر الرد
            }
        }
        throw lastError
    }

    private static func same(_ a: String?, _ b: String) -> Bool {
        guard let a, let x = UInt64(a, radix: 16), let y = UInt64(b, radix: 16) else { return false }
        if y == 0x7FFFFFFFFFFFFFFF { return Fmt.bands(a).count >= 10 || x == y }
        return x == y
    }

    /// GET يعيد المحاولة إذا الراوتر مشغول
    func getRetrying(_ path: String, tries: Int = 4) async throws -> [String: String] {
        var lastError: Error = RouterError.badResponse
        for i in 0..<tries {
            do { return try await get(path) }
            catch let e as RouterError { throw e }
            catch { lastError = error; try? await Task.sleep(nanoseconds: UInt64(2 + i) * 1_000_000_000) }
        }
        throw lastError
    }

    func reboot() async throws {
        try await post("/api/device/control", "<Control>1</Control>", token: try await freshToken())
    }

    // MARK: - أدوات تشفير

    private func sha256Hex(_ s: String) -> String {
        SHA256.hash(data: Data(s.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    private func pbkdf2SHA256(password: String, salt: Data, iterations: Int, length: Int) -> Data {
        var out = [UInt8](repeating: 0, count: length)
        let pw = Array(password.utf8)
        salt.withUnsafeBytes { saltPtr in
            _ = CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2),
                                     password, pw.count,
                                     saltPtr.bindMemory(to: UInt8.self).baseAddress, salt.count,
                                     CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                                     UInt32(iterations), &out, length)
        }
        return Data(out)
    }

    private func xmlEsc(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;")
    }
}

extension Data {
    init?(hex: String) {
        var bytes = [UInt8]()
        var idx = hex.startIndex
        while idx < hex.endIndex {
            let next = hex.index(idx, offsetBy: 2, limitedBy: hex.endIndex) ?? hex.endIndex
            guard let b = UInt8(hex[idx..<next], radix: 16) else { return nil }
            bytes.append(b)
            idx = next
        }
        self.init(bytes)
    }
}
