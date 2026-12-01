import 'package:firebase_core/firebase_core.dart';

/// Firebase settings for the `sportstures` project (web app), as given by the Firebase console.
/// These values identify the project to Firebase; they are not secrets; access is controlled by
/// Firebase security rules and the API key's restrictions in Google Cloud.
class DefaultFirebaseOptions {
  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyCC42QMSGGduHRSco8InKsGG-NCw4YiDKo',
    authDomain: 'sportstures.firebaseapp.com',
    projectId: 'sportstures',
    storageBucket: 'sportstures.firebasestorage.app',
    messagingSenderId: '822837106305',
    appId: '1:822837106305:web:91c0c5ecaa735f93171f80',
    measurementId: 'G-1K24RS99FG',
  );
}
