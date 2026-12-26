package com.termux.app;

import android.app.Activity;
import android.app.AlertDialog;
import android.app.ProgressDialog;
import android.content.res.AssetFileDescriptor;
import android.os.StatFs;
import android.view.WindowManager;

import com.termux.BuildConfig;
import com.termux.R;
import com.termux.shared.logger.Logger;
import com.termux.shared.termux.TermuxConstants;

import java.io.BufferedReader;
import java.io.File;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.InputStreamReader;
import java.io.OutputStream;
import java.util.Map;

/**
 * Unpacks the Linux system (rootfs) in the APK to the home directory, next to the scripts that start
 * it. The directory is "Debian" or "Ubuntu". The comments below only mention Debian.
 * <p/>
 * The rootfs is unpacked to a staging directory first and moved to ~/Debian as the last step. So if
 * ~/Debian exists, it is complete and is never touched again, including after app updates. If the
 * installation gets interrupted, it starts over the next time the app is opened.
 */
final class DebianInstaller {

    private static final String LOG_TAG = "DebianInstaller";

    /** These assets are added by "app/build.gradle". */
    private static final String ROOTFS_ASSET = "rootfs.tar.xz";

    private static final String[] SCRIPT_ASSETS = {SessionChooser.START_SCRIPT, SessionChooser.SETUP_SCRIPT};

    /** Also the name of the directory in the tarball. */
    private static final File DEBIAN_DIR = new File(TermuxConstants.TERMUX_HOME_DIR_PATH, BuildConfig.DISTRO_NAME);

    private static final String STAGING_DIR_PATH = TermuxConstants.TERMUX_HOME_DIR_PATH + "/.debian-staging";

    /** The unpacked rootfs needs about 130MB. The rest is a margin for block sizes and first use. */
    private static final long REQUIRED_SPACE_MB = 300;

    /** Limit for the command output that is shown if the installation fails. */
    private static final int MAX_OUTPUT_LENGTH = 2000;

    /**
     * Reads the rootfs tarball from stdin.
     * Arguments: staging directory, home directory, name of the directory in the tarball.
     */
    static final String INSTALL_SCRIPT =
        "set -eu -o pipefail\n" +
        "staging=$1 home=$2 name=$3\n" +
        "rm -rf \"$staging\"\n" +
        "mkdir -p \"$staging\"\n" +
        "xz -dc | tar -xp -C \"$staging\" -f -\n" +
        "for type in rsa ecdsa ed25519; do\n" +
        "  ssh-keygen -q -t $type -N '' -C root@localhost -f \"$staging/$name/etc/ssh/ssh_host_${type}_key\"\n" +
        "done\n" +
        "mv \"$staging/$name\" \"$home/$name\"\n" +
        "rm -rf \"$staging\"\n";

    private DebianInstaller() {}

    /**
     * Installs Debian if ~/Debian does not exist. The bootstrap must already be installed.
     *
     * @param whenDone Run on the UI thread when done, or if the user chooses to continue without Debian.
     */
    static void setupDebianIfNeeded(final Activity activity, final Runnable whenDone) {
        if (DEBIAN_DIR.exists()) {
            whenDone.run();
            return;
        }

        final ProgressDialog progress = ProgressDialog.show(activity, null,
            activity.getString(R.string.debian_installer_body, 0), true, false);
        new Thread() {
            @Override
            public void run() {
                String error = null;
                try {
                    install(activity, percent -> activity.runOnUiThread(() ->
                        progress.setMessage(percent < 100 ?
                            activity.getString(R.string.debian_installer_body, percent) :
                            activity.getString(R.string.debian_installer_finishing))));
                } catch (Exception e) {
                    Logger.logStackTraceWithMessage(LOG_TAG, "Failed to install Debian", e);
                    error = e.getMessage() != null ? e.getMessage() : e.toString();
                }

                final String errorMessage = error;
                activity.runOnUiThread(() -> {
                    try {
                        progress.dismiss();
                    } catch (RuntimeException e) {
                        // Activity already dismissed - ignore.
                    }

                    if (errorMessage == null)
                        whenDone.run();
                    else
                        showErrorDialog(activity, whenDone, errorMessage);
                });
            }
        }.start();
    }

    private interface ProgressListener {
        void onProgress(int percent);
    }

    /** Synchronized so that a recreated activity waits for a running installation. */
    private static synchronized void install(Activity activity, ProgressListener listener) throws IOException, InterruptedException {
        if (DEBIAN_DIR.exists()) return;

        long availableMB = new StatFs(TermuxConstants.TERMUX_FILES_DIR_PATH).getAvailableBytes() / (1024 * 1024);
        if (availableMB < REQUIRED_SPACE_MB)
            throw new IOException(activity.getString(R.string.debian_error_low_storage, REQUIRED_SPACE_MB, availableMB));

        Logger.logInfo(LOG_TAG, "Installing Debian to \"" + DEBIAN_DIR + "\".");

        ProcessBuilder builder = new ProcessBuilder(TermuxConstants.TERMUX_BIN_PREFIX_DIR_PATH + "/bash",
            "-c", INSTALL_SCRIPT, "install-debian", STAGING_DIR_PATH, TermuxConstants.TERMUX_HOME_DIR_PATH, BuildConfig.DISTRO_NAME);
        builder.redirectErrorStream(true);
        Map<String, String> environment = builder.environment();
        environment.remove("LD_PRELOAD");
        environment.remove("LD_LIBRARY_PATH");
        environment.put("PATH", TermuxConstants.TERMUX_BIN_PREFIX_DIR_PATH);
        environment.put("PREFIX", TermuxConstants.TERMUX_PREFIX_DIR_PATH);
        environment.put("HOME", TermuxConstants.TERMUX_HOME_DIR_PATH);
        environment.put("TMPDIR", TermuxConstants.TERMUX_TMP_PREFIX_DIR_PATH);

        // The home directory is otherwise only created when the first session starts.
        File homeDir = TermuxConstants.TERMUX_HOME_DIR;
        if (!homeDir.isDirectory() && !homeDir.mkdirs())
            throw new IOException("Failed to create \"" + homeDir + "\"");

        for (String script : SCRIPT_ASSETS) installScript(activity, script, new File(homeDir, script));

        Process process = builder.start();

        // Drain the output while writing, otherwise the process could block on a full pipe.
        final StringBuilder output = new StringBuilder();
        Thread outputReader = new Thread(() -> {
            try (BufferedReader reader = new BufferedReader(new InputStreamReader(process.getInputStream()))) {
                String line;
                while ((line = reader.readLine()) != null) {
                    if (output.length() < MAX_OUTPUT_LENGTH) output.append(line).append('\n');
                }
            } catch (IOException e) {
                // Process has exited - ignore.
            }
        });
        outputReader.start();

        IOException writeError = null;
        try (AssetFileDescriptor asset = activity.getAssets().openFd(ROOTFS_ASSET);
             InputStream in = asset.createInputStream();
             OutputStream out = process.getOutputStream()) {
            long total = asset.getLength(), written = 0;
            int lastPercent = 0;
            byte[] buffer = new byte[64 * 1024];
            int read;
            while ((read = in.read(buffer)) != -1) {
                out.write(buffer, 0, read);
                written += read;
                int percent = (int) (written * 100 / total);
                if (percent != lastPercent) {
                    lastPercent = percent;
                    listener.onProgress(percent);
                }
            }
        } catch (IOException e) {
            // If the process failed, then its output explains why better than the broken pipe does.
            writeError = e;
        }

        int exitCode = process.waitFor();
        outputReader.join();

        if (exitCode != 0)
            throw new IOException(output.length() > 0 ? output.toString().trim() : "Exit code " + exitCode, writeError);
        if (!DEBIAN_DIR.isDirectory())
            throw new IOException("\"" + DEBIAN_DIR + "\" is missing after installation", writeError);

        Logger.logInfo(LOG_TAG, "Debian installed successfully.");
    }

    /** An existing script is kept, since the user may have changed it. */
    private static void installScript(Activity activity, String asset, File target) throws IOException {
        if (target.exists()) return;
        File temporary = new File(target.getPath() + ".new");
        try (InputStream in = activity.getAssets().open(asset); OutputStream out = new FileOutputStream(temporary)) {
            out.write(BundledFiles.readAll(in));
        }
        if (!temporary.setExecutable(true, true) || !temporary.renameTo(target))
            throw new IOException("Failed to create \"" + target + "\"");
    }

    private static void showErrorDialog(Activity activity, Runnable whenDone, String message) {
        try {
            new AlertDialog.Builder(activity)
                .setTitle(R.string.debian_error_title)
                .setMessage(message)
                .setCancelable(false)
                .setNegativeButton(R.string.debian_error_continue, (dialog, which) -> whenDone.run())
                .setPositiveButton(R.string.bootstrap_error_try_again, (dialog, which) -> setupDebianIfNeeded(activity, whenDone))
                .show();
        } catch (WindowManager.BadTokenException e) {
            // Activity already dismissed - ignore.
        }
    }

}
