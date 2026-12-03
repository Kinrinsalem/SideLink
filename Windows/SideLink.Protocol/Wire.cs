using System.Buffers.Binary;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using Org.BouncyCastle.Tls;
using Org.BouncyCastle.Tls.Crypto.Impl.BC;
using Org.BouncyCastle.Security;
using System.Net.Sockets;
namespace SideLink.Protocol;

public static class Wire
{
    public const int Port=9847, Maximum=4*1024*1024;
    public const string Alphabet="ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
    public static string Normalize(string input)
    {
        var code=new string(input.Where(c=>!char.IsWhiteSpace(c)&&c!='-').ToArray()).ToUpperInvariant();
        if(code.Length!=6||code.Any(c=>!Alphabet.Contains(c)))throw new IOException("Enter the six-character code from your tablet.");return code;
    }
    public static byte[] Key(string code)=>Rfc2898DeriveBytes.Pbkdf2(Encoding.UTF8.GetBytes(Normalize(code)),Encoding.UTF8.GetBytes("SideLink-pairing-v2"),200000,HashAlgorithmName.SHA256,32);
    public static Packet Read(Stream stream)
    {
        Span<byte> header=stackalloc byte[5];stream.ReadExactly(header);int length=BinaryPrimitives.ReadInt32BigEndian(header);byte kind=header[4];
        if(length<1||length>Maximum||kind<1||kind>7||(kind!=3&&length-1>32768)||(kind>=4&&length!=1))throw new IOException("Invalid SideLink packet.");
        byte[] payload=new byte[length-1];stream.ReadExactly(payload);return new(kind,payload);
    }
    public static void Write(Stream stream,byte kind,byte[] payload)
    {
        if(kind<1||kind>7||payload.Length>=Maximum||(kind!=3&&payload.Length>32768))throw new IOException("Invalid outgoing packet.");
        lock(stream){Span<byte> header=stackalloc byte[5];BinaryPrimitives.WriteInt32BigEndian(header,payload.Length+1);header[4]=kind;stream.Write(header);stream.Write(payload);stream.Flush();}
    }
    public static byte[] Json(object value)=>JsonSerializer.SerializeToUtf8Bytes(value);
    public static Hello ParseHello(byte[] data)
    {
        using var json=JsonDocument.Parse(data);var f=json.RootElement;
        var hello=new Hello(f.GetProperty("name").GetString()??"Tablet",f.GetProperty("width").GetInt32(),f.GetProperty("height").GetInt32());
        if(f.GetProperty("version").GetInt32()!=2||hello.Name.Length>128||hello.Width<320||hello.Width>8192||hello.Height<320||hello.Height>8192)throw new IOException("Incompatible receiver. Update both apps.");return hello;
    }
}
public record Packet(byte Kind,byte[] Payload);
public record Hello(string Name,int Width,int Height);
public sealed class PairingClient(byte[] key):PskTlsClient(new BcTlsCrypto(new SecureRandom()),Encoding.UTF8.GetBytes("SideLink-v2"),key)
{
    protected override ProtocolVersion[] GetSupportedVersions()=>[ProtocolVersion.TLSv12];
    protected override int[] GetSupportedCipherSuites()=>[CipherSuite.TLS_ECDHE_PSK_WITH_CHACHA20_POLY1305_SHA256];
}
public sealed class Link:IDisposable
{
    private TcpClient socket=new();private TlsClientProtocol? tls;
    public Stream Stream=>tls?.Stream??throw new InvalidOperationException();
    public void Connect(string host,string code,CancellationToken token,int port=Wire.Port)
    {
        socket.NoDelay=true;socket.ReceiveTimeout=10000;socket.SendTimeout=10000;
        using var cancel=token.Register(()=>socket.Dispose());socket.ConnectAsync(host,port,token).AsTask().GetAwaiter().GetResult();
        tls=new TlsClientProtocol(socket.GetStream());tls.Connect(new PairingClient(Wire.Key(code)));socket.ReceiveTimeout=15000;
    }
    public void ConnectUsb(TcpClient connected,string code,CancellationToken token)
    {
        socket.Dispose();socket=connected;socket.ReceiveTimeout=10000;socket.SendTimeout=10000;
        using var cancel=token.Register(()=>socket.Dispose());
        tls=new TlsClientProtocol(socket.GetStream());tls.Connect(new PairingClient(Wire.Key(code)));socket.ReceiveTimeout=15000;
    }
    public void Send(byte kind,byte[]? payload=null)=>Wire.Write(Stream,kind,payload??[]);
    public Packet Read()=>Wire.Read(Stream);
    public void Dispose(){socket.Dispose();}
}
