import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:mqtt_client/mqtt_client.dart';
import 'package:mqtt_client/mqtt_server_client.dart';
import 'package:vibration/vibration.dart';
import 'package:audioplayers/audioplayers.dart';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

Future<void> backgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();
  print("Background Notification: ${message.notification?.title}");
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();
  FirebaseMessaging.onBackgroundMessage(backgroundHandler);
  runApp(ElderlyApp());
}

class ElderlyApp extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: "Elderly Monitor",
      theme: ThemeData.dark(),
      home: Dashboard(),
    );
  }
}

class Dashboard extends StatefulWidget {
  @override
  _DashboardState createState() => _DashboardState();
}

class _DashboardState extends State<Dashboard> {

  late MqttServerClient client;

  double temperature = 0;
  double humidity = 0;
  int motion = 0;
  int fall = 0;
  int sos = 0;

  bool alarmActive = false;
  final player = AudioPlayer();

  // ===== MQTT =====
  Future<void> setupMQTT() async {

    client = MqttServerClient(
        'test.mosquitto.org', // 🔥 FIX: dùng internet broker
        'flutter_${DateTime.now().millisecondsSinceEpoch}'
    );

    client.port = 1883;
    client.keepAlivePeriod = 20;
    client.logging(on: true);

    client.onConnected = () {
      print("MQTT Connected");
      client.subscribe("elderly/data", MqttQos.atMostOnce);
    };

    client.onDisconnected = () {
      print("MQTT Disconnected");
    };

    try {
      await client.connect();
    } catch (e) {
      print("MQTT Error: $e");
      client.disconnect();
    }

    client.updates!.listen((List<MqttReceivedMessage<MqttMessage>> events) {

      final MqttPublishMessage recMess =
      events[0].payload as MqttPublishMessage;

      final payload = MqttPublishPayload.bytesToStringAsString(
          recMess.payload.message);

      print("MQTT Data: $payload");

      final data = jsonDecode(payload);

      setState(() {
        temperature = (data["temperature"] ?? 0).toDouble();
        humidity = (data["humidity"] ?? 0).toDouble();
        motion = data["motion"] ?? 0;
        fall = data["fall"] ?? 0;
        sos = data["sos"] ?? 0;
      });

      if(fall == 1 || sos == 1){
        alarm();
      }

    });
  }

  void subscribeTopic() async {
    FirebaseMessaging messaging = FirebaseMessaging.instance;

    await messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );

    await messaging.subscribeToTopic("elderly");
  }

  @override
  void initState() {
    super.initState();

    subscribeTopic();
    setupMQTT();

    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      print("Notification received");
    });
  }

  Future<void> alarm() async {

    if(alarmActive) return;

    alarmActive = true;

    if(await Vibration.hasVibrator() ?? false){
      Vibration.vibrate(duration:2000);
    }

    await player.play(AssetSource("alarm.mp3"));

    Future.delayed(Duration(seconds:5), (){
      alarmActive = false;
    });
  }

  Widget card(String title,String value,Color color){
    return Container(
      margin: EdgeInsets.all(8),
      padding: EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Color(0xFF1e293b),
        borderRadius: BorderRadius.circular(15),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children:[
          Text(title,style: TextStyle(fontSize:16)),
          SizedBox(height:8),
          Text(
            value,
            style: TextStyle(
                fontSize:22,
                color:color,
                fontWeight:FontWeight.bold
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {

    return Scaffold(

      backgroundColor: sos == 1 ? Colors.red : Color(0xFF0f172a),

      appBar: AppBar(
        title: Text("Elderly Monitoring"),
        centerTitle: true,
      ),

      body: Stack(
        children:[

          GridView.count(
            crossAxisCount: 2,
            childAspectRatio: 1.1,
            padding: EdgeInsets.all(10),
            children:[

              card("Temperature","${temperature.toStringAsFixed(1)} °C",Colors.orange),

              card("Humidity","${humidity.toStringAsFixed(1)} %",Colors.blue),

              card(
                  "Motion",
                  motion==1?"Detected":"No Motion",
                  motion==1?Colors.green:Colors.grey
              ),

              card(
                  "Fall Detection",
                  fall==1?"FALL DETECTED":"SAFE",
                  fall==1?Colors.red:Colors.green
              ),

              card(
                  "SOS",
                  sos==1?"SOS ALERT":"NORMAL",
                  sos==1?Colors.red:Colors.green
              ),

            ],
          ),

          if(sos == 1 || fall == 1)
            Container(
              color: Colors.black.withOpacity(0.8),
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children:[
                    Icon(Icons.warning,color:Colors.red,size:120),
                    SizedBox(height:20),
                    Text(
                      sos == 1 ? "SOS ALERT" : "FALL DETECTED",
                      style:TextStyle(
                          fontSize:36,
                          color:Colors.red,
                          fontWeight:FontWeight.bold
                      ),
                    ),
                  ],
                ),
              ),
            )

        ],
      ),
    );
  }
}