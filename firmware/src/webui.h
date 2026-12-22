#pragma once
// Minimale Web-Oberfläche für Browser-Test (Status + Schalten)
// Die eigentliche Bedienung übernimmt später die Flutter-App über /api/*.

const char WEBUI_HTML[] PROGMEM = R"HTML(<!DOCTYPE html>
<html lang="de"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>NoStandby</title>
<style>
body{font-family:system-ui,sans-serif;background:#111;color:#eee;margin:0;padding:16px}
h1{font-size:20px;margin:0 0 4px}
#info{color:#888;font-size:13px;margin-bottom:16px}
.card{background:#1e1e1e;border-radius:10px;padding:14px;margin-bottom:12px}
.card h2{font-size:16px;margin:0 0 8px;display:flex;justify-content:space-between}
.val{font-size:13px;color:#aaa;line-height:1.6}
button{background:#2d7d46;color:#fff;border:0;border-radius:8px;padding:10px 18px;
font-size:15px;margin-right:8px;cursor:pointer}
button.off{background:#8a3030}
.on{color:#5fd97a}.warn{color:#e0b040}
</style></head><body>
<h1>NoStandby</h1><div id="info">lade ...</div>
<div id="cards"></div>
<script>
let tokCache=null;
async function tok(){
  if(tokCache)return tokCache;
  const stored=localStorage.getItem('ns_token');
  if(stored){tokCache=stored;return stored;}
  // Im Setup-Modus ist /api/pair offen -> Token automatisch holen (kein Prompt).
  try{
    const r=await fetch('/api/pair');
    if(r.ok){const j=await r.json();
      if(j.token){tokCache=j.token;localStorage.setItem('ns_token',j.token);return j.token;}}
  }catch(e){}
  const t=prompt('API-Token (aus der App):');
  if(t){tokCache=t.trim();localStorage.setItem('ns_token',tokCache);}
  return tokCache||'';
}
async function status(){
  let r=await fetch('/api/status',{headers:{'X-Token':await tok()}});
  if(r.status===401){ // Token veraltet -> neu holen (Setup-Modus: automatisch) und 1x wiederholen
    localStorage.removeItem('ns_token');tokCache=null;
    r=await fetch('/api/status',{headers:{'X-Token':await tok()}});
  }
  return r;
}
async function refresh(){
  try{
    const r=await status();
    if(r.status===401){
      document.getElementById('info').textContent='Token fehlt/falsch - Seite neu laden';return;}
    const d=await r.json();
    document.getElementById('info').textContent=
      (d.mode==='setup'?'Setup-Modus - WLAN ueber die App einrichten':'Heimnetz')+
      ' | '+d.ip+' | '+(d.rssi?d.rssi+' dBm':'')+' | '+d.timeout_s+' s Timer';
    let html='';
    for(const s of d.sockets){
      html+='<div class="card"><h2>Steckdose '+s.id+
      '<span class="'+(s.relay?'on':'')+'">'+(s.relay?'EIN':'AUS')+'</span></h2>'+
      '<div class="val">Zustand: '+s.state+' ('+s.reason+')<br>'+
      (s.sat?'<span class="warn">Messbereich ueberschritten</span><br>':
        'Strom: '+s.ma+' mA &middot; '+s.w+' W<br>')+
      (s.left_s>0?'Abschaltung in '+s.left_s+' s<br>':'')+
      'Rohwert: '+s.raw+' &middot; Nullpunkt: '+s.offset+' &middot; Kalibrierung: '+s.cpa+
      '</div><p><button class="'+(s.relay?'off':'')+'" onclick="setSock('+s.id+','+
      (s.relay?0:1)+')">'+(s.relay?'Ausschalten':'Einschalten')+'</button></p></div>';
    }
    document.getElementById('cards').innerHTML=html;
  }catch(e){document.getElementById('info').textContent='keine Verbindung';}
}
async function setSock(id,on){
  await fetch('/api/socket/'+id,{method:'POST',
    headers:{'Content-Type':'application/json','X-Token':await tok()},body:JSON.stringify({on:on==1})});
  refresh();
}
refresh();setInterval(refresh,2000);
</script></body></html>)HTML";
