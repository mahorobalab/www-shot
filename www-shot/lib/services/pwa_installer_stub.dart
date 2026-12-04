enum PwaInstallResult {
  accepted,
  dismissed,
  alreadyInstalled,
  unavailable,
}

class PwaInstaller {
  const PwaInstaller._();

  static Future<PwaInstallResult> promptInstall() async {
    return PwaInstallResult.alreadyInstalled;
  }
}
