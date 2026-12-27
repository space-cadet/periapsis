package org.periapsis.asterion;

import android.app.Activity;
import android.content.SharedPreferences;
import android.security.keystore.KeyGenParameterSpec;
import android.security.keystore.KeyProperties;
import android.util.Base64;
import java.nio.charset.StandardCharsets;
import java.security.KeyStore;
import javax.crypto.Cipher;
import javax.crypto.KeyGenerator;
import javax.crypto.SecretKey;
import javax.crypto.spec.GCMParameterSpec;

public final class StationVault {
    private static final String STORE = "AndroidKeyStore";
    private StationVault() {}

    public static String access(Activity activity, String operation, String slot, String value) {
        try {
            SharedPreferences prefs = activity.getSharedPreferences("station_vault", 0);
            String alias = "asterion.ai." + slot;
            KeyStore store = KeyStore.getInstance(STORE);
            store.load(null);
            if ("remove".equals(operation)) {
                if (store.containsAlias(alias)) store.deleteEntry(alias);
                return prefs.edit().remove(slot).commit() ? "OK" : "ERROR";
            }
            String saved = prefs.getString(slot, "");
            if ("read".equals(operation) && saved.isEmpty()) return "";
            if ("save".equals(operation) && !store.containsAlias(alias)) {
                KeyGenerator generator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, STORE);
                generator.init(new KeyGenParameterSpec.Builder(alias,
                        KeyProperties.PURPOSE_ENCRYPT | KeyProperties.PURPOSE_DECRYPT)
                        .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                        .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                        .setKeySize(256).build());
                generator.generateKey();
            }
            SecretKey key = (SecretKey) store.getKey(alias, null);
            Cipher cipher = Cipher.getInstance("AES/GCM/NoPadding");
            if ("save".equals(operation)) {
                cipher.init(Cipher.ENCRYPT_MODE, key);
                String encrypted = Base64.encodeToString(cipher.getIV(), Base64.NO_WRAP) + ":" +
                    Base64.encodeToString(cipher.doFinal(value.getBytes(StandardCharsets.UTF_8)), Base64.NO_WRAP);
                return prefs.edit().putString(slot, encrypted).commit() ? "OK" : "ERROR";
            }
            if (!"read".equals(operation)) return "ERROR";
            String[] parts = saved.split(":");
            cipher.init(Cipher.DECRYPT_MODE, key, new GCMParameterSpec(128, Base64.decode(parts[0], Base64.NO_WRAP)));
            return new String(cipher.doFinal(Base64.decode(parts[1], Base64.NO_WRAP)), StandardCharsets.UTF_8);
        } catch (Exception failure) {
            return "ERROR";
        }
    }
}
