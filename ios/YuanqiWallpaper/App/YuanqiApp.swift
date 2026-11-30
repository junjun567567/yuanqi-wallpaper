//
//  YuanqiApp.swift
//  元气壁纸 iOS
//

import SwiftUI

@main
struct YuanqiApp: App {

    @StateObject private var store = WallpaperStore()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .preferredColorScheme(nil)
        }
    }
}
