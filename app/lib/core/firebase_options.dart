// إعدادات Firebase للتطبيق (مشروع saber-8929b). هذه قيم تعريفية عامة وليست أسراراً.
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

class DefaultFirebaseOptions {
  static FirebaseOptions? get currentPlatform {
    if (kIsWeb) return null; // الويب يعتمد على الإشعارات داخل التطبيق
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => android,
      TargetPlatform.iOS => ios,
      _ => null,
    };
  }

  static const android = FirebaseOptions(
    apiKey: 'AIzaSyBpn_0CqJ7vgrfJwkBWKSoJgRBZyvwrajI',
    appId: '1:1097192404939:android:d9ae2a8f08d80bb8da684e',
    messagingSenderId: '1097192404939',
    projectId: 'saber-8929b',
    storageBucket: 'saber-8929b.firebasestorage.app',
  );

  static const ios = FirebaseOptions(
    apiKey: 'AIzaSyCNI7-QgtYdVEwxOdrSWYcVSeZ2kz5AcRk',
    appId: '1:1097192404939:ios:f23bd84095ce596eda684e',
    messagingSenderId: '1097192404939',
    projectId: 'saber-8929b',
    storageBucket: 'saber-8929b.firebasestorage.app',
    iosBundleId: 'iq.drahmed.ortho',
  );
}
