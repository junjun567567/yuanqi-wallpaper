//
//  WallpaperStore.swift
//  元气壁纸 iOS
//
//  列表状态机：分类切换、分页加载、下拉刷新。
//  分页逻辑对齐 Python 版：到底停、已在加载就不重入、同页去重。
//

import Foundation
import SwiftUI

@MainActor
final class WallpaperStore: ObservableObject {

    @Published private(set) var items: [Wallpaper] = []
    @Published private(set) var isLoading = false
    @Published private(set) var isLoadingMore = false
    @Published private(set) var hasMore = true
    @Published var errorMessage: String?

    @Published var category: WallpaperCategory = WallpaperCategory.defaultCategory {
        didSet {
            guard oldValue != category else { return }
            Task { await reload() }
        }
    }

    @Published var quality: Quality =
        Quality(rawValue: UserDefaults.standard.string(forKey: Quality.storageKey) ?? "4k") ?? .uhd4k {
        didSet { UserDefaults.standard.set(quality.rawValue, forKey: Quality.storageKey) }
    }

    private var page = 0
    private let api = YuanqiAPI.shared

    // MARK: - 加载

    func reload() async {
        page = 0
        hasMore = true
        items = []
        errorMessage = nil
        await loadNext()
    }

    func loadMoreIfNeeded(current: Wallpaper) {
        guard let idx = items.firstIndex(of: current) else { return }
        if idx >= items.count - 4 {
            Task { await loadNext() }
        }
    }

    func loadNext() async {
        guard !isLoading, !isLoadingMore, hasMore else { return }

        let first = items.isEmpty
        if first { isLoading = true } else { isLoadingMore = true }
        defer {
            isLoading = false
            isLoadingMore = false
        }

        let next = page + 1
        do {
            let result = try await api.fetchList(category: category.id, page: next)
            page = next

            var seen = Set(items.map(\.wid))
            var added = 0
            for w in result.items where !seen.contains(w.wid) {
                seen.insert(w.wid)
                items.append(w)
                added += 1
            }

            if let maxPage = result.totalPages, next >= maxPage {
                hasMore = false
            } else if added == 0 {
                hasMore = false
            }
        } catch {
            if (error as? URLError)?.code == .cancelled { return }
            errorMessage = error.localizedDescription
            hasMore = false
        }
    }
}
