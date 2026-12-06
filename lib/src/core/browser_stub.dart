import 'package:http/http.dart' as http;

/// Cookies of the page (the App's CSRF cookie). Native and test builds have none.
String? readCookie(String name) => null;

final Map<String, String> _storage = <String, String>{};

String? readLocal(String key) => _storage[key];

void writeLocal(String key, String? value) {
  if (value == null) {
    _storage.remove(key);
  } else {
    _storage[key] = value;
  }
}

/// Full navigation to a same-origin path (sign-in, sign-out). No-op outside the browser.
void navigateTo(String url) {}

/// Opens a same-origin path of the App in a new tab. No-op outside the browser.
void openInNewTab(String url) {}

bool isPageVisible() => true;

/// Calls [listener] when the tab is shown or hidden; returns the cancel function.
void Function() listenVisibility(void Function(bool visible) listener) => () {};

/// `navigator.onLine`; always true outside the browser.
bool isOnline() => true;

/// Calls [listener] on browser `online`/`offline` events; returns the cancel function.
void Function() listenOnline(void Function(bool online) listener) => () {};

/// `navigator.setAppBadge` where the browser has it; a count of 0 clears the badge.
void setAppBadge(int count) {}

/// `navigator.userAgent` (names the device in the device list); empty outside the browser.
String userAgent() => '';

/// `navigator.language` (the browser language, used when the app language follows the system).
String language() => '';

void setDocumentTitle(String title) {}

/// HTTP client that always sends the session cookie.
http.Client createHttpClient() => http.Client();
