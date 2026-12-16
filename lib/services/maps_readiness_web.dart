import 'dart:js_interop';

@JS('gunduaMapsReady')
external JSBoolean _ready();
@JS('gunduaMapsAuthFailed')
external JSBoolean _authFailed();
bool mapsReady() {
  try {
    return _ready().toDart;
  } catch (_) {
    return false;
  }
}

bool mapsAuthFailed() {
  try {
    return _authFailed().toDart;
  } catch (_) {
    return false;
  }
}

@JS('gunduaRetryMaps')
external JSPromise<JSAny?> _retry();
void retryMaps() {
  try {
    _retry();
  } catch (_) {
    /* fallback remains available */
  }
}
