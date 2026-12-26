package com.termux.app;

import android.app.Activity;
import android.app.AlertDialog;

import androidx.annotation.NonNull;

import com.termux.BuildConfig;
import com.termux.R;
import com.termux.shared.termux.TermuxConstants;

import java.io.File;
import java.util.ArrayList;
import java.util.List;
import java.util.TreeMap;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * Asks which user and interface to start a new session with.
 * <p/>
 * The choices are the start scripts in the home directory: "start.sh" logs in as root, and
 * "setup-desktop-&lt;distro&gt;.sh" creates a "start-cli-&lt;user&gt;.sh", "start-x11-&lt;user&gt;.sh" and
 * "start-vnc-&lt;user&gt;.sh" for every user. So new users show up without changes here.
 */
public final class SessionChooser {

    public interface Listener {
        /** Start a normal Termux shell. */
        void onTermuxShell();

        /** Run a command. The name is shown in the list of sessions. */
        void onCommand(@NonNull String executable, @NonNull String[] arguments, @NonNull String sessionName);

        void onCancelled();
    }

    static final String START_SCRIPT = "start.sh";
    static final String SETUP_SCRIPT = "setup-desktop-" + BuildConfig.DISTRO_ID + ".sh";

    /** User names as allowed by the setup script. */
    private static final Pattern USER_SCRIPT = Pattern.compile("start-(cli|x11|vnc)-([a-z_][a-z0-9_-]*)\\.sh");

    private static final String[] INTERFACES = {"cli", "x11", "vnc"};

    /** A login shell, since the first one finishes the setup of the bootstrap. The script is "$0". */
    private static final String RUN_COMMAND = "exec bash \"$0\"";

    /** Sessions close when their command succeeds, so wait to keep the results readable. */
    private static final String RUN_AND_WAIT_COMMAND = "bash \"$0\"; echo; read -rp 'Press Enter to close. '";

    /** Only adds the GPU driver to a desktop that is already installed. */
    private static final String ADD_GPU_COMMAND = "bash \"$0\" --gpu; echo; read -rp 'Press Enter to close. '";

    /** The interface of Adreno GPUs, the only ones that the driver supports. */
    private static final File ADRENO_DEVICE = new File("/dev/kgsl-3d0");

    private SessionChooser() {}

    /** Show the menu, or call the listener right away if the Linux system is not installed. */
    public static void show(@NonNull Activity activity, @NonNull Listener listener) {
        File home = TermuxConstants.TERMUX_HOME_DIR;
        if (!new File(home, BuildConfig.DISTRO_NAME).isDirectory() || !new File(home, START_SCRIPT).isFile()) {
            listener.onTermuxShell();
            return;
        }

        boolean hasX11 = new File(TermuxConstants.TERMUX_BIN_PREFIX_DIR_PATH, "termux-x11").exists();
        TreeMap<String, List<String>> users = findUsers(home.list(), hasX11);

        List<String> labels = new ArrayList<>();
        List<Runnable> actions = new ArrayList<>();
        for (String user : users.keySet()) {
            labels.add(user);
            actions.add(() -> chooseInterface(activity, listener, user, users.get(user)));
        }
        labels.add(activity.getString(R.string.session_chooser_root));
        actions.add(() -> run(listener, RUN_COMMAND, START_SCRIPT, "root"));
        labels.add(activity.getString(R.string.session_chooser_termux));
        actions.add(listener::onTermuxShell);
        if (new File(home, SETUP_SCRIPT).isFile()) {
            labels.add(activity.getString(R.string.session_chooser_setup));
            actions.add(() -> run(listener, RUN_AND_WAIT_COMMAND, SETUP_SCRIPT,
                activity.getString(R.string.session_chooser_setup)));
            if (hasX11 && canAddGpuSupport(new File(home, BuildConfig.DISTRO_NAME), ADRENO_DEVICE)) {
                labels.add(activity.getString(R.string.session_chooser_gpu));
                actions.add(() -> run(listener, ADD_GPU_COMMAND, SETUP_SCRIPT,
                    activity.getString(R.string.session_chooser_gpu)));
            }
        }

        showList(activity, activity.getString(R.string.session_chooser_user_title), labels, actions, listener::onCancelled);
    }

    /** If there is a desktop without the GPU driver, on a phone that can use it. */
    static boolean canAddGpuSupport(File debian, File gpuDevice) {
        return gpuDevice.canWrite() && new File(debian, "etc/desktop-session").isFile() &&
            !new File(debian, "opt/gpu-driver/bin/gpu-run").exists();
    }

    /** Get the interfaces that can be started for every user. */
    static TreeMap<String, List<String>> findUsers(String[] fileNames, boolean hasX11) {
        TreeMap<String, List<String>> users = new TreeMap<>();
        if (fileNames == null) return users;
        for (String fileName : fileNames) {
            Matcher matcher = USER_SCRIPT.matcher(fileName);
            if (!matcher.matches()) continue;
            if ("x11".equals(matcher.group(1)) && !hasX11) continue;
            List<String> interfaces = users.get(matcher.group(2));
            if (interfaces == null) users.put(matcher.group(2), interfaces = new ArrayList<>());
            interfaces.add(matcher.group(1));
        }
        return users;
    }

    private static void chooseInterface(Activity activity, Listener listener, String user, List<String> available) {
        List<String> labels = new ArrayList<>();
        List<Runnable> actions = new ArrayList<>();
        for (String name : INTERFACES) {
            if (!available.contains(name)) continue;
            labels.add(activity.getString("cli".equals(name) ? R.string.session_chooser_cli :
                "x11".equals(name) ? R.string.session_chooser_x11 : R.string.session_chooser_vnc));
            actions.add(() -> run(listener, RUN_COMMAND, "start-" + name + "-" + user + ".sh", user + " (" + name + ")"));
        }

        if (actions.size() == 1)
            actions.get(0).run();
        else // Back returns to the list of users.
            showList(activity, activity.getString(R.string.session_chooser_interface_title, user), labels, actions,
                () -> show(activity, listener));
    }

    private static void run(Listener listener, String command, String script, String sessionName) {
        listener.onCommand(TermuxConstants.TERMUX_BIN_PREFIX_DIR_PATH + "/bash",
            new String[]{"-l", "-c", command, TermuxConstants.TERMUX_HOME_DIR_PATH + "/" + script}, sessionName);
    }

    private static void showList(Activity activity, String title, List<String> labels, List<Runnable> actions, Runnable onCancel) {
        if (activity.isFinishing() || activity.isDestroyed()) return;
        new AlertDialog.Builder(activity)
            .setTitle(title)
            .setItems(labels.toArray(new String[0]), (dialog, which) -> actions.get(which).run())
            .setOnCancelListener(dialog -> onCancel.run())
            .show();
    }

}
