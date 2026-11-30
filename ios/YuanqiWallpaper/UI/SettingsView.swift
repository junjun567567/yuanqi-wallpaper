//
//  SettingsView.swift
//  元气壁纸 iOS
//
//  设置页：下载目录概况、清空本地、并发提示、关于。
//

import SwiftUI

struct SettingsView: View {

    @EnvironmentObject private var store: WallpaperStore
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var downloader = Downloader.shared

    @State private var showClearAlert = false
    @State private var files: [FileItem] = []

    struct FileItem: Identifiable {
        let id = UUID()
        let url: URL
        let size: Int64
        var name: String { url.lastPathComponent }
    }

    var body: some View {
        NavigationStack {
            List {
                Section("下载偏好") {
                    Picker("默认画质", selection: $store.quality) {
                        ForEach(Quality.allCases) { q in
                            Text(q.label).tag(q)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                Section("本地文件") {
                    HStack {
                        Text("文件数")
                        Spacer()
                        Text("\(files.count)").foregroundStyle(.secondary)
                    }
                    HStack {
                        Text("占用空间")
                        Spacer()
                        Text(DownloadProgress.size(files.reduce(Int64(0)) { $0 + $1.size }))
                            .foregroundStyle(.secondary)
                    }
                    if files.isEmpty {
                        Text("暂无下载").font(.footnote).foregroundStyle(.tertiary)
                    }
                    ForEach(files.prefix(30)) { f in
                        HStack {
                            Text(f.name).font(.system(size: 12)).lineLimit(1)
                            Spacer()
                            Text(DownloadProgress.size(f.size))
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                    }
                    Button("清空全部", role: .destructive) {
                        showClearAlert = true
                    }
                }

                Section("关于") {
                    LabeledContent("版本", value: "1.0.0")
                    LabeledContent("数据源", value: "bizhi.cheetahfun.com")
                    Text("壁纸版权归原作者与平台所有，仅供个人桌面使用。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
            .onAppear(perform: refreshFiles)
            .alert("清空所有已下载文件？", isPresented: $showClearAlert) {
                Button("清空", role: .destructive) {
                    downloader.clearAll()
                    refreshFiles()
                }
                Button("取消", role: .cancel) {}
            }
        }
    }

    private func refreshFiles() {
        let dir = Downloader.downloadDir
        let urls = (try? FileManager.default.contentsOfDirectory(
            at: dir, includingPropertiesForKeys: [.fileSizeKey])) ?? []
        files = urls.compactMap { u in
            let size = (try? u.resourceValues(forKeys: [.fileSizeKey]).fileSize).flatMap { Int64($0) } ?? 0
            return FileItem(url: u, size: size)
        }
        .sorted { $0.size > $1.size }
    }
}
