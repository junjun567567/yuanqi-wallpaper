//
//  WallpaperCard.swift
//  元气壁纸 iOS
//
//  卡片：16:9 缩略图 + 角标（画质/时长）+ 标题 + 下载态。
//  下载中在右下角叠进度环；已完成显示绿点。
//

import SwiftUI

struct WallpaperCard: View {

    let wallpaper: Wallpaper

    @EnvironmentObject private var store: WallpaperStore
    @ObservedObject private var downloader = Downloader.shared

    private var thumb: URL? {
        YuanqiAPI.thumbnailURL(for: wallpaper)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .topLeading) {
                RemoteImage(url: thumb, placeholder: "sparkles.rectangle.stack")
                    .aspectRatio(16.0 / 9.0, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                badges
            }
            .overlay(alignment: .bottomTrailing) { statusBadge }
            .overlay(alignment: .topTrailing) { localBadge }

            VStack(alignment: .leading, spacing: 3) {
                Text(wallpaper.name)
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(1)
                Text(wallpaper.summary.isEmpty ? wallpaper.format : wallpaper.summary)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 2)
            .padding(.top, 7)
        }
        .contentShape(Rectangle())
    }

    // MARK: - 角标

    private var badges: some View {
        HStack(spacing: 4) {
            if let q = bestAvailableQuality {
                tag(q.short, color: .black.opacity(0.55))
            }
            if wallpaper.isScene {
                tag("3D", color: .purple.opacity(0.8))
            }
        }
        .padding(6)
    }

    private func tag(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 9, weight: .bold))
            .foregroundStyle(.white)
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(Capsule().fill(color))
    }

    private var bestAvailableQuality: Quality? {
        for q in [Quality.uhd4k, .qhd2k, .fhd1080] where wallpaper.hash(for: q) != nil {
            return q
        }
        return nil
    }

    @ViewBuilder
    private var statusBadge: some View {
        if let p = downloader.progress(for: wallpaper.wid) {
            ZStack {
                Circle().stroke(Color.white.opacity(0.35), lineWidth: 2.5)
                Circle()
                    .trim(from: 0, to: max(p.fraction, 0.02))
                    .stroke(Color.white, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                if p.total > 0 {
                    Text("\(Int(p.fraction * 100))")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(.white)
                }
            }
            .frame(width: 26, height: 26)
            .padding(6)
        } else if let r = downloader.result(for: wallpaper.wid), r.status == .failed {
            Image(systemName: "exclamationmark.circle.fill")
                .font(.system(size: 15))
                .foregroundStyle(.white, .red)
                .padding(6)
        }
    }

    @ViewBuilder
    private var localBadge: some View {
        if downloader.localURL(for: wallpaper, quality: store.quality) != nil {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 13))
                .foregroundStyle(.white, .green)
                .padding(6)
        }
    }
}
