//
//  ContentView.swift
//  元气壁纸 iOS
//
//  主界面：顶部标题 + 画质选择；分类横向胶囊；下方自适应网格卡片墙。
//  对应桌面版的卡片墙 + 无限滚动。
//

import SwiftUI

struct ContentView: View {

    @EnvironmentObject private var store: WallpaperStore
    @State private var selected: Wallpaper?
    @State private var showSettings = false

    private let columns = [
        GridItem(.adaptive(minimum: 150, maximum: 260), spacing: 12)
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 14, pinnedViews: []) {
                    categoryBar
                    grid
                    footer
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 24)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("元气壁纸")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    qualityMenu
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        showSettings = true
                    } label: {
                        Image(systemName: "gearshape")
                    }
                }
            }
            .refreshable {
                await store.reload()
            }
            .task {
                if store.items.isEmpty { await store.reload() }
            }
            .sheet(item: $selected) { w in
                DetailView(wallpaper: w)
                    .environmentObject(store)
            }
            .sheet(isPresented: $showSettings) {
                SettingsView()
                    .environmentObject(store)
            }
            .alert("加载失败", isPresented: Binding(
                get: { store.errorMessage != nil },
                set: { if !$0 { store.errorMessage = nil } }
            )) {
                Button("重试") { Task { await store.reload() } }
                Button("关闭", role: .cancel) { store.errorMessage = nil }
            } message: {
                Text(store.errorMessage ?? "")
            }
        }
    }

    // MARK: - 分类

    private var categoryBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(WallpaperCategory.all) { cat in
                    let active = cat == store.category
                    Button {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            store.category = cat
                        }
                    } label: {
                        Text(cat.name)
                            .font(.system(size: 14, weight: active ? .semibold : .regular))
                            .foregroundStyle(active ? Color.white : Color.primary)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(
                                Capsule().fill(active
                                    ? AnyShapeStyle(Color.accentColor)
                                    : AnyShapeStyle(Color(uiColor: .secondarySystemGroupedBackground)))
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 2)
        }
    }

    // MARK: - 画质

    private var qualityMenu: some View {
        Menu {
            ForEach(Quality.allCases) { q in
                Button {
                    store.quality = q
                } label: {
                    if q == store.quality {
                        Label(q.label, systemImage: "checkmark")
                    } else {
                        Text(q.label)
                    }
                }
            }
        } label: {
            HStack(spacing: 3) {
                Image(systemName: "arrow.down.circle")
                Text(store.quality.short).font(.system(size: 13, weight: .medium))
            }
        }
    }

    // MARK: - 网格

    private var grid: some View {
        LazyVGrid(columns: columns, spacing: 12) {
            ForEach(store.items) { w in
                WallpaperCard(wallpaper: w)
                    .onTapGesture { selected = w }
                    .onAppear { store.loadMoreIfNeeded(current: w) }
            }
        }
    }

    // MARK: - 底部

    @ViewBuilder
    private var footer: some View {
        if store.isLoading || store.isLoadingMore {
            HStack(spacing: 8) {
                ProgressView()
                Text("加载中…").font(.footnote).foregroundStyle(.secondary)
            }
            .padding(.vertical, 18)
        } else if !store.hasMore && !store.items.isEmpty {
            Text("没有更多了 · 共 \(store.items.count) 张")
                .font(.footnote)
                .foregroundStyle(.tertiary)
                .padding(.vertical, 18)
        }
    }
}
