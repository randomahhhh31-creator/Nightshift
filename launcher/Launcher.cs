using System;
using System.IO;
using System.Diagnostics;
using System.Net;
using System.Net.Http;
using System.Threading;
using System.Threading.Tasks;
using System.Security.Cryptography;
using System.Web.Script.Serialization;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Markup;
using System.Windows.Media.Imaging;

[assembly:System.Reflection.AssemblyVersion("1.3.0.0")]
namespace Nightshift {
public class Asset {
    public string name {get;set;}
    public string digest {get;set;}
    public long size {get;set;}
    public string browser_download_url {get;set;}
}
public class Release {
    public string version {get;set;}
    public string tag_name {get;set;}
    public Asset[] assets {get;set;}
    public bool prerelease {get;set;}
    public bool draft {get;set;}
}
public class Updater {
    public const string Repo="randomahhhh31-creator/Nightshift";
    public const string Home="https://github.com/"+Repo+"/releases";
    public string Folder, Game, Previous;
    public Asset Asset;
    public string Tag;
    readonly HttpClient http;
    public const string Feed="https://raw.githubusercontent.com/"+Repo+"/main/release/";
    readonly string product;
    readonly string assetName;
    public Updater(string folder,bool air=false,bool launcher=false,HttpMessageHandler transport=null) {
        http=transport==null?new HttpClient():new HttpClient(transport,false);
        product=launcher?"launcher":air?"air":"racing";
        assetName=launcher?"NightshiftLauncher.exe":air?"NightshiftAir.exe":"Nightshift.exe";
        Folder=folder;
        Directory.CreateDirectory(folder);
        Game=Path.Combine(folder,assetName);
        Previous=Game+".previous";
        http.DefaultRequestHeaders.UserAgent.ParseAdd("Nightshift-Launcher/1.0");
        http.Timeout=TimeSpan.FromMinutes(10);
    }
    public static string Hash(string path) {
        using (var stream=File.OpenRead(path))
        using (var sha=SHA256.Create())
            return "sha256:"+BitConverter.ToString(sha.ComputeHash(stream)).Replace("-","").ToLowerInvariant();
    }
    public async Task<bool> Check() {
        Asset=null;
        using (var timeout=new CancellationTokenSource(TimeSpan.FromSeconds(18)))
        using (var response=await http.GetAsync(Feed+product+".json",timeout.Token)) {
            response.EnsureSuccessStatusCode();
            var info=new JavaScriptSerializer().Deserialize<Release>(await response.Content.ReadAsStringAsync());
            if(info==null || info.assets==null || info.draft || info.prerelease ||
               !System.Text.RegularExpressions.Regex.IsMatch(info.version??"", @"\A[0-9]{1,6}\.[0-9]{1,6}\.[0-9]{1,6}\z") ||
               (info.tag_name!="v1.8.0" && info.tag_name!=product+"-v"+info.version))
                throw new InvalidDataException("No stable release.");
            var item=Array.Find(info.assets, x=>x.name==assetName);
            if(item==null || item.size<1 || item.size>1073741824 || item.digest==null ||
               !System.Text.RegularExpressions.Regex.IsMatch(item.digest,@"\Asha256:[0-9a-f]{64}\z") ||
               item.browser_download_url!=Home+"/download/"+info.tag_name+"/"+assetName)
                throw new InvalidDataException("Missing game or SHA-256 digest.");
            Asset=item;
            Tag="v"+info.version;
        }
        return File.Exists(Game) && await Task.Run(()=>Hash(Game)==Asset.digest);
    }
    public void Switch(string file,string digest) {
        if(Hash(file)!=digest) throw new InvalidDataException("Checksum mismatch. Download discarded.");
        if(File.Exists(Game)) File.Replace(file,Game,Previous);
        else File.Move(file,Game);
    }
    public void RollBack() {
        if(!File.Exists(Previous)) return;
        var old=Game+".rollback";
        File.Copy(Previous,old,true);
        try { File.Replace(old,Game,Previous); }
        finally { File.Delete(old); }
    }
    public async Task Install(Action<long> update,CancellationToken token) {
        string temp=Game+".partial";
        try {
            using(var response=await http.GetAsync(Asset.browser_download_url,HttpCompletionOption.ResponseHeadersRead,token)) {
                response.EnsureSuccessStatusCode();
                if(response.RequestMessage.RequestUri.Scheme!="https") throw new InvalidDataException("HTTPS required.");
                long received=0;
                using(var input=await response.Content.ReadAsStreamAsync())
                using(var output=new FileStream(temp,FileMode.Create,FileAccess.Write,FileShare.None,131072,true)){
                    var bytes=new byte[131072];
                    var watch=Stopwatch.StartNew();
                    while(true){
                        int n=await input.ReadAsync(bytes,0,bytes.Length,token);
                        if(n==0) break;
                        received+=n;
                        if(received>Asset.size) throw new InvalidDataException("Unexpected download size.");
                        await output.WriteAsync(bytes,0,n,token);
                        if(watch.ElapsedMilliseconds>120 || received==Asset.size){update(received);watch.Restart();}
                    }
                }
                if(received!=Asset.size) throw new InvalidDataException("Incomplete download.");
            }
            token.ThrowIfCancellationRequested();
            await Task.Run(()=>Switch(temp,Asset.digest));
        } finally { if(File.Exists(temp)) File.Delete(temp); }
    }
}
class Launcher {
    Window window;
    Button play,check,get,undo;
    TextBlock title,info,version;
    ProgressBar bar;
    Updater updater;
    bool current,busy;
    CancellationTokenSource download;
    string prefix="",ready;
    T Element<T>(string name) {return (T)window.FindName(prefix+name);}
    public void Run(){
        var asm=typeof(Launcher).Assembly;
        using(var xml=asm.GetManifestResourceStream("Window.xaml")) window=(Window)XamlReader.Load(xml);
        Bind(window,false);
        new Launcher().Bind(window,true);
        Element<Button>("Releases").Click+=(o,e)=>Open(Updater.Home);
        var self=Element<Button>("Self");
        var folder=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),"Nightshift","Launcher");
        self.Click+=async(o,e)=>{
            self.IsEnabled=false;
            try{
                var u=new Updater(folder,false,true);
                self.Content="Checking…";
                await u.Check();
                if(new Version(u.Tag.Substring(1))<=asm.GetName().Version){
                    self.Content="Launcher up to date";return;
                }
                u.Folder=Directory.CreateDirectory(Path.Combine(folder,u.Tag)).FullName;
                u.Game=Path.Combine(u.Folder,"NightshiftLauncher.exe");
                u.Previous=u.Game+".previous";
                if(!File.Exists(u.Game)||Updater.Hash(u.Game)!=u.Asset.digest)
                    await u.Install(n=>self.Content="Launcher "+(100*n/u.Asset.size)+"%",CancellationToken.None);
                self.Content="Open "+u.Tag+" folder";
                MessageBox.Show("Verified "+u.Tag+". Open the new launcher in the next folder. Keep this copy for rollback.","Nightshift");
                Open(u.Folder);
            }catch(Exception ex){self.Content="Retry launcher";MessageBox.Show(ex.Message);}
            finally{self.IsEnabled=true;}
        };
        window.Closing+=(o,e)=>{if(!self.IsEnabled)e.Cancel=true;};
        new Application().Run(window);
    }
    void Bind(Window owner,bool air){
        window=owner;
        prefix=air?"Air":"";
        ready=air?"Ready to fly":"Ready to race";
        var asm=typeof(Launcher).Assembly;
        var cover=new BitmapImage();
        cover.BeginInit();
        cover.StreamSource=asm.GetManifestResourceStream(air?"air.jpg":"cover.jpg");
        cover.CacheOption=BitmapCacheOption.OnLoad;
        cover.EndInit();
        Element<Image>("Cover").Source=cover;
        play=Element<Button>("Play"); check=Element<Button>("Check"); get=Element<Button>("GetGame"); undo=Element<Button>("Undo");
        bar=Element<ProgressBar>("Bar"); title=Element<TextBlock>("Headline"); info=Element<TextBlock>("Info"); version=Element<TextBlock>("Versions");
        updater=new Updater(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),"Nightshift",air?"Air":"Game"),air);
        Element<Button>("Folder").Click+=(o,e)=>Open(updater.Folder);
        check.Click+=async(o,e)=>await Refresh();
        get.Click+=async(o,e)=>{if(download!=null) download.Cancel(); else await Fetch();};
        play.Click+=(o,e)=>Open(updater.Game);
        undo.Click+=async(o,e)=>{
            if(MessageBox.Show("Restore the previous game build? Your saves stay in place.","Nightshift",MessageBoxButton.YesNo)!=MessageBoxResult.Yes) return;
            try {updater.RollBack();await Refresh();} catch(Exception ex){Error(ex);}
        };
        window.Loaded+=async(o,e)=>await Refresh();
        window.Closing+=(o,e)=>{if(download!=null){e.Cancel=true;download.Cancel();}};
    }
    void Open(string target){
        try { Process.Start(new ProcessStartInfo(target){UseShellExecute=true,WorkingDirectory=updater.Folder}); }
        catch(Exception ex){Error(ex);}
    }
    void Buttons(){
        bool installed=File.Exists(updater.Game);
        play.IsEnabled=installed && download==null;
        undo.IsEnabled=!busy && installed && File.Exists(updater.Previous);
        check.IsEnabled=!busy;
        get.IsEnabled=download!=null || (!busy && updater.Asset!=null && !current);
        get.Content=download!=null?"CANCEL":current?"UP TO DATE":installed?"UPDATE":"INSTALL";
    }
    void Error(Exception ex){
        title.Text="Couldn't complete that action";
        info.Text=ex is IOException && !(ex is InvalidDataException)?"Close any running game and check free disk space. "+ex.Message:ex.Message;
        info.ToolTip=info.Text;
    }
    async Task Refresh(){
        busy=true; current=false; Buttons(); bar.IsIndeterminate=true;bar.Value=0;
        title.Text="Checking GitHub for updates…"; info.Text="Game files are checked before every installation.";version.Text="";
        try{
            current=await updater.Check();
            version.Text="LATEST    "+updater.Tag;
            title.Text=current?ready:File.Exists(updater.Game)?"Update available":"Available to install";
            info.Text=current?"You have the latest release.":"Windows 64-bit   /   "+(updater.Asset.size/1048576.0).ToString("0.0")+" MB   /   Saves and custom radio files stay in place.";
            bar.Value=current?100:0;
        } catch(Exception ex){
            title.Text=File.Exists(updater.Game)?"Offline play available":"Couldn't check for updates";
            info.Text="Try again later or open Releases on GitHub. "+ex.Message;
        } finally {busy=false;bar.IsIndeterminate=false;Buttons();}
    }
    async Task Fetch(){
        busy=true;download=new CancellationTokenSource(TimeSpan.FromMinutes(20));Buttons();
        title.Text="Downloading Nightshift";bar.Value=0;
        try{
            await updater.Install(n=>{
                bar.Value=100.0*n/updater.Asset.size;
                info.Text=String.Format("{0:0.0} of {1:0.0} MB",n/1048576.0,updater.Asset.size/1048576.0);
                if(n==updater.Asset.size) title.Text="Verifying download…";
            },download.Token);
            current=true; title.Text=ready; info.Text=updater.Tag+" installed. SHA-256 verified.";
        } catch(OperationCanceledException){title.Text="Download stopped"; info.Text="Press Install or Update to retry.";bar.Value=0;}
        catch(Exception ex){Error(ex);bar.Value=0;}
        finally{download.Dispose();download=null;busy=false;Buttons();}
    }
    [STAThread] static void Main(){
        ServicePointManager.SecurityProtocol=SecurityProtocolType.Tls12;
        bool first;
        using(var single=new Mutex(true,"Local\\Nightshift_Launcher",out first)){
            if(!first){MessageBox.Show("Nightshift Launcher is already open.");return;}
            try{new Launcher().Run();}catch(Exception ex){MessageBox.Show(ex.Message,"Nightshift Launcher");}
        }
    }
}
}
