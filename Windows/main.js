'use strict';
const {app, BrowserWindow, Tray, Menu, screen, clipboard, ClipboardItem, ipcMain, nativeImage, session, globalShortcut} = require('electron');
const fs = require('node:fs');
const path = require('node:path');
const prefsPath = path.join(app.getPath('userData'), 'settings.json');
const defaults = {side: 'right', delay: 500, edgeEnabled: true, width: 410, height: 700, yFraction: 0, hotKeyEnabled: false};
let prefs = {...defaults};
try {
  const saved = JSON.parse(fs.readFileSync(prefsPath, 'utf8'));
  if (['left','right'].includes(saved.side)) prefs.side = saved.side;
  if ([200,500,1000].includes(saved.delay)) prefs.delay = saved.delay;
  if (typeof saved.edgeEnabled === 'boolean') prefs.edgeEnabled = saved.edgeEnabled;
  if (typeof saved.hotKeyEnabled === 'boolean') prefs.hotKeyEnabled = saved.hotKeyEnabled;
  if (Number.isFinite(saved.width)) prefs.width = Math.max(350, Math.min(1200, saved.width));
  if (Number.isFinite(saved.height)) prefs.height = Math.max(480, Math.min(1400, saved.height));
  if (Number.isFinite(saved.yFraction)) prefs.yFraction = Math.max(0, Math.min(1, saved.yFraction));
} catch (_) {}
let win, tray, isQuitting = false, edgeStart = 0, edgeArmed = true, positioning = false, hotKeyAvailable = false, hotKeyFailed = false;
const smokeMode = process.env.MATHSIDEBAR_SMOKE === '1';
function smokeLog(message) {
  if (!smokeMode) return;
  console.log('SMOKE:', message);
  if (process.env.MATHSIDEBAR_SMOKE_LOG) {
    try { fs.appendFileSync(process.env.MATHSIDEBAR_SMOKE_LOG, `${message}\n`); } catch (_) {}
  }
}
function smokeExit(code) { isQuitting = true; app.exit(code); }
if (smokeMode) setTimeout(() => {smokeLog('timed out'); smokeExit(1)}, 25000).unref();
function savePrefs() {
  try { fs.mkdirSync(path.dirname(prefsPath), {recursive:true}); fs.writeFileSync(prefsPath, JSON.stringify(prefs,null,2)); } catch (_) {}
}
function showPanel(display = screen.getDisplayNearestPoint(screen.getCursorScreenPoint())) {
  const area = display.workArea;
  const width = Math.min(prefs.width, area.width), height = Math.min(prefs.height, area.height);
  const x = prefs.side === 'left' ? area.x : area.x + area.width - width;
  positioning = true;
  const y = Math.round(area.y + Math.max(0, area.height-height) * prefs.yFraction);
  win.setBounds({x, y, width, height});
  positioning = false;
  win.show(); win.focus();
}
function togglePanel() { if (win.isVisible()) {win.hide();edgeArmed=false} else showPanel(); }
function menu() {
  return Menu.buildFromTemplate([
    {label:'显示 / 隐藏数学侧边栏', click:togglePanel},
    {label:'启用全局快捷键 Ctrl+Shift+M',type:'checkbox',checked:hotKeyAvailable,click:toggleHotKey},
    ...(hotKeyFailed ? [{label:'快捷键未能注册，请检查是否被占用',enabled:false}] : []),
    {label:'靠近屏幕边缘时打开', type:'checkbox', checked:prefs.edgeEnabled, click:item=>{prefs.edgeEnabled=item.checked;edgeStart=0;savePrefs();refreshMenu()}},
    {label:'侧边栏位置', submenu:[
      {label:'屏幕左侧',type:'radio',checked:prefs.side==='left',click:()=>setSide('left')},
      {label:'屏幕右侧',type:'radio',checked:prefs.side==='right',click:()=>setSide('right')}]},
    {label:'触发灵敏度',submenu:[
      {label:'灵敏 · 0.2 秒',type:'radio',checked:prefs.delay===200,click:()=>setDelay(200)},
      {label:'适中 · 0.5 秒',type:'radio',checked:prefs.delay===500,click:()=>setDelay(500)},
      {label:'不易误触 · 1 秒',type:'radio',checked:prefs.delay===1000,click:()=>setDelay(1000)}]},
    {type:'separator'}, {label:'退出数学侧边栏',click:()=>{isQuitting=true;app.quit()}}
  ]);
}
function refreshMenu(){tray.setContextMenu(menu())}
function setSide(side){prefs.side=side;savePrefs();edgeArmed=false;edgeStart=0;refreshMenu();if(win.isVisible())showPanel(screen.getDisplayMatching(win.getBounds()));}
function setDelay(delay){prefs.delay=delay;edgeStart=0;savePrefs();refreshMenu()}
function toggleHotKey(){
  if(hotKeyAvailable){globalShortcut.unregister('Control+Shift+M');hotKeyAvailable=false;hotKeyFailed=false}
  else {try {hotKeyAvailable=globalShortcut.register('Control+Shift+M',togglePanel)} catch (_) {hotKeyAvailable=false} hotKeyFailed=!hotKeyAvailable}
  prefs.hotKeyEnabled=hotKeyAvailable
  savePrefs();refreshMenu();
}
function checkEdge() {
  if (!prefs.edgeEnabled || win.isVisible()) {edgeStart=0;return}
  const point=screen.getCursorScreenPoint(), display=screen.getDisplayNearestPoint(point), b=display.bounds;
  const isAtEdge=prefs.side==='left' ? point.x<=b.x+2 : point.x>=b.x+b.width-3;
  if(!isAtEdge){edgeArmed=true;edgeStart=0;return}
  if(!edgeArmed)return;
  if(!edgeStart)edgeStart=Date.now();
  if(Date.now()-edgeStart>=prefs.delay){edgeArmed=false;edgeStart=0;showPanel(display)}
}
function validText(value){return typeof value==='string' && value.length>0 && value.length<=100000}
app.whenReady().then(()=>{
  smokeLog('app ready');
  if(!app.requestSingleInstanceLock()){app.quit();return}
  app.on('second-instance',()=>showPanel());
  session.defaultSession.setPermissionRequestHandler((_contents,_permission,callback)=>callback(false));
  session.defaultSession.webRequest.onBeforeRequest((details,callback)=>{
    const protocol = new URL(details.url).protocol;
    callback({cancel: !['file:','data:','devtools:'].includes(protocol)});
  });
  win = new BrowserWindow({width:prefs.width,height:prefs.height,minWidth:350,minHeight:480,title:'数学侧边栏',icon:path.join(__dirname,'assets','MathSidebar.ico'),show:false,alwaysOnTop:true,autoHideMenuBar:true,webPreferences:{preload:path.join(__dirname,'preload.js'),contextIsolation:true,nodeIntegration:false,sandbox:true}});
  win.webContents.setWindowOpenHandler(()=>({action:'deny'}));
  win.webContents.on('will-navigate',event=>event.preventDefault());
  win.on('close',event=>{if(!isQuitting){event.preventDefault();win.hide();edgeArmed=false}});
  win.on('resize',()=>{if(!positioning){const bounds=win.getBounds();prefs.width=bounds.width;prefs.height=bounds.height;savePrefs()}});
  win.on('move',()=>{if(!positioning && win.isVisible()){const b=win.getBounds(),area=screen.getDisplayMatching(b).workArea,span=area.height-b.height;if(span>0){prefs.yFraction=Math.max(0,Math.min(1,(b.y-area.y)/span));savePrefs()}}});
  if(prefs.hotKeyEnabled) { try { hotKeyAvailable = globalShortcut.register('Control+Shift+M', togglePanel); } catch (_) { hotKeyAvailable = false; } if(!hotKeyAvailable){hotKeyFailed=true;prefs.hotKeyEnabled=false;savePrefs()} }
  tray = new Tray(path.join(__dirname,'assets','tray.png'));
  tray.setToolTip('数学侧边栏');refreshMenu();tray.on('click',()=>togglePanel());
  if (smokeMode) {
    win.webContents.on('did-fail-load', (_event, code, description) => { smokeLog(`load failed: ${code} ${description}`); smokeExit(1); });
    win.webContents.once('did-finish-load', async () => {
      smokeLog('page loaded');
      try {
        const result = await win.webContents.executeJavaScript(`(async () => {
          document.getElementById('modeText').click();
          const search = document.getElementById('symbolSearch');
          search.value = 'triangle'; search.dispatchEvent(new Event('input'));
          const buttons = Array.from(document.querySelectorAll('#symbolKeys .key'));
          if (!buttons.some(button => button.textContent === '△')) throw Error('Symbol search failed');
          const favorite = document.querySelector('#symbolKeys .favorite');
          if (favorite.title === '加入收藏') favorite.click();
          document.querySelector('[data-symbols="收藏"]').click();
          if (!Array.from(document.querySelectorAll('#symbolKeys .key')).some(button => button.textContent === '△')) throw Error('Favorites failed');
          const response = await window.mathSidebar.send('copySymbol','ℝ');
          if (!response.message || !response.message.includes('已复制')) throw Error('Copy bridge failed');
          const pasted = await window.mathSidebar.send('paste',null);
          if (pasted.text !== 'ℝ') throw Error('Clipboard roundtrip failed');
          document.getElementById('modeFormula').click();
          const originalFormula = field.value;
          field.value = 'x'.repeat(120); update();
          await send('copyImage');
          if (!document.getElementById('status').textContent.includes('未完全显示')) throw Error('Oversized formula was not blocked');
          field.value = originalFormula; update();
          await send('copyImage');
          if (!document.getElementById('status').textContent.includes('已复制公式图片')) throw Error('Formula image copy failed: ' + document.getElementById('status').textContent);
          return true;
        })()`);
        if (!result || !(await clipboard.has('image/png'))) throw Error('Formula image clipboard is empty');
        smokeLog('PASS: search, favorites, text clipboard and formula image');
        smokeExit(0);
      } catch (error) {
        smokeLog(`FAIL: ${error?.stack || error}`);
        smokeExit(1);
      }
    });
  }
  smokeLog('loading page');
  win.loadFile(path.join(__dirname,'runtime-resources','index.html'));
  ipcMain.handle('math-action',async(event,action,data)=>{
    if(event.sender!==win.webContents)throw Error('Unknown sender');
    smokeLog(`action: ${action}`);
    if(action==='paste'){
      const text=await clipboard.readText();return text ? {text} : {message:'剪贴板里没有文字。'};
    }
    if(action==='copyText' || action==='copyLatex' || action==='copySymbol'){
      if(!validText(data) || (action==='copySymbol' && Array.from(data).length>4))return {message:'请先输入内容。'};
      await clipboard.writeText(data);return {message:'已复制文字，回到微信按 Ctrl+V 粘贴。'};
    }
    if(action==='copyImage'){
      if(!data || !['x','y','w','h'].every(k=>Number.isFinite(data[k])))return {message:'请先完成公式。'};
      const [width,height]=win.getContentSize();
      const x=Math.floor(data.x),y=Math.floor(data.y),w=Math.ceil(data.w),h=Math.ceil(data.h);
      if(x<0||y<0||w<1||h<1||x+w>width||y+h>height)return {message:'请滚动到公式预览完全显示后，再复制。'};
      const image=await win.webContents.capturePage({x,y,width:w,height:h});
      if(image.isEmpty())return {message:'复制图片失败，请重试。'};
      await clipboard.write([new ClipboardItem({'image/png': new Blob([image.toPNG()], {type:'image/png'})})]);return {message:'已复制公式图片，回到微信按 Ctrl+V 粘贴。'};
    }
    throw Error('Unsupported action');
  });
  showPanel(); setInterval(checkEdge,150);
});
app.on('will-quit',()=>globalShortcut.unregisterAll());
app.on('window-all-closed',()=>{});
