import SwiftUI
import AppKit

@main
struct MenubarTodoApp: App {
    @StateObject private var store = TodoStore()

    var body: some Scene {
        MenuBarExtra {
            ContentView()
                .environmentObject(store)
        } label: {
            MenuBarLabel(openCount: store.openTaskCount)
        }
        .menuBarExtraStyle(.window)
    }
}

struct MenuBarLabel: View {
    let openCount: Int

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "checklist")
            if openCount > 0 {
                Text("\(openCount)")
            }
        }
        .accessibilityLabel("Todo, \(openCount) open tasks")
    }
}
