package com.clicklive.personal;

import android.app.Activity;
import android.content.Intent;
import android.graphics.Insets;
import android.os.Bundle;
import android.os.Build;
import android.util.AtomicFile;
import android.view.WindowInsets;
import android.webkit.*;
import android.widget.FrameLayout;
import java.io.*;
import java.nio.charset.StandardCharsets;
import org.json.*;
import com.neovisionaries.ws.client.*;

public final class Main extends Activity {
    private static final String PAGE="file:///android_asset/index.html";
    private WebView web;
    private Player player;
    private AtomicFile library;
    private String exporting;
    boolean active;

    @Override public void onCreate(Bundle bundle) {
        super.onCreate(bundle);
        library=new AtomicFile(new File(getFilesDir(),"personal.json"));
        player=new Player(this);
        web=new WebView(this);
        web.setBackgroundColor(0xff101214);
        WebSettings settings=web.getSettings();
        settings.setJavaScriptEnabled(true);
        settings.setDomStorageEnabled(true);
        settings.setAllowFileAccess(false);
        settings.setAllowContentAccess(false);
        settings.setBlockNetworkLoads(true);
        web.setWebChromeClient(new WebChromeClient());
        web.setWebViewClient(new WebViewClient() {
            public boolean shouldOverrideUrlLoading(WebView view, WebResourceRequest request) {
                return !PAGE.equals(request.getUrl().buildUpon().fragment(null).build().toString());
            }
            public boolean onRenderProcessGone(WebView view, RenderProcessGoneDetail detail) {
                player.stop("");
                recreate();
                return true;
            }
        });
        web.addJavascriptInterface(new Object() {
            @JavascriptInterface public void postMessage(String json) {
                runOnUiThread(() -> { if(!isDestroyed()) receive(json); });
            }
        },"ClickLive");
        FrameLayout root=new FrameLayout(this);
        root.setBackgroundColor(0xff101214);
        root.addView(web);
        if(Build.VERSION.SDK_INT>=35) root.setOnApplyWindowInsetsListener((v,insets) -> {
            Insets safe=insets.getInsets(WindowInsets.Type.systemBars()|WindowInsets.Type.displayCutout()|WindowInsets.Type.ime());
            v.setPadding(safe.left,safe.top,safe.right,safe.bottom);
            return insets;
        });
        setContentView(root);
        web.loadUrl(PAGE);
    }

    void emit(String type,Object... fields) {
        try {
            JSONObject event=new JSONObject().put("type",type);
            for(int i=0;i<fields.length;i+=2) event.put((String)fields[i],fields[i+1]);
            web.evaluateJavascript("window.clickLiveReceive && window.clickLiveReceive("+event+")",null);
        } catch(JSONException e) { throw new IllegalStateException(e); }
    }
    private static void write(AtomicFile file,byte[] bytes) throws IOException {
        FileOutputStream out=file.startWrite();
        try {out.write(bytes);file.finishWrite(out);}
        catch(IOException e){file.failWrite(out);throw e;}
    }
    private WebSocket remote;
    private String connection;
    private void disconnect() {
        WebSocket old = remote;
        remote = null;
        if (old != null) old.disconnect();
    }
    private void connect(String origin, String id) {
        player.stop("");
        disconnect();
        connection = id;
        try {
            if (!origin.startsWith("https://")) throw new IOException();
            remote = new WebSocketFactory().setConnectionTimeout(9000)
                .createSocket("wss://" + origin.substring(8) + "/ws")
                .addHeader("Origin", origin).addListener(new WebSocketAdapter() {
                    private void event(WebSocket ws, String kind, String text) {
                        runOnUiThread(() -> {
                            if (remote != ws) return;
                            if (kind.equals("close")) remote = null;
                            emit("remote", "session", id, "event", kind, "text", text);
                        });
                    }
                    @Override public void onConnected(WebSocket ws, java.util.Map<String,java.util.List<String>> headers) {
                        event(ws, "open", "");
                    }
                    @Override public void onTextMessage(WebSocket ws, String text) { event(ws, "message", text); }
                    @Override public void onConnectError(WebSocket ws, WebSocketException e) { event(ws, "close", ""); }
                    @Override public void onDisconnected(WebSocket ws, WebSocketFrame a, WebSocketFrame b, boolean server) {
                        event(ws, "close", "");
                    }
                });
            remote.connectAsynchronously();
        } catch (Exception e) {
            disconnect();
            emit("remote", "session", id, "event", "close");
        }
    }

    private void receive(String text) {
        String type="";
        try {
            JSONObject c=new JSONObject(text);
            if(c.getInt("v")!=1)return;
            type=c.getString("type");
            switch(type){
                case "scan":
                    if (active) startActivityForResult(new Intent(this, Scan.class), 3);
                    break;
                case "connect": connect(c.getString("origin"), c.getString("session")); break;
                case "network":
                    if (remote != null && c.getString("session").equals(connection)) remote.sendText(c.getString("text"));
                    break;
                case "disconnect": disconnect(); break;
                case "open":
                    disconnect();
                    player.stop("");
                    emit("loaded","json",library.getBaseFile().exists()?new String(library.readFully(),StandardCharsets.UTF_8):"");
                    break;
                case "save":
                    if(c.optBoolean("backup") && library.getBaseFile().exists())
                        write(new AtomicFile(new File(getFilesDir(),"before-import.json")),library.readFully());
                    write(library,c.getString("json").getBytes(StandardCharsets.UTF_8));
                    emit("saved","ok",true);
                    break;
                case "output": player.choose(); break;
                case "start": case "update": player.command(c,type.equals("start")); break;
                case "stop": player.stop(""); break;
                case "export":
                    exporting=c.getString("json");
                    startActivityForResult(new Intent(Intent.ACTION_CREATE_DOCUMENT)
                        .addCategory(Intent.CATEGORY_OPENABLE).setType("application/json")
                        .putExtra(Intent.EXTRA_TITLE,"ClickLive.json"),1);
                    break;
                case "pick":
                    if(!player.running()) startActivityForResult(new Intent(Intent.ACTION_OPEN_DOCUMENT)
                        .addCategory(Intent.CATEGORY_OPENABLE).setType("*/*"),2);
                    break;
            }
        } catch(Exception e) {
            if(type.equals("save"))emit("saved","ok",false);
            else emit("error","message","No se pudo abrir o guardar la biblioteca.");
        }
    }
    @Override protected void onActivityResult(int code,int result,Intent intent) {
        super.onActivityResult(code,result,intent);
        if(code==3){
            if(intent!=null)emit("qr","url",intent.getStringExtra("url"),"message",intent.getStringExtra("message"));
            return;
        }
        if(result!=RESULT_OK || intent==null || intent.getData()==null)return;
        try {
            if(code==1){
                try(OutputStream out=getContentResolver().openOutputStream(intent.getData(),"wt")){
                    out.write(exporting.getBytes(StandardCharsets.UTF_8));
                }
            }else if(code==2){
                try(InputStream in=getContentResolver().openInputStream(intent.getData())){
                    ByteArrayOutputStream bytes=new ByteArrayOutputStream();
                    byte[] buffer=new byte[8192];
                    for(int n;(n=in.read(buffer))!=-1;){
                        if(bytes.size()+n>1048576)throw new IOException();
                        bytes.write(buffer,0,n);
                    }
                    emit("incoming","json",bytes.toString("UTF-8"));
                }
            }
        } catch(Exception e){emit("error","message","No se pudo leer o guardar el archivo. Usá JSON de hasta 1 MB.");}
        finally {exporting=null;}
    }
    @Override protected void onResume(){super.onResume();active=true;}
    @Override protected void onPause(){active=false;player.stop("");super.onPause();}
    @Override protected void onDestroy(){disconnect();player.close();web.destroy();super.onDestroy();}
    @Override public void onBackPressed(){
        if(web.canGoBack()) web.goBack(); else super.onBackPressed();
    }
}
