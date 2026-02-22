//
//  ContentView.swift
//  DocBro
//
//  Created by Isaac Ma on 2026-02-22.
//

import SwiftUI
import SwiftData

struct ContentView: View {
    var body: some View {
        ReadingListView()
    }
}

#Preview {
    ContentView()
        .modelContainer(for: [Paper.self, Highlight.self, Note.self, ReadingSession.self],
                        inMemory: true)
}
