package com.blackengine.player;

import java.io.DataInputStream;
import java.io.DataOutputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.nio.channels.FileChannel;
import java.nio.channels.FileLock;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.LinkOption;
import java.nio.file.NoSuchFileException;
import java.nio.file.Path;
import java.nio.file.StandardCopyOption;
import java.nio.file.StandardOpenOption;
import java.nio.file.attribute.BasicFileAttributes;
import java.security.KeyFactory;
import java.security.PublicKey;
import java.security.spec.X509EncodedKeySpec;
import java.util.Arrays;
import java.util.Base64;
import java.util.concurrent.atomic.AtomicReference;

/** Android's bounded transport and durable admission for one BEPRES1 data cohort. */
final class PresentationFeed {
    private static final int HEAD_LIMIT = 512;
    private static final int RECORD_MAGIC = 0x42455052;
    private static final String P256_SPKI = "3059301306072a8648ce3d020106082a8648ce3d03010703420004";
    private static final int[] LIMIT = {1048576,1048576,4096};

    interface Fetch { byte[] get(String leaf, int limit) throws Exception; }

    static final class Cohort {
        final int version;
        final byte[] head, timeline, director, post;
        Cohort(int version, byte[] head, byte[][] data) {
            this.version=version; this.head=head;
            timeline=data[0]; director=data[1]; post=data[2];
        }
    }

    private final class Header {
        final int version;
        final int[] lengths=new int[3];
        final String[] digests=new String[3];

        Header(byte[] raw) throws Exception {
            if (raw.length==0 || raw.length>HEAD_LIMIT) throw new SecurityException("presentation head size");
            String value=new String(raw,StandardCharsets.US_ASCII);
            if (!value.matches(
                    "BEPRES1:"+channel+":[1-9][0-9]{0,9}(?::[1-9][0-9]{0,6}:[0-9a-f]{64}){3}:[A-Za-z0-9+/]{86}==")) {
                throw new SecurityException("invalid presentation head");
            }
            String[] fields=value.split(":");
            version=Integer.parseInt(fields[2]);
            for (int i=0;i<LIMIT.length;i++) {
                lengths[i]=Integer.parseInt(fields[3+2*i]);
                digests[i]=fields[4+2*i];
                if (lengths[i]>LIMIT[i]) throw new SecurityException("oversize presentation resource");
            }
            if (!UpdateManifest.verifyPrefix(key,application,raw,value.lastIndexOf(':'),fields[9])) {
                throw new SecurityException("presentation signature");
            }
        }

        void verify(int part, byte[] bytes) throws Exception {
            if (bytes.length!=lengths[part] || !digests[part].equals(UpdateManifest.sha256(bytes))) {
                throw new SecurityException("presentation resource integrity");
            }
        }
    }

    private final Path directory, receipt, lock;
    private final String application, channel;
    private final PublicKey key;
    private final AtomicReference<Cohort> pending=new AtomicReference<>();
    private volatile int floor;

    PresentationFeed(Path parent, String id, String channel, String publisher) throws Exception {
        if (id.length()>96 || !id.matches("[a-z][a-z0-9]{0,31}(?:\\.[a-z][a-z0-9]{0,31}){2,}") ||
                !channel.matches("[a-z][a-z0-9_-]{0,31}")) throw new SecurityException("presentation identity");
        byte[] spki=Base64.getDecoder().decode(publisher);
        if (spki.length!=91) throw new SecurityException("presentation key size");
        for (int i=0;i<P256_SPKI.length()/2;i++) {
            if ((spki[i]&255)!=Integer.parseInt(P256_SPKI.substring(2*i,2*i+2),16)) {
                throw new SecurityException("presentation key type");
            }
        }
        key=KeyFactory.getInstance("EC").generatePublic(new X509EncodedKeySpec(spki));
        application=id;
        this.channel=channel;
        // URL mirrors preserve the same rollback scope.
        String scope=UpdateManifest.sha256((id+"\n"+channel+"\n"+publisher).getBytes(StandardCharsets.US_ASCII));
        directory=parent.resolve("presentation-"+scope);
        Files.createDirectories(directory);
        if (!Files.isDirectory(directory,LinkOption.NOFOLLOW_LINKS)) throw new IOException("presentation directory");
        receipt=directory.resolve("accepted.bin");
        lock=directory.resolve("channel.lock");
    }

    Cohort restore() throws Exception {
        Cohort saved=readReceipt();
        if (saved!=null) floor=saved.version;
        return saved;
    }

    void refresh(Fetch source) throws Exception {
        if (pending.get()!=null) return;
        byte[] raw=source.get("presentation.txt",HEAD_LIMIT);
        Header head=new Header(raw);
        if (head.version<=floor) return;
        byte[][] data=new byte[LIMIT.length][];
        for (int i=0;i<data.length;i++) {
            data[i]=source.get(head.digests[i]+".bepres",head.lengths[i]);
            head.verify(i,data[i]);
        }
        pending.compareAndSet(null,new Cohort(head.version,raw,data));
    }

    Cohort offer() { return pending.get(); }

    void finish(Cohort candidate) { pending.compareAndSet(candidate,null); }

    // Only the game owner calls this, after successfully preparing a detached Wang candidate.
    void commit(Cohort candidate) throws Exception {
        if (pending.get()!=candidate || candidate.version<=floor) throw new SecurityException("stale presentation offer");
        try (FileChannel file=FileChannel.open(lock,StandardOpenOption.CREATE,StandardOpenOption.WRITE,
                 LinkOption.NOFOLLOW_LINKS); FileLock held=file.lock()) {
            if (!held.isValid()) throw new IOException("presentation channel lock");
            Cohort saved=readReceipt();
            if (saved!=null && candidate.version<=saved.version) throw new SecurityException("stale durable presentation");
            Path temp=Files.createTempFile(directory,"candidate-",".tmp");
            try {
                try (FileOutputStream fileOut=new FileOutputStream(temp.toFile()); DataOutputStream out=new DataOutputStream(fileOut)) {
                    out.writeInt(RECORD_MAGIC);
                    out.writeInt(candidate.head.length);
                    out.write(candidate.head); out.write(candidate.timeline); out.write(candidate.director); out.write(candidate.post);
                    out.flush(); fileOut.getFD().sync();
                }
                Files.move(temp,receipt,StandardCopyOption.ATOMIC_MOVE,StandardCopyOption.REPLACE_EXISTING);
            } finally { Files.deleteIfExists(temp); }
            floor=candidate.version;
        }
    }

    private Cohort readReceipt() throws Exception {
        final BasicFileAttributes info;
        try { info=Files.readAttributes(receipt,BasicFileAttributes.class,LinkOption.NOFOLLOW_LINKS); }
        catch (NoSuchFileException absent) { return null; }
        if (!info.isRegularFile()) throw new IOException("invalid presentation receipt");
        long size=info.size();
        if (size>8+HEAD_LIMIT+Arrays.stream(LIMIT).sum()) throw new IOException("oversize presentation receipt");
        try (DataInputStream in=new DataInputStream(Files.newInputStream(receipt,LinkOption.NOFOLLOW_LINKS))) {
            if (in.readInt()!=RECORD_MAGIC) throw new IOException("invalid presentation receipt format");
            int length=in.readInt();
            if (length<1 || length>HEAD_LIMIT) throw new IOException("presentation receipt head size");
            byte[] raw=new byte[length]; in.readFully(raw);
            Header head=new Header(raw);
            byte[][] files=new byte[LIMIT.length][];
            for (int i=0;i<files.length;i++) {
                files[i]=new byte[head.lengths[i]];
                in.readFully(files[i]);
                head.verify(i,files[i]);
            }
            if (in.read()!=-1) throw new IOException("trailing presentation receipt");
            return new Cohort(head.version,raw,files);
        }
    }
}
