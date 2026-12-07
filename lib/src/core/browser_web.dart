import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:http/browser_client.dart';
import 'package:http/http.dart' as http;
import 'package:web/web.dart' as web;

/// Value of a page cookie (the App's CSRF cookie is readable by design).
String? readCookie(String name) {
  try {
    final prefix = '${Uri.encodeComponent(name)}=';
    for (final part in web.document.cookie.split(';')) {
      final item = part.trim();
      if (item.startsWith(prefix)) {
        return Uri.decodeComponent(item.substring(prefix.length));
      }
    }
  } catch (_) {
    // Blocked or malformed cookies read as absent.
  }
  return null;
}

String? readLocal(String key) {
  try {
    return web.window.localStorage.getItem(key);
  } catch (_) {
    return null;
  }
}

void writeLocal(String key, String? value) {
  try {
    if (value == null) {
      web.window.localStorage.removeItem(key);
    } else {
      web.window.localStorage.setItem(key, value);
    }
  } catch (_) {
    // Storage may be blocked; the choice then lasts for this page only.
  }
}

void navigateTo(String url) => web.window.location.assign(url);

void openInNewTab(String url) {
  web.window.open(url, '_blank', 'noopener');
}

bool isPageVisible() => web.document.visibilityState == 'visible';

void Function() listenVisibility(void Function(bool visible) listener) {
  final callback = ((web.Event _) => listener(isPageVisible())).toJS;
  web.document.addEventListener('visibilitychange', callback);
  return () => web.document.removeEventListener('visibilitychange', callback);
}

bool isOnline() {
  try {
    return web.window.navigator.onLine;
  } catch (_) {
    return true;
  }
}

void Function() listenOnline(void Function(bool online) listener) {
  final onOnline = ((web.Event _) => listener(true)).toJS;
  final onOffline = ((web.Event _) => listener(false)).toJS;
  web.window.addEventListener('online', onOnline);
  web.window.addEventListener('offline', onOffline);
  return () {
    web.window.removeEventListener('online', onOnline);
    web.window.removeEventListener('offline', onOffline);
  };
}

void setAppBadge(int count) {
  try {
    final JSObject navigator = web.window.navigator;
    final method = count > 0 ? 'setAppBadge' : 'clearAppBadge';
    if (!navigator.has(method)) return;
    final result = count > 0
        ? navigator.callMethod<JSAny?>(method.toJS, count.toJS)
        : navigator.callMethod<JSAny?>(method.toJS);
    if (result.isA<JSPromise<JSAny?>>()) {
      (result as JSPromise<JSAny?>).toDart.then<void>((_) {}, onError: (_) {});
    }
  } catch (_) {
    // The badge is optional.
  }
}

String userAgent() => web.window.navigator.userAgent;

String language() => web.window.navigator.language;

void setDocumentTitle(String title) {
  web.document.title = title;
}

http.Client createHttpClient() => BrowserClient()..withCredentials = true;
