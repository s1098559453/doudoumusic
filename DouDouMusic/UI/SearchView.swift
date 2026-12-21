import SwiftUI

struct SearchView: View {
    @EnvironmentObject private var app: AppState
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var player: PlayerEngine

    @State private var query = ""
    @State private var results: [Song] = []
    @State private var isSearching = false
    @State private var hasSearched = false
    @State private var errorText: String?
    @State private var searchTask: Task<Void, Never>?
    @FocusState private var searchFocused: Bool

    private let hotWords = ["周杰伦", "林俊杰", "邓紫棋", "陈奕迅", "薛之谦", "五月天", "孙燕姿", "毛不易"]

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    searchBar
                    content
                }
                .padding(.horizontal, 18)
                .padding(.top, 6)
                .padding(.bottom, 14)
            }
            .scrollDismissesKeyboard(.interactively)
            .withMiniPlayer()
        }
        .onDisappear {
            searchTask?.cancel()
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("搜索")
                .font(.system(size: 34, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
            Text("全网歌曲 · 网易云曲库 + 酷我兜底音源")
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.52))
        }
    }

    private var searchBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.white.opacity(0.55))
            TextField("", text: $query, prompt: Text("搜索歌曲、歌手、专辑").foregroundStyle(.white.opacity(0.4)))
                .font(.subheadline)
                .foregroundStyle(.white)
                .focused($searchFocused)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .onSubmit { submitSearch() }
                .onChange(of: query) { newValue in scheduleSearch(newValue) }
            if !query.isEmpty {
                Button {
                    searchTask?.cancel()
                    query = ""
                    results = []
                    hasSearched = false
                    errorText = nil
                    isSearching = false
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 17))
                        .foregroundStyle(.white.opacity(0.45))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 50)
        .glassSurface(cornerRadius: 25)
    }

    // MARK: - 内容区

    @ViewBuilder
    private var content: some View {
        if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            hotWordSection
            historySection
        } else if isSearching && results.isEmpty {
            VStack(spacing: 12) {
                ProgressView().tint(.white)
                Text("正在搜索…")
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.55))
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 50)
        } else if let errorText {
            VStack(spacing: 10) {
                Text(errorText)
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.6))
                Button("重试") { submitSearch() }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.accent3)
                    .buttonStyle(.plain)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 50)
        } else if results.isEmpty && hasSearched {
            VStack(spacing: 10) {
                Image(systemName: "music.note.list")
                    .font(.system(size: 34, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.25))
                Text("没有找到「\(query)」相关的歌曲")
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.55))
                Text("换个关键词试试，比如只搜歌名")
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.4))
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 50)
        } else if !results.isEmpty {
            resultSection
        }
    }

    private var hotWordSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: "热门搜索")
            CompatFlowLayout(spacing: 10) {
                ForEach(hotWords, id: \.self) { word in
                    Button {
                        query = word
                        submitSearch()
                    } label: {
                        Text(word)
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(.white.opacity(0.85))
                            .padding(.horizontal, 14)
                            .frame(height: 36)
                            .contentShape(Capsule())
                    }
                    .buttonStyle(PressableButtonStyle())
                    .glassSurface(cornerRadius: 18)
                }
            }
        }
    }

    @ViewBuilder
    private var historySection: some View {
        if !library.searchHistory.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                SectionTitle(title: "搜索历史", actionTitle: "清空", action: {
                    library.clearSearchHistory()
                })
            CompatFlowLayout(spacing: 10) {
                    ForEach(library.searchHistory, id: \.self) { word in
                        Button {
                            query = word
                            submitSearch()
                        } label: {
                            Text(word)
                                .font(.footnote.weight(.medium))
                                .foregroundStyle(.white.opacity(0.8))
                                .padding(.horizontal, 14)
                                .frame(height: 36)
                                .contentShape(Capsule())
                        }
                        .buttonStyle(PressableButtonStyle())
                        .glassSurface(cornerRadius: 18)
                    }
                }
            }
        }
    }

    private var resultSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("找到 \(results.count) 首")
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.55))
                Spacer()
                Button {
                    if let first = results.first {
                        player.play(first, in: results)
                        library.addSearchHistory(query)
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "play.fill").font(.system(size: 11, weight: .bold))
                        Text("播放全部")
                    }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.background)
                    .padding(.horizontal, 12)
                    .frame(height: 32)
                    .background(Color.white, in: Capsule())
                }
                .buttonStyle(PressableButtonStyle())
            }
            LazyVStack(spacing: 2) {
                ForEach(results) { song in
                    SongRow(song: song, queue: results)
                }
            }
            .padding(.vertical, 6)
            .padding(.horizontal, 2)
            .glassSurface(cornerRadius: 26)
        }
    }

    // MARK: - 搜索逻辑

    private func scheduleSearch(_ text: String) {
        searchTask?.cancel()
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            results = []
            hasSearched = false
            errorText = nil
            isSearching = false
            return
        }
        searchTask = Task { [trimmed] in
            try? await Task.sleep(nanoseconds: 450_000_000)
            guard !Task.isCancelled else { return }
            await runSearch(trimmed, record: false)
        }
    }

    private func submitSearch() {
        searchTask?.cancel()
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        searchFocused = false
        searchTask = Task { await runSearch(trimmed, record: true) }
    }

    @MainActor
    private func runSearch(_ keyword: String, record: Bool) async {
        isSearching = true
        errorText = nil
        if record {
            library.addSearchHistory(keyword)
        }
        do {
            let songs = try await NetEaseAPI.search(keyword, limit: 30)
            guard !Task.isCancelled else { return }
            results = songs
            hasSearched = true
        } catch {
            guard !Task.isCancelled else { return }
            results = []
            hasSearched = true
            errorText = "搜索失败，检查网络后重试"
        }
        isSearching = false
    }
}
