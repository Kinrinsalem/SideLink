using Microsoft.Win32;
using SideLink.Protocol;
using System.Diagnostics;
using System.Drawing.Drawing2D;
using System.Reflection;
namespace SideLink.Windows;

internal sealed class MainWindow:Form
{
    private readonly Label status=new(),detail=new(),title=new(),subtitle=new();
    private readonly PairingInput pairing=new();private readonly TextBox address=new();
    private readonly ComboBox nearby=new(),displays=new(),quality=new();
    private readonly Button connect=new(),setup=new(),refresh=new(),install=new();
    private readonly RoundPanel card=new();private readonly TableLayoutPanel columns=new(),form=new();
    private readonly Discovery discovery=new();private HostSession? session;private bool closing,dark,disconnectRequested,refreshingReceivers;
    private readonly List<Control> muted=[];
    public MainWindow()
    {
        Text="SideLink";MinimumSize=new Size(850,640);Size=new Size(1240,960);StartPosition=FormStartPosition.CenterScreen;AutoScaleMode=AutoScaleMode.Dpi;
        Font=new Font("Segoe UI",11);Icon=Icon.ExtractAssociatedIcon(Environment.ProcessPath!);
        var root=new TableLayoutPanel{Dock=DockStyle.Fill,Padding=new Padding(32,18,32,16),RowCount=3,ColumnCount=1};root.RowStyles.Add(new(SizeType.Absolute,48));root.RowStyles.Add(new(SizeType.Percent,100));root.RowStyles.Add(new(SizeType.Absolute,42));Controls.Add(root);
        var top=new TableLayoutPanel{Dock=DockStyle.Fill,ColumnCount=2};top.ColumnStyles.Add(new(SizeType.Percent,100));top.ColumnStyles.Add(new(SizeType.AutoSize));root.Controls.Add(top,0,0);
        top.Controls.Add(new Label{Text="SideLink",AutoSize=true,Font=new Font(Font.FontFamily,18,FontStyle.Bold),Anchor=AnchorStyles.Left},0,0);
        install.Text="Install SideLink";StyleButton(install,false);install.AutoSize=true;install.Click+=(_,_)=>{try{Install.App();MessageBox.Show(this,"SideLink is installed for your Windows account. Open it from Start.\n\nTo remove it, delete %LocalAppData%\\Programs\\SideLink and its Start menu shortcut.","SideLink");}catch(Exception ex){Failure(ex);}};top.Controls.Add(install,1,0);
        columns.Dock=DockStyle.Fill;columns.ColumnCount=2;columns.ColumnStyles.Add(new(SizeType.Percent,46));columns.ColumnStyles.Add(new(SizeType.Percent,54));root.Controls.Add(columns,0,1);
        var intro=new TableLayoutPanel{Dock=DockStyle.Fill,ColumnCount=1,RowCount=7,Padding=new Padding(10,0,30,0)};intro.ColumnStyles.Add(new(SizeType.Percent,100));intro.RowStyles.Add(new(SizeType.Percent,50));intro.RowStyles.Add(new(SizeType.Absolute,130));intro.RowStyles.Add(new(SizeType.Absolute,100));intro.RowStyles.Add(new(SizeType.Absolute,100));intro.RowStyles.Add(new(SizeType.Absolute,55));intro.RowStyles.Add(new(SizeType.Absolute,105));intro.RowStyles.Add(new(SizeType.Percent,50));columns.Controls.Add(intro,0,0);
        using var iconStream=Assembly.GetExecutingAssembly().GetManifestResourceStream("SideLink.Icon.png")!;var picture=new PictureBox{Image=new Bitmap(iconStream),SizeMode=PictureBoxSizeMode.Zoom,Dock=DockStyle.Fill,Margin=new Padding(0,0,0,16)};intro.Controls.Add(picture,0,1);
        title.Text="Extend Your Display";title.Font=new Font(Font.FontFamily,28,FontStyle.Bold);title.TextAlign=ContentAlignment.MiddleCenter;title.Dock=DockStyle.Fill;intro.Controls.Add(title,0,2);
        subtitle.Text="Use your iPad or Android tablet as a second display for your PC, over Wi-Fi.";subtitle.Dock=DockStyle.Fill;subtitle.TextAlign=ContentAlignment.TopCenter;subtitle.Font=new Font(Font.FontFamily,15);muted.Add(subtitle);intro.Controls.Add(subtitle,0,3);
        status.Text="Waiting for your tablet";status.Dock=DockStyle.Fill;status.TextAlign=ContentAlignment.BottomCenter;status.Font=new Font(Font.FontFamily,13,FontStyle.Bold);intro.Controls.Add(status,0,4);
        detail.Text="Open SideLink on your tablet and keep it in the foreground.";detail.Dock=DockStyle.Fill;detail.TextAlign=ContentAlignment.TopCenter;detail.Padding=new Padding(0,12,0,0);muted.Add(detail);intro.Controls.Add(detail,0,5);
        card.Dock=DockStyle.Fill;card.Margin=new Padding(8,28,0,28);card.Padding=new Padding(28);columns.Controls.Add(card,1,0);
        form.Dock=DockStyle.Fill;form.ColumnCount=1;form.RowCount=14;form.AutoScroll=true;form.ColumnStyles.Add(new(SizeType.Percent,100));card.Controls.Add(form);
        AddLabel("Connect Your Tablet",23,true);AddLabel("Enter the six-character pairing code shown on your tablet.",11,false,true);
        pairing.AccessibleName="Six-character pairing code";Add(pairing,70);
        AddLabel("Nearby tablet",10,false,true);nearby.DropDownStyle=ComboBoxStyle.DropDownList;nearby.AccessibleName="Nearby tablet";nearby.SelectedIndexChanged+=(_,_)=>{if(!refreshingReceivers&&nearby.SelectedItem is ReceiverEndpoint endpoint)address.Text=endpoint.Address;};Add(nearby,37);
        AddLabel("Tablet IP address",10,false,true);address.PlaceholderText="For example, 192.168.1.20";address.AccessibleName="Tablet IP address";Add(address,38);
        AddLabel("Extended display",10,false,true);displays.DropDownStyle=ComboBoxStyle.DropDownList;displays.AccessibleName="Virtual display";Add(displays,38);
        var tools=new FlowLayoutPanel{Dock=DockStyle.Fill,WrapContents=false};setup.Text="Set Up Extended Display";refresh.Text="Refresh";StyleButton(setup,false);StyleButton(refresh,false);setup.AutoSize=refresh.AutoSize=true;setup.Click+=async(_,_)=>await SetupDriver();refresh.Click+=(_,_)=>RefreshDisplays();tools.Controls.AddRange([setup,refresh]);Add(tools,43);
        var options=new TableLayoutPanel{Dock=DockStyle.Fill,ColumnCount=2};options.ColumnStyles.Add(new(SizeType.Percent,45));options.ColumnStyles.Add(new(SizeType.Percent,55));options.Controls.Add(new Label{Text="Display quality",AutoSize=true,Anchor=AnchorStyles.Left},0,0);quality.DropDownStyle=ComboBoxStyle.DropDownList;quality.Items.AddRange(["Compatibility","Balanced","Smooth"]);quality.SelectedIndex=1;quality.Dock=DockStyle.Fill;options.Controls.Add(quality,1,0);Add(options,42);
        connect.Text="Connect";StyleButton(connect,true);connect.Font=new Font(Font.FontFamily,15,FontStyle.Bold);connect.Click+=async(_,_)=>await Connect();Add(connect,60);
        var settings=new LinkLabel{Text="Open Windows Display Settings",AutoSize=true,Anchor=AnchorStyles.None,LinkColor=Color.FromArgb(10,132,255)};settings.LinkClicked+=(_,_)=>Process.Start(new ProcessStartInfo("ms-settings:display"){UseShellExecute=true});Add(settings,35);
        AddLabel("Wi-Fi preview · USB transport is not available on Windows yet.",9,false,true);
        var footer=new LinkLabel{LinkColor=Color.FromArgb(10,132,255),Text="Encrypted connection · No shared account needed · Notices · Diagnostics",Dock=DockStyle.Fill,TextAlign=ContentAlignment.MiddleCenter};footer.Links.Clear();footer.Links.Add(footer.Text.IndexOf("Notices",StringComparison.Ordinal),7);footer.Links.Add(footer.Text.IndexOf("Diagnostics",StringComparison.Ordinal),11,"diagnostics");footer.LinkClicked+=(_,e)=>{if((string?)e.Link?.LinkData=="diagnostics")ShowDiagnostics();else ShowNotices();};muted.Add(footer);root.Controls.Add(footer,0,2);
        AcceptButton=connect;ApplyTheme();RefreshDisplays();SystemEvents.UserPreferenceChanged+=ThemeChanged;SystemEvents.DisplaySettingsChanging+=DisplayChanging;
        discovery.Changed+=items=>UI(()=>{
            string? current=(nearby.SelectedItem as ReceiverEndpoint)?.Address;
            bool followingDiscovery=string.IsNullOrWhiteSpace(address.Text)||address.Text==current;
            refreshingReceivers=true;
            try{nearby.Items.Clear();nearby.Items.AddRange(items);if(items.Length>0)nearby.SelectedIndex=Math.Max(0,Array.FindIndex(items,x=>x.Address==current));}
            finally{refreshingReceivers=false;}
            if(followingDiscovery&&nearby.SelectedItem is ReceiverEndpoint endpoint)address.Text=endpoint.Address;
        });
        Load+=(_,_)=>{var area=Screen.FromControl(this).WorkingArea;MinimumSize=new Size(Math.Min(MinimumSize.Width,area.Width-32),Math.Min(MinimumSize.Height,area.Height-32));Size=new Size(Math.Min(Width,area.Width-32),Math.Min(Height,area.Height-32));Location=new Point(area.X+(area.Width-Width)/2,area.Y+(area.Height-Height)/2);};
        Shown+=async(_,_)=>{try{await discovery.Run();}catch(Exception ex){Diagnostics.Error("discovery",ex);UI(()=>detail.Text="Nearby discovery is unavailable. Enter the tablet’s IP address.");}};
        FormClosing+=(_,_)=>{closing=true;discovery.Dispose();session?.Dispose();SystemEvents.UserPreferenceChanged-=ThemeChanged;SystemEvents.DisplaySettingsChanging-=DisplayChanging;};
    }
    private void Add(Control control,int height){int row=form.Controls.Count;form.RowStyles.Add(new(SizeType.Absolute,height));control.Dock=DockStyle.Fill;control.Margin=new Padding(0,4,0,4);form.Controls.Add(control,0,row);}
    private void AddLabel(string text,float size,bool bold=false,bool secondary=false){var label=new Label{Text=text,Font=new Font(Font.FontFamily,size,bold?FontStyle.Bold:FontStyle.Regular),TextAlign=ContentAlignment.MiddleLeft};if(secondary)muted.Add(label);Add(label,size>=20?48:size==11?54:29);}
    private void StyleButton(Button button,bool primary){button.FlatStyle=FlatStyle.Flat;button.FlatAppearance.BorderSize=0;button.Padding=new Padding(10,4,10,4);button.Cursor=Cursors.Hand;button.Tag=primary?"primary":"secondary";}
    private void DisplayChanging(object? sender,EventArgs e)=>UI(()=>{if(session!=null){session.Dispose();status.Text="Display layout changed";detail.Text="Refresh the display list and reconnect.";}});
    private void ThemeChanged(object? sender,UserPreferenceChangedEventArgs e)=>UI(ApplyTheme);
    private void ApplyTheme()
    {
        using var key=Registry.CurrentUser.OpenSubKey(@"Software\Microsoft\Windows\CurrentVersion\Themes\Personalize");dark=(int?)key?.GetValue("AppsUseLightTheme") == 0;
        Color background=dark?Color.Black:Color.White,foreground=dark?Color.White:Color.FromArgb(28,28,30),panel=dark?Color.FromArgb(28,28,30):Color.FromArgb(246,246,248),input=dark?Color.FromArgb(44,44,46):Color.White;
        // WinForms standard controls do not all support transparent backgrounds.
        void Colorize(Control c){c.BackColor=c==this?background:c==card?panel:c.Parent?.BackColor??background;c.ForeColor=foreground;if(c is TextBox||c is ComboBox)c.BackColor=input;foreach(Control child in c.Controls)Colorize(child);}
        Colorize(this);foreach(var c in muted)c.ForeColor=dark?Color.FromArgb(160,160,166):Color.FromArgb(110,110,115);
        foreach(var b in new[]{connect,setup,refresh,install}){bool primary=(string?)b.Tag=="primary";b.BackColor=primary?Color.FromArgb(10,132,255):dark?Color.FromArgb(48,48,50):Color.FromArgb(232,232,235);b.ForeColor=primary?Color.White:foreground;}
        card.Invalidate();pairing.Invalidate();
    }
    private void RefreshDisplays(){var selected=(displays.SelectedItem as VirtualScreen)?.Device;displays.Items.Clear();var items=Displays.Available();Diagnostics.Write("displays",$"{Screen.AllScreens.Length} active screen(s); {items.Count} supported extended display(s). " + string.Join("; ",items.Select(d=>$"{d.Device} {d.Bounds}")));displays.Items.AddRange(items.ToArray());if(items.Count>0){displays.SelectedIndex=Math.Max(0,items.FindIndex(d=>d.Device==selected));status.Text="Waiting for your tablet";detail.Text="Open SideLink on your tablet and enter its current pairing code.";}else{status.Text="Set up your extended display";detail.Text="Install the virtual-display driver, choose Extend in Windows Display Settings, then Refresh.";}}
    private async Task SetupDriver(){if(MessageBox.Show(this,"SideLink will download the signed Virtual Display Driver setup from its official GitHub release. In its window, choose Install. Windows may ask for administrator approval.\n\nContinue?","Set Up Extended Display",MessageBoxButtons.OKCancel)!=DialogResult.OK)return;setup.Enabled=false;try{Diagnostics.Write("driver","User opened driver setup.");await Install.Driver(text=>{Diagnostics.Write("driver",text);UI(()=>detail.Text=text);});}catch(Exception ex){Failure(ex);}finally{if(!closing)setup.Enabled=true;}}
    private async Task Connect()
    {
        if(session!=null){disconnectRequested=true;session.Dispose();return;}
        string code;try{code=Wire.Normalize(pairing.Text);}catch(Exception ex){Failure(ex);return;}
        if(string.IsNullOrWhiteSpace(address.Text)){detail.Text="Select a nearby tablet or enter its IP address.";address.Focus();return;}
        if(displays.SelectedItem is not VirtualScreen display){RefreshDisplays();return;}
        disconnectRequested=false;var active=new HostSession();session=active;active.Status+=(a,b)=>UI(()=>{if(session==active){status.Text=a;detail.Text=b;}});
        connect.Text="Disconnect";foreach(var c in new Control[]{pairing,address,nearby,displays,quality,setup,refresh})c.Enabled=false;
        try{await active.Run(address.Text.Trim(),code,display,quality.Text);}
        catch(Exception ex){Diagnostics.Error(disconnectRequested?"disconnect":"session",ex);if(!closing){status.Text=disconnectRequested?"Disconnected":"Connection ended";detail.Text=disconnectRequested||ex is OperationCanceledException?"Ready to connect again.":ex.Message;}}
        finally{active.Dispose();session=null;if(!closing){if(disconnectRequested){status.Text="Disconnected";detail.Text="Ready to connect again.";}connect.Text="Connect";foreach(var c in new Control[]{pairing,address,nearby,displays,quality,setup,refresh})c.Enabled=true;}}
    }
    private void ShowDiagnostics()
    {
        using var window=new Form{Text="SideLink — Diagnostics",Size=new Size(760,620),StartPosition=FormStartPosition.CenterParent};
        var text=new TextBox{Multiline=true,ReadOnly=true,ScrollBars=ScrollBars.Both,Dock=DockStyle.Fill,WordWrap=false,BackColor=BackColor,ForeColor=ForeColor};
        try{text.Text=Diagnostics.Read();}catch(Exception ex){text.Text="Cannot read the diagnostic log: "+ex.Message;}
        var copy=new Button{Text="Copy Diagnostics",Dock=DockStyle.Bottom,Height=44};
        copy.Click+=(_,_)=>{try{Clipboard.SetText(text.Text);copy.Text="Copied";}catch(System.Runtime.InteropServices.ExternalException){copy.Text="Clipboard busy — try again";}};
        window.Controls.Add(text);window.Controls.Add(copy);window.ShowDialog(this);
    }
    private void ShowNotices(){using var stream=Assembly.GetExecutingAssembly().GetManifestResourceStream("SideLink.Notices.txt")!;using var reader=new StreamReader(stream);using var window=new Form{Text="SideLink — Third-party notices",Size=new Size(760,620),StartPosition=FormStartPosition.CenterParent};window.Controls.Add(new TextBox{Multiline=true,ReadOnly=true,ScrollBars=ScrollBars.Vertical,Dock=DockStyle.Fill,Text=reader.ReadToEnd(),BackColor=BackColor,ForeColor=ForeColor});window.ShowDialog(this);}
    private void Failure(Exception ex){Diagnostics.Error("operation",ex);status.Text="Unable to continue";detail.Text=ex.Message;}
    private void UI(Action action){if(closing||IsDisposed)return;if(InvokeRequired){try{BeginInvoke(action);}catch(InvalidOperationException){}}else action();}
}
internal sealed class RoundPanel:Panel
{
    protected override void OnResize(EventArgs e){base.OnResize(e);if(Width<32||Height<32)return;using var path=new GraphicsPath();int r=32;path.AddArc(0,0,r,r,180,90);path.AddArc(Width-r,0,r,r,270,90);path.AddArc(Width-r,Height-r,r,r,0,90);path.AddArc(0,Height-r,r,r,90,90);path.CloseFigure();var old=Region;Region=new Region(path);old?.Dispose();}
}
