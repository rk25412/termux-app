package com.termux.app;

import android.content.Context;

import com.termux.shared.logger.Logger;
import com.termux.shared.termux.TermuxConstants;

import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;

/**
 * Replaces the desktop setup script in the home directory when an app update brings a new one.
 * {@link DebianInstaller} only copies it there once.
 * <p/>
 * Every version is installed once, so later changes by the user stay. A script that the user changed
 * before is kept as "setup-desktop-&lt;distro&gt;.sh.old".
 */
final class SetupScriptUpdater {

    private static final String LOG_TAG = "SetupScriptUpdater";

    /** The script of the Debian 12 app before this class, in 0.118.0 and 0.118.1. */
    private static final String FIRST_VERSION = "1f0e01170ebc88f13d6dea5494231b28ed836505b74ab300564d11ae9297f589";

    private SetupScriptUpdater() {}

    static void update(Context context) {
        try (InputStream asset = context.getAssets().open(SessionChooser.SETUP_SCRIPT)) {
            update(new File(TermuxConstants.TERMUX_HOME_DIR_PATH, SessionChooser.SETUP_SCRIPT),
                new File(context.getFilesDir(), "setup-script-version"), BundledFiles.readAll(asset), FIRST_VERSION);
        } catch (IOException e) {
            Logger.logStackTraceWithMessage(LOG_TAG, "Failed to update the desktop setup script", e);
        }
    }

    /**
     * @param script The script in the home directory. Not created if the user deleted it.
     * @param versionFile Holds the checksum of the version that was installed last.
     * @param defaultVersion Used if there is no version file yet.
     */
    static void update(File script, File versionFile, byte[] bundled, String defaultVersion) throws IOException {
        String newVersion = sha256(bundled);
        String lastVersion = versionFile.isFile() ?
            new String(read(versionFile), StandardCharsets.UTF_8).trim() : defaultVersion;
        if (newVersion.equals(lastVersion)) return;

        if (script.isFile()) {
            String current = sha256(read(script));
            if (!current.equals(newVersion)) {
                File temporary = new File(script.getPath() + ".new");
                write(temporary, bundled);
                if (!temporary.setExecutable(true, true)) throw new IOException("Failed to make the script executable");
                if (!current.equals(lastVersion)) rename(script, unusedName(script));
                // Renamed into place, so a running script is not modified.
                rename(temporary, script);
            }
        }
        write(versionFile, newVersion.getBytes(StandardCharsets.UTF_8));
    }

    private static File unusedName(File script) {
        File file = new File(script.getPath() + ".old");
        for (int i = 2; file.exists(); i++) file = new File(script.getPath() + ".old" + i);
        return file;
    }

    private static void rename(File from, File to) throws IOException {
        if (!from.renameTo(to)) throw new IOException("Failed to rename \"" + from + "\" to \"" + to + "\"");
    }

    private static byte[] read(File file) throws IOException {
        try (InputStream in = new FileInputStream(file)) {
            return BundledFiles.readAll(in);
        }
    }

    private static void write(File file, byte[] content) throws IOException {
        try (FileOutputStream out = new FileOutputStream(file)) {
            out.write(content);
        }
    }

    static String sha256(byte[] content) {
        try {
            StringBuilder hex = new StringBuilder();
            for (byte b : MessageDigest.getInstance("SHA-256").digest(content)) hex.append(String.format("%02x", b));
            return hex.toString();
        } catch (NoSuchAlgorithmException e) {
            throw new IllegalStateException(e); // Every Android version has it
        }
    }

}
