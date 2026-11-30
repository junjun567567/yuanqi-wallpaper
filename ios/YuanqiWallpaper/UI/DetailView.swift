//
//  DetailView.swift
//  元气壁纸 iOS
//
//  详情弹窗：大图预览（本地文件直接播放）+ 元数据 + 三档画质下载按钮。
//

import SwiftUI
import AVKit
import Photos

struct DetailView: View {

    let wallpaper: Wallpaper

    @EnvironmentObject private var store: WallpaperStore
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var downloader = Downloader.shared

    @State private var player: AVPlayer?
    @State private var toast: String?
    @State private var fullWallpaper: Wallpaper?

    private var w: Wallpaper { fullWallpaper ?? wallpaper }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    preview
                    metaBlock
                    actionBlock
                    if let r = downloader.result(for: w.wid), let msg = r.message {
                        Text(msg)
                            .font(.footnote)
                            .foregroundStyle(r.status == .failed ? .red : .secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(16)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle(w.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
            .overlay(alignment: .bottom) { toastView }
            .task {
                // 列表里的字段不全，进详情补一次
                if let fresh = try? await YuanqiAPI.shared.fetchDetail(wid: wallpaper.wid) {
                    fullWallpaper = fresh
                }
                preparePlayer()
            }
            .onDisappear { player?.pause() }
        }
    }

    // MARK: - 预览

    private var preview: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.black)

            if let player {
                VideoPlayer(player: player)
                    .aspectRatio(16.0 / 9.0, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .disabled(true)
            } else {
                RemoteImage(url: YuanqiAPI.thumbnailURL(for: w), placeholder: "sparkles.rectangle.stack")
                    .aspectRatio(16.0 / 9.0, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func preparePlayer() {
        let local = downloader.localURL(for: w, quality: store.quality)
            ?? [Quality.uhd4k, .qhd2k, .fhd1080]
                .compactMap { downloader.localURL(for: w, quality: $0) }
                .first

        if let local, !local.pathExtension.lowercased().contains("zwb") {
            let p = AVPlayer(url: local)
            p.isMuted = true
            p.play()
            player = p
            return
        }

        // 没有本地文件就播预览片（体积小，边下边播）
        if let pv = YuanqiAPI.previewVideoURL(for: w) {
            let p = AVPlayer(url: pv)
            p.isMuted = true
            p.play()
            player = p
        }
    }

    // MARK: - 元信息

    private var metaBlock: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !w.summary.isEmpty {
                Label(w.summary, systemImage: "rectangle.on.rectangle")
                    .font(.subheadline)
            }
            if let author = w.authorName, !author.isEmpty {
                Label(author, systemImage: "person")
                    .font(.subheadline)
            }
            HStack(spacing: 6) {
                ForEach([Quality.uhd4k, .qhd2k, .fhd1080]) { q in
                    let has = w.hash(for: q) != nil
                    Text(q.short)
                        .font(.system(size: 11, weight: .semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            Capsule().fill(has ? Color.accentColor.opacity(0.15) : Color.secondary.opacity(0.1))
                        )
                        .foregroundStyle(has ? Color.accentColor : Color.secondary)
                }
                if w.isScene {
                    Text("3D 场景").font(.caption).foregroundStyle(.purple)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color(uiColor: .secondarySystemGroupedBackground)))
    }

    // MARK: - 下载

    private var actionBlock: some View {
        VStack(spacing: 10) {
            if let p = downloader.progress(for: w.wid) {
                VStack(spacing: 6) {
                    ProgressView(value: p.total > 0 ? p.fraction : nil)
                    Text(p.text).font(.caption2).foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            }

            ForEach([Quality.uhd4k, .qhd2k, .fhd1080]) { q in
                let available = w.hash(for: q) != nil || w.isScene
                let existing = downloader.localURL(for: w, quality: q)

                Button {
                    Task { await startDownload(q) }
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(q.label).font(.system(size: 15, weight: .semibold))
                            if existing != nil {
                                Text("已在本地").font(.caption2).foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        if downloader.isDownloading(w.wid) {
                            ProgressView()
                        } else {
                            Image(systemName: existing != nil ? "checkmark.circle" : "arrow.down.circle")
                        }
                    }
                    .padding(.vertical, 4)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .tint(available ? Color.accentColor : Color.gray.opacity(0.35))
                .disabled(!available || downloader.isDownloading(w.wid))
            }

            if let local = downloader.localURL(for: w, quality: store.quality) {
                ShareLink(item: local) {
                    Label("导出文件", systemImage: "square.and.arrow.up")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
            }
        }
    }

    private func startDownload(_ q: Quality) async {
        let r = await Downloader.shared.download(w, quality: q)
        toast = r.status == .failed ? "下载失败：\(r.message ?? "")" : "\(q.short) \(r.status.text)"
        if r.status != .failed {
            preparePlayer()
        }
        try? await Task.sleep(nanoseconds: 2_000_000_000)
        toast = nil
    }

    // MARK: - Toast

    @ViewBuilder
    private var toastView: some View {
        if let toast {
            Text(toast)
                .font(.footnote)
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(Capsule().fill(Color.black.opacity(0.78)))
                .padding(.bottom, 26)
                .transition(.opacity.combined(with: .move(edge: .bottom)))
        }
    }
}
