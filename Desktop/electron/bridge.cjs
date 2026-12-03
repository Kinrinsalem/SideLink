const {EventEmitter}=require('node:events');
const {spawn}=require('node:child_process');
class NativeBridge extends EventEmitter {
  constructor(executable,args=[]){super();this.executable=executable;this.args=args;this.pending=new Map();this.sequence=0;this.buffer='';this.closed=false;}
  start(){
    this.child=spawn(this.executable,this.args,{stdio:['pipe','pipe','pipe'],windowsHide:true});
    this.child.stdin.on('error',error=>this.fail(error.message));
    this.child.stdout.setEncoding('utf8');this.child.stdout.on('data',chunk=>this.consume(chunk));
    this.child.stderr.on('data',()=>{}); // Native diagnostics stay in the native log; never log commands or codes.
    this.child.on('error',error=>this.fail(error.message));
    this.child.on('exit',(code)=>this.fail(`The display engine stopped${code===null?'':` (${code})`}. Reopen SideLink to reconnect.`));
  }
  consume(chunk){
    this.buffer+=chunk;if(this.buffer.length>1048576){this.fail('Invalid display-engine response.');this.child?.kill();return;}
    let end;while((end=this.buffer.indexOf('\n'))>=0){const line=this.buffer.slice(0,end);this.buffer=this.buffer.slice(end+1);let packet;try{packet=JSON.parse(line);}catch{continue;}
      if(packet.type==='state')this.emit('state',packet);
      else if(packet.type==='result'){const request=this.pending.get(packet.id);if(request){clearTimeout(request.timer);this.pending.delete(packet.id);request.resolve(packet);}}
    }
  }
  command(action,settings={}){
    if(this.closed||!this.child?.stdin.writable)return Promise.reject(new Error('The display engine is unavailable. Reopen SideLink.'));
    const id=++this.sequence;
    return new Promise((resolve,reject)=>{
      const timer=setTimeout(()=>{this.pending.delete(id);reject(new Error('The display engine did not answer. Try Refresh or reopen SideLink.'));},15000);
      this.pending.set(id,{resolve,reject,timer});
      this.child.stdin.write(JSON.stringify({id,action,settings})+'\n',error=>{if(error){clearTimeout(timer);this.pending.delete(id);reject(error);}});
    });
  }
  fail(message){if(this.closed)return;this.closed=true;for(const entry of this.pending.values()){clearTimeout(entry.timer);entry.reject(new Error(message));}this.pending.clear();this.emit('unavailable',message);}
  close(){
    this.closed=true;for(const entry of this.pending.values()){clearTimeout(entry.timer);entry.reject(new Error('SideLink is closing.'));}this.pending.clear();
    const child=this.child;
    if(!child||child.exitCode!==null||child.signalCode!==null)return Promise.resolve();
    return new Promise(resolve=>{
      let finished=false;const finish=()=>{if(finished)return;finished=true;clearTimeout(timer);resolve();};
      const timer=setTimeout(()=>{child.kill();finish();},3000);
      child.once('exit',finish);child.once('error',finish);child.stdin.end();
    });
  }
}
module.exports={NativeBridge};
