// Test-only engine fixture: never included in the application package.
const {chromium}=require('playwright');const http=require('node:http');const fs=require('node:fs');const path=require('node:path');const assert=require('node:assert/strict');
(async()=>{
 const root=path.resolve(__dirname,'../dist'),out=path.resolve(__dirname,'../../Build/Validation/Desktop');fs.mkdirSync(out,{recursive:true});
 const server=http.createServer((req,res)=>{const file=path.resolve(root,'.'+new URL(req.url,'http://localhost').pathname);if(!file.startsWith(root+'/')){res.writeHead(403);res.end();return;}const target=file.endsWith('/')?file+'index.html':file;try{const type=target.endsWith('.js')?'text/javascript':target.endsWith('.css')?'text/css':target.endsWith('.woff2')?'font/woff2':'text/html';res.setHeader('Content-Type',type);res.end(fs.readFileSync(target));}catch{res.writeHead(404);res.end();}}).listen(0,'127.0.0.1');await new Promise(resolve=>server.once('listening',resolve));
 const browser=await chromium.launch({headless:true,...(process.env.CHROME_PATH?{executablePath:process.env.CHROME_PATH}:{})});
 try{
  for(const platform of ['mac','windows'])for(const theme of ['light','dark']){
   const page=await browser.newPage({viewport:{width:1160,height:820},colorScheme:theme});const errors=[];page.on('pageerror',e=>errors.push(e.message));
   await page.addInitScript(({platform})=>{
    window.commands=[];let receive;const state={ready:true,platform,status:'Waiting for your tablet',detail:'Open SideLink on your tablet and tap Start Receiving.',active:false,streaming:false,stopping:false,nearby:[{id:'192.168.1.2',name:'My iPad'}],usbDevices:[{id:'7',name:'iPad · 12345678'}],displays:[{id:'virtual',name:'Extended display'}],usbSupported:true,needsDisplaySetup:false};
    window.testState=next=>{Object.assign(state,next);receive({...state});};
    window.sidelink={platform,getState:async()=>state,onState:callback=>{receive=callback;return()=>{}},command:async(action,settings)=>{window.commands.push({action,settings});if(action==='connect')window.testState({active:true,status:'Connecting…',detail:'Authenticating your tablet.'});if(action==='disconnect')window.testState({active:false,status:'Disconnected',detail:'Ready to connect again.'});return {ok:true,text:'Test diagnostics'};}};
   },{platform});
   await page.goto(`http://127.0.0.1:${server.address().port}/index.html`);await page.getByRole('heading',{name:'Extend Your Display'}).waitFor();await page.evaluate(()=>document.fonts.ready);
   await page.locator('#pairing-code').fill('k7-m4 qx');assert.equal(await page.locator('#pairing-code').inputValue(),'K7M4QX');
   await page.screenshot({path:path.join(out,`${platform}-${theme}.png`),fullPage:true});
   assert(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth),'No horizontal overflow');
   await page.getByRole('button',{name:'Connect',exact:true}).click();assert.equal(await page.evaluate(()=>window.commands.at(-1).settings.code),'K7M4QX');await page.getByRole('button',{name:'Disconnect',exact:true}).click();
   await page.getByRole('button',{name:'USB-C',exact:true}).click();assert.equal(await page.getByText('Nearby tablet',{exact:true}).count(),0);
   await page.getByRole('button',{name:'Wi-Fi',exact:true}).click();await page.getByRole('button',{name:'Connect using an IP address…',exact:true}).click();await page.getByLabel('Tablet IP address').fill('192.168.1.10');await page.getByRole('button',{name:'Connect',exact:true}).click();assert.equal(await page.evaluate(()=>window.commands.at(-1).settings.address),'192.168.1.10');await page.getByRole('button',{name:'Disconnect',exact:true}).click();
   await page.evaluate(()=>window.testState({needsDisplaySetup:true,needsPermission:true}));
   await page.getByRole('button',{name:'Display & connection options',exact:true}).click();await page.getByLabel('Display quality',{exact:true}).selectOption('Compatibility');
   await page.setViewportSize({width:780,height:620});assert(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth),'Compact layout has no overflow');await page.screenshot({path:path.join(out,`${platform}-${theme}-compact.png`),fullPage:true});
   assert.deepEqual(errors,[]);await page.close();console.log(`PASS ${platform} ${theme}: layout, code normalization, connect/disconnect, transports, manual IP, options, compact width`);
  }
 }finally{await browser.close();server.close();}
})().catch(e=>{console.error(e);process.exit(1)});
