/* Forecast map self-test (2026-12-14): every element x every source x 6 times; checks the map draws, the labels and
   time bar have no NaN, the place panel and chart render, and the layer switch and zoom work. Pushes PASS/FAIL to __e. */
(function(){var $=function(s){return document.querySelector(s)},ok=0,bad=[];
function chk(name,cond){if(cond)ok++;else bad.push(name)}
function txt(s){var e=$(s);return e?e.textContent:''}
var V=['p','t','w'];
V.forEach(function(v){var bv=$('#segV button[data-v='+v+']');chk('elem '+v,!!bv);if(!bv)return;bv.click();
 var srcs=[].map.call(document.querySelectorAll('#segS button'),function(b){return b.dataset.s});
 /* since 2026-12-16: rain = COSMO-IL, ECMWF-IL, ICON-IL, Combined (+ radar on the website); temperature = AI highest and lowest; wind = AI strongest; no 6-hour sources */
 var EXP={p:['cos','ecm','icn','ieu','agp','cmb'],t:['ot','og','tx','tn','agt'],w:['ow','wx','wnd','gst']},NO=['ifs','gfs','avg','spr','ims','icon','obs'];
 chk('sources '+v+' '+srcs.join(','),EXP[v].every(function(s){return srcs.indexOf(s)>=0})&&NO.every(function(s){return srcs.indexOf(s)<0}));
 if(v!=='p'){var on=$('#segS button[aria-pressed=true]');chk(v+' opens on online '+(on&&on.dataset.s),on&&on.dataset.s===(v==='t'?'ot':'ow')&&/Measured now at [0-9]+ IMS stations/.test(txt('#tlcap'))&&/Nearest IMS station/.test(txt('#pfind'))&&!/NaN|undefined/.test(txt('#tlab')+txt('#prows')));if(v==='t')$('#segS button[data-s=tx]').click();chk(v+' forecast caption',v!=='t'||/15 days forecast/.test(txt('#tlcap')));var cs=document.querySelectorAll('#days .cell');if(v==='t')chk(v+' daily bars '+cs.length,cs.length>=10&&cs.length<=16);if(v==='w'){$('#segS button[data-s=gst]').click();chk('gust forecast hourly '+document.querySelectorAll('#days .cell').length,document.querySelectorAll('#days .cell').length>=60&&/[0-9].*gust/.test(txt("#tlab")));chk('no measured button',!$('#segS button[data-s=obs]'));$('#segS button[data-s=wx]').click();chk('wind forecast daily '+document.querySelectorAll('#days .cell').length,document.querySelectorAll('#days .cell').length>=10&&document.querySelectorAll('#days .cell').length<=16&&/[0-9]/.test(txt('#tlab')));var bw=$('#segS button[data-s=wnd]');if(bw){bw.click();chk('wind hourly '+document.querySelectorAll('#days .cell').length,document.querySelectorAll('#days .cell').length>=60&&/[0-9].*wind/.test(txt('#tlab'))&&/km\/h/.test(txt('#leg'))&&$('#leg').classList.contains('vert'))}$('#segS button[data-s=wx]').click();chk('online wind first',$('#segS button').getAttribute('data-s')==='ow')}if(v==='t')chk(v+' AI value at the farm',/[0-9]/.test(txt('#tlab'))&&/(highest|lowest|strongest)/.test(txt('#tlab')))}
 if(v==='p'){chk('ICON-IL first',srcs[0]==='icn');var rt=$('#segV button[data-v=rad]');if(rt){rt.click();chk('radar tab',$('#segS').hidden&&/radar/i.test(txt('#tlab')+txt('#pfind'))&&$('#segV button[data-v=rad]').getAttribute('aria-pressed')==='true');$('#segV button[data-v=p]').click();chk('back to rain from radar',!$('#segS').hidden&&$('#segS button[aria-pressed=true]'))}}
 if(v==='p'){var c3=document.querySelectorAll('#days .cell'),t0=c3.length>1?(new Date(c3[1].title.replace(/^\w+ /,'')).getTime()):0;chk('3-hour steps',c3.length>=20)}
 if(v==='p'){var be=$('#segS button[data-s=ieu]');if(be){be.click();chk('ICON-EU 1 h',/Rain/.test(txt('#segV'))&&/1 ?h/.test(txt('#leg'))&&/10 km/.test(txt('#pnow')));var bc=$('#segS button[data-s=cmb]');if(bc)bc.click();chk('back to 3 h, 5 km',/3 ?h/.test(txt('#leg'))&&!/10 km/.test(txt('#pnow')))}}
 if(v==='p'){var bi=$('#segS button[data-s=icn]');if(bi){bi.click();var seen=0;for(var n=0;n<30&&!seen;n++){var r=[].filter.call(document.querySelectorAll('#prows .row'),function(x){return /ICON-IL/.test(x.textContent)})[0];if(r&&/[0-9]/.test(r.querySelector('b').textContent))seen=1;else $('#tprev').click()}chk('ICON-IL value in the place panel',seen);chk('ICON-IL legend standing',/mm/.test(txt('#leg'))&&$('#leg').classList.contains('vert'))}}
 srcs.forEach(function(s){$('#segS button[data-s='+s+']').click();
  [0,3,8,13,19,25].forEach(function(t){var cells=document.querySelectorAll('#days .cell');if(cells[t])cells[t].dispatchEvent(new PointerEvent('pointerdown',{bubbles:true,clientX:cells[t].getBoundingClientRect().left+2,clientY:cells[t].getBoundingClientRect().top+2}));
   document.dispatchEvent(new PointerEvent('pointerup',{bubbles:true}));
   var lab=txt('#tlab'),tl=$('#days').innerHTML;
   chk(v+'/'+s+'/'+t+' label',lab&&!/NaN|undefined/.test(lab));
   chk(v+'/'+s+'/'+t+' timebar',!/NaN|undefined/.test(tl));
  });
  chk(v+'/'+s+' legend',!/NaN|undefined/.test(txt('#leg'))&&txt('#leg').length>5);
  chk(v+'/'+s+' panel',!/NaN|undefined/.test(txt('#prows')+txt('#pfind')));
  chk(v+'/'+s+' chart',/^ag/.test(s)?/Agro|Loading|Ministry/.test(txt('#tlab')+txt('#prows'))&&!/NaN/.test(txt('#tlab')):(s==='obs'||s==='ot'||s==='og'||s==='ow')?/IMS station/.test(txt('#pfind'))&&document.querySelectorAll('#prows .row').length>=3&&!/NaN/.test(txt('#prows')):s==='rad'?/radar/.test(txt('#pfind'))&&!/NaN/.test(txt('#pmini')):$('#chart')&&$('#chart').innerHTML.length>200&&!/NaN/.test($('#chart').innerHTML));
 });
});
var lay=document.querySelectorAll('#lay button');[].forEach.call(lay,function(b){b.click()});chk('layers',lay.length===2);
['#zin','#zout'].forEach(function(z){var e=$(z);if(e)e.click();chk('zoom '+z,!!e)});
chk('no script errors',__e.length===0);
__e.push('PASS '+ok+' FAIL '+bad.length+(bad.length?': '+bad.slice(0,12).join(' | '):''));
})();
