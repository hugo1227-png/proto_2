import test from 'node:test';
import assert from 'node:assert/strict';
import {loadSchemaContract,schemaProblems,validateSchema} from '../src/schema.js';
import {drainPush} from '../src/push.js';
import {createApp} from '../src/app.js';
import {requireUser} from '../src/auth.js';

// Synthetic metadata representing a MySQL 8 instance. This tests the validator,
// not the execution of the actual DDL; real MySQL remains an integration check.
function metadataFor(contract){const m={tables:[],columns:[],indexes:[],foreign:[],checks:[]};for(const [table,t] of Object.entries(contract)){
 m.tables.push({table_name:table,engine:'InnoDB'});
 for(const [column,c] of Object.entries(t.columns))m.columns.push({table_name:table,column_name:column,column_type:c.type,is_nullable:c.nullable?'YES':'NO',extra:c.auto?'auto_increment':''});
 for(const [i,index] of t.indexes.entries())for(const [j,col] of index.columns.entries())m.indexes.push({table_name:table,index_name:index.kind==='PRIMARY KEY'?'PRIMARY':`index_${i}`,seq_in_index:j+1,column_name:col,non_unique:index.kind==='INDEX'?1:0,sub_part:null,is_visible:'YES'});
 for(const [i,fk] of t.foreign.entries())for(const [j,col] of fk.columns.entries())m.foreign.push({table_name:table,constraint_name:`fk_${i}`,column_name:col,ordinal_position:j+1,referenced_table_name:fk.table,referenced_column_name:fk.references[j],referenced_table_schema:'gundua',table_schema:'gundua',delete_rule:fk.deleteRule});
 for(const check of t.checks)m.checks.push({table_name:table,enforced:'YES',check_clause:`((${check}))`});
 }m.indexes.push({table_name:'users',index_name:'uq_users_username_nonempty',non_unique:0,is_visible:'YES',expression:"nullif(lower(trim(`username`)),_utf8mb4'')",seq_in_index:1,column_name:null});return m;}
test('schema contract covers all canonical tables and accepts compatible metadata',async()=>{const c=await loadSchemaContract();assert.equal(Object.keys(c).length,31);assert.equal(c.push_deliveries.foreign[0].table,'social_notifications');assert.deepEqual(schemaProblems(c,metadataFor(c)),[]);});
test('schema validation identifies missing tables, columns, unique keys, foreign keys and checks',async()=>{const c=await loadSchemaContract();const m=metadataFor(c);m.tables=m.tables.filter(x=>x.table_name!=='favorites');m.columns=m.columns.filter(x=>!(x.table_name==='community_places'&&x.column_name==='author_id'));m.columns.find(x=>x.table_name==='users'&&x.column_name==='email').column_type='varchar(20)';m.indexes=m.indexes.filter(x=>!(x.table_name==='social_notifications'&&x.non_unique===0&&x.index_name!=='PRIMARY'));m.foreign.find(x=>x.table_name==='visits').delete_rule='RESTRICT';m.checks.find(x=>x.table_name==='reviews').enforced='NO';const errors=schemaProblems(c,m).join('\n');for(const pattern of [/favorites: tabela/,/community_places.author_id/,/users.email/,/social_notifications: UNIQUE KEY/,/visits: FK/,/reviews: CHECK/])assert.match(errors,pattern);});
test('schema startup rejects unindexed profiles even with valid metadata',async()=>{const c=await loadSchemaContract();const m=metadataFor(c);const db={query:async sql=>[sql.includes('SELECT VERSION()')?[{version:'8.4.0'}]:sql.includes('information_schema.TABLES')?m.tables:sql.includes('information_schema.COLUMNS')?m.columns:sql.includes('information_schema.STATISTICS')?m.indexes:sql.includes('information_schema.KEY_COLUMN_USAGE')?m.foreign:sql.includes('information_schema.TABLE_CONSTRAINTS')?m.checks:[{user_id:'pending'}]]};await assert.rejects(validateSchema(db),e=>e.code==='GUNDUA_SCHEMA'&&/migrate:performance/.test(e.message));});
test('health returns 503 without leaking schema diagnostics',async()=>{const {server}=createApp({db:{query:async()=>[[{ok:1}]]},checkSchema:async()=>{throw Error('private schema error');}});await new Promise(r=>server.listen(0,'127.0.0.1',r));try{const r=await fetch(`http://127.0.0.1:${server.address().port}/api/v1/health`);assert.equal(r.status,503);assert.equal((await r.json()).status,'unavailable');}finally{await new Promise(r=>server.close(r));}});
test('protected requests reject a different account in a shared browser cookie',async()=>{const db={execute:async()=>[[{id:'other'}]]};await assert.rejects(requireUser(db,{headers:{authorization:'Bearer '+'a'.repeat(64),'x-gundua-account':'original'}}),e=>e.status===401);assert.equal((await requireUser(db,{headers:{authorization:'Bearer '+'a'.repeat(64),'x-gundua-account':'other'}})).id,'other');});
function pushFixture(){const ledger=new Map(),event={id:'n',recipient_id:'r',actor_id:'a',kind:'like',push_attempts:0};let done=false;const devices=[{token:'first',token_hash:'h1',session_hash:'s1'},{token:'second',token_hash:'h2',session_hash:'s2'}];const key=v=>v.slice(0,3).join(':');const result=x=>[x,[]],write=n=>result({affectedRows:n});const db={execute:async(sql,v=[])=>{
 if(sql.startsWith('SELECT id,recipient_id'))return result(done?[]:[{...event}]);
 if(sql.startsWith('UPDATE social_notifications SET push_after=DATE_ADD')){event.push_attempts++;return write(1);}
 if(sql.startsWith('UPDATE social_notifications SET push_after=NULL WHERE id=')){done=true;return write(1);}
 if(sql.startsWith('SELECT settings'))return result([{settings:{enabled:true,likes:true}}]);
 if(sql.startsWith('SELECT 1 FROM user_blocks'))return result([]);
 if(sql.startsWith('SELECT d.token,d.token_hash'))return result(devices);
 if(sql.startsWith('INSERT INTO push_deliveries')){if(!ledger.has(key(v)))ledger.set(key(v),{status:'retry',attempts:0});return write(1);}
 if(sql.startsWith("UPDATE push_deliveries SET status='sending'")){const row=ledger.get(key(v));if(row.status!=='retry'||row.attempts>=5)return write(0);row.status='sending';row.attempts++;return write(1);}
 if(sql.startsWith('SELECT status,attempts'))return result([ledger.get(key(v))]);
 if(sql.startsWith('SELECT d.token FROM'))return result(devices.filter(d=>d.token_hash===v[0]&&d.session_hash===v[2]));
 if(sql.startsWith('UPDATE push_deliveries SET status=?')){ledger.get(key(v.slice(1))).status=v[0];return write(1);}
 return write(1);
 }};return {db,ledger,event,isDone:()=>done};}
test('partial FCM failure does not resend a successfully delivered device',async()=>{const f=pushFixture(),sent=[];let fail=true;const sender=async(n,t)=>{sent.push(t);if(t==='second'&&fail)throw Error('timeout');return 'sent';};await drainPush(f.db,sender);assert.equal(f.isDone(),false);assert.equal(f.ledger.get('n:h1:s1').status,'sent');assert.equal(f.ledger.get('n:h2:s2').status,'retry');fail=false;await drainPush(f.db,sender);assert.equal(f.isDone(),true);assert.deepEqual(sent,['first','second','second']);});
test('invalid device token is terminal and does not block delivery to another device',async()=>{const f=pushFixture(),sent=[];await drainPush(f.db,async(n,t)=>{sent.push(t);return t==='first'?'invalid':'sent';});assert.deepEqual(sent,['first','second']);assert.equal(f.ledger.get('n:h1:s1').status,'invalid');assert.equal(f.ledger.get('n:h2:s2').status,'sent');assert.equal(f.isDone(),true);});
