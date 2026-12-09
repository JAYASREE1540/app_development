# MARG Python Flask + Firebase Firestore Backend

## Storage mode
- **Firebase Cloud Firestore (project `marg-1f663`)**: Place your Firebase service account JSON at `backend/serviceAccountKey.json` (or set `GOOGLE_APPLICATION_CREDENTIALS` / `FIREBASE_CREDENTIALS_JSON`). All users, guardians, hazards, journeys, and SOS alerts will be stored directly in Cloud Firestore, and FCM push notifications will be delivered through `firebase-admin`.
- **Automatic Local Fallback**: If `serviceAccountKey.json` is not yet present, the server automatically stores data locally in `backend/marg_local.db` (SQLite) so the app works immediately without failing.

## How to add your Firebase Service Account Key
1. Open [Firebase Console](https://console.firebase.google.com/) and select project **marg-1f663**.
2. Go to **Project Settings → Service accounts → Generate new private key**.
3. Save the downloaded JSON file as `backend/serviceAccountKey.json`.
4. Restart the backend (or run `start_marg.bat`).

## Running
- With Android (`flutter run`): Gradle automatically starts `backend/app.py` and runs `adb reverse tcp:5000 tcp:5000` so a USB-connected phone works without sharing a Wi-Fi/LAN network.
- For Chrome, Windows, or any target: run `start_marg.bat` (or `.\start_marg.ps1 -d chrome`).
- To point the Flutter app at a deployed cloud backend URL instead of local port 5000:
  `flutter run --dart-define=API_URL=https://your-backend-url`
