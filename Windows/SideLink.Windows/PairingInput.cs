using System.Drawing.Drawing2D;
namespace SideLink.Windows;
/// Six native editable fields retain keyboard, paste and accessibility support.
internal sealed class PairingInput:UserControl
{
    private readonly DigitBox[] boxes=new DigitBox[6];private bool changing;
    public PairingInput()
    {
        SetStyle(ControlStyles.OptimizedDoubleBuffer|ControlStyles.ResizeRedraw|ControlStyles.UserPaint,true);
        for(int i=0;i<6;i++){
            int index=i;var box=new DigitBox{BorderStyle=BorderStyle.None,TextAlign=HorizontalAlignment.Center,MaxLength=1,CharacterCasing=CharacterCasing.Upper,AccessibleName=$"Pairing code character {i+1}",Font=new Font("Consolas",27,FontStyle.Bold)};boxes[i]=box;Controls.Add(box);
            box.Pasted+=text=>Paste(index,text);box.TextChanged+=(_,_)=>{if(changing)return;changing=true;box.Text=new string(box.Text.Where(char.IsAsciiLetterOrDigit).Take(1).ToArray()).ToUpperInvariant();changing=false;if(box.Text.Length==1&&index<5)boxes[index+1].Focus();OnTextChanged(EventArgs.Empty);};
            box.KeyDown+=(_,e)=>{if(e.KeyCode==Keys.Back&&box.Text.Length==0&&index>0){boxes[index-1].Text="";boxes[index-1].Focus();e.SuppressKeyPress=true;}else if(e.KeyCode==Keys.Left&&index>0){boxes[index-1].Focus();e.SuppressKeyPress=true;}else if(e.KeyCode==Keys.Right&&index<5){boxes[index+1].Focus();e.SuppressKeyPress=true;}};
            box.GotFocus+=(_,_)=>{box.SelectAll();Invalidate();};box.LostFocus+=(_,_)=>Invalidate();
        }
    }
    [System.Diagnostics.CodeAnalysis.AllowNull]
    public override string Text{get=>string.Concat(boxes.Where(b=>b!=null).Select(b=>b.Text));set=>Paste(0,value??"");}
    private void Paste(int start,string value)
    {
        string clean=new string(value.Where(char.IsAsciiLetterOrDigit).ToArray()).ToUpperInvariant();if(clean.Length>=6)start=0;
        changing=true;for(int i=start;i<6;i++)boxes[i].Text=i-start<clean.Length?clean[i-start].ToString():"";changing=false;
        boxes[Math.Min(5,start+clean.Length)].Focus();OnTextChanged(EventArgs.Empty);
    }
    protected override void OnResize(EventArgs e){base.OnResize(e);for(int i=0;i<6;i++){if(boxes[i]==null)continue;int width=Width/6;boxes[i].SetBounds(i*width+8,Math.Max(5,(Height-boxes[i].PreferredHeight)/2),Math.Max(16,width-20),boxes[i].PreferredHeight);}}
    protected override void OnPaint(PaintEventArgs e)
    {
        base.OnPaint(e);e.Graphics.SmoothingMode=SmoothingMode.AntiAlias;
        for(int i=0;i<6;i++){
            int width=Width/6;Rectangle rect=new(i*width+2,2,Math.Max(1,width-8),Height-5);using var path=new GraphicsPath();int r=Math.Min(18,rect.Width);path.AddArc(rect.X,rect.Y,r,r,180,90);path.AddArc(rect.Right-r,rect.Y,r,r,270,90);path.AddArc(rect.Right-r,rect.Bottom-r,r,r,0,90);path.AddArc(rect.X,rect.Bottom-r,r,r,90,90);path.CloseFigure();
            using var brush=new SolidBrush(boxes[i].BackColor);e.Graphics.FillPath(brush,path);using var pen=new Pen(boxes[i].Focused?Color.FromArgb(10,132,255):boxes[i].BackColor,2);e.Graphics.DrawPath(pen,path);
        }
    }
    private sealed class DigitBox:TextBox
    {
        public event Action<string>? Pasted;
        protected override void WndProc(ref Message m){if(m.Msg==0x302){try{if(Clipboard.ContainsText())Pasted?.Invoke(Clipboard.GetText());}catch(System.Runtime.InteropServices.ExternalException){}return;}base.WndProc(ref m);}
    }
}
