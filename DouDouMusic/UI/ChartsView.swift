import SwiftUI

struct ChartsView: View {
    @EnvironmentObject private var app: AppState
    @EnvironmentObject private var player: PlayerEngine
    @EnvironmentObject private var library: LibraryStore

    @State private var data: ChartData?
    @State private var isLoading = false
    @State private var errorText: String?

    private var chart: ChartInfo {
        NetEaseAPI.charts.first(where: { $0.id == app.selectedChartID }) ?? NetEaseAPI.charts[0]
    }

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("榜单")
                        .font(.system(size: 34, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                    chartPicker
                    content
                }
                .padding(.horizontal, 18)
                .padding(.top, 6)
                .padding(.bottom, 14)
            }
            .refreshable { await load() }
            .withMiniPlayer()
        }
        .task(id: app.selectedChartID) { await load() }
    }

    // MARK: - 榜单切换

    private var chartPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(NetEaseAPI.charts) { item in
                    Button {
                        app.selectedChartID = item.id
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: item.symbol)
                                .font(.system(size: 12, weight: .bold))
                            Text(item.name)
                                .font(.subheadline.weight(.semibold))
                        }
                        .foregroundStyle(item.id == app.selectedChartID ? Theme.background : Color.white.opacity(0.82))
                        .padding(.horizontal, 14)
                        .frame(height: 38)
                        .background {
                            if item.id == app.selectedChartID {
                                Capsule().fill(Color.white)
                            } else {
                                Capsule().fill(Color.white.opacity(0.08))
                            }
                        }
                    }
                    .buttonStyle(PressableButtonStyle())
                }
            }
            .padding(.vertical, 2)
        }
    }

    // MARK: - 内容

    @ViewBuilder
    private var content: some View {
        if let data {
            VStack(alignment: .leading, spacing: 14) {
                chartHeader(data)
                LazyVStack(spacing: 2) {
                    ForEach(Array(data.songs.enumerated()), id: \.element.id) { index, song in
                        SongRow(song: song, rank: index + 1, queue: data.songs)
                    }
                }
                .padding(.vertical, 8)
                .padding(.horizontal, 2)
                .glassSurface(cornerRadius: 26)
            }
        } else if isLoading {
            VStack(spacing: 12) {
                ProgressView().tint(.white)
                Text("正在加载榜单…")
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.55))
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 60)
        } else if let errorText {
            VStack(spacing: 12) {
                Text(errorText)
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.6))
                Button("重试") {
                    Task { await load() }
                }
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.accent3)
                .buttonStyle(.plain)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 60)
        }
    }

    private func chartHeader(_ data: ChartData) -> some View {
        HStack(spacing: 14) {
            ArtworkView(url: data.coverURL, cornerRadius: 18)
                .frame(width: 86, height: 86)
                .shadow(color: .black.opacity(0.35), radius: 14, x: 0, y: 8)
            VStack(alignment: .leading, spacing: 5) {
                Text(data.name.isEmpty ? chart.name : data.name)
                    .font(.title2.weight(.bold))
                    .foregroundStyle(.white)
                Text("共 \(data.songs.count) 首 · 每日更新")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.55))
                if !data.summary.isEmpty {
                    Text(data.summary)
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.45))
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 0)
        }
    }

    // MARK: - 数据

    @MainActor
    private func load() async {
        isLoading = true
        errorText = nil
        let requestedID = app.selectedChartID
        do {
            let result = try await NetEaseAPI.chart(id: requestedID, limit: 100)
            guard !Task.isCancelled, requestedID == app.selectedChartID else { return }
            data = result
        } catch {
            if !Task.isCancelled && requestedID == app.selectedChartID {
                errorText = "榜单加载失败，下拉重试"
            }
        }
        if requestedID == app.selectedChartID {
            isLoading = false
        }
    }
}
