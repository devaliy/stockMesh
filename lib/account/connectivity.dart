import 'dart:async';
import 'dart:io';

/// Answers "is there working internet right now?" — needed before the three
/// flows that email an OTP (registration, Owner PIN reset, email change).
/// Everything else in StockMesh works offline.
abstract interface class ConnectivityChecker {
  Future<bool> hasInternet();
}

/// Resolves a host name: succeeds only with real upstream connectivity (a
/// Wi-Fi network with no internet, like a Hub hotspot, fails it).
class DnsConnectivityChecker implements ConnectivityChecker {
  DnsConnectivityChecker({this.host = 'one.one.one.one'});

  final String host;

  @override
  Future<bool> hasInternet() async {
    try {
      final result = await InternetAddress.lookup(host)
          .timeout(const Duration(seconds: 5));
      return result.isNotEmpty && result.first.rawAddress.isNotEmpty;
    } on SocketException {
      return false;
    } on TimeoutException {
      return false;
    }
  }
}
