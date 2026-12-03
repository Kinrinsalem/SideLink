namespace SideLink.Windows;
internal static class Program
{
    [STAThread]
    static void Main(string[] args)
    {
        Diagnostics.Start();
        Application.SetUnhandledExceptionMode(UnhandledExceptionMode.CatchException);
        Application.ThreadException += (_, e) => Report(e.Exception);
        AppDomain.CurrentDomain.UnhandledException += (_, e) =>
            Diagnostics.Error("unhandled", e.ExceptionObject as Exception ?? new Exception("Unknown exception"));
        try
        {
            ApplicationConfiguration.Initialize();
            if(args.Contains("--bridge")){DesktopBridge.Run();return;}
            Application.Run(new MainWindow());
        }
        catch (Exception error) { Report(error); }
    }

    private static void Report(Exception error)
    {
        Diagnostics.Error("application", error);
        MessageBox.Show("SideLink encountered a problem: " + error.Message +
            "\n\nDiagnostic log:\n" + Diagnostics.LogPath,
            "SideLink", MessageBoxButtons.OK, MessageBoxIcon.Error);
    }
}
