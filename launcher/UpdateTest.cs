using System;
using System.IO;
using System.Net;
using System.Net.Http;
using System.Threading;
using System.Threading.Tasks;
using System.Web.Script.Serialization;
using Nightshift;

// Offline HTTP fixture. Never runs downloaded content or writes to a player's profile.
class UpdateTest : HttpMessageHandler {
    string root, builds, old, channel, fault;
    int transfers;
    readonly JavaScriptSerializer json=new JavaScriptSerializer();
    protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage req,CancellationToken token){
        var response=new HttpResponseMessage(HttpStatusCode.OK){RequestMessage=req};
        var info=json.Deserialize<Release>(File.ReadAllText("release/"+channel+".json"));
        var item=Array.Find(info.assets,a=>a.name.EndsWith(".exe"));
        if(req.RequestUri.AbsoluteUri==Updater.Feed+channel+".json"){
            if(fault=="url")item.browser_download_url="https://example.invalid/file";
            if(fault=="patch"){
                info.version="1.8.1";
                info.tag_name=channel+"-v"+info.version;
                item.browser_download_url=Updater.Home+"/download/"+info.tag_name+"/"+item.name;
            }
            response.Content=new StringContent(json.Serialize(info));
        }else{
            Require(req.RequestUri.AbsoluteUri==(fault=="patch"?Updater.Home+"/download/"+channel+"-v1.8.1/"+item.name:item.browser_download_url));
            transfers++;
            var f=File.OpenRead(Path.Combine(builds,item.name));
            if(fault=="short")f.Position=1;
            if(fault=="corrupt"){
                var bytes=new byte[(int)f.Length];
                using(f){new BinaryReader(f).Read(bytes,0,bytes.Length);}
                bytes[0]^=1;
                response.Content=new ByteArrayContent(bytes);
            }else response.Content=new StreamContent(f);
        }
        return Task.FromResult(response);
    }
    static void Require(bool pass){if(!pass)throw new Exception("Update invariant failed");}
    void Test(string name,string folder,string other){
        channel=name;
        var dest=Path.Combine(root,folder);
        bool self=name=="launcher";
        var u=new Updater(dest,name=="air",self,this);
        var file=Path.GetFileName(u.Game);
        var stable=Path.Combine(dest,file);
        var untouched=Updater.Hash(other);
        var previous=Updater.Hash(Path.Combine(old,file));
        var expected=Updater.Hash(Path.Combine(builds,file));
        int start=transfers;
        Require(!u.Check().Result);
        if(self){
            u.Folder=Directory.CreateDirectory(Path.Combine(dest,u.Tag)).FullName;
            u.Game=Path.Combine(u.Folder,file);
            u.Previous=u.Game+".previous";
        }
        u.Install(n=>{},CancellationToken.None).GetAwaiter().GetResult();
        Require(u.Check().Result && Updater.Hash(u.Game)==expected);
        File.Copy(Path.Combine(old,file),stable,true);
        if(self)File.Delete(u.Game);
        foreach(var error in new[]{"url","short","corrupt","cancel"}){
            fault=error;
            var cancel=new CancellationTokenSource();
            try{
                Require(!u.Check().GetAwaiter().GetResult());
                u.Install(n=>{if(error=="cancel")cancel.Cancel();},cancel.Token).GetAwaiter().GetResult();
                throw new Exception("Accepted "+error);
            }catch(InvalidDataException){Require(error!="cancel");}
             catch(OperationCanceledException){Require(error=="cancel");}
            Require(Updater.Hash(stable)==previous && !File.Exists(u.Game+".partial"));
        }
        fault=self?null:"patch";
        Require(!u.Check().Result);
        u.Install(n=>{},CancellationToken.None).GetAwaiter().GetResult();
        Require(u.Check().Result && transfers==start+5);
        if(!self){
            u.RollBack();
            Require(Updater.Hash(stable)==previous);
            u.RollBack();
        }
        Require(Updater.Hash(u.Game)==expected && Updater.Hash(other)==untouched);
        if(self)Require(Updater.Hash(stable)==previous);
        Console.WriteLine("PASS "+name+" fresh, invalid URL, partial, corrupted, cancelled, upgrade, recovery, isolation");
        fault=null;
    }
    static void Main(string[] args){
        var t=new UpdateTest{builds=args[0],old=args[1],root=Directory.CreateDirectory(Path.Combine(Path.GetTempPath(),"NightshiftTest-"+Guid.NewGuid())).FullName};
        try{
            var sentinel=Path.Combine(t.root,"profile");
            File.WriteAllText(sentinel,"preserve");
            var air=Directory.CreateDirectory(Path.Combine(t.root,"Air")).FullName;
            File.Copy(Path.Combine(t.old,"NightshiftAir.exe"),Path.Combine(air,"NightshiftAir.exe"));
            t.Test("racing","Game",Path.Combine(air,"NightshiftAir.exe"));
            File.Delete(Path.Combine(air,"NightshiftAir.exe"));
            t.Test("air","Air",Path.Combine(t.root,"Game","Nightshift.exe"));
            t.Test("launcher","Launcher",Path.Combine(t.root,"Air","NightshiftAir.exe"));
            Require(File.ReadAllText(sentinel)=="preserve");
        }finally{Directory.Delete(t.root,true);}
    }
}
