package app.sidelink.receiver;
import android.media.*;
import android.view.Surface;
import android.util.Base64;
import org.json.JSONObject;
import java.nio.ByteBuffer;
import java.util.Arrays;

final class VideoDecoder implements AutoCloseable {
    private final Surface surface;private MediaCodec codec;private byte[] previousSps,previousPps;private int width,height;private long timestamp;private Thread outputThread;private volatile boolean draining;private volatile Exception outputError;private final Runnable onPresented;
    VideoDecoder(Surface s,Runnable presented){surface=s;onPresented=presented;}
    void configure(byte[] json) throws Exception {
        JSONObject f=new JSONObject(new String(json,java.nio.charset.StandardCharsets.UTF_8));
        int w=f.getInt("width"),h=f.getInt("height");byte[] sps=Base64.decode(f.getString("sps"),Base64.DEFAULT),pps=Base64.decode(f.getString("pps"),Base64.DEFAULT);
        if(w<320||w>4096||h<320||h>4096||sps.length<1||sps.length>=4096||pps.length<1||pps.length>=4096)throw new Exception("Invalid video format");
        if(codec!=null&&w==width&&h==height&&Arrays.equals(sps,previousSps)&&Arrays.equals(pps,previousPps))return;
        close();width=w;height=h;previousSps=sps;previousPps=pps;
        MediaFormat format=MediaFormat.createVideoFormat("video/avc",w,h);
        format.setByteBuffer("csd-0",prefixed(sps));format.setByteBuffer("csd-1",prefixed(pps));
        format.setInteger(MediaFormat.KEY_MAX_INPUT_SIZE,Wire.MAX);
        if(android.os.Build.VERSION.SDK_INT>=30)format.setInteger("low-latency",1);
        codec=MediaCodec.createDecoderByType("video/avc");codec.configure(format,surface,null,0);codec.start();timestamp=0;outputError=null;draining=true;
        final MediaCodec active=codec;
        outputThread=new Thread(()->{
            MediaCodec.BufferInfo info=new MediaCodec.BufferInfo();boolean presented=false;
            try{while(draining){int index=active.dequeueOutputBuffer(info,10000);if(index>=0){active.releaseOutputBuffer(index,true);if(!presented){presented=true;onPresented.run();}}}}
            catch(Exception ex){if(draining)outputError=ex;}
        },"SideLink decoder output");outputThread.start();
    }
    private ByteBuffer prefixed(byte[] data){ByteBuffer b=ByteBuffer.allocate(data.length+4);b.putInt(1).put(data).flip();return b;}
    void frame(byte[] avcc) throws Exception {
        if(outputError!=null)throw outputError;
        if(codec==null)throw new Exception("Video arrived before format");
        byte[] frame=Wire.annexB(avcc);int index=codec.dequeueInputBuffer(500000);
        if(index<0)throw new Exception("Decoder is not accepting frames. Try Compatibility quality.");
        ByteBuffer buffer=codec.getInputBuffer(index);if(buffer==null||buffer.capacity()<frame.length)throw new Exception("Frame exceeds decoder capacity");
        buffer.clear();buffer.put(frame);codec.queueInputBuffer(index,0,frame.length,timestamp+=16667,0);
    }
    public void close(){draining=false;if(outputThread!=null){try{outputThread.join();}catch(InterruptedException ex){Thread.currentThread().interrupt();}outputThread=null;}if(codec!=null){try{codec.stop();}catch(Exception ignored){}codec.release();codec=null;}}
}
