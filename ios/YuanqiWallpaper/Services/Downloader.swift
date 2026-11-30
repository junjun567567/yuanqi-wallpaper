//
//  Downloader.swift
//  元气壁纸 iOS
//
//  下载 + 解密 + 落盘。对应 Python 版 download()：
//    1. 按降级顺序挑画质，多 CDN 轮流试
//    2. 数据不是明文 MP4 就做 16 字节循环 XOR 还原
//    3. 还原后 box 链仍不通 → 退回预览片
//    4. 存到 Documents/Yuanqi，再按需写相册
//
//  用 URLSessionDownloadTask + delegate 拿真实字节进度；
//  所有 @Published 只在主线程写，方法本身异步、不绑定 actor。
//

import Foundation
import Combine
import Photos

final class Downloader: NSObject, ObservableObject {

    static let shared = Downloader()

    /// wid → 当前进度
    @Published private(set) var active: [Int: DownloadProgress] = [:]
    /// wid → 最近一次结果
    @Published private(set) var results: [Int: DownloadResult] = [:]

    private lazy var session: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 60
        cfg.timeoutIntervalForResource = 900
        cfg.httpAdditionalHeaders = [
            "User-Agent": YuanqiAPI.userAgent,
            "Accept": "*/*",
            "Referer": YuanqiAPI.base + "/",
        ]
        return URLSession(configuration: cfg, delegate: self, delegateQueue: nil)
    }()

    /// taskIdentifier → 等待中的任务
    private struct Pending {
        let wid: Int
        let continuation: CheckedContinuation<Data, Error>
    }
    private var pending: [Int: Pending] = [:]
    private let lock = NSLock()

    private override init() { super.init() }

    // MARK: - 目录

    static var downloadDir: URL {
        let base = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("Yuanqi", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static func fileName(for w: Wallpaper, quality: Quality, ext: String) -> String {
        let cleaned = w.name
            .components(separatedBy: CharacterSet(charactersIn: "\\/:*?\"<>|\r\n\t"))
            .joined(separator: "_")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let head = cleaned.isEmpty ? "wid\(w.wid)" : String(cleaned.prefix(70))
        return "\(head)_\(w.wid)_\(quality.rawValue).\(ext)"
    }

    // MARK: - 查询

    func localURL(for w: Wallpaper, quality: Quality) -> URL? {
        let ext = w.isScene ? "zwb" : "mp4"
        let url = Self.downloadDir.appendingPathComponent(Self.fileName(for: w, quality: quality, ext: ext))
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        return size > 1024 ? url : nil
    }

    func progress(for wid: Int) -> DownloadProgress? { active[wid] }
    func result(for wid: Int) -> DownloadResult? { results[wid] }
    func isDownloading(_ wid: Int) -> Bool { active[wid] != nil }

    // MARK: - 入口

    @discardableResult
    func download(_ w: Wallpaper, quality: Quality, toPhotoLibrary: Bool = true) async -> DownloadResult {
        if let existing = localURL(for: w, quality: quality) {
            let r = DownloadResult(url: existing, status: .skipped,
                                   message: "文件已存在", actualQuality: quality)
            await setResult(r, for: w.wid)
            if toPhotoLibrary { await saveToPhotoLibrary(existing) }
            return r
        }

        await begin(w.wid)
        let result = await perform(w, quality: quality)
        await finish(w.wid, result)

        if let url = result.url, toPhotoLibrary, result.status != .failed {
            await saveToPhotoLibrary(url)
        }
        return result
    }

    private func perform(_ w: Wallpaper, quality: Quality) async -> DownloadResult {
        // 3D 场景包：ZIP，原样存
        if w.isScene {
            guard let u = YuanqiAPI.sceneURL(for: w) else {
                return DownloadResult(url: nil, status: .failed, message: "scene 缺少地址")
            }
            do {
                let data = try await fetch(u, wid: w.wid)
                let out = Self.downloadDir.appendingPathComponent(
                    Self.fileName(for: w, quality: quality, ext: "zwb"))
                try data.write(to: out, options: .atomic)
                return DownloadResult(url: out, status: .scene, message: nil,
                                      actualQuality: quality, bytes: Int64(data.count))
            } catch {
                return DownloadResult(url: nil, status: .failed, message: error.localizedDescription)
            }
        }

        guard let choice = YuanqiAPI.bestQuality(for: w, want: quality) else {
            return DownloadResult(url: nil, status: .failed, message: "缺少资源 hash")
        }

        var payload: Data?
        var lastError: Error?
        for u in choice.urls {
            do {
                payload = try await fetch(u, wid: w.wid)
                break
            } catch {
                lastError = error
            }
        }
        guard var data = payload else {
            return DownloadResult(url: nil, status: .failed,
                                  message: lastError?.localizedDescription ?? "所有 CDN 都失败")
        }

        var status: DownloadStatus = choice.quality == quality ? .ok : .degraded
        if let normalized = MediaCrypto.normalized(data) {
            data = normalized.data
        } else if let pv = YuanqiAPI.previewVideoURL(for: w),
                  let preview = try? await fetch(pv, wid: w.wid) {
            data = preview
            status = .preview
        } else {
            return DownloadResult(url: nil, status: .failed, message: "解密失败且无预览片可用")
        }

        let out = Self.downloadDir.appendingPathComponent(
            Self.fileName(for: w, quality: choice.quality, ext: "mp4"))
        do {
            try data.write(to: out, options: .atomic)
        } catch {
            return DownloadResult(url: nil, status: .failed, message: error.localizedDescription)
        }
        return DownloadResult(url: out, status: status, message: nil,
                              actualQuality: choice.quality, bytes: Int64(data.count))
    }

    // MARK: - 单文件下载（带进度）

    private func fetch(_ url: URL, wid: Int) async throws -> Data {
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Data, Error>) in
            let task = session.downloadTask(with: url)
            lock.lock()
            pending[task.taskIdentifier] = Pending(wid: wid, continuation: cont)
            lock.unlock()
            task.resume()
        }
    }

    // MARK: - 主线程状态写入

    private func begin(_ wid: Int) async {
        await MainActor.run {
            self.active[wid] = DownloadProgress(received: 0, total: 0)
            self.results[wid] = nil
        }
    }

    private func finish(_ wid: Int, _ result: DownloadResult) async {
        await MainActor.run {
            self.results[wid] = result
            self.active[wid] = nil
        }
    }

    private func setResult(_ result: DownloadResult, for wid: Int) async {
        await MainActor.run { self.results[wid] = result }
    }

    // MARK: - 相册

    func saveToPhotoLibrary(_ url: URL) async {
        guard url.pathExtension.lowercased() == "mp4" else { return }
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else { return }
        do {
            try await PHPhotoLibrary.shared().performChanges {
                let req = PHAssetCreationRequest.forAsset()
                let opts = PHAssetResourceCreationOptions()
                opts.shouldMoveFile = false
                req.addResource(with: .video, fileURL: url, options: opts)
            }
        } catch {
            // 相册写入失败不影响本地文件
        }
    }

    // MARK: - 清理

    func clearAll() {
        let dir = Self.downloadDir
        if let files = try? FileManager.default.contentsOfDirectory(at: dir,
                                                                   includingPropertiesForKeys: nil) {
            for f in files { try? FileManager.default.removeItem(at: f) }
        }
        results = [:]
        active = [:]
    }

    func delete(_ w: Wallpaper, quality: Quality) {
        if let url = localURL(for: w, quality: quality) {
            try? FileManager.default.removeItem(at: url)
        }
        results[w.wid] = nil
    }
}

// MARK: - URLSession 回调

extension Downloader: URLSessionDownloadDelegate {

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                    didWriteData bytesWritten: Int64,
                    totalBytesWritten: Int64,
                    totalBytesExpectedToWrite: Int64) {
        lock.lock()
        let wid = pending[downloadTask.taskIdentifier]?.wid
        lock.unlock()
        guard let wid else { return }

        let snap = DownloadProgress(received: totalBytesWritten,
                                    total: totalBytesExpectedToWrite)
        DispatchQueue.main.async {
            self.active[wid] = snap
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                    didFinishDownloadingTo location: URL) {
        lock.lock()
        let entry = pending.removeValue(forKey: downloadTask.taskIdentifier)
        lock.unlock()
        guard let entry else { return }

        // 回调返回后临时文件即被删除，必须在这里读完
        if let http = downloadTask.response as? HTTPURLResponse, http.statusCode >= 400 {
            entry.continuation.resume(
                throwing: YuanqiError.http(http.statusCode, downloadTask.originalRequest?.url?.absoluteString ?? ""))
            return
        }
        // 回调返回后临时文件即被删除，必须在这里读完，
        // 且不能用 mappedIfSafe —— 映射会把文件句柄留在已删除的 inode 上
        do {
            let data = try Data(contentsOf: location)
            entry.continuation.resume(returning: data)
        } catch {
            entry.continuation.resume(throwing: YuanqiError.network(error.localizedDescription))
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask,
                    didCompleteWithError error: Error?) {
        guard let error else { return }
        lock.lock()
        let entry = pending.removeValue(forKey: task.taskIdentifier)
        lock.unlock()
        entry?.continuation.resume(throwing: error)
    }
}
