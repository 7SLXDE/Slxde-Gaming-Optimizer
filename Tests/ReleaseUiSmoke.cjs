const fs=require('fs'),vm=require('vm'),assert=require('assert');
const readText=f=>require('fs').readFileSync(f,'utf8').replace(/\r\n/g,'\n'); // GitHub's Windows checkout uses CRLF
process.chdir(require('path').resolve(__dirname,'..'));
const base='Gui/SlxdeOptimizer.App/';
const nodes=new Map();function element(){return {innerHTML:'',textContent:'',hidden:true,value:'',dataset:{},style:{},classList:{add(){},remove(){},toggle(){},contains(){return false}},addEventListener(){},setAttribute(){},querySelector(){return element()},querySelectorAll(){return []},getBoundingClientRect(){return {width:700,height:264}},getContext(){return null}}}
const doc={querySelector(s){if(!nodes.has(s))nodes.set(s,element());return nodes.get(s)},querySelectorAll(){return []},addEventListener(){},documentElement:element(),body:element()};
const ctx={document:doc,window:{addEventListener(){},chrome:{webview:{addEventListener(){},postMessage(){}}}},localStorage:{getItem(){return null}},setTimeout(){},clearTimeout(){},setInterval(){},console,requestAnimationFrame(){}};vm.createContext(ctx);
vm.runInContext(readText(base+'Web/app.js'),ctx);
const cs=readText(base+'WebMainWindow.xaml.cs');const allow=new Set([...cs.slice(cs.indexOf('AllowedFunctions'),cs.indexOf('ManagedApplyKeys')).matchAll(/"([A-Za-z]+-[A-Za-z0-9]+)"/g)].map(m=>m[1]));
const funcs=new Set(fs.readdirSync('Modules').flatMap(n=>[...fs.readFileSync('Modules/'+n,'utf8').matchAll(/^function\s+([\w-]+)/gmi)].map(m=>m[1])));
let actions=new Set(),count=0;
for(const gpu of ['AMD Radeon RX 9070 XT','NVIDIA GeForce RTX 5080'])for(const page of ['dashboard','windows','gpu','network','input','apps','games','debloat','cleanup','quality','backup','settings']){
 vm.runInContext(`state.system.gpu=${JSON.stringify(gpu)};navigate(${JSON.stringify(page)})`,ctx);const html=doc.querySelector('#page').innerHTML;assert(html.length>100,page+' empty');assert(!html.includes('undefined'),page+' undefined');
 if(['windows','gpu','network','input','quality','backup'].includes(page)){
  const types=[...html.matchAll(/class="control-card orbit-control (toggle-card|action-control)/g)].map(m=>m[1]);
  const firstAction=types.indexOf('action-control');
  assert(firstAction<0||!types.slice(firstAction).includes('toggle-card'),`${page}: action card mixed above toggles`);
 }
 for(const m of html.matchAll(/data-(?:function|toggle-on|toggle-off|caution-on|caution-off)="([^"]+)"/g)){actions.add(m[1]);assert(allow.has(m[1]),'Not authorised: '+m[1]);assert(funcs.has(m[1]),'Missing implementation: '+m[1]);}
 count++;
}
vm.runInContext(`state.sortAlpha=true;navigate('quality')`,ctx);
const sortedTypes=[...doc.querySelector('#page').innerHTML.matchAll(/class="control-card orbit-control (toggle-card|action-control)/g)].map(m=>m[1]);
assert(!sortedTypes.slice(sortedTypes.indexOf('action-control')).includes('toggle-card'),'Sorting mixes actions into toggles');
vm.runInContext(`state.sortAlpha=false`,ctx);
const cautionHtml=readText(base+'Web/index.html');
assert(!cautionHtml.includes('caution-confirm-check'),'Caution dialog reintroduced a checkbox');
vm.runInContext(`for(const page of Object.values(pages))for(const [,cards] of page.groups)for(const c of cards){if(c.kind==='toggle'){if(!c.off||!managedKeys[c.fn])throw Error('Untracked toggle '+c.fn)}}`,ctx);
vm.runInContext(`state.system.gpu='NVIDIA GeForce RTX 3060 Laptop GPU';state.nvidia={available:true,gpu:'NVIDIA GeForce RTX 3060 Laptop GPU',profileEnabled:false,isLaptop:true,profileName:'Laptop gaming profile',profileDescription:'Laptop-aware profile',message:'ok',items:[{id:'refresh-rate',name:'Highest available refresh rate',description:'test',current:'Driver default',target:'Highest available',managed:false,recommended:true}]};navigate('gpu')`,ctx);
const nvidiaHtml=doc.querySelector('#page').innerHTML;assert(nvidiaHtml.includes('NVIDIA Control Panel optimisation'),'NVIDIA master profile missing');assert(nvidiaHtml.includes('data-nvidia-profile'),'NVIDIA master toggle missing');assert(nvidiaHtml.includes('Laptop gaming profile'),'NVIDIA laptop profile label missing');
const nip=readText('Tools/NvidiaProfileInspector/SlxdeCompetitiveProfile.nip');assert(!nip.includes('<SettingID>8102046</SettingID>'),'Legacy max pre-rendered frames still forced');assert(!nip.includes('<SettingID>11041231</SettingID>'),'V-Sync still forced by recommended static profile');
const bridge=readText('Modules/GuiBridge.ps1');assert(bridge.includes('function Set-GuiNvidiaGamingProfileState'),'NVIDIA master profile PowerShell function missing');assert(bridge.includes("if (!$IsLaptop) {\n        $Ids = @('power-management') + $Ids"),'Laptop profile no longer skips global maximum-performance power mode');assert(bridge.includes('Save-OrbitNvidiaGamingProfileMarker -AddedIds $ProfileAdded'),'NVIDIA profile ownership marker missing');assert(cs.includes('case \"nvidiaProfileSet\"'),'NVIDIA native master-profile action missing');
assert(cs.includes('CaptureProtectedTextRenderingState()'),'Text-rendering guard is not capturing state before PowerShell actions');
for(const protectedValue of ['FontSmoothing','FontSmoothingType','FontSmoothingGamma','FontSmoothingOrientation','UserPreferencesMask','LogPixels','Win8DpiScaling','AppliedDPI','TextScaleFactor'])assert(cs.includes(`\"${protectedValue}\"`),`Text-rendering guard missing ${protectedValue}`);
assert(cs.includes('RestoreProtectedTextRenderingState(textRenderingBefore, function)'),'Text-rendering guard is not restoring and attributing changes');
const networkService=readText(base+'Services/NetworkLabService.cs');
assert(networkService.includes('PacketLossDisplay => $"{PacketLossPercent:N1}% ({LostPingCount}/{PingAttempts})"'),'Internet test no longer shows the real lost-ping sample count');
assert(networkService.includes('return $"{quality} · loss seen"'),'Internet test has reverted to labelling the whole connection poor from packet loss alone');
console.log(`PASS: ${count} page/vendor renders; ${actions.size} rendered PowerShell commands authorised and defined; NVIDIA laptop-aware master profile rendered/wired; legacy global queue/V-Sync overrides removed.`);
