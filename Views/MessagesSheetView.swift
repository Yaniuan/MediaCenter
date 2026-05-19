import SwiftUI
import AppKit

struct MessagesSheetView: View {
    @Environment(MessagesViewModel.self) private var viewModel
    @Environment(\.searchAction) private var searchAction
    @State private var showDouban = false

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text("消息中心")
                    .font(.title3).fontWeight(.semibold)

                Spacer()

                Button {
                    Task { await viewModel.syncFromGitHub() }
                } label: {
                    HStack(spacing: 4) {
                        if viewModel.isSyncing {
                            ProgressView().scaleEffect(0.7)
                        } else {
                            Image(systemName: "arrow.triangle.2.circlepath")
                        }
                        Text("同步")
                    }
                    .font(.subheadline)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.blue)
                .disabled(viewModel.isSyncing)

                if viewModel.unreadCount > 0 {
                    Button("全部已读") { viewModel.markAllAsRead() }
                        .buttonStyle(.plain).font(.subheadline).foregroundStyle(.blue)
                }
                if viewModel.messages.count > 0 {
                    Button("清空") { viewModel.deleteAllMessages() }
                        .buttonStyle(.plain).font(.subheadline).foregroundStyle(.red)
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
            .background(.regularMaterial)

            Divider()

            if let error = viewModel.syncError {
                HStack {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    Text(error).font(.caption)
                }
                .padding(.horizontal, 16).padding(.vertical, 8)
                .background(.orange.opacity(0.1))
            }

            // Pinned
            Button {
                showDouban = true
                Task { await viewModel.fetchDoubanMovie() }
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "pin.fill")
                        .font(.title3).foregroundStyle(.blue).rotationEffect(.degrees(45))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(viewModel.pinnedMessage.title)
                            .font(.subheadline).fontWeight(.semibold)
                        Text(viewModel.pinnedMessage.content)
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if viewModel.isFetchingDouban {
                        ProgressView().scaleEffect(0.7)
                    } else {
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 16).padding(.vertical, 10)
            }
            .buttonStyle(.plain)
            .background(.blue.opacity(0.06))
            .contentShape(Rectangle())

            Divider()

            if viewModel.messages.isEmpty {
                Spacer()
                ContentUnavailableView("暂无消息", systemImage: "bell.slash",
                                       description: Text("消息将在这里显示"))
                Spacer()
            } else {
                List {
                    ForEach(viewModel.messages) { message in
                        MessageRow(message: message, onDelete: { viewModel.deleteMessage(message) })
                            .contentShape(Rectangle())
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) {
                                    viewModel.deleteMessage(message)
                                } label: { Label("删除", systemImage: "trash") }
                            }
                            .onTapGesture { viewModel.markAsRead(message) }
                    }
                }
                .listStyle(.plain)
            }
        }
        .frame(width: 480, height: 500)
        .sheet(isPresented: $showDouban) {
            DoubanSheetContent(
                movie: viewModel.doubanMovie,
                error: viewModel.doubanError,
                isLoading: viewModel.isFetchingDouban,
                onPlayInApp: { title in
                    showDouban = false
                    searchAction(title)
                }
            )
        }
    }
}

// MARK: - Douban Sheet

private struct DoubanSheetContent: View {
    let movie: DoubanMovie?
    let error: String?
    let isLoading: Bool
    let onPlayInApp: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("📽️ 今日豆瓣推荐").font(.title3).fontWeight(.semibold)
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark.circle.fill").font(.title3).foregroundStyle(.secondary)
                }.buttonStyle(.plain)
            }
            .padding(.horizontal, 16).padding(.vertical, 12).background(.regularMaterial)
            Divider()

            if let movie = movie {
                DoubanMovieContent(movie: movie, onPlayInApp: onPlayInApp)
            } else if let error = error {
                VStack { Spacer()
                    ContentUnavailableView("获取失败", systemImage: "wifi.slash", description: Text(error))
                    Spacer() }
            } else if isLoading {
                VStack { Spacer(); ProgressView("正在获取今日推荐..."); Spacer() }
            }
        }
        .frame(width: 420, height: 500)
    }
}

// MARK: - Douban Movie Content

private struct DoubanMovieContent: View {
    let movie: DoubanMovie
    let onPlayInApp: (String) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top, spacing: 16) {
                    AsyncImage(url: movie.posterURL) { phase in
                        switch phase {
                        case .success(let i): i.resizable().aspectRatio(contentMode: .fit)
                            .frame(width: 120).clipShape(RoundedRectangle(cornerRadius: 8))
                        case .failure: RoundedRectangle(cornerRadius: 8).fill(.quaternary)
                            .frame(width: 120, height: 170).overlay(Image(systemName: "film").foregroundStyle(.secondary))
                        default: RoundedRectangle(cornerRadius: 8).fill(.quaternary)
                            .frame(width: 120, height: 170).overlay(ProgressView())
                        }
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Text(movie.title).font(.title2).fontWeight(.bold)
                        HStack(spacing: 4) {
                            Text(movie.starRating).foregroundStyle(.orange).font(.title3)
                            Text(String(format: "%.1f", movie.rating)).font(.headline).foregroundStyle(.orange)
                        }
                        Text(movie.cardSubtitle).font(.caption).foregroundStyle(.secondary).lineLimit(3)
                        HStack(spacing: 6) {
                            ForEach(movie.genres, id: \.self) { g in
                                Text(g).font(.caption2).padding(.horizontal, 8).padding(.vertical, 3)
                                    .background(.quaternary).clipShape(Capsule())
                            }
                        }
                    }
                }
                Divider()
                if !movie.directors.isEmpty { InfoRow(label: "导演", value: movie.directors.joined(separator: " / ")) }
                if !movie.actors.isEmpty { InfoRow(label: "主演", value: movie.actors.prefix(5).joined(separator: " / ")) }
                if !movie.pubdate.isEmpty { InfoRow(label: "上映", value: movie.pubdate.joined(separator: ", ")) }
                Divider()
                HStack(spacing: 12) {
                    if let url = movie.doubanURL {
                        Button { NSWorkspace.shared.open(url) } label: {
                            Label("豆瓣", systemImage: "arrow.up.forward.app").font(.subheadline)
                        }.buttonStyle(.bordered)
                    }
                    Button { onPlayInApp(movie.title) } label: {
                        Label("在此程序中播放", systemImage: "play.fill").font(.subheadline)
                    }.buttonStyle(.borderedProminent)
                }
            }.padding(16)
        }
    }
}

private struct InfoRow: View {
    let label: String; let value: String
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text(label).font(.caption).fontWeight(.medium).foregroundStyle(.secondary).frame(width: 32, alignment: .leading)
            Text(value).font(.caption).lineLimit(5)
        }
    }
}

// MARK: - Message Row

private struct MessageRow: View {
    let message: Message; let onDelete: () -> Void
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Circle().fill(.red).opacity(message.isRead ? 0 : 1).frame(width: 8, height: 8).padding(.top, 6)
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(message.title).font(.subheadline).fontWeight(message.isRead ? .regular : .semibold)
                    Spacer()
                    Text(message.type.rawValue).font(.caption2).padding(.horizontal, 6).padding(.vertical, 2)
                        .background(.quaternary).clipShape(RoundedRectangle(cornerRadius: 4))
                }
                Text(message.content).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                Text(message.timestamp.formatted(.relative(presentation: .named))).font(.caption2).foregroundStyle(.tertiary)
            }
            Button { onDelete() } label: {
                Image(systemName: "trash").font(.caption).foregroundStyle(.secondary)
            }.buttonStyle(.plain).opacity(0.6)
        }.padding(.vertical, 4)
    }
}
