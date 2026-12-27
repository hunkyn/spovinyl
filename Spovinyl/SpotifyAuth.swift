import AuthenticationServices
import CryptoKit
import Foundation
import Security
import UIKit

/// Spotify login with PKCE (no secret, no server). The app gets an access token
/// and a refresh token, and both are kept in the Keychain.
enum SpotifyAuth {
    static func makeCodeVerifier() -> String {
        var bytes = [UInt8](repeating: 0, count: 64)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return base64URL(Data(bytes))
    }

    static func codeChallenge(for verifier: String) -> String {
        let digest = SHA256.hash(data: Data(verifier.utf8))
        return base64URL(Data(digest))
    }

    private static func base64URL(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    static func authorizeURL(clientID: String, redirectURI: URL, challenge: String) -> URL? {
        var components = URLComponents(string: "https://accounts.spotify.com/authorize")
        components?.queryItems = [
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "redirect_uri", value: redirectURI.absoluteString),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "code_challenge", value: challenge),
            URLQueryItem(name: "scope", value: "app-remote-control")
        ]
        return components?.url
    }

    static func exchange(
        code: String,
        verifier: String,
        clientID: String,
        redirectURI: URL,
        completion: @escaping (Result<SpotifyTokens, Error>) -> Void
    ) {
        var request = URLRequest(url: URL(string: "https://accounts.spotify.com/api/token")!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = formBody([
            "grant_type": "authorization_code",
            "code": code,
            "redirect_uri": redirectURI.absoluteString,
            "client_id": clientID,
            "code_verifier": verifier
        ])
        send(request: request, previousRefreshToken: nil, completion: completion)
    }

    static func refresh(
        refreshToken: String,
        clientID: String,
        completion: @escaping (Result<SpotifyTokens, Error>) -> Void
    ) {
        var request = URLRequest(url: URL(string: "https://accounts.spotify.com/api/token")!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = formBody([
            "grant_type": "refresh_token",
            "refresh_token": refreshToken,
            "client_id": clientID
        ])
        send(request: request, previousRefreshToken: refreshToken, completion: completion)
    }

    private static func formBody(_ values: [String: String]) -> Data? {
        var components = URLComponents()
        components.queryItems = values.map { URLQueryItem(name: $0.key, value: $0.value) }
        return components.percentEncodedQuery?.data(using: .utf8)
    }

    private static func send(
        request: URLRequest,
        previousRefreshToken: String?,
        completion: @escaping (Result<SpotifyTokens, Error>) -> Void
    ) {
        URLSession.shared.dataTask(with: request) { data, _, error in
            if let error {
                DispatchQueue.main.async { completion(.failure(error)) }
                return
            }
            guard let data,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                DispatchQueue.main.async { completion(.failure(authError("Spotify returned an unexpected reply."))) }
                return
            }
            if let description = json["error_description"] as? String {
                DispatchQueue.main.async { completion(.failure(authError(description))) }
                return
            }
            if let code = json["error"] as? String {
                DispatchQueue.main.async { completion(.failure(authError(code))) }
                return
            }
            guard let accessToken = json["access_token"] as? String else {
                DispatchQueue.main.async { completion(.failure(authError("Spotify returned no access token."))) }
                return
            }
            let refreshToken = (json["refresh_token"] as? String) ?? previousRefreshToken
            let expiresIn = (json["expires_in"] as? NSNumber)?.doubleValue ?? 3600
            let tokens = SpotifyTokens(
                accessToken: accessToken,
                refreshToken: refreshToken,
                expiresAt: Date().addingTimeInterval(expiresIn)
            )
            DispatchQueue.main.async { completion(.success(tokens)) }
        }.resume()
    }

    private static func authError(_ message: String) -> NSError {
        NSError(domain: "SpovinylAuth", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
    }
}

/// Runs the Spotify sign-in page in a secure in-app browser window.
final class SpotifyLoginSession: NSObject, ASWebAuthenticationPresentationContextProviding {
    enum Outcome {
        case success(code: String, verifier: String)
        case cancelled
        case failure(String)
    }

    private var session: ASWebAuthenticationSession?

    func start(
        clientID: String,
        redirectURI: URL,
        completion: @escaping (Outcome) -> Void
    ) {
        let verifier = SpotifyAuth.makeCodeVerifier()
        let challenge = SpotifyAuth.codeChallenge(for: verifier)
        guard let url = SpotifyAuth.authorizeURL(clientID: clientID, redirectURI: redirectURI, challenge: challenge) else {
            completion(.failure("Could not start Spotify sign-in."))
            return
        }
        session?.cancel()
        let newSession = ASWebAuthenticationSession(
            url: url,
            callbackURLScheme: redirectURI.scheme
        ) { [weak self] callbackURL, error in
            DispatchQueue.main.async {
                self?.session = nil
                if let error {
                    if let authError = error as? ASWebAuthenticationSessionError,
                       authError.code == .canceledLogin {
                        completion(.cancelled)
                    } else {
                        completion(.failure(error.localizedDescription))
                    }
                    return
                }
                guard let callbackURL,
                      let items = URLComponents(url: callbackURL, resolvingAgainstBaseURL: false)?.queryItems else {
                    completion(.failure("Spotify did not return a sign-in code."))
                    return
                }
                if let code = items.first(where: { $0.name == "code" })?.value, !code.isEmpty {
                    completion(.success(code: code, verifier: verifier))
                } else if let description = items.first(where: { $0.name == "error_description" })?.value {
                    completion(.failure(description))
                } else if let errorCode = items.first(where: { $0.name == "error" })?.value {
                    completion(.failure(errorCode))
                } else {
                    completion(.failure("Spotify did not return a sign-in code."))
                }
            }
        }
        newSession.presentationContextProvider = self
        newSession.prefersEphemeralWebBrowserSession = false
        session = newSession
        if !newSession.start() {
            session = nil
            completion(.failure("Could not open Spotify sign-in."))
        }
    }

    func cancel() {
        session?.cancel()
        session = nil
    }

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .first { $0.isKeyWindow } ?? ASPresentationAnchor()
    }
}
