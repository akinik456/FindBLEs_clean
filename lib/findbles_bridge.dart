import 'dart:async';
import 'package:flutter/services.dart';

class FindBlesBridge {
  static const MethodChannel _control = MethodChannel('findbles/control');
  static const EventChannel _events = EventChannel('findbles/events');

  static Stream<Map<dynamic, dynamic>> events() =>
      _events.receiveBroadcastStream().map((e) => e as Map);

  static Future<void> start() => _control.invokeMethod('start');
  static Future<void> stop() => _control.invokeMethod('stop');
  static Future<String> ping() async => (await _control.invokeMethod('ping')) as String;
}
