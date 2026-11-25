//
//  GoogleAuthService.swift
//  LetGoRunPet
//
//  P2：Google 登录（OAuth 2.0 + PKCE），**不引第三方 SDK**。
//  用系统自带的 ASWebAuthenticationSession 打开 Google 授权页，拿 code → 换 token → 读 userinfo。
//  只用于绑定身份，不碰任何学习数据。
//
//  配置：在 Google Cloud 建一个「iOS 应用」类型的 OAuth 客户端，
//        把 clientID 和反向域名（reversed client id）填到下面的 Config 里即可。
//        没填时按钮会显示「未配置」，App 其余功能完全不受影响。
//

import Foundation
import UIKit
import Security
import AuthenticationServices
import CryptoKit

enum GoogleAuthError: LocalizedError {
    case notConfigured
    case cancelled
    case badResponse
    case tokenExchangeFailed
    case userInfoFailed
    case underlying(String)

    var errorDescription: String? {
        switch self {
        case .notConfigured:
            return L10n.string("还没有配置 Google 登录，可以继续使用本机档案。")
        case .cancelled:
            return L10n.string("已取消 Google 登录。")
        case .badResponse:
            return L10n.string("Google 返回了无法识别的结果，请稍后再试。")
        case .tokenExchangeFailed:
            return L10n.string("换取登录凭证失败，请检查网络后重试。")
        case .userInfoFailed:
            return L10n.string("读取 Google 账号信息失败，请稍后再试。")
        case .underlying(let message):
            return message
        }
    }
}

final class GoogleAuthService: NSObject {

    static let shared = GoogleAuthService()

    // MARK: - 配置（填这里）

    /// Google Cloud → OAuth 客户端（iOS 类型）的 Client ID，形如 xxx.apps.googleusercontent.com
    /// 留空 = 未配置，登录按钮会提示，不影响其它功能
    static let clientID = "380186968378-f84o9usloqf5ppng43vosun7lcn0v29i.apps.googleusercontent.com"

    /// 反向域名，即 clientID 的 "xxx.apps.googleusercontent.com" 反转成 "com.googleusercontent.apps.xxx"
    static let redirectScheme = "com.googleusercontent.apps.380186968378-f84o9usloqf5ppng43vosun7lcn0v29i"

    private var redirectURI: String {
        "\(Self.redirectScheme):/oauth2redirect"
    }

    var isConfigured: Bool {
        !Self.clientID.isEmpty && !Self.redirectScheme.isEmpty
    }

    private var session: ASWebAuthenticationSession?

    // MARK: - 登录

    /// 打开 Google 授权页并返回身份信息。失败时抛错，由调用方降级到本机档案。
    func signIn() async throws -> GoogleIdentity {
        guard isConfigured else { throw GoogleAuthError.notConfigured }

        let verifier = Self.makeCodeVerifier()
        let challenge = Self.codeChallenge(for: verifier)

        guard let authURL = Self.authorizationURL(clientID: Self.clientID,
                                                  redirectURI: redirectURI,
                                                  challenge: challenge) else {
            throw GoogleAuthError.notConfigured
        }

        let callbackURL: URL = try await withCheckedThrowingContinuation { continuation in
            let session = ASWebAuthenticationSession(url: authURL,
                                                     callbackURLScheme: Self.redirectScheme) { url, error in
                self.session = nil

                if let error {
                    // canceledLogin 的原始值是 1；其余情况把系统文案透出
                    let code = (error as NSError).code
                    continuation.resume(throwing: code == 1
                                       ? GoogleAuthError.cancelled
                                       : GoogleAuthError.underlying(error.localizedDescription))
                    return
                }

                guard let url else {
                    continuation.resume(throwing: GoogleAuthError.badResponse)
                    return
                }
                continuation.resume(returning: url)
            }

            session.presentationContextProvider = self
            session.prefersEphemeralWebBrowserSession = true
            self.session = session

            // ASWebAuthenticationSession 必须在主线程启动；启动失败要立刻抛错，否则界面会一直转圈
            DispatchQueue.main.async {
                if !session.start() {
                    continuation.resume(throwing: GoogleAuthError.badResponse)
                }
            }
        }

        guard let components = URLComponents(url: callbackURL, resolvingAgainstBaseURL: false),
              let code = components.queryItems?.first(where: { $0.name == "code" })?.value else {
            throw GoogleAuthError.badResponse
        }

        let token = try await exchange(code: code, verifier: verifier)
        return try await fetchIdentity(accessToken: token)
    }

    // MARK: - 换 token / 取用户信息

    private func exchange(code: String, verifier: String) async throws -> String {
        var request = URLRequest(url: URL(string: "https://oauth2.googleapis.com/token")!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")

        let params = [
            "client_id": Self.clientID,
            "code": code,
            "code_verifier": verifier,
            "grant_type": "authorization_code",
            "redirect_uri": redirectURI
        ]
        request.httpBody = params
            .map { key, value in
                "\(key)=\(value.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? value)"
            }
            .joined(separator: "&")
            .data(using: .utf8)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let token = json["access_token"] as? String else {
            throw GoogleAuthError.tokenExchangeFailed
        }
        return token
    }

    private func fetchIdentity(accessToken: String) async throws -> GoogleIdentity {
        var request = URLRequest(url: URL(string: "https://www.googleapis.com/oauth2/v3/userinfo")!)
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw GoogleAuthError.userInfoFailed
        }
        guard let email = json["email"] as? String else {
            throw GoogleAuthError.userInfoFailed
        }

        return GoogleIdentity(email: email,
                              name: (json["name"] as? String) ?? email,
                              pictureURL: json["picture"] as? String,
                              boundAt: Date())
    }

    // MARK: - PKCE

    static func makeCodeVerifier() -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return Data(bytes).base64URLEncodedString()
    }

    static func codeChallenge(for verifier: String) -> String {
        let digest = SHA256.hash(data: Data(verifier.utf8))
        return Data(digest).base64URLEncodedString()
    }

    private static func authorizationURL(clientID: String,
                                         redirectURI: String,
                                         challenge: String) -> URL? {
        var components = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")
        components?.queryItems = [
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "redirect_uri", value: redirectURI),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "scope", value: "openid email profile"),
            URLQueryItem(name: "code_challenge", value: challenge),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "prompt", value: "select_account")
        ]
        return components?.url
    }
}

// MARK: - 展示授权页

extension GoogleAuthService: ASWebAuthenticationPresentationContextProviding {
    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        let scene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
        return scene?.keyWindow ?? ASPresentationAnchor()
    }
}

// MARK: - base64url

private extension Data {
    func base64URLEncodedString() -> String {
        base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
