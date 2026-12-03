const {test}=require('node:test');
const assert=require('node:assert/strict');
const {once}=require('node:events');
const {NativeBridge}=require('../electron/bridge.cjs');
const {validate}=require('../electron/commands.cjs');
test('only bounded, valid connection settings reach the engine',()=>{
 const value=validate('connect',{code:'k7-m4 qx',mode:'auto',quality:'Balanced',fallback:true,executable:'/tmp/bad'});
 assert.equal(value.code,'K7M4QX');assert.equal(value.fallback,true);assert.equal(value.executable,undefined);
 for(const action of ['exec','openURL','quit'])assert.throws(()=>validate(action));
 for(const settings of [{code:'123456'}, {code:'K7M4QX',mode:'other'}, {address:'a'.repeat(256)}, {quality:'bad'}])assert.throws(()=>validate('connect',{code:'K7M4QX',mode:'auto',quality:'Balanced',...settings}));
});
test('fragmented state and command results survive IPC and helper stops on EOF',async()=>{
 const script=`process.stdout.write('{"type":"st');setTimeout(()=>process.stdout.write('ate","ready":true}\\n'),20);require('readline').createInterface({input:process.stdin}).on('line',line=>{const request=JSON.parse(line);process.stdout.write(JSON.stringify({type:'result',id:request.id,ok:true,action:request.action})+'\\n');});`;
 const bridge=new NativeBridge(process.execPath,['-e',script]);bridge.start();
 assert.equal((await once(bridge,'state'))[0].ready,true);
 assert.equal((await bridge.command('refresh')).action,'refresh');
 await bridge.close();assert.equal(bridge.child.exitCode,0);
 await assert.rejects(()=>bridge.command('refresh'),/unavailable/);
});
test('failed helper rejects commands and exposes real failure',async()=>{
 const bridge=new NativeBridge(process.execPath,['-e',"setTimeout(()=>process.exit(7),100)"]);bridge.start();
 const unavailable=once(bridge,'unavailable');
 await assert.rejects(bridge.command('connect'),/stopped \(7\)/);assert.match((await unavailable)[0],/stopped/);
});
