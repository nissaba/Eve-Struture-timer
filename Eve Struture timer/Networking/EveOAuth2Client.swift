//
//  OAuth2.swift
//  Eve Struture timer
//
//  Created by Pascale on 2025-08-03.
//


import Foundation
import AuthenticationServices
import CryptoKit

/// Error types for Eve OAuth2 client
enum EveOAuth2Error: Error, LocalizedError {
    case invalidCallbackURL
    case missingAuthorizationCode
    case tokenExchangeFailed
    case invalidGrant
    case authenticationFailed(Error)
    case stateMismatch

    var errorDescription: String? {
        switch self {
        case .invalidCallbackURL:
            "Invalid OAuth callback URL."
        case .missingAuthorizationCode:
            "Missing authorization code."
        case .tokenExchangeFailed:
            "Token exchange failed."
        case .invalidGrant:
            "Session expired. Remove this character and add it again from the Eve ESI menu."
        case .authenticationFailed(let error):
            error.localizedDescription
        case .stateMismatch:
            "OAuth state mismatch."
        }
    }
}

/// Eve Online OAuth2 client for macOS (SwiftUI), using the updated v2 endpoints (2025)
final class EveOAuth2Client: NSObject {
    private static let clientID = ApiInfo.eveClientID
    private static let callbackURL = ApiInfo.eveCallbackURL
    /// Scopes for corporation structures and character calendar events.
    /// Structures require Station Manager or Director on the structures route.
    private static let scopes = [
        "esi-characters.read_corporation_roles.v1",
        "esi-corporations.read_structures.v1",
        "esi-calendar.read_calendar_events.v1",
        "esi-calendar.respond_calendar_events.v1"
    ].joined(separator: " ")
    private static let authorizeURL = "https://login.eveonline.com/v2/oauth/authorize"
    private static let tokenURL = "https://login.eveonline.com/v2/oauth/token"
    
    private var session: ASWebAuthenticationSession?
    private var currentState: String?
    
    private var codeVerifier: String?
    private static let codeChallengeMethod = "S256"
    
    private static func generateCodeVerifier() -> String {
        let characters = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~"
        let length = 64
        return String((0..<length).compactMap { _ in characters.randomElement() })
    }
    
    private static func codeChallenge(for verifier: String) -> String {
        let data = verifier.data(using: .utf8)!
        let digest = SHA256.hash(data: data)
        let challenge = Data(digest).base64EncodedString()
        // Convert to base64url
        return challenge.replacingOccurrences(of: "+", with: "-")
                       .replacingOccurrences(of: "/", with: "_")
                       .replacingOccurrences(of: "=", with: "")
    }

    /// Starts Eve Online OAuth2 login using ASWebAuthenticationSession
    /// - Parameter completion: Called with (accessToken, refreshToken) on success, or error
    func signIn(completion: @escaping (Result<(accessToken: String, refreshToken: String?), Error>) -> Void) {
        let state = UUID().uuidString
        self.currentState = state
        
        let codeVerifier = Self.generateCodeVerifier()
        let codeChallenge = Self.codeChallenge(for: codeVerifier)
        self.codeVerifier = codeVerifier
        
        let queryItems = [
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "client_id", value: Self.clientID),
            URLQueryItem(name: "redirect_uri", value: Self.callbackURL),
            URLQueryItem(name: "scope", value: Self.scopes),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "code_challenge", value: codeChallenge),
            URLQueryItem(name: "code_challenge_method", value: Self.codeChallengeMethod)
        ]
        var components = URLComponents(string: Self.authorizeURL)!
        components.queryItems = queryItems
        guard let authURL = components.url else {
            completion(.failure(EveOAuth2Error.invalidCallbackURL))
            return
        }

        session = ASWebAuthenticationSession(
            url: authURL,
            callbackURLScheme: URL(string: Self.callbackURL)?.scheme
        ) { [weak self] callbackURL, error in
            guard let callbackURL, error == nil else {
                completion(.failure(EveOAuth2Error.authenticationFailed(error ?? NSError(domain: "", code: -1))))
                return
            }
            guard let urlComponents = URLComponents(url: callbackURL, resolvingAgainstBaseURL: false),
                  let returnedState = urlComponents.queryItems?.first(where: { $0.name == "state" })?.value,
                  returnedState == self?.currentState else {
                completion(.failure(EveOAuth2Error.stateMismatch))
                return
            }
            guard let code = urlComponents.queryItems?.first(where: { $0.name == "code" })?.value else {
                completion(.failure(EveOAuth2Error.missingAuthorizationCode))
                return
            }
            self?.exchangeCodeForToken(code: code, completion: completion)
        }
        session?.presentationContextProvider = self
        session?.prefersEphemeralWebBrowserSession = true
        session?.start()
    }

    /// Exchanges authorization code for an access token and refresh token
    func exchangeCodeForToken(code: String, completion: @escaping (Result<(accessToken: String, refreshToken: String?), Error>) -> Void) {
        var params = [
            "grant_type": "authorization_code",
            "code": code,
            "redirect_uri": Self.callbackURL,
            "client_id": Self.clientID
        ]
        if let codeVerifier = self.codeVerifier {
            params["code_verifier"] = codeVerifier
        }
        postTokenRequest(params: params) { [weak self] result in
            self?.codeVerifier = nil
            completion(result)
        }
    }
    
    /// Refreshes the access token using a refresh token
    func refreshAccessToken(refreshToken: String, completion: @escaping (Result<(accessToken: String, refreshToken: String?), Error>) -> Void) {
        let params = [
            "grant_type": "refresh_token",
            "refresh_token": refreshToken,
            "client_id": Self.clientID
        ]
        postTokenRequest(params: params, completion: completion)
    }

    /// POSTs to the token endpoint with properly form-urlencoded parameters.
    /// EVE refresh tokens contain `+` `/` `=` and must be percent-encoded or refresh fails.
    private func postTokenRequest(
        params: [String: String],
        completion: @escaping (Result<(accessToken: String, refreshToken: String?), Error>) -> Void
    ) {
        var request = URLRequest(url: URL(string: Self.tokenURL)!)
        request.httpMethod = "POST"
        request.httpBody = Self.formURLEncodedBody(params)
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.setValue(ApiInfo.userAgent, forHTTPHeaderField: "User-Agent")

        let task = URLSession.shared.dataTask(with: request) { data, response, error in
            if let error = error {
                completion(.failure(EveOAuth2Error.authenticationFailed(error)))
                return
            }
            guard let data = data else {
                completion(.failure(EveOAuth2Error.tokenExchangeFailed))
                return
            }
            guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                let raw = String(data: data, encoding: .utf8) ?? "<non-utf8>"
                Log.error("SSO token response was not JSON: \(raw)")
                completion(.failure(EveOAuth2Error.tokenExchangeFailed))
                return
            }
            if let accessToken = json["access_token"] as? String {
                let refreshToken = json["refresh_token"] as? String
                completion(.success((accessToken, refreshToken)))
                return
            }
            let ssoError = json["error"] as? String
            let description = json["error_description"] as? String
            Log.error("SSO token error: \(ssoError ?? "unknown") — \(description ?? "")")
            if ssoError == "invalid_grant" {
                completion(.failure(EveOAuth2Error.invalidGrant))
            } else {
                completion(.failure(EveOAuth2Error.tokenExchangeFailed))
            }
        }
        task.resume()
    }

    private static func formURLEncodedBody(_ params: [String: String]) -> Data {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))
        let body = params
            .map { key, value in
                let encodedKey = key.addingPercentEncoding(withAllowedCharacters: allowed) ?? key
                let encodedValue = value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
                return "\(encodedKey)=\(encodedValue)"
            }
            .joined(separator: "&")
        return Data(body.utf8)
    }
}

extension EveOAuth2Client: ASWebAuthenticationPresentationContextProviding {
    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        // In a production app, inject the window reference. For demo, fallback to keyWindow.
        return NSApplication.shared.keyWindow ?? ASPresentationAnchor()
    }
}
