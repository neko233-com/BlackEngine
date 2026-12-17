package com.blackengine.player;

import java.io.File;
import java.io.FileOutputStream;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.time.LocalDate;
import java.time.format.DateTimeFormatter;
import java.util.Arrays;
import java.util.Comparator;
import java.util.regex.Pattern;

/** Single-writer file policy. One owner per application process, not per Activity. */
final class RollingLog {
    static final int LIMIT = 5 * 1024 * 1024;
    static final int ARCHIVES = 7;
    private static final Pattern OWNED = Pattern.compile("be-[0-9]{16}-[0-9]{8}-p[0-9]+\\.log");
    private final File directory;
    private final int pid;
    private LocalDate day;
    private File current;

    RollingLog(File directory, int pid) {
        this.directory = directory;
        this.pid = pid;
    }

    // Use a monotone per-directory sequence. DST or a backwards clock must
    // never cause an old file to be reopened or delete the newest session.
    private void rotate(LocalDate date) throws IOException {
        if ((!directory.isDirectory() && !directory.mkdirs()) || Files.isSymbolicLink(directory.toPath()))
            throw new IOException("log directory");
        File[] old = directory.listFiles(f -> OWNED.matcher(f.getName()).matches() &&
                f.isFile() && !Files.isSymbolicLink(f.toPath()));
        if (old == null) throw new IOException("log listing");
        Arrays.sort(old, Comparator.comparing(File::getName));
        long next = old.length == 0 ? 1 : Long.parseLong(old[old.length-1].getName().substring(3,19)) + 1;
        if (next > 9999999999999999L) throw new IOException("log sequence");
        String seq = Long.toString(next);
        File file = new File(directory, "be-" + "0000000000000000".substring(seq.length()) + seq +
                "-" + date.format(DateTimeFormatter.BASIC_ISO_DATE) + "-p" + pid + ".log");
        if (!file.createNewFile()) throw new IOException("log collision");
        try {
            for (int i=0; i<old.length-ARCHIVES; ++i) Files.delete(old[i].toPath());
        } catch (IOException e) {
            Files.deleteIfExists(file.toPath());
            throw e;
        }
        current = file;
        day = date;
    }

    void append(LocalDate date, String line) throws IOException {
        byte[] bytes = (line + "\n").getBytes(StandardCharsets.UTF_8);
        if (bytes.length > LIMIT) throw new IOException("oversize log entry");
        if (!date.equals(day) || !current.isFile() || current.length() > LIMIT - bytes.length)
            rotate(date);
        if (Files.isSymbolicLink(current.toPath())) throw new IOException("linked log");
        try (FileOutputStream output = new FileOutputStream(current, true)) {
            output.write(bytes);
        }
    }
}
