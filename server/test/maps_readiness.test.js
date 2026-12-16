import test from 'node:test';
import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import vm from 'node:vm';
const loader=await readFile(new URL('../../web/maps-readiness.js',import.meta.url),'utf8');
const bridge=await readFile(new URL('../../web/gundua-direct-map.js',import.meta.url),'utf8');
const url='https://maps.googleapis.com/maps/api/js?key=FAKE_TEST_KEY';
const flush=()=>new Promise(resolve=>setImmediate(resolve));
function setup(){
  const added=[];
  const window={};
  const document={createElement(){return {remove(){}};},head:{appendChild(s){added.push(s);}}};
  vm.runInNewContext(loader,{window,document,URL,console:{error(){}}});
  return {window,added};
}
test('direct loader loads Maps and marker libraries without clusterer, then handles auth failure',async()=>{
  const {window,added}=setup();
  assert.equal(window.gunduaMapsReady(),false);
  window.gunduaLoadMaps(url);window.gunduaLoadMaps(url);assert.equal(added.length,1);
  assert.equal(new URL(added[0].src).searchParams.get('loading'),'async');
  const libraries=[];
  window.google={maps:{Map:function(){},Marker:function(){},async importLibrary(name){libraries.push(name);}}};
  await window.gunduaGoogleMapsLoaded();
  assert.deepEqual(libraries,['maps','marker']);assert.equal(window.gunduaMapsReady(),true);
  window.gm_authFailure();assert.equal(window.gunduaMapsReady(),false);assert.equal(window.gunduaMapsStatus().phase,'auth-failed');
});
test('direct loader retries network failure without duplicate requests',async()=>{
  const {window,added}=setup();window.gunduaLoadMaps(url);added[0].onerror();
  assert.equal(window.gunduaMapsStatus().phase,'network-error');await window.gunduaRetryMaps();assert.equal(added.length,2);
  window.google={maps:{Map:function(){},Marker:function(){}}};await window.gunduaGoogleMapsLoaded();
  await window.gunduaRetryMaps();assert.equal(added.length,2);
});
test('direct HTML bridge waits for layout and manages markers, camera, disposal',()=>{
  let frame=0;const frames=new Map();const markers=[];const mapInstances=[];const events=[];
  const listener=(target,name,fn)=>{target.events[name]=fn;return {remove(){delete target.events[name];}}};
  class GMap{constructor(el,o){this.options=o;this.events={};this.center=o.center;this.zoom=o.zoom;mapInstances.push(this);}addListener(n,f){return listener(this,n,f);}getCenter(){return {lat:()=>this.center.lat,lng:()=>this.center.lng};}getZoom(){return this.zoom;}panTo(c){this.center=c;}setZoom(z){this.zoom=z;}setMapTypeId(t){this.type=t;}}
  class Marker{constructor(o){this.options=o;this.events={};this.map=o.map;markers.push(this);}addListener(n,f){return listener(this,n,f);}setMap(m){this.map=m;}}
  const window={gunduaMapsReady:()=>true,gunduaMapsAuthFailed:()=>false};
  const google={maps:{Map:GMap,Marker,SymbolPath:{CIRCLE:0},event:{clearInstanceListeners(m){m.events={};}}}};
  vm.runInNewContext(bridge,{window,google,requestAnimationFrame(fn){frames.set(++frame,fn);return frame;},cancelAnimationFrame(id){frames.delete(id);}});
  const runFrame=()=>{const f=[...frames.values()];frames.clear();for(const fn of f)fn();};
  const element={style:{},isConnected:false,clientWidth:400,clientHeight:300,replaceChildren(){this.cleared=true;}};
  const place={id:'a',lat:38,lng:-9,color:'#A63F30',title:'A'};
  const h=window.gunduaDirectMapCreate(element,38,-9,13,false,JSON.stringify([place]),()=>events.push('ready'),(lat,lng,z)=>events.push([lat,lng,z]),id=>events.push(id),e=>assert.fail(e));
  runFrame();assert.equal(mapInstances.length,0);element.isConnected=true;runFrame();assert.equal(mapInstances.length,1);
  h.map.events.idle();assert.deepEqual(events,['ready',[38,-9,13]]);markers[0].events.click();assert.equal(events[2],'a');
  window.gunduaDirectMapUpdate(h,JSON.stringify([place]),true);assert.equal(markers.length,1);assert.equal(h.map.type,'satellite');
  window.gunduaDirectMapMove(h,39,-8,14);h.map.events.idle();assert.deepEqual(events[3],[39,-8,14]);
  window.gunduaDirectMapUpdate(h,'[]',false);assert.equal(markers[0].map,null);window.gunduaDirectMapDispose(h);assert.equal(element.cleared,true);assert.equal(h.map,null);
});
