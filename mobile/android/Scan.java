package com.clicklive.personal;

import android.Manifest;
import android.app.Activity;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.hardware.Camera;
import android.os.Bundle;
import android.view.*;
import android.widget.*;
import com.google.zxing.*;
import com.google.zxing.common.HybridBinarizer;
import com.google.zxing.qrcode.QRCodeReader;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

// Camera frames stay in memory. Only decoded text returns to the local frontend.
@SuppressWarnings("deprecation")
public final class Scan extends Activity implements SurfaceHolder.Callback {
    private final ExecutorService worker = Executors.newSingleThreadExecutor();
    private SurfaceHolder surface;
    private Camera camera;
    private boolean active;

    @Override public void onCreate(Bundle state) {
        super.onCreate(state);
        FrameLayout root = new FrameLayout(this);
        SurfaceView preview = new SurfaceView(this);
        preview.getHolder().addCallback(this);
        root.addView(preview);
        Button cancel = new Button(this);
        cancel.setText("Apuntá al QR de ClickLive · Cancelar");
        cancel.setOnClickListener(v -> finish());
        root.addView(cancel, new FrameLayout.LayoutParams(-1,-2,Gravity.CENTER_HORIZONTAL|Gravity.BOTTOM));
        setContentView(root);
        if (!allowed()) requestPermissions(new String[]{Manifest.permission.CAMERA},1);
    }
    private boolean allowed() {
        return checkSelfPermission(Manifest.permission.CAMERA)==PackageManager.PERMISSION_GRANTED;
    }
    @Override public void onRequestPermissionsResult(int code,String[] permissions,int[] grants) {
        super.onRequestPermissionsResult(code,permissions,grants);
        if (!allowed()) fail(); else start();
    }
    private void fail() {
        setResult(RESULT_CANCELED,new Intent().putExtra("message","No se pudo usar la cámara. Revisá el permiso o ingresá la dirección."));
        finish();
    }
    private void start() {
        if (!active || surface==null || camera!=null || !allowed() || isFinishing()) return;
        try {
            camera=Camera.open();
            Camera.Parameters params=camera.getParameters();
            if (params.getSupportedFocusModes().contains(Camera.Parameters.FOCUS_MODE_CONTINUOUS_PICTURE))
                params.setFocusMode(Camera.Parameters.FOCUS_MODE_CONTINUOUS_PICTURE);
            camera.setParameters(params);
            camera.setDisplayOrientation(90);
            camera.setPreviewDisplay(surface);
            camera.startPreview();
            read(camera);
        } catch(Exception e) { closeCamera(); fail(); }
    }
    private void read(Camera source) {
        source.setOneShotPreviewCallback((frame,cam)->{
            if(cam!=camera || frame==null)return;
            Camera.Size size=cam.getParameters().getPreviewSize();
            worker.execute(()->{
                try {
                    PlanarYUVLuminanceSource pixels=new PlanarYUVLuminanceSource(frame,size.width,size.height,0,0,size.width,size.height,false);
                    String url=new QRCodeReader().decode(new BinaryBitmap(new HybridBinarizer(pixels))).getText();
                    runOnUiThread(()->{
                        if(camera!=cam)return;
                        setResult(RESULT_OK,new Intent().putExtra("url",url));
                        finish();
                    });
                } catch(ReaderException | RuntimeException e) {
                    runOnUiThread(()->{if(camera==cam)read(cam);});
                }
            });
        });
    }
    private void closeCamera() {
        Camera old=camera;
        camera=null;
        if(old!=null)old.release();
    }
    @Override protected void onResume(){super.onResume();active=true;start();}
    @Override protected void onPause(){active=false;closeCamera();super.onPause();}
    @Override protected void onDestroy(){worker.shutdownNow();super.onDestroy();}
    public void surfaceCreated(SurfaceHolder holder){surface=holder;start();}
    public void surfaceChanged(SurfaceHolder holder,int format,int width,int height){}
    public void surfaceDestroyed(SurfaceHolder holder){surface=null;closeCamera();}
}
