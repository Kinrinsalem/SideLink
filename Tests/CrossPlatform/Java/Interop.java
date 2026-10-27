import app.sidelink.receiver.*;
import java.io.*;
import java.net.*;
import java.util.*;
public class Interop {
    static void check(boolean value){if(!value)throw new AssertionError();}
    public static void main(String[] args)throws Exception {
        if(args.length==0){
            check(Wire.normalize(" k7-m4 qx ").equals("K7M4QX"));
            System.out.println("KDF="+HexFormat.of().formatHex(Wire.key("K7M4QX")));
            ByteArrayOutputStream stream=new ByteArrayOutputStream();Wire.write(stream,3,new byte[]{1,2,3});check(Arrays.equals(Wire.read(new ByteArrayInputStream(stream.toByteArray())).payload,new byte[]{1,2,3}));
            for(byte[] bad:new byte[][]{{0,0,0,0},{0,64,0,1},{0,0,0,1,99},{0,0,0,2,4,1}}){try{Wire.read(new ByteArrayInputStream(bad));throw new AssertionError();}catch(IOException expected){}}
            check(Arrays.equals(Wire.annexB(new byte[]{0,0,0,2,101,42}),new byte[]{0,0,0,1,101,42}));
            for(byte[] bad:new byte[][]{{},{0},{0,0,0,0},{0,0,0,4,1}}){try{Wire.annexB(bad);throw new AssertionError();}catch(IOException expected){}}
            System.out.println("PASS Java framing, bounds, AVCC, code normalization");return;
        }
        try(ServerSocket listener=new ServerSocket(args.length>1?Integer.parseInt(args[1]):9847,1,InetAddress.getLoopbackAddress())){
            System.out.println("READY");System.out.flush();
            try(Socket socket=listener.accept()){
                var tls=PairingTls.accept(socket,Wire.key("K7M4QX"));
                Wire.write(tls.getOutputStream(),1,"{\"version\":2,\"name\":\"Java receiver\",\"width\":1280,\"height\":720}".getBytes("UTF-8"));
                while(true){var p=Wire.read(tls.getInputStream());if(p.kind==5){Wire.write(tls.getOutputStream(),6,new byte[0]);continue;}if(p.kind==7)break;Wire.write(tls.getOutputStream(),p.kind,p.payload);}
                System.out.println("PASS Java TLS exchange");
            }catch(IOException ex){if(args[0].equals("reject"))System.out.println("PASS wrong code rejected");else throw ex;}
        }
    }
}
