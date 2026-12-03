const actions=new Set(['refresh','connect','disconnect','permission','displaySettings','setupDisplay','diagnostics']);
function validate(action,value={}){
  if(!actions.has(action))throw new Error('Unknown action.');
  if(!value||typeof value!=='object'||Array.isArray(value))throw new Error('Invalid settings.');
  if(action!=='connect')return {};
  const settings={};
  for(const [field,limit] of Object.entries({code:32,address:255,receiverId:512,usbId:32,displayId:128,mode:8,quality:16})){
    if(value[field]!==undefined&&(typeof value[field]!=='string'||value[field].length>limit))throw new Error(`Invalid ${field}.`);
    settings[field]=value[field]??'';
  }
  settings.code=settings.code.replace(/[\s-]/g,'').toUpperCase();
  if(!/^[ABCDEFGHJKLMNPQRSTUVWXYZ23456789]{6}$/.test(settings.code))throw new Error('Enter the six-character code from your tablet.');
  if(!['auto','usb','wifi'].includes(settings.mode))throw new Error('Choose a connection type.');
  if(!['Compatibility','Balanced','Smooth'].includes(settings.quality))throw new Error('Choose a display quality.');
  settings.fallback=value.fallback===true;return settings;
}
module.exports={validate};
