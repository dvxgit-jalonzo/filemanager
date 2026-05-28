import 'package:flutter/services.dart';

class SmsService {
  static const _channel = MethodChannel('sms_channel');

  /// Get available SIMs
  static Future<List<Map>> getSimCards() async {
    final result = await _channel.invokeMethod('getSimCards');
    return List<Map>.from(result);
  }

  /// Send SMS using selected SIM subscriptionId
  static Future<String> sendSms({
    required int subscriptionId,
    required String number,
    required String message,
  }) async {
    final result = await _channel.invokeMethod('sendSms', {
      'subscriptionId': subscriptionId,
      'number': number,
      'message': message,
    });

    return result;
  }
}