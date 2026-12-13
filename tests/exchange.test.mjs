import test from 'node:test'
import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {run_json} from '../_build/host/engine.mjs'
test('three members: each phi pair gets Q * phi2; MGL divides across pairs',()=>{
 const three=source.replace('</members>','<basic-event name="third"/></members>')
 function run(model,factors){
  const fs='<factors>'+factors.map(f=>'<factor><float value="'+f+'"/></factor>').join('')+'</factors>'
  const xml=three.replace('beta-factor',model).replace(/<factor .*?<\/factor>/,fs)
  return get('probability',xml)
 }
 // At level two, only the shared pair or both other pairs can cause the outage.
 near(run('phi-factor',[0,1,0]),.1+.9*.1*.1)
 for(const p of [run('alpha-factor',[0,1,0]),run('MGL',[1,0])])near(p,.05+.95*.05*.05)
 near(run('beta-factor',[1]),.1)
})
test('initiators are scoped, shared events stay correlated, branches without data stay unknown',()=>{
 const start='<define-initiating-event name="down" event-tree="request"><gate name="outage"/></define-initiating-event>'
 const xml=source.replace('<opsa-mef>','<opsa-mef>'+start)
 const paths=get('sequences',xml)
 near(paths[0].probability,0)
 near(paths[1].probability,.026272)
 assert.equal(paths[1].initiating_event,'down')
 const conditional='<if><and><test-initiating-event name="down"/><test-functional-event name="read" state="failed"/></and><collect-expression><float value="0.5"/></collect-expression></if>'
 near(get('sequences',xml.replace('<sequence name="lost"/>',conditional+'<sequence name="lost"/>'))[1].probability,.013136)
 const bare=source.replace(/<collect-formula>.*?<\/collect-formula>/,'')
 assert.equal(get('sequences',bare)[1].probability,null)
 assert.equal(request('sequences',xml.replace('event-tree="request"','event-tree="absent"')).ok,false)
})
const source=readFileSync('examples/exchange/replicas.xml','utf8')
function request(command,xml=source,more={}){return JSON.parse(run_json(JSON.stringify({command,xml,...more})))}
function get(...args){const r=request(...args);assert.ok(r.ok,JSON.stringify(r));return r.result}
function near(p,q){assert.ok(Math.abs(p-q)<1e-12, p+' vs '+q)}
test('shared shock, reimport, explicitly conditioned paths and report agree',()=>{
 const xml=get('mef_export')
 const [a,b]=get('sequences',xml)
 assert.deepEqual(b.states,['read=failed'])
 near(a.probability+b.probability,1)
 near(b.probability,.02+.98*.08**2)
 near(get('probability',xml),b.probability)
 const cond='<collect-formula><gate name="outage"/></collect-formula>'
 near(get('sequences',xml.replace(cond,cond+cond))[1].probability,b.probability)
 for (const cmd of ['measure','products','curve']){
  const report=get(cmd,xml,{hours:[1,2]})
  assert.equal(get('report_read',report),report)
  if(cmd==='products') assert.match(report,/products="2"/)
  if(cmd==='curve') assert.equal(report.match(/<point /g).length,2)
 }
})
test('standalone branching with blocks and an explicit sequence weight',()=>{
 const model='<opsa-mef><define-rule name="half"><block><collect-expression><float value="0.5"/></collect-expression></block></define-rule><define-event-tree name="A"><define-sequence name="end"><rule name="half"/></define-sequence><initial-state><rule name="half"/><sequence name="end"/></initial-state></define-event-tree></opsa-mef>'
 near(get('sequences',model)[0].probability,.25)
})
test('bad paths, conflicts and malformed reports fail explicitly',()=>{
 for(const xml of [source.replace('state="ok"','state="failed"'),source.replace('name="west"/></members>','name="east"/></members>'),source.replace('value="0.2"','value="2"'),source.replace('functional-event="read"','functional-event="oops"'),source.replace('<sequence name="lost"/>','<branch name="offline"/>')])assert.equal(request('sequences',xml).ok,false)
 for(const xml of ['<measure><mean value="NaN"/></measure>','<curve><point X="1"/></curve>','<sum-of-products products="2"/>','<measure><confidence-range percentage="95" lower-bound="1" upper-bound="0"/></measure>'])assert.equal(request('report_read',xml).ok,false)
})
