using SideLink.Protocol;
using System.Text;
void Check(bool value){if(!value)throw new Exception("Assertion failed");}
if(args.Length==0){
    await UsbMuxTests.Run();
    Check(Wire.Normalize(" k7-m4 qx ")=="K7M4QX");Console.WriteLine("KDF="+Convert.ToHexString(Wire.Key("K7M4QX")).ToLowerInvariant());
    using var memory=new MemoryStream();Wire.Write(memory,3,[1,2,3]);memory.Position=0;Check(Wire.Read(memory).Payload.SequenceEqual(new byte[]{1,2,3}));
    foreach(byte[] bad in new byte[][]{[0,0,0,0,3],[0,64,0,1,3],[0,0,0,1,99],[0,0,0,2,4,1]}){try{Wire.Read(new MemoryStream(bad));throw new Exception("Accepted invalid packet");}catch(IOException){}}
    int count=0;var parser=new AnnexB((s,p,f)=>{Check(s.SequenceEqual(new byte[]{103,42}));Check(p.SequenceEqual(new byte[]{104,43}));Check(f.Length>0);count++;});
    byte[] annex=[0,0,0,1,9,240,0,0,1,103,42,0,0,1,104,43,0,0,1,101,44,0,0,0,1,9,240,0,0,1,65,45];foreach(var b in annex)parser.Feed(new byte[]{b});parser.Finish();Check(count==2);
    Console.WriteLine("PASS C# framing, bounds, fragmented Annex B, code normalization");return;
}
using var link=new Link();using var timeout=new CancellationTokenSource(10000);
bool authenticated=false;
try{
    if(args[0]=="usbclient"){
        var tunnel=new System.Net.Sockets.TcpClient();await tunnel.ConnectAsync("127.0.0.1",int.Parse(args[1]),timeout.Token);link.ConnectUsb(tunnel,"K7M4QX",timeout.Token);
    }else link.Connect("127.0.0.1",args[0]=="reject"?"AAAAAA":"K7M4QX",timeout.Token,args.Length>1?int.Parse(args[1]):Wire.Port);
    authenticated=true;
    if(args[0]=="reject")throw new Exception("Wrong code authenticated");
    var hello=link.Read();Check(hello.Kind==1);Wire.ParseHello(hello.Payload);
    byte[] payload=Enumerable.Range(0,100000).Select(i=>(byte)i).ToArray();link.Send(3,payload);
    Packet reply;do{reply=link.Read();if(reply.Kind==5)link.Send(6);}while(reply.Kind is 5 or 6);
    Check(reply.Kind==3&&reply.Payload.SequenceEqual(payload));link.Send(7);Console.WriteLine("PASS C# ECDHE-PSK, receiver hello, 100 KB frame exchange");
}catch(Exception) when(args[0]=="reject"&&!authenticated&&!timeout.IsCancellationRequested){Console.WriteLine("PASS C# wrong code rejected");}
