using System.Buffers.Binary;
using System.Net;
using System.Net.Sockets;
using System.Text;
using System.Xml.Linq;
using SideLink.Protocol;
static class UsbMuxTests
{
    static void Check(bool value){if(!value)throw new Exception("USB assertion failed");}
    static async Task<string> Request(NetworkStream stream,CancellationToken token)
    {
        byte[] head=new byte[16];await stream.ReadExactlyAsync(head,token);int size=BinaryPrimitives.ReadInt32LittleEndian(head);
        Check(size>16&&size<16384);Check(BinaryPrimitives.ReadInt32LittleEndian(head.AsSpan(4))==1);Check(BinaryPrimitives.ReadInt32LittleEndian(head.AsSpan(8))==8);
        byte[] body=new byte[size-16];await stream.ReadExactlyAsync(body,token);return Encoding.UTF8.GetString(body);
    }
    static async Task Reply(NetworkStream stream,string xml,CancellationToken token,bool malformed=false)
    {
        byte[] body=Encoding.UTF8.GetBytes("<?xml version=\"1.0\"?><!DOCTYPE plist PUBLIC \"-//Apple//DTD PLIST 1.0//EN\" \"http://www.apple.com/DTDs/PropertyList-1.0.dtd\"><plist version=\"1.0\">"+xml+"</plist>");
        byte[] header=new byte[16];BinaryPrimitives.WriteInt32LittleEndian(header,malformed?1048577:body.Length+16);BinaryPrimitives.WriteInt32LittleEndian(header.AsSpan(4),1);BinaryPrimitives.WriteInt32LittleEndian(header.AsSpan(8),8);BinaryPrimitives.WriteInt32LittleEndian(header.AsSpan(12),1);
        foreach(byte b in header)await stream.WriteAsync(new byte[]{b},token);
        if(!malformed)for(int i=0;i<body.Length;i+=7)await stream.WriteAsync(body.AsMemory(i,Math.Min(7,body.Length-i)),token);
    }
    const string List="<dict><key>DeviceList</key><array><dict><key>DeviceID</key><integer>7</integer><key>Properties</key><dict><key>ConnectionType</key><string>USB</string><key>SerialNumber</key><string>test-ipad</string></dict></dict><dict><key>DeviceID</key><integer>8</integer><key>Properties</key><dict><key>ConnectionType</key><string>Network</string><key>SerialNumber</key><string>wireless</string></dict></dict></array></dict>";
    public static async Task Run()
    {
        using var deadline=new CancellationTokenSource(10000);var token=deadline.Token;
        using var listener=new TcpListener(IPAddress.Loopback,0);listener.Start();int port=((IPEndPoint)listener.LocalEndpoint).Port;
        var server=Task.Run(async()=>{
            for(int i=0;i<5;i++){
                using var socket=await listener.AcceptTcpClientAsync(token);var stream=socket.GetStream();string request=await Request(stream,token);
                if(i==2){
                    var dict=XDocument.Parse(request).Root!.Element("dict")!;var items=dict.Elements().ToArray();
                    string Value(string key)=>items[Array.FindIndex(items,e=>e.Name=="key"&&e.Value==key)+1].Value;
                    Check(Value("MessageType")=="Connect");Check(Value("DeviceID")=="7");Check(int.Parse(Value("PortNumber"))==((Wire.Port>>8)|((Wire.Port&255)<<8)));
                    await Reply(stream,"<dict><key>Number</key><integer>0</integer></dict>",token);
                    byte[] ping=new byte[4];await stream.ReadExactlyAsync(ping,token);Check(ping.SequenceEqual(new byte[]{1,2,3,4}));await stream.WriteAsync(ping,token);
                }else{Check(request.Contains("ListDevices"));await Reply(stream,i==3?"<dict><key>DeviceList</key><array/></dict>":List,token,i==4);}
            }
        },token);
        var mux=new UsbMux(port);var devices=await mux.Devices(token);Check(devices.Length==1&&devices[0].Id==7);
        using(var connection=await mux.Connect(devices[0],token)){
            var stream=connection.GetStream();await stream.WriteAsync(new byte[]{1,2,3,4},token);byte[] pong=new byte[4];await stream.ReadExactlyAsync(pong,token);Check(pong.SequenceEqual(new byte[]{1,2,3,4}));
        }
        try{await mux.Connect(devices[0],token);throw new Exception("Accepted disconnected device");}catch(IOException e){Check(e.Message.Contains("disconnected"));}
        try{await mux.Devices(token);throw new Exception("Accepted oversized response");}catch(IOException e){Check(e.Message.Contains("Invalid"));}
        await server;
        Console.WriteLine("PASS USB device filtering, fragmented plist, network-byte-order port, tunnel, disconnect and size bounds");
    }
}
