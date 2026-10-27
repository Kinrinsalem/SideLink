package app.sidelink.receiver;
import android.app.*;
import android.os.*;
import android.content.*;
import android.content.res.Configuration;
import android.graphics.Color;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.view.*;
import android.widget.*;

public final class MainActivity extends Activity implements SurfaceHolder.Callback {
    private FrameLayout root;private SurfaceView surface;private View setup;private TextView codeView,status,detail;private Receiver receiver;private long generation;private boolean foreground;
    private int bg,card,ink,secondary;private final int blue=Color.rgb(10,126,255);private String code="";private Button disconnect;
    private int dp(float v){return (int)(getResources().getDisplayMetrics().density*v+0.5f);}
    @Override public void onCreate(Bundle saved){super.onCreate(saved);
        boolean dark=(getResources().getConfiguration().uiMode&Configuration.UI_MODE_NIGHT_MASK)==Configuration.UI_MODE_NIGHT_YES;
        bg=dark?Color.BLACK:Color.rgb(246,247,249);card=dark?Color.rgb(29,29,31):Color.WHITE;ink=dark?Color.WHITE:Color.rgb(22,22,24);secondary=dark?Color.rgb(161,161,166):Color.rgb(102,102,108);
        getWindow().setStatusBarColor(bg);getWindow().setNavigationBarColor(bg);if(!dark)getWindow().getDecorView().setSystemUiVisibility(View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR);
        root=new FrameLayout(this);root.setBackgroundColor(bg);setContentView(root);
        surface=new SurfaceView(this);surface.getHolder().addCallback(this);root.addView(surface,new FrameLayout.LayoutParams(-1,-1));
        ScrollView scroll=new ScrollView(this);scroll.setFillViewport(true);scroll.setBackgroundColor(bg);setup=scroll;root.addView(scroll,new FrameLayout.LayoutParams(-1,-1));
        LinearLayout outer=new LinearLayout(this);outer.setOrientation(1);outer.setGravity(Gravity.CENTER);outer.setPadding(dp(28),dp(20),dp(28),dp(20));scroll.addView(outer);
        TextView brand=text("SideLink",18,true);brand.setGravity(Gravity.START);outer.addView(brand,new LinearLayout.LayoutParams(-1,dp(42)));brand.setOnClickListener(v->onOptionsItemSelected(null));brand.setContentDescription("SideLink. Tap for third-party notices.");
        boolean wide=getResources().getConfiguration().screenWidthDp>=800;
        LinearLayout columns=new LinearLayout(this);columns.setOrientation(wide?0:1);columns.setGravity(Gravity.CENTER);outer.addView(columns,new LinearLayout.LayoutParams(-1,0,1));
        LinearLayout intro=column();intro.setGravity(Gravity.CENTER);intro.setPadding(dp(20),dp(20),dp(28),dp(20));
        ImageView icon=new ImageView(this);icon.setImageResource(R.mipmap.ic_launcher);LinearLayout.LayoutParams iconSize=new LinearLayout.LayoutParams(dp(92),dp(92));iconSize.bottomMargin=dp(24);intro.addView(icon,iconSize);
        intro.addView(text("Your Desktop, Extended",30,true));TextView subtitle=text("Use this tablet as a second display\nfor your Mac or Windows PC.",17,false);subtitle.setTextColor(secondary);subtitle.setPadding(0,dp(18),0,dp(22));intro.addView(subtitle);
        status=text("Starting receiver…",16,true);detail=text("Keep SideLink open while connected.",13,false);detail.setTextColor(secondary);detail.setPadding(0,dp(10),0,0);intro.addView(status);intro.addView(detail);
        columns.addView(intro,wide?new LinearLayout.LayoutParams(0,-2,1):new LinearLayout.LayoutParams(-1,-2));
        LinearLayout box=column();box.setPadding(dp(26),dp(28),dp(26),dp(28));box.setBackground(round(card,24));
        TextView heading=text("Connect Your Computer",24,true);box.addView(heading);TextView help=text("Enter this six-character code in SideLink\non your computer.",14,false);help.setTextColor(secondary);help.setPadding(0,dp(10),0,dp(24));box.addView(help);
        codeView=text("— — — — — —",30,true);codeView.setTypeface(Typeface.MONOSPACE,Typeface.BOLD);codeView.setLetterSpacing(.17f);codeView.setTextIsSelectable(true);codeView.setContentDescription("Pairing code");codeView.setPadding(dp(8),dp(18),dp(8),dp(18));codeView.setBackground(round(dark?Color.rgb(43,43,46):Color.rgb(238,239,242),16));box.addView(codeView,new LinearLayout.LayoutParams(-1,-2));
        Button copy=button("Copy Code",()->{((ClipboardManager)getSystemService(CLIPBOARD_SERVICE)).setPrimaryClip(ClipData.newPlainText("SideLink pairing code",code));Toast.makeText(this,"Code copied",Toast.LENGTH_SHORT).show();});box.addView(copy,buttonLayout());
        Button fresh=button("New Pairing Code",()->new AlertDialog.Builder(this).setTitle("Create a new code?").setMessage("This disconnects the current session.").setPositiveButton("New Code",(d,w)->restart()).setNegativeButton("Cancel",null).show());box.addView(fresh,buttonLayout());
        TextView transport=text("Wi-Fi or a USB network connection\nNo account required",13,false);transport.setTextColor(secondary);transport.setPadding(0,dp(18),0,0);box.addView(transport);
        columns.addView(box,wide?new LinearLayout.LayoutParams(dp(370),-2):new LinearLayout.LayoutParams(-1,-2));
        TextView footer=text("End-to-end encrypted connection",12,false);footer.setTextColor(secondary);footer.setPadding(0,dp(20),0,0);outer.addView(footer);
        disconnect=button("Disconnect",()->restart());FrameLayout.LayoutParams overlay=new FrameLayout.LayoutParams(dp(150),dp(48),Gravity.TOP|Gravity.END);overlay.setMargins(0,dp(12),dp(12),0);root.addView(disconnect,overlay);disconnect.setVisibility(View.GONE);
    }
    @Override public boolean onCreateOptionsMenu(Menu menu){menu.add("Third-party notices");return true;}
    @Override public boolean onOptionsItemSelected(MenuItem item){
        try(java.io.InputStream input=getAssets().open("THIRD-PARTY-NOTICES.txt")){
            java.io.ByteArrayOutputStream out=new java.io.ByteArrayOutputStream();byte[] bytes=new byte[4096];int count;while((count=input.read(bytes))>0)out.write(bytes,0,count);
            new AlertDialog.Builder(this).setTitle("Third-party notices").setMessage(out.toString("UTF-8")).setPositiveButton("Done",null).show();
        }catch(Exception ignored){}return true;
    }
    private LinearLayout column(){LinearLayout v=new LinearLayout(this);v.setOrientation(1);return v;}
    private TextView text(String s,int size,boolean bold){TextView t=new TextView(this);t.setText(s);t.setTextSize(size);t.setTextColor(ink);t.setGravity(Gravity.CENTER);if(bold)t.setTypeface(null,Typeface.BOLD);return t;}
    private GradientDrawable round(int color,int radius){GradientDrawable d=new GradientDrawable();d.setColor(color);d.setCornerRadius(dp(radius));return d;}
    private Button button(String text,Runnable action){Button b=new Button(this);b.setText(text);b.setTextSize(15);b.setAllCaps(false);b.setTextColor(Color.WHITE);b.setBackground(round(blue,26));b.setOnClickListener(v->action.run());return b;}
    private LinearLayout.LayoutParams buttonLayout(){LinearLayout.LayoutParams p=new LinearLayout.LayoutParams(-1,dp(48));p.topMargin=dp(16);return p;}
    private void restart(){stop();start();}
    private void start(){if(!foreground||receiver!=null||!surface.getHolder().getSurface().isValid())return;final long token=++generation;
        android.util.DisplayMetrics metrics=getResources().getDisplayMetrics();int w=Math.max(320,Math.min(8192,Math.max(metrics.widthPixels,metrics.heightPixels))),h=Math.max(320,Math.min(8192,Math.min(metrics.widthPixels,metrics.heightPixels)));
        receiver=new Receiver(getApplicationContext(),surface.getHolder().getSurface(),w,h,new Receiver.Events(){
            public void state(String title,String message){runOnUiThread(()->{if(token!=generation)return;status.setText(title);detail.setText(message);});}
            public void code(String value){runOnUiThread(()->{if(token!=generation)return;code=value;codeView.setText(value);codeView.setContentDescription("Pairing code "+value);});}
            public void video(boolean visible){runOnUiThread(()->{if(token!=generation)return;setup.setVisibility(visible?View.GONE:View.VISIBLE);disconnect.setVisibility(visible?View.VISIBLE:View.GONE);});}
        });getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);receiver.start();
    }
    private void stop(){generation++;if(receiver!=null){receiver.close();receiver=null;}if(setup!=null)setup.setVisibility(View.VISIBLE);if(disconnect!=null)disconnect.setVisibility(View.GONE);getWindow().clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);}
    @Override protected void onStart(){super.onStart();foreground=true;start();}
    @Override protected void onStop(){foreground=false;stop();super.onStop();}
    public void surfaceCreated(SurfaceHolder h){start();}public void surfaceChanged(SurfaceHolder h,int f,int w,int height){}public void surfaceDestroyed(SurfaceHolder h){stop();}
}
