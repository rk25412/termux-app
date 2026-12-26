package com.termux.app;

import android.content.Context;
import android.system.ErrnoException;
import android.system.Os;

import com.termux.BuildConfig;
import com.termux.shared.logger.Logger;
import com.termux.shared.termux.TermuxConstants;

import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.util.Arrays;

/**
 * Copies scripts that belong to the app, instead of to a Termux package, from the "prefix" assets to
 * $PREFIX. Unlike the bootstrap, they also get updated when the app does.
 */
final class BundledFiles {

    private static final String LOG_TAG = "BundledFiles";

    private static final String[] FILES = {"bin/termux-x11", "etc/profile.d/" + BuildConfig.DISTRO_ID + "-packages.sh"};

    private BundledFiles() {}

    /** The bootstrap must already be installed. */
    static void install(Context context) {
        for (String path : FILES) {
            File target = new File(TermuxConstants.TERMUX_PREFIX_DIR_PATH, path);
            try (InputStream asset = context.getAssets().open("prefix/" + path)) {
                byte[] content = readAll(asset);
                if (target.isFile()) {
                    try (InputStream current = new FileInputStream(target)) {
                        if (Arrays.equals(content, readAll(current))) continue;
                    }
                }

                // Renamed into place, so a running script is not modified.
                File temporary = new File(target.getPath() + ".new");
                try (FileOutputStream out = new FileOutputStream(temporary)) {
                    out.write(content);
                }
                Os.chmod(temporary.getPath(), path.startsWith("bin/") ? 0700 : 0600);
                Os.rename(temporary.getPath(), target.getPath());
            } catch (IOException | ErrnoException e) {
                Logger.logStackTraceWithMessage(LOG_TAG, "Failed to install \"" + target + "\"", e);
            }
        }
    }

    static byte[] readAll(InputStream in) throws IOException {
        ByteArrayOutputStream out = new ByteArrayOutputStream();
        byte[] buffer = new byte[4096];
        int read;
        while ((read = in.read(buffer)) != -1) out.write(buffer, 0, read);
        return out.toByteArray();
    }

}
