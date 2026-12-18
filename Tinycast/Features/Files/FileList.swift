import AppKit
import SwiftUI

struct FileList: View {
    let results: [FileSearchItem]
    let selectedID: String?
    let scroll: ScrollIntent
    let onSelect: (FileSearchItem) -> Void
    let onActivate: (FileSearchItem) -> Void
    let onActions: (FileSearchItem) -> Void

    init(
        results: [FileSearchItem],
        selectedID: String?,
        scroll: ScrollIntent,
        onSelect: @escaping (FileSearchItem) -> Void,
        onActivate: @escaping (FileSearchItem) -> Void,
        onActions: @escaping (FileSearchItem) -> Void
    ) {
        self.results = results
        self.selectedID = selectedID
        self.scroll = scroll
        self.onSelect = onSelect
        self.onActivate = onActivate
        self.onActions = onActions
    }

    private var firstRowSelected: Bool {
        selectedID != nil && selectedID == results.first?.id
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    SectionHeader(title: "Files (\(results.count))", isFirst: true)
                    ForEach(results) { item in
                        FileRow(item: item, selected: item.id == selectedID)
                            .contentShape(Rectangle())
                            .onTapGesture { onSelect(item) }
                            .simultaneousGesture(
                                TapGesture(count: 2).onEnded {
                                    onSelect(item)
                                    onActivate(item)
                                }
                            )
                            .onRightClick { onActions(item) }
                    }
                }
                .padding(.horizontal, Theme.Spacing.md)
                .padding(.top, Theme.Spacing.xs)
                .padding(.bottom, Theme.Size.bottomBarHeight + Theme.Spacing.xs)
                .hideNativeScrollers()
                .scrollOriginAnchor()
            }
            .edgeDissolve()
            .thinScrollbar()
            .onChange(of: scroll) { _, scroll in
                switch scroll.kind {
                case .top:
                    proxy.scrollToOrigin()
                case .follow:
                    if firstRowSelected {
                        proxy.scrollToOrigin()
                    } else if let selectedID {
                        proxy.reveal(selectedID)
                    }
                }
            }
        }
    }
}

struct FileRow: View {
    let item: FileSearchItem
    let selected: Bool

    var body: some View {
        SplitRow(title: item.name, selected: selected) {
            thumbnail
        }
    }

    @ViewBuilder
    private var thumbnail: some View {
        if item.isImage {
            AsyncThumbnail(url: item.url, maxPixel: 64) { image in
                image
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: Theme.Size.rowIcon, height: Theme.Size.rowIcon)
                    .clipShape(
                        RoundedRectangle(cornerRadius: Theme.Radius.thumbnail, style: .continuous))
            } placeholder: {
                GlyphTile(systemName: "photo")
            }
        } else if item.isDirectory {
            GlyphTile(systemName: "folder.fill")
        } else {
            GlyphTile(systemName: "doc")
        }
    }
}

struct FilePreview: View {
    private static let previewMaxPixel: CGFloat = 900

    let item: FileSearchItem?

    var body: some View {
        if let item {
            VStack(alignment: .leading, spacing: 0) {
                content(for: item)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                FileInfoSection(item: item)
            }
            .padding(.horizontal, 12)
        } else {
            Color.clear
        }
    }

    @ViewBuilder
    private func content(for item: FileSearchItem) -> some View {
        if item.isImage {
            AsyncThumbnail(url: item.url, maxPixel: Self.previewMaxPixel) { image in
                image
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .clipShape(
                        RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                            .strokeBorder(Theme.Colors.cardStroke, lineWidth: 1)
                    )
            } placeholder: {
                Image(systemName: "photo")
                    .font(.system(.largeTitle))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(.tertiary)
            }
        } else if item.isTextPreviewable {
            FileTextPreview(url: item.url)
        } else {
            VStack(spacing: Theme.Spacing.md) {
                FileIconView(item: item, pointSize: 64)
                    .frame(width: 96, height: 96)
                Text(item.name)
                    .font(Theme.Typography.menuRow)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

private struct FileTextPreview: View {
    let url: URL
    @State private var text: String?

    var body: some View {
        Group {
            if let text {
                ScrollView {
                    Text(text)
                        .font(.system(.subheadline, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                        .overlayScroller()
                }
            } else {
                ProgressView()
                    .controlSize(.small)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .task(id: url) {
            text = await loadSnippet(url: url)
        }
    }

    private func loadSnippet(url: URL) async -> String {
        await Task.detached(priority: .userInitiated) {
            guard let handle = try? FileHandle(forReadingFrom: url) else { return "" }
            defer { try? handle.close() }
            let data = handle.readData(ofLength: 32 * 1024)
            return String(data: data, encoding: .utf8) ?? String(data: data, encoding: .ascii) ?? ""
        }.value
    }
}

private struct FileInfoSection: View {
    let item: FileSearchItem

    @State private var details = Details()

    private struct Details: Equatable, Sendable {
        var pixelSize: CGSize?
    }

    @MainActor private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        formatter.doesRelativeDateFormatting = true
        return formatter
    }()

    var body: some View {
        DetailInfoSection(rows: rows)
            .task(id: item.path) {
                await loadDetails()
            }
    }

    private var rows: [DetailInfoRow] {
        var rows: [DetailInfoRow] = []
        rows.append(DetailInfoRow(label: "Kind", value: kindTitle))
        if let size = details.pixelSize {
            rows.append(DetailInfoRow(label: "Dimensions", value: "\(Int(size.width)) × \(Int(size.height))"))
        }
        if !item.formattedSize.isEmpty {
            rows.append(DetailInfoRow(label: "Size", value: item.formattedSize))
        }
        rows.append(DetailInfoRow(label: "Where", value: item.abbreviatedParentPath))
        rows.append(DetailInfoRow(label: "Modified", value: Self.dateFormatter.string(from: item.mtime)))
        return rows
    }

    private var kindTitle: String {
        switch item.kind {
        case .directory: return "Folder"
        case .link: return "Alias / Link"
        case .other: return "Other"
        case .file:
            let ext = (item.name as NSString).pathExtension.uppercased()
            return ext.isEmpty ? "File" : "\(ext) File"
        }
    }

    private func loadDetails() async {
        let url = item.url
        let isImg = item.isImage
        details = await Task.detached(priority: .userInitiated) {
            var details = Details()
            if isImg {
                details.pixelSize = ImageThumbnail.pixelSize(of: url)
            }
            return details
        }.value
    }
}

struct FileIconView: View {
    let item: FileSearchItem
    var pointSize: CGFloat = 16
    @State private var image: NSImage?

    init(item: FileSearchItem, pointSize: CGFloat = 16) {
        self.item = item
        self.pointSize = pointSize
        _image = State(initialValue: IconCache.cached(forFile: item.path))
    }

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
            } else {
                Image(systemName: item.kind.systemImage)
                    .font(.system(size: pointSize))
                    .foregroundStyle(.secondary)
            }
        }
        .task(id: item.path) {
            image = await IconCache.loadAsync(forFile: item.path)
        }
    }
}

@MainActor
enum FileActionsMenu {
    static func content(item: FileSearchItem, core: AppCore) -> PopoverMenuContent {
        let openTitle = item.isDirectory ? "Open Folder" : "Open File"
        var items: [PopoverMenuItem] = [
            PopoverMenuItem(title: openTitle, systemImage: "arrow.up.forward.app", shortcut: "↵") {
                core.openFile(item)
            },
            PopoverMenuItem(title: "Show in Finder", systemImage: "folder", shortcut: "⌘↵") {
                core.revealInFinder(item)
            },
            PopoverMenuItem(title: "Copy Path", systemImage: "doc.on.doc", shortcut: "⌘C") {
                core.copyFilePath(item)
            },
            PopoverMenuItem(title: "Copy File", systemImage: "doc.badge.plus", shortcut: "⌘⇧C") {
                core.copyFile(item)
            }
        ]

        if item.isDirectory {
            items.append(
                PopoverMenuItem(title: "Open in Terminal", systemImage: "terminal", shortcut: "⌃T") {
                    core.openInTerminal(item)
                }
            )
        }

        items.append(
            PopoverMenuItem(title: "Move to Trash", systemImage: "trash", shortcut: "⌘⌫", isDestructive: true) {
                core.trashFile(item)
            }
        )

        return PopoverMenuContent(header: item.name, items: items)
    }
}
