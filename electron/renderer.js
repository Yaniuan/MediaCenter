// ========== State ==========
const state = {
  activeTab: "home",
  activePlatform: "douyin",
  favorites: JSON.parse(localStorage.getItem("mc_favs_v2") || "[]"),
  history: JSON.parse(localStorage.getItem("mc_hist_v2") || "[]"),
  messages: JSON.parse(localStorage.getItem("mc_msgs_v2") || "[]"),
  sources: [],
  volume: parseInt(localStorage.getItem("mc_vol") || "80"),
  rate: parseFloat(localStorage.getItem("mc_rate") || "1"),
  currentMedia: null,        // { id, name, info, episodes: [{name, url}] }
  currentEpisode: null,
  currentSourceIdx: 0,
  searching: false,
  // Multi-tab state for Google/Bing/GitHub
  multiTabs: {},
  activeMTab: {},
  // Source memory: "mediaId:epNum" -> sourceKey
  sourceMemory: JSON.parse(localStorage.getItem("mc_srcmem_v2") || "{}"),
  wasPlaying: false,
};

const PLATFORMS = {
  douyin: { name: "抖音", url: "https://www.douyin.com", icon: "🎵", multiTab: false },
  bilibili: { name: "B站", url: "https://www.bilibili.com", icon: "▶️", multiTab: false },
  github: { name: "GitHub", url: "https://github.com", icon: "🐙", multiTab: true },
  google: { name: "Google", url: "https://www.google.com", icon: "🔍", multiTab: true },
  bing: { name: "Bing", url: "https://www.bing.com", icon: "🌐", multiTab: true },
  zhihu: { name: "知乎", url: "https://www.zhihu.com", icon: "📖", multiTab: false },
  huya: { name: "虎牙", url: "https://www.huya.com", icon: "🎮", multiTab: false },
  douyu: { name: "斗鱼", url: "https://www.douyu.com", icon: "🐟", multiTab: false },
};

const PLATFORMS_WIN = (() => {
  const p = { ...PLATFORMS };
  if (window.mediaCenter?.isWindows) {
    // No iptv on Windows
  } else {
    p.iptv = { name: "直播", url: "about:blank", icon: "📡", multiTab: false };
  }
  return p;
})();

const TABS = ["home", "media", "favorites", "history", "sources", "settings"];
const TAB_NAMES = { home: "首页", media: "媒体", favorites: "收藏", history: "历史", sources: "源管理", settings: "设置" };

// ========== Helpers ==========
function $(id) { return document.getElementById(id); }
function formatTime(sec) {
  if (!sec || sec < 0) return "00:00";
  const m = Math.floor(sec / 60), s = Math.floor(sec % 60);
  return String(m).padStart(2, '0') + ':' + String(s).padStart(2, '0');
}
function extractEpNum(name) {
  if (!name) return 0;
  // Try "第XX集", "第XX话", "EPXX", etc
  const m = name.match(/第\s*(\d+)\s*(集|话|期)/) || name.match(/[Ee][Pp]?\s*(\d+)/) || name.match(/(\d+)\s*(集|话)/);
  return m ? parseInt(m[1]) : 0;
}
function normalizeEpName(name) {
  const n = extractEpNum(name);
  return n > 0 ? `第${n}集` : name;
}

// ========== Navigation ==========
function switchTab(tab) {
  state.activeTab = tab;
  document.querySelectorAll(".sidebar-nav").forEach(b => b.classList.toggle("active", b.dataset.tab === tab));
  document.querySelectorAll(".content-panel").forEach(p => p.classList.toggle("active", p.dataset.panel === tab));
  $("headerTitle").textContent = TAB_NAMES[tab];

  // Auto-pause video when leaving home tab
  if (tab !== "home") {
    const video = $("videoPlayer");
    if (video && !video.paused) {
      video.pause();
      state.wasPlaying = true;
    }
  } else if (state.wasPlaying) {
    const video = $("videoPlayer");
    if (video && video.paused && video.src) {
      video.play().catch(() => {});
    }
    state.wasPlaying = false;
  }

  if (tab === "media") renderPlatformTabs();
  if (tab === "favorites") renderFavorites();
  if (tab === "history") renderHistory();
  if (tab === "sources") renderSources();
  if (tab === "settings") loadSettings();
}

document.querySelectorAll(".sidebar-nav").forEach(btn => {
  btn.addEventListener("click", () => switchTab(btn.dataset.tab));
});

// ========== Messages ==========
$("btnMessages").addEventListener("click", () => {
  $("messagePanel").classList.add("active");
  renderMessages();
});
$("btnCloseMessages").addEventListener("click", () => {
  $("messagePanel").classList.remove("active");
});

async function syncFromGitHub() {
  const container = $("messageList");
  const oldHtml = container.innerHTML;
  container.innerHTML = '<div class="empty-state"><span class="icon">⏳</span><span>同步中...</span></div>';
  
  try {
    const result = await window.mediaCenter.syncGitHubReleases();
    if (result.error) {
      container.innerHTML = `<div class="empty-state"><span class="icon">❌</span><span>${result.error}</span></div>`;
      setTimeout(() => { container.innerHTML = oldHtml; renderMessages(); }, 2000);
      return;
    }
    if (result.messages && result.messages.length > 0) {
      // Merge: keep existing read messages, add new ones
      const existing = state.messages.filter(m => m.type !== "release" || !m.unread);
      const existingIds = new Set(existing.map(m => m.id));
      const newMsgs = result.messages.filter(m => !existingIds.has(m.id));
      state.messages = [...newMsgs, ...existing];
      localStorage.setItem("mc_msgs_v2", JSON.stringify(state.messages));
    }
  } catch (e) {
    container.innerHTML = `<div class="empty-state"><span class="icon">❌</span><span>同步失败: ${e.message}</span></div>`;
    setTimeout(() => renderMessages(), 2000);
  }
  renderMessages();
}

function renderMessages() {
  if (state.messages.length === 0) {
    state.messages = [
      { id: "welcome", title: "🎉 MediaCenter v1.0.0", body: "首个跨平台版本发布！支持 Windows 和 macOS。", time: new Date().toLocaleString(), unread: true, type: "system" },
      { id: "douban", title: "📽️ 豆瓣每日推荐", body: "点击查看今日精选影视推荐。", time: new Date().toLocaleString(), unread: true, type: "recommend" },
      { id: "tips", title: "🔧 使用提示", body: "搜索影视后点击进入详情页选集播放。消息按钮查看更新。", time: new Date().toLocaleString(), unread: true, type: "system" },
    ];
    localStorage.setItem("mc_msgs_v2", JSON.stringify(state.messages));
  }

  const container = $("messageList");
  const unread = state.messages.filter(m => m.unread).length;
  const badge = $("msgBadge");
  badge.textContent = unread;
  badge.classList.toggle("show", unread > 0);

  container.innerHTML = '<button id="btnSyncGH" style="margin-bottom:10px;padding:6px 14px;background:var(--accent2);color:#fff;border:none;border-radius:6px;cursor:pointer;font-size:13px;">🔄 同步 GitHub 更新</button>' + state.messages.map((m, i) =>
    `<div class="message-item${m.unread ? ' unread' : ''}" data-idx="${i}">
      <div class="msg-title">${m.title}</div>
      <div class="msg-body">${m.body}</div>
      <div class="msg-time">${m.time}</div>
    </div>`
  ).join("");

  const syncBtn = container.querySelector("#btnSyncGH");
  if (syncBtn) syncBtn.addEventListener("click", syncFromGitHub);
  
  container.querySelectorAll(".message-item").forEach(item => {
    item.addEventListener("click", async () => {
      const idx = parseInt(item.dataset.idx);
      const msg = state.messages[idx];
      if (msg.id === "douban" && msg.unread) {
        await loadDoubanRecommend();
      }
      state.messages[idx].unread = false;
      localStorage.setItem("mc_msgs_v2", JSON.stringify(state.messages));
      renderMessages();
    });
  });
}

// ========== Douban Recommendation ==========
async function loadDoubanRecommend() {
  $("messagePanel").classList.remove("active");
  switchTab("home");
  $("searchResults").innerHTML = `<div class="empty-state"><span class="icon">📽️</span><span>加载豆瓣推荐中...</span></div>`;
  try {
    const resp = await fetch("https://raw.githubusercontent.com/Yuheng0101/X/main/Tasks/douban.js");
    const text = await resp.text();
    const titleMatch = text.match(/title.*?["']([^"']+)["']/i);
    const urlMatch = text.match(/url.*?["']([^"']+)["']/i);
    if (titleMatch) {
      const name = titleMatch[1];
      $("searchInput").value = name;
      await searchMedia(name);
    } else {
      $("searchResults").innerHTML = `<div class="empty-state"><span class="icon">❌</span><span>解析失败</span></div>`;
    }
  } catch (e) {
    $("searchResults").innerHTML = `<div class="empty-state"><span class="icon">❌</span><span>获取失败: ${e.message}</span></div>`;
  }
}

// ========== Search ==========
$("btnSearch").addEventListener("click", () => {
  const query = $("searchInput").value.trim();
  if (!query) return;
  searchMedia(query);
});
$("searchInput").addEventListener("keydown", e => {
  if (e.key === "Enter") $("btnSearch").click();
});

async function searchMedia(query) {
  const results = $("searchResults");
  results.innerHTML = `<div class="empty-state"><span class="icon">🔍</span><span>搜索中...</span></div>`;
  state.currentMedia = null;
  hideDetail();

  try {
    const data = await window.mediaCenter.searchMedia(query);
    if (data && data.length > 0) {
      results.innerHTML = `<div class="results-grid">${data.map((item, i) => {
        const name = item.name || item.title || item.vod_name || "未知";
        const info = item.remarks || item.type || item.vod_remarks || "";
        const id = item.vod_id || item.id || "id-" + i;
        const pic = item.pic || "";
        const picHtml = pic ? `<img src="${pic}" onerror="this.style.display='none'" style="width:100%;height:120px;object-fit:cover;border-radius:4px;margin-bottom:6px;">` : "";
        return `<div class="result-card" data-id="${id}" data-name="${escapeHTML(name)}" data-info="${escapeHTML(info)}" data-pic="${escapeHTML(pic)}" data-idx="${i}">
          ${picHtml}
          <div class="card-title">${name}</div>
          <div class="card-info">${info}</div>
        </div>`;
      }).join("")}</div>`;

      results.querySelectorAll(".result-card").forEach(card => {
        card.addEventListener("click", async () => {
          const name = card.dataset.name;
          const info = card.dataset.info;
          const id = card.dataset.id;
          await showDetail(id, name, info);
        });
      });
    } else {
      results.innerHTML = `<div class="empty-state"><span class="icon">😕</span><span>未找到相关结果</span></div>`;
    }
  } catch (e) {
    results.innerHTML = `<div class="empty-state"><span class="icon">❌</span><span>搜索失败: ${e.message}</span></div>`;
  }
}

function escapeHTML(str) {
  return str.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
}

// ========== Detail Panel ==========
async function showDetail(id, name, info) {
  state.currentMedia = { id, name, info, episodes: [] };
  
  $("detailTitle").textContent = name;
  $("detailInfo").textContent = info || "";
  
  // Fav button state
  const isFav = state.favorites.some(f => f.name === name);
  $("btnDetailFav").textContent = isFav ? "❤️" : "🤍";
  
  $("detailPanel").classList.add("active");
  
  // Load episodes from all sources
  $("detailEpisodes").innerHTML = `<div class="empty-state"><span class="icon">⏳</span><span>加载剧集中...</span></div>`;
  
  try {
    const episodes = await window.mediaCenter.getEpisodes(name, id);
    if (episodes && episodes.length > 0) {
      // Deduplicate and normalize episode names
      const epMap = new Map();
      episodes.forEach(ep => {
        const normName = normalizeEpName(ep.name);
        const key = extractEpNum(ep.name) || normName;
        if (!epMap.has(key)) {
          epMap.set(key, { name: normName, url: ep.url, sourceKey: ep.sourceKey });
        } else if (ep.url && !epMap.get(key).url) {
          epMap.set(key, { name: normName, url: ep.url, sourceKey: ep.sourceKey });
        }
      });
      
      const sorted = [...epMap.entries()]
        .filter(([k]) => typeof k === 'number' && k > 0)
        .sort(([a], [b]) => a - b)
        .map(([k, v]) => v);
      
      // Add non-numeric episodes at the end
      const nonNumeric = [...epMap.entries()]
        .filter(([k]) => !(typeof k === 'number' && k > 0))
        .map(([k, v]) => v);
      
      state.currentMedia.episodes = [...sorted, ...nonNumeric];
      renderDetailEpisodes();
    } else {
      $("detailEpisodes").innerHTML = `<div class="empty-state"><span class="icon">😕</span><span>暂无剧集信息</span></div>`;
    }
  } catch (e) {
    $("detailEpisodes").innerHTML = `<div class="empty-state"><span class="icon">❌</span><span>加载失败: ${e.message}</span></div>`;
  }
}

function renderDetailEpisodes() {
  const eps = state.currentMedia?.episodes || [];
  if (eps.length === 0) {
    $("detailEpisodes").innerHTML = `<div class="empty-state"><span class="icon">😕</span><span>暂无剧集</span></div>`;
    return;
  }
  $("detailEpisodes").innerHTML = eps.map((ep, i) =>
    `<button class="episode-btn" data-idx="${i}">${ep.name}</button>`
  ).join("");

  $("detailEpisodes").querySelectorAll(".episode-btn").forEach(btn => {
    btn.addEventListener("click", () => {
      const idx = parseInt(btn.dataset.idx);
      playEpisode(idx);
      hideDetail();
    });
  });
}

$("btnDetailBack").addEventListener("click", hideDetail);

$("btnDetailFav").addEventListener("click", () => {
  if (!state.currentMedia) return;
  const name = state.currentMedia.name;
  const existingIdx = state.favorites.findIndex(f => f.name === name);
  if (existingIdx >= 0) {
    state.favorites.splice(existingIdx, 1);
    $("btnDetailFav").textContent = "🤍";
  } else {
    state.favorites.unshift({ name, info: state.currentMedia.info || "", url: state.currentMedia.id || "" });
    $("btnDetailFav").textContent = "❤️";
  }
  localStorage.setItem("mc_favs_v2", JSON.stringify(state.favorites));
});

function hideDetail() {
  $("detailPanel").classList.remove("active");
}

// ========== Player ==========
let currentSourceKey = null;

async function playEpisode(epIdx) {
  if (!state.currentMedia) return;
  const ep = state.currentMedia.episodes[epIdx];
  if (!ep) return;
  
  state.currentEpisode = ep;
  const mediaId = state.currentMedia.id || state.currentMedia.name;
  const epNum = extractEpNum(ep.name);
  const memKey = epNum > 0 ? `${mediaId}:${epNum}` : mediaId;
  
  // Check source memory
  const preferredSource = state.sourceMemory[memKey];
  
  $("playerPlaceholder").style.display = "none";
  $("playerControls").style.display = "flex";
  $("playerEpisodeList").style.display = "block";
  $("playerArea").classList.add("active");
  
  // Render episode list in player
  renderPlayerEpisodes(epIdx);
  
  // Try to find play URL
  await tryPlayWithFallback(mediaId, ep, preferredSource, memKey);
  
  // Add to history
  addToHistory(state.currentMedia.name, ep.name);
}

function renderPlayerEpisodes(currentIdx) {
  const eps = state.currentMedia?.episodes || [];
  $("playerEpisodesInner").innerHTML = eps.map((ep, i) =>
    `<button class="episode-btn${i === currentIdx ? ' playing' : ''}" data-idx="${i}">${ep.name}</button>`
  ).join("");
  $("playerEpisodesInner").querySelectorAll(".episode-btn").forEach(btn => {
    btn.addEventListener("click", () => {
      const idx = parseInt(btn.dataset.idx);
      playEpisode(idx);
    });
  });
}

async function tryPlayWithFallback(mediaId, ep, preferredSource, memKey) {
  const video = $("videoPlayer");
  const status = $("sourceStatus");
  
  // Build source list: preferred first, then all sources
  let sourceKeys = state.sources.map(s => s.sourceKey || s.name);
  if (preferredSource) {
    sourceKeys = [preferredSource, ...sourceKeys.filter(k => k !== preferredSource)];
  }
  
  // First try the episode's own URL
  if (ep.url) {
    status.innerHTML = '<span class="dot trying"></span>正在加载...';
    if (await tryPlayUrl(ep.url, video, status)) {
      if (preferredSource) state.sourceMemory[memKey] = preferredSource;
      localStorage.setItem("mc_srcmem_v2", JSON.stringify(state.sourceMemory));
      return;
    }
  }
  
  // Try each source
  for (const srcKey of sourceKeys) {
    status.innerHTML = `<span class="dot trying"></span>切换源: ${srcKey.substring(0, 20)}...`;
    try {
      const playUrl = await window.mediaCenter.getPlayUrl(mediaId, ep.name, srcKey);
      if (playUrl && await tryPlayUrl(playUrl, video, status)) {
        state.sourceMemory[memKey] = srcKey;
        localStorage.setItem("mc_srcmem_v2", JSON.stringify(state.sourceMemory));
        return;
      }
    } catch (e) {
      // Continue to next source
    }
  }
  
  status.innerHTML = '<span class="dot fail"></span>所有源均无法播放';
}

async function tryPlayUrl(url, video, status) {
  return new Promise((resolve) => {
    const timeout = setTimeout(() => {
      video.onloadeddata = null;
      video.onerror = null;
      resolve(false);
    }, 8000);
    
    video.onloadeddata = () => {
      clearTimeout(timeout);
      video.onerror = null;
      video.play().catch(() => {});
      status.innerHTML = '<span class="dot ok"></span>播放中';
      resolve(true);
    };
    
    video.onerror = () => {
      clearTimeout(timeout);
      video.onloadeddata = null;
      resolve(false);
    };
    
    video.src = url;
    video.load();
  });
}

// Player controls
const video = $("videoPlayer");
$("btnPlayPause").addEventListener("click", () => {
  if (video.paused) { video.play(); $("btnPlayPause").textContent = "⏸"; }
  else { video.pause(); $("btnPlayPause").textContent = "▶️"; }
});
$("btnStop").addEventListener("click", () => {
  video.pause();
  video.currentTime = 0;
  $("btnPlayPause").textContent = "▶️";
});
video.addEventListener("play", () => $("btnPlayPause").textContent = "⏸");
video.addEventListener("pause", () => $("btnPlayPause").textContent = "▶️");

video.addEventListener("timeupdate", () => {
  const pct = video.duration ? (video.currentTime / video.duration) * 100 : 0;
  $("progressBar").value = pct;
  $("currentTime").textContent = formatTime(video.currentTime);
  $("totalTime").textContent = formatTime(video.duration);
});

$("progressBar").addEventListener("input", () => {
  if (video.duration) {
    video.currentTime = ($("progressBar").value / 100) * video.duration;
  }
});

$("volSlider").addEventListener("input", () => {
  video.volume = $("volSlider").value / 100;
  $("volVal").textContent = $("volSlider").value + "%";
  state.volume = parseInt($("volSlider").value);
  localStorage.setItem("mc_vol", state.volume);
});
video.volume = state.volume / 100;
$("volSlider").value = state.volume;
$("volVal").textContent = state.volume + "%";

$("rateSelect").addEventListener("change", () => {
  video.playbackRate = parseFloat($("rateSelect").value);
  state.rate = parseFloat($("rateSelect").value);
  localStorage.setItem("mc_rate", state.rate);
});
video.playbackRate = state.rate;
$("rateSelect").value = state.rate;

$("btnPip").addEventListener("click", async () => {
  try {
    if (document.pictureInPictureElement) {
      await document.exitPictureInPicture();
    } else {
      await video.requestPictureInPicture();
    }
  } catch (e) {}
});

// ========== Platform Tabs ==========
function renderPlatformTabs() {
  const container = $("platformTabs");
  container.innerHTML = Object.entries(PLATFORMS_WIN).map(([k, v]) =>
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

// Persistent iframe cache: key -> iframe element
const iframeCache = {};
const multiIframeCache = {}; // platform -> { tabId -> iframe }

function loadPlatform(platform) {
  const container = $("mediaWebView");
  const info = PLATFORMS_WIN[platform];
  if (!info) return;

  if (info.multiTab) {
    renderMultiTabBar(platform);
    if (!state.multiTabs[platform]) {
      state.multiTabs[platform] = [{ id: 1, name: "标签页1", url: info.url }];
      state.activeMTab[platform] = 1;
    }
    if (!multiIframeCache[platform]) multiIframeCache[platform] = {};
    
    // Hide all existing iframes
    container.innerHTML = "";
    Object.values(iframeCache).forEach(f => f.style.display = "none");
    Object.values(multiIframeCache).forEach(tabs => Object.values(tabs).forEach(f => f.style.display = "none"));
    
    const activeTab = state.multiTabs[platform].find(t => t.id === state.activeMTab[platform]) || state.multiTabs[platform][0];
    const tabId = activeTab.id;
    
    // Create or reuse iframe for this tab
    if (!multiIframeCache[platform][tabId]) {
      const iframe = document.createElement("iframe");
      iframe.src = activeTab.url;
      iframe.setAttribute("allow", "autoplay; fullscreen");
      iframe.setAttribute("sandbox", "allow-scripts allow-same-origin allow-forms allow-popups");
      iframe.style.cssText = "width:100%;height:100%;border:none;";
      multiIframeCache[platform][tabId] = iframe;
    }
    const iframe = multiIframeCache[platform][tabId];
    iframe.style.display = "";
    if (!container.contains(iframe)) container.appendChild(iframe);
  } else {
    $("multitabBar").innerHTML = "";
    
    // Hide all existing iframes
    container.innerHTML = "";
    Object.values(iframeCache).forEach(f => f.style.display = "none");
    Object.values(multiIframeCache).forEach(tabs => Object.values(tabs).forEach(f => f.style.display = "none"));
    
    // Create or reuse iframe for this platform
    if (!iframeCache[platform]) {
      const iframe = document.createElement("iframe");
      iframe.src = info.url;
      iframe.setAttribute("allow", "autoplay; fullscreen");
      iframe.setAttribute("sandbox", "allow-scripts allow-same-origin allow-forms allow-popups");
      iframe.style.cssText = "width:100%;height:100%;border:none;";
      iframeCache[platform] = iframe;
    }
    const iframe = iframeCache[platform];
    iframe.style.display = "";
    if (!container.contains(iframe)) container.appendChild(iframe);
  }
}

// ========== Multi-Tab (Google/Bing/GitHub) ==========
function renderMultiTabBar(platform) {
  const tabs = state.multiTabs[platform] || [];
  const activeId = state.activeMTab[platform];
  let html = tabs.map(t =>
    `<div class="mtab${t.id === activeId ? ' active' : ''}" data-tid="${t.id}" data-platform="${platform}">
      ${t.name}<span class="mtab-close" data-tid="${t.id}">✕</span>
    </div>`
  ).join("");
  html += `<button class="mtab-add" data-platform="${platform}">+</button>`;
  $("multitabBar").innerHTML = html;

  $("multitabBar").querySelectorAll(".mtab").forEach(tab => {
    tab.addEventListener("click", (e) => {
      if (e.target.classList.contains("mtab-close")) {
        const tid = parseInt(e.target.dataset.tid);
        closeMTab(platform, tid);
        return;
      }
      const tid = parseInt(tab.dataset.tid);
      state.activeMTab[platform] = tid;
      loadPlatform(platform);
    });
    tab.addEventListener("contextmenu", (e) => {
      e.preventDefault();
      showCtxMenu(e.clientX, e.clientY, [
        { label: "✏️ 重命名", action: () => renameMTab(platform, parseInt(tab.dataset.tid)) },
        { label: "❌ 关闭", action: () => closeMTab(platform, parseInt(tab.dataset.tid)) },
      ]);
    });
  });

  $("multitabBar").querySelector(".mtab-add")?.addEventListener("click", () => {
    const info = PLATFORMS_WIN[platform];
    const maxId = (state.multiTabs[platform] || []).reduce((m, t) => Math.max(m, t.id), 0);
    const newId = maxId + 1;
    state.multiTabs[platform].push({ id: newId, name: `标签页${newId}`, url: info.url });
    state.activeMTab[platform] = newId;
    loadPlatform(platform);
  });
}

function closeMTab(platform, tid) {
  state.multiTabs[platform] = state.multiTabs[platform].filter(t => t.id !== tid);
  // Remove cached iframe
  if (multiIframeCache[platform] && multiIframeCache[platform][tid]) {
    const f = multiIframeCache[platform][tid];
    if (f.parentNode) f.parentNode.removeChild(f);
    delete multiIframeCache[platform][tid];
  }
  if (state.multiTabs[platform].length === 0) {
    state.multiTabs[platform] = [{ id: 1, name: "标签页1", url: PLATFORMS_WIN[platform].url }];
    state.activeMTab[platform] = 1;
  } else if (state.activeMTab[platform] === tid) {
    state.activeMTab[platform] = state.multiTabs[platform][0].id;
  }
  loadPlatform(platform);
}

function renameMTab(platform, tid) {
  const tab = state.multiTabs[platform].find(t => t.id === tid);
  if (!tab) return;
  const newName = prompt("新标签名:", tab.name);
  if (newName && newName.trim()) {
    tab.name = newName.trim();
    renderMultiTabBar(platform);
  }
}

// ========== Context Menu ==========
function showCtxMenu(x, y, items) {
  const menu = $("ctxMenu");
  menu.innerHTML = items.map(i => `<button>${i.label}</button>`).join("");
  menu.style.left = x + "px";
  menu.style.top = y + "px";
  menu.classList.add("active");
  menu.querySelectorAll("button").forEach((btn, idx) => {
    btn.addEventListener("click", () => {
      menu.classList.remove("active");
      items[idx].action();
    });
  });
  const closeMenu = () => { menu.classList.remove("active"); document.removeEventListener("click", closeMenu); };
  setTimeout(() => document.addEventListener("click", closeMenu), 100);
}

// ========== Favorites ==========
function renderFavorites() {
  const container = $("favoritesList");
  if (state.favorites.length === 0) {
    container.innerHTML = `<div class="empty-state"><span class="icon">💔</span><span>暂无收藏</span></div>`;
    return;
  }
  container.innerHTML = state.favorites.map(f =>
    `<div class="fav-item" data-name="${escapeHTML(f.name)}">
      <span class="fav-name">${f.name}</span>
      <span>${f.info||''}</span>
      <button class="fav-remove" data-name="${escapeHTML(f.name)}">✕</button>
    </div>`
  ).join("");

  container.querySelectorAll(".fav-item").forEach(item => {
    item.addEventListener("click", async (e) => {
      if (e.target.classList.contains("fav-remove")) return;
      const name = item.dataset.name;
      $("searchInput").value = name;
      switchTab("home");
      await searchMedia(name);
    });
  });
  container.querySelectorAll(".fav-remove").forEach(btn => {
    btn.addEventListener("click", (e) => {
      e.stopPropagation();
      const name = btn.dataset.name;
      state.favorites = state.favorites.filter(f => f.name !== name);
      localStorage.setItem("mc_favs_v2", JSON.stringify(state.favorites));
      renderFavorites();
    });
  });
}

// ========== History ==========
function renderHistory() {
  const container = $("historyList");
  if (state.history.length === 0) {
    container.innerHTML = `<div class="empty-state"><span class="icon">🕐</span><span>暂无历史</span></div>`;
    return;
  }
  container.innerHTML = `
    <button id="btnClearHistory" style="margin-bottom:8px;padding:6px 12px;background:var(--danger);color:#fff;border:none;border-radius:6px;cursor:pointer;">清空历史</button>
    ${state.history.map(h =>
      `<div class="hist-item" data-name="${escapeHTML(h.name)}">
        <span class="hist-name">${h.name}</span>
        <span class="hist-time">${h.ep || ''} - ${h.time || ''}</span>
      </div>`
    ).join("")}`;

  $("btnClearHistory")?.addEventListener("click", () => {
    state.history = [];
    localStorage.setItem("mc_hist_v2", "[]");
    renderHistory();
  });

  container.querySelectorAll(".hist-item").forEach(item => {
    item.addEventListener("click", async () => {
      const name = item.dataset.name;
      $("searchInput").value = name;
      switchTab("home");
      await searchMedia(name);
    });
  });
}

function addToHistory(name, ep) {
  const entry = { name, ep: ep || "", time: new Date().toLocaleString() };
  // Remove duplicate
  state.history = state.history.filter(h => h.name !== name || h.ep !== ep);
  state.history.unshift(entry);
  if (state.history.length > 100) state.history = state.history.slice(0, 100);
  localStorage.setItem("mc_hist_v2", JSON.stringify(state.history));
}

// ========== Sources Manager ==========
async function renderSources() {
  const container = $("sourcesList");
  container.innerHTML = '<div class="empty-state"><span class="icon">⏳</span><span>加载中...</span></div>';
  
  try {
    const info = await window.mediaCenter.getSourcesInfo();
    const sources = info.sources || [];
    const origin = info.origin || "local";
    const count = info.count || sources.length;
    
    // Stats
    const statsHtml = `<div class="src-stats">
      <div class="src-stat">📡 共 <span class="num">${count}</span> 个源</div>
      <div class="src-stat">📍 来源: <span class="src-badge ${origin}">${origin === "remote" ? "GitHub远程" : "本地内置"}</span></div>
    </div>`;
    
    const listHtml = sources.map((s, i) => `
      <div class="src-item">
        <span class="src-name">${i+1}. ${s.name || "未命名"}</span>
        <span class="src-url">${s.api_url || s.search_url || ""}</span>
        <span class="src-badge ${s.origin || origin}">${s.origin === "remote" ? "远程" : "本地"}</span>
      </div>
    `).join("");
    
    container.innerHTML = statsHtml + (sources.length > 0 ? listHtml : '<div class="empty-state"><span class="icon">😕</span><span>暂无源</span></div>');
  } catch (e) {
    container.innerHTML = `<div class="empty-state"><span class="icon">❌</span><span>加载失败: ${e.message}</span></div>`;
  }
}

// Refresh sources button
$("btnRefreshSources")?.addEventListener("click", async () => {
  await renderSources();
});

// ========== Settings ==========
function loadSettings() {
  $("setVolSlider").value = state.volume;
  $("setVolVal").textContent = state.volume + "%";
  $("setRateSelect").value = state.rate;
}

$("setVolSlider").addEventListener("input", function() {
  state.volume = parseInt(this.value);
  $("setVolVal").textContent = state.volume + "%";
  video.volume = state.volume / 100;
  $("volSlider").value = state.volume;
  $("volVal").textContent = state.volume + "%";
  localStorage.setItem("mc_vol", state.volume);
});

$("setRateSelect").addEventListener("change", function() {
  state.rate = parseFloat(this.value);
  video.playbackRate = state.rate;
  $("rateSelect").value = state.rate;
  localStorage.setItem("mc_rate", state.rate);
});

$("btnClearCache").addEventListener("click", () => {
  if (confirm("确定清空所有缓存（收藏/历史/消息）？")) {
    localStorage.clear();
    state.favorites = [];
    state.history = [];
    state.messages = [];
    state.sourceMemory = {};
    renderFavorites();
    renderHistory();
    renderMessages();
    alert("已清空");
  }
});

// ========== Load Sources ==========
async function loadSources() {
  try {
    state.sources = await window.mediaCenter.getSources();
  } catch (e) {
    // Use built-in sources
    try {
      const resp = await fetch("default_sources.json");
      state.sources = await resp.json();
    } catch (e2) {
      state.sources = [];
    }
  }
}

// ========== Init ==========
(async function init() {
  // Sources tab is now available on all platforms
  
  await loadSources();
  renderMessages();
  switchTab("home");
  
  // Apply saved settings to player
  video.volume = state.volume / 100;
  video.playbackRate = state.rate;
})();
