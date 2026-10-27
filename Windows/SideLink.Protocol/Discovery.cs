using System.Buffers.Binary;
using System.Net;
using System.Net.Sockets;
using System.Text;
namespace SideLink.Protocol;

public record ReceiverEndpoint(string Name,string Address){public override string ToString()=>Name;}
// DNS-SD browse with the QU bit: replies return to this ephemeral socket.
public sealed class Discovery:IDisposable
{
    private readonly UdpClient socket=new(AddressFamily.InterNetwork);
    private readonly CancellationTokenSource stop=new();
    private readonly Dictionary<string,(string Host,int Port,long Expires)> services=new(StringComparer.OrdinalIgnoreCase);
    private readonly Dictionary<string,(string IP,long Expires)> addresses=new(StringComparer.OrdinalIgnoreCase);
    public event Action<ReceiverEndpoint[]>? Changed;
    public async Task Run()
    {
        using var registration=stop.Token.Register(()=>socket.Dispose());
        var query=new List<byte>(new byte[12]);query[5]=1;
        foreach(var label in "_sidelink._tcp.local".Split('.')){query.Add((byte)label.Length);query.AddRange(Encoding.ASCII.GetBytes(label));}
        query.AddRange([0,0,12,128,1]);
        var sending=Task.Run(async()=>{while(!stop.IsCancellationRequested){await socket.SendAsync(query.ToArray(),new IPEndPoint(IPAddress.Parse("224.0.0.251"),5353),stop.Token);await Task.Delay(4000,stop.Token);}});
        try{while(!stop.IsCancellationRequested){var reply=await socket.ReceiveAsync(stop.Token);try{Parse(reply.Buffer);}catch(InvalidDataException){}catch(ArgumentOutOfRangeException){}}}
        catch(Exception) when(stop.IsCancellationRequested){}
        finally{stop.Cancel();try{await sending;}catch(Exception) when(stop.IsCancellationRequested){}}
    }
    private void Parse(byte[] bytes)
    {
        if(bytes.Length<12)return;int p=12;int questions=U16(bytes,4),records=U16(bytes,6)+U16(bytes,8)+U16(bytes,10);
        if(questions+records>512)throw new InvalidDataException();
        for(int i=0;i<questions;i++){Name(bytes,ref p);p+=4;}
        long now=Environment.TickCount64;
        for(int i=0;i<records;i++){
            string name=Name(bytes,ref p);int type=U16(bytes,p);p+=4;
            if(p+6>bytes.Length)throw new InvalidDataException();uint ttl=BinaryPrimitives.ReadUInt32BigEndian(bytes.AsSpan(p,4));p+=4;
            int len=U16(bytes,p);p+=2;int end=p+len;if(end>bytes.Length)throw new InvalidDataException();long expiry=now+Math.Min(ttl,120)*1000L;
            if(type==33&&len>=7&&name.EndsWith("._sidelink._tcp.local",StringComparison.OrdinalIgnoreCase)){
                int port=U16(bytes,p+4),position=p+6;string target=Name(bytes,ref position);if(position>end)throw new InvalidDataException();services[name]=(target,port,expiry);
            }else if(type==1&&len==4)addresses[name]=(new IPAddress(bytes.AsSpan(p,4)).ToString(),expiry);
            p=end;
        }
        foreach(var key in services.Where(v=>v.Value.Expires<=now).Select(v=>v.Key).ToArray())services.Remove(key);
        foreach(var key in addresses.Where(v=>v.Value.Expires<=now).Select(v=>v.Key).ToArray())addresses.Remove(key);
        if(services.Count>256||addresses.Count>256){services.Clear();addresses.Clear();}
        Changed?.Invoke(services.Where(v=>v.Value.Port==Wire.Port&&addresses.ContainsKey(v.Value.Host)).Select(v=>new ReceiverEndpoint(v.Key[..^"._sidelink._tcp.local".Length],addresses[v.Value.Host].IP)).ToArray());
    }
    private static int U16(byte[] b,int p){if(p<0||p+2>b.Length)throw new InvalidDataException();return BinaryPrimitives.ReadUInt16BigEndian(b.AsSpan(p,2));}
    private static string Name(byte[] b,ref int cursor)
    {
        int p=cursor,back=-1;var labels=new List<string>();int length=0;
        for(int steps=0;steps<128;steps++){
            if(p>=b.Length)throw new InvalidDataException();int n=b[p++];
            if(n==0){cursor=back>=0?back:p;return string.Join('.',labels);}
            if((n&192)==192){if(p>=b.Length)throw new InvalidDataException();if(back<0)back=p+1;p=((n&63)<<8)|b[p];continue;}
            if(n>63||p+n>b.Length||(length+=n+1)>255)throw new InvalidDataException();labels.Add(Encoding.UTF8.GetString(b,p,n));p+=n;
        }
        throw new InvalidDataException();
    }
    public void Dispose(){stop.Cancel();socket.Dispose();}
}
