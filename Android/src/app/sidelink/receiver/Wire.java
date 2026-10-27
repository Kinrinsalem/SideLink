package app.sidelink.receiver;

import java.io.*;
import java.nio.charset.StandardCharsets;
import java.security.SecureRandom;
import javax.crypto.SecretKeyFactory;
import javax.crypto.spec.PBEKeySpec;

/** Protocol 2, shared with the shipping Swift apps. No Android dependencies. */
public final class Wire {
    public static final int PORT=9847, MAX=4*1024*1024;
    public static final String ALPHABET="ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
    public static final byte[] IDENTITY="SideLink-v2".getBytes(StandardCharsets.UTF_8);
    public static String normalize(String text) {
        String value=text.replaceAll("[\\s-]", "").toUpperCase(java.util.Locale.ROOT);
        if(value.length()!=6) throw new IllegalArgumentException("Enter the six-character code.");
        for(char c:value.toCharArray()) if(ALPHABET.indexOf(c)<0) throw new IllegalArgumentException("Check the pairing code.");
        return value;
    }
    public static byte[] key(String code) throws Exception {
        PBEKeySpec spec=new PBEKeySpec(normalize(code).toCharArray(),"SideLink-pairing-v2".getBytes(StandardCharsets.UTF_8),200000,256);
        try { return SecretKeyFactory.getInstance("PBKDF2WithHmacSHA256").generateSecret(spec).getEncoded(); }
        finally { spec.clearPassword(); }
    }
    public static String newCode() {
        SecureRandom random=new SecureRandom(); StringBuilder result=new StringBuilder();
        for(int i=0;i<6;i++) result.append(ALPHABET.charAt(random.nextInt(32)));
        return result.toString();
    }
    public static final class Packet {
        public final int kind; public final byte[] payload;
        public Packet(int k,byte[] p){kind=k;payload=p;}
    }
    public static Packet read(InputStream input) throws IOException {
        DataInputStream in=new DataInputStream(input);int length=in.readInt();
        if(length<1||length>MAX) throw new IOException("Invalid packet length");
        int kind=in.readUnsignedByte();
        if(kind<1||kind>7||(kind!=3&&length-1>32768)) throw new IOException("Invalid packet kind or control length");
        byte[] payload=new byte[length-1];in.readFully(payload);
        if(kind>=4&&payload.length!=0) throw new IOException("Control message must be empty");
        return new Packet(kind,payload);
    }
    public static void write(OutputStream stream,int kind,byte[] payload) throws IOException {
        if(kind<1||kind>7||payload.length>=MAX||(kind!=3&&payload.length>32768)) throw new IOException("Invalid outgoing packet");
        synchronized(stream){DataOutputStream out=new DataOutputStream(stream);out.writeInt(payload.length+1);out.writeByte(kind);out.write(payload);out.flush();}
    }
    public static byte[] annexB(byte[] avcc) throws IOException {
        ByteArrayOutputStream out=new ByteArrayOutputStream(avcc.length);DataInputStream in=new DataInputStream(new ByteArrayInputStream(avcc));
        while(in.available()>0){if(in.available()<4)throw new IOException("Truncated NAL");int n=in.readInt();if(n<1||n>in.available())throw new IOException("Invalid NAL");out.write(new byte[]{0,0,0,1});byte[] nal=new byte[n];in.readFully(nal);out.write(nal);}
        if(out.size()==0)throw new IOException("Empty frame");return out.toByteArray();
    }
}
