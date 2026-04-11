import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, debugPrint, defaultTargetPlatform, kDebugMode, kIsWeb;

/// Inicializa App Check em todas as plataformas suportadas (Web + Android release).
Future<void> initAppCheck() async {
  await initAppCheckForWeb();
  await initAppCheckForMobile();
}

/// Site key (Key ID) reCAPTCHA — pública — em Firebase / Google Cloud reCAPTCHA.
///
/// Build web release:
/// `--dart-define=APP_CHECK_RECAPTCHA_SITE_KEY=<key_id>`
///
/// Tenta Enterprise e depois v3 (o registo no Firebase pode corresponder a um dos dois).
/// Se ambos falharem, a app continua sem App Check para evitar tela branca.
Future<void> initAppCheckForWeb() async {
  if (!kIsWeb) return;

  const siteKey = String.fromEnvironment(
    'APP_CHECK_RECAPTCHA_SITE_KEY',
    defaultValue: '',
  );

  if (siteKey.isEmpty) {
    debugPrint(
      'App Check: APP_CHECK_RECAPTCHA_SITE_KEY ausente. '
      'Passe --dart-define no flutter build web. Continuando sem App Check.',
    );
    return;
  }

  Future<bool> activateEnterprise() async {
    try {
      await FirebaseAppCheck.instance.activate(
        webProvider: ReCaptchaEnterpriseProvider(siteKey),
      );
      await FirebaseAppCheck.instance.setTokenAutoRefreshEnabled(true);
      debugPrint('App Check: OK (reCAPTCHA Enterprise).');
      return true;
    } catch (e) {
      debugPrint('App Check: Enterprise falhou — $e');
      return false;
    }
  }

  Future<bool> activateV3() async {
    try {
      await FirebaseAppCheck.instance.activate(
        webProvider: ReCaptchaV3Provider(siteKey),
      );
      await FirebaseAppCheck.instance.setTokenAutoRefreshEnabled(true);
      debugPrint('App Check: OK (reCAPTCHA v3).');
      return true;
    } catch (e) {
      debugPrint('App Check: v3 falhou — $e');
      return false;
    }
  }

  if (await activateEnterprise()) return;
  if (await activateV3()) return;

  debugPrint(
    'App Check: não ativado. Confirme a Key ID, domínios (web.app, localhost) e '
    'Firebase App Check → Web com o mesmo fornecedor.',
  );
}

/// Android: Play Integrity (release) / debug provider (debug). Falha silenciosa não trava o app.
Future<void> initAppCheckForMobile() async {
  if (kIsWeb) return;
  if (defaultTargetPlatform != TargetPlatform.android) return;

  try {
    if (kDebugMode) {
      await FirebaseAppCheck.instance.activate(
        androidProvider: AndroidProvider.debug,
      );
    } else {
      await FirebaseAppCheck.instance.activate(
        androidProvider: AndroidProvider.playIntegrity,
      );
    }
    await FirebaseAppCheck.instance.setTokenAutoRefreshEnabled(true);
    debugPrint(
      kDebugMode
          ? 'App Check: Android debug provider.'
          : 'App Check: Android Play Integrity.',
    );
  } catch (e) {
    debugPrint('App Check: Android não ativado — $e');
  }
}
