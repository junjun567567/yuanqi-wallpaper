//
//  YuanqiParser.swift
//  元气壁纸 iOS
//
//  页面 → 模型。两种列表形态：
//    * /dn/{cat}/p{n}/  扁平 imgList，可翻页
//    * /dn/d/           落地页，wallpaperList 是 8 个 {name, list} 版块
//  详情页是 videoData:{...}。
//

import Foundation

enum ParseError: LocalizedError {
    case noPayload
    case noVideoData
    case badPage

    var errorDescription: String? {
        switch self {
        case .noPayload: return "页面里没有 __NUXT__ 载荷"
        case .noVideoData: return "载荷里没有 videoData"
        case .badPage: return "页面结构异常"
        }
    }
}

enum YuanqiParser {

    // MARK: - 字段映射

    static func wallpaper(from m: [String: JSLiteral]) -> Wallpaper? {
        guard let wid = m["wid"]?.asInt else { return nil }
        guard let md5 = m["md5"]?.asString, !md5.isEmpty else { return nil }

        return Wallpaper(
            wid: wid,
            name: m["wname"]?.asString ?? "壁纸 \(wid)",
            format: m["format"]?.asString ?? "mp4",
            resolution: m["resolution"]?.asString,
            duration: m["duration"]?.asDouble,
            fileSize: m["size"]?.asDouble,
            authorName: m["author_name"]?.asString,
            downloadCount: m["download_count"]?.asInt,
            createTime: m["create_time"]?.asInt,
            md5: md5,
            md5_2k: m["md5_2k"]?.asString,
            md5_1920: m["md5_1920"]?.asString,
            video: m["video"]?.asString,
            video_2k: m["video_2k"]?.asString,
            video_1920: m["video_1920"]?.asString,
            previewGif: m["preview_gif"]?.asString,
            previewJpgMid: m["preview_jpg_mid"]?.asString,
            previewJpg: m["preview_jpg"]?.asString,
            previewVideo: m["preview_video"]?.asString,
            categoryId: m["cate_id"]?.asInt,
            encryptType: m["encrypt_type"]?.asInt ?? (m["video"]?.asString?.contains("/live/") == true ? 1 : 0),
            price: m["price"]?.asInt,
            hot: m["hot"]?.asDouble
        )
    }

    // MARK: - 列表

    static func parseList(html: String) throws -> WallpaperPage {
        guard let page = NuxtPage(html: html) else { throw ParseError.noPayload }

        var pageNo: Int?
        var totalPages: Int?
        var total: Int?

        pageNo = page.index(of: "page:").flatMap { readNumber(page.chars, from: $0 + 5) }
        totalPages = page.index(of: "maxPage:").flatMap { readNumber(page.chars, from: $0 + 8) }
        total = page.index(of: "total:").flatMap { readNumber(page.chars, from: $0 + 6) }

        // 形态一：扁平 imgList
        if let ranges = page.array("imgList") {
            let items = page.objects(in: ranges).compactMap { wallpaper(from: $0) }
            if !items.isEmpty {
                return WallpaperPage(items: items, page: pageNo, totalPages: totalPages, total: total)
            }
        }

        // 形态二：落地页各版块，拉平去重
        var merged: [Wallpaper] = []
        var seen = Set<Int>()
        var sections: [String] = []

        if let sectionRanges = page.array("wallpaperList") {
            for sr in sectionRanges {
                let rr = JSLiteralParser.trim(page.chars, sr)
                guard rr.lowerBound < rr.upperBound, page.chars[rr.lowerBound] == "{" else { continue }

                var name = "推荐"
                if let nameAt = JSLiteralParser.firstIndex(page.chars, of: "name:", in: rr) {
                    var v = nameAt + 5
                    while v < rr.upperBound, page.chars[v].isWhitespace { v += 1 }
                    if v < rr.upperBound, page.chars[v] == "\"" {
                        var e = v + 1
                        while e < rr.upperBound, page.chars[e] != "\"" { e += 1 }
                        name = JSLiteralParser.unescape(String(page.chars[(v + 1)..<min(e, rr.upperBound)]))
                    } else {
                        var e = v
                        while e < rr.upperBound, JSLiteralParser.isIdentBody(page.chars[e]) { e += 1 }
                        let ref = String(page.chars[v..<e])
                        if let real = page.refs[ref]?.asString { name = real }
                    }
                }

                guard let listAt = JSLiteralParser.firstIndex(page.chars, of: "list:[", in: rr) else { continue }
                let lb = listAt + 5
                guard let g = JSLiteralParser.group(page.chars, from: lb), g.upperBound - g.lowerBound > 2 else { continue }
                let elems = JSLiteralParser.splitTopLevel(page.chars, (g.lowerBound + 1)..<(g.upperBound - 1))
                let items = page.objects(in: elems).compactMap { wallpaper(from: $0) }
                if !items.isEmpty { sections.append("\(name)(\(items.count))") }

                for w in items where !seen.contains(w.wid) {
                    seen.insert(w.wid)
                    merged.append(w)
                }
            }
        }

        guard !merged.isEmpty else { throw ParseError.badPage }
        return WallpaperPage(items: merged, page: pageNo, totalPages: totalPages, total: total, sectionNames: sections)
    }

    // MARK: - 详情

    static func parseDetail(html: String) throws -> Wallpaper {
        guard let page = NuxtPage(html: html) else { throw ParseError.noPayload }
        guard let dict = page.object("videoData") else { throw ParseError.noVideoData }

        guard var w = wallpaper(from: dict) else {
            throw ParseError.badPage
        }
        if w.name.isEmpty || w.name == "壁纸 \(w.wid)" {
            if let title = firstTitle(html) {
                w.name = title
            }
        }
        if dict["encrypt_type"] == nil {
            w.encryptType = html.contains("/live/") ? 1 : 0
        }
        return w
    }

    static func firstTitle(_ html: String) -> String? {
        guard let a = html.range(of: "<title>"),
              let b = html.range(of: "</title>", range: a.upperBound..<html.endIndex) else { return nil }
        var name = String(html[a.upperBound..<b.lowerBound])
        for junk in ["_电脑动态壁纸_元气壁纸", "_电脑壁纸_元气壁纸", "_动态壁纸_元气壁纸",
                     "电脑动态壁纸", "电脑壁纸", "动态壁纸", "元气壁纸"] {
            name = name.replacingOccurrences(of: junk, with: "")
        }
        name = name.trimmingCharacters(in: CharacterSet(charactersIn: "_- |·"))
        return name.isEmpty ? nil : name
    }

    // MARK: - 小工具

    /// 从 `page:3` 这类位置读一个整数（支持裸数字和 IIFE 形参）。
    private static func readNumber(_ c: [Character], from start: Int) -> Int? {
        var i = start
        while i < c.count, c[i].isWhitespace { i += 1 }
        guard i < c.count else { return nil }

        if c[i] == "-" || c[i].isNumber {
            var e = i
            if c[e] == "-" { e += 1 }
            while e < c.count, c[e].isNumber { e += 1 }
            return Int(String(c[i..<e]))
        }
        if JSLiteralParser.isIdentStart(c[i]) {
            var e = i + 1
            while e < c.count, JSLiteralParser.isIdentBody(c[e]) { e += 1 }
            return Int(String(c[i..<e]))   // 形参名本身是数字的情况极少，直接失败
        }
        return nil
    }
}
