import Foundation
import UIKit

/// Finds a cover for Apple Music songs that have no artwork in Media Player.
/// Media Player can return no artwork for songs streamed from Apple Music,
/// such as radio. This asks the public iTunes Search API for the same song or
/// album and downloads its cover. It needs no key and no sign-in.
enum AppleArtworkFetcher {
    /// Finds the cover for a song, first by its store ID, then by title and artist.
    /// The completion runs on the main thread with PNG or JPEG data, or nil.
    static func songCover(
        storeID: String,
        title: String,
        artist: String,
        completion: @escaping (Data?) -> Void
    ) {
        let cleanID = storeID.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanID.isEmpty, cleanID.allSatisfy({ $0.isNumber }) {
            lookupArtworkURL(storeID: cleanID) { artworkURL in
                if let artworkURL {
                    downloadCover(artworkURL, completion: completion)
                } else {
                    searchArtworkURL(
                        term: searchTerm(title: title, artist: artist),
                        entity: "song",
                        title: title,
                        artist: artist,
                        completion: completion
                    )
                }
            }
        } else {
            searchArtworkURL(
                term: searchTerm(title: title, artist: artist),
                entity: "song",
                title: title,
                artist: artist,
                completion: completion
            )
        }
    }

    /// Finds the cover for an album by its title and artist.
    /// The completion runs on the main thread with PNG or JPEG data, or nil.
    static func albumCover(
        title: String,
        artist: String,
        completion: @escaping (Data?) -> Void
    ) {
        searchArtworkURL(
            term: searchTerm(title: title, artist: artist),
            entity: "album",
            title: title,
            artist: artist,
            completion: completion
        )
    }

    // MARK: - Lookup

    private static func lookupArtworkURL(storeID: String, completion: @escaping (String?) -> Void) {
        guard let url = URL(string: "https://itunes.apple.com/lookup?id=\(storeID)&entity=song") else {
            completion(nil)
            return
        }
        getJSON(url) { json in
            let results = json?["results"] as? [[String: Any]] ?? []
            let song = results.first(where: { ($0["wrapperType"] as? String) == "track" }) ?? results.first
            completion(song?["artworkUrl100"] as? String)
        }
    }

    private static func searchArtworkURL(
        term: String,
        entity: String,
        title: String,
        artist: String,
        completion: @escaping (Data?) -> Void
    ) {
        guard !term.isEmpty, let url = searchURL(term: term, entity: entity, limit: 5) else {
            finish(nil, completion)
            return
        }
        getJSON(url) { json in
            let results = json?["results"] as? [[String: Any]] ?? []
            let nameKey = entity == "album" ? "collectionName" : "trackName"
            let wantedTitle = normalized(title)
            let wantedArtist = normalized(artist)
            var best: [String: Any]?
            for result in results {
                let name = normalized(result[nameKey] as? String ?? "")
                guard !wantedTitle.isEmpty, name == wantedTitle else { continue }
                let foundArtist = normalized(result["artistName"] as? String ?? "")
                if !wantedArtist.isEmpty, foundArtist.contains(wantedArtist) {
                    best = result
                    break
                }
                if best == nil {
                    best = result
                }
            }
            guard let artworkURL = best?["artworkUrl100"] as? String else {
                finish(nil, completion)
                return
            }
            downloadCover(artworkURL, completion: completion)
        }
    }

    private static func searchURL(term: String, entity: String, limit: Int) -> URL? {
        var components = URLComponents(string: "https://itunes.apple.com/search")
        let region = Locale.current.region?.identifier ?? "US"
        components?.queryItems = [
            URLQueryItem(name: "term", value: term),
            URLQueryItem(name: "entity", value: entity),
            URLQueryItem(name: "limit", value: String(limit)),
            URLQueryItem(name: "country", value: region)
        ]
        return components?.url
    }

    // MARK: - Network

    private static func downloadCover(_ urlString: String, completion: @escaping (Data?) -> Void) {
        let large = urlString.replacingOccurrences(of: "100x100bb", with: "600x600bb")
        guard let url = URL(string: large) ?? URL(string: urlString) else {
            finish(nil, completion)
            return
        }
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.cachePolicy = .returnCacheDataElseLoad
        URLSession.shared.dataTask(with: request) { data, response, error in
            var imageData: Data?
            if let data,
               error == nil,
               let http = response as? HTTPURLResponse,
               (200..<300).contains(http.statusCode),
               !data.isEmpty,
               UIImage(data: data) != nil {
                imageData = data
            }
            finish(imageData, completion)
        }.resume()
    }

    private static func getJSON(_ url: URL, completion: @escaping ([String: Any]?) -> Void) {
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.cachePolicy = .returnCacheDataElseLoad
        URLSession.shared.dataTask(with: request) { data, response, error in
            guard let data,
                  error == nil,
                  let http = response as? HTTPURLResponse,
                  (200..<300).contains(http.statusCode),
                  let object = try? JSONSerialization.jsonObject(with: data),
                  let json = object as? [String: Any] else {
                completion(nil)
                return
            }
            completion(json)
        }.resume()
    }

    private static func searchTerm(title: String, artist: String) -> String {
        [title, artist]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    private static func normalized(_ value: String) -> String {
        value
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func finish(_ data: Data?, _ completion: @escaping (Data?) -> Void) {
        DispatchQueue.main.async {
            completion(data)
        }
    }
}
