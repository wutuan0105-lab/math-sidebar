const {contextBridge, ipcRenderer} = require('electron');
contextBridge.exposeInMainWorld('mathSidebar', {
  send: (action, data) => ipcRenderer.invoke('math-action', action, data),
});
