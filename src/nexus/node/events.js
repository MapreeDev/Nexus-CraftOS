'use strict';
function EventEmitter() { EventEmitter.init.call(this); }
EventEmitter.init = function () {
  if (!Object.prototype.hasOwnProperty.call(this, '_events')) this._events = Object.create(null);
};
EventEmitter.defaultMaxListeners = 10;
const proto = EventEmitter.prototype;

function listenersOf(self) { return self._events || (self._events = Object.create(null)); }
function check(f) {
  if (typeof f !== 'function') throw new TypeError('The "listener" argument must be of type function');
}
function add(self, name, f, first) {
  check(f);
  const all = listenersOf(self);
  if (all.newListener) self.emit('newListener', name, f.listener || f);
  const list = all[name];
  if (!list) all[name] = [f];
  else if (first) list.unshift(f);
  else list.push(f);
  return self;
}
proto.on = proto.addListener = function (name, f) { return add(this, name, f); };
proto.prependListener = function (name, f) { return add(this, name, f, true); };
function wrapOnce(self, name, f) {
  check(f);
  let fired = false;
  const w = function (...a) {
    if (fired) return;
    fired = true;
    self.removeListener(name, w);
    return f.apply(self, a);
  };
  w.listener = f;
  return w;
}
proto.once = function (name, f) { return this.on(name, wrapOnce(this, name, f)); };
proto.prependOnceListener = function (name, f) { return this.prependListener(name, wrapOnce(this, name, f)); };
proto.removeListener = proto.off = function (name, f) {
  check(f);
  const list = this._events && this._events[name];
  if (!list) return this;
  for (let i = list.length - 1; i >= 0; i--) {
    if (list[i] === f || list[i].listener === f) {
      list.splice(i, 1);
      if (!list.length) delete this._events[name];
      if (this._events.removeListener) this.emit('removeListener', name, f);
      break;
    }
  }
  return this;
};
proto.removeAllListeners = function (name) {
  if (arguments.length === 0) this._events = Object.create(null);
  else if (this._events) delete this._events[name];
  return this;
};
proto.emit = function (name, ...args) {
  const list = this._events && this._events[name];
  if (!list) {
    if (name !== 'error') return false;
    const e = args[0];
    if (e instanceof Error) throw e;
    const err = new Error('Unhandled error. (' + e + ')');
    err.code = 'ERR_UNHANDLED_ERROR';
    err.context = e;
    throw err;
  }
  for (const f of list.slice()) Reflect.apply(f, this, args);
  return true;
};
proto.listeners = function (name) { return (this._events && this._events[name] || []).map(f => f.listener || f); };
proto.rawListeners = function (name) { return (this._events && this._events[name] || []).slice(); };
proto.listenerCount = function (name) { return (this._events && this._events[name] || []).length; };
proto.eventNames = function () { return this._events ? Reflect.ownKeys(this._events) : []; };
proto.setMaxListeners = function (n) { this._maxListeners = n; return this; };
proto.getMaxListeners = function () { return this._maxListeners === undefined ? EventEmitter.defaultMaxListeners : this._maxListeners; };

EventEmitter.once = function (emitter, name) {
  return new Promise((resolve, reject) => {
    const ok = (...a) => { if (name !== 'error') emitter.removeListener('error', fail); resolve(a); };
    const fail = e => { emitter.removeListener(name, ok); reject(e); };
    emitter.once(name, ok);
    if (name !== 'error') emitter.once('error', fail);
  });
};
EventEmitter.EventEmitter = EventEmitter;
module.exports = EventEmitter;
