const { app, BrowserWindow, ipcMain, shell, net } = require("electron");
const path = require("path");
const fs = require("fs");

let mainWindow;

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

app.whenReady().then(createWindow);

app.on("window-all-closed", () => {
  if (process.platform !== "darwin") app.quit();
});

app.on("activate", () => {
  if (BrowserWindow.getAllWindows().length === 0) createWindow();
});

// ========== IPC Handlers ==========

ipcMain.handle("open-external", async (_, url) => {
  await shell.openExternal(url);
});

ipcMain.handle("get-sources", async () => {
  try {
    const m3uPath = path.join(__dirname, "list.m3u");
    if (fs.existsSync(m3uPath)) {
      const content = fs.readFileSync(m3uPath, "utf-8");
      const channels = [];
      const lines = content.split("\n");
      for (let i = 0; i < lines.length; i++) {
        const line = lines[i].trim();
        if (line.startsWith("#EXTINF:")) {
          const nameMatch = line.match(/,([^,]+)$/);
          const name = nameMatch ? nameMatch[1].trim() : "Unknown";
          const nextLine = lines[i + 1]?.trim();
          if (nextLine && nextLine.startsWith("http")) {
            channels.push({ name, url: nextLine });
          }
        }
      }
      return channels;
    }
  } catch (e) {}
  return [];
});

ipcMain.handle("search-media", async (_, query, source) => {
  try {
    // Try to search from default sources
    const sourcesPath = path.join(__dirname, "default_sources.json");
    if (fs.existsSync(sourcesPath)) {
      const sources = JSON.parse(fs.readFileSync(sourcesPath, "utf-8"));
      const results = [];
      for (const src of sources.slice(0, 3)) {
        try {
          const searchUrl = src.search_url.replace("{keyword}", encodeURIComponent(query));
          const resp = await fetch(searchUrl, { 
            headers: { "User-Agent": "Mozilla/5.0" },
            signal: AbortSignal.timeout(5000),
          });
          if (resp.ok) {
            const text = await resp.text();
            // Simple JSON parsing
            try {
              const json = JSON.parse(text);
              const items = json.list || json.data || json.results || json.videos || [];
              items.slice(0, 10).forEach(item => {
                results.push({
                  name: item.name || item.title || item.vod_name || "Unknown",
                  url: item.url || item.link || item.vod_play_url || "",
                  info: item.remarks || item.type || "",
                });
              });
            } catch {
              // Try to extract from HTML
              const nameMatches = text.match(/<a[^>]*class="[^"]*title[^"]*"[^>]*>([^<]+)<\/a>/gi);
              if (nameMatches) {
                nameMatches.slice(0, 10).forEach(m => {
                  const name = m.replace(/<[^>]+>/g, "").trim();
                  if (name) results.push({ name, url: "", info: "" });
                });
              }
            }
          }
        } catch (e) {}
      }
      return results;
    }
  } catch (e) {}
  return [];
});

ipcMain.handle("get-favorites", async () => {
  return [];
});

ipcMain.handle("get-history", async () => {
  return [];
});
