import Foundation

struct BrowserTabVolumeReading: Decodable, Equatable, Sendable {
    let id: UUID
    let title: String?
    let volume: Double
}

enum BrowserTabVolumeJavaScript {
    private struct Request: Encodable {
        let session: UUID
        let newID: UUID
        let id: UUID?
        let volume: Double?
        let release: Bool
    }

    static func source(session: UUID, id: UUID? = nil, volume: Double? = nil, release: Bool) throws -> String {
        let input = try JSONEncoder().encode(Request(
            session: session, newID: UUID(), id: id, volume: volume, release: release
        ))
        return "(\(script))(\(String(decoding: input, as: UTF8.self)))"
    }

    private static let script = #"""
    request => {
        const key = Symbol.for("dev.wzz.zisla.tabVolume");
        let tab = window[key];
        const restore = (player, level) => {
            if (player.volume === level.applied) player.volume = level.original;
        };
        const release = () => {
            clearTimeout(tab.expiry);
            for (const [player, level] of tab.players) restore(player, level);
            delete window[key];
        };
        if (request.release) {
            if (tab?.session === request.session) release();
            return "null";
        }
        if (tab && tab.session !== request.session) {
            release();
            tab = undefined;
        }

        const playing = new Map();
        const documents = [document];
        for (const doc of documents) {
            for (const frame of doc.querySelectorAll("iframe")) {
                if (frame.contentDocument) documents.push(frame.contentDocument);
            }
            for (const player of doc.querySelectorAll("audio,video")) {
                if (player.paused || player.ended || player.muted || player.readyState < 2) continue;
                const hasAudio = player.localName === "audio" ||
                    player.audioTracks?.length > 0 || player.webkitAudioDecodedByteCount > 0;
                const prior = tab?.players.get(player);
                const original = prior && player.volume === prior.applied ? prior.original : player.volume;
                if (hasAudio && original > 0) playing.set(player, original);
            }
        }
        if (!tab && playing.size === 0) return "null";
        tab ??= window[key] = { session: request.session, id: request.newID, volume: 1, players: new Map() };

        // An index may now refer to another tab. Match the document before writing.
        if (tab.id === request.id) tab.volume = request.volume;
        for (const [player, level] of tab.players) {
            if (tab.volume === 1 || !playing.has(player)) {
                restore(player, level);
                tab.players.delete(player);
            }
        }
        if (tab.volume !== 1) {
            for (const [player, original] of playing) {
                const applied = original * tab.volume;
                if (player.volume !== applied) player.volume = applied;
                tab.players.set(player, { original, applied });
            }
        }
        // Release attenuation if the app exits or loses browser access mid-session.
        clearTimeout(tab.expiry);
        if (tab.players.size > 0) tab.expiry = setTimeout(release, 8000);
        return JSON.stringify({
            id: tab.id,
            title: playing.size > 0 ? document.title.trim().slice(0, 240) : null,
            volume: tab.volume,
        });
    }
    """#
}
