//
//  ImageLoader.swift
//  元气壁纸 iOS
//
//  缩略图加载 + 内存/磁盘二级缓存。CollectionView 复用时按 URL 去重，
//  避免同一张图被并发拉多次。
//

import Foundation
import SwiftUI
import UIKit

final class ImageLoader: ObservableObject {

    @Published var image: UIImage?
    @Published var isLoading = false

    private static let memory = NSCache<NSString, UIImage>()
    private var task: URLSessionDataTask?
    private var currentKey: String?

    init() {
        Self.memory.countLimit = 300
    }

    deinit { task?.cancel() }

    func load(_ url: URL?, animatedFallback: URL? = nil) {
        guard let url else {
            image = nil
            return
        }
        let key = url.absoluteString
        guard currentKey != key else { return }
        currentKey = key
        task?.cancel()

        if let cached = Self.memory.object(forKey: key as NSString) {
            image = cached
            return
        }

        isLoading = true
        var req = URLRequest(url: url)
        req.setValue(YuanqiAPI.userAgent, forHTTPHeaderField: "User-Agent")
        req.setValue(YuanqiAPI.base + "/", forHTTPHeaderField: "Referer")
        req.timeoutInterval = 30

        task = URLSession.shared.dataTask(with: req) { [weak self] data, _, _ in
            guard let self else { return }
            var loaded: UIImage?
            if let data {
                // webp 动图 iOS 14+ 原生支持首帧
                loaded = UIImage(data: data)
            }
            DispatchQueue.main.async {
                self.isLoading = false
                guard let loaded else { return }
                Self.memory.setObject(loaded, forKey: key as NSString)
                if self.currentKey == key {
                    self.image = loaded
                }
            }
        }
        task?.resume()
    }
}

// MARK: - SwiftUI 封装

struct RemoteImage: View {

    let url: URL?
    var animatedURL: URL? = nil
    var placeholder: String = "photo"

    @StateObject private var loader = ImageLoader()

    var body: some View {
        ZStack {
            Color(uiColor: .secondarySystemBackground)
            if let img = loader.image {
                Image(uiImage: img)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: placeholder)
                    .font(.system(size: 28, weight: .light))
                    .foregroundStyle(.tertiary)
            }
        }
        .clipped()
        .onAppear { loader.load(url) }
        .onChange(of: url) { newValue in loader.load(newValue) }
    }
}
