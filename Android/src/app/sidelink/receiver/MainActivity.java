package app.sidelink.receiver;

import android.app.*;
import android.os.*;
import android.content.*;
import android.content.res.Configuration;
import android.content.res.ColorStateList;
import android.graphics.*;
import android.graphics.drawable.*;
import android.view.*;
import android.widget.*;

public final class MainActivity extends Activity implements SurfaceHolder.Callback {
    private FrameLayout root;
    private SurfaceView surface;
    private View setup;
    private TextView codeView,status,detail;
    private Button receiveButton,copyButton,disconnect;
    private final Runnable restoreCopyIcon = () -> setCopyIcon("copy");
    private Receiver receiver;
    private long generation;
    private boolean foreground,requested;
    private int bg,card,field,ink,secondary,tint;
    private final int blue=Color.rgb(0,145,255);
    private String code=Wire.newCode();
    private Typeface regular,semibold;

    private int dp(float value){return (int)(getResources().getDisplayMetrics().density*value+0.5f);}
    @Override public void onCreate(Bundle saved){
        super.onCreate(saved);
        boolean dark=(getResources().getConfiguration().uiMode&Configuration.UI_MODE_NIGHT_MASK)==Configuration.UI_MODE_NIGHT_YES;
        bg=dark?Color.BLACK:Color.WHITE;
        card=dark?Color.rgb(28,28,30):Color.rgb(245,245,247);
        field=dark?Color.rgb(44,44,46):Color.rgb(233,233,237);
        ink=dark?Color.rgb(245,245,247):Color.rgb(29,29,31);
        secondary=dark?Color.rgb(156,156,163):Color.rgb(108,108,115);
        tint=dark?Color.rgb(0,15,24):Color.rgb(235,246,255);
        regular=Typeface.createFromAsset(getAssets(),"InterVariable.ttf");
        semibold=Build.VERSION.SDK_INT>=28?Typeface.create(regular,600,false):Typeface.create(regular,Typeface.BOLD);
        getWindow().setStatusBarColor(bg);getWindow().setNavigationBarColor(bg);
        getWindow().getDecorView().setSystemUiVisibility(dark?0:View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR|View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR);
        root=new FrameLayout(this);root.setBackgroundColor(bg);
        // Keep the setup and streaming controls clear of status/navigation bars on edge-to-edge Android versions.
        root.setOnApplyWindowInsetsListener((view,insets)->{
            view.setPadding(insets.getSystemWindowInsetLeft(),insets.getSystemWindowInsetTop(),insets.getSystemWindowInsetRight(),insets.getSystemWindowInsetBottom());
            return insets.consumeSystemWindowInsets();
        });
        setContentView(root);
        surface=new SurfaceView(this);surface.getHolder().addCallback(this);
        root.addView(surface,new FrameLayout.LayoutParams(-1,-1));
        buildSetup();
        disconnect=button("Disconnect",true,()->{stop();updateStopped();});
        FrameLayout.LayoutParams overlay=new FrameLayout.LayoutParams(dp(150),dp(48),Gravity.TOP|Gravity.END);
        overlay.setMargins(0,dp(12),dp(12),0);root.addView(disconnect,overlay);disconnect.setVisibility(View.GONE);
    }

    private void buildSetup(){
        ScrollView scroll=new ScrollView(this);scroll.setFillViewport(true);scroll.setBackgroundColor(bg);
        scroll.setClipToPadding(false);setup=scroll;root.addView(scroll,new FrameLayout.LayoutParams(-1,-1));
        LinearLayout viewport=column();viewport.setGravity(Gravity.CENTER);scroll.addView(viewport,new ScrollView.LayoutParams(-1,-2));
        int available=getResources().getConfiguration().screenWidthDp;
        boolean wide=available>=720;
        LinearLayout content=new ContentColumn();content.setPadding(dp(wide?24:28),dp(28),dp(wide?24:28),dp(28));
        viewport.addView(content,new LinearLayout.LayoutParams(-1,-2));
        TextView brand=text("SideLink",15,true,Gravity.START);
        brand.setGravity(Gravity.CENTER_VERTICAL|Gravity.START);
        brand.setContentDescription("SideLink. Third-party notices");brand.setFocusable(true);brand.setOnClickListener(v->showNotices());
        content.addView(brand,new LinearLayout.LayoutParams(-1,dp(56)));

        LinearLayout columns=new LinearLayout(this);columns.setOrientation(wide?LinearLayout.HORIZONTAL:LinearLayout.VERTICAL);columns.setGravity(Gravity.CENTER);
        content.addView(columns,new LinearLayout.LayoutParams(-1,-2));
        LinearLayout intro=column();intro.setGravity(Gravity.CENTER);
        FrameLayout illustration=new FrameLayout(this);illustration.setBackground(round(tint,25));
        View tablet=new GlyphView("tablet",blue);
        illustration.addView(tablet,new FrameLayout.LayoutParams(dp(68),dp(68),Gravity.CENTER));
        LinearLayout.LayoutParams iconSize=new LinearLayout.LayoutParams(dp(wide?100:80),dp(wide?100:80));iconSize.bottomMargin=dp(24);intro.addView(illustration,iconSize);
        TextView title=text("Use as a Second Display",wide?28:25,true,Gravity.CENTER);title.setLetterSpacing(-.025f);intro.addView(title);
        TextView subtitle=text("Extend your Mac or Windows desktop\nto this tablet over Wi-Fi.",14,false,Gravity.CENTER);
        subtitle.setTextColor(secondary);subtitle.setPadding(dp(8),dp(16),dp(8),dp(24));intro.addView(subtitle);
        status=text("Receiver stopped",14,true,Gravity.CENTER);intro.addView(status);
        detail=text("Start receiving when you’re ready.",12,false,Gravity.CENTER);detail.setTextColor(secondary);detail.setPadding(dp(8),dp(8),dp(8),0);detail.setAccessibilityLiveRegion(View.ACCESSIBILITY_LIVE_REGION_POLITE);intro.addView(detail);
        LinearLayout.LayoutParams introSize=wide?new LinearLayout.LayoutParams(0,-2,1):new LinearLayout.LayoutParams(-1,-2);
        if(wide)introSize.rightMargin=dp(36);else introSize.bottomMargin=dp(30);
        columns.addView(intro,introSize);

        LinearLayout box=column();box.setPadding(dp(24),dp(24),dp(24),dp(16));box.setBackground(round(card,20));
        TextView heading=text("Connect Your Computer",20,true,Gravity.START);heading.setLetterSpacing(-.025f);box.addView(heading);
        TextView help=text("Enter this pairing code in SideLink on\nyour Mac or Windows PC.",13,false,Gravity.START);
        help.setTextColor(secondary);help.setPadding(0,dp(7),0,dp(20));box.addView(help);
        LinearLayout codePanel=column();codePanel.setGravity(Gravity.CENTER);codePanel.setPadding(dp(14),dp(18),dp(14),dp(8));codePanel.setBackground(round(field,12));
        codeView=text(code,30,true,Gravity.CENTER);codeView.setLetterSpacing(.16f);codeView.setTextIsSelectable(true);codeView.setContentDescription("Pairing code "+code);
        codePanel.addView(codeView,new LinearLayout.LayoutParams(-1,dp(44)));
        copyButton=button("Copy Code",false,()->{
            ((ClipboardManager)getSystemService(CLIPBOARD_SERVICE)).setPrimaryClip(ClipData.newPlainText("SideLink pairing code",code));
            copyButton.removeCallbacks(restoreCopyIcon);
            setCopyIcon("checkmark");
            copyButton.postDelayed(restoreCopyIcon, 1800);
        });
        setCopyIcon("copy");
        copyButton.setCompoundDrawablePadding(dp(6));
        codePanel.addView(copyButton,new LinearLayout.LayoutParams(-2,dp(48)));box.addView(codePanel,new LinearLayout.LayoutParams(-1,-2));
        receiveButton=button("Start Receiving",true,()->{if(requested){stop();updateStopped();}else{requested=true;start();}});
        LinearLayout.LayoutParams primarySize=new LinearLayout.LayoutParams(-1,dp(56));primarySize.topMargin=dp(20);box.addView(receiveButton,primarySize);
        TextView hint=text("Keep SideLink open while connected.\nUse the same Wi-Fi network as your computer.",12,false,Gravity.CENTER);hint.setTextColor(secondary);hint.setPadding(0,dp(18),0,dp(4));box.addView(hint);
        Button fresh=button("New Pairing Code…",false,()->{
            if(receiver==null){setCode(Wire.newCode());return;}
            new AlertDialog.Builder(this).setTitle("Create a new code?").setMessage("This disconnects the current session.").setPositiveButton("New Code",(dialog,which)->{stop();setCode(Wire.newCode());requested=true;start();}).setNegativeButton("Cancel",null).show();
        });box.addView(fresh,new LinearLayout.LayoutParams(-1,dp(48)));
        columns.addView(box,new LinearLayout.LayoutParams(wide?dp(320):-1,-2));

        LinearLayout footer=new LinearLayout(this);footer.setGravity(Gravity.CENTER);footer.setPadding(0,dp(26),0,0);
        footer.addView(new GlyphView("lock",secondary),new LinearLayout.LayoutParams(dp(14),dp(14)));
        TextView secure=text("Your connection is encrypted.",12,false,Gravity.CENTER);secure.setTextColor(secondary);secure.setPadding(dp(6),0,0,0);footer.addView(secure);
        content.addView(footer,new LinearLayout.LayoutParams(-1,dp(62)));
    }

    private final class ContentColumn extends LinearLayout {
        ContentColumn(){super(MainActivity.this);setOrientation(LinearLayout.VERTICAL);}
        @Override protected void onMeasure(int width,int height){super.onMeasure(MeasureSpec.makeMeasureSpec(Math.min(MeasureSpec.getSize(width),dp(920)),MeasureSpec.EXACTLY),height);}
    }
    private LinearLayout column(){LinearLayout view=new LinearLayout(this);view.setOrientation(LinearLayout.VERTICAL);return view;}
    private TextView text(String value,int size,boolean bold,int gravity){
        TextView view=new TextView(this);view.setText(value);view.setTextSize(size);view.setTypeface(bold?semibold:regular);view.setTextColor(ink);view.setGravity(gravity);view.setIncludeFontPadding(false);view.setLineSpacing(dp(3),1);return view;
    }
    private GradientDrawable round(int color,int radius){GradientDrawable shape=new GradientDrawable();shape.setColor(color);shape.setCornerRadius(dp(radius));return shape;}
    private Button button(String label,boolean primary,Runnable action){
        Button button=new Button(this);button.setText(label);button.setAllCaps(false);button.setTextSize(primary?14:12);button.setTypeface(primary?semibold:regular);button.setTextColor(primary?Color.WHITE:blue);
        button.setPadding(dp(12),0,dp(12),0);button.setMinWidth(0);button.setMinimumWidth(0);button.setMinHeight(0);button.setMinimumHeight(0);button.setLetterSpacing(0);button.setStateListAnimator(null);
        button.setBackground(new RippleDrawable(ColorStateList.valueOf(primary?0x33FFFFFF:0x220091FF),primary?round(blue,28):null,round(Color.WHITE,28)));
        button.setOnClickListener(v->action.run());return button;
    }
    private void setCopyIcon(String kind) {
        GlyphDrawable icon = new GlyphDrawable(kind, blue);
        icon.setBounds(0, 0, dp(17), dp(17));
        copyButton.setCompoundDrawablesRelative(icon, null, null, null);
    }
    private void setCode(String value) {
        if (!value.equals(code)) {
            copyButton.removeCallbacks(restoreCopyIcon);
            setCopyIcon("copy");
        }
        code=value;codeView.setText(value);codeView.setContentDescription("Pairing code "+value);
    }
    private void updateStopped(){status.setText("Receiver stopped");detail.setText("Start receiving when you’re ready.");receiveButton.setText("Start Receiving");}
    private void start(){
        if(!requested||!foreground||receiver!=null||!surface.getHolder().getSurface().isValid())return;
        final long token=++generation;status.setText("Starting receiver…");detail.setText("Preparing your encrypted connection.");receiveButton.setText("Stop Receiving");
        android.util.DisplayMetrics metrics=getResources().getDisplayMetrics();
        int width=Math.max(320,Math.min(8192,Math.max(metrics.widthPixels,metrics.heightPixels))),height=Math.max(320,Math.min(8192,Math.min(metrics.widthPixels,metrics.heightPixels)));
        receiver=new Receiver(getApplicationContext(),surface.getHolder().getSurface(),width,height,code,new Receiver.Events(){
            public void state(String title,String message){runOnUiThread(()->{if(token!=generation)return;status.setText(title);detail.setText(message);});}
            public void code(String value){runOnUiThread(()->{if(token==generation)setCode(value);});}
            public void video(boolean visible){runOnUiThread(()->{if(token!=generation)return;setup.setVisibility(visible?View.GONE:View.VISIBLE);disconnect.setVisibility(visible?View.VISIBLE:View.GONE);});}
            public void stopped(){runOnUiThread(()->{if(token!=generation)return;receiver=null;requested=false;receiveButton.setText("Start Receiving");getWindow().clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);});}
        });
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);receiver.start();
    }
    private void stop(){requested=false;generation++;if(receiver!=null){receiver.close();receiver=null;}if(setup!=null)setup.setVisibility(View.VISIBLE);if(disconnect!=null)disconnect.setVisibility(View.GONE);getWindow().clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);}
    @Override protected void onStart(){super.onStart();foreground=true;start();}
    @Override protected void onStop(){foreground=false;stop();setCode(Wire.newCode());updateStopped();super.onStop();}
    public void surfaceCreated(SurfaceHolder holder){start();}
    public void surfaceChanged(SurfaceHolder holder,int format,int width,int height){}
    public void surfaceDestroyed(SurfaceHolder holder){stop();updateStopped();}
    @Override public boolean onCreateOptionsMenu(Menu menu){menu.add("Third-party notices");return true;}
    @Override public boolean onOptionsItemSelected(MenuItem item){showNotices();return true;}
    private void showNotices(){
        try(java.io.InputStream input=getAssets().open("THIRD-PARTY-NOTICES.txt")){
            java.io.ByteArrayOutputStream output=new java.io.ByteArrayOutputStream();byte[] bytes=new byte[4096];int count;while((count=input.read(bytes))>0)output.write(bytes,0,count);
            new AlertDialog.Builder(this).setTitle("Third-party notices").setMessage(output.toString("UTF-8")).setPositiveButton("Done",null).show();
        }catch(java.io.IOException ignored){}
    }
    private static void glyph(Canvas canvas,String kind,Paint paint){
        if(kind.equals("tablet")){canvas.drawRoundRect(3,6,29,26,2.5f,2.5f,paint);canvas.drawLine(11,23.5f,21,23.5f,paint);}
        else if(kind.equals("checkmark")){
            paint.setStrokeWidth(2.8f);
            canvas.drawLine(5,17,12,24,paint);
            canvas.drawLine(12,24,27,8,paint);
        }
        else if(kind.equals("copy")){canvas.drawRoundRect(6,10,21,28,2,2,paint);canvas.drawRoundRect(12,4,26,22,2,2,paint);}
        else{canvas.drawRoundRect(8,14,24,28,2,2,paint);canvas.drawArc(11,4,21,21,180,180,false,paint);}
    }
    private final class GlyphView extends View {
        private final String kind;private final Paint paint=new Paint(Paint.ANTI_ALIAS_FLAG);
        GlyphView(String kind,int color){super(MainActivity.this);this.kind=kind;paint.setColor(color);paint.setStyle(Paint.Style.STROKE);paint.setStrokeWidth(kind.equals("tablet")?1.3f:2);paint.setStrokeCap(Paint.Cap.ROUND);setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_NO);}
        @Override protected void onDraw(Canvas canvas){super.onDraw(canvas);canvas.save();canvas.scale(getWidth()/32f,getHeight()/32f);glyph(canvas,kind,paint);canvas.restore();}
    }
    private final class GlyphDrawable extends Drawable {
        private final String kind;private final Paint paint=new Paint(Paint.ANTI_ALIAS_FLAG);
        GlyphDrawable(String kind,int color){this.kind=kind;paint.setColor(color);paint.setStyle(Paint.Style.STROKE);paint.setStrokeWidth(1.5f);paint.setStrokeCap(Paint.Cap.ROUND);}
        public void draw(Canvas canvas){canvas.save();canvas.translate(getBounds().left,getBounds().top);canvas.scale(getBounds().width()/32f,getBounds().height()/32f);glyph(canvas,kind,paint);canvas.restore();}
        public void setAlpha(int alpha){paint.setAlpha(alpha);}public void setColorFilter(ColorFilter filter){paint.setColorFilter(filter);}public int getOpacity(){return PixelFormat.TRANSLUCENT;}
    }
}
