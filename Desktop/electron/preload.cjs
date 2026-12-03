const {contextBridge,ipcRenderer}=require('electron');
contextBridge.exposeInMainWorld('sidelink',{
  platform:process.platform==='darwin'?'mac':'windows',
  getState:()=>ipcRenderer.invoke('sidelink:state'),
  command:(action,settings)=>ipcRenderer.invoke('sidelink:command',action,settings),
  onState:callback=>{const listener=(_event,state)=>callback(state);ipcRenderer.on('sidelink:state',listener);return ()=>ipcRenderer.removeListener('sidelink:state',listener);}
});
