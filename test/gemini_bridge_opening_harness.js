'use strict';
// v1.24.33 harness — runs the REAL gemini_bridge.js in node with a
// stubbed DOM + a fake clock, proving the opening wait no longer
// fails on a transient pre-hydration "Sign in" button.
//
// Usage: node gemini_bridge_opening_harness.js <scenario> [bridgePath]
//   transient-signin — Sign in visible for the first 3 opening
//     polls, then the composer appears: the job must proceed to a
//     finished video (no 'opening' error).
//   signed-out — Sign in always visible, composer never appears:
//     the job must fail at step 'opening' with the Settings message.
// Prints one JSON line to stdout; exits 0 unless the harness itself
// errors (then 1 with the error on stderr).
//
// The fake clock: the bridge's waits run on Date.now() + setTimeout.
// Every timer scheduled inside the sandbox advances fake time by its
// delay and fires on the next tick, so a 60s wait elapses in real
// milliseconds. The harness's own guard timer uses the real clock.
const fs = require('fs');
const vm = require('vm');

const scenario = process.argv[2];
const bridgePath =
  process.argv[3] || 'android_native/assets/ais_cookies/gemini_bridge.js';
if (scenario !== 'transient-signin' && scenario !== 'signed-out') {
  console.error('unknown scenario: ' + scenario);
  process.exit(2);
}
const bridgeSrc = fs.readFileSync(bridgePath, 'utf8');

const realSetTimeout = setTimeout;
const realClearTimeout = clearTimeout;
let fakeNow = 1000000;

// ---- DOM stub ----
let composerCalls = 0;
const TRANSIENT_POLLS = 3; // Sign in shows for the first 3 polls
function pageReady() {
  return scenario === 'transient-signin' && composerCalls > TRANSIENT_POLLS;
}

function makeEl(o) {
  const el = {
    tagName: (o.tag || 'BUTTON').toUpperCase(),
    textContent: o.text || '',
    className: o.className || '',
    children: [],
    parentElement: null,
    isConnected: true,
    disabled: false,
    _attrs: o.attrs || {},
    getAttribute(name) {
      const v = this._attrs[name];
      return v === undefined ? null : v;
    },
    getBoundingClientRect() {
      const vis = o.visibleFn ? o.visibleFn() : o.visible !== false;
      return vis
        ? { width: 100, height: 30, top: 0, left: 0, right: 100, bottom: 30 }
        : { width: 0, height: 0, top: 0, left: 0, right: 0, bottom: 0 };
    },
    closest() {
      return null;
    },
    contains() {
      return false;
    },
    click() {
      if (o.onClick) o.onClick();
    },
    focus() {},
    dispatchEvent() {
      return true;
    },
  };
  return el;
}

let sent = false;
const composer = makeEl({
  tag: 'DIV',
  text: '',
  attrs: { placeholder: 'Describe a task', 'aria-label': 'Describe a task' },
});
const signinBtn = makeEl({
  text: 'Sign in',
  visibleFn: () => !pageReady(),
});
const modelChip = makeEl({ text: 'Neon', visibleFn: pageReady });
const videoBtn = makeEl({
  text: 'Create videos',
  attrs: { 'aria-label': 'Create videos' },
  visibleFn: pageReady,
});
const sendBtn = makeEl({
  text: 'Send',
  attrs: { 'aria-label': 'Send' },
  visibleFn: pageReady,
  onClick: () => {
    sent = true;
    composer.textContent = '';
  },
});
const videoEl = {
  tagName: 'VIDEO',
  src: 'https://googlevideo.com/v.mp4',
  currentSrc: 'https://googlevideo.com/v.mp4',
  duration: 10,
  videoWidth: 1620,
  videoHeight: 2880,
  isConnected: true,
  children: [],
  getAttribute() {
    return null;
  },
  getBoundingClientRect() {
    return { width: 100, height: 30, top: 0, left: 0, right: 100, bottom: 30 };
  },
};

function allButtons() {
  return [signinBtn, modelChip, videoBtn, sendBtn];
}

const documentStub = {
  title: 'Gemini',
  body: { innerText: 'Gemini' },
  querySelector(sel) {
    if (sel === 'div[contenteditable="true"], textarea') {
      composerCalls++;
      return pageReady() ? composer : null;
    }
    return null;
  },
  querySelectorAll(sel) {
    switch (sel) {
      case 'button, [role="button"], a':
      case '[role="menuitem"], [role="menuitemradio"], [role="option"], [role="radio"], li, button, [role="button"]':
        return allButtons();
      case 'div[contenteditable="true"], textarea':
        return pageReady() ? [composer] : [];
      case 'video':
        return sent ? [videoEl] : [];
      case 'img':
        return [];
      case 'div, span, a, button':
        return pageReady() ? [...allButtons(), composer] : [...allButtons()];
      case 'div, span':
        return [];
      case 'video, img, a[href]':
        return sent ? [videoEl] : [];
      case 'a[href]':
        return [];
      default:
        return [];
    }
  },
  execCommand() {
    return false;
  },
};

// ---- extension port stub ----
const captured = [];
let onMsg = null;
const portStub = {
  postMessage(msg) {
    captured.push(msg);
  },
  onMessage: {
    addListener(fn) {
      onMsg = fn;
    },
  },
  onDisconnect: { addListener() {} },
};

class InputEventStub {
  constructor(type, opts) {
    this.type = type;
    Object.assign(this, opts || {});
  }
}
class EventStub {
  constructor(type, opts) {
    this.type = type;
    Object.assign(this, opts || {});
  }
}

const win = {};
win.top = win;
win.self = win;

const sandbox = {
  console,
  window: win,
  self: win,
  location: { href: 'https://gemini.google.com/app' },
  document: documentStub,
  browser: { runtime: { connect: () => portStub } },
  btoa: (s) => Buffer.from(s, 'binary').toString('base64'),
  atob: (s) => Buffer.from(s, 'base64').toString('binary'),
  Blob,
  FormData,
  AbortController,
  fetch,
  FileReader: class FileReader {
    readAsDataURL() {}
  },
  Event: EventStub,
  InputEvent: InputEventStub,
  Date: { now: () => fakeNow },
  setTimeout: (fn, ms, ...args) => {
    fakeNow += ms || 0;
    return realSetTimeout(() => fn(...args), 0);
  },
  clearTimeout: (id) => realClearTimeout(id),
};
sandbox.globalThis = sandbox;
vm.createContext(sandbox);
vm.runInContext(bridgeSrc, sandbox, { filename: 'gemini_bridge.js' });

// ---- result collection ----
const result = {
  scenario,
  errors: [],
  progress: [],
  ready: 0,
  batchDone: false,
};

function finish(outcome) {
  result.outcome = outcome;
  process.stdout.write(JSON.stringify(result) + '\n', () => process.exit(0));
}

portStub.postMessage = (msg) => {
  captured.push(msg);
  try {
    if (msg && msg.type === 'q' && Array.isArray(msg.q) && msg.q.length) {
      const inner = JSON.parse(msg.q[0]);
      const action = inner.action;
      const data = inner.data || {};
      if (action === 'video_progress') result.progress.push(data.phase || '');
      else if (action === 'video_ready') result.ready++;
      else if (action === 'video_batch_done') {
        result.batchDone = true;
        finish('batch-done');
      } else if (action === 'video_error') {
        result.errors.push({ step: data.step || '', message: data.message || '' });
        finish('error');
      }
    }
  } catch (e) {
    /* ignore parse errors */
  }
};

// Harness guard (real clock): the job must answer either way.
realSetTimeout(() => {
  result.outcome = 'harness-timeout';
  process.stdout.write(JSON.stringify(result) + '\n', () => process.exit(1));
}, 20000);

realSetTimeout(() => {
  if (typeof onMsg !== 'function') {
    console.error('bridge never registered onMessage');
    process.exit(1);
  }
  onMsg({
    type: 'video',
    prompt: 'Create a vertical video animation: neon rain.',
    model: 'neon',
    jobId: 'harness-1',
    count: 1,
    waitMs: 60000,
  });
}, 0);
