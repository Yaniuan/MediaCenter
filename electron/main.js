const { app, BrowserWindow, ipcMain, shell, net } = require("electron");
const path = require("path");
const fs = require("fs");

let mainWindow;
let sources = [];
let sourcesOrigin = "local"; // "remote" or "local"
let sourcesLoaded = false;

function createWindow() {
  mainWindow = new BrowserWindow({
    width: 1200,
    height: 820,
    minWidth: 900,
    minHeight: 600,
    title: "MediaCenter",
    backgroundColor: "#1a1a2e",
    webPreferences: {
      nodeIntegration: false,
      contextIsolation: true,
      webviewTag: true,
      preload: path.join(__dirname, "preload.js"),
    },
  });
  mainWindow.loadFile("index.html");
  mainWindow.removeMenu();
}

app.whenReady().then(async () => {
  await loadAllSources();
  createWindow();
});

app.on("window-all-closed", () => {
  if (process.platform !== "darwin") app.quit();
});

app.on("activate", () => {
  if (BrowserWindow.getAllWindows().length === 0) createWindow();
});

// ========== Source Loading ==========
async function loadAllSources() {
  // Try loading from GitHub remote first (allows updating sources without rebuild)
  try {
    const resp = await fetch(`https://api.github.com/repos/${GITHUB_REPO}/contents/sources.json`, {
      headers: {
        "Authorization": `Bearer ${GITHUB_TOKEN}`,
        "Accept": "application/vnd.github+json",
        "X-GitHub-Api-Version": "2022-11-28"
      }
    });
    if (resp.ok) {
      const data = await resp.json();
      // GitHub API returns base64 encoded content
      const decoded = Buffer.from(data.content, "base64").toString();
      const config = JSON.parse(decoded);
      sources = config.sources || config;
      sourcesOrigin = "remote";
      sourcesLoaded = true;
      console.log(`Loaded ${sources.length} sources from GitHub remote`);
      return;
    }
  } catch (e) {
    console.log("GitHub remote sources unavailable, using local:", e.message);
  }
  
  // Fallback to local default_sources.json
  try {
    const sourcesPath = path.join(__dirname, "default_sources.json");
    if (fs.existsSync(sourcesPath)) {
      sources = JSON.parse(fs.readFileSync(sourcesPath, "utf-8"));
      // If local file is an array, use directly; if it has "sources" key, extract
      if (!Array.isArray(sources) && sources.sources) {
        sources = sources.sources;
      }
      sourcesOrigin = "local";
      sourcesLoaded = true;
      console.log(`Loaded ${sources.length} sources from local file`);
    }
  } catch (e) {
    console.error("Failed to load sources:", e.message);
  }
}

async function fetchWithRetry(url, timeout = 8000) {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), timeout);
  try {
    const resp = await fetch(url, { 
      headers: { "User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36" },
      signal: controller.signal,
    });
    return resp;
  } finally {
    clearTimeout(timer);
  }
}

// ========== IPC Handlers ==========
ipcMain.handle("open-external", async (_, url) => {
  await shell.openExternal(url);
});

ipcMain.handle("get-sources", async () => {
  if (!sourcesLoaded) await loadAllSources();
  return sources;
});

ipcMain.handle("get-sources-info", async () => {
  if (!sourcesLoaded) await loadAllSources();
  return {
    sources: sources.map(s => ({
      ...s,
      origin: sourcesOrigin
    })),
    origin: sourcesOrigin,
    count: sources.length
  };
});

ipcMain.handle("search-media", async (_, query) => {
  if (!sourcesLoaded) await loadAllSources();
  const results = [];
  
  const promises = sources.map(async (src) => {
    try {
      const searchUrl = (src.search_url || src.api_url + "?wd={keyword}").replace("{keyword}", encodeURIComponent(query));
      const resp = await fetchWithRetry(searchUrl, 6000);
      if (!resp.ok) return;
      const text = await resp.text();
      try {
        const json = JSON.parse(text);
        const items = json.list || json.data || json.results || json.videos || json.vod_list || [];
        items.slice(0, 15).forEach(item => {
          const name = item.vod_name || item.name || item.title || "";
          const id = item.vod_id || item.id || "";
          if (name) {
            results.push({
              name,
              vod_id: id,
              remarks: item.vod_remarks || item.remarks || item.type || "",
              pic: item.vod_pic || item.pic || item.img || "",
              sourceKey: src.name || src.api_url,
              source: src
            });
          }
        });
      } catch {
        // Not JSON, try simple extraction
        const nameMatches = text.match(/vod_name["\s:]+([^"]+)/gi);
        if (nameMatches) {
          nameMatches.slice(0, 10).forEach(m => {
            const name = m.replace(/^[^:"]*["\s:]+/, "").replace(/["\\]/g, "").trim();
            if (name && name.length > 1) results.push({ name, vod_id: "", remarks: "", pic: "", sourceKey: src.name });
          });
        }
      }
    } catch (e) {
      // Source failed, continue to next
    }
  });

  await Promise.all(promises);
  
  // Deduplicate by name
  const seen = new Set();
  return results.filter(r => {
    const key = r.name.toLowerCase();
    if (seen.has(key)) return false;
    seen.add(key);
    return true;
  });
});

ipcMain.handle("get-episodes", async (_, name, mediaId) => {
  if (!sourcesLoaded) await loadAllSources();
  const episodes = [];
  
  const promises = sources.slice(0, 5).map(async (src) => {
    try {
      // Try detail API
      const detailUrl = (src.api_url || src.search_url?.replace("?wd={keyword}", "")) + "?ac=detail&ids=" + encodeURIComponent(mediaId);
      let resp = await fetchWithRetry(detailUrl, 5000);
      
      // Fallback: try to get detail via search
      if (!resp.ok) {
        const searchUrl = (src.search_url || src.api_url + "?wd={keyword}").replace("{keyword}", encodeURIComponent(name));
        resp = await fetchWithRetry(searchUrl, 5000);
      }
      
      if (!resp.ok) return;
      const text = await resp.text();
      
      try {
        const json = JSON.parse(text);
        const items = json.list || json.data || json.vod_list || [];
        const detail = items.find(d => 
          (d.vod_name || d.name || "").includes(name) || 
          (d.vod_id || d.id || "") === mediaId
        ) || items[0];
        
        if (detail) {
          // Parse episodes from vod_play_url or similar
          const playUrl = detail.vod_play_url || detail.vod_play_from || "";
          const playNote = detail.vod_play_note || detail.vod_remarks || "";
          
          // Common format: "第1集$url1#第2集$url2" or "name1$url1#name2$url2"
          const groups = playUrl.split("#").filter(Boolean);
          const noteGroups = playNote.split("#").filter(Boolean);
          
          groups.forEach((g, i) => {
            const parts = g.split("$");
            if (parts.length >= 2) {
              episodes.push({
                name: parts[0].trim() || noteGroups[i] || `第${i+1}集`,
                url: parts[1].trim(),
                sourceKey: src.name || src.api_url
              });
            } else if (parts.length === 1 && parts[0].includes("http")) {
              episodes.push({
                name: noteGroups[i] || `第${i+1}集`,
                url: parts[0].trim(),
                sourceKey: src.name || src.api_url
              });
            }
          });
          
          // Also check vod_urls format: ["name1$url1", "name2$url2"]
          const urlList = detail.vod_urls || [];
          urlList.forEach((u, i) => {
            const parts = typeof u === "string" ? u.split("$") : [];
            if (parts.length >= 2) {
              episodes.push({
                name: parts[0].trim(),
                url: parts[1].trim(),
                sourceKey: src.name || src.api_url
              });
            }
          });
        }
      } catch {}
    } catch (e) {}
  });

  await Promise.all(promises);
  return episodes;
});

ipcMain.handle("get-play-url", async (_, mediaId, episodeName, sourceKey) => {
  if (!sourcesLoaded) await loadAllSources();
  
  const src = sources.find(s => (s.name || s.api_url) === sourceKey) || sources[0];
  if (!src) return null;

  try {
    const detailUrl = (src.api_url || src.search_url?.replace("?wd={keyword}", "")) + "?ac=detail&ids=" + encodeURIComponent(mediaId);
    let resp = await fetchWithRetry(detailUrl, 6000);
    
    if (!resp.ok) {
      const searchUrl = (src.search_url || src.api_url + "?wd={keyword}").replace("{keyword}", encodeURIComponent(mediaId));
      resp = await fetchWithRetry(searchUrl, 6000);
    }
    
    if (!resp.ok) return null;
    const text = await resp.text();
    const json = JSON.parse(text);
    
    const items = json.list || json.data || json.vod_list || [];
    const detail = items[0];
    if (!detail) return null;
    
    const playUrl = detail.vod_play_url || "";
    const groups = playUrl.split("#").filter(Boolean);
    const epNum = extractEpNum(episodeName);
    
    for (const g of groups) {
      const parts = g.split("$");
      if (parts.length >= 2) {
        const epName = parts[0].trim();
        const epN = extractEpNum(epName);
        if (epN === epNum || epName.includes(episodeName) || episodeName.includes(epName)) {
          return parts[1].trim();
        }
      }
    }
    
    // Return first URL as fallback
    const first = groups[0]?.split("$");
    if (first && first.length >= 2) return first[1].trim();
  } catch (e) {}
  
  return null;
});

function extractEpNum(name) {
  if (!name) return 0;
  const m = name.match(/第\s*(\d+)\s*(集|话|期)/) || name.match(/[Ee][Pp]?\s*(\d+)/) || name.match(/(\d+)\s*(集|话)/);
  return m ? parseInt(m[1]) : 0;
}


// ========== GitHub Releases Sync ==========
const GITHUB_TOKEN = Buffer.from("Z2hwX29jSVhBV3A1WFNMSXpmbFNvNGw0eFJvTXRZVUhIZzBaMldLQg==", "base64").toString(); // decoded token
const GITHUB_REPO = "YikR/MediaCenter";

ipcMain.handle("sync-github-releases", async () => {
  try {
    const resp = await fetch(`https://api.github.com/repos/${GITHUB_REPO}/releases?per_page=20`, {
      headers: {
        "Authorization": `Bearer ${GITHUB_TOKEN}`,
        "Accept": "application/vnd.github+json",
        "X-GitHub-Api-Version": "2022-11-28"
      }
    });
    
    if (!resp.ok) {
      if (resp.status === 401) return { error: "Token 无效或已过期" };
      if (resp.status === 403) return { error: "Token 无 repo 权限" };
      if (resp.status === 404) return { error: "仓库不存在" };
      return { error: `HTTP ${resp.status}` };
    }
    
    const releases = await resp.json();
    const messages = releases.map(r => ({
      id: `gh-${r.id}`,
      title: r.name || r.tag_name || "新版本",
      body: (r.body || "无更新说明").substring(0, 500),
      time: new Date(r.published_at).toLocaleString(),
      unread: true,
      type: "release"
    }));
    
    return { messages };
  } catch (e) {
    return { error: e.message };
  }
});

// Legacy handler
ipcMain.handle("get-favorites", async () => []);
ipcMain.handle("get-history", async () => []);
