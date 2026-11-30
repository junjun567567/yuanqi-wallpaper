//
//  YuanqiAPI.swift
//  元气壁纸 iOS
//
//  站点访问层。对应 Python 版的 http_get / fetch_list / fetch_detail。
//  注意 iOS 侧的差异：
//    * 站点返回 gzip 时 URLSession 会自动解，不用手动处理
//    * 分类页 /dn/{slug}/ ，落地页 /dn/d/
//    * 详情页 /dn/pd{wid}.html
//

import Foundation

enum YuanqiError: LocalizedError {
    case http(Int, String)
    case network(String)
    case parse(String)

    var errorDescription: String? {
        switch self {
        case .http(let code, let url): return "HTTP \(code): \(url)"
        case .network(let m): return "网络错误: \(m)"
        case .parse(let m): return "解析失败: \(m)"
        }
    }
}

final class YuanqiAPI {

    static let shared = YuanqiAPI()

    static let base = "https://bizhi.cheetahfun.com"

    /// 三个 CDN，按顺序尝试
    static let cdnHosts = [
        "https://img-baofun.zhhainiao.com",
        "https://mobile-img-baofun.zhhainiao.com",
        "https://cdn-img-wallpaper.yuanqidesk3.com",
    ]

    static let livePath = "/pcwallpaper_ugc/live/%@.mp4"
    static let previewPath = "/pcwallpaper_ugc/preview/%@_preview.mp4"
    static let scenePath = "/pcwallpaper_ugc/scene/%@.zwb"

    static let userAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"

    private let session: URLSession

    init() {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 40
        cfg.timeoutIntervalForResource = 600
        cfg.requestCachePolicy = .reloadIgnoringLocalCacheData
        cfg.httpAdditionalHeaders = [
            "User-Agent": Self.userAgent,
            "Accept": "text/html,application/json,image/webp,*/*;q=0.8",
            "Accept-Language": "zh-CN,zh;q=0.9",
            "Referer": Self.base + "/",
        ]
        self.session = URLSession(configuration: cfg)
    }

    // MARK: - 页面地址

    func listURL(category: String, page: Int) -> URL {
        var s: String
        if category.isEmpty || category == "d" {
            s = page <= 1 ? "\(Self.base)/dn/d/" : "\(Self.base)/dn/d/p\(page)/"
        } else {
            s = page <= 1 ? "\(Self.base)/dn/\(category)/" : "\(Self.base)/dn/\(category)/p\(page)/"
        }
        return URL(string: s)!
    }

    func detailURL(wid: Int) -> URL {
        URL(string: "\(Self.base)/dn/pd\(wid).html")!
    }

    // MARK: - 拉取

    func fetchList(category: String, page: Int) async throws -> WallpaperPage {
        let html = try await text(from: listURL(category: category, page: page))
        do {
            return try YuanqiParser.parseList(html: html)
        } catch {
            throw YuanqiError.parse(error.localizedDescription)
        }
    }

    func fetchDetail(wid: Int) async throws -> Wallpaper {
        let html = try await text(from: detailURL(wid: wid))
        do {
            var w = try YuanqiParser.parseDetail(html: html)
            if w.wid == 0 { w.wid = wid }
            return w
        } catch {
            throw YuanqiError.parse(error.localizedDescription)
        }
    }

    private func text(from url: URL) async throws -> String {
        let data = try await data(from: url)
        if let s = String(data: data, encoding: .utf8) { return s }
        throw YuanqiError.parse("响应不是 UTF-8")
    }

    func data(from url: URL, retries: Int = 3) async throws -> Data {
        var lastError: Error?
        for attempt in 0..<max(retries, 1) {
            do {
                let (data, resp) = try await session.data(from: url)
                if let http = resp as? HTTPURLResponse, http.statusCode >= 400 {
                    if [403, 429, 500, 502, 503, 504].contains(http.statusCode) {
                        try await backoff(attempt)
                        continue
                    }
                    throw YuanqiError.http(http.statusCode, url.absoluteString)
                }
                return data
            } catch let e as YuanqiError {
                throw e
            } catch let e {
                lastError = e
                if attempt < retries - 1 {
                    try? await backoff(attempt)
                    continue
                }
            }
        }
        throw YuanqiError.network(lastError?.localizedDescription ?? "unknown")
    }

    // MARK: - 直链推导

    /// 指定画质的候选直链；缺 hash 时用 video_* 完整地址兜底。
    static func mediaURLs(for w: Wallpaper, quality: Quality) -> [URL] {
        var hash = w.hash(for: quality)
        if hash == nil {
            hash = Wallpaper.hashFromURL(w.url(for: .uhd4k))
                ?? Wallpaper.hashFromURL(w.url(for: .fhd1080))
        }
        guard let h = hash else { return [] }
        return cdnHosts.compactMap { URL(string: $0 + String(format: livePath, h)) }
    }

    /// 按降级顺序挑第一个有地址的画质。
    static func bestQuality(for w: Wallpaper, want: Quality) -> (quality: Quality, urls: [URL])? {
        for q in want.fallbackChain {
            let urls = mediaURLs(for: w, quality: q)
            if !urls.isEmpty { return (q, urls) }
        }
        return nil
    }

    /// 卡片缩略图：优先静态 jpg，动图走 anim。
    static func thumbnailURL(for w: Wallpaper, animated: Bool = false) -> URL? {
        if animated {
            if let g = w.previewGif, let u = URL(string: g) { return u }
            if let h = w.md5 { return URL(string: cdnHosts[0] + "/pcwallpaper_ugc/preview/\(h)_preview.webp") }
            return nil
        }
        for s in [w.previewJpgMid, w.previewJpg] {
            if let s, let u = URL(string: s) { return u }
        }
        if let h = w.md5 {
            return URL(string: cdnHosts[0] + "/pcwallpaper_ugc/preview/\(h)_preview.jpg")
        }
        return nil
    }

    static func previewVideoURL(for w: Wallpaper) -> URL? {
        if let p = w.previewVideo, let u = URL(string: p) { return u }
        if let h = w.md5 { return URL(string: cdnHosts[0] + String(format: previewPath, h)) }
        return nil
    }

    static func sceneURL(for w: Wallpaper) -> URL? {
        if let v = w.video, v.contains("/scene/"), let u = URL(string: v) { return u }
        if let h = w.md5 { return URL(string: cdnHosts[0] + String(format: scenePath, h)) }
        return nil
    }

    // MARK: - 工具

    private func backoff(_ attempt: Int) async throws {
        let seconds = min(pow(2.0, Double(attempt)) + Double.random(in: 0...1), 20)
        try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
    }
}
