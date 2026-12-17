// notification_service.dart — Notifications push (Firebase Cloud Messaging).
//
// But : pouvoir envoyer une notif à TOUS les utilisateurs depuis la console
// Firebase (gratuit, sans serveur), grâce à un abonnement au topic « all ».
//
// NOUVEAU — OUVRIR UN LIEN AU TOUCHER DE LA NOTIF :
//   Dans la console Firebase, à l'étape « Options supplémentaires »
//   → « Données personnalisées », ajoute :
//        clé    : url
//        valeur : https://play.google.com/store/apps/details?id=tn.inglicence.app
//   Quand l'utilisateur touche la notif, ce lien s'ouvre (Play Store, site,
//   article…), que l'app soit ouverte, en arrière-plan ou fermée.
//   Sans clé « url », toucher la notif ouvre simplement l'app (comme avant).
//
// PRÉREQUIS :
//   1) flutterfire configure   → génère firebase_options.dart + google-services.json
//   2) pubspec.yaml            → firebase_core, firebase_messaging,
//                                flutter_local_notifications, url_launcher
//   3) main.dart               → Firebase.initializeApp(...) puis
//                                FirebaseMessaging.onBackgroundMessage(...) puis
//                                NotificationService.init()
//   4) AndroidManifest.xml     → permission POST_NOTIFICATIONS + canal par défaut
//
// Rappel : une notif arrive uniquement aux users qui ont installé l'app,
// l'ont ouverte au moins une fois (pour s'abonner) et ont accepté la permission.

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:url_launcher/url_launcher.dart';

/// Handler exécuté quand un message arrive alors que l'app est EN ARRIÈRE-PLAN
/// ou FERMÉE. DOIT être une fonction top-level annotée (isolate séparé).
/// Pour une simple notif « notification » (titre + texte), Android l'affiche
/// automatiquement dans la barre système : rien à faire ici.
/// (Le TOUCHER de cette notif est géré dans NotificationService.init.)
@pragma('vm:entry-point')
Future<void> firebaseBackgroundHandler(RemoteMessage message) async {
  // Laisse vide : Android affiche déjà la notif système.
}

class NotificationService {
  NotificationService._();

  /// Clé des « Données personnalisées » Firebase contenant le lien à ouvrir.
  static const String urlKey = 'url';

  static final FlutterLocalNotificationsPlugin _local =
      FlutterLocalNotificationsPlugin();

  /// Canal Android (obligatoire depuis Android 8) pour afficher les notifs
  /// quand l'app est au premier plan.
  static const AndroidNotificationChannel _channel = AndroidNotificationChannel(
    'high_importance_channel', // ← DOIT correspondre au manifest (default channel)
    'Notifications importantes',
    description: 'Annonces et rappels de Ing-Licence',
    importance: Importance.high,
  );

  /// À appeler une fois au démarrage (après Firebase.initializeApp).
  static Future<void> init() async {
    final messaging = FirebaseMessaging.instance;

    // 1) Permission (obligatoire sur Android 13+ et iOS).
    await messaging.requestPermission(alert: true, badge: true, sound: true);

    // 2) Init du plugin local + création du canal Android.
    //    onDidReceiveNotificationResponse : toucher d'une notif affichée par
    //    NOUS (app au premier plan) → on ouvre le lien éventuel (payload).
    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const darwinInit = DarwinInitializationSettings(
      // La permission est déjà demandée par Firebase Messaging (étape 1).
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    await _local.initialize(
      settings: const InitializationSettings(
        android: androidInit,
        iOS: darwinInit,
      ),
      onDidReceiveNotificationResponse: (response) =>
          _openUrl(response.payload),
    );
    await _local
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(_channel);

    // 3) Abonnement au topic « all » → tu envoies à TOUT LE MONDE d'un coup
    //    depuis la console Firebase, en ciblant ce topic.
    await messaging.subscribeToTopic('all');

    // 4) App AU PREMIER PLAN : Android n'affiche pas la notif tout seul,
    //    on la réaffiche nous-mêmes avec le plugin local, en gardant le lien
    //    dans le « payload » pour l'ouvrir au toucher.
    FirebaseMessaging.onMessage.listen((message) {
      final n = message.notification;
      if (n == null) return;
      _local.show(
        id: n.hashCode,
        title: n.title,
        body: n.body,
        payload: message.data[urlKey] as String?,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            _channel.id,
            _channel.name,
            channelDescription: _channel.description,
            importance: Importance.high,
            priority: Priority.high,
            icon: '@mipmap/ic_launcher',
          ),
        ),
      );
    });

    // 5) App EN ARRIÈRE-PLAN : l'utilisateur touche la notif système
    //    → l'app revient au premier plan → on ouvre le lien éventuel.
    FirebaseMessaging.onMessageOpenedApp.listen((message) {
      _openUrl(message.data[urlKey] as String?);
    });

    // 6) App FERMÉE : la notif touchée a lancé l'app → on récupère le
    //    message de lancement et on ouvre le lien éventuel.
    final initial = await messaging.getInitialMessage();
    if (initial != null) {
      _openUrl(initial.data[urlKey] as String?);
    }
  }

  /// Ouvre [url] dans l'application adaptée (Play Store, App Store,
  /// navigateur…). Ignore les valeurs vides ou invalides.
  static Future<void> _openUrl(String? url) async {
    if (url == null || url.trim().isEmpty) return;
    final uri = Uri.tryParse(url.trim());
    if (uri == null || !(uri.isScheme('https') || uri.isScheme('http') ||
        uri.isScheme('market') || uri.isScheme('itms-apps'))) {
      debugPrint('Lien de notification ignoré : $url');
      return;
    }
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (e) {
      debugPrint('Impossible d\'ouvrir le lien de notification : $e');
    }
  }
}