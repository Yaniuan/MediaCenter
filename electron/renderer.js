// ========== State ==========
const state = {
  activeTab: "home",
  activePlatform: "douyin",
  favorites: JSON.parse(localStorage.getItem("mc_favorites") || "[]"),
  history: JSON.parse(localStorage.getItem("mc_history") || "[]"),
  messages: [],
  sources: [],
  iptvChannels: [],
  volume: parseInt(localStorage.getItem("mc_volume") || "100"),
  rate: parseFloat(localStorage.getItem("mc_rate") || "1"),
};

const PLATFORMS_BASE = {
  douyin: { name: "抖音", url: "https://www.douyin.com", icon: "🎵" },
  bilibili: { name: "B站", url: "https://www.bilibili.com", icon: "▶️" },
  github: { name: "GitHub", url: "https://github.com", icon: "🐙" },
  google: { name: "Google", url: "https://www.google.com", icon: "🔍" },
  bing: { name: "Bing", url: "https://www.bing.com", icon: "🌐" },
  zhihu: { name: "知乎", url: "https://www.zhihu.com", icon: "📖" },
  huya: { name: "虎牙", url: "https://www.huya.com", icon: "🎮" },
  douyu: { name: "斗鱼", url: "https://www.douyu.com", icon: "🐟" },
};

const PLATFORMS = (() => {
  const p = { ...PLATFORMS_BASE };
  if (!window.mediaCenter?.isWindows) {
    p.iptv = { name: "直播", url: "about:blank", icon: "📡" };
  }
  return p;
})();

const TABS = ["home", "media", "favorites", "history", "sources", "settings"];
const TAB_NAMES = { home: "首页", media: "媒体", favorites: "收藏", history: "历史", sources: "源管理", settings: "设置" };

// ========== Navigation ==========
function switchTab(tab) {
  state.activeTab = tab;
  document.querySelectorAll(".sidebar-nav button").forEach(b => b.classList.toggle("active", b.dataset.tab === tab));
  document.querySelectorAll(".content-panel").forEach(p => p.classList.toggle("active", p.dataset.panel === tab));
  document.getElementById("headerTitle").textContent = TAB_NAMES[tab];

  if (tab === "media") renderPlatformTabs();
  if (tab === "favorites") renderFavorites();
  if (tab === "history") renderHistory();
  if (tab === "sources" && !window.mediaCenter?.isWindows) loadIPTV();
  if (tab === "settings") loadSettings();
}

document.querySelectorAll(".sidebar-nav button").forEach(btn => {
  btn.addEventListener("click", () => switchTab(btn.dataset.tab));
});

// ========== Header buttons ==========
document.getElementById("btnMessages").addEventListener("click", () => {
  document.getElementById("messagePanel").classList.add("active");
  renderMessages();
});
document.getElementById("btnCloseMessages").addEventListener("click", () => {
  document.getElementById("messagePanel").classList.remove("active");
});

// ========== Platform Tabs ==========
function renderPlatformTabs() {
  const container = document.getElementById("platformTabs");
  container.innerHTML = Object.entries(PLATFORMS).map(([k, v]) =>
    `<button class="platform-tab${k === state.activePlatform ? ' active' : ''}" data-platform="${k}">${v.icon} ${v.name}</button>`
  ).join("");

  container.querySelectorAll(".platform-tab").forEach(btn => {
    btn.addEventListener("click", () => {
      state.activePlatform = btn.dataset.platform;
      container.querySelectorAll(".platform-tab").forEach(b =>
        b.classList.toggle("active", b.dataset.platform === state.activePlatform)
      );
      loadPlatform(state.activePlatform);
    });
  });

  loadPlatform(state.activePlatform);
}

function loadPlatform(platform) {
  const container = document.getElementById("mediaWebView");
  const info = PLATFORMS[platform];
  if (!info) return;

  if (platform === "iptv") {
    container.innerHTML = `<div class="iptv-channels" style="padding:12px;overflow-y:auto;height:100%;">${
      state.iptvChannels.length > 0
        ? state.iptvChannels.map((ch, i) =>
            `<div class="result-card" data-url="${ch.url}" data-name="${ch.name}">
              <div class="name">${ch.name}</div>
            </div>`
          ).join("")
        : `<div class="empty-state"><span class="icon">📡</span><span>选择直播源后显示频道</span></div>`
    }</div>`;

    container.querySelectorAll(".result-card").forEach(card => {
      card.addEventListener("click", () => playMedia(card.dataset.url, card.dataset.name));
    });
  } else {
    container.innerHTML = `<iframe src="${info.url}" allow="autoplay; fullscreen" sandbox="allow-scripts allow-same-origin allow-forms allow-popups"></iframe>`;
  }
}

// ========== Search ==========
document.getElementById("btnSearch").addEventListener("click", () => {
  const query = document.getElementById("searchInput").value.trim();
  if (!query) return;
  searchMedia(query);
});

document.getElementById("searchInput").addEventListener("keydown", e => {
  if (e.key === "Enter") document.getElementById("btnSearch").click();
});

async function searchMedia(query) {
  const results = document.getElementById("searchResults");
  results.innerHTML = `<div class="empty-state"><span class="icon">🔍</span><span>搜索中...</span></div>`;

  try {
    const data = await window.mediaCenter.searchMedia(query);
    if (data && data.length > 0) {
      results.innerHTML = data.map(item =>
        `<div class="result-card" data-url="${item.url || ''}" data-name="${item.name || ''}">
          <div class="name">${item.name}</div>
          <div class="info">${item.info || ''}</div>
        </div>`
      ).join("");

      results.querySelectorAll(".result-card").forEach(card => {
        card.addEventListener("click", () => {
          const url = card.dataset.url;
          const name = card.dataset.name;
          if (url) playMedia(url, name);
          addToHistory(name, url);
        });
      });
    } else {
      results.innerHTML = `<div class="empty-state"><span class="icon">😕</span><span>未找到结果</span></div>`;
    }
  } catch (e) {
    results.innerHTML = `<div class="empty-state"><span class="icon">❌</span><span>搜索失败</span></div>`;
  }
}

// ========== Video Player ==========
function playMedia(url, name) {
  const overlay = document.getElementById("playerOverlay");
  const video = document.getElementById("videoPlayer");
  const title = document.getElementById("playerTitle");
  overlay.classList.add("active");
  title.textContent = name || "播放中...";

  video.src = url;
  video.volume = state.volume / 100;
  video.playbackRate = state.rate;
  video.play().catch(() => {});
}

document.getElementById("btnClosePlayer").addEventListener("click", () => {
  const video = document.getElementById("videoPlayer");
  video.pause();
  video.src = "";
  document.getElementById("playerOverlay").classList.remove("active");
});

// ========== Favorites ==========
function renderFavorites() {
  const container = document.getElementById("favoritesList");
  if (state.favorites.length === 0) {
    container.innerHTML = `<div class="empty-state"><span class="icon">⭐</span><span>暂无收藏</span></div>`;
    return;
  }
  container.innerHTML = state.favorites.map((f, i) =>
    `<div class="message-item" style="display:flex;justify-content:space-between;align-items:center;">
      <div>
        <div class="msg-title">${f.name}</div>
        <div class="msg-body">${f.info || ''}</div>
      </div>
      <button data-idx="${i}" class="btn-remove" style="background:none;border:none;color:var(--danger);cursor:pointer;font-size:16px;">✕</button>
    </div>`
  ).join("");

  container.querySelectorAll(".btn-remove").forEach(btn => {
    btn.addEventListener("click", () => {
      const idx = parseInt(btn.dataset.idx);
      state.favorites.splice(idx, 1);
      localStorage.setItem("mc_favorites", JSON.stringify(state.favorites));
      renderFavorites();
    });
  });
}

function addToFavorites(item) {
  if (state.favorites.some(f => f.name === item.name)) return;
  state.favorites.unshift({ name: item.name, url: item.url, info: item.info || "" });
  localStorage.setItem("mc_favorites", JSON.stringify(state.favorites));
}

// ========== History ==========
function renderHistory() {
  const container = document.getElementById("historyList");
  if (state.history.length === 0) {
    container.innerHTML = `<div class="empty-state"><span class="icon">🕐</span><span>暂无历史</span></div>`;
    return;
  }
  container.innerHTML = `
    <button id="btnClearHistory" style="margin-bottom:8px;padding:6px 12px;background:var(--danger);color:#fff;border:none;border-radius:6px;cursor:pointer;">清空历史</button>
    ${state.history.map(h =>
      `<div class="message-item">
        <div class="msg-title">${h.name}</div>
        <div class="msg-time">${h.time || ''}</div>
      </div>`
    ).join("")}`;

  document.getElementById("btnClearHistory")?.addEventListener("click", () => {
    state.history = [];
    localStorage.setItem("mc_history", "[]");
    renderHistory();
  });
}

function addToHistory(name, url) {
  state.history.unshift({ name, url, time: new Date().toLocaleString() });
  if (state.history.length > 100) state.history = state.history.slice(0, 100);
  localStorage.setItem("mc_history", JSON.stringify(state.history));
}

// ========== IPTV ==========
async function loadIPTV() {
  try {
    const sources = await window.mediaCenter.getSources();
    if (sources && sources.length > 0) {
      state.iptvChannels = sources;
      document.getElementById("iptvChannels").innerHTML = sources.map(ch =>
        `<div class="message-item" style="cursor:pointer;" data-url="${ch.url}" data-name="${ch.name}">
          <div class="msg-title">${ch.name}</div>
        </div>`
      ).join("");

      document.querySelectorAll("#iptvChannels .message-item").forEach(item => {
        item.addEventListener("click", () => playMedia(item.dataset.url, item.dataset.name));
      });
    }
  } catch (e) {
    document.getElementById("iptvChannels").innerHTML = `<div class="empty-state"><span class="icon">❌</span><span>加载失败</span></div>`;
  }
}

// ========== Settings ==========
function loadSettings() {
  document.getElementById("volSlider").value = state.volume;
  document.getElementById("volVal").textContent = state.volume + "%";
  document.getElementById("rateSelect").value = state.rate;
}

document.getElementById("volSlider").addEventListener("input", function() {
  state.volume = parseInt(this.value);
  document.getElementById("volVal").textContent = state.volume + "%";
  localStorage.setItem("mc_volume", state.volume);
});

document.getElementById("rateSelect").addEventListener("change", function() {
  state.rate = parseFloat(this.value);
  localStorage.setItem("mc_rate", state.rate);
});

// ========== Messages ==========
function renderMessages() {
  if (state.messages.length === 0) {
    state.messages = [
      { title: "🎉 MediaCenter v1.0.0 发布", body: "首个跨平台版本已发布！支持 Windows 和 macOS。", time: new Date().toLocaleString(), unread: true },
      { title: "📽️ 豆瓣每日推荐", body: "每天推送精选影视内容，点击查看今日推荐。", time: new Date().toLocaleString(), unread: true },
      { title: "🔧 使用提示", body: "在媒体标签页可以访问抖音、B站、GitHub 等平台。右侧消息按钮查看更新。", time: new Date().toLocaleString(), unread: true },
    ];
  }

  const container = document.getElementById("messageList");
  const unread = state.messages.filter(m => m.unread).length;
  const badge = document.getElementById("btnMessages");
  badge.setAttribute("data-count", unread);

  container.innerHTML = state.messages.map((m, i) =>
    `<div class="message-item${m.unread ? ' unread' : ''}" data-idx="${i}">
      <div class="msg-title">${m.title}</div>
      <div class="msg-body">${m.body}</div>
      <div class="msg-time">${m.time}</div>
    </div>`
  ).join("");

  container.querySelectorAll(".message-item").forEach(item => {
    item.addEventListener("click", () => {
      const idx = parseInt(item.dataset.idx);
      state.messages[idx].unread = false;
      renderMessages();
    });
  });
}

// ========== Init ==========
// Hide sources tab on Windows (no live streaming)
if (window.mediaCenter?.isWindows) {
  const sourcesBtn = document.querySelector('.sidebar-nav button[data-tab="sources"]');
  if (sourcesBtn) sourcesBtn.style.display = 'none';
}
renderMessages();
switchTab("home");
