using SideLink.Protocol;
using System.Diagnostics;
using System.Reflection;
namespace SideLink.Windows;
internal sealed class HostSession:IDisposable
{
    private readonly CancellationTokenSource stop=new();private readonly Link link=new();private readonly SemaphoreSlim frames=new(2,2);private Process? encoder;
    private long lastPacket=Environment.TickCount64;private int inFlight;private long firstFrameDeadline;private VirtualScreen? chosenDisplay;private string? interruption;private bool disposed;
    public event Action<string,string>? Status;
    public async Task Run(string address,string code,VirtualScreen display,string quality,UsbDevice? usb=null)
    {
        chosenDisplay=display;Diagnostics.Write("connect",$"Quality {quality}; virtual display {display.Bounds}.");
        try{
            Status?.Invoke("Pairing…","Checking the six-character code.");
            using(var timeout=CancellationTokenSource.CreateLinkedTokenSource(stop.Token)){
                timeout.CancelAfter(12000);
                if(usb==null)await Task.Run(()=>link.Connect(address,code,timeout.Token));
                else{var socket=await new UsbMux().Connect(usb,timeout.Token);await Task.Run(()=>link.ConnectUsb(socket,code,timeout.Token));}
            }
            Diagnostics.Write("pairing","Encrypted handshake completed.");
            Packet first;
            using(var helloDeadline=new CancellationTokenSource(10000)){
                using var cancel=helloDeadline.Token.Register(link.Dispose);
                first=await Task.Run(link.Read);
            }
            if(first.Kind!=1)throw new IOException("Receiver did not send its display settings.");var hello=Wire.ParseHello(first.Payload);
            int edge=quality=="Compatibility"?1280:1920,fps=quality=="Smooth"?60:30,bitrate=quality=="Compatibility"?3000000:quality=="Smooth"?12000000:8000000;
            double scale=Math.Min(1,(double)edge/Math.Max(hello.Width,hello.Height));int width=Math.Max(320,(int)(hello.Width*scale)/2*2),height=Math.Max(320,(int)(hello.Height*scale)/2*2);
            Diagnostics.Write("stream",$"Receiver geometry {hello.Width}x{hello.Height}; encoding {width}x{height} at {fps} fps.");
            Status?.Invoke("Preparing Display…","Starting the extended display stream.");
            firstFrameDeadline=Environment.TickCount64+20000;
            var receiving=Task.Run(()=>Receive(stop.Token));var heartbeat=Task.Run(()=>Heartbeat(stop.Token));
            try{
                await Task.Run(()=>Encode(display.Bounds,width,height,fps,bitrate,stop.Token));
            }finally{
                stop.Cancel();link.Dispose();try{await Task.WhenAll(receiving,heartbeat);}catch(Exception) when(stop.IsCancellationRequested){}
            }
            if(interruption!=null)throw new IOException(interruption);
        }catch(Exception) when(interruption!=null){throw new IOException(interruption);}
        finally{Dispose();}
    }
    private void Receive(CancellationToken token)
    {
        try{while(!token.IsCancellationRequested){var packet=link.Read();Interlocked.Exchange(ref lastPacket,Environment.TickCount64);
            switch(packet.Kind){case 4:if(Interlocked.Decrement(ref inFlight)<0)throw new IOException("Unexpected acknowledgement");frames.Release();break;case 5:link.Send(6);break;case 6:break;case 7:throw new IOException("The tablet disconnected.");default:throw new IOException("Unexpected receiver message");}}}
        catch(Exception ex) when(!token.IsCancellationRequested){interruption=ex.Message;throw;}
        finally{stop.Cancel();link.Dispose();try{encoder?.Kill(true);}catch{}}
    }
    private async Task Heartbeat(CancellationToken token)
    {
        try {
            while(!token.IsCancellationRequested){
                await Task.Delay(1000,token);
                if(chosenDisplay!=null&&!Displays.Available().Any(d=>d.Device==chosenDisplay.Device&&d.Bounds==chosenDisplay.Bounds))throw new IOException("The extended display changed. Refresh the display list and reconnect.");
                if(Interlocked.Read(ref firstFrameDeadline)>0&&Environment.TickCount64>Interlocked.Read(ref firstFrameDeadline))throw new IOException("Video capture did not start. Check the virtual-display driver and try Compatibility quality.");
                if(Environment.TickCount64-Interlocked.Read(ref lastPacket)>15000)throw new IOException("The tablet stopped responding.");
                link.Send(5);
            }
        } catch(Exception ex) when(!token.IsCancellationRequested){interruption=ex.Message;stop.Cancel();link.Dispose();try{encoder?.Kill(true);}catch{}}

    }
    private static string EncoderPath()
    {
        string folder=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),"SideLink","Tools","ffmpeg-8.1");Directory.CreateDirectory(folder);string path=Path.Combine(folder,"ffmpeg.exe");
        using var source=Assembly.GetExecutingAssembly().GetManifestResourceStream("SideLink.ffmpeg.exe")??throw new IOException("Encoder missing from this build.");
        // Refresh atomically from this build's embedded binary; never execute a PATH-resolved encoder.
        var tmp=path+"."+Guid.NewGuid().ToString("N")+".tmp";using(var dest=File.Create(tmp))source.CopyTo(dest);File.Move(tmp,path,true);return path;
    }
    private void Encode(Rectangle bounds,int width,int height,int fps,int bitrate,CancellationToken token)
    {
        var info=new ProcessStartInfo(EncoderPath()){UseShellExecute=false,CreateNoWindow=true,RedirectStandardOutput=true,RedirectStandardError=true};
        string[] args=["-hide_banner","-loglevel","error","-f","gdigrab","-framerate",$"{fps}","-offset_x",$"{bounds.X}","-offset_y",$"{bounds.Y}","-video_size",$"{bounds.Width}x{bounds.Height}","-draw_mouse","1","-i","desktop","-an","-vf",$"scale={width}:{height}:force_original_aspect_ratio=decrease,pad={width}:{height}:(ow-iw)/2:(oh-ih)/2","-c:v","h264_mf","-profile:v","66","-pix_fmt","nv12","-b:v",$"{bitrate}","-g",$"{fps}","-bf","0","-scenario","display_remoting","-bsf:v","h264_metadata=aud=insert","-f","h264","pipe:1"];
        foreach(var arg in args)info.ArgumentList.Add(arg);encoder=Process.Start(info)??throw new IOException("Could not start video encoder");var errors=encoder.StandardError.ReadToEndAsync();
        using var registration=token.Register(()=>{try{encoder.Kill(true);}catch{}});
        byte[]? oldSps=null,oldPps=null;bool announced=false;
        var parser=new AnnexB((sps,pps,frame)=>{
            if(!frames.Wait(10000,token))throw new IOException("The tablet is not presenting frames.");
            if(oldSps==null||!sps.SequenceEqual(oldSps)||!pps.SequenceEqual(oldPps!)){link.Send(2,Wire.Json(new{width,height,sps,pps}));oldSps=sps;oldPps=pps;}
            Interlocked.Increment(ref inFlight);link.Send(3,frame);
            if(!announced){Diagnostics.Write("video","First encoded frame sent.");announced=true;Interlocked.Exchange(ref firstFrameDeadline,0);Status?.Invoke("Your desktop, extended","Move a window onto the virtual display in Windows Display Settings.");}
        });
        byte[] buffer=new byte[65536];int count;while((count=encoder.StandardOutput.BaseStream.Read(buffer))>0){token.ThrowIfCancellationRequested();parser.Feed(buffer.AsSpan(0,count));}parser.Finish();encoder.WaitForExit();
        if(!token.IsCancellationRequested)throw new IOException("Video encoder stopped. "+errors.GetAwaiter().GetResult());
    }
    public void Dispose(){if(disposed)return;disposed=true;stop.Cancel();link.Dispose();try{encoder?.Kill(true);}catch{}encoder?.Dispose();}
}
