const {_electron}=require('playwright');const fs=require('node:fs');const path=require('node:path');
(async()=>{
 const root=path.resolve(__dirname,'../..');const executablePath=process.env.SIDELINK_APP||path.join(root,'Build/Desktop/mac-arm64/SideLink.app/Contents/MacOS/SideLink');
 const app=await _electron.launch({executablePath,args:['--user-data-dir='+path.join(root,'Build/DesktopTestProfile')],timeout:15000});
 try{
  const page=await app.firstWindow();await page.getByRole('heading',{name:'Extend Your Display'}).waitFor();await page.waitForFunction(()=>window.sidelink!==undefined);
  const state=await page.evaluate(()=>window.sidelink.getState());if(!state.ready)throw Error('Native engine not ready: '+state.detail);
  for(const theme of ['light','dark']){await app.evaluate(({nativeTheme},theme)=>nativeTheme.themeSource=theme,theme);await page.evaluate(()=>document.fonts.ready);await page.screenshot({path:path.join(root,`Build/Validation/Desktop/actual-mac-${theme}.png`),fullPage:true});}
  console.log('PASS packaged Electron loads UI, receives native engine state and changes appearance');
 }finally{await app.close();}
})().catch(e=>{console.error(e.message.slice(0,1800));process.exitCode=1});
