package com.termux.app;

import org.junit.Assert;
import org.junit.Rule;
import org.junit.Test;
import org.junit.rules.TemporaryFolder;

import java.io.File;
import java.io.IOException;
import java.util.Arrays;
import java.util.HashSet;
import java.util.List;
import java.util.Map;

public class SessionChooserTest {

    @Rule
    public final TemporaryFolder folder = new TemporaryFolder();

    private static final String[] FILES = {"Debian", "start.sh", SessionChooser.SETUP_SCRIPT, "check-desktop.sh",
        "start-cli-user2.sh", "start-vnc-user2.sh", "start-x11-user2.sh", "start-cli-user1.sh", "start-x11-user1.sh",
        "start-cli-a-b_c.sh", "start-cli-.sh", "start-cli-Bad.sh", "start-cli-x;y.sh", "start-cli-user3.sh.bak"};

    @Test
    public void findsUsersAndInterfaces() {
        Map<String, List<String>> users = SessionChooser.findUsers(FILES, true);
        Assert.assertEquals("[a-b_c, user1, user2]", users.keySet().toString());
        Assert.assertEquals(new HashSet<>(Arrays.asList("cli", "x11")), new HashSet<>(users.get("user1")));
        Assert.assertEquals(new HashSet<>(Arrays.asList("cli", "x11", "vnc")), new HashSet<>(users.get("user2")));
    }

    @Test
    public void leavesOutX11IfUnavailable() {
        Map<String, List<String>> users = SessionChooser.findUsers(FILES, false);
        Assert.assertEquals("[cli]", users.get("user1").toString());
        Assert.assertFalse(users.get("user2").contains("x11"));
    }

    @Test
    public void handlesUnreadableHome() {
        Assert.assertTrue(SessionChooser.findUsers(null, true).isEmpty());
    }

    @Test
    public void offersGpuSupportOnlyIfUseful() throws IOException {
        File debian = folder.newFolder("Debian"), gpu = folder.newFile("kgsl");
        Assert.assertFalse("No desktop", SessionChooser.canAddGpuSupport(debian, gpu));
        Assert.assertTrue(new File(debian, "etc").mkdir() && new File(debian, "etc/desktop-session").createNewFile());
        Assert.assertTrue(SessionChooser.canAddGpuSupport(debian, gpu));
        Assert.assertFalse("No Adreno GPU", SessionChooser.canAddGpuSupport(debian, new File(debian, "none")));
        Assert.assertTrue(new File(debian, "opt/gpu-driver/bin").mkdirs() && new File(debian, "opt/gpu-driver/bin/gpu-run").createNewFile());
        Assert.assertFalse("Already installed", SessionChooser.canAddGpuSupport(debian, gpu));
    }

    @Test
    public void parsesVncSize() {
        for (String text : new String[]{"1280x720", " 1280 X 720 ", "1280*720", "1280\u00d7720"})
            Assert.assertEquals("1280x720", SessionChooser.parseVncSize(text));
        Assert.assertEquals("720x1280", SessionChooser.parseVncSize("720x1280"));
        for (String text : new String[]{"", "1280", "1280x", "x720", "1280 720", "0x0", "100x720", "9999x720", "12800x720",
            "1280x720x2", "-1280x720", "1280x720; ls", "axb"})
            Assert.assertNull(text, SessionChooser.parseVncSize(text));
    }

}
