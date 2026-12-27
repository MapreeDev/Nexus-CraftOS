const s = "Hello, World";
console.log(s.toUpperCase(), s.toLowerCase(), s.indexOf("o"), s.lastIndexOf("o"), s.slice(-5), s.slice(1, 4), s.substring(4, 1), s.substr(-3, 2));
console.log(s.split(", ").join("/"), s.split("").length, s.split("", 3).join(), s.charAt(4), s.charCodeAt(4), s.codePointAt(0), s.includes("World"), s.startsWith("He"), s.endsWith("ld"), s.at(-1));
console.log("  pad ".trim() + "|", "  a".trimStart(), "a  ".trimEnd() + "|", "5".padStart(3, "0"), "5".padEnd(3, "-") + "|", "ab".repeat(3), "a-b-c".replace("-", "+"), "a-b-c".replaceAll("-", "+"));
console.log(String.fromCharCode(72, 105), String.fromCodePoint(65), "b".localeCompare("a"), "a".localeCompare("a"), "abc".concat("d", 1), "ABC".normalize(), [..."abc"].reverse().join(""));
console.log("abc"[0], "abc"[9], "abc".length, new String("x") + "y", "a,b".split(/,/).length, "x".constructor === String, typeof String(5), (5).constructor.name);
let acc = ""; for (let i = 0; i < 20; i++) acc += i % 10; console.log(acc);
console.log(encodeURIComponent("a b&c=d/é"), decodeURIComponent("a%20b%C3%A9"), encodeURI("http://x.com/a b?q=1&r=#h"), escape === undefined ? "" : escape("a b"), btoa("hello"), atob("aGVsbG8="));
