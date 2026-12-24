package app.sidelink.receiver;
import android.content.Context;
import android.net.nsd.*;
import android.os.Build;
import android.view.Surface;
import org.json.JSONObject;
import java.net.*;
import java.io.*;
import java.util.concurrent.atomic.AtomicBoolean;
import org.bouncycastle.tls.TlsServerProtocol;

final class Receiver implements AutoCloseable {
    interface Events{void state(String title,String detail);void code(String code);void video(boolean visible);void stopped();}
    private final Context context;private final Surface surface;private final Events events;private final int width,height;
    private final AtomicBoolean running=new AtomicBoolean();private volatile ServerSocket listener;private volatile Socket peer;private NsdManager nsd;private NsdManager.RegistrationListener registration;
    private String code;private byte[] key;private long expires;private int attempts;
    Receiver(Context c,Surface s,int w,int h,String initialCode,Events e){context=c;surface=s;width=w;height=h;code=initialCode;events=e;}
    void start(){if(!running.compareAndSet(false,true))return;new Thread(this::serve,"SideLink receiver").start();}
    private void rotate() throws Exception {code=Wire.newCode();key=Wire.key(code);expires=System.nanoTime()+300_000_000_000L;attempts=0;events.code(code);}
    private void serve(){
        try{
            key=Wire.key(code);expires=System.nanoTime()+300_000_000_000L;attempts=0;events.code(code);if(!running.get())return;ServerSocket server=new ServerSocket();listener=server;server.setReuseAddress(true);server.bind(new InetSocketAddress(Wire.PORT));server.setSoTimeout(1000);
            if(!running.get()){server.close();return;}advertise();
            events.state("Ready for your computer",addresses());
            while(running.get()){
                if(System.nanoTime()>=expires||attempts>=5)rotate();
                Socket socket;try{socket=server.accept();}catch(SocketTimeoutException timeout){continue;}
                peer=socket;if(!running.get()){socket.close();break;}attempts++;
                boolean paired=false;
                try(Socket owned=socket;VideoDecoder decoder=new VideoDecoder(surface,()->events.video(true))){
                    events.state("Pairing…","Checking the six-character code.");
                    TlsServerProtocol tls=PairingTls.accept(socket,key);
                    paired=true;
                    JSONObject hello=new JSONObject().put("version",2).put("name",Build.MODEL).put("width",width).put("height",height);
                    OutputStream out=tls.getOutputStream();Wire.write(out,1,hello.toString().getBytes("UTF-8"));
                    events.state("Connected securely","Waiting for your extended desktop…");
                    java.util.concurrent.atomic.AtomicLong lastPacket=new java.util.concurrent.atomic.AtomicLong(System.nanoTime());
                    java.util.Timer watchdog=new java.util.Timer(true);
                    watchdog.scheduleAtFixedRate(new java.util.TimerTask(){public void run(){if(System.nanoTime()-lastPacket.get()>15_000_000_000L){try{owned.close();}catch(IOException ignored){}}}},1000,1000);
                    try { session: while(running.get()){
                        Wire.Packet p=Wire.read(tls.getInputStream());lastPacket.set(System.nanoTime());
                        switch(p.kind){
                            case 2:decoder.configure(p.payload);break;
                            case 3:decoder.frame(p.payload);Wire.write(out,4,new byte[0]);break;
                            case 5:Wire.write(out,6,new byte[0]);break;
                            case 6:break;
                            case 7:break session;
                            default:throw new IOException("Unexpected host message");
                        }
                    }} finally {watchdog.cancel();}
                    if(running.get())events.state("Ready to reconnect",addresses());
                }catch(Exception ex){
                    if(running.get()){
                        String message;
                        if(ex instanceof SocketTimeoutException)message="The computer stopped responding. Check the connection.";
                        else if(!paired)message="Pairing failed. Check the current code and try again.";
                        else message="Connection ended. Reconnect from your computer.";
                        events.state("Ready to reconnect",message);
                    }
                }
                finally{peer=null;events.video(false);}
            }
        }catch(Exception ex){if(running.get())events.state("Couldn’t start receiving",ex.getMessage()==null?"Check Local Network permission and retry.":ex.getMessage());}
        finally{close();events.stopped();}
    }
    private void advertise(){
        nsd=(NsdManager)context.getSystemService(Context.NSD_SERVICE);NsdServiceInfo info=new NsdServiceInfo();info.setServiceName("SideLink · "+Build.MODEL);info.setServiceType("_sidelink._tcp.");info.setPort(Wire.PORT);
        registration=new NsdManager.RegistrationListener(){public void onServiceRegistered(NsdServiceInfo i){}public void onServiceUnregistered(NsdServiceInfo i){}public void onRegistrationFailed(NsdServiceInfo i,int e){events.state("Ready using IP address",addresses());}public void onUnregistrationFailed(NsdServiceInfo i,int e){}};
        nsd.registerService(info,NsdManager.PROTOCOL_DNS_SD,registration);
    }
    static String addresses(){
        StringBuilder addresses=new StringBuilder();try{java.util.Enumeration<NetworkInterface> interfaces=NetworkInterface.getNetworkInterfaces();while(interfaces.hasMoreElements()){NetworkInterface i=interfaces.nextElement();if(!i.isUp()||i.isLoopback())continue;java.util.Enumeration<InetAddress> list=i.getInetAddresses();while(list.hasMoreElements()){InetAddress a=list.nextElement();if(a instanceof Inet4Address&&!a.isLoopbackAddress()){if(addresses.length()>0)addresses.append(" · ");addresses.append(a.getHostAddress());}}}}catch(Exception ignored){}
        return addresses.length()>0?"IP address: "+addresses:"Connect this tablet to the same Wi-Fi as your computer.";
    }
    public void close(){running.set(false);try{if(listener!=null)listener.close();}catch(Exception ignored){}try{if(peer!=null)peer.close();}catch(Exception ignored){}if(nsd!=null&&registration!=null){try{nsd.unregisterService(registration);}catch(Exception ignored){}registration=null;}}
}
