const { contextBridge, ipcRenderer } = require("electron");

contextBridge.exposeInMainWorld("mediaCenter", {
  platform: process.platform,
  isWindows: process.platform === "win32",
  switchPlatform: (platform) => ipcRenderer.send("switch-platform", platform),
  onPlatformChanged: (callback) => {
    ipcRenderer.on("platform-changed", (_, platform) => callback(platform));
  },
  getSources: () => ipcRenderer.invoke("get-sources"),
  getSourcesInfo: () => ipcRenderer.invoke("get-sources-info"),
  searchMedia: (query) => ipcRenderer.invoke("search-media", query),
  getEpisodes: (name, mediaId) => ipcRenderer.invoke("get-episodes", name, mediaId),
  getPlayUrl: (mediaId, episodeName, sourceKey) => ipcRenderer.invoke("get-play-url", mediaId, episodeName, sourceKey),
  syncGitHubReleases: () => ipcRenderer.invoke("sync-github-releases"),
  openExternal: (url) => ipcRenderer.invoke("open-external", url),
  getFavorites: () => ipcRenderer.invoke("get-favorites"),
  addFavorite: (item) => ipcRenderer.send("add-favorite", item),
  removeFavorite: (id) => ipcRenderer.send("remove-favorite", id),
  getHistory: () => ipcRenderer.invoke("get-history"),
  clearHistory: () => ipcRenderer.send("clear-history"),
  playMedia: (url, name) => ipcRenderer.send("play-media", url, name),
  onPlayState: (callback) => {
    ipcRenderer.on("play-state", (_, state) => callback(state));
  },
});
