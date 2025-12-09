import SwiftUI

struct TabBarView: View {
    @EnvironmentObject var appState: AppState

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 0) {
                ForEach(appState.tabs) { tab in
                    TabItemView(tab: tab)
                }
            }
        }
        .frame(height: 32)
        .background(Color(NSColor.windowBackgroundColor))
    }
}

struct TabItemView: View {
    @EnvironmentObject var appState: AppState
    @ObservedObject var tab: TabItem
    @State private var isHovering = false

    private var isSelected: Bool {
        appState.selectedTabId == tab.id
    }

    var body: some View {
        HStack(spacing: 6) {
            // Running indicator
            Circle()
                .fill(tab.isRunning ? Color.green : Color.gray.opacity(0.5))
                .frame(width: 8, height: 8)

            // File name
            Text(tab.file.name)
                .font(.system(size: 12))
                .lineLimit(1)

            // Close button
            Button(action: {
                appState.closeTab(tab)
            }) {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundColor(.secondary)
            }
            .buttonStyle(.plain)
            .opacity(isHovering || isSelected ? 1 : 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(
            Group {
                if isSelected {
                    Color(NSColor.controlBackgroundColor)
                } else if isHovering {
                    Color(NSColor.controlBackgroundColor).opacity(0.5)
                } else {
                    Color.clear
                }
            }
        )
        .overlay(
            Rectangle()
                .frame(height: 2)
                .foregroundColor(isSelected ? Color.accentColor : Color.clear),
            alignment: .bottom
        )
        .contentShape(Rectangle())
        .onTapGesture {
            appState.selectedTabId = tab.id
        }
        .onHover { hovering in
            isHovering = hovering
        }
    }
}

#Preview {
    TabBarView()
        .environmentObject(AppState())
}
