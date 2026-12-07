package com.example.chat.notification;

import com.google.auth.oauth2.GoogleCredentials;
import com.google.firebase.FirebaseApp;
import com.google.firebase.FirebaseOptions;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import java.io.FileInputStream;
import java.io.InputStream;

@Configuration
public class FirebaseConfig {

    private static final Logger log = LoggerFactory.getLogger(FirebaseConfig.class);

    @Bean
    public FirebaseApp firebaseApp() {
        try {
            InputStream serviceAccount = null;
            String path = System.getenv("FIREBASE_CREDENTIALS");
            if (path != null && !path.isBlank()) {
                serviceAccount = new FileInputStream(path);
                log.info("Loading Firebase credentials from env FIREBASE_CREDENTIALS: {}", path);
            } else {
                serviceAccount = getClass().getClassLoader().getResourceAsStream("firebase-service-account.json");
                if (serviceAccount != null) {
                    log.info("Loading Firebase credentials from classpath file: firebase-service-account.json");
                }
            }

            if (serviceAccount == null) {
                log.warn("Firebase credentials NOT found. Push notifications will run in MOCK mode.");
                return null;
            }

            FirebaseOptions options = FirebaseOptions.builder()
                    .setCredentials(GoogleCredentials.fromStream(serviceAccount))
                    .build();

            if (FirebaseApp.getApps().isEmpty()) {
                return FirebaseApp.initializeApp(options);
            } else {
                return FirebaseApp.getInstance();
            }
        } catch (Exception e) {
            log.error("Failed to initialize Firebase Admin SDK: {}. Running in MOCK mode.", e.getMessage());
            return null;
        }
    }
}
