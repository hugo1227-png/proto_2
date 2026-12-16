// GUNDUA: only the official Google Maps JavaScript API is required on web.
(() => {
  let authFailed = false, loading = false, ready = false, source = null;
  let phase = 'missing-key';
  const report = () => ({ phase, ready, authFailed, loading,
    maps: typeof window.google?.maps?.Map,
    marker: typeof window.google?.maps?.Marker });
  window.gunduaMapsStatus = report;
  window.gunduaMapsReady = () => ready && !authFailed;
  window.gunduaMapsAuthFailed = () => authFailed;
  window.gm_authFailure = () => {
    authFailed = true; ready = false; loading = false; phase = 'auth-failed';
    console.error('[GUNDUA Maps] Google rejected authentication. Check the browser key, domain and billing.');
  };
  const complete = async () => {
    if (authFailed) return;
    try {
      if (typeof window.google?.maps?.importLibrary === 'function') {
        await window.google.maps.importLibrary('maps');
        await window.google.maps.importLibrary('marker');
      }
      if (authFailed) return;
      if (typeof window.google?.maps?.Map !== 'function' || typeof window.google?.maps?.Marker !== 'function') {
        throw new Error('Maps or marker library unavailable');
      }
      ready = true; phase = 'ready';
    } catch (_) {
      ready = false; phase = 'library-error';
    } finally { loading = false; }
  };
  window.gunduaGoogleMapsLoaded = complete;
  window.gunduaLoadMaps = (value) => {
    if (value) source = value;
    if (!source || loading || ready || authFailed) return;
    const url = new URL(source);
    if (url.origin !== 'https://maps.googleapis.com' || url.pathname !== '/maps/api/js' || !url.searchParams.get('key')) {
      phase = 'invalid-config'; return;
    }
    loading = true; phase = 'loading';
    if (typeof window.google?.maps?.importLibrary === 'function' || typeof window.google?.maps?.Map === 'function') {
      void complete(); return;
    }
    url.searchParams.set('loading', 'async');
    url.searchParams.set('callback', 'gunduaGoogleMapsLoaded');
    url.searchParams.set('libraries', 'maps,marker');
    const script = document.createElement('script');
    script.src = url.toString(); script.async = true;
    script.referrerPolicy = 'strict-origin-when-cross-origin';
    script.onerror = () => {
      script.remove(); loading = false; ready = false; phase = 'network-error';
    };
    document.head.appendChild(script);
  };
  window.gunduaRetryMaps = async () => { window.gunduaLoadMaps(); };
})();
