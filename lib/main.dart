import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:qr_code_scanner/qr_code_scanner.dart';
import 'package:cryptography/cryptography.dart';

void main() => runApp(QRScannerApp());

class QRScannerApp extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'QR Access Scanner',
      theme: ThemeData.dark(),
      home: QRViewExample(),
    );
  }
}

class QRViewExample extends StatefulWidget {
  @override
  State<StatefulWidget> createState() => _QRViewExampleState();
}

class _QRViewExampleState extends State<QRViewExample> {
  final GlobalKey qrKey = GlobalKey(debugLabel: 'QR');
  QRViewController? controller;
  bool _scanned = false;

  // Put your Fernet key here (from the QR generator script)
  final String base64FernetKey = 'YOUR_FERNET_KEY_HERE';

  @override
  void dispose() {
    controller?.dispose();
    super.dispose();
  }

  Future<void> _handleScan(String data) async {
    if (_scanned) return;
    _scanned = true;

    try {
      final keyBytes = base64.decode(base64FernetKey);
      final secretKey = SecretKey(keyBytes);
      final algorithm = AesGcm.with256bits();

      final encryptedBytes = base64.decode(data);

      // Extract IV and ciphertext for Fernet format (you can also switch to raw AES+IV if needed)
      final decrypted = await algorithm.decrypt(
        SecretBox.fromConcatenation(
          encryptedBytes,
          nonceLength: 12,
          macLength: 16, // Default Fernet IV length
        ),
        secretKey: secretKey,
      );

      final decoded = utf8.decode(decrypted);
      final json = jsonDecode(decoded);

      final payload = json['payload'];
      final sign = json['sign'];

      final computedSignature = await _hmacSha256(jsonEncode(payload));

      if (sign == computedSignature) {
        _showResult("✅ Access Granted", Colors.green);
      } else {
        _showResult("❌ Access Denied (Invalid Signature)", Colors.red);
      }
    } catch (e) {
      _showResult("❌ Error: ${e.toString()}", Colors.orange);
    }

    await Future.delayed(Duration(seconds: 3));
    _scanned = false;
  }

  Future<String> _hmacSha256(String data) async {
    final hmac = Hmac.sha256();
    final secretKey = SecretKey(utf8.encode('my_super_secret_key_123'));
    final mac = await hmac.calculateMac(utf8.encode(data), secretKey: secretKey);
    return mac.bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  void _showResult(String message, Color color) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: color,
        content: Text(message, style: TextStyle(fontSize: 22)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: QRView(
        key: qrKey,
        onQRViewCreated: (ctrl) {
          controller = ctrl;
          controller!.scannedDataStream.listen((scanData) {
            _handleScan(scanData.code ?? "");
          });
        },
      ),
    );
  }
}
