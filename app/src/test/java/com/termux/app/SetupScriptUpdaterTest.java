package com.termux.app;

import org.junit.Assert;
import org.junit.Before;
import org.junit.Rule;
import org.junit.Test;
import org.junit.rules.TemporaryFolder;

import java.io.File;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;

public class SetupScriptUpdaterTest {

    private static final String FIRST = SetupScriptUpdater.sha256(bytes("first"));

    @Rule
    public final TemporaryFolder folder = new TemporaryFolder();

    private File script, version;

    @Before
    public void setUp() {
        script = new File(folder.getRoot(), "setup.sh");
        version = new File(folder.getRoot(), "version");
    }

    @Test
    public void replacesAnUnchangedScript() throws IOException {
        put("first");
        update("second");
        Assert.assertEquals("second", get(script));
        Assert.assertTrue(script.canExecute());
        update("third");
        Assert.assertEquals("third", get(script));
        Assert.assertEquals(2, folder.getRoot().list().length); // No backups or temporary files
    }

    @Test
    public void keepsAChangedScriptAsBackup() throws IOException {
        put("mine");
        update("second");
        Assert.assertEquals("second", get(script));
        Assert.assertEquals("mine", get(new File(script.getPath() + ".old")));
        put("mine again");
        update("third");
        Assert.assertEquals("mine", get(new File(script.getPath() + ".old")));
        Assert.assertEquals("mine again", get(new File(script.getPath() + ".old2")));
    }

    @Test
    public void installsEveryVersionOnlyOnce() throws IOException {
        put("first");
        update("second");
        put("mine");
        update("second");
        Assert.assertEquals("mine", get(script));
    }

    @Test
    public void leavesTheScriptOfANewInstallation() throws IOException {
        put("second");
        update("second");
        Assert.assertEquals("second", get(script));
        Assert.assertEquals(2, folder.getRoot().list().length);
    }

    @Test
    public void doesNotRestoreADeletedScript() throws IOException {
        update("second");
        Assert.assertFalse(script.exists());
    }

    private void update(String bundled) throws IOException {
        SetupScriptUpdater.update(script, version, bytes(bundled), FIRST);
    }

    private void put(String content) throws IOException {
        Files.write(script.toPath(), bytes(content));
    }

    private static String get(File file) throws IOException {
        return new String(Files.readAllBytes(file.toPath()), StandardCharsets.UTF_8);
    }

    private static byte[] bytes(String text) {
        return text.getBytes(StandardCharsets.UTF_8);
    }

}
