import 'dart:io';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:http/http.dart' as http; // <--- ADDED MISSING IMPORT
import 'firebase_options.dart'; 

// Your existing page imports
import 'pages/home.dart';
import 'pages/login.dart';

// 1. Background message handler
@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  print("Handling a background message: ${message.messageId}");
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  HttpOverrides.global = MyHttpOverrides();

  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);

  FirebaseMessaging messaging = FirebaseMessaging.instance;
  NotificationSettings settings = await messaging.requestPermission(
    alert: true,
    badge: true,
    sound: true,
  );

  if (settings.authorizationStatus == AuthorizationStatus.authorized) {
    print('✅ User granted notification permission');
  } else {
    print('❌ User declined or has not accepted permission');
  }

  String? token = await messaging.getToken();
  print('========================================');
  print('YOUR FCM TOKEN: $token');
  print('========================================');

  // <--- ADDED: Automatically save the token to your PHP backend
  await _saveFcmTokenToServer(token); 

  FirebaseMessaging.onMessage.listen((RemoteMessage message) {
    print('Got a message whilst in the foreground!');
    print('Title: ${message.notification?.title}');
    print('Body: ${message.notification?.body}');
  });

  runApp(MyApp());
}

// <--- ADDED: Function to send token to save_fcm_token.php
Future<void> _saveFcmTokenToServer(String? token) async {
  if (token == null) return;
  
  try {
    final prefs = await SharedPreferences.getInstance();
    final shopid = prefs.getString('username'); // This matches the 'username' key you save on login

    if (shopid != null && shopid.isNotEmpty) {
      final response = await http.post(
        Uri.parse('https://blueichor.org/save_fcm_token.php'),
        body: {
          'username': shopid,
          'fcm_token': token,
        },
      );
      print('Server response for token save: ${response.body}');
    } else {
      print('No shopid found in preferences yet. Token will be saved on next login.');
    }
  } catch (e) {
    print('❌ Failed to save FCM token to server: $e');
  }
}

class MyApp extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: CheckLogin(),
      debugShowCheckedModeBanner: false,
    );
  }
}

class CheckLogin extends StatefulWidget {
  @override
  _CheckLoginState createState() => _CheckLoginState();
}

class _CheckLoginState extends State<CheckLogin> {
  @override
  void initState() {
    super.initState();
    _checkForUsername();
  }

  Future<void> _checkForUsername() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    String? username = prefs.getString('username');

    if (username == null) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (context) => LoginPag()),
      );
    } else {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (context) => HomePage()),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: CircularProgressIndicator(),
      ),
    );
  }
}

class MainPage extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Main Page'),
      ),
      body: Center(
        child: Text('Main Page Content'),
      ),
    );
  }
}