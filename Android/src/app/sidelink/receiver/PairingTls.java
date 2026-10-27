package app.sidelink.receiver;
import java.io.*;
import java.net.Socket;
import java.security.MessageDigest;
import java.security.SecureRandom;
import org.bouncycastle.tls.*;
import org.bouncycastle.tls.crypto.impl.bc.BcTlsCrypto;

/** ECDHE-PSK only. Never falls back to plaintext, certificates, or plain PSK. */
public final class PairingTls {
    public static TlsServerProtocol accept(Socket socket,byte[] key) throws IOException {
        socket.setSoTimeout(10000);socket.setTcpNoDelay(true);
        TlsServerProtocol protocol=new TlsServerProtocol(socket.getInputStream(),socket.getOutputStream());
        java.util.Timer deadline=new java.util.Timer(true);
        deadline.schedule(new java.util.TimerTask(){public void run(){try{socket.close();}catch(IOException ignored){}}},10000);
        try { protocol.accept(new PSKTlsServer(new BcTlsCrypto(new SecureRandom()),new TlsPSKIdentityManager(){
            public byte[] getHint(){return null;}
            public byte[] getPSK(byte[] identity){return MessageDigest.isEqual(identity,Wire.IDENTITY)?key.clone():null;}
        }){
            public java.util.Hashtable getServerExtensions() throws IOException {
                java.util.Hashtable extensions=super.getServerExtensions();
                // ECDHE-PSK has no certificate or stapled OCSP response. Apple's TLS
                // parser rejects a certificate-status extension on this handshake.
                extensions.remove(Integer.valueOf(ExtensionType.status_request));
                extensions.remove(Integer.valueOf(ExtensionType.status_request_v2));
                return extensions;
            }
            protected ProtocolVersion[] getSupportedVersions(){return new ProtocolVersion[]{ProtocolVersion.TLSv12};}
            protected int[] getSupportedCipherSuites(){return new int[]{CipherSuite.TLS_ECDHE_PSK_WITH_CHACHA20_POLY1305_SHA256};}
        });
        } finally {deadline.cancel();}
        socket.setSoTimeout(15000);return protocol;
    }
}
