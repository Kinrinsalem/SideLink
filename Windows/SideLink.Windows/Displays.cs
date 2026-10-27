using System.Runtime.InteropServices;
namespace SideLink.Windows;
public record VirtualScreen(string Device,string Label,Rectangle Bounds){public override string ToString()=>Label;}
internal static class Displays
{
    [StructLayout(LayoutKind.Sequential,CharSet=CharSet.Unicode)]struct DeviceInfo
    {
        public int Size;[MarshalAs(UnmanagedType.ByValTStr,SizeConst=32)]public string Name;
        [MarshalAs(UnmanagedType.ByValTStr,SizeConst=128)]public string Description;public int Flags;
        [MarshalAs(UnmanagedType.ByValTStr,SizeConst=128)]public string Id;
        [MarshalAs(UnmanagedType.ByValTStr,SizeConst=128)]public string Key;
    }
    [DllImport("user32.dll",CharSet=CharSet.Unicode)]static extern bool EnumDisplayDevices(string? device,uint index,ref DeviceInfo info,uint flags);
    public static List<VirtualScreen> Available()
    {
        var result=new List<VirtualScreen>();
        for(uint i=0;;i++){
            var adapter=new DeviceInfo{Size=Marshal.SizeOf<DeviceInfo>()};if(!EnumDisplayDevices(null,i,ref adapter,0))break;
            var description=adapter.Description??"";
            // Only the supported virtual adapter; never silently capture the physical desktop.
            if(!description.Contains("Virtual Display",StringComparison.OrdinalIgnoreCase)&&!description.Contains("MttVDD",StringComparison.OrdinalIgnoreCase))continue;
            var screen=Screen.AllScreens.FirstOrDefault(s=>s.DeviceName==adapter.Name);
            if(screen!=null&&!screen.Primary)result.Add(new(screen.DeviceName,$"Extended display · {screen.Bounds.Width} × {screen.Bounds.Height}",screen.Bounds));
        }
        return result;
    }
}
