import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

class ContactsException implements Exception {
  final String message;
  final bool permissionDenied;

  const ContactsException(this.message, {this.permissionDenied = false});

  @override
  String toString() => message;
}

/// A phone number from the device address book, keyed by its private hash.
class ContactHash {
  final String hash;
  final String displayName;

  const ContactHash({required this.hash, required this.displayName});
}

/// Reads phone contacts from the device and turns numbers into private hashes.
///
/// SisterSOS only sends the hashes to its server. The server matches them
/// against the hashes registered by other accounts, so raw address-book
/// numbers are never uploaded and unmatched contacts stay private.
class ContactsService {
  static const MethodChannel _channel = MethodChannel('sistersos/contacts');

  /// Hashes the last 9 digits of a phone number. Must match server phoneKey().
  static String? hashPhone(String raw) {
    final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length < 7) return null;
    final last9 = digits.length > 9 ? digits.substring(digits.length - 9) : digits;
    return sha256.convert(utf8.encode('sistersos:phone:$last9')).toString();
  }

  /// Requests contacts permission and returns unique phone hashes with names.
  Future<List<ContactHash>> loadContactHashes() async {
    final status = await Permission.contacts.request();
    if (!status.isGranted) {
      throw ContactsException(
        status.isPermanentlyDenied || status.isRestricted
            ? 'Contacts permission is blocked. Open Settings > Apps > SisterSOS > Permissions to allow it.'
            : 'Allow contacts access to find family and friends on SisterSOS.',
        permissionDenied: true,
      );
    }
    List<dynamic>? rows;
    try {
      rows = await _channel.invokeListMethod<dynamic>('getContacts');
    } on PlatformException catch (error) {
      throw ContactsException(error.message ?? 'Could not read contacts on this device.');
    } on MissingPluginException {
      throw const ContactsException('Contacts sync is available in the Android app.');
    }
    final names = <String, String>{};
    for (final row in rows ?? const <dynamic>[]) {
      if (row is! Map) continue;
      final rawPhone = row['phone'];
      if (rawPhone is! String) continue;
      final hash = hashPhone(rawPhone);
      if (hash == null) continue;
      final name = row['name'] is String ? (row['name'] as String).trim() : '';
      if (!names.containsKey(hash) || (names[hash]!.isEmpty && name.isNotEmpty)) {
        names[hash] = name;
      }
    }
    final list = names.entries
        .map((e) => ContactHash(hash: e.key, displayName: e.value))
        .toList()
      ..sort((a, b) => a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase()));
    return list;
  }
}
