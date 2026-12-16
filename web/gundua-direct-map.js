// Direct HTML platform view: no google_maps_flutter_web controller or clusterer.
(() => {
  function sync(handle) {
    if (!handle.map || handle.disposed) return;
    const wanted = new Set();
    for (const p of handle.places) {
      if (!Number.isFinite(p.lat) || !Number.isFinite(p.lng)) continue;
      wanted.add(p.id);
      let entry = handle.markers.get(p.id);
      const style = JSON.stringify([p.lat, p.lng, p.title, p.color, p.selected]);
      if (entry?.style === style) continue;
      if (entry) { entry.listener.remove(); entry.marker.setMap(null); }
      const marker = new google.maps.Marker({map: handle.map,
        position: {lat:p.lat,lng:p.lng}, title:p.title,
        zIndex: p.selected ? 1000 : undefined,
        icon: {path:google.maps.SymbolPath.CIRCLE,scale:p.selected?10:7,
          fillColor:p.color,fillOpacity:1,strokeColor:'#ffffff',strokeWeight:2}});
      const listener = marker.addListener('click', () => { if (!handle.disposed) handle.onTap(p.id); });
      handle.markers.set(p.id,{marker,listener,style});
    }
    for (const [id, entry] of handle.markers) {
      if (!wanted.has(id)) { entry.listener.remove(); entry.marker.setMap(null); handle.markers.delete(id); }
    }
  }
  window.gunduaDirectMapCreate = (element, lat, lng, zoom, satellite, places, onReady, onCamera, onTap, onError) => {
    const handle = {element, places:JSON.parse(places), onTap, markers:new Map(), map:null, disposed:false,
      frame:0, listeners:[], center:{lat,lng}, zoom, satellite};
    element.style.width='100%'; element.style.height='100%';
    const deadline = Date.now()+25000;
    const start = () => {
      if (handle.disposed) return;
      if (!element.isConnected || !element.clientWidth || !element.clientHeight || !window.gunduaMapsReady()) {
        if (window.gunduaMapsAuthFailed() || Date.now()>deadline) { onError('Google Maps indisponível ou contentor sem dimensões.'); return; }
        handle.frame=requestAnimationFrame(start); return;
      }
      try {
        handle.map = new google.maps.Map(element,{center:handle.center,zoom:handle.zoom,
          mapTypeId:handle.satellite?'satellite':'roadmap',disableDefaultUI:true,
          gestureHandling:'greedy',clickableIcons:false,tilt:0});
        sync(handle);
        let first = true;
        handle.listeners.push(handle.map.addListener('idle', () => {
          if (handle.disposed) return;
          if (first) {first=false; onReady();}
          const c=handle.map.getCenter();
          if (c) onCamera(c.lat(),c.lng(),handle.map.getZoom() ?? handle.zoom);
        }));
      } catch (_) { onError('Falha ao criar Google Maps. Consulta a consola.'); }
    };
    handle.frame=requestAnimationFrame(start);
    return handle;
  };
  window.gunduaDirectMapUpdate = (handle, places, satellite) => {
    if (handle.disposed) return;
    handle.places=JSON.parse(places);
    if (handle.satellite!==satellite) {
      handle.satellite=satellite;
      handle.map?.setMapTypeId(satellite?'satellite':'roadmap');
    }
    sync(handle);
  };
  window.gunduaDirectMapMove = (handle, lat, lng, zoom) => {
    if (handle.disposed) return;
    handle.center={lat,lng}; handle.zoom=zoom;
    if (handle.map) {handle.map.panTo(handle.center);handle.map.setZoom(zoom);}
  };
  window.gunduaDirectMapDispose = (handle) => {
    handle.disposed=true;cancelAnimationFrame(handle.frame);
    for (const l of handle.listeners) l.remove();
    for (const entry of handle.markers.values()) {entry.listener.remove();entry.marker.setMap(null);}
    handle.markers.clear();
    if (handle.map) google.maps.event.clearInstanceListeners(handle.map);
    handle.map=null;
    handle.element.replaceChildren();
  };
})();
