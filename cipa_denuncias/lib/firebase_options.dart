// Gerado a partir do projeto masterpalm-cipa (Android: google-services.json; Web: firebase apps:sdkconfig).
// Para regenerar: `dart pub global activate flutterfire_cli` e `flutterfire configure`
// ou: `firebase apps:sdkconfig WEB <appId> --project=masterpalm-cipa`

import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      return web;
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        throw UnsupportedError('Adicione iOS em firebase_options via flutterfire configure.');
      default:
        throw UnsupportedError('Plataforma não suportada.');
    }
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyAC237EimedSDoL0CLB3jexsS37l93z7Fg',
    appId: '1:339114739022:web:36a97d8001f2af2a588a1f',
    messagingSenderId: '339114739022',
    projectId: 'masterpalm-cipa',
    authDomain: 'masterpalm-cipa.firebaseapp.com',
    storageBucket: 'masterpalm-cipa.firebasestorage.app',
    measurementId: 'G-FCG6TQBGD5',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyDq0DhSskjN0gkoQOKQfFB7pVL0tdFayrs',
    appId: '1:339114739022:android:3796aa5a9002ac5e588a1f',
    messagingSenderId: '339114739022',
    projectId: 'masterpalm-cipa',
    storageBucket: 'masterpalm-cipa.firebasestorage.app',
  );
}
