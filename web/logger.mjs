// One host sink for the Player and Wang messages. No global console interception.
const levels = ["debug", "info", "warn", "error"];
let mask = 14;
let observer;
function write(level, ...args) {
  if (!enabled(level)) return;
  (console[level] || console.log).apply(console, args);
  observer?.(level, args.map(String).join(" ").slice(0, 2048));
}
function enabled(level) {
  return (mask & (1 << levels.indexOf(level))) !== 0;
}
export const Logger = {
  levels: Object.freeze(levels), enabled,
  setEnabled(level, on) {
    if (!levels.includes(level) || typeof on !== "boolean") return false;
    const bit = 1 << levels.indexOf(level);
    mask = on ? mask | bit : mask & ~bit;
    return true;
  },
  observe(listener) { observer = listener; },
  fromWang(line) {
    const match = /^\[BE:(debug|info|warn|error)\] (.*)$/.exec(line);
    if (match) write(match[1], match[2]);
  },
  ...Object.fromEntries(levels.map(level => [level, (...args) => write(level, ...args)])),
};
