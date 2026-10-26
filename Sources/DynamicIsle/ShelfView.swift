import SwiftUI
import UniformTypeIdentifiers

struct ShelfView: View {
    @ObservedObject var model: ShelfModel
    let isDropTargeted: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Shelf")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.6))
                Spacer()
                if !model.items.isEmpty {
                    Button("Clear all", action: model.clear)
                        .buttonStyle(.plain)
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.6))
                }
            }

            if model.items.isEmpty {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(.white.opacity(isDropTargeted ? 0.6 : 0.25),
                                  style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                    .overlay(
                        Label("Drop files here", systemImage: "tray.and.arrow.down")
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.5))
                    )
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        ForEach(model.items) { item in
                            ShelfTile(item: item, model: model)
                        }
                    }
                }
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(.white.opacity(isDropTargeted ? 0.16 : 0.08))
        )
        .animation(.easeOut(duration: 0.15), value: isDropTargeted)
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: model.items)
    }
}

private struct ShelfTile: View {
    let item: ShelfItem
    @ObservedObject var model: ShelfModel
    @StateObject private var hover = HoverState()

    var body: some View {
        VStack(spacing: 3) {
            Image(nsImage: model.icon(for: item))
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: 40, height: 40)
            Text(item.name)
                .font(.system(size: 9.5))
                .foregroundStyle(.white.opacity(0.85))
                .lineLimit(2)
                .truncationMode(.middle)
                .multilineTextAlignment(.center)
                .frame(height: 24, alignment: .top)
        }
        .frame(width: 58)
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(.white.opacity(hover.isHovered ? 0.1 : 0))
        )
        .overlay(alignment: .topTrailing) {
            if hover.isHovered {
                Button { model.remove(item) } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 13))
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.black, .white.opacity(0.85))
                }
                .buttonStyle(.plain)
                .help("Remove from shelf")
                .transition(.scale.combined(with: .opacity))
            }
        }
        .contentShape(Rectangle())
        .onHover { hover.isHovered = $0 }
        .animation(.easeOut(duration: 0.12), value: hover.isHovered)
        .onDrag { Self.dragProvider(for: item.url) }
        .onTapGesture(count: 2) { model.open(item) }
        .contextMenu {
            Button("Open") { model.open(item) }
            Button("Show in Finder") { model.showInFinder(item) }
            Divider()
            Button("Remove") { model.remove(item) }
        }
        .help(item.name)
    }

    /// Vends only the file URL, so Finder and other apps copy the real file under its own name.
    /// (`NSItemProvider(contentsOf:)` also offers the raw contents first, and receivers that take
    /// those write a new file with a generic name.)
    private static func dragProvider(for url: URL) -> NSItemProvider {
        let provider = NSItemProvider(object: url as NSURL)
        provider.suggestedName = url.lastPathComponent
        return provider
    }
}

final class HoverState: ObservableObject {
    @Published var isHovered = false
}
