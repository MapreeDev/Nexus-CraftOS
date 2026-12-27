import def, {a, b as bee, inc, count} from "./lib.js";
import * as ns from "./lib.js";
export const own = 1;
console.log(def, a, bee, count); inc(); console.log(count, ns.count, ns.a, typeof ns.inc);
import("./other.js").then(m => console.log(m.default, m.x, m.again));
const top = await Promise.resolve("top"); console.log(top, typeof import.meta.url);
