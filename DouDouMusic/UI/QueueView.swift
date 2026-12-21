import SwiftUI

struct QueueView: View {
    @EnvironmentObject private var player: PlayerEngine
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        CompatNavigationStack {
            ZStack {
                AppBackground()
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 2) {
                            ForEach(Array(player.queue.enumerated()), id: \.element.id) { index, song in
                                Button {
                                    player.jump(to: index)
                                } label: {
                                    queueRow(
                                        index: index,
                                        song: song,
                                        isCurrent: player.current?.id == song.id
                                    )
                                }
                                .buttonStyle(.plain)
                                .id(index)
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                    }
                    .onAppear {
                        if player.queueIndex >= 0 {
                            proxy.scrollTo(player.queueIndex, anchor: .center)
                        }
                    }
                }
            }
            .navigationTitle("播放队列")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("完成") { dismiss() }
                        .font(.body.weight(.semibold))
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func queueRow(index: Int, song: Song, isCurrent: Bool) -> some View {
        HStack(spacing: 12) {
            Text("\(index + 1)")
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.white.opacity(0.4))
                .frame(width: 22, alignment: .center)
            ArtworkView(url: song.coverURL, cornerRadius: 8)
                .frame(width: 40, height: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(song.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(isCurrent ? Theme.accent3 : Color.white)
                    .lineLimit(1)
                Text(song.artist)
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.5))
                    .lineLimit(1)
            }
            Spacer()
            if isCurrent {
                PlayingBars()
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            isCurrent ? Color.white.opacity(0.08) : Color.clear,
            in: RoundedRectangle(cornerRadius: 16, style: .continuous)
        )
    }
}
