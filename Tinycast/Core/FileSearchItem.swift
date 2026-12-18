import Foundation

/// The filesystem entry kind returned by `fsearch`.
enum FileItemKind: String, Sendable, Codable {
    case file
    case directory = "dir"
    case link
    case other

    var systemImage: String {
        switch self {
        case .directory: return "folder.fill"
        case .link: return "link"
        case .file, .other: return "doc"
        }
    }
}

/// A single search result entry from the `fsearch` engine.
struct FileSearchItem: Identifiable, Sendable, Equatable, Hashable {
    var id: String { path }
    let path: String
    let name: String
    let parentPath: String
    let kind: FileItemKind
    let size: UInt64
    let mtime: Date
    let score: Int

    init(
        path: String,
        kind: FileItemKind,
        size: UInt64,
        mtime: Date,
        score: Int
    ) {
        self.path = path
        let url = URL(fileURLWithPath: path)
        self.name = url.lastPathComponent
        self.parentPath = url.deletingLastPathComponent().path
        self.kind = kind
        self.size = size
        self.mtime = mtime
        self.score = score
    }

    var url: URL {
        URL(fileURLWithPath: path)
    }

    var isDirectory: Bool {
        kind == .directory
    }

    /// Pre-abbreviated parent path (e.g. `~/Developer/fsearch`).
    var abbreviatedParentPath: String {
        let home = NSHomeDirectory()
        if parentPath == home { return "~" }
        if parentPath.hasPrefix(home + "/") {
            return "~/" + parentPath.dropFirst(home.count + 1)
        }
        return parentPath
    }

    /// Formatted human-readable file size (e.g. "4.2 MB"), empty for directories.
    var formattedSize: String {
        guard kind != .directory else { return "" }
        return ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file)
    }

    /// Relative or short date string for modification time.
    var formattedDate: String {
        mtime.formatted(.relative(presentation: .named))
    }

    /// Whether this file is recognized as an image based on its path extension.
    var isImage: Bool {
        guard kind == .file else { return false }
        let ext = (name as NSString).pathExtension.lowercased()
        return Self.imageExtensions.contains(ext)
    }

    /// Whether this file is recognized as plain text or source code suitable for text preview.
    var isTextPreviewable: Bool {
        guard kind == .file else { return false }
        let ext = (name as NSString).pathExtension.lowercased()
        return Self.textExtensions.contains(ext)
    }

    private static let imageExtensions: Set<String> = [
        "png", "jpg", "jpeg", "gif", "webp", "tiff", "tif",
        "bmp", "heic", "heif", "avif", "ico", "icns"
    ]

    private static let textExtensions: Set<String> = [
        "txt", "md", "markdown", "json", "swift", "rs", "py", "js", "ts", "tsx", "jsx",
        "html", "css", "scss", "sh", "bash", "zsh", "yml", "yaml", "toml", "xml", "csv",
        "c", "cpp", "h", "hpp", "m", "mm", "go", "java", "kt", "rb", "sql", "log", "env",
        "gitignore", "conf", "ini"
    ]
}
