import Foundation

// MARK: - Models

struct LiveCategory: Identifiable, Codable {
    let id: String
    let name: String
    let parentId: String?

    init(id: String, name: String, parentId: String? = nil) {
        self.id = id; self.name = name; self.parentId = parentId
    }
}

struct LiveRoom: Identifiable, Codable {
    let roomId: String
    let title: String
    let ownerName: String
    let cover: String
    let online: Int
    let category: String
    let platform: LivePlatform

    var id: String { "\(platform.rawValue)-\(roomId)" }
}

enum LivePlatform: String, Codable, CaseIterable {
    case bilibili, douyu
    var name: String {
        switch self {
        case .bilibili: "B站"
        case .douyu: "斗鱼"
        }
    }
}

// MARK: - API Service

enum LivePlatformAPI {
    private static let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 10
        return URLSession(configuration: config)
    }()

    // Common headers
    private static let mobileUA = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36"

    // MARK: - Bilibili

    static func bilibiliCategories() async throws -> [LiveCategory] {
        AppLogger.log("LiveAPI: fetching bilibili categories...")
        let url = URL(string: "https://api.live.bilibili.com/room/v1/Area/getList")!
        var req = URLRequest(url: url)
        req.setValue(mobileUA, forHTTPHeaderField: "User-Agent")
        req.setValue("https://live.bilibili.com", forHTTPHeaderField: "Referer")

        let (data, _) = try await session.data(for: req)
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let areas = json["data"] as? [[String: Any]] else {
            return []
        }

        var categories: [LiveCategory] = []
        for area in areas {
            let id = area["id"].map { "\($0)" } ?? ""
            let name = area["name"] as? String ?? ""
            categories.append(LiveCategory(id: id, name: name, parentId: nil))
            if let subList = area["list"] as? [[String: Any]] {
                for sub in subList {
                    let sid = sub["id"].map { "\($0)" } ?? ""
                    let sname = sub["name"] as? String ?? ""
                    categories.append(LiveCategory(id: sid, name: sname, parentId: id))
                }
            }
        }
        AppLogger.log("LiveAPI: bilibili categories count=\(categories.count)")
        return categories
    }

    static func bilibiliRooms(areaId: String, page: Int = 1) async throws -> [LiveRoom] {
        let urlStr = "https://api.live.bilibili.com/xlive/web-interface/v1/second/getList?platform=web&parent_area_id=\(areaId)&area_id=\(areaId)&sort_type=online&page=\(page)"
        guard let url = URL(string: urlStr) else { return [] }
        var req = URLRequest(url: url)
        req.setValue(mobileUA, forHTTPHeaderField: "User-Agent")
        req.setValue("https://live.bilibili.com", forHTTPHeaderField: "Referer")

        let (data, _) = try await session.data(for: req)
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let dataDict = json["data"] as? [String: Any],
              let list = dataDict["list"] as? [[String: Any]] else { return [] }

        AppLogger.log("LiveAPI: bilibili rooms count=\(list.count)")
        return list.compactMap { room in
            guard let roomId = room["roomid"] as? Int,
                  let title = room["title"] as? String else { return nil }
            return LiveRoom(
                roomId: "\(roomId)", title: title,
                ownerName: room["uname"] as? String ?? "",
                cover: room["cover"] as? String ?? "",
                online: room["online"] as? Int ?? 0,
                category: room["area_name"] as? String ?? "",
                platform: .bilibili
            )
        }
    }

    static func bilibiliPlayURL(roomId: String) async throws -> String? {
        let urlStr = "https://api.live.bilibili.com/xlive/web-room/v2/index/getRoomPlayInfo?room_id=\(roomId)&protocol=0,1&format=0,2&codec=0&platform=web"
        guard let url = URL(string: urlStr) else { return nil }
        var req = URLRequest(url: url)
        req.setValue(mobileUA, forHTTPHeaderField: "User-Agent")
        req.setValue("https://live.bilibili.com", forHTTPHeaderField: "Referer")

        let (data, _) = try await session.data(for: req)
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let dataDict = json["data"] as? [String: Any],
              let playurl = dataDict["playurl_info"] as? [String: Any],
              let playurlData = playurl["playurl"] as? [String: Any],
              let streams = playurlData["stream"] as? [[String: Any]],
              let firstStream = streams.first,
              let formats = firstStream["format"] as? [[String: Any]],
              let firstFormat = formats.first,
              let codecs = firstFormat["codec"] as? [[String: Any]],
              let firstCodec = codecs.first else { return nil }

        let baseUrl = firstCodec["base_url"] as? String ?? ""
        guard let urlInfoList = firstCodec["url_info"] as? [[String: Any]],
              let firstUrlInfo = urlInfoList.first else { return nil }
        let host = firstUrlInfo["host"] as? String ?? ""
        let extra = firstUrlInfo["extra"] as? String ?? ""
        return "\(host)\(baseUrl)\(extra)"
    }

    static func bilibiliSearch(keyword: String) async throws -> [LiveRoom] {
        let encoded = keyword.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? keyword
        let urlStr = "https://api.bilibili.com/x/web-interface/search/type?context=&search_type=live&cover_type=user_cover&keyword=\(encoded)"
        guard let url = URL(string: urlStr) else { return [] }
        var req = URLRequest(url: url)
        req.setValue(mobileUA, forHTTPHeaderField: "User-Agent")

        let (data, _) = try await session.data(for: req)
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let dataDict = json["data"] as? [String: Any],
              let result = dataDict["result"] as? [String: Any],
              let list = result["live_room"] as? [[String: Any]] else { return [] }

        return list.compactMap { room in
            guard let roomId = room["roomid"] as? Int,
                  let title = room["title"] as? String else { return nil }
            return LiveRoom(roomId: "\(roomId)", title: title,
                            ownerName: room["uname"] as? String ?? "",
                            cover: room["cover"] as? String ?? "",
                            online: room["online"] as? Int ?? 0,
                            category: "搜索",
                            platform: .bilibili)
        }
    }

    // MARK: - Douyu

    static func douyuCategories() async throws -> [LiveCategory] {
        AppLogger.log("LiveAPI: fetching douyu categories...")
        let url = URL(string: "https://m.douyu.com/api/cate/list")!
        var req = URLRequest(url: url)
        req.setValue("https://m.douyu.com", forHTTPHeaderField: "Referer")

        let (data, _) = try await session.data(for: req)
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let dataDict = json["data"] as? [String: Any],
              let cateList = dataDict["cate2Info"] as? [[String: Any]] else { return [] }

        AppLogger.log("LiveAPI: douyu categories count=\(cateList.count)")
        return cateList.compactMap { cate in
            guard let cid = cate["cate2Id"] as? Int,
                  let cname = cate["cate2Name"] as? String else { return nil }
            return LiveCategory(id: "\(cid)", name: cname, parentId: nil)
        }
    }

    static func douyuRooms(categoryId: String, page: Int = 1) async throws -> [LiveRoom] {
        let urlStr = "https://www.douyu.com/gapi/rkc/directory/mixList/2_\(categoryId)/\(page)"
        guard let url = URL(string: urlStr) else { return [] }
        var req = URLRequest(url: url)
        req.setValue(mobileUA, forHTTPHeaderField: "User-Agent")
        req.setValue("https://www.douyu.com", forHTTPHeaderField: "Referer")

        let (data, _) = try await session.data(for: req)
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let dataDict = json["data"] as? [String: Any],
              let rl = dataDict["rl"] as? [[String: Any]] else { return [] }

        return rl.compactMap { room in
            guard let rid = room["rid"] as? Int,
                  let rn = room["rn"] as? String else { return nil }
            return LiveRoom(roomId: "\(rid)", title: rn,
                            ownerName: room["nn"] as? String ?? "",
                            cover: room["rs1"] as? String ?? "",
                            online: Int(room["ol"] as? String ?? "0") ?? 0,
                            category: dataDict["cname"] as? String ?? "",
                            platform: .douyu)
        }
    }

    static func douyuPlayURL(roomId: String) async throws -> String {
        let urlStr = "https://www.douyu.com/lapi/live/getH5Play/\(roomId)"
        guard let url = URL(string: urlStr) else { throw URLError(.badURL) }
        var req = URLRequest(url: url)
        req.setValue(mobileUA, forHTTPHeaderField: "User-Agent")
        req.setValue("https://www.douyu.com/\(roomId)", forHTTPHeaderField: "Referer")

        let (data, _) = try await session.data(for: req)
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let dataDict = json["data"] as? [String: Any],
              let urlStr = dataDict["rtmp_live"] as? String,
              let liveUrl = URL(string: urlStr) else {
            throw NSError(domain: "LiveAPI", code: -1, userInfo: [NSLocalizedDescriptionKey: "无法获取斗鱼直播流"])
        }

        // The rtmp_live URL needs to be split - it's "rtmp_url/stream_name"
        // Convert to HLS: https://hdl.xxx/stream_name.m3u8 or https://hlsa/stream_name/index.m3u8
        let components = urlStr.components(separatedBy: "/")
        if let last = components.last, let rtmpBase = components.dropLast().joined(separator: "/") as String? {
            let hlsBase = rtmpBase.replacingOccurrences(of: "rtmp://", with: "https://")
                .replacingOccurrences(of: "/jell", with: "")
            return "\(hlsBase)/\(last).m3u8"
        }
        throw NSError(domain: "LiveAPI", code: -1, userInfo: [NSLocalizedDescriptionKey: "解析斗鱼直播流失败"])
    }
}
