// Runs cast-receiver/index.html's script against fake Cast, WebRTC and signaling.
//   node tools/test-cast-receiver.mjs [path/to/index.html]
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import vm from 'node:vm';

const file = process.argv[2] ?? new URL('../cast-receiver/index.html', import.meta.url);
const html = readFileSync(file, 'utf8');
const script = html.match(/<script>([\s\S]*?)<\/script>/)[1];
const SPEED = 20; // timers run 20x faster than on the TV
const realSleep = (ms) => new Promise((r) => setTimeout(r, ms));
const offerSdp = (id, version = 2) => `v=0\r\no=- ${id} ${version} IN IP4 127.0.0.1\r\ns=-\r\n`;

function load() {
  const timers = [];
  const elements = {};
  const statuses = [];
  const pcs = [];
  const answers = [];
  const state = { offer: null, serverUp: true };
  const handlers = {};
  let onMessage;

  const element = (id) => (elements[id] ??= {
    style: {},
    play: () => Promise.resolve(),
    set textContent(v) { this.text = v; if (id === 'status') statuses.push(v); },
    get textContent() { return this.text; },
  });
  class FakePeerConnection {
    connectionState = 'new';
    iceConnectionState = 'new';
    constructor() { pcs.push(this); }
    async setRemoteDescription() { await realSleep(5); this.ontrack?.({ track: { kind: 'video' }, streams: [{}] }); }
    async createAnswer() { await realSleep(5); return { type: 'answer', sdp: `answer-${pcs.indexOf(this)}` }; }
    async setLocalDescription() {}
    async addIceCandidate() {}
    close() { this.closed = true; }
    become(s) { this.connectionState = s; this.onconnectionstatechange?.(); }
  }
  const json = (body, status = 200) => ({ ok: status < 300, status, json: async () => body });
  const context = {
    addCustomMessageListener: (_, fn) => { onMessage = fn; },
    addEventListener: (type, fn) => { handlers[type] = fn; },
    getSenders: () => [],
    sendCustomMessage() {},
    start() {},
  };
  vm.runInNewContext(script, {
    console: { log() {}, warn() {} },
    location: { origin: 'test', reload() {} },
    document: { getElementById: element },
    cast: { framework: {
      CastReceiverContext: { getInstance: () => context },
      system: { EventType: { SENDER_CONNECTED: 'on', SENDER_DISCONNECTED: 'off' }, MessageType: { JSON: 'JSON' } },
    } },
    RTCPeerConnection: FakePeerConnection,
    MediaStream: class {},
    setTimeout: (fn, ms) => setTimeout(fn, ms / SPEED),
    setInterval: (fn, ms) => { const t = setInterval(fn, ms / SPEED); timers.push(t); return t; },
    clearInterval,
    fetch: async (url, options) => {
      if (!state.serverUp) throw new TypeError('Failed to fetch');
      const { pathname } = new URL(url);
      if (pathname === '/sdp/offer') return state.offer ? json({ type: 'offer', sdp: state.offer }) : json(null, 204);
      if (pathname === '/sdp' && options?.method === 'POST') { answers.push(JSON.parse(options.body)); return json({ ok: true }); }
      return json({ candidates: [] });
    },
  });
  const prepare = (sessionId) => onMessage({ data: { type: 'session_prepare', sessionId, signalingHost: '10.0.0.2', signalingPort: 8766 } });
  return { state, pcs, answers, statuses, elements, prepare, handlers, stop: () => timers.forEach(clearInterval) };
}

const tests = {
  'the page names the app and does not ask for the code': async () => {
    assert.ok(!/Enter this code|<h1>AndroidRemote/.test(html), 'old name or wording found');
  },
  'waiting for the broadcast is not shown as an error': async (r) => {
    r.state.serverUp = false;
    r.prepare('s1');
    await realSleep(300);
    assert.ok(r.statuses.length > 0);
    assert.ok(!r.statuses.some((s) => /error/i.test(s)), r.statuses.join(' | '));
  },
  'a slow offer is answered once, by one peer connection': async (r) => {
    r.prepare('s1');
    await realSleep(300); // about 6 s on the TV
    r.state.offer = offerSdp('100');
    await realSleep(300);
    assert.equal(r.pcs.length, 1);
    assert.equal(r.answers.length, 1);
  },
  'after media fails, a restarted broadcast in the same session connects': async (r) => {
    r.prepare('s1');
    r.state.offer = offerSdp('100');
    await realSleep(200);
    assert.equal(r.pcs.length, 1);
    r.pcs[0].become('connected');
    r.pcs[0].become('failed');
    assert.equal(r.elements['video-container'].style.display, 'none');
    r.state.offer = offerSdp('100', 3); // the dead broadcast, refreshed
    await realSleep(200);
    assert.equal(r.pcs.length, 1);
    r.state.offer = offerSdp('200');
    await realSleep(200);
    assert.equal(r.pcs.length, 2);
    assert.equal(r.answers.length, 2);
  },
  'a short disconnect keeps the picture': async (r) => {
    r.prepare('s1');
    r.state.offer = offerSdp('100');
    await realSleep(200);
    r.pcs[0].become('disconnected');
    assert.equal(r.elements['video-container'].style.display, 'block');
    assert.ok(!r.pcs[0].closed);
  },
  'ten sessions in a row each get one answer': async (r) => {
    for (let i = 1; i <= 10; i++) {
      r.state.offer = null;
      r.prepare(`s${i}`);
      await realSleep(60);
      r.state.offer = offerSdp(`${i}00`);
      await realSleep(200);
      r.pcs.at(-1).become('connected');
    }
    assert.equal(r.pcs.length, 10);
    assert.deepEqual(r.answers.map((a) => a.sessionId), Array.from({ length: 10 }, (_, i) => `s${i + 1}`));
  },
};

let failed = 0;
for (const [name, test] of Object.entries(tests)) {
  const receiver = load();
  try {
    await test(receiver);
    console.log(`ok   ${name}`);
  } catch (e) {
    failed++;
    console.log(`FAIL ${name}\n     ${e.message.split('\n').join('\n     ')}`);
  } finally {
    receiver.stop();
  }
}
console.log(`${Object.keys(tests).length - failed} passed, ${failed} failed`);
process.exit(failed ? 1 : 0);
