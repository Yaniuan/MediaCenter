import SwiftUI

struct LiveRoomsView: View {
    let platform: LivePlatform
    @Environment(PlayerViewModel.self) private var playerViewModel
    @State private var categories: [LiveCategory] = []
    @State private var rooms: [LiveRoom] = []
    @State private var selectedCategory: LiveCategory?
    @State private var isLoading = true
    @State private var errorMsg: String?
    @State private var searchText = ""

    var body: some View {
        VStack(spacing: 0) {
            // Category bar
            if !categories.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        Button("热门") { selectedCategory = nil; Task { await loadDefaultRooms() } }
                            .font(.caption).padding(.horizontal, 8).padding(.vertical, 3)
                            .background(selectedCategory == nil ? Color.accentColor : Color.secondary.opacity(0.2))
                            .clipShape(Capsule()).buttonStyle(.plain)

                        ForEach(categories, id: \.id) { cat in
                            Button(cat.name) {
                                selectedCategory = cat
                                Task { await loadRooms() }
                            }
                            .font(.caption).padding(.horizontal, 8).padding(.vertical, 3)
                            .background(selectedCategory?.id == cat.id ? Color.accentColor : Color.secondary.opacity(0.2))
                            .clipShape(Capsule()).buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 8).padding(.vertical, 6)
                }
                Divider()
            }

            // Search bar
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary).font(.caption)
                TextField("搜索直播间", text: $searchText).textFieldStyle(.plain).font(.caption)
                    .onSubmit { Task { await search() } }
                if !searchText.isEmpty {
                    Button { searchText = "" } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                    }.buttonStyle(.plain)
                }
            }
            .padding(6).background(.regularMaterial)
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .padding(.horizontal, 8).padding(.vertical, 4)

            // Content
            if isLoading {
                Spacer()
                ProgressView("加载中...")
                Spacer()
            } else if let error = errorMsg {
                Spacer()
                VStack(spacing: 16) {
                    ContentUnavailableView("加载失败", systemImage: "wifi.slash", description: Text(error))
                    Button("重试") { Task { await loadAll() } }.buttonStyle(.borderedProminent).tint(.orange)
                }
                Spacer()
            } else if rooms.isEmpty {
                Spacer()
                ContentUnavailableView("暂无直播", systemImage: "tv", description: Text("选择一个分类查看直播"))
                Spacer()
            } else {
                roomGrid
            }
        }
        .task { await loadAll() }
    }

    @ViewBuilder
    private var roomGrid: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 160, maximum: 200), spacing: 10)], spacing: 12) {
                ForEach(rooms, id: \.id) { room in
                    Button { playRoom(room) } label: { LiveRoomCard(room: room) }
                        .buttonStyle(.plain)
                }
            }
            .padding(12)
        }
    }

    // MARK: - Actions

    private func loadAll() async {
        isLoading = true; errorMsg = nil
        do {
            let cats: [LiveCategory]
            switch platform {
            case .bilibili: cats = try await LivePlatformAPI.bilibiliCategories()
            case .douyu: cats = try await LivePlatformAPI.douyuCategories()
            }
            await MainActor.run { categories = cats }
            await loadDefaultRooms()
        } catch {
            AppLogger.log("LiveRooms error: \(error)")
            await MainActor.run { errorMsg = error.localizedDescription; isLoading = false }
        }
    }

    private func loadDefaultRooms() async {
        isLoading = true; errorMsg = nil
        let areaId = platform == .bilibili ? "3" : "1"
        do {
            let r: [LiveRoom]
            switch platform {
            case .bilibili: r = try await LivePlatformAPI.bilibiliRooms(areaId: areaId)
            case .douyu: r = try await LivePlatformAPI.douyuRooms(categoryId: areaId)
            }
            AppLogger.log("LiveRooms: \(platform.name) loaded \(r.count) rooms")
            await MainActor.run { rooms = r; isLoading = false }
        } catch {
            AppLogger.log("LiveRooms error: \(error)")
            await MainActor.run { errorMsg = error.localizedDescription; isLoading = false }
        }
    }

    private func loadRooms() async {
        guard let cat = selectedCategory else {
            await loadDefaultRooms(); return
        }
        isLoading = true; errorMsg = nil
        do {
            let r: [LiveRoom]
            switch platform {
            case .bilibili: r = try await LivePlatformAPI.bilibiliRooms(areaId: cat.id)
            case .douyu: r = try await LivePlatformAPI.douyuRooms(categoryId: cat.id)
            }
            await MainActor.run { rooms = r; isLoading = false }
        } catch {
            await MainActor.run { errorMsg = error.localizedDescription; isLoading = false }
        }
    }

    private func search() async {
        isLoading = true; errorMsg = nil
        do {
            switch platform {
            case .bilibili:
                rooms = try await LivePlatformAPI.bilibiliSearch(keyword: searchText)
            case .douyu:
                rooms = rooms.filter { $0.title.localizedCaseInsensitiveContains(searchText) || $0.ownerName.localizedCaseInsensitiveContains(searchText) }
            }
            await MainActor.run { isLoading = false }
        } catch {
            await MainActor.run { errorMsg = error.localizedDescription; isLoading = false }
        }
    }

    private func playRoom(_ room: LiveRoom) {
        Task {
            do {
                let url: String
                switch room.platform {
                case .bilibili:
                    guard let u = try await LivePlatformAPI.bilibiliPlayURL(roomId: room.roomId) else { return }
                    url = u
                case .douyu:
                    url = try await LivePlatformAPI.douyuPlayURL(roomId: room.roomId)
                }
                let episode = Episode(name: room.title, url: url)
                let source = PlaySource(name: room.platform.name, sourceKey: "live-\(room.platform.rawValue)-\(room.roomId)", episodes: [episode])
                let item = MediaItem(id: room.roomId, name: "\(room.ownerName) - \(room.title)", cover: room.cover,
                                     year: nil, area: nil, type: "直播", sourceKey: source.sourceKey ?? "", remarks: nil)
                playerViewModel.play(item: item, source: source, episode: episode, url: url)
            } catch {
                AppLogger.log("Failed to get live URL: \(error)")
            }
        }
    }
}

// MARK: - Room Card

struct LiveRoomCard: View {
    let room: LiveRoom

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ZStack(alignment: .bottomLeading) {
                AsyncImage(url: URL(string: room.cover)) { phase in
                    switch phase {
                    case .success(let img):
                        img.resizable().aspectRatio(16/9, contentMode: .fill)
                    default:
                        Rectangle().fill(.quaternary).aspectRatio(16/9, contentMode: .fill)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 6))

                HStack(spacing: 2) {
                    Image(systemName: "person.fill").font(.system(size: 8))
                    Text(formatCount(room.online)).font(.system(size: 10))
                }
                .foregroundStyle(.white).padding(.horizontal, 4).padding(.vertical, 2)
                .background(.black.opacity(0.6)).clipShape(RoundedRectangle(cornerRadius: 3)).padding(4)
            }

            Text(room.title).font(.caption).lineLimit(2).foregroundStyle(.primary)
            Text(room.ownerName).font(.caption2).foregroundStyle(.secondary)
            Text(room.platform.name).font(.caption2).padding(.horizontal, 4).padding(.vertical, 1)
                .background(Color.orange.opacity(0.2)).clipShape(Capsule())
        }
    }

    private func formatCount(_ count: Int) -> String {
        if count > 10000 { return String(format: "%.1f万", Double(count) / 10000) }
        return "\(count)"
    }
}
