package com.clicklive.personal;

public class TransportChecks {
    static void check(boolean condition){ if(!condition) throw new AssertionError(); }
    public static void main(String[] args){
        for(int rate:new int[]{44100,48000}) for(int tone=0;tone<3;tone++){
            Transport t=new Transport(rate);
            t.set(137,4,tone,70,false);
            float[] frame=new float[1];
            int prior=0,clicks=0;
            float peak=0;
            for(int n=0;n<rate*12;n++){
                t.render(frame);
                peak=Math.max(peak,Math.abs(frame[0]));
                if(t.position!=prior){
                    check(n==(long)Math.ceil(clicks*60.0*rate/137));
                    check(t.position==64+clicks%4+1);
                    clicks++;
                    prior=t.position;
                }
            }
            check(peak>0.1f && peak<=1 && clicks==28);
        }
        Transport t=new Transport(48000);
        t.set(120,4,0,50,false);
        t.render(new float[24000]);
        check(t.position==65);
        t.set(120,2,0,50,true);
        t.render(new float[72000]);
        check(t.position==68);
        t.render(new float[72000]);
        check(t.position==33);
        t.render(new float[1]);
        check(t.position==34);
        System.out.println("Reloj de muestras Android OK");
    }
}
