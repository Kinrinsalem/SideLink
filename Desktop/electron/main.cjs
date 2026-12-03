const {app,BrowserWindow,ipcMain,nativeTheme,Menu,protocol,net,dialog}=require('electron');
const path=require('node:path');const {pathToFileURL}=require('node:url');
const {NativeBridge}=require('./bridge.cjs');const {validate}=require('./commands.cjs');
protocol.registerSchemesAsPrivileged([{scheme:'sidelink',privileges:{standard:true,secure:true,supportFetchAPI:true}}]);
let window,bridge,quitting=false;
let state={ready:false,platform:process.platform==='darwin'?'mac':'windows',status:'Starting SideLink…',detail:'Preparing your display connection.',active:false,streaming:false,nearby:[],usbDevices:[],displays:[],usbSupported:false};
if(!app.requestSingleInstanceLock())app.quit();
else {
  app.on('second-instance',()=>{if(window){if(window.isMinimized())window.restore();window.show();window.focus();}});
  app.whenReady().then(()=>{
    const renderer=path.resolve(__dirname,'../dist');
    protocol.handle('sidelink',request=>{
      const url=new URL(request.url);if(url.host!=='app')return new Response('Not found',{status:404});
      let filename;try{filename=decodeURIComponent(url.pathname);}catch{return new Response('Bad request',{status:400});}
      const file=path.resolve(renderer,'.'+(filename==='/'?'/index.html':filename));
      if(!file.startsWith(renderer+path.sep))return new Response('Forbidden',{status:403});
      return net.fetch(pathToFileURL(file).toString());
    });
    const dark=nativeTheme.shouldUseDarkColors;
    window=new BrowserWindow({width:1160,height:820,minWidth:780,minHeight:620,title:'SideLink',show:false,backgroundColor:dark?'#000000':'#ffffff',titleBarStyle:'hidden',trafficLightPosition:{x:20,y:22},...(process.platform==='win32'?{titleBarOverlay:{color:dark?'#000000':'#ffffff',symbolColor:dark?'#ffffff':'#1d1d1f',height:58}}:{}),webPreferences:{preload:path.join(__dirname,'preload.cjs'),contextIsolation:true,nodeIntegration:false,sandbox:true,webSecurity:true}});
    window.webContents.setWindowOpenHandler(()=>({action:'deny'}));
    window.webContents.on('will-navigate',(event,url)=>{if(url!=='sidelink://app/index.html')event.preventDefault();});
    window.webContents.session.setPermissionRequestHandler((_contents,_permission,callback)=>callback(false));
    window.webContents.session.setPermissionCheckHandler(()=>false);
    const trusted=event=>event.sender===window.webContents&&event.senderFrame===window.webContents.mainFrame&&event.senderFrame.url==='sidelink://app/index.html';
    ipcMain.handle('sidelink:state',event=>{if(!trusted(event))throw new Error('Untrusted sender.');return state;});
    ipcMain.handle('sidelink:command',async(event,action,settings)=>{
      if(!trusted(event))throw new Error('Untrusted sender.');
      try{
        const clean=validate(action,settings);
        if(action==='setupDisplay'){
          const choice=await dialog.showMessageBox(window,{type:'info',buttons:['Continue','Cancel'],defaultId:0,cancelId:1,title:'Set Up Extended Display',message:'Install the Windows virtual display driver',detail:'SideLink will download the verified setup from the driver’s official release. Choose Install in VDD Control. Windows may ask for administrator approval.'});
          if(choice.response!==0)return {ok:true,cancelled:true};
        }
        return await bridge.command(action,clean);
      }catch(error){return {ok:false,error:error.message};}
    });
    const nativeDir=app.isPackaged?path.join(process.resourcesPath,'native'):path.join(__dirname,'../native',process.platform==='darwin'?`mac/${process.arch}`:'win');
    const executable=path.join(nativeDir,process.platform==='darwin'?'SideLinkEngine':app.isPackaged?'SideLinkEngine.exe':'SideLink.exe');
    bridge=new NativeBridge(executable,process.platform==='win32'?['--bridge']:[]);
    const update=next=>{state={...state,...next};if(!window.isDestroyed())window.webContents.send('sidelink:state',state);};
    bridge.on('state',update);bridge.on('unavailable',detail=>update({ready:false,active:false,streaming:false,status:'Display engine unavailable',detail}));bridge.start();
    nativeTheme.on('updated',()=>{if(window.isDestroyed())return;const dark=nativeTheme.shouldUseDarkColors;window.setBackgroundColor(dark?'#000000':'#ffffff');if(process.platform==='win32')window.setTitleBarOverlay({color:dark?'#000000':'#ffffff',symbolColor:dark?'#ffffff':'#1d1d1f'});});
    Menu.setApplicationMenu(Menu.buildFromTemplate([...(process.platform==='darwin'?[{label:'SideLink',submenu:[{role:'about'},{type:'separator'},{role:'hide'},{role:'hideOthers'},{type:'separator'},{role:'quit'}]}]:[]),{label:'Edit',submenu:[{role:'undo'},{role:'redo'},{type:'separator'},{role:'cut'},{role:'copy'},{role:'paste'},{role:'selectAll'}]},{label:'Window',submenu:[{role:'minimize'},{role:'close'}]}]));
    window.once('ready-to-show',()=>window.show());window.loadURL('sidelink://app/index.html');
    window.on('closed',()=>app.quit());
  });
  app.on('before-quit',event=>{if(quitting)return;event.preventDefault();quitting=true;Promise.resolve(bridge?.close()).finally(()=>app.quit());});
  app.on('window-all-closed',()=>app.quit());
}
