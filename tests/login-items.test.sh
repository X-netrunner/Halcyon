#!/usr/bin/env bash
# "Your own" login layout: the item list is cleaned the same way by the island/greeter (LoginLayouts.js) and by the sync script (python).
set -e
cd "$(dirname "$0")/.."
node - <<'JS'
const fs=require("fs"), assert=require("assert");
const src=fs.readFileSync("quickshell/island/LoginLayouts.js","utf8").replace(/^\.pragma library/m,"");
const m={};new Function("exports",src+";Object.assign(exports,{cleanItems,addItem,removeItem,patchItem,starter,starterIds,canAdd,items,parts});")(m);
const hostile=[{kind:"clock",x:9,y:-4,scale:"x",id:"A B"},{kind:"clock"},{kind:"rm -rf"},{kind:"label",text:"<b>x</b>\u0007\\ "+"z".repeat(90)},null,5,{kind:"password",variant:"zzz",w:9},{kind:"line",w:0}];
const r=m.cleanItems(hostile,false);
assert(r.filter(i=>i.kind==="password").length===1,"one password");
assert(r.filter(i=>i.kind==="clock").length===1,"single kinds once");
assert(r.every(i=>i.x>=0.02&&i.x<=0.98&&i.scale>=0.4&&i.scale<=3),"clamped");
assert(!/[<>\\\u0000-\u001f]/.test(r.find(i=>i.kind==="label").text)&&r.find(i=>i.kind==="label").text.length<=60,"label text");
assert(new Set(r.map(i=>i.id)).size===r.length,"unique ids");
assert(m.cleanItems([],false).length===1,"empty list = only the box");
for(const id of m.starterIds){const l=m.starter(id);assert(l.some(i=>i.kind==="password"),id);}
let l=m.starter("centre"); l=m.removeItem(l,l.find(i=>i.kind==="password").id); assert(l.some(i=>i.kind==="password"),"box cannot be removed");
assert(m.cleanItems([{kind:"session"},{kind:"keyboard"}],true).length===1,"lock drops session/keyboard");
assert(m.parts({loginLayout:"custom",loginParts:{clock:false}},"login").clock===true,"custom parts all on");
// no overlap on add
let a=m.addItem(m.starter("centre"),"wifi"); a=m.addItem(a,"battery"); const w=a.find(i=>i.kind==="wifi"),b=a.find(i=>i.kind==="battery"); assert(Math.abs(w.x-b.x)>=0.06||Math.abs(w.y-b.y)>=0.035);
fs.writeFileSync("/tmp/login-items-js.json",JSON.stringify(m.cleanItems(hostile,false)));
JS
# parity with python
python3 - <<'PY'
import json,re,subprocess,sys
sh=open("scripts/halcyon-greeter.sh").read()
a=sh.index("KINDS = ("); b=sh.index('if out["loginLayout"] == "custom"')
code=sh[a:b]
def num(v,lo,hi,d):
    try: v=float(v)
    except Exception: return d
    return d if v!=v else max(lo,min(hi,v))
ns={"re":re,"num":num}; exec(code,ns)
hostile=[{"kind":"clock","x":9,"y":-4,"scale":"x","id":"A B"},{"kind":"clock"},{"kind":"rm -rf"},{"kind":"label","text":"<b>x</b>\u0007\\ "+"z"*90},None,5,{"kind":"password","variant":"zzz","w":9},{"kind":"line","w":0}]
py=ns["clean_items"](hostile); js=json.load(open("/tmp/login-items-js.json"))
strip=lambda l:[{k:v for k,v in i.items() if k!="id"} for i in l]
# js treats scale "x" as default 1 (Number("x") is NaN) -> same as python
assert strip(py)==strip(js),(strip(py),strip(js))
assert ns["clean_items"](None)[0]["kind"]=="clock"
PY
echo "login-items: ok"
