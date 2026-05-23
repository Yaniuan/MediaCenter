import Testing
@testable import MediaCenter

struct FQDMHTMLProviderTests {
    @Test
    func parseSearchHTMLExtractsMediaCards() throws {
        let html = """
        <div class="module-card-item module-item">
          <div class="module-card-item-class">国产动漫</div>
          <a href="/index.php/vod/detail/id/12107.html" class="module-card-item-poster">
            <div class="module-item-cover">
              <div class="module-item-note">第21集</div>
              <div class="module-item-pic">
                <img data-original="https://img.example/cover.jpg" alt="光阴之外" />
              </div>
            </div>
          </a>
          <div class="module-card-item-info">
            <div class="module-card-item-title">
              <a href="/index.php/vod/detail/id/12107.html"><strong>光阴之外</strong></a>
            </div>
            <div class="module-info-item">
              <div class="module-info-item-content">2025 / 中国大陆 / 动作,动画,奇幻</div>
            </div>
          </div>
        </div>
        """

        let items = try FQDMHTMLParser.parseSearchHTML(
            html,
            sourceKey: "fqdm_public",
            baseURL: "https://www.fqdm.cc"
        )

        #expect(items.count == 1)
        #expect(items.first?.id == "12107")
        #expect(items.first?.name == "光阴之外")
        #expect(items.first?.cover == "https://img.example/cover.jpg")
        #expect(items.first?.year == "2025")
        #expect(items.first?.area == "中国大陆")
        #expect(items.first?.type == "国产动漫")
        #expect(items.first?.remarks == "第21集")
    }

    @Test
    func parseDetailHTMLBuildsSourcesAndEpisodes() throws {
        let html = """
        <div class="module-info-heading"><h1>海贼王</h1></div>
        <div class="module-info-poster">
          <img data-original="/upload/vod/poster.jpg" />
        </div>
        <div class="module-info-introduction-content">
          <p>伟大航路冒险故事</p>
        </div>
        <div class="module-info-tag-link"><a>1999</a></div>

        <div id="y-playList">
          <div class="module-tab-item tab-item" data-dropdown-value="新浪资源2"><span>新浪资源2</span></div>
          <div class="module-tab-item tab-item" data-dropdown-value="番茄2线"><span>番茄2线</span></div>
        </div>

        <div class="module-play-list-content module-play-list-base">
          <a class="module-play-list-link" href="/index.php/vod/play/id/129/sid/4/nid/1.html"><span>第0001集</span></a>
          <a class="module-play-list-link" href="/index.php/vod/play/id/129/sid/4/nid/2.html"><span>第0002集</span></a>
        </div>
        <div class="module-play-list-content module-play-list-base">
          <a class="module-play-list-link" href="/index.php/vod/play/id/129/sid/2/nid/1.html"><span>第0001集</span></a>
        </div>
        """

        let detail = try FQDMHTMLParser.parseDetailHTML(
            html,
            baseURL: "https://www.fqdm.cc"
        )

        #expect(detail.name == "海贼王")
        #expect(detail.cover == "https://www.fqdm.cc/upload/vod/poster.jpg")
        #expect(detail.description == "伟大航路冒险故事")
        #expect(detail.year == "1999")
        #expect(detail.sources.count == 2)
        #expect(detail.sources[0].name == "新浪资源2")
        #expect(detail.sources[0].episodes.count == 2)
        #expect(detail.sources[0].episodes[0].url == "https://www.fqdm.cc/index.php/vod/play/id/129/sid/4/nid/1.html")
        #expect(detail.sources[1].name == "番茄2线")
        #expect(detail.sources[1].episodes.count == 1)
        #expect(detail.episodes.count == 3)
    }
}
