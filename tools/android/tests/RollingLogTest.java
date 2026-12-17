package com.blackengine.player;

import java.io.File;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.time.LocalDate;
import java.util.Arrays;
import java.util.Comparator;

public final class RollingLogTest {
    static void check(boolean ok) {
        if (!ok) throw new AssertionError("rolling log invariant");
    }
    static File[] files(File dir) {
        File[] rows = dir.listFiles(f -> f.getName().startsWith("be-"));
        if (rows == null) throw new AssertionError("log listing");
        Arrays.sort(rows,Comparator.comparing(File::getName));
        return rows;
    }
    static String run(File dir) throws IOException {
        check(dir.mkdir());
        File untouched = new File(dir,"other.log");
        check(untouched.createNewFile());
        RollingLog log = new RollingLog(dir,11);
        LocalDate day = LocalDate.of(2026,12,31);
        StringBuilder line = new StringBuilder();
        for (int i=0;i<1706;++i) line.append('米');
        line.append('x'); // 5119 UTF-8 bytes, plus newline.
        for (int i=0;i<1024;++i) log.append(day,line.toString());
        check(files(dir).length == 1 && files(dir)[0].length() == 5242880);
        log.append(day,"雨☀");
        check(files(dir).length == 2 && files(dir)[1].length() == 7);
        check("雨☀\n".equals(new String(Files.readAllBytes(files(dir)[1].toPath()), StandardCharsets.UTF_8)));
        log.append(day.plusDays(1),"day");
        check(files(dir).length == 3 && files(dir)[2].getName().endsWith("-20270101-p11.log"));
        log = new RollingLog(dir,22);
        log.append(day.plusDays(1),"restart");
        check(files(dir).length == 4 && files(dir)[3].getName().endsWith("-20270101-p22.log"));
        for (int i=2;i<=10;++i) log.append(day.plusDays(i),"daily");
        log.append(day.minusDays(1),"older clock");
        File[] retained = files(dir);
        check(untouched.exists() && retained.length == 8);
        check(retained[0].getName().startsWith("be-0000000000000007-"));
        check(retained[7].getName().endsWith("-20261230-p22.log"));
        boolean failed = false;
        try { new RollingLog(untouched,33).append(day,"unavailable"); }
        catch (IOException expected) { failed = true; }
        check(failed && untouched.length() == 0);
        return "bytes=5242880 utf8=7 date=1 process=1 retained=8 unrelated=1 ioFailure=1";
    }
    public static void main(String[] args) throws IOException {
        System.out.println(run(new File(args[0])));
    }
}
