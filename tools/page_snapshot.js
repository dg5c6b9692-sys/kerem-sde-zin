// Render a page in off-screen WebKit, run an action script, and save a screenshot of the WHOLE page (HTML + canvas) as PNG (2026-12-06).
// Usage: osascript -l JavaScript scripts/page_snapshot.js URL out.png [waitSec] [injectedJS] [actionJS] [width] [height]
// file:// URLs load with folder read access; fetches fail there, so inject a fetch shim that returns the data (see CLAUDE.md, Commands).
ObjC.import('Cocoa'); ObjC.import('WebKit');
// usage: shot.js URL out.png wait preJS actionJS [w h]
function run(argv){
  var url=argv[0], out=argv[1], wait=+(argv[2]||14), pre=argv[3]||'', act=argv[4]||'', W=+(argv[5]||1100), H=+(argv[6]||750);
  var app=$.NSApplication.sharedApplication; app.setActivationPolicy($.NSApplicationActivationPolicyAccessory);
  var cfg=$.WKWebViewConfiguration.alloc.init;
  cfg.userContentController.addUserScript($.WKUserScript.alloc.initWithSourceInjectionTimeForMainFrameOnly(
   "window.__e=[];addEventListener('error',function(e){__e.push(String(e.message)+' @'+e.lineno)});"+pre,0,true));
  var win=$.NSWindow.alloc.initWithContentRectStyleMaskBackingDefer($.NSMakeRect(0,0,W,H),1,$.NSBackingStoreBuffered,false);
  win.setLevel(3); win.collectionBehavior=1;
  var wv=$.WKWebView.alloc.initWithFrameConfiguration($.NSMakeRect(0,0,W,H),cfg);
  win.contentView=wv; win.orderFrontRegardless;
  if(url.indexOf('file://')===0){var u=$.NSURL.URLWithString(url);wv.loadFileURLAllowingReadAccessToURL(u,u.URLByDeletingLastPathComponent);}
  else wv.loadRequest($.NSURLRequest.requestWithURL($.NSURL.URLWithString(url)));
  var until=function(sec){var t=$.NSDate.dateWithTimeIntervalSinceNow(sec);while($.NSDate.date.compare(t)<0)$.NSRunLoop.currentRunLoop.runModeBeforeDate($.NSDefaultRunLoopMode,$.NSDate.dateWithTimeIntervalSinceNow(.05))};
  until(wait);
  var res='',done=false;
  wv.evaluateJavaScriptCompletionHandler("(function(){"+act+"})();JSON.stringify(__e)",function(r,e){res=e&&!e.isNil()?'ERR '+ObjC.unwrap(e.localizedDescription):String(ObjC.unwrap(r));done=true});
  var n=0;while(!done&&n++<200)until(.05);
  until(2);
  var img=null,d2=false;
  wv.takeSnapshotWithConfigurationCompletionHandler($(),function(im,e){img=im;d2=true});
  n=0;while(!d2&&n++<200)until(.05);
  if(img&&!img.isNil()){var tiff=img.TIFFRepresentation;var rep=$.NSBitmapImageRep.imageRepWithData(tiff);var png=rep.representationUsingTypeProperties($.NSBitmapImageFileTypePNG,$());png.writeToFileAtomically(out,true);}
  win.orderOut(null);
  return res+(img?' snap ok':' no snap');
}
