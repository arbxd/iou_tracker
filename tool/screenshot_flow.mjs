// Drives the demo web build (tool/screenshot_main.dart) in headless Chrome over CDP.
// Chrome: --headless=new --remote-debugging-port=9333. Viewport from the plan
// ("w", "h", "dpr"); README shots use 360x779 @ 1.5 (540x1169 PNGs).
// usage: node tool/screenshot_flow.mjs <plan.json>
// plan: {"url": "http://127.0.0.1:5173/?theme=light", "steps": [["wait",ms],["tap",x,y],
//   ["move",x,y],["type","text"],["key","Backspace",n],["shot","out.png"]]}
import { readFileSync, writeFileSync } from 'node:fs';
const plan = JSON.parse(readFileSync(process.argv[2], 'utf8'));
const tab = await (await fetch('http://127.0.0.1:9333/json/new?about:blank', { method: 'PUT' })).json();
const ws = new WebSocket(tab.webSocketDebuggerUrl);
await new Promise(r => ws.onopen = r);
let id = 0; const pending = new Map();
ws.onmessage = e => { const m = JSON.parse(e.data); if (m.id && pending.has(m.id)) { pending.get(m.id)(m); pending.delete(m.id); } };
const send = (method, params = {}) => new Promise(r => { const i = ++id; pending.set(i, r); ws.send(JSON.stringify({ id: i, method, params })); });
const sleep = ms => new Promise(r => setTimeout(r, ms));
await send('Emulation.setDeviceMetricsOverride', { width: plan.w ?? 360, height: plan.h ?? 779, deviceScaleFactor: plan.dpr ?? 1.5, mobile: (plan.w ?? 360) < 700 });
await send('Page.enable');
await send('Page.navigate', { url: plan.url });
for (const [op, ...a] of plan.steps) {
  if (op === 'wait') await sleep(a[0]);
  else if (op === 'tap') {
    const [x, y] = a;
    await send('Input.dispatchMouseEvent', { type: 'mouseMoved', x, y });
    await send('Input.dispatchMouseEvent', { type: 'mousePressed', x, y, button: 'left', buttons: 1, clickCount: 1 });
    await sleep(60);
    await send('Input.dispatchMouseEvent', { type: 'mouseReleased', x, y, button: 'left', buttons: 0, clickCount: 1 });
    await sleep(700);
  } else if (op === 'type') { await send('Input.insertText', { text: a[0] }); await sleep(400); }
  else if (op === 'key') {
    for (let i = 0; i < (a[1] ?? 1); i++) {
      for (const type of ['keyDown', 'keyUp']) await send('Input.dispatchKeyEvent', { type, key: a[0], code: a[0], windowsVirtualKeyCode: a[0] === 'Backspace' ? 8 : 0 });
    }
    await sleep(300);
  } else if (op === 'shot') {
    const r = await send('Page.captureScreenshot', { format: 'png' });
    writeFileSync(a[0], Buffer.from(r.result.data, 'base64')); console.log('saved', a[0]);
  }
}
await fetch(`http://127.0.0.1:9333/json/close/${tab.id}`);
ws.close();
