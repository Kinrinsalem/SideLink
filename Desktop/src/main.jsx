import React,{useEffect,useRef,useState} from 'react';
import {createRoot} from 'react-dom/client';
import './style.css';

const initial={ready:false,status:'Starting SideLink…',detail:'Preparing your display connection.',active:false,streaming:false,nearby:[],usbDevices:[],displays:[],usbSupported:false};
const api=window.sidelink;
function Icon({name,size=20}){
 const paths={monitor:<><rect x="3" y="4" width="26" height="19" rx="3"/><path d="M12 28h8m-4-5v5"/></>,lock:<><rect x="8" y="14" width="16" height="14" rx="3"/><path d="M11 14V9a5 5 0 0110 0v5"/></>,refresh:<><path d="M26 12a11 11 0 10.6 9M26 4v8h-8"/></>,chevron:<path d="m12 7 9 9-9 9"/>,check:<path d="m7 16 6 6L26 9"/>,close:<path d="m8 8 16 16M24 8 8 24"/>,settings:<><path d="M6 9h20M6 23h20"/><circle cx="12" cy="9" r="3"/><circle cx="21" cy="23" r="3"/></>};
 return <svg width={size} height={size} viewBox="0 0 32 32" fill="none" stroke="currentColor" strokeWidth="2.4" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true">{paths[name]}</svg>;
}
function CodeInput({value,onChange,disabled}){
 const input=useRef();const [focused,setFocused]=useState(false);const [position,setPosition]=useState(0);
 const update=event=>{const next=event.target.value.replace(/[\s-]/g,'').replace(/[^a-z0-9]/gi,'').toUpperCase().slice(0,6);onChange(next);setPosition(Math.min(next.length,5));};
 return <div className={`code-entry ${disabled?'disabled':''}`} onClick={()=>input.current?.focus()}>
  <label className="sr-only" htmlFor="pairing-code">Six-character pairing code</label>
  <input ref={input} id="pairing-code" autoFocus autoComplete="off" spellCheck="false" autoCapitalize="characters" value={value} onChange={update} disabled={disabled} onFocus={()=>setFocused(true)} onBlur={()=>setFocused(false)} onSelect={event=>setPosition(Math.min(event.target.selectionStart,5))}/>
  <div className="code-cells" aria-hidden="true">{Array.from({length:6},(_,i)=><div key={i} className={`code-cell ${focused&&i===position?'focused':''}`}>{value[i]||''}</div>)}</div>
 </div>;
}
function DeviceSelect({label,items,value,onChange,empty,disabled}){
 return <div className="device-row"><span>{label}</span>{items.length?<select aria-label={label} value={items.some(d=>d.id===value)?value:items[0].id} onChange={e=>onChange(e.target.value)} disabled={disabled}>{items.map(d=><option key={d.id} value={d.id}>{d.name}</option>)}</select>:<span className="device-empty">{empty}</span>}</div>;
}
function App(){
 const [state,setState]=useState(initial),[code,setCode]=useState(''),[mode,setMode]=useState('auto'),[quality,setQuality]=useState('Balanced'),[fallback,setFallback]=useState(false),[receiver,setReceiver]=useState(''),[usb,setUsb]=useState(''),[display,setDisplay]=useState(''),[address,setAddress]=useState(''),[showAddress,setShowAddress]=useState(false),[showOptions,setShowOptions]=useState(false),[error,setError]=useState(''),[pending,setPending]=useState(false),[diagnostics,setDiagnostics]=useState(null),[copied,setCopied]=useState(false);
 const platform=api?.platform||'windows';const busy=state.active||state.stopping||pending;
 useEffect(()=>{
  if(!api){setState({...initial,status:'Open the SideLink desktop app',detail:'This interface connects to its display engine inside the installed app.'});return;}
  const remove=api.onState(setState);api.getState().then(setState);return remove;
 },[]);
 useEffect(()=>{if(!state.nearby.some(d=>d.id===receiver))setReceiver(state.nearby[0]?.id||'');},[state.nearby,receiver]);
 useEffect(()=>{if(!state.usbDevices.some(d=>d.id===usb))setUsb(state.usbDevices[0]?.id||'');},[state.usbDevices,usb]);
 useEffect(()=>{if(!state.displays.some(d=>d.id===display))setDisplay(state.displays[0]?.id||'');},[state.displays,display]);
 useEffect(()=>{if(!diagnostics)return;const close=e=>{if(e.key==='Escape')setDiagnostics(null)};window.addEventListener('keydown',close);return()=>window.removeEventListener('keydown',close)},[diagnostics]);
 async function command(action,settings){setError('');try{const result=await api.command(action,settings);if(!result.ok)throw new Error(result.error||'Please try again.');return result;}catch(e){setError(e.message);return null;}}
 async function connect(e){e.preventDefault();if(state.active){await command('disconnect');return;}
  if(!/^[ABCDEFGHJKLMNPQRSTUVWXYZ23456789]{6}$/.test(code)){setError('Enter all six characters. Codes don’t use 0, 1, I or O.');return;}
  setPending(true);await command('connect',{code,mode,quality,fallback,receiverId:receiver,usbId:usb,displayId:display,address:showAddress?address:''});setPending(false);
 }
 const status=state.streaming?'Your desktop, extended':state.status;
 return <div className={`app ${platform}`}>
  <header className="titlebar"><span className="brand">SideLink</span><button className="icon-button options-shortcut" aria-label="Display and connection options" onClick={()=>setShowOptions(v=>!v)}><Icon name="settings"/></button></header>
  <main className="workspace">
   <section className="introduction" aria-labelledby="headline">
    <div className={`hero-icon ${state.streaming?'connected':''}`}><Icon name="monitor" size={74}/>{state.streaming&&<span className="connected-mark"><Icon name="check" size={16}/></span>}</div>
    <h1 id="headline">Extend Your Display</h1>
    <p className="subtitle">Use your iPad or Android tablet as a second display for your {platform==='mac'?'Mac':'PC'}.</p>
    <div className="connection-status" role="status" aria-live="polite"><h3>{state.active&&!state.streaming&&<span className="spinner"/>}{status}</h3><p>{state.detail}</p>{state.streaming&&<span className="transport-badge">{state.transport}{state.dimensions&&state.dimensions!=='—'?` · ${state.dimensions}`:''}</span>}</div>
   </section>
   <section className="connection-card" aria-labelledby="connect-title">
    <h2 id="connect-title">{state.streaming?'Your Tablet is Connected':'Connect Your Tablet'}</h2>
    <p className="card-description">Enter the six-character pairing code shown on your tablet.</p>
    <form onSubmit={connect}>
     <CodeInput value={code} onChange={setCode} disabled={busy}/>
     <div className="segmented" role="group" aria-label="Connection type">{[['auto','Auto'],['usb','USB-C'],['wifi','Wi-Fi']].map(([value,label])=><button key={value} type="button" aria-pressed={mode===value} disabled={busy} className={mode===value?'selected':''} onClick={()=>{setMode(value);setError('')}}>{label}</button>)}</div>
     <div className="device-list">
      {mode!=='wifi'&&<DeviceSelect label="USB device" items={state.usbDevices} value={usb} onChange={setUsb} empty="No iPad connected" disabled={busy}/>}
      {mode!=='usb'&&<DeviceSelect label="Nearby tablet" items={state.nearby} value={receiver} onChange={setReceiver} empty="None found" disabled={busy}/>}
     </div>
     {mode==='usb'&&<p className="transport-hint">{state.usbMessage||'Connect a USB-C data cable and unlock your iPad.'} USB accessory mode currently supports iPad.</p>}
     {mode==='auto'&&<label className="toggle-row"><span>Use Wi-Fi if USB disconnects</span><input type="checkbox" checked={fallback} onChange={e=>setFallback(e.target.checked)} disabled={busy}/><span className="switch" aria-hidden="true"/></label>}
     {state.needsPermission&&<div className="setup-notice"><p>Allow Screen Recording to extend your desktop.</p><button type="button" className="text-button" onClick={()=>command('permission')}>Open Screen Recording Settings</button></div>}
     {platform==='windows'&&state.needsDisplaySetup&&<div className="setup-notice"><p>Set up your extended display once to get started.</p><button type="button" className="text-button" disabled={state.settingUp||busy} onClick={()=>command('setupDisplay')}>{state.settingUp?'Downloading display setup…':'Set Up Extended Display'}</button></div>}
     {error&&<p className="error" role="alert">{error}</p>}
     <button className={`connect-button ${state.active?'disconnect':''}`} disabled={!state.ready||pending||state.stopping} type="submit">{state.stopping?'Disconnecting…':state.active?'Disconnect':pending?'Connecting…':'Connect'}</button>
     {mode!=='usb'&&<button type="button" className="address-button" disabled={busy} aria-expanded={showAddress} onClick={()=>setShowAddress(v=>!v)}>{showAddress?'Use nearby tablet':'Connect using an IP address…'}</button>}
     {showAddress&&mode!=='usb'&&<label className="address-field">Tablet IP address<input value={address} onChange={e=>setAddress(e.target.value)} placeholder="192.168.1.20" autoComplete="off" disabled={busy}/></label>}
    </form>
    <div className="advanced-heading"><button className="disclosure" aria-expanded={showOptions} onClick={()=>setShowOptions(v=>!v)}><span className={showOptions?'expanded':''}><Icon name="chevron" size={14}/></span>Display & connection options</button><button className="icon-button refresh" aria-label="Refresh devices and displays" disabled={busy} onClick={()=>command('refresh')}><Icon name="refresh" size={18}/></button></div>
    {showOptions&&<div className="advanced-options">
     <div className="device-row"><label htmlFor="quality">Display quality</label><select id="quality" value={quality} onChange={e=>setQuality(e.target.value)} disabled={busy}>{['Compatibility','Balanced','Smooth'].map(q=><option key={q}>{q}</option>)}</select></div>
     <p className="quality-description">{quality==='Compatibility'?'A lighter stream for older tablets and slower connections.':quality==='Smooth'?'Smoother movement, with higher bandwidth and power use.':'A balance of clarity and responsiveness.'}</p>
     {platform==='windows'&&<DeviceSelect label="Extended display" items={state.displays} value={display} onChange={setDisplay} empty="Not set up" disabled={busy}/>}
     <button className="text-button" onClick={()=>command('displaySettings')}>Arrange your displays</button>
    </div>}
   </section>
  </main>
  <footer><span><Icon name="lock" size={17}/> {state.active?'Your connection is encrypted.':'Private, encrypted connections. No account needed.'}</span><button className="diagnostics-button" disabled={!state.ready} onClick={async()=>{const result=await command('diagnostics');if(result){setDiagnostics(result.text||'No diagnostics available.');setCopied(false)}}}>Diagnostics</button></footer>
  {diagnostics!==null&&<div className="modal-backdrop" onClick={()=>setDiagnostics(null)}><section className="modal" role="dialog" aria-modal="true" aria-labelledby="diagnostic-title" onClick={e=>e.stopPropagation()}><div className="modal-heading"><h2 id="diagnostic-title">Connection Diagnostics</h2><button className="icon-button" aria-label="Close diagnostics" onClick={()=>setDiagnostics(null)}><Icon name="close"/></button></div><p>Review this information before sharing it. Pairing codes and screen contents are not recorded.</p><textarea readOnly value={diagnostics} aria-label="Diagnostic log" autoFocus onFocus={e=>e.target.select()}/><button className="connect-button" onClick={()=>{const field=document.querySelector('.modal textarea');field.select();const success=document.execCommand('copy');setCopied(success)}}>{copied?'Copied':'Copy Diagnostics'}</button></section></div>}
 </div>;
}
createRoot(document.getElementById('root')).render(<App/>);
