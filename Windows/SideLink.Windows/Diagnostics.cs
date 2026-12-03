using System.Runtime.InteropServices;
using System.Text;

namespace SideLink.Windows;

internal static class Diagnostics
{
    private static readonly object Gate = new();
    public static string LogPath => Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
        "SideLink", "Logs", "SideLink.log");

    public static void Write(string stage, string message)
    {
        // No pairing codes, peer names, encoded video, or captured pixels are
        // passed here. Diagnostic failures must never interrupt a connection.
        if (message.Length > 16_384) message = message[..16_384] + " [truncated]";
        try
        {
            lock (Gate)
            {
                Directory.CreateDirectory(Path.GetDirectoryName(LogPath)!);
                if (File.Exists(LogPath) && new FileInfo(LogPath).Length > 1_048_576)
                    File.Move(LogPath, LogPath + ".previous", true);
                File.AppendAllText(LogPath, $"{DateTimeOffset.UtcNow:O} [{stage}] {message}\n", Encoding.UTF8);
            }
        }
        catch (IOException) { }
        catch (UnauthorizedAccessException) { }
    }

    public static void Error(string stage, Exception error) =>
        Write(stage, $"{error.GetType().Name}: {error.Message}\n{error.StackTrace}");

    public static void Start() => Write("launch",
        $"SideLink 0.2.0 preview; {RuntimeInformation.OSDescription}; " +
        $"OS {RuntimeInformation.OSArchitecture}; process {RuntimeInformation.ProcessArchitecture}; " +
        $".NET {Environment.Version}");

    public static string Read()
    {
        lock (Gate)
            return File.Exists(LogPath) ? File.ReadAllText(LogPath) : "No diagnostic events recorded yet.";
    }
}
