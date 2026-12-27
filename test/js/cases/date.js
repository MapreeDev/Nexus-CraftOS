const d = new Date(2024, 0, 15, 10, 30, 45, 123);
console.log(d.getFullYear(), d.getMonth(), d.getDate(), d.getDay(), d.getHours(), d.getMinutes(), d.getSeconds(), d.getMilliseconds(), d.getTime());
console.log(d.toISOString(), new Date("2024-03-01T00:00:00Z").valueOf(), new Date("2024-03-01").getDate(), Date.UTC(2000, 1, 29), new Date(0).getUTCFullYear());
d.setMonth(13); console.log(d.getFullYear(), d.getMonth()); d.setDate(0); console.log(d.getDate(), d.getTimezoneOffset());
console.log(typeof Date.now(), Date.now() > 1000, new Date(1000) - new Date(0), isNaN(new Date("zz").getTime()), new Date(d).getTime() === d.getTime());
console.log(new Date(0).toString().slice(0, 24), new Date(0).toDateString(), +new Date(5));
