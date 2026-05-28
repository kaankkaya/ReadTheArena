//
//  RTAApp.swift
//  RTA
//
//  Created by Kaan Kaya on 28.05.2026.
//

import SwiftUI

@main
struct RTAApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        MenuBarExtra("RTA", systemImage: "rectangle.dashed.badge.record") {
            Button("Quit") { NSApp.terminate(nil) }
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let overlayController = OverlayWindowController()

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
    }
}
