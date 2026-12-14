import Foundation

let videoExtensions: Set<String> = ["mov", "mp4", "m4v", "qt", "3gp", "3g2", "mpg", "mpeg"]

enum Direction { case previous, next }

/// The order in which the videos of a folder play.
final class Playlist {
    var shuffle: Bool { didSet { shuffled = [] } }
    var loop: Bool
    private var folder = ""
    private var shuffled: [String] = []   // file names; empty = make a new order
    private var expected = ""             // the video we believe is playing in that order

    init(shuffle: Bool, loop: Bool) {
        self.shuffle = shuffle
        self.loop = loop
    }

    /// All videos in the folder in playing order. Always contains the current one.
    func order(for path: String) throws -> [URL] {
        let current = URL(fileURLWithPath: path)
        let directory = current.deletingLastPathComponent()
        let name = current.lastPathComponent
        var names = Set(try FileManager.default
            .contentsOfDirectory(at: directory, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)
            .filter { videoExtensions.contains($0.pathExtension.lowercased()) }
            .map(\.lastPathComponent))
        names.insert(name)
        // Same natural ordering as Finder's "sort by name" (2 before 10).
        var result = names.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        if shuffle {
            if folder != directory.path || expected != name || !shuffled.contains(name) {
                // New folder, or the user opened a video themselves: start a fresh order from it.
                shuffled = [name] + result.filter { $0 != name }.shuffled()
            } else {
                shuffled.removeAll { !names.contains($0) }
                let position = shuffled.firstIndex(of: name)!
                for new in names.subtracting(shuffled) {
                    shuffled.insert(new, at: Int.random(in: position + 1...shuffled.count))
                }
            }
            folder = directory.path
            expected = name
            result = shuffled
        }
        return result.map { directory.appendingPathComponent($0) }
    }

    private func split(_ path: String) throws -> (before: [URL], after: [URL]) {
        let all = try order(for: path)
        let name = URL(fileURLWithPath: path).lastPathComponent
        let position = all.firstIndex { $0.lastPathComponent == name }!
        return (Array(all[..<position]), Array(all[(position + 1)...]))
    }

    func neighbor(of path: String, _ direction: Direction) throws -> URL? {
        let (before, after) = try split(path)
        // When looping a folder with a single video, that video follows itself.
        let wrapped = before + after + (before.isEmpty && after.isEmpty ? [URL(fileURLWithPath: path)] : [])
        switch direction {
        case .next: return after.first ?? (loop ? wrapped.first : nil)
        case .previous: return before.last ?? (loop ? wrapped.last : nil)
        }
    }

    func upNext(after path: String) throws -> [URL] {
        let (before, after) = try split(path)
        return after + (loop ? before : [])
    }

    /// Tell the playlist which video is about to play. One picked from the list is moved
    /// right behind the current one, so a shuffled folder doesn't skip what was in between.
    func willPlay(_ url: URL, after path: String, picked: Bool) {
        let name = url.lastPathComponent, current = URL(fileURLWithPath: path).lastPathComponent
        guard shuffle, shuffled.contains(name) else { return }
        if picked, name != current {
            shuffled.removeAll { $0 == name }
            if let position = shuffled.firstIndex(of: current) { shuffled.insert(name, at: position + 1) }
            else { shuffled.insert(name, at: 0) }
        }
        expected = name
    }
}
