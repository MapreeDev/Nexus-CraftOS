'use strict';
// craftos: as APIs do computador e os eventos do jogo (craftos.on('redstone', ...))
const EventEmitter = require('events');
const craftos = new EventEmitter();
craftos.lastError = undefined;
craftos.once = function (name, f) {
  if (f) return EventEmitter.prototype.once.call(this, name, f);
  return new Promise(resolve => EventEmitter.prototype.once.call(this, name, (...args) => resolve(args)));
};
native.craftos(craftos);
module.exports = craftos;
