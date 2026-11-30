import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

/// Encrypts a setup command for the camera: nonce(12) | AES-256-GCM ciphertext | tag(16),
/// key = SHA-256(API token). Matches ble_setup.cpp.
Future<Uint8List> encryptCommand(String token, Map<String, dynamic> command) async {
  final keyBytes = (await Sha256().hash(utf8.encode(token))).bytes;
  final algo = AesGcm.with256bits();
  final box = await algo.encrypt(utf8.encode(jsonEncode(command)), secretKey: SecretKey(keyBytes), nonce: algo.newNonce());
  return Uint8List.fromList([...box.nonce, ...box.cipherText, ...box.mac.bytes]);
}
