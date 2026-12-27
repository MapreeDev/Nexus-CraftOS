// escalonador de tarefas no estilo Richards: metodos, campos, desvios e inteiros
var IDLE = 0, WORKER = 1, HANDLER_A = 2, HANDLER_B = 3, DEVICE_A = 4, DEVICE_B = 5;
var HELD = 4, SUSPENDED = 2, RUNNABLE = 1;
class Packet {
  constructor(link, id, kind) { this.link = link; this.id = id; this.kind = kind; this.a1 = 0; this.a2 = [0, 0, 0, 0]; }
  append(queue) {
    this.link = null;
    if (queue == null) return this;
    var next = queue;
    while (next.link != null) next = next.link;
    next.link = this;
    return queue;
  }
}
class Task {
  constructor(sch, id, pri, work, state) {
    this.sch = sch; this.id = id; this.pri = pri; this.work = work; this.state = state;
    this.link = sch.list; sch.list = this; sch.table[id] = this; this.v1 = 0; this.v2 = 0;
  }
  held() { return (this.state & HELD) != 0 || this.state == SUSPENDED; }
  take() {
    var packet = null;
    if (this.state == (SUSPENDED | RUNNABLE)) {
      packet = this.work;
      this.work = packet.link;
      this.state = this.work == null ? 0 : RUNNABLE;
    }
    return packet;
  }
}
class Scheduler {
  constructor() { this.list = null; this.table = [null, null, null, null, null, null]; this.current = null; this.queued = 0; this.holds = 0; }
  run() {
    var t = this.list;
    while (t != null) {
      if (t.held()) t = t.link;
      else { this.current = t; t = this.step(t, t.take()); }
    }
  }
  step(t, packet) {
    switch (t.id) {
      case IDLE:
        t.v2--;
        if (t.v2 == 0) return this.hold();
        if ((t.v1 & 1) == 0) { t.v1 = t.v1 >> 1; return this.release(DEVICE_A); }
        t.v1 = (t.v1 >> 1) ^ 0xD008;
        return this.release(DEVICE_B);
      case WORKER:
        if (packet == null) return this.suspend();
        t.v1 = t.v1 == HANDLER_A ? HANDLER_B : HANDLER_A;
        packet.id = t.v1;
        packet.a1 = 0;
        for (let i = 0; i < 4; i++) { t.v2++; if (t.v2 > 26) t.v2 = 1; packet.a2[i] = t.v2; }
        return this.queue(packet);
      case HANDLER_A:
      case HANDLER_B:
        if (packet != null) {
          if (packet.kind == 1) t.v1 = packet.append(t.v1 || null);
          else t.v2 = packet.append(t.v2 || null);
        }
        if (t.v1) {
          var count = t.v1.a1;
          if (count < 4) {
            if (t.v2) {
              var v = t.v2;
              t.v2 = t.v2.link;
              v.a1 = t.v1.a2[count];
              t.v1.a1 = count + 1;
              return this.queue(v);
            }
          } else {
            var w = t.v1;
            t.v1 = t.v1.link;
            return this.queue(w);
          }
        }
        return this.suspend();
      default:
        if (packet == null) {
          if (!t.v1) return this.suspend();
          var p = t.v1;
          t.v1 = 0;
          return this.queue(p);
        }
        t.v1 = packet;
        return this.hold();
    }
  }
  release(id) {
    var t = this.table[id];
    if (t == null) return t;
    t.state = t.state & ~HELD;
    return t.pri > this.current.pri ? t : this.current;
  }
  hold() { this.holds++; this.current.state |= HELD; return this.current.link; }
  suspend() { this.current.state |= SUSPENDED; return this.current; }
  queue(packet) {
    var t = this.table[packet.id];
    if (t == null) return t;
    this.queued++;
    packet.link = null;
    packet.id = this.current.id;
    if (t.work == null) {
      t.work = packet;
      t.state |= RUNNABLE;
      if (t.pri > this.current.pri) return t;
    } else t.work = packet.append(t.work);
    return this.current;
  }
}
function once() {
  var s = new Scheduler();
  var idle = new Task(s, IDLE, 0, null, 0); idle.v1 = 1; idle.v2 = 1000;
  var q = new Packet(null, WORKER, 1); q = new Packet(q, WORKER, 1);
  new Task(s, WORKER, 1000, q, SUSPENDED | RUNNABLE).v1 = HANDLER_A;
  q = new Packet(null, DEVICE_A, 1); q = new Packet(q, DEVICE_A, 1); q = new Packet(q, DEVICE_A, 1);
  new Task(s, HANDLER_A, 2000, q, SUSPENDED | RUNNABLE);
  q = new Packet(null, DEVICE_B, 1); q = new Packet(q, DEVICE_B, 1); q = new Packet(q, DEVICE_B, 1);
  new Task(s, HANDLER_B, 3000, q, SUSPENDED | RUNNABLE);
  new Task(s, DEVICE_A, 4000, null, SUSPENDED);
  new Task(s, DEVICE_B, 5000, null, SUSPENDED);
  s.run();
  return s.queued * 100000 + s.holds;
}
var total = 0;
for (let n = 0; n < 150; n++) total += once();
total
