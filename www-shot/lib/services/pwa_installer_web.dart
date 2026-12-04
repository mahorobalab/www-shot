import 'dart:js_interop';

enum PwaInstallResult {
  accepted,
  dismissed,
  alreadyInstalled,
  unavailable,
}

@JS('__wwwShotPromptInstall')
external JSPromise<JSString>? _jsPromptInstall();

class PwaInstaller {
  const PwaInstaller._();

  static Future<PwaInstallResult> promptInstall() async {
    final JSPromise<JSString>? promise = _jsPromptInstall();
    if (promise == null) {
      return PwaInstallResult.unavailable;
    }

    final String result = (await promise.toDart).toDart;
    switch (result) {
      case 'accepted':
        return PwaInstallResult.accepted;
      case 'dismissed':
        return PwaInstallResult.dismissed;
      case 'installed':
        return PwaInstallResult.alreadyInstalled;
      default:
        return PwaInstallResult.unavailable;
    }
  }
}
