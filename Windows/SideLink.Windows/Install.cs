using System.Diagnostics;
using System.IO.Compression;
using System.Security.Cryptography;
namespace SideLink.Windows;
internal static class Install
{
    public static void App()
    {
        string source=Environment.ProcessPath??throw new IOException("App path unavailable");
        string folder=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),"Programs","SideLink");Directory.CreateDirectory(folder);
        string destination=Path.Combine(folder,"SideLink.exe");
        if(!string.Equals(source,destination,StringComparison.OrdinalIgnoreCase))File.Copy(source,destination,true);
        var shellType=Type.GetTypeFromProgID("WScript.Shell")??throw new IOException("Windows shortcuts unavailable");
        dynamic shell=Activator.CreateInstance(shellType)!;
        dynamic shortcut=shell.CreateShortcut(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Programs),"SideLink.lnk"));
        shortcut.TargetPath=destination;shortcut.WorkingDirectory=folder;shortcut.Description="SideLink extended display";shortcut.Save();
    }
    public static async Task Driver(Action<string> status)
    {
        const string url="https://github.com/VirtualDrivers/Virtual-Display-Driver/releases/download/25.7.23/VDD.Control.25.7.23.zip";
        const string sha="A701F2272E9FCF382849B24F913C6DD07597B3B1116525F2E90182F019609154";
        string folder=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),"SideLink","DriverSetup","25.7.23");Directory.CreateDirectory(folder);
        string zip=Path.Combine(folder,"download.zip");
        using var client=new HttpClient{Timeout=TimeSpan.FromMinutes(10)};
        status("Downloading the signed virtual-display setup…");
        using(var response=await client.GetAsync(url,HttpCompletionOption.ResponseHeadersRead)){
            response.EnsureSuccessStatusCode();await using var output=File.Create(zip);await response.Content.CopyToAsync(output);
        }
        await using(var input=File.OpenRead(zip)){if(Convert.ToHexString(await SHA256.HashDataAsync(input))!=sha){File.Delete(zip);throw new IOException("Driver download failed verification.");}}
        string extracted=Path.Combine(folder,"Setup");ZipFile.ExtractToDirectory(zip,extracted,true);
        string executable=Directory.EnumerateFiles(extracted,"VDD Control.exe",SearchOption.AllDirectories).Single();
        Process.Start(new ProcessStartInfo(executable){UseShellExecute=true,WorkingDirectory=Path.GetDirectoryName(executable)});
        status("In VDD Control, install the driver. In Windows Display Settings, choose Extend these displays, then Refresh here.");
    }
}
