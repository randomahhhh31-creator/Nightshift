using System;
using System.IO;
using System.Net;
using System.Threading;
class UpdateTest {
    static int Main(string[] args) {
        ServicePointManager.SecurityProtocol=SecurityProtocolType.Tls12;
        var folder=Directory.CreateDirectory(Path.Combine(Path.GetTempPath(),"NightshiftTest-"+Guid.NewGuid())).FullName;
        var updater=new Nightshift.Updater(folder,Array.IndexOf(args,"--air")>=0);
        File.WriteAllText(updater.Game,"old-test-build");
        string file=Path.Combine(folder,"test-download");
        File.WriteAllText(file,"new-test-build");
        try { updater.Switch(file,"bad"); return 2; } catch(InvalidDataException) {}
        if(File.ReadAllText(updater.Game)!="old-test-build")return 3;
        updater.Switch(file,Nightshift.Updater.Hash(file));
        updater.RollBack();
        if(File.ReadAllText(updater.Game)!="old-test-build" || File.ReadAllText(updater.Previous)!="new-test-build") return 4;
        Console.WriteLine("Checksum rejection and rollback passed");
        if(args.Length>0 && args[0]=="--online") {
            if(updater.Check().GetAwaiter().GetResult())return 5;
            updater.Install(n=>{},CancellationToken.None).GetAwaiter().GetResult();
            if(!updater.Check().GetAwaiter().GetResult())return 6;
            Console.WriteLine("Release download and verification passed "+updater.Tag);
        }
        File.Delete(updater.Game); File.Delete(updater.Previous); Directory.Delete(folder);
        return 0;
    }
}
