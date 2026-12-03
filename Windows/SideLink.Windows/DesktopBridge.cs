using SideLink.Protocol;
using System.Text.Json;
using System.Diagnostics;
using Microsoft.Win32;
namespace SideLink.Windows;

internal sealed class DesktopBridge:ApplicationContext
{
    private readonly Control dispatcher=new();private readonly Discovery discovery=new();private readonly object outputGate=new();
    private readonly StreamWriter output=new(Console.OpenStandardOutput()){AutoFlush=true};
    private HostSession? session;private ReceiverEndpoint[] nearby=[];private UsbDevice[] usb=[];private List<VirtualScreen> displays=[];
    private string status="Waiting for your tablet",detail="Open SideLink on your tablet and keep it in the foreground.",usbMessage="Connect a USB-C data cable, unlock the iPad and accept Trust.",transport="—";
    private bool streaming,refreshing,settingUp,closing,cancelled;private readonly System.Windows.Forms.Timer poll=new(){Interval=5000};
    private DesktopBridge()
    {
        _=dispatcher.Handle;
        discovery.Changed+=items=>OnUI(()=>{nearby=items;State();});
        SystemEvents.DisplaySettingsChanging+=DisplayChanging;
        _=Task.Run(async()=>{try{await discovery.Run();}catch(Exception ex){Diagnostics.Error("discovery",ex);}});
        poll.Tick+=async(_,_)=>await Refresh();poll.Start();State();_=Refresh();
        _=Task.Run(async()=>{
            using var input=new StreamReader(Console.OpenStandardInput());
            while(await input.ReadLineAsync() is {} line){if(line.Length>16384)continue;try{using var document=JsonDocument.Parse(line);var command=document.RootElement.Clone();OnUI(()=>_=Command(command));}catch(JsonException){}}
            OnUI(()=>ExitThread());
        });
    }
    public static void Run(){using var bridge=new DesktopBridge();Application.Run(bridge);}
    private void DisplayChanging(object? sender,EventArgs e)=>OnUI(()=>{cancelled=true;session?.Dispose();status="Display layout changed";detail="Refresh the display list and reconnect.";State();});
    private void OnUI(Action action){if(closing)return;try{dispatcher.BeginInvoke(action);}catch(InvalidOperationException){}}
    private void Emit(object item){lock(outputGate){try{output.WriteLine(JsonSerializer.Serialize(item));}catch(IOException){}}}
    private void State()=>Emit(new{type="state",platform="windows",ready=true,active=session!=null,streaming,stopping=false,status,detail,transport,dimensions="",needsPermission=false,usbSupported=true,usbMessage,usbDevices=usb.Select(d=>new{id=d.Id.ToString(),name=d.Name}),nearby=nearby.Select(d=>new{id=d.Address,name=d.Name}),displays=displays.Select(d=>new{id=d.Device,name=d.Label}),needsDisplaySetup=displays.Count==0,settingUp});
    private async Task Refresh()
    {
        if(refreshing||closing)return;refreshing=true;
        try{
            displays=Displays.Available();
            using var timeout=new CancellationTokenSource(4000);
            try{usb=await new UsbMux().Devices(timeout.Token);usbMessage=usb.Length>0?"Keep SideLink open on your iPad.":"No USB iPad found. Unlock it and accept Trust in Apple Devices.";}
            catch(Exception ex){usb=[];usbMessage=ex.Message;}
            State();
        }finally{refreshing=false;}
    }
    private static string Text(JsonElement value,string key,string fallback="")=>value.ValueKind==JsonValueKind.Object&&value.TryGetProperty(key,out var item)&&item.ValueKind==JsonValueKind.String?item.GetString()??fallback:fallback;
    private static bool Flag(JsonElement value,string key)=>value.ValueKind==JsonValueKind.Object&&value.TryGetProperty(key,out var item)&&item.ValueKind==JsonValueKind.True;
    private async Task Command(JsonElement command)
    {
        int id=command.TryGetProperty("id",out var number)?number.GetInt32():0;
        string action=Text(command,"action");command.TryGetProperty("settings",out var settings);
        try{
            switch(action){
                case "refresh":await Refresh();break;
                case "connect":
                    if(session!=null)throw new IOException("Disconnect before starting another session.");
                    var code=Wire.Normalize(Text(settings,"code"));displays=Displays.Available();
                    var display=displays.FirstOrDefault(d=>d.Device==Text(settings,"displayId"))??displays.FirstOrDefault();
                    if(display==null)throw new IOException("Set up an extended display, then click Refresh.");
                    string mode=Text(settings,"mode","auto"),quality=Text(settings,"quality","Balanced");
                    var selected=usb.FirstOrDefault(d=>d.Id.ToString()==Text(settings,"usbId"))??usb.FirstOrDefault();
                    if(mode=="wifi")selected=null;
                    if(mode=="usb"&&selected==null)throw new IOException(usbMessage);
                    string address=Text(settings,"address").Trim();if(address.Length==0)address=Text(settings,"receiverId");
                    if(selected==null&&string.IsNullOrWhiteSpace(address))throw new IOException("Choose a nearby tablet or enter its IP address.");
                    cancelled=false;_=Connect(address,code,display,quality,selected,mode=="auto"&&Flag(settings,"fallback"));break;
                case "disconnect":cancelled=true;session?.Dispose();break;
                case "displaySettings":Process.Start(new ProcessStartInfo("ms-settings:display"){UseShellExecute=true});break;
                case "setupDisplay":
                    if(settingUp)break;settingUp=true;State();
                    _=Setup();break;
                case "diagnostics":Emit(new{type="result",id,ok=true,text=Diagnostics.Read()});return;
                case "quit":ExitThread();return;
                default:throw new IOException("Unsupported action.");
            }
            State();Emit(new{type="result",id,ok=true});
        }catch(Exception ex){Diagnostics.Error("desktop command",ex);status="Unable to connect";detail=ex.Message;State();Emit(new{type="result",id,ok=false,error=ex.Message});}
    }
    private async Task Setup()
    {
        try{await Install.Driver(message=>OnUI(()=>{detail=message;State();}));}
        catch(Exception ex){Diagnostics.Error("driver",ex);status="Display setup needs attention";detail=ex.Message;}
        finally{settingUp=false;await Refresh();State();}
    }
    private async Task Connect(string address,string code,VirtualScreen display,string quality,UsbDevice? device,bool fallback)
    {
        var active=new HostSession();session=active;streaming=false;transport=device==null?"Wi-Fi":"USB-C";bool retry=false;
        active.Status+=(title,message)=>OnUI(()=>{if(session!=active)return;status=title;detail=message;streaming=title=="Your desktop, extended";State();});State();
        try{await active.Run(address,code,display,quality,device);status="Disconnected";detail="Ready to connect again.";}
        catch(Exception ex){Diagnostics.Error("session",ex);status=cancelled?"Disconnected":"Connection ended";detail=cancelled?"Ready to connect again.":ex.Message;retry=device!=null&&fallback&&!string.IsNullOrWhiteSpace(address)&&!closing&&!cancelled;}
        finally{active.Dispose();session=null;streaming=false;transport="—";State();}
        if(retry)await Connect(address,code,display,quality,null,false);
    }
    protected override void ExitThreadCore(){closing=true;poll.Stop();poll.Dispose();session?.Dispose();discovery.Dispose();SystemEvents.DisplaySettingsChanging-=DisplayChanging;dispatcher.Dispose();base.ExitThreadCore();}
}
