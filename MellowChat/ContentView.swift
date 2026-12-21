import SwiftUI
import Combine

// MARK: - Models

struct ChatMessage: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var text: String
    var isOutgoing: Bool
    var sentAt: Date

    var shortTime: String {
        sentAt.formatted(date: .omitted, time: .shortened)
    }
}

struct Chat: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var name: String
    var emoji: String
    var tintHex: UInt32
    var isOnline: Bool
    var unreadCount: Int
    var messages: [ChatMessage]

    var preview: String {
        messages.last?.text ?? "メッセージを送ってみましょう"
    }

    var lastActivity: Date {
        messages.last?.sentAt ?? .distantFuture
    }

    var listTime: String {
        guard !messages.isEmpty else { return "今" }
        if Calendar.current.isDateInToday(lastActivity) {
            return lastActivity.formatted(date: .omitted, time: .shortened)
        }
        if Calendar.current.isDateInYesterday(lastActivity) {
            return "昨日"
        }
        return lastActivity.formatted(date: .numeric, time: .omitted)
    }
}

struct Friend: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var name: String
    var emoji: String
    var tintHex: UInt32
    var isOnline: Bool
}

final class ChatStore: ObservableObject {
    @Published var chats: [Chat] {
        didSet { saveChats() }
    }
    @Published var friends: [Friend] {
        didSet { saveFriends() }
    }

    private let chatStorageKey = "mellow.swiftui.chats.v1"
    private let friendStorageKey = "mellow.swiftui.friends.v1"

    init() {
        if let data = UserDefaults.standard.data(forKey: chatStorageKey),
           let saved = try? JSONDecoder().decode([Chat].self, from: data) {
            chats = saved
        } else {
            chats = Self.sampleChats()
        }
        if let data = UserDefaults.standard.data(forKey: friendStorageKey),
           let saved = try? JSONDecoder().decode([Friend].self, from: data) {
            friends = saved
        } else {
            friends = Self.sampleFriends()
        }
    }

    func markRead(_ chatID: UUID) {
        guard let index = chats.firstIndex(where: { $0.id == chatID }) else { return }
        guard chats[index].unreadCount != 0 else { return }
        chats[index].unreadCount = 0
    }

    func send(_ text: String, to chatID: UUID) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let index = chats.firstIndex(where: { $0.id == chatID }) else { return }
        chats[index].messages.append(
            ChatMessage(text: trimmed, isOutgoing: true, sentAt: Date())
        )
        chats[index].unreadCount = 0
    }

    func addChat(named name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        chats.insert(
            Chat(
                name: trimmed,
                emoji: "🙂",
                tintHex: 0x83AD91,
                isOnline: false,
                unreadCount: 0,
                messages: []
            ),
            at: 0
        )
    }

    @discardableResult
    func addFriend(named name: String) -> Bool {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              !friends.contains(where: { $0.name.localizedCaseInsensitiveCompare(trimmed) == .orderedSame }) else {
            return false
        }
        friends.insert(Friend(name: trimmed, emoji: "🙂", tintHex: 0x83AD91, isOnline: false), at: 0)
        return true
    }

    func removeFriend(_ friendID: UUID) {
        friends.removeAll { $0.id == friendID }
    }

    func startChat(with friendID: UUID) -> UUID? {
        guard let friend = friends.first(where: { $0.id == friendID }) else { return nil }
        if let existing = chats.first(where: { $0.name.localizedCaseInsensitiveCompare(friend.name) == .orderedSame }) {
            return existing.id
        }
        let chat = Chat(
            name: friend.name,
            emoji: friend.emoji,
            tintHex: friend.tintHex,
            isOnline: friend.isOnline,
            unreadCount: 0,
            messages: []
        )
        chats.insert(chat, at: 0)
        return chat.id
    }

    private func saveChats() {
        guard let data = try? JSONEncoder().encode(chats) else { return }
        UserDefaults.standard.set(data, forKey: chatStorageKey)
    }

    private func saveFriends() {
        guard let data = try? JSONEncoder().encode(friends) else { return }
        UserDefaults.standard.set(data, forKey: friendStorageKey)
    }

    private static func sampleChats() -> [Chat] {
        let now = Date()
        func message(_ text: String, outgoing: Bool = false, minutesAgo: Double) -> ChatMessage {
            ChatMessage(
                text: text,
                isOutgoing: outgoing,
                sentAt: now.addingTimeInterval(-minutesAgo * 60)
            )
        }

        return [
            Chat(
                name: "みか", emoji: "🌷", tintHex: 0xE9A4A6, isOnline: true, unreadCount: 2,
                messages: [
                    message("おはよう！この前のカフェ、すごくよかったね ☕", minutesAgo: 8),
                    message("うん！雰囲気もよかったし、ケーキもおいしかった！", outgoing: true, minutesAgo: 6),
                    message("ありがとう！また連絡するね", minutesAgo: 4)
                ]
            ),
            Chat(
                name: "そうた", emoji: "🧢", tintHex: 0x7194AD, isOnline: true, unreadCount: 1,
                messages: [message("週末の予定どうする？", minutesAgo: 52)]
            ),
            Chat(
                name: "家族", emoji: "🏠", tintHex: 0xD6A96F, isOnline: false, unreadCount: 0,
                messages: [message("母：写真送っておいたよ〜", minutesAgo: 60 * 26)]
            ),
            Chat(
                name: "ゆき", emoji: "🐈", tintHex: 0xA58BB9, isOnline: false, unreadCount: 0,
                messages: [message("スタンプ", minutesAgo: 60 * 30)]
            ),
            Chat(
                name: "週末おでかけ", emoji: "🌿", tintHex: 0x76A78B, isOnline: false, unreadCount: 0,
                messages: [message("りょう：いいね！そこ行こう", minutesAgo: 60 * 72)]
            ),
            Chat(
                name: "けん", emoji: "🎧", tintHex: 0xD18C66, isOnline: false, unreadCount: 0,
                messages: [message("了解です！", minutesAgo: 60 * 120)]
            )
        ]
    }

    private static func sampleFriends() -> [Friend] {
        [
            Friend(name: "みか", emoji: "🌷", tintHex: 0xE9A4A6, isOnline: true),
            Friend(name: "そうた", emoji: "🧢", tintHex: 0x7194AD, isOnline: true),
            Friend(name: "ゆき", emoji: "🐈", tintHex: 0xA58BB9, isOnline: false),
            Friend(name: "けん", emoji: "🎧", tintHex: 0xD18C66, isOnline: false)
        ]
    }
}

// MARK: - Main screen

private enum MainTab: String, CaseIterable, Identifiable {
    case talk
    case friends
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .talk: return "トーク"
        case .friends: return "友だち"
        case .settings: return "設定"
        }
    }

    var symbol: String {
        switch self {
        case .talk: return "bubble.left.and.bubble.right.fill"
        case .friends: return "person.2.fill"
        case .settings: return "gearshape.fill"
        }
    }
}

struct ContentView: View {
    @StateObject private var store = ChatStore()
    @State private var searchText = ""
    @State private var selectedTab: MainTab = .talk
    @State private var showNewChat = false
    @State private var newChatName = ""
    @State private var showAddFriend = false
    @State private var newFriendName = ""
    @State private var showFeatureAlert = false
    @State private var featureAlertTitle = ""
    @State private var path: [UUID] = []

    private var filteredChats: [Chat] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let result = store.chats.sorted { $0.lastActivity > $1.lastActivity }
        guard !query.isEmpty else { return result }
        return result.filter { $0.name.localizedCaseInsensitiveContains(query) || $0.preview.localizedCaseInsensitiveContains(query) }
    }

    private var filteredFriends: [Friend] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let result = store.friends.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        guard !query.isEmpty else { return result }
        return result.filter { $0.name.localizedCaseInsensitiveContains(query) }
    }

    private var canAddFriend: Bool {
        let name = newFriendName.trimmingCharacters(in: .whitespacesAndNewlines)
        return !name.isEmpty && !store.friends.contains {
            $0.name.localizedCaseInsensitiveCompare(name) == .orderedSame
        }
    }

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                header
                searchField

                HStack {
                    Text(selectedTab == .talk ? "メッセージ" : "友だち  \(filteredFriends.count)")
                        .font(.system(size: 11, weight: .bold))
                        .tracking(1.1)
                        .foregroundStyle(Color(hex: 0x9AA39E))
                    Spacer()
                }
                .padding(.horizontal, 22)
                .padding(.top, 17)
                .padding(.bottom, 6)

                if selectedTab == .talk {
                    ScrollView {
                        LazyVStack(spacing: 2) {
                            ForEach(filteredChats) { chat in
                                NavigationLink(value: chat.id) {
                                    ConversationRow(chat: chat)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 9)
                        .padding(.bottom, 12)
                    }
                    .scrollIndicators(.hidden)
                } else {
                    friendsList
                }

                HStack(spacing: 10) {
                    Text("自")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(.white)
                        .frame(width: 42, height: 42)
                        .background(Color(hex: 0x819C8B), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                    VStack(alignment: .leading, spacing: 3) {
                        Text("自分")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(Color(hex: 0x18211D))
                        Text("いつでも話せます")
                            .font(.system(size: 10))
                            .foregroundStyle(Color(hex: 0x9AA39E))
                    }
                    Spacer()
                    Image(systemName: "ellipsis")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(Color(hex: 0x9AA39E))
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
                .overlay(alignment: .top) { Color(hex: 0xEDF0EE).frame(height: 1) }
            }
            .background(Color(hex: 0xFFFFFF))
            .safeAreaInset(edge: .bottom, spacing: 0) {
                GlassTabBar(selectedTab: selectedTab, onSelect: selectTab)
                    .padding(.horizontal, 18)
                    .padding(.top, 8)
                    .padding(.bottom, 8)
                    .background {
                        LinearGradient(
                            colors: [Color.white.opacity(0), Color.white.opacity(0.76)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .ignoresSafeArea(edges: .bottom)
                    }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: UUID.self) { chatID in
                ChatDetailView(store: store, chatID: chatID)
            }
            .alert("新しいチャット", isPresented: $showNewChat) {
                TextField("相手の名前", text: $newChatName)
                Button("作成") {
                    store.addChat(named: newChatName)
                    if let added = store.chats.first { path.append(added.id) }
                    newChatName = ""
                }
                Button("キャンセル", role: .cancel) { newChatName = "" }
            } message: {
                Text("チャット相手の名前を入力してください。")
            }
            .alert(featureAlertTitle, isPresented: $showFeatureAlert) {
                Button("OK", role: .cancel) { }
            } message: {
                Text("この機能は次のステップで追加できます。")
            }
            .sheet(isPresented: $showAddFriend) {
                NavigationStack {
                    Form {
                        Section("友だち") {
                            TextField("名前", text: $newFriendName)
                                .textInputAutocapitalization(.never)
                            if !newFriendName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !canAddFriend {
                                Text("この友だちは追加済みです")
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .navigationTitle("友だちを追加")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("キャンセル") { newFriendName = ""; showAddFriend = false }
                        }
                        ToolbarItem(placement: .confirmationAction) {
                            Button("追加") {
                                store.addFriend(named: newFriendName)
                                newFriendName = ""
                                showAddFriend = false
                            }
                            .disabled(!canAddFriend)
                        }
                    }
                }
                .presentationDetents([.medium])
            }
        }
        .tint(Color(hex: 0x06C755))
    }

    private var header: some View {
        HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(Color(hex: 0x06C755))
                .frame(width: 32, height: 32)
                .overlay {
                    Text("m")
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .rotationEffect(.degrees(-5))
                }

            Text("mellow")
                .font(.system(size: 21, weight: .bold, design: .rounded))
                .tracking(-0.5)
                .foregroundStyle(Color(hex: 0x18211D))

            Spacer()

            Button {
                if selectedTab == .friends {
                    showAddFriend = true
                } else {
                    showNewChat = true
                }
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(Color(hex: 0x53605A))
                    .frame(width: 38, height: 38)
                    .background(Color(hex: 0xF4F7F5), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            }
            .accessibilityLabel(selectedTab == .friends ? "友だちを追加" : "新しいチャット")
        }
        .padding(.horizontal, 22)
        .frame(height: 70)
    }

    private var searchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(Color(hex: 0xA0AAA4))
            TextField(selectedTab == .friends ? "友だちを検索" : "メッセージを検索", text: $searchText)
                .font(.system(size: 14))
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
        }
        .padding(.horizontal, 14)
        .frame(height: 42)
        .background(Color(hex: 0xF4F6F5), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
        .padding(.horizontal, 18)
    }

    private var friendsList: some View {
        Group {
            if filteredFriends.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "person.2")
                        .font(.system(size: 30))
                        .foregroundStyle(Color(hex: 0x06C755))
                    Text(searchText.isEmpty ? "まだ友だちがいません" : "友だちが見つかりません")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Color(hex: 0x526057))
                    Button("友だちを追加") { showAddFriend = true }
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color(hex: 0x049E43))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(filteredFriends) { friend in
                            FriendRow(
                                friend: friend,
                                onMessage: { openConversation(with: friend) },
                                onRemove: { store.removeFriend(friend.id) }
                            )
                        }
                    }
                    .padding(.horizontal, 9)
                    .padding(.bottom, 12)
                }
                .scrollIndicators(.hidden)
            }
        }
    }

    private func openConversation(with friend: Friend) {
        guard let chatID = store.startChat(with: friend.id) else { return }
        selectedTab = .talk
        searchText = ""
        path.append(chatID)
    }

    private func selectTab(_ tab: MainTab) {
        guard tab != .settings else {
            featureAlertTitle = tab.title
            showFeatureAlert = true
            return
        }
        selectedTab = tab
        searchText = ""
    }
}

// MARK: - Conversation list row

private struct ConversationRow: View {
    let chat: Chat

    var body: some View {
        HStack(spacing: 12) {
            AvatarView(chat: chat, size: 48, showsOnline: true)

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 8) {
                    Text(chat.name)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Color(hex: 0x18211D))
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Text(chat.listTime)
                        .font(.system(size: 10))
                        .foregroundStyle(Color(hex: 0xA2AAA5))
                }

                HStack(spacing: 8) {
                    Text(chat.preview)
                        .font(.system(size: 12))
                        .foregroundStyle(Color(hex: 0x929B96))
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    if chat.unreadCount > 0 {
                        Text("\(chat.unreadCount)")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 19, height: 19)
                            .background(Color(hex: 0x06C755), in: Circle())
                    }
                }
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 12)
        .background(Color.clear, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
    }
}

private struct FriendRow: View {
    let friend: Friend
    let onMessage: () -> Void
    let onRemove: () -> Void
    @State private var confirmRemove = false

    var body: some View {
        HStack(spacing: 12) {
            Text(friend.emoji)
                .font(.system(size: 21))
                .frame(width: 48, height: 48)
                .background(Color(hex: friend.tintHex), in: RoundedRectangle(cornerRadius: 17, style: .continuous))
                .overlay(alignment: .bottomTrailing) {
                    if friend.isOnline {
                        Circle().fill(Color(hex: 0x20CF70)).frame(width: 11, height: 11)
                            .overlay(Circle().stroke(.white, lineWidth: 2))
                            .offset(x: 1, y: 1)
                    }
                }

            VStack(alignment: .leading, spacing: 4) {
                Text(friend.name)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Color(hex: 0x18211D))
                Text(friend.isOnline ? "オンライン" : "友だち")
                    .font(.system(size: 11))
                    .foregroundStyle(friend.isOnline ? Color(hex: 0x20B961) : Color(hex: 0x929B96))
            }
            Spacer(minLength: 4)

            Button(action: onMessage) {
                Label("トーク", systemImage: "bubble.left")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color(hex: 0x049E43))
                    .padding(.horizontal, 11)
                    .padding(.vertical, 8)
                    .background(Color(hex: 0xEAF8EF), in: Capsule())
            }
            .buttonStyle(.plain)

            Button { confirmRemove = true } label: {
                Image(systemName: "minus.circle")
                    .font(.system(size: 17))
                    .foregroundStyle(Color(hex: 0xA0AAA4))
                    .frame(width: 28, height: 36)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("友だちを削除")
            .confirmationDialog("友だちを削除", isPresented: $confirmRemove, titleVisibility: .visible) {
                Button("削除", role: .destructive, action: onRemove)
                Button("キャンセル", role: .cancel) { }
            } message: {
                Text("\(friend.name)を友だち一覧から削除します。")
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 12)
        .contentShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
    }
}

private struct AvatarView: View {
    let chat: Chat
    var size: CGFloat = 48
    var showsOnline = false

    var body: some View {
        Text(chat.emoji)
            .font(.system(size: size * 0.43))
            .frame(width: size, height: size)
            .background(Color(hex: chat.tintHex), in: RoundedRectangle(cornerRadius: size * 0.35, style: .continuous))
            .overlay(alignment: .bottomTrailing) {
                if showsOnline && chat.isOnline {
                    Circle()
                        .fill(Color(hex: 0x20CF70))
                        .frame(width: size * 0.24, height: size * 0.24)
                        .overlay(Circle().stroke(.white, lineWidth: 2))
                        .offset(x: 2, y: 2)
                }
            }
            .accessibilityHidden(true)
    }
}

// MARK: - Liquid Glass-style bottom bar

private struct GlassTabBar: View {
    let selectedTab: MainTab
    let onSelect: (MainTab) -> Void

    var body: some View {
        HStack(spacing: 7) {
            ForEach(MainTab.allCases) { tab in
                Button {
                    onSelect(tab)
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: tab.symbol)
                            .font(.system(size: 19, weight: selectedTab == tab ? .semibold : .regular))
                        Text(tab.title)
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .foregroundStyle(selectedTab == tab ? Color(hex: 0x049E43) : Color(hex: 0x89958E))
                    .frame(maxWidth: .infinity)
                    .frame(height: 56)
                    .background {
                        if selectedTab == tab {
                            RoundedRectangle(cornerRadius: 17, style: .continuous)
                                .fill(Color(hex: 0x06C755).opacity(0.12))
                                .overlay {
                                    RoundedRectangle(cornerRadius: 17, style: .continuous)
                                        .stroke(.white.opacity(0.85), lineWidth: 1)
                                }
                        }
                    }
                    .contentShape(RoundedRectangle(cornerRadius: 17, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab.title)
                .accessibilityAddTraits(selectedTab == tab ? .isSelected : [])
            }
        }
        .padding(7)
        .background {
            Capsule(style: .continuous)
                .fill(.ultraThinMaterial)
                .overlay {
                    Capsule(style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [Color.white.opacity(0.58), Color.white.opacity(0.14), Color(hex: 0xEAF7EE).opacity(0.20)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                }
                .overlay {
                    Capsule(style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                colors: [Color.white.opacity(0.96), Color.white.opacity(0.38), Color(hex: 0xDCE8DF).opacity(0.72)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1
                        )
                }
                .shadow(color: Color(hex: 0x264431).opacity(0.13), radius: 18, x: 0, y: 8)
                .shadow(color: .white.opacity(0.75), radius: 1, x: 0, y: -1)
        }
    }
}

// MARK: - Chat detail

private struct ChatDetailView: View {
    @ObservedObject var store: ChatStore
    let chatID: UUID

    @Environment(\.dismiss) private var dismiss
    @FocusState private var inputFocused: Bool
    @State private var draft = ""

    private var chat: Chat? {
        store.chats.first { $0.id == chatID }
    }

    var body: some View {
        Group {
            if let chat {
                conversation(chat)
            } else {
                ContentUnavailableView("チャットが見つかりません", systemImage: "bubble.left.and.bubble.right")
            }
        }
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { store.markRead(chatID) }
    }

    private func conversation(_ chat: Chat) -> some View {
        VStack(spacing: 0) {
            detailHeader(chat)
            messageHistory(chat)
            composer
        }
        .background(Color(hex: 0xF8FAF9))
        .ignoresSafeArea(.keyboard, edges: .bottom)
    }

    private func detailHeader(_ chat: Chat) -> some View {
        HStack(spacing: 11) {
            Button { dismiss() } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 19, weight: .medium))
                    .foregroundStyle(Color(hex: 0x627067))
                    .frame(width: 32, height: 38)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("戻る")

            AvatarView(chat: chat, size: 42, showsOnline: true)

            VStack(alignment: .leading, spacing: 3) {
                Text(chat.name)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Color(hex: 0x18211D))
                Text(chat.isOnline ? "オンライン" : "メッセージ")
                    .font(.system(size: 11, weight: chat.isOnline ? .medium : .regular))
                    .foregroundStyle(chat.isOnline ? Color(hex: 0x20B961) : Color(hex: 0x89938E))
            }

            Spacer()

            Button { } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(Color(hex: 0x53605A))
                    .frame(width: 38, height: 38)
                    .background(Color(hex: 0xF4F7F5), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            }
            .accessibilityLabel("メニュー")
        }
        .padding(.horizontal, 13)
        .frame(height: 66)
        .background(.white)
        .overlay(alignment: .bottom) { Color(hex: 0xEDF0EE).frame(height: 1) }
    }

    private func messageHistory(_ chat: Chat) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 12) {
                    Text("今日")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Color(hex: 0x6E7B73))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color(hex: 0xE7ECE8).opacity(0.9), in: Capsule())
                        .padding(.bottom, 10)

                    ForEach(chat.messages) { message in
                        MessageBubble(message: message, chat: chat)
                            .id(message.id)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 22)
                .padding(.bottom, 20)
            }
            .scrollIndicators(.hidden)
            .background {
                Color(hex: 0xF8FAF9)
                    .overlay {
                        DotPattern()
                            .allowsHitTesting(false)
                    }
            }
            .onAppear {
                if let last = chat.messages.last {
                    proxy.scrollTo(last.id, anchor: .bottom)
                }
            }
            .onChange(of: chat.messages.count) { _, _ in
                if let last = chat.messages.last {
                    withAnimation(.easeOut(duration: 0.22)) {
                        proxy.scrollTo(last.id, anchor: .bottom)
                    }
                }
            }
        }
    }

    private var composer: some View {
        HStack(alignment: .bottom, spacing: 9) {
            Button { } label: {
                Image(systemName: "plus")
                    .font(.system(size: 20, weight: .regular))
                    .foregroundStyle(Color(hex: 0x89958D))
                    .frame(width: 34, height: 40)
            }
            .accessibilityLabel("添付")

            HStack(alignment: .bottom, spacing: 8) {
                TextField("メッセージを入力", text: $draft, axis: .vertical)
                    .font(.system(size: 14))
                    .lineLimit(1...4)
                    .focused($inputFocused)
                    .submitLabel(.send)
                    .onSubmit(sendMessage)
                    .padding(.vertical, 8)

                Button(action: sendMessage) {
                    Image(systemName: "paperplane.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 35, height: 35)
                        .background(Color(hex: 0x06C755), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .accessibilityLabel("送信")
                .padding(.bottom, 2)
            }
            .padding(.leading, 14)
            .padding(.trailing, 6)
            .background(Color(hex: 0xFBFCFB), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(Color(hex: 0xE7ECE8), lineWidth: 1)
            }
        }
        .padding(.horizontal, 10)
        .padding(.top, 12)
        .padding(.bottom, 10)
        .background(.white)
        .overlay(alignment: .top) { Color(hex: 0xEDF0EE).frame(height: 1) }
    }

    private func sendMessage() {
        store.send(draft, to: chatID)
        draft = ""
        inputFocused = true
    }
}

private struct MessageBubble: View {
    let message: ChatMessage
    let chat: Chat

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            if message.isOutgoing {
                Spacer(minLength: 34)
            } else {
                AvatarView(chat: chat, size: 27)
            }

            VStack(alignment: message.isOutgoing ? .trailing : .leading, spacing: 4) {
                if !message.isOutgoing {
                    Text(chat.name)
                        .font(.system(size: 10))
                        .foregroundStyle(Color(hex: 0x8A958E))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.leading, 3)
                }

                Text(message.text)
                    .font(.system(size: 13))
                    .lineSpacing(5)
                    .foregroundStyle(Color(hex: 0x18211D))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(
                        message.isOutgoing ? Color(hex: 0xB7F28A) : .white,
                        in: RoundedRectangle(cornerRadius: 17, style: .continuous)
                    )
                    .clipShape(
                        UnevenRoundedRectangle(
                            topLeadingRadius: 17,
                            bottomLeadingRadius: message.isOutgoing ? 17 : 5,
                            bottomTrailingRadius: message.isOutgoing ? 5 : 17,
                            topTrailingRadius: 17,
                            style: .continuous
                        )
                    )
                    .shadow(color: Color(hex: 0x23402D).opacity(0.04), radius: 5, x: 0, y: 2)

                HStack(spacing: 4) {
                    if message.isOutgoing {
                        Text("既読 ·")
                    }
                    Text(message.shortTime)
                }
                .font(.system(size: 9))
                .foregroundStyle(Color(hex: 0x9BA49E))
            }
            .frame(maxWidth: 280, alignment: message.isOutgoing ? .trailing : .leading)

            if !message.isOutgoing {
                Spacer(minLength: 34)
            }
        }
        .frame(maxWidth: .infinity, alignment: message.isOutgoing ? .trailing : .leading)
    }
}

private struct DotPattern: View {
    var body: some View {
        Canvas { context, size in
            var dots = Path()
            stride(from: 9.0, through: size.width, by: 19.0).forEach { x in
                stride(from: 9.0, through: size.height, by: 19.0).forEach { y in
                    dots.addEllipse(in: CGRect(x: x, y: y, width: 1.4, height: 1.4))
                }
            }
            context.fill(dots, with: .color(Color(hex: 0xD9E2DC).opacity(0.55)))
        }
    }
}

// MARK: - Color helper

private extension Color {
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: 1
        )
    }
}
