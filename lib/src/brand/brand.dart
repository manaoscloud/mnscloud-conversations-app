import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../version/client_identity.dart';
import 'brand_dom.dart';

/// Brand of the host (the App theme of the tenant domain, `?app=app`): logo, colors and name. Null
/// fields keep the MNSCloud defaults.
class Brand {
  const Brand({
    this.title,
    this.logoUrl,
    this.faviconUrl,
    this.primaryColor,
    this.login = const {},
  });

  final String? title;
  final String? logoUrl;
  final String? faviconUrl;
  final Color? primaryColor;
  final Map<String, dynamic> login;

  static String? safeLink(Object? value) {
    if (value is! String) return null;
    final uri = Uri.tryParse(value);
    return uri != null &&
            uri.scheme == 'https' &&
            uri.host.isNotEmpty &&
            uri.userInfo.isEmpty
        ? value
        : null;
  }

  /// Body of `GET /public/theme/context?app=app`: `{ data: { context: {...} | null } }`.
  static Brand? fromResponse(dynamic body) {
    final data = body is Map ? body['data'] : null;
    final context = data is Map ? data['context'] : null;
    if (context is! Map) return null;
    String? text(Object? value) {
      final result = value?.toString().trim();
      return result == null || result.isEmpty ? null : result;
    }

    return Brand(
      title: text(context['PageTitle']),
      login: context['LoginAppearance'] is Map
          ? Map<String, dynamic>.from(context['LoginAppearance'])
          : const {},
      logoUrl: safeImageUrl(text(context['LogoUrl'])),
      faviconUrl: safeImageUrl(text(context['FaviconUrl'])),
      primaryColor: parseHexColor(text(context['PrimaryColor'])),
    );
  }

  /// Only images uploaded to the theme (same origin) or https addresses are shown.
  static String? safeImageUrl(String? url) {
    if (url == null) return null;
    if (RegExp(r'^/api/v1/public/theme/assets/[0-9a-f]{32}$').hasMatch(url)) {
      return url;
    }
    final uri = Uri.tryParse(url);
    return uri != null && uri.scheme == 'https' && uri.host.isNotEmpty
        ? url
        : null;
  }

  static Color? parseHexColor(String? value) {
    final match = RegExp(r'^#([0-9a-fA-F]{6})$').firstMatch(value ?? '');
    return match == null
        ? null
        : Color(0xFF000000 | int.parse(match.group(1)!, radix: 16));
  }
}

/// Brand of the current host; null keeps the MNSCloud defaults.
final ValueNotifier<Brand?> appBrand = ValueNotifier<Brand?>(null);

/// Loads the App brand of the domain. Never blocks or fails the client.
Future<void> loadAppBrand({http.Client? client}) async {
  final base = normalizedApiBase();
  final http.Client http0 = client ?? http.Client();
  try {
    final response = await http0
        .get(
          Uri.parse('$base/public/theme/context?app=app'),
          headers: clientHeaders(),
        )
        .timeout(const Duration(seconds: 5));
    if (response.statusCode != 200) return;
    final brand = Brand.fromResponse(jsonDecode(response.body));
    if (brand == null) return;
    final favicon = brand.faviconUrl;
    if (favicon != null) applyFavicon(favicon);
    appBrand.value = brand;
  } catch (_) {
    // No brand: the MNSCloud defaults stay.
  } finally {
    if (client == null) http0.close();
  }
}
