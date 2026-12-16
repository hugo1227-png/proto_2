import test from 'node:test';
import assert from 'node:assert/strict';
import { estimate, features, jaccard, TRIALS } from '../src/matching.js';
const f=(interests,rows=[])=>features(interests,rows);
test('matching: Jaccard, normalization, missing evidence and extremes',()=>{
  assert.equal(jaccard(new Set(['a','b']),new Set(['b','c'])),1/3);
  assert.equal(estimate(f(''),f('Museu'),'a','b'),null);
  assert.equal(estimate(f('  CULTÚRA, museus '),f('museus,cultura'),'a','b').score,100);
  assert.equal(estimate(f('praias'),f('museus'),'a','b').score,0);
  const a=f('',[{kind:'favorite',place_id:'p1',category:'Museus'}]);
  const b=f('',[{kind:'favorite',place_id:'p1',category:'Museu'}]);
  assert.deepEqual(estimate(a,b,'a','b'),{score:100,trials:TRIALS,criteria:2});
});
test('matching: reproducible, symmetric, estimates weighted similarity',()=>{
  const a=f('museus, praia',[{kind:'favorite',place_id:'p1',category:'museu'},{kind:'visit',place_id:'p2',category:'praia'}]);
  const b=f('museus',[{kind:'favorite',place_id:'p1',category:'museus'},{kind:'visit',place_id:'p3',category:'praia'}]);
  // 40*1 + 25*1 + 20*0 + 15*.5 = 72.5%.
  const result=estimate(a,b,'a','b');
  assert.deepEqual(result,estimate(b,a,'b','a'));
  assert.deepEqual(result,estimate(a,b,'a','b'));
  assert.ok(Math.abs(result.score-72.5)<7);
});
