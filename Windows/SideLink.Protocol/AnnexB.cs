using System.Buffers.Binary;
namespace SideLink.Protocol;

/// Converts FFmpeg's AUD-delimited H.264 byte stream to SideLink AVCC access units.
public sealed class AnnexB(Action<byte[],byte[],byte[]> output)
{
    private readonly MemoryStream nal=new();private readonly List<byte[]> accessUnit=[];
    private byte[]? sps,pps;private int zeroes,unitBytes;private bool started,hasPicture;
    public void Feed(ReadOnlySpan<byte> bytes)
    {
        foreach(byte b in bytes)
        {
            if(b==0){zeroes++;if(zeroes>Wire.Maximum)throw new IOException("Oversized NAL");continue;}
            if(b==1&&zeroes>=2){if(started)CompleteNal();started=true;zeroes=0;continue;}
            if(started){while(zeroes>0){nal.WriteByte(0);zeroes--;}nal.WriteByte(b);if(nal.Length>=Wire.Maximum)throw new IOException("Oversized NAL");}
            zeroes=0;
        }
    }
    public void Finish(){if(started)CompleteNal();Emit();}
    private void CompleteNal()
    {
        var data=nal.ToArray();nal.SetLength(0);if(data.Length==0)return;int kind=data[0]&31;
        if(kind==9){Emit();return;}
        if(kind==7)sps=data;if(kind==8)pps=data;
        if(kind==1||kind==5)hasPicture=true;
        unitBytes+=data.Length+4;if(unitBytes>=Wire.Maximum)throw new IOException("Oversized access unit");accessUnit.Add(data);
    }
    private void Emit()
    {
        if(hasPicture)
        {
            if(sps==null||pps==null||sps.Length>=4096||pps.Length>=4096)throw new IOException("Missing H.264 format");
            using var avcc=new MemoryStream();Span<byte> length=stackalloc byte[4];
            foreach(var n in accessUnit){BinaryPrimitives.WriteInt32BigEndian(length,n.Length);avcc.Write(length);avcc.Write(n);}output(sps,pps,avcc.ToArray());
        }
        accessUnit.Clear();unitBytes=0;hasPicture=false;
    }
}
