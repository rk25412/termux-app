package com.termux.app;

import org.junit.Assert;
import org.junit.Test;

import java.util.Arrays;
import java.util.HashSet;
import java.util.List;
import java.util.Map;

public class SessionChooserTest {

    private static final String[] FILES = {"Debian", "start.sh", "setup-desktop-debian12.sh", "check-desktop.sh",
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

}
