/* Runs inside page_snapshot.js (off-screen WebKit) on a page holding an IMS 6-hour rain picture (COSMO c3RainForecast.png or ECMWF ecRainForecast.png) as <img id=i>.
   window.CFG = {T: panel frame tops, L: frame lefts, FW, FH: frame size in px} (set by rain_picture_fetch.sh).
   Reads every 6-hour panel, matches each pixel to the legend colours, and samples a 0.025 degree grid over the panel area
   (29.0-34.5 N, 33.0-36.0 E, measured 2026-12-14 on both pictures). Pushes one JSON string to __e:
   {lat0,lon0,step,ny,nx,panels:n,c:[one string per panel, ny*nx chars, '0' none, '1'..'>' legend step 1..14]} */
addEventListener('load',function(){var im=document.getElementById('i');im.decode().then(function(){
 var c=document.createElement('canvas');c.width=im.naturalWidth;c.height=im.naturalHeight;var g=c.getContext('2d');g.drawImage(im,0,0);
 var d=g.getImageData(0,0,c.width,c.height).data,W=c.width,H=c.height;
 if(W!==800||H!==2300){__e.push('ERR size '+W+'x'+H);return}
 /* legend (y 147, boxes 40 px from x 121): 0.1 0.5 1 3 5 10 15 20 30 40 60 80 100 150 200 mm */
 var LEG=[];for(var b=0;b<14;b++){var i=(147*W+121+b*40+20)*4;LEG.push([d[i],d[i+1],d[i+2]])}
 function cls(x,y){var i=(y*W+x)*4,r=d[i],G=d[i+1],B=d[i+2];
  if(r>235&&G>235&&B>235)return 0;
  var best=-1,bd=1e9;for(var k=0;k<14;k++){var p=LEG[k],e=(p[0]-r)*(p[0]-r)+(p[1]-G)*(p[1]-G)+(p[2]-B)*(p[2]-B);if(e<bd){bd=e;best=k}}
  return bd<2500?best+1:-1}
 function dark(x,y){var i=(y*W+x)*4;return Math.max(d[i],d[i+1],d[i+2])-Math.min(d[i],d[i+1],d[i+2])<30&&d[i]<150}
 var T=CFG.T,L=CFG.L,FW=CFG.FW,FH=CFG.FH,panels=[];
 /* a panel slot is used when its frame lines are drawn (rain over a frame line is not white either); empty slots are pure white */
 T.forEach(function(t){L.forEach(function(l){var n=0;function nw(x,y){var i=(y*W+x)*4;return d[i]<235||d[i+1]<235||d[i+2]<235}for(var y=t;y<=t+FH;y++){if(nw(l,y))n++;if(nw(l+FW,y))n++}for(var x=l;x<=l+FW;x++){if(nw(x,t))n++;if(nw(x,t+FH))n++}if(n>800)panels.push([t,l])})});
 var LAT0=29.0,LON0=33.0,DLAT=5.5,DLON=3.0,ST=0.025,NY=220,NX=120,out=[];
 panels.forEach(function(P){var t=P[0],l=P[1],s=[];
  for(var j=0;j<NY;j++){var lat=LAT0+(j+.5)*ST,y=Math.round(t+.5+(LAT0+DLAT-lat)/DLAT*FH);
   for(var ii=0;ii<NX;ii++){var lon=LON0+(ii+.5)*ST,x=Math.round(l+.5+(lon-LON0)/DLON*FW),k=cls(x,y);
    if(k<0){/* coast, border or lake line: most common class within 1-3 px */
     for(var r=1;r<=3&&k<0;r++){var cnt={};for(var dy=-r;dy<=r;dy++)for(var dx=-r;dx<=r;dx++){var xx=x+dx,yy=y+dy;if(xx<=l||xx>=l+FW||yy<=t||yy>=t+FH)continue;var q=cls(xx,yy);if(q>=0)cnt[q]=(cnt[q]||0)+1}
      var bk=-1,bn=0;for(var key in cnt)if(cnt[key]>bn){bn=cnt[key];bk=+key}k=bk}
     if(k<0)k=0}
    s.push(String.fromCharCode(48+k))}}
  out.push(s.join(''))});
 __e.push(JSON.stringify({lat0:LAT0+ST/2,lon0:LON0+ST/2,step:ST,ny:NY,nx:NX,panels:panels.length,c:out}));
})})
