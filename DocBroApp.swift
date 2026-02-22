//
//  DocBroApp.swift
//  DocBro
//
//  Created by Isaac Ma on 2026-02-22.
//

import SwiftUI
import SwiftData

@main
struct DocBroApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .modelContainer(for: [Paper.self, Highlight.self, Note.self, ReadingSession.self, ChatTurn.self])
    }
}
