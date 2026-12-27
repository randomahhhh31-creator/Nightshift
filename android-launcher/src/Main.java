package com.randomahhhh31creator.nightshift.launcher;
import android.app.Activity;
import android.os.*;
import android.content.*;
import android.content.pm.*;
import android.graphics.*;
import android.graphics.drawable.*;
import android.net.Uri;
import android.provider.Settings;
import android.view.*;
import android.widget.*;
import org.json.*;
import java.io.*;
import java.net.*;
import java.security.*;
import java.util.*;
import java.util.concurrent.*;
import javax.net.ssl.HttpsURLConnection;

public final class Main extends Activity {
    static final String GAME="com.randomahhhh31creator.nightshift";
    static final String REPO="randomahhhh31-creator/Nightshift";
    static final String RELEASES="https://github.com/"+REPO+"/releases";
    static final int INK=0xff111226, GOLD=0xffffc51c, MINT=0xff6cf1e7, WHITE=0xfffafaff;
    final ExecutorService worker=Executors.newSingleThreadExecutor();
    TextView status,detail,installed;
    Button play,update,check;
    ProgressBar bar;
    LinearLayout panel;
    String current,version,digest,url;
    long size;
    boolean busy,asking,ready;
    volatile boolean cancelled;
    int dp(int x){return Math.round(x*getResources().getDisplayMetrics().density);}
    void add(View v,int height,int top){
        LinearLayout.LayoutParams p=new LinearLayout.LayoutParams(-1,height);
        p.topMargin=dp(top);panel.addView(v,p);
    }
    TextView label(String s,int sp,int color,int top){
        TextView t=new TextView(this);t.setText(s);t.setTextSize(sp);t.setTextColor(color);
        if(sp>18)t.setTypeface(Typeface.DEFAULT_BOLD);
        add(t,-2,top);return t;
    }
    Button button(String text,int bg,View.OnClickListener cb){
        Button b=new Button(this);b.setText(text);b.setTextSize(16);b.setTypeface(Typeface.DEFAULT_BOLD);
        b.setTextColor(bg==INK?WHITE:INK);
        GradientDrawable d=new GradientDrawable();d.setColor(bg);d.setCornerRadius(dp(10));d.setStroke(dp(1),bg==INK?0xff474967:bg);
        b.setBackground(d);b.setOnClickListener(cb);add(b,dp(58),12);return b;
    }
    public void onCreate(Bundle state){
        super.onCreate(state);
        ScrollView scroll=new ScrollView(this);
        scroll.setBackgroundColor(INK);
        scroll.setOnApplyWindowInsetsListener((v,i)->{
            v.setPadding(i.getSystemWindowInsetLeft(),i.getSystemWindowInsetTop(),i.getSystemWindowInsetRight(),i.getSystemWindowInsetBottom());return i;
        });
        panel=new LinearLayout(this);panel.setOrientation(LinearLayout.VERTICAL);
        panel.setPadding(dp(22),dp(24),dp(22),dp(32));
        scroll.addView(panel);
        label("///  NIGHTSHIFT",27,GOLD,0).setTypeface(Typeface.DEFAULT,Typeface.BOLD_ITALIC);
        installed=label("ANDROID",13,MINT,4);
        ImageView cover=new ImageView(this);
        try(InputStream stream=getAssets().open("cover.jpg")){cover.setImageBitmap(BitmapFactory.decodeStream(stream));}
        catch(IOException ignored){}
        cover.setScaleType(ImageView.ScaleType.CENTER_CROP);add(cover,dp(160),20);
        status=label("Checking for updates…",22,WHITE,18);
        detail=label("GitHub Releases",15,0xffc6cada,4);
        bar=new ProgressBar(this,null,android.R.attr.progressBarStyleHorizontal);add(bar,dp(12),10);
        play=button("Play",GOLD,v->{
            Intent i=getPackageManager().getLaunchIntentForPackage(GAME);
            if(i!=null)startActivity(i);else identify();
        });
        update=button("Install",MINT,v->{if(busy){cancelled=true;return;}if(ready)install();else download();});
        check=button("Check for updates",INK,v->refresh());
        button("View releases",INK,v->{try{startActivity(new Intent(Intent.ACTION_VIEW,Uri.parse(RELEASES)));}catch(ActivityNotFoundException e){detail.setText(RELEASES);}});
        setContentView(scroll);identify();refresh();
    }
    void identify(){
        try{current=getPackageManager().getPackageInfo(GAME,0).versionName;}
        catch(PackageManager.NameNotFoundException e){current=null;}
        installed.setText(current==null?"ANDROID    /    NOT INSTALLED":"ANDROID    /    INSTALLED  "+current);
        play.setVisibility(current==null?View.GONE:View.VISIBLE);
    }
    public void onResume(){
        super.onResume();
        String before=current;
        identify();
        if(!Objects.equals(before,current)){ready=false;InstallerFile.apk(this).delete();showVersion();}
        if(asking){
            asking=false;
            if(Build.VERSION.SDK_INT<26 || getPackageManager().canRequestPackageInstalls())install();
            else detail.setText("Install permission was not granted. Tap Install to try again.");
        }
    }
    public void onDestroy(){cancelled=true;worker.shutdownNow();super.onDestroy();}
    static int compare(String a,String b){
        String[] x=a.split("\\."), y=b.split("\\.");
        for(int i=0;i<3;i++){int d=Integer.compare(Integer.parseInt(x[i]),Integer.parseInt(y[i]));if(d!=0)return d;}
        return 0;
    }
    void showVersion(){
        if(version==null)return;
        busy=false;check.setEnabled(true);bar.setIndeterminate(false);
        boolean latest=current!=null && compare(current,version)>=0;
        update.setVisibility(latest?View.GONE:View.VISIBLE);
        update.setText(ready?"Install verified APK":current==null?"Install game":"Update game");
        status.setText(latest?"Ready to race":ready?"Download verified":current==null?"Install Nightshift":"Update available");
        detail.setText("Version "+version+"   /   "+(size/1048576)+" MB");
        bar.setProgress(latest||ready?100:0);
    }
    InputStream request(String path)throws IOException{
        URL location=new URL(path);
        for(int i=0;i<6;i++){
            if(!"https".equals(location.getProtocol()))throw new IOException();
            HttpsURLConnection con=(HttpsURLConnection)location.openConnection();
            con.setRequestProperty("User-Agent","Nightshift-Android/1.1");
            con.setConnectTimeout(15000);con.setReadTimeout(35000);
            con.setInstanceFollowRedirects(false);
            int code=con.getResponseCode();
            if(code==200)return con.getInputStream();
            String next=con.getHeaderField("Location");con.disconnect();
            if(code<300||code>=400||next==null)throw new IOException();
            location=new URL(location,next);
        }
        throw new IOException();
    }
    void refresh(){
        if(busy)return;
        busy=true;ready=false;version=null;bar.setIndeterminate(true);
        check.setEnabled(false);update.setVisibility(View.GONE);status.setText("Checking GitHub…");
        worker.execute(()->{
            try(InputStream in=request("https://api.github.com/repos/"+REPO+"/releases/latest")){
                ByteArrayOutputStream out=new ByteArrayOutputStream();
                byte[] buf=new byte[8192];int n;
                while((n=in.read(buf))!=-1){out.write(buf,0,n);if(out.size()>1000000)throw new IOException();}
                JSONObject json=new JSONObject(out.toString("UTF-8"));
                String tag=json.getString("tag_name");
                if(!tag.matches("v[0-9]{1,6}\\.[0-9]{1,6}\\.[0-9]{1,6}"))throw new IOException();
                JSONArray assets=json.getJSONArray("assets");
                for(int i=0;i<assets.length();i++){
                    JSONObject item=assets.getJSONObject(i);
                    if(!item.getString("name").equals("Nightshift.apk"))continue;
                    String hash=item.getString("digest"), link=item.getString("browser_download_url");
                    long bytes=item.getLong("size");
                    if(!hash.matches("sha256:[0-9a-f]{64}")||bytes<1||bytes>800000000||
                       !link.equals(RELEASES+"/download/"+tag+"/Nightshift.apk"))throw new IOException();
                    runOnUiThread(()->{size=bytes;url=link;digest=hash.substring(7);version=tag.substring(1);showVersion();});return;
                }
                throw new IOException();
            }catch(Exception e){runOnUiThread(()->{
                busy=false;check.setEnabled(true);bar.setIndeterminate(false);
                status.setText(current==null?"Check unavailable":"Play offline");
                detail.setText("Check your connection or open Releases.");
            });}
        });
    }
    void download(){
        if(version==null)return;
        busy=true;cancelled=false;check.setEnabled(false);update.setText("Cancel download");
        status.setText("Downloading "+version);bar.setProgress(0);
        worker.execute(()->{
            File part=new File(getCacheDir(),"game.part"), dest=InstallerFile.apk(this);
            try{
                MessageDigest sha=MessageDigest.getInstance("SHA-256");
                long total=0;
                try(InputStream input=request(url);FileOutputStream out=new FileOutputStream(part)){
                    byte[] buf=new byte[65536];int n,last=-1;
                    while((n=input.read(buf))!=-1){
                        total+=n;if(cancelled||total>size)throw new IOException();
                        out.write(buf,0,n);sha.update(buf,0,n);
                        int pct=(int)(100*total/size);
                        if(pct!=last){last=pct;runOnUiThread(()->bar.setProgress(pct));}
                    }
                }
                StringBuilder hex=new StringBuilder();
                for(byte b:sha.digest())hex.append(String.format(Locale.ROOT,"%02x",b&255));
                if(cancelled||total!=size||!digest.equals(hex.toString()))throw new IOException();
                if(!part.renameTo(dest))throw new IOException();
                PackageInfo pkg=getPackageManager().getPackageArchiveInfo(dest.getPath(),PackageManager.GET_SIGNATURES);
                PackageInfo self=getPackageManager().getPackageInfo(getPackageName(),PackageManager.GET_SIGNATURES);
                if(pkg==null||!GAME.equals(pkg.packageName)||!version.equals(pkg.versionName)||
                    pkg.signatures==null||pkg.signatures.length!=1||!Arrays.equals(self.signatures,pkg.signatures)){
                    dest.delete();throw new IOException();
                }
                runOnUiThread(()->{if(isDestroyed())return;ready=true;showVersion();if(!cancelled&&hasWindowFocus())install();});
            }catch(Exception e){runOnUiThread(()->{
                showVersion();detail.setText(cancelled?"Download cancelled.":"Download or verification failed. Please retry.");
            });}finally{part.delete();}
        });
    }
    void install(){
        if(!ready||!InstallerFile.apk(this).exists()){refresh();return;}
        try{
            if(Build.VERSION.SDK_INT>=26&&!getPackageManager().canRequestPackageInstalls()){
                asking=true;
                startActivity(new Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,Uri.parse("package:"+getPackageName())));return;
            }
            startActivity(new Intent(Intent.ACTION_VIEW).setDataAndType(InstallerFile.URI,InstallerFile.MIME)
                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION));
        }catch(Exception e){asking=false;detail.setText("Open Releases to install the APK manually.");}
    }
}
