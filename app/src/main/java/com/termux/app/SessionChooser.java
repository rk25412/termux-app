package com.termux.app;

import android.app.Activity;
import android.app.AlertDialog;
import android.text.InputType;
import android.view.ViewGroup;
import android.view.WindowManager;
import android.view.inputmethod.EditorInfo;
import android.widget.EditText;
import android.widget.FrameLayout;

import androidx.annotation.NonNull;
import androidx.annotation.Nullable;

import com.termux.BuildConfig;
import com.termux.R;
import com.termux.shared.termux.TermuxConstants;

import java.io.File;
import java.util.ArrayList;
import java.util.Arrays;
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
 * VNC also asks for the size of the desktop, which is the argument of its script.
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
    private static final String RUN_COMMAND = "exec bash \"$0\" \"$@\"";

    /** Sessions close when their command succeeds, so wait to keep the results readable. */
    private static final String RUN_AND_WAIT_COMMAND = "bash \"$0\"; echo; read -rp 'Press Enter to close. '";

    /** Only adds the GPU driver to a desktop that is already installed. */
    private static final String ADD_GPU_COMMAND = "bash \"$0\" --gpu; echo; read -rp 'Press Enter to close. '";

    /** The interface of Adreno GPUs, the only ones that the driver supports. */
    private static final File ADRENO_DEVICE = new File("/dev/kgsl-3d0");

    private static final Pattern VNC_SIZE = Pattern.compile("(\\d{3,4})\\s*[xX*\u00d7]\\s*(\\d{3,4})");

    /** Smaller desktops are unusable, and larger ones need too much memory. */
    private static final int MIN_VNC_SIZE = 320, MAX_VNC_SIZE = 7680;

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
            actions.add("vnc".equals(name) ? () -> chooseVncSize(activity, listener, user, available) :
                () -> run(listener, RUN_COMMAND, "start-" + name + "-" + user + ".sh", user + " (" + name + ")"));
        }

        if (actions.size() == 1)
            actions.get(0).run();
        else // Back returns to the list of users.
            showList(activity, activity.getString(R.string.session_chooser_interface_title, user), labels, actions,
                () -> show(activity, listener));
    }

    private static void chooseVncSize(Activity activity, Listener listener, String user, List<String> available) {
        List<String> labels = new ArrayList<>();
        List<Runnable> actions = new ArrayList<>();
        for (String label : activity.getResources().getStringArray(R.array.session_chooser_vnc_sizes)) {
            labels.add(label);
            String size = label.split(" ")[0];
            actions.add(() -> runVnc(listener, user, size));
        }
        labels.add(activity.getString(R.string.session_chooser_vnc_custom));
        actions.add(() -> askVncSize(activity, listener, user, available));

        // Back returns to the interfaces, or to the list of users if VNC is the only one.
        showList(activity, activity.getString(R.string.session_chooser_vnc_title), labels, actions, () -> {
            if (available.size() == 1) show(activity, listener);
            else chooseInterface(activity, listener, user, available);
        });
    }

    private static void askVncSize(Activity activity, Listener listener, String user, List<String> available) {
        if (activity.isFinishing() || activity.isDestroyed()) return;

        EditText input = new EditText(activity);
        input.setSingleLine();
        input.setInputType(InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS);
        input.setImeOptions(EditorInfo.IME_ACTION_DONE);
        input.setHint(R.string.session_chooser_vnc_custom_hint);
        int margin = Math.round(20 * activity.getResources().getDisplayMetrics().density);
        FrameLayout layout = new FrameLayout(activity);
        layout.setPadding(margin, 0, margin, 0);
        layout.addView(input, ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT);

        AlertDialog dialog = new AlertDialog.Builder(activity)
            .setTitle(R.string.session_chooser_vnc_custom_title)
            .setView(layout)
            .setPositiveButton(android.R.string.ok, null)
            .setNegativeButton(android.R.string.cancel, (d, which) -> d.cancel())
            .setOnCancelListener(d -> chooseVncSize(activity, listener, user, available))
            .create();
        if (dialog.getWindow() != null)
            dialog.getWindow().setSoftInputMode(WindowManager.LayoutParams.SOFT_INPUT_STATE_VISIBLE);
        dialog.show();

        // Set here, since the dialog would otherwise also close if the size is wrong.
        Runnable start = () -> {
            String size = parseVncSize(input.getText().toString());
            if (size == null) {
                input.setError(activity.getString(R.string.session_chooser_vnc_custom_error, MIN_VNC_SIZE, MAX_VNC_SIZE));
                return;
            }
            dialog.dismiss();
            runVnc(listener, user, size);
        };
        dialog.getButton(AlertDialog.BUTTON_POSITIVE).setOnClickListener(view -> start.run());
        input.setOnEditorActionListener((view, action, event) -> {
            start.run();
            return true;
        });
        input.requestFocus();
    }

    /** Get the size like "1280x720" from what the user typed, or null if it is not a usable size. */
    @Nullable
    static String parseVncSize(String text) {
        Matcher matcher = VNC_SIZE.matcher(text.trim());
        if (!matcher.matches()) return null;
        int width = Integer.parseInt(matcher.group(1)), height = Integer.parseInt(matcher.group(2));
        if (Math.min(width, height) < MIN_VNC_SIZE || Math.max(width, height) > MAX_VNC_SIZE) return null;
        return width + "x" + height;
    }

    private static void runVnc(Listener listener, String user, String size) {
        run(listener, RUN_COMMAND, "start-vnc-" + user + ".sh", user + " (vnc)", size);
    }

    private static void run(Listener listener, String command, String script, String sessionName, String... scriptArguments) {
        List<String> arguments = new ArrayList<>(Arrays.asList("-l", "-c", command,
            TermuxConstants.TERMUX_HOME_DIR_PATH + "/" + script));
        arguments.addAll(Arrays.asList(scriptArguments));
        listener.onCommand(TermuxConstants.TERMUX_BIN_PREFIX_DIR_PATH + "/bash", arguments.toArray(new String[0]), sessionName);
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
