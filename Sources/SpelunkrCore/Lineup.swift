import Foundation

public enum LineupError: Error, Equatable, CustomStringConvertible {
    case invalidGap(Int)
    case invalidDial(channel: String, dial: Int)
    case emptyIdentity(String)
    case duplicateChannel(String)
    case duplicateDial(Int)
    case emptyVersions(channel: String)
    case emptyItems(channel: String)
    case invalidDuration(channel: String, title: String, duration: Int)
    case invalidInPoint(channel: String, title: String, inS: Int)
    case invalidStartIndex(channel: String, startIndex: Int, itemCount: Int)
    case invalidBlock(channel: String)
    case badTimestamp(String)
    case missingSample(String)

    public var description: String {
        switch self {
        case .invalidGap(let gap):
            return "Gap must be zero or more seconds, got \(gap)."
        case .invalidDial(let channel, let dial):
            return "\(channel) dial \(dial) is outside 1...999."
        case .emptyIdentity(let what):
            return "\(what) is empty."
        case .duplicateChannel(let id):
            return "Duplicate channel id \(id)."
        case .duplicateDial(let dial):
            return "Duplicate dial \(dial)."
        case .emptyVersions(let channel):
            return "\(channel) has no versions."
        case .emptyItems(let channel):
            return "\(channel) has a version with no tapes."
        case .invalidDuration(let channel, let title, let duration):
            return "\(channel) tape \(title) has duration \(duration); duration must be a positive whole number of seconds."
        case .invalidInPoint(let channel, let title, let inS):
            return "\(channel) tape \(title) has inS \(inS); inS must be zero or more seconds."
        case .invalidStartIndex(let channel, let startIndex, let itemCount):
            return "\(channel) startIndex \(startIndex) is outside 0..<\(itemCount)."
        case .invalidBlock(let channel):
            return "\(channel) block needs a positive length and a card of zero or more seconds."
        case .badTimestamp(let value):
            return "Could not read UTC timestamp \(value)."
        case .missingSample(let hint):
            return "Bundled lineup was not found (\(hint))."
        }
    }
}

/// One archive.org file scheduled as a tape.
///
/// `duration` is the on-air length in whole seconds, rounded down from the real file and never longer than it.
/// `inS` is the whole-second point in the file where that stretch begins. The player seeks to `inS` plus the
/// offset into the airing. Neither field is a time zone, and neither is the file's fractional length.
public struct Tape: Equatable, Sendable {
    public let archiveID: String
    public let file: String
    public let duration: Int
    public let inS: Int
    public let title: String

    public init(archiveID: String, file: String, duration: Int, inS: Int = 0, title: String) {
        precondition(duration > 0, "Tape duration must be a positive number of whole seconds")
        precondition(inS >= 0, "Tape inS cannot be negative")
        self.archiveID = archiveID
        self.file = file
        self.duration = duration
        self.inS = inS
        self.title = title
    }

    public var downloadURL: URL {
        ArchiveMedia.downloadURL(archiveID: archiveID, file: file)
    }
}

/// A fixed-length block of programming.
///
/// While the block is still short of `lengthSeconds`, the break after a tape is an "up next" card of
/// `cardSeconds`. When the block reaches that length, or at the last tape of a cycle, the break is the
/// channel's normal gap and the block total goes back to zero.
public struct BlockSchedule: Equatable, Sendable {
    public let lengthSeconds: Int
    public let cardSeconds: Int

    public init(lengthSeconds: Int, cardSeconds: Int) {
        precondition(lengthSeconds > 0, "Block length must be positive")
        precondition(cardSeconds >= 0, "Up-next card cannot be negative")
        self.lengthSeconds = lengthSeconds
        self.cardSeconds = cardSeconds
    }
}

/// One published edition of a channel's tape list.
///
/// `effectiveAt` is when this edition becomes the one on air.
/// `epoch` is when its cycle 0 begins. The two are often the same instant, and they do not have to be.
/// `startIndex` is the tape cycle 0 starts on. Later cycles play the list from the beginning.
public struct ChannelVersion: Equatable, Sendable {
    public let effectiveAt: WallTime
    public let epoch: WallTime
    public let startIndex: Int
    public let items: [Tape]

    public init(effectiveAt: WallTime, epoch: WallTime, startIndex: Int, items: [Tape]) {
        precondition(!items.isEmpty, "A version needs at least one tape")
        precondition(startIndex >= 0 && startIndex < items.count, "startIndex is outside the tape list")
        self.effectiveAt = effectiveAt
        self.epoch = epoch
        self.startIndex = startIndex
        self.items = items
    }
}

/// A numbered channel: a dial slot, a name, a one-line theme, and one or more versions of its tape list.
///
/// Versions are kept in `effectiveAt` order, earliest first. Two versions that share an `effectiveAt`
/// keep their source order, and the later one is the one on air at that instant.
public struct Channel: Equatable, Sendable {
    public let id: String
    public let dial: Int
    public let name: String
    public let theme: String
    /// Break after a tape, in whole seconds. `nil` uses the lineup's gap.
    public let gapSeconds: Int?
    public let block: BlockSchedule?
    public let versions: [ChannelVersion]

    public init(
        id: String,
        dial: Int,
        name: String,
        theme: String,
        gapSeconds: Int? = nil,
        block: BlockSchedule? = nil,
        versions: [ChannelVersion]
    ) {
        precondition(!versions.isEmpty, "A channel needs a version")
        self.id = id
        self.dial = dial
        self.name = name
        self.theme = theme
        self.gapSeconds = gapSeconds
        self.block = block
        self.versions = versions.enumerated().sorted { lhs, rhs in
            let left = lhs.element.effectiveAt.unixMilliseconds
            let right = rhs.element.effectiveAt.unixMilliseconds
            if left != right {
                return left < right
            }
            return lhs.offset < rhs.offset
        }.map(\.element)
    }
}

/// The channels a viewer can tune, plus the default break between tapes.
public struct Lineup: Equatable, Sendable {
    public let gapSeconds: Int
    public let channels: [Channel]

    public init(gapSeconds: Int, channels: [Channel]) {
        precondition(gapSeconds >= 0, "Gap must be zero or more seconds")
        self.gapSeconds = gapSeconds
        self.channels = channels
    }

    public func channel(id: String) -> Channel? {
        channels.first { $0.id == id }
    }

    /// Channels in dial order. The same dial is ordered by id.
    public var channelsInDialOrder: [Channel] {
        channels.sorted { lhs, rhs in
            if lhs.dial != rhs.dial {
                return lhs.dial < rhs.dial
            }
            return lhs.id < rhs.id
        }
    }

    public func gapSeconds(for channel: Channel) -> Int {
        channel.gapSeconds ?? gapSeconds
    }

    public static func load(_ data: Data) throws -> Lineup {
        let decoded = try JSONDecoder().decode(LineupFile.self, from: data)
        return try decoded.makeLineup()
    }

    /// The lineup shipped with this package.
    public static func sample() throws -> Lineup {
        guard let url = sampleURL() else {
            let hint = Bundle.module.resourceURL?.path ?? "no resource URL"
            throw LineupError.missingSample(hint)
        }
        return try load(Data(contentsOf: url))
    }

    private static func sampleURL() -> URL? {
        if let url = Bundle.module.url(forResource: "lineup", withExtension: "json") {
            return url
        }
        return Bundle.module.url(forResource: "lineup", withExtension: "json", subdirectory: "Resources")
    }
}

private struct LineupFile: Decodable {
    var gapSeconds: Int
    var channels: [ChannelFile]

    func makeLineup() throws -> Lineup {
        guard gapSeconds >= 0 else { throw LineupError.invalidGap(gapSeconds) }
        var channels: [Channel] = []
        var seenIDs: Set<String> = []
        var seenDials: Set<Int> = []
        for file in self.channels {
            let channel = try file.makeChannel()
            guard seenIDs.insert(channel.id).inserted else {
                throw LineupError.duplicateChannel(channel.id)
            }
            guard seenDials.insert(channel.dial).inserted else {
                throw LineupError.duplicateDial(channel.dial)
            }
            if let override = channel.gapSeconds, override < 0 {
                throw LineupError.invalidGap(override)
            }
            channels.append(channel)
        }
        return Lineup(gapSeconds: gapSeconds, channels: channels)
    }
}

private struct ChannelFile: Decodable {
    var id: String
    var dial: Int
    var name: String
    var theme: String
    var gapSeconds: Int?
    var block: BlockFile?
    var versions: [VersionFile]

    func makeChannel() throws -> Channel {
        guard !id.isEmpty else { throw LineupError.emptyIdentity("channel id") }
        guard !name.isEmpty else { throw LineupError.emptyIdentity("channel name") }
        guard !theme.isEmpty else { throw LineupError.emptyIdentity("channel theme") }
        guard (1...999).contains(dial) else { throw LineupError.invalidDial(channel: id, dial: dial) }
        guard !versions.isEmpty else { throw LineupError.emptyVersions(channel: id) }
        if let gapSeconds, gapSeconds < 0 {
            throw LineupError.invalidGap(gapSeconds)
        }
        let block = try block?.makeBlock(channel: id)
        let versions = try versions.map { try $0.makeVersion(channel: id) }
        return Channel(
            id: id,
            dial: dial,
            name: name,
            theme: theme,
            gapSeconds: gapSeconds,
            block: block,
            versions: versions
        )
    }
}

private struct BlockFile: Decodable {
    var lengthSeconds: Int
    var cardSeconds: Int

    func makeBlock(channel: String) throws -> BlockSchedule {
        guard lengthSeconds > 0, cardSeconds >= 0 else {
            throw LineupError.invalidBlock(channel: channel)
        }
        return BlockSchedule(lengthSeconds: lengthSeconds, cardSeconds: cardSeconds)
    }
}

private struct VersionFile: Decodable {
    var effectiveAt: String
    var epoch: String
    var startIndex: Int
    var items: [ItemFile]

    func makeVersion(channel: String) throws -> ChannelVersion {
        guard let effectiveAt = WallTime(iso8601: effectiveAt) else {
            throw LineupError.badTimestamp(self.effectiveAt)
        }
        guard let epoch = WallTime(iso8601: epoch) else {
            throw LineupError.badTimestamp(self.epoch)
        }
        guard !items.isEmpty else { throw LineupError.emptyItems(channel: channel) }
        let tapes = try items.map { try $0.makeTape(channel: channel) }
        guard startIndex >= 0, startIndex < tapes.count else {
            throw LineupError.invalidStartIndex(channel: channel, startIndex: startIndex, itemCount: tapes.count)
        }
        return ChannelVersion(effectiveAt: effectiveAt, epoch: epoch, startIndex: startIndex, items: tapes)
    }
}

private struct ItemFile: Decodable {
    var archiveID: String
    var file: String
    var duration: Int
    var inS: Int?
    var title: String

    func makeTape(channel: String) throws -> Tape {
        guard !archiveID.isEmpty else { throw LineupError.emptyIdentity("archive id") }
        guard !file.isEmpty else { throw LineupError.emptyIdentity("file name") }
        guard !title.isEmpty else { throw LineupError.emptyIdentity("tape title") }
        guard duration > 0 else {
            throw LineupError.invalidDuration(channel: channel, title: title, duration: duration)
        }
        let inS = inS ?? 0
        guard inS >= 0 else {
            throw LineupError.invalidInPoint(channel: channel, title: title, inS: inS)
        }
        return Tape(archiveID: archiveID, file: file, duration: duration, inS: inS, title: title)
    }
}
