package com.clicklive.personal;

import android.app.AlertDialog;
import android.content.*;
import android.media.*;
import android.os.*;
import android.view.WindowManager;
import java.util.ArrayList;
import org.json.*;

final class Player {
    private final Main main;
    private final AudioManager audio;
    private final Handler ui = new Handler(Looper.getMainLooper());
    private final AudioAttributes attributes = new AudioAttributes.Builder()
        .setUsage(AudioAttributes.USAGE_MEDIA).setContentType(AudioAttributes.CONTENT_TYPE_MUSIC).build();
    private final AudioFocusRequest focus;
    private AudioDeviceInfo selected;
    private volatile AudioTrack track;
    private Transport clock;
    private boolean needsOutput;
    private int previous;

    private final BroadcastReceiver noisy = new BroadcastReceiver() {
        public void onReceive(Context c, Intent i) { if (track != null) lost(); }
    };
    private final AudioDeviceCallback devices = new AudioDeviceCallback() {
        public void onAudioDevicesRemoved(AudioDeviceInfo[] removed) {
            for (AudioDeviceInfo d : removed)
                if (selected != null && d.getId() == selected.getId()) lost();
        }
    };

    Player(Main activity) {
        main = activity;
        audio = main.getSystemService(AudioManager.class);
        focus = new AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN)
            .setAudioAttributes(attributes).setWillPauseWhenDucked(true)
            .setOnAudioFocusChangeListener(change -> { if (change < 0 && track != null) stop("Audio interrumpido."); }, ui).build();
        audio.registerAudioDeviceCallback(devices, ui);
        main.registerReceiver(noisy, new IntentFilter(AudioManager.ACTION_AUDIO_BECOMING_NOISY));
    }

    void choose() {
        if (track != null) return;
        ArrayList<AudioDeviceInfo> outputs = new ArrayList<>();
        ArrayList<String> names = new ArrayList<>();
        for (AudioDeviceInfo d : audio.getDevices(AudioManager.GET_DEVICES_OUTPUTS)) {
            String name;
            switch(d.getType()) {
              case AudioDeviceInfo.TYPE_BUILTIN_SPEAKER: name="Altavoz del celular"; break;
              case AudioDeviceInfo.TYPE_WIRED_HEADPHONES:
              case AudioDeviceInfo.TYPE_WIRED_HEADSET: name="Auriculares"; break;
              case AudioDeviceInfo.TYPE_BLUETOOTH_A2DP:
              case AudioDeviceInfo.TYPE_BLE_HEADSET:
              case AudioDeviceInfo.TYPE_BLE_SPEAKER: name="Bluetooth · " + d.getProductName(); break;
              case AudioDeviceInfo.TYPE_USB_HEADSET:
              case AudioDeviceInfo.TYPE_USB_DEVICE:
              case AudioDeviceInfo.TYPE_USB_ACCESSORY: name="USB · " + d.getProductName(); break;
              case AudioDeviceInfo.TYPE_HDMI: name="HDMI"; break;
              default: continue;
            }
            outputs.add(d);
            names.add(name);
        }
        new AlertDialog.Builder(main).setTitle("Salida de audio")
            .setItems(names.toArray(new String[0]), (dialog,i) -> {
                selected=outputs.get(i);
                needsOutput=false;
                status("");
            }).setNegativeButton("Cancelar",null).show();
    }

    private void status(String message) {
        main.emit("status","playing",track!=null,"ready",!needsOutput,"message",message);
    }

    private void lost() {
        selected=null;
        needsOutput=true;
        stop("Cambió la salida. Elegí dónde escuchar el click.");
    }

    private void configure(Transport t, JSONObject c) throws JSONException {
        t.set(c.getInt("bpm"),c.getInt("beats"),c.getInt("sound"),c.getInt("volume"),c.getBoolean("dotted"));
    }

    void command(JSONObject c, boolean start) throws JSONException {
        if (track!=null) { configure(clock,c); return; }
        if (!start || needsOutput || !main.active) return;
        if (audio.requestAudioFocus(focus) != AudioManager.AUDIOFOCUS_REQUEST_GRANTED) {
            status("El audio está ocupado. Volvé a iniciar."); return;
        }
        try {
            int rate=AudioTrack.getNativeOutputSampleRate(AudioManager.STREAM_MUSIC);
            int mask=AudioFormat.CHANNEL_OUT_MONO, encoding=AudioFormat.ENCODING_PCM_FLOAT;
            int min=AudioTrack.getMinBufferSize(rate,mask,encoding);
            if (min<=0) throw new IllegalStateException();
            AudioFormat format=new AudioFormat.Builder().setSampleRate(rate).setChannelMask(mask).setEncoding(encoding).build();
            Transport transport=new Transport(rate);
            configure(transport,c);
            clock=transport;
            AudioTrack output=new AudioTrack.Builder().setAudioAttributes(attributes).setAudioFormat(format)
                .setBufferSizeInBytes(Math.max(min,2048)).setTransferMode(AudioTrack.MODE_STREAM).build();
            track=output;
            if (selected!=null && !output.setPreferredDevice(selected)) { lost(); return; }
            output.addOnRoutingChangedListener((AudioRouting.OnRoutingChangedListener) route -> {
                if (track==output) checkRoute(output);
            },ui);
            output.play();
            if (!checkRoute(output)) return;
            main.getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
            status("");
            ui.post(poll);
            new Thread(() -> write(output,transport),"ClickLive").start();
        } catch (RuntimeException e) { lost(); }
    }

    private boolean checkRoute(AudioTrack output) {
        AudioDeviceInfo actual=output.getRoutedDevice();
        if (actual==null || (selected!=null && selected.getId()!=actual.getId())) { lost(); return false; }
        selected=actual;
        return true;
    }

    private void write(AudioTrack output, Transport transport) {
        android.os.Process.setThreadPriority(android.os.Process.THREAD_PRIORITY_AUDIO);
        float[] buffer=new float[256];
        try {
            while (track==output) {
                transport.render(buffer);
                int pos=0;
                while (pos<buffer.length && track==output) {
                    int written=output.write(buffer,pos,buffer.length-pos,AudioTrack.WRITE_BLOCKING);
                    if (written<=0) throw new IllegalStateException();
                    pos+=written;
                }
            }
        } catch (RuntimeException e) { ui.post(() -> { if (track==output) lost(); }); }
    }

    private final Runnable poll = new Runnable() {
        public void run() {
            if (track==null) return;
            int pos=clock.position;
            if (pos!=previous) {
                previous=pos;
                main.emit("beat","beat",pos%16,"activeBeats",pos/16);
            }
            ui.postDelayed(this,33);
        }
    };

    boolean running() { return track!=null; }
    void stop(String message) {
        AudioTrack old=track;
        track=null;
        ui.removeCallbacks(poll);
        if (old!=null) {
            try { old.pause(); old.flush(); } catch (IllegalStateException ignored) {}
            old.release();
        }
        audio.abandonAudioFocusRequest(focus);
        clock=null;
        previous=0;
        main.getWindow().clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        status(message);
    }
    void close() {
        stop("");
        audio.unregisterAudioDeviceCallback(devices);
        main.unregisterReceiver(noisy);
    }
}
