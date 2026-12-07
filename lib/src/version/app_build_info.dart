/// Stamped from pubspec.yaml by scripts/release-conversations-app.sh on every release.
const appBuildInfo = AppBuildInfo(
  product: "mnscloud-conversations-app",
  version: "0.1.11",
);

class AppBuildInfo {
  const AppBuildInfo({required this.product, required this.version});

  final String product;
  final String version;
}
