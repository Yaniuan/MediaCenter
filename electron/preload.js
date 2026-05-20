const { contextBridge, ipcRenderer } = require("electron");

contextBridge.exposeInMainWorld("mediaCenter", {
  platform: process.platform,
  isWindows: process.platform === "win32",
  switchPlatform: (platform) => ipcRenderer.send("switch-platform", platform),
  onPlatformChanged: (callback) => {
    ipcRenderer.on("platform-changed", (_, platform) => callback(platform));
  },
  getSources: () => ipcRenderer.invoke("get-sources"),
  searchMedia: (query, source) => ipcRenderer.invoke("search-media", query, source),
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
