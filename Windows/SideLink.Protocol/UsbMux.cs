using System.Buffers.Binary;
using System.Net;
using System.Net.Sockets;
using System.Xml;
using System.Xml.Linq;
namespace SideLink.Protocol;

public record UsbDevice(int Id,string Serial)
{
    public string Name => "iPad · " + Serial[Math.Max(0,Serial.Length-8)..];
}
/// Apple's Windows device service exposes the same usbmux plist protocol over loopback TCP.
public sealed class UsbMux(int servicePort=27015)
{
    private async Task<TcpClient> Open(CancellationToken token)
    {
        var socket=new TcpClient{NoDelay=true,ReceiveTimeout=5000,SendTimeout=5000};
        try{await socket.ConnectAsync(IPAddress.Loopback,servicePort,token);return socket;}
        catch{socket.Dispose();throw new IOException("Apple USB service is unavailable. Install/open Apple Devices on Windows, connect a data cable, unlock the iPad and accept Trust.");}
    }
    public async Task<UsbDevice[]> Devices(CancellationToken token)
    {
        using var socket=await Open(token);
        var response=await Request(socket.GetStream(),new(){["MessageType"]="ListDevices"},token);
        var list=Value(response,"DeviceList");if(list?.Name!="array")return [];
        var devices=new List<UsbDevice>();
        foreach(var entry in list.Elements("dict")){
            var properties=Value(entry,"Properties");
            if(properties==null||Value(properties,"ConnectionType")?.Value!="USB")continue;
            if(int.TryParse(Value(entry,"DeviceID")?.Value,out int id)&&Value(properties,"SerialNumber") is {} serial)
                devices.Add(new(id,serial.Value));
        }
        return devices.ToArray();
    }
    public async Task<TcpClient> Connect(UsbDevice device,CancellationToken token)
    {
        if(!(await Devices(token)).Contains(device))throw new IOException("The USB device was disconnected. Refresh and try again.");
        var socket=await Open(token);
        try{
            var response=await Request(socket.GetStream(),new(){["MessageType"]="Connect",["DeviceID"]=device.Id,["PortNumber"]=(Wire.Port>>8)|((Wire.Port&255)<<8)},token);
            if(Value(response,"Number")?.Value!="0")throw new IOException("The iPad receiver did not accept USB. Unlock it, accept Trust and keep SideLink open.");
            return socket;
        }catch{socket.Dispose();throw;}
    }
    internal static XElement? Value(XElement dict,string key)
    {
        var fields=dict.Elements().ToArray();
        for(int i=0;i+1<fields.Length;i+=2)if(fields[i].Name=="key"&&fields[i].Value==key)return fields[i+1];
        return null;
    }
    private static async Task<XElement> Request(NetworkStream stream,Dictionary<string,object> values,CancellationToken token)
    {
        values["ClientVersionString"]="SideLink/0.3";values["ProgName"]="SideLink";values["kLibUSBMuxVersion"]=3;
        var dict=new XElement("dict");foreach(var item in values){dict.Add(new XElement("key",item.Key));dict.Add(new XElement(item.Value is int?"integer":"string",item.Value));}
        var doc=new XDocument(new XDeclaration("1.0","UTF-8",null),new XElement("plist",new XAttribute("version","1.0"),dict));
        byte[] body=System.Text.Encoding.UTF8.GetBytes(doc.ToString());byte[] header=new byte[16];
        BinaryPrimitives.WriteInt32LittleEndian(header,body.Length+16);BinaryPrimitives.WriteInt32LittleEndian(header.AsSpan(4),1);BinaryPrimitives.WriteInt32LittleEndian(header.AsSpan(8),8);BinaryPrimitives.WriteInt32LittleEndian(header.AsSpan(12),1);
        await stream.WriteAsync(header,token);await stream.WriteAsync(body,token);await stream.ReadExactlyAsync(header,token);
        int length=BinaryPrimitives.ReadInt32LittleEndian(header);
        if(length<16||length>1048576||BinaryPrimitives.ReadInt32LittleEndian(header.AsSpan(4))!=1||BinaryPrimitives.ReadInt32LittleEndian(header.AsSpan(8))!=8||BinaryPrimitives.ReadInt32LittleEndian(header.AsSpan(12))!=1)throw new IOException("Invalid Apple USB service response.");
        body=new byte[length-16];await stream.ReadExactlyAsync(body,token);
        using var input=new MemoryStream(body);using var reader=XmlReader.Create(input,new XmlReaderSettings{DtdProcessing=DtdProcessing.Ignore,XmlResolver=null,MaxCharactersInDocument=1048576});
        return XDocument.Load(reader).Root?.Element("dict")??throw new IOException("Invalid USB service message.");
    }
}
