import Foundation
import Security
import SwiftUI

struct Profile: Codable, Identifiable, Equatable {
    let id: UUID
    var username: String?
    var displayName: String?
    var avatarEmoji: String?
    var avatarColor: String?
    var name: String { displayName?.isEmpty == false ? displayName! : (username ?? "ユーザー") }
    var emoji: String { avatarEmoji ?? "🙂" }
    var tintHex: UInt32 { UInt32((avatarColor ?? "83AD91").trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0x83AD91 }
    enum CodingKeys: String, CodingKey { case id, username, displayName = "display_name", avatarEmoji = "avatar_emoji", avatarColor = "avatar_color" }
}

struct AuthSession: Codable { let accessToken: String; let refreshToken: String; let userID: UUID; let email: String? }
struct FriendRequest: Codable, Identifiable {
    let id: UUID
    let requesterID: UUID
    let addresseeID: UUID
    let status: String?
    let requester: Profile?
    let addressee: Profile?
    enum CodingKeys: String, CodingKey { case id, requesterID = "requester_id", addresseeID = "addressee_id", status, requester, addressee }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: AnyCodingKey.self)
        if let value = try c.decodeIfPresent(UUID.self, forKey: AnyCodingKey("id")) { id = value } else { id = try c.decode(UUID.self, forKey: AnyCodingKey("request_id")) }
        requesterID = try c.decode(UUID.self, forKey: AnyCodingKey("requester_id")); addresseeID = try c.decode(UUID.self, forKey: AnyCodingKey("addressee_id")); status = try c.decodeIfPresent(String.self, forKey: AnyCodingKey("status"))
        requester = try c.decodeIfPresent(Profile.self, forKey: AnyCodingKey("requester")) ?? Profile(id: requesterID, username: try c.decodeIfPresent(String.self, forKey: AnyCodingKey("requester_username")), displayName: try c.decodeIfPresent(String.self, forKey: AnyCodingKey("requester_display_name")), avatarEmoji: try c.decodeIfPresent(String.self, forKey: AnyCodingKey("requester_avatar_emoji")), avatarColor: try c.decodeIfPresent(String.self, forKey: AnyCodingKey("requester_avatar_color")))
        addressee = try c.decodeIfPresent(Profile.self, forKey: AnyCodingKey("addressee")) ?? Profile(id: addresseeID, username: try c.decodeIfPresent(String.self, forKey: AnyCodingKey("addressee_username")), displayName: try c.decodeIfPresent(String.self, forKey: AnyCodingKey("addressee_display_name")), avatarEmoji: try c.decodeIfPresent(String.self, forKey: AnyCodingKey("addressee_avatar_emoji")), avatarColor: try c.decodeIfPresent(String.self, forKey: AnyCodingKey("addressee_avatar_color")))
    }
    func encode(to encoder: Encoder) throws { var c = encoder.container(keyedBy: CodingKeys.self); try c.encode(id, forKey: .id); try c.encode(requesterID, forKey: .requesterID); try c.encode(addresseeID, forKey: .addresseeID); try c.encodeIfPresent(status, forKey: .status); try c.encodeIfPresent(requester, forKey: .requester); try c.encodeIfPresent(addressee, forKey: .addressee) }
}

private struct AnyCodingKey: CodingKey { let stringValue: String; let intValue: Int?; init(_ string: String) { stringValue = string; intValue = nil }; init?(stringValue: String) { self.init(stringValue) }; init?(intValue: Int) { stringValue = String(intValue); self.intValue = intValue } }
struct ConversationRecord: Codable, Identifiable { let id: UUID; var title: String?; var members: [Profile]? }
struct RemoteMessage: Codable, Identifiable { let id: UUID; let conversationID: UUID; let senderID: UUID; let body: String; let createdAt: Date; enum CodingKeys: String, CodingKey { case id, conversationID = "conversation_id", senderID = "sender_id", body, createdAt = "created_at" } }

struct APIError: LocalizedError { let message: String; var errorDescription: String? { message } }

final class KeychainStore {
    private let service = "jp.mellow.chat.session"
    func save(_ session: AuthSession) throws { let data = try JSONEncoder().encode(session); delete(); let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecValueData as String: data]; guard SecItemAdd(query as CFDictionary, nil) == errSecSuccess else { throw APIError(message: "セッションを保存できませんでした") } }
    func load() -> AuthSession? { let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]; var result: AnyObject?; guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }; return try? JSONDecoder().decode(AuthSession.self, from: data) }
    func delete() { SecItemDelete([kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service] as CFDictionary) }
}

@MainActor final class SupabaseClient: ObservableObject {
    static let shared = SupabaseClient()
    private let base = URL(string: "https://vxghlwzbmeugozlquffc.supabase.co")!
    private let key = "sb_publishable_7gIQg6Y8Ys1AQjJy99ER6g_IkHbaHex"
    private let keychain = KeychainStore()
    @Published private(set) var session: AuthSession?
    private let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let value = try container.decode(String.self)
            let fractional = ISO8601DateFormatter()
            fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let date = fractional.date(from: value) { return date }
            let standard = ISO8601DateFormatter()
            standard.formatOptions = [.withInternetDateTime]
            if let date = standard.date(from: value) { return date }
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Invalid ISO-8601 date")
        }
        return d
    }()
    init() { session = keychain.load() }
    var userID: UUID? { session?.userID }
    func restore() async { guard let old = session else { return }; do { let renewed = try await refresh(old.refreshToken); session = renewed; try? keychain.save(renewed) } catch { session = nil; keychain.delete() } }
    func signUp(email: String, password: String, displayName: String) async throws {
        let value = try await request(path: "/auth/v1/signup", method: "POST", body: ["email": email, "password": password, "data": ["display_name": displayName]] as [String: Any], authenticated: false)
        guard let response = value as? [String: Any], response["access_token"] as? String != nil else {
            throw APIError(message: "登録しました。確認メールのリンクを開いてからログインしてください。")
        }
        try setSession(value, email: email)
    }
    func signIn(email: String, password: String) async throws { let value = try await request(path: "/auth/v1/token?grant_type=password", method: "POST", body: ["email": email, "password": password], authenticated: false); try setSession(value, email: email) }
    private func refresh(_ token: String) async throws -> AuthSession { let value = try await request(path: "/auth/v1/token?grant_type=refresh_token", method: "POST", body: ["refresh_token": token], authenticated: false); return try makeSession(value, email: session?.email) }
    func signOut() async { if session != nil { _ = try? await request(path: "/auth/v1/logout", method: "POST", body: nil, authenticated: true) }; session = nil; keychain.delete() }
    private func setSession(_ value: Any, email: String?) throws { let s = try makeSession(value, email: email); session = s; try keychain.save(s) }
    private func makeSession(_ value: Any, email: String?) throws -> AuthSession { guard let d = value as? [String: Any], let access = d["access_token"] as? String, let refresh = d["refresh_token"] as? String, let user = d["user"] as? [String: Any], let id = UUID(uuidString: user["id"] as? String ?? "") else { throw APIError(message: "認証応答が不正です") }; return AuthSession(accessToken: access, refreshToken: refresh, userID: id, email: email ?? user["email"] as? String) }
    private func request(path: String, method: String, body: [String: Any]?, authenticated: Bool, retryOnUnauthorized: Bool = true) async throws -> Any {
        guard let url = URL(string: base.absoluteString + path) else { throw APIError(message: "URLが不正です") }
        var r = URLRequest(url: url)
        r.httpMethod = method
        r.setValue(key, forHTTPHeaderField: "apikey")
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if authenticated {
            guard let token = session?.accessToken else { throw APIError(message: "ログインが必要です") }
            r.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        if let body { r.httpBody = try JSONSerialization.data(withJSONObject: body) }
        let (data, response) = try await URLSession.shared.data(for: r)
        guard let http = response as? HTTPURLResponse else { throw APIError(message: "通信応答がありません") }
        if http.statusCode == 401, authenticated, retryOnUnauthorized, let token = session?.refreshToken {
            let renewed = try await refresh(token)
            session = renewed
            try keychain.save(renewed)
            return try await request(path: path, method: method, body: body, authenticated: true, retryOnUnauthorized: false)
        }
        guard (200..<300).contains(http.statusCode) else {
            let detail = String(data: data, encoding: .utf8) ?? "HTTP \(http.statusCode)"
            throw APIError(message: detail)
        }
        return data.isEmpty ? NSNull() : (try JSONSerialization.jsonObject(with: data))
    }
    private func rest<T: Decodable>(_ path: String, method: String = "GET", body: [String: Any]? = nil) async throws -> [T] { let value = try await request(path: path, method: method, body: body, authenticated: true); guard let data = try? JSONSerialization.data(withJSONObject: value), let rows = try? decoder.decode([T].self, from: data) else { throw APIError(message: "サーバーデータの形式が不正です") }; return rows }
    func profiles(ids: [UUID]) async throws -> [Profile] { guard !ids.isEmpty else { return [] }; var c = URLComponents(string: base.absoluteString + "/rest/v1/profiles")!; c.queryItems = [URLQueryItem(name: "id", value: "in.(\(ids.map(\.uuidString).joined(separator: ",")))"), URLQueryItem(name: "select", value: "id,username,display_name,avatar_emoji,avatar_color"), URLQueryItem(name: "limit", value: "100")]; return try await rest(c.url!.relativePath + "?" + c.url!.query!) }
    func friends() async throws -> [Profile] { guard let me = userID else { return [] }; var c = URLComponents(string: base.absoluteString + "/rest/v1/friendships")!; c.queryItems = [URLQueryItem(name: "or", value: "(user_id.eq.\(me.uuidString),friend_id.eq.\(me.uuidString))"), URLQueryItem(name: "select", value: "user_id,friend_id"), URLQueryItem(name: "limit", value: "100")]; struct Link: Codable { let userID: UUID; let friendID: UUID; enum CodingKeys: String, CodingKey { case userID = "user_id", friendID = "friend_id" } }; let links: [Link] = try await rest(c.url!.relativePath + "?" + c.url!.query!); return try await profiles(ids: links.map { $0.userID == me ? $0.friendID : $0.userID }) }
    func searchProfiles(_ term: String) async throws -> [Profile] { try await rest("/rest/v1/rpc/search_profiles", method: "POST", body: ["search_term": term]) }
    func sendRequest(to id: UUID) async throws { _ = try await request(path: "/rest/v1/rpc/send_friend_request", method: "POST", body: ["target_user_id": id.uuidString], authenticated: true) }
    func requestList() async throws -> [FriendRequest] { try await rest("/rest/v1/rpc/list_friend_requests", method: "POST", body: [:]) }
    func respond(_ id: UUID, accept: Bool) async throws { _ = try await request(path: "/rest/v1/rpc/respond_to_friend_request", method: "POST", body: ["request_id": id.uuidString, "accept_request": accept], authenticated: true) }
    func removeFriend(_ id: UUID) async throws { _ = try await request(path: "/rest/v1/rpc/remove_friend", method: "POST", body: ["target_user_id": id.uuidString], authenticated: true) }
    func createConversation(with id: UUID) async throws -> UUID { let value = try await request(path: "/rest/v1/rpc/create_direct_conversation", method: "POST", body: ["target_user_id": id.uuidString], authenticated: true); if let s = value as? String, let u = UUID(uuidString: s) { return u }; if let d = value as? [String: Any], let s = (d["id"] as? String) ?? (d["conversation_id"] as? String), let u = UUID(uuidString: s) { return u }; throw APIError(message: "会話を作成できませんでした") }
    func conversations() async throws -> [ConversationRecord] { guard let me = userID else { return [] }; struct Member: Codable { let conversationID: UUID; enum CodingKeys: String, CodingKey { case conversationID = "conversation_id" } }; var c = URLComponents(string: base.absoluteString + "/rest/v1/conversation_members")!; c.queryItems = [URLQueryItem(name: "user_id", value: "eq.\(me.uuidString)"), URLQueryItem(name: "select", value: "conversation_id"), URLQueryItem(name: "limit", value: "100")]; let ms: [Member] = try await rest(c.url!.relativePath + "?" + c.url!.query!); guard !ms.isEmpty else { return [] }; var q = URLComponents(string: base.absoluteString + "/rest/v1/conversations")!; q.queryItems = [URLQueryItem(name: "id", value: "in.(\(ms.map { $0.conversationID.uuidString }.joined(separator: ",")))"), URLQueryItem(name: "select", value: "id"), URLQueryItem(name: "limit", value: "100")]; return try await rest(q.url!.relativePath + "?" + q.url!.query!) }
    func conversationProfiles(for conversation: UUID) async throws -> [Profile] {
        struct Member: Codable { let userID: UUID; enum CodingKeys: String, CodingKey { case userID = "user_id" } }
        var c = URLComponents(string: base.absoluteString + "/rest/v1/conversation_members")!
        c.queryItems = [URLQueryItem(name: "conversation_id", value: "eq.\(conversation.uuidString)"), URLQueryItem(name: "select", value: "user_id"), URLQueryItem(name: "limit", value: "20")]
        let members: [Member] = try await rest(c.url!.relativePath + "?" + c.url!.query!)
        return try await profiles(ids: members.map(\.userID))
    }
    func messages(for conversation: UUID) async throws -> [RemoteMessage] { var c = URLComponents(string: base.absoluteString + "/rest/v1/messages")!; c.queryItems = [URLQueryItem(name: "conversation_id", value: "eq.\(conversation.uuidString)"), URLQueryItem(name: "select", value: "id,conversation_id,sender_id,body,created_at"), URLQueryItem(name: "order", value: "created_at.asc"), URLQueryItem(name: "limit", value: "100")]; return try await rest(c.url!.relativePath + "?" + c.url!.query!) }
    func sendMessage(conversation: UUID, body: String) async throws { guard let userID else { throw APIError(message: "ログインが必要です") }; _ = try await request(path: "/rest/v1/messages", method: "POST", body: ["conversation_id": conversation.uuidString, "sender_id": userID.uuidString, "body": body], authenticated: true) }
}

struct ChatMessage: Identifiable, Equatable { let id: UUID; let text: String; let isOutgoing: Bool; let sentAt: Date; var shortTime: String { sentAt.formatted(date: .omitted, time: .shortened) } }
struct Chat: Identifiable, Equatable { let id: UUID; var name: String; var emoji: String; var tintHex: UInt32; var isOnline: Bool; var unreadCount: Int; var messages: [ChatMessage]; var preview: String { messages.last?.text ?? "メッセージを送ってみましょう" }; var lastActivity: Date { messages.last?.sentAt ?? .distantPast }; var listTime: String { messages.last?.sentAt.formatted(date: .omitted, time: .shortened) ?? "今" } }
struct Friend: Identifiable, Equatable { let id: UUID; var name: String; var emoji: String; var tintHex: UInt32; var isOnline: Bool }

@MainActor final class ChatStore: ObservableObject {
    @Published var chats: [Chat] = []; @Published var friends: [Friend] = []; @Published var requestResults: [Profile] = []; @Published var incomingRequests: [FriendRequest] = []; @Published var errorMessage: String?; @Published var isLoading = false
    let api = SupabaseClient.shared
    func loadAll() async { isLoading = true; defer { isLoading = false }; do { let fs = try await api.friends(); friends = fs.map { Friend(id: $0.id, name: $0.name, emoji: $0.emoji, tintHex: $0.tintHex, isOnline: false) }; let cs = try await api.conversations(); var loaded: [Chat] = []; for c in cs { let ms = try await api.messages(for: c.id); let ps = try await api.conversationProfiles(for: c.id); let other = ps.first(where: { $0.id != api.userID }); loaded.append(Chat(id: c.id, name: other?.name ?? "会話", emoji: other?.emoji ?? "🙂", tintHex: other?.tintHex ?? 0x83AD91, isOnline: false, unreadCount: 0, messages: ms.map { ChatMessage(id: $0.id, text: $0.body, isOutgoing: $0.senderID == api.userID, sentAt: $0.createdAt) })) }; chats = loaded.sorted { $0.lastActivity > $1.lastActivity }; let requests = try await api.requestList(); incomingRequests = requests.filter { $0.addresseeID == api.userID && $0.status == "pending" } } catch { errorMessage = error.localizedDescription } }
    func poll() async { guard api.userID != nil else { return }; await loadAll() }
    func search(_ term: String) async { guard !term.trimmingCharacters(in: .whitespaces).isEmpty else { requestResults = []; return }; do { requestResults = try await api.searchProfiles(term) } catch { errorMessage = error.localizedDescription } }
    func add(_ id: UUID) async { do { try await api.sendRequest(to: id); requestResults = [] } catch { errorMessage = error.localizedDescription } }
    func respond(_ request: FriendRequest, accept: Bool) async { do { try await api.respond(request.id, accept: accept); await loadAll() } catch { errorMessage = error.localizedDescription } }
    func remove(_ id: UUID) async { do { try await api.removeFriend(id); await loadAll() } catch { errorMessage = error.localizedDescription } }
    func start(_ id: UUID) async -> UUID? { do { let c = try await api.createConversation(with: id); await loadAll(); return c } catch { errorMessage = error.localizedDescription; return nil } }
    func send(_ text: String, to id: UUID) async { let t = text.trimmingCharacters(in: .whitespacesAndNewlines); guard !t.isEmpty else { return }; do { try await api.sendMessage(conversation: id, body: t); await poll() } catch { errorMessage = error.localizedDescription } }
    func clear() { chats = []; friends = []; incomingRequests = []; requestResults = [] }
}
