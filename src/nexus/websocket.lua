-- standard WebSocket (the browser's) over net.connect; used by the pages and by Node.
-- install(R, connect): connect(url, protocols, on) -> connection of net.lua. Returns the constructor
local SOURCE = [==[
(function (connect, raw, pour) {
const CONNECTING = 0, OPEN = 1, CLOSING = 2, CLOSED = 3;
class WebSocket {
  constructor(url, protocols) {
    const list = protocols === undefined ? [] : [].concat(protocols).map(String);
    this.url = String(url);
    this.readyState = CONNECTING;
    this.protocol = '';
    this.extensions = '';
    this.bufferedAmount = 0;
    this.binaryType = typeof Blob === 'function' ? 'blob' : 'arraybuffer';
    this.onopen = this.onmessage = this.onerror = this.onclose = null;
    Object.defineProperty(this, '_on', { value: {} });
    Object.defineProperty(this, '_conn', { value: connect(this.url, list, {
      open: protocol => {
        if (this.readyState !== CONNECTING) return;
        this.readyState = OPEN;
        this.protocol = protocol;
        this._fire('open', {});
      },
      message: (data, binary) => {
        if (this.readyState !== OPEN) return;
        if (binary) {
          data = data.buffer;
          if (this.binaryType === 'blob') data = new Blob([data]);
        }
        this._fire('message', { data, origin: this.url });
      },
      error: message => this._fire('error', { message }),
      close: (code, reason, wasClean) => {
        this.readyState = CLOSED;
        this._fire('close', { code, reason, wasClean });
      },
    }) });
  }
  addEventListener(name, f, options) {
    const list = this._on[name] || (this._on[name] = []);
    if (!list.some(e => e.f === f)) list.push({ f, once: !!(options && options.once) });
  }
  removeEventListener(name, f) {
    this._on[name] = (this._on[name] || []).filter(e => e.f !== f);
  }
  _fire(type, event) {
    Object.assign(event, { type, target: this, currentTarget: this });
    const own = this['on' + type];
    if (own) own.call(this, event);
    for (const e of (this._on[type] || []).slice()) {
      if (e.once) this.removeEventListener(type, e.f);
      if (typeof e.f === 'function') e.f.call(this, event);
      else e.f.handleEvent(event);
    }
  }
  send(data) {
    if (this.readyState === CONNECTING) throw new Error('InvalidStateError: Still in CONNECTING state.');
    if (this.readyState !== OPEN) return;
    let ok;
    if (data instanceof ArrayBuffer) ok = this._conn.send(raw(new Uint8Array(data)), true);
    else if (ArrayBuffer.isView(data)) ok = this._conn.send(raw(new Uint8Array(data.buffer, data.byteOffset, data.byteLength)), true);
    else if (typeof Blob === 'function' && data instanceof Blob) return data.arrayBuffer().then(b => this.send(b));
    else ok = this._conn.send(String(data), false);
    if (!ok) throw new Error('message too big or send queue full');
  }
  close(code, reason) {
    if (code !== undefined && code !== 1000 && !(code >= 3000 && code <= 4999)) throw new Error('InvalidAccessError: invalid close code ' + code);
    if (this.readyState >= CLOSING) return;
    this.readyState = CLOSING;
    this._conn.close(code, reason === undefined ? '' : String(reason));
  }
}
['CONNECTING', 'OPEN', 'CLOSING', 'CLOSED'].forEach((name, i) => { WebSocket[name] = WebSocket.prototype[name] = i; });
return WebSocket;
})
]==]

return function(R, connect)
  -- the JS open/message/... functions become the Lua ones that net.lua calls
  local link = R.FN(function(_, url, protocols, on)
    local list = {}
    for i = 1, R.G(protocols, "length") do list[i] = R.TOS(R.G(protocols, tostring(i - 1))) end
    local function call(name, ...)
      local f = R.G(on, name)
      R.call(f, nil, ...)
      R.jobs()
    end
    local conn = connect(R.TOS(url), list, {
      open = function(protocol) call("open", protocol) end,
      message = function(data, binary) if binary then data = R.bytes.pour(data) end call("message", data, binary) end,
      error = function(why) call("error", why) end,
      close = function(code, reason, clean) call("close", code, reason, clean and true or false) end,
    })
    local o = R.OBJ()
    R.S(o, "send", R.FN(function(_, data, binary) return conn:send(data, binary and true or false) and true or false end, "send", 2))
    R.S(o, "close", R.FN(function(_, code, reason) conn:close(tonumber(code), reason) end, "close", 2))
    return o
  end, "connect", 3)
  local make = R.compile(SOURCE, "websocket")()
  local WebSocket = R.call(make, nil, link, R.FN(function(_, a) return R.bytes.raw(a) end, "raw", 1))
  R.hidden(R.global, "WebSocket", WebSocket)
  return WebSocket
end
