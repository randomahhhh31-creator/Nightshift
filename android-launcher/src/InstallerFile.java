package com.randomahhhh31creator.nightshift.launcher;
import android.content.*;
import android.database.*;
import android.net.Uri;
import android.os.ParcelFileDescriptor;
import android.provider.OpenableColumns;
import java.io.*;

// Only this verified, read-only file is available to Android's package installer.
public final class InstallerFile extends ContentProvider {
    static Uri uri(String asset){return Uri.parse("content://com.randomahhhh31creator.nightshift.launcher.files/"+asset);}
    static boolean valid(Uri u){return uri("NightshiftAir.apk").equals(u)||uri("Nightshift.apk").equals(u)||uri("NightshiftLauncher.apk").equals(u);}
    static final String MIME="application/vnd.android.package-archive";
    static File apk(Context c,String asset){return new File(c.getFilesDir(),uri(asset).getLastPathSegment());}
    public boolean onCreate(){return true;}
    public String getType(Uri u){return valid(u)?MIME:null;}
    public ParcelFileDescriptor openFile(Uri u,String mode) throws FileNotFoundException{
        if(!valid(u)||!"r".equals(mode))throw new FileNotFoundException();
        return ParcelFileDescriptor.open(apk(getContext(),u.getLastPathSegment()),ParcelFileDescriptor.MODE_READ_ONLY);
    }
    public Cursor query(Uri u,String[] fields,String where,String[] args,String order){
        if(!valid(u))return null;
        File f=apk(getContext(),u.getLastPathSegment());
        if(fields==null)fields=new String[]{OpenableColumns.DISPLAY_NAME,OpenableColumns.SIZE};
        MatrixCursor c=new MatrixCursor(fields);
        MatrixCursor.RowBuilder r=c.newRow();
        for(String s:fields){
            if(OpenableColumns.DISPLAY_NAME.equals(s))r.add(f.getName());
            else if(OpenableColumns.SIZE.equals(s))r.add(f.length());
            else r.add(null);
        }
        return c;
    }
    public Uri insert(Uri u,ContentValues v){throw new UnsupportedOperationException();}
    public int delete(Uri u,String w,String[] a){throw new UnsupportedOperationException();}
    public int update(Uri u,ContentValues v,String w,String[] a){throw new UnsupportedOperationException();}
}
