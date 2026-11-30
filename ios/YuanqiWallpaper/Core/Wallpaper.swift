//
//  Wallpaper.swift
//  元气壁纸 iOS
//
//  数据模型：站点字段 → Swift 结构体。字段名沿用站点原始 key，方便对照 Python 版。
//

import Foundation

// MARK: - 分类

struct WallpaperCategory: Identifiable, Hashable {
    let id: String       // 站点 slug，空串代表动态总榜
    let name: String

    static let all: [WallpaperCategory] = [
        .init(id: "", name: "动态总榜"),
        .init(id: "c1d", name: "风景"),
        .init(id: "c2d", name: "动漫"),
        .init(id: "c3d", name: "美女"),
        .init(id: "c4d", name: "游戏"),
        .init(id: "c6d", name: "动物"),
        .init(id: "c10d", name: "小清新"),
        .init(id: "c11d", name: "其他"),
    ]

    static let defaultCategory = WallpaperCategory.all[0]
}

// MARK: - 画质

enum Quality: String, CaseIterable, Identifiable, Codable {
    case uhd4k = "4k"
    case qhd2k = "2k"
    case fhd1080 = "1080"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .uhd4k: return "4K 原片"
        case .qhd2k: return "2K"
        case .fhd1080: return "1080P"
        }
    }

    var short: String {
        switch self {
        case .uhd4k: return "4K"
        case .qhd2k: return "2K"
        case .fhd1080: return "1080P"
        }
    }

    /// 降级顺序：要 4K 没 4K 就退 2K，再退 1080P
    var fallbackChain: [Quality] {
        switch self {
        case .uhd4k: return [.uhd4k, .qhd2k, .fhd1080]
        case .qhd2k: return [.qhd2k, .uhd4k, .fhd1080]
        case .fhd1080: return [.fhd1080, .qhd2k, .uhd4k]
        }
    }

    static let storageKey = "yuanqi.quality"
}

// MARK: - 壁纸

struct Wallpaper: Identifiable, Hashable {

    // 基础
    var wid: Int
    var name: String
    var format: String          // mp4 / scene ...
    var resolution: String? = nil
    var duration: Double? = nil
    var fileSize: Double? = nil // MB
    var authorName: String? = nil
    var downloadCount: Int? = nil
    var createTime: Int? = nil

    // 各画质 hash
    var md5: String? = nil
    var md5_2k: String? = nil
    var md5_1920: String? = nil

    // 各画质完整直链（缺失时用 hash 推导）
    var video: String? = nil
    var video_2k: String? = nil
    var video_1920: String? = nil

    // 预览
    var previewGif: String? = nil     // 动图 webp
    var previewJpgMid: String? = nil  // 静态缩略图
    var previewJpg: String? = nil
    var previewVideo: String? = nil

    var categoryId: Int? = nil
    var encryptType: Int = 0
    var price: Int? = nil
    var hot: Double? = nil

    var id: Int { wid }

    var isScene: Bool { format.lowercased() == "scene" }

    /// 卡片摘要：3840×2160 · 14s · 28MB
    var summary: String {
        var bits: [String] = []
        if let res = resolution, !res.isEmpty {
            bits.append(res.replacingOccurrences(of: "*", with: "×"))
        }
        if let d = duration, d > 0 {
            bits.append("\(Int(d))s")
        }
        if let s = fileSize, s > 0 {
            bits.append(String(format: "%.0fMB", s))
        }
        return bits.joined(separator: " · ")
    }

    // MARK: 质量解析

    func hash(for quality: Quality) -> String? {
        let raw: String?
        switch quality {
        case .uhd4k: raw = md5
        case .qhd2k: raw = md5_2k
        case .fhd1080: raw = md5_1920
        }
        if let h = raw, h.count >= 16 { return h }
        return Self.hashFromURL(url(for: quality))
    }

    func url(for quality: Quality) -> String? {
        switch quality {
        case .uhd4k: return video
        case .qhd2k: return video_2k
        case .fhd1080: return video_1920
        }
    }

    /// 从 `.../live/<hash>.mp4` 里抠出 hash
    static func hashFromURL(_ u: String?) -> String? {
        guard let u, u.hasPrefix("http") else { return nil }
        guard let tail = u.split(separator: "/").last else { return nil }
        let h = tail.split(separator: ".").first.map(String.init) ?? ""
        return h.count >= 16 ? h : nil
    }
}

// MARK: - 分页结果

struct WallpaperPage {
    var items: [Wallpaper]
    var page: Int?
    var totalPages: Int?
    var total: Int?
    var sectionNames: [String] = []
}

// MARK: - 下载状态

enum DownloadStatus: String {
    case ok          // 原画质
    case degraded    // 降级了
    case preview     // 退到预览片
    case scene       // 3D 场景包
    case skipped     // 已存在
    case failed

    var text: String {
        switch self {
        case .ok: return "完成"
        case .degraded: return "已降级"
        case .preview: return "预览片"
        case .scene: return "场景包"
        case .skipped: return "已存在"
        case .failed: return "失败"
        }
    }
}

struct DownloadResult {
    var url: URL?
    var status: DownloadStatus
    var message: String? = nil
    var actualQuality: Quality? = nil
    var bytes: Int64 = 0
}

// MARK: - 进度

struct DownloadProgress {
    var received: Int64
    var total: Int64

    var fraction: Double {
        guard total > 0 else { return 0 }
        return min(Double(received) / Double(total), 1)
    }

    var text: String {
        if total > 0 {
            return "\(Self.size(received)) / \(Self.size(total))"
        }
        return Self.size(received)
    }

    static func size(_ n: Int64) -> String {
        let d = Double(n)
        if d < 1024 { return "\(Int(d)) B" }
        if d < 1024 * 1024 { return String(format: "%.0f KB", d / 1024) }
        if d < 1024 * 1024 * 1024 { return String(format: "%.1f MB", d / 1048576) }
        return String(format: "%.2f GB", d / 1073741824)
    }
}
